class_name CitySim
extends RefCounted
## La ville vivante (données pures) : population par profil, emplois créés par les bâtiments, logements et
## loyers, besoins (services publics, commerces, santé, sécurité, loisirs, transport), quartiers, trafic,
## paliers de croissance. Branchée sur ResortSim : attrait et demande, satisfaction, personnel des services
## (capacités), taxe de séjour, rapport du soir.
##
## Boucle : un hôtel crée des emplois → il faut des saisonniers → ils cherchent un logement (sinon ils font
## la navette depuis la vallée : voitures, bouchons ; au-delà, postes vacants et services moins bien tenus)
## → les loyers montent ; ses clients ajoutent des besoins (santé, sécurité, commerces) et du trafic ;
## son quartier change l'ambiance et le bruit. L'attrait et la satisfaction en découlent.
##
## compute(ctx) est pur et sans état : il lit la population courante (`pop`). end_day() la fait croître
## vers sa cible (une ville ne se remplit pas en une nuit). Sauvegarde facultative (ADR-005) : absente,
## la population est déduite de ce qui existe déjà.

const BASE_HOMES: float = 110.0     ## logements du hameau d'origine (habitants permanents)
const WORK_SHARE: float = 0.45      ## part des habitants permanents qui travaillent sur place
const VALLEY_BASE: float = 30.0     ## salariés qui viennent de la vallée par leurs propres moyens
const ROAD_BASE: float = 420.0      ## voitures par jour qu'absorbe la route d'accès sans bouchon
const SNOW_ROAD: float = 0.6        ## route enneigée sans déneigement : capacité ×0,6
const GROWTH: float = 0.3           ## part de l'écart à la cible comblée chaque nuit
const STAFF_FLOOR: float = 0.75     ## services tenus au moins à 75 % même en pénurie de personnel
const BASE_SERVE: Dictionary = {"admin": 260.0, "commerce": 80.0, "health": 60.0, "safety": 70.0, "leisure": 40.0}
const NEED_HINT: Dictionary = {
	"admin": "une mairie", "commerce": "des commerces de proximité",
	"health": "un poste de secours ou un cabinet médical", "safety": "une gendarmerie",
	"leisure": "des loisirs (patinoire, piscine…)", "transport": "navettes, gare routière, gare ferroviaire ou déneigement",
}
const NEED_LACK: Dictionary = {
	"admin": "services publics", "commerce": "commerces", "health": "soins", "safety": "sécurité", "leisure": "loisirs",
}
const MAX_PENALTY: int = 15         ## la ville pèse au plus -15 points de satisfaction

const PROFILES: Array[String] = ["residents", "seasonal", "families", "couples", "wealthy"]
## Teinte de chaque profil (panneau Ville, passants) : toujours doublée d'un mot.
const PROFILE_COLORS: Dictionary = {
	"residents": Color("7A5C44"), "seasonal": Color("4A5A66"), "families": Color("E0A430"),
	"couples": Color("2F5F9E"), "wealthy": Color("1F2A36"),
	"shop": Color("6A4C93"), "hotel": Color("2E7D5B"), "instructor": Color("C8323C"),
	"technician": Color("E07A28"), "municipal": Color("B8C43A"), "rescue": Color("D9433B"),
}
const PROFILE_NAMES: Dictionary = {
	"residents": "Résidents permanents", "seasonal": "Saisonniers", "families": "Touristes en famille",
	"couples": "Touristes en couple", "wealthy": "Clientèle aisée",
}

## Paliers : nom, population minimale, ce qu'il débloque (une ligne), facteur de demande, taxe par nuitée.
const TIERS: Array[Dictionary] = [
	{"name": "Hameau", "pop": 0, "unlock": "", "demand": 1.0, "tax": 0.0},
	{"name": "Village", "pop": 250, "unlock": "Taxe de séjour : 1 € par nuitée", "demand": 1.02, "tax": 1.0},
	{"name": "Station", "pop": 700, "unlock": "Station classée : +6 % de visiteurs, clientèle aisée attirée", "demand": 1.06, "tax": 1.5},
	{"name": "Destination internationale", "pop": 1600, "unlock": "Clientèle internationale : +12 % de visiteurs", "demand": 1.12, "tax": 2.0},
]

var pop: Dictionary = {}         ## "residents", "seasonal" -> float (absent : déduit à la volée)
var tier_max: int = 0            ## plus haut palier atteint (annonce une seule fois)
var last_guests: float = -1.0    ## touristes de la dernière nuit (-1 : inconnu, estimé)
var last_visitors: float = -1.0  ## visiteurs à la journée de la veille (-1 : inconnu, estimé)


# ---------------------------------------------------------------------------------------------
# Calcul
# ---------------------------------------------------------------------------------------------

## Contexte : hf, buildings (Array[Building]), lifts, pistes, instructors, patrollers, visitors, guests,
## car_share (0..1), snowy (bool : neige fraîche ou tempête). Renvoie l'instantané complet (voir la fin).
func compute(ctx: Dictionary) -> Dictionary:
	var buildings: Array[Building] = []
	for b: Variant in ctx.get("buildings", []):
		buildings.append(b as Building)
	var jobs: Dictionary = {}
	for k: String in CityAttributes.JOB_KINDS:
		jobs[k] = 0
	var homes: float = BASE_HOMES
	var staff_cap: float = 0.0
	var valley: float = VALLEY_BASE
	var road: float = ROAD_BASE
	var clearing: bool = false
	var police: bool = false
	var town_hall: bool = false
	var serve: Dictionary = BASE_SERVE.duplicate()
	var beds_mix: Array[float] = [0.0, 0.0, 0.0]
	var beds: float = 0.0
	for b: Building in buildings:
		var j: Dictionary = CityAttributes.jobs(b.type_id, b.level)
		for k2: String in j:
			jobs[k2] = int(jobs.get(k2, 0)) + int(j[k2])
		homes += CityAttributes.value(b.type_id, "homes", b.level)
		staff_cap += CityAttributes.value(b.type_id, "staff", b.level)
		valley += CityAttributes.value(b.type_id, "valley", b.level)
		road += CityAttributes.value(b.type_id, "road", b.level)
		clearing = clearing or CityAttributes.value(b.type_id, "snow_clearing", 1) > 0.0
		police = police or CityAttributes.value(b.type_id, "police", 1) > 0.0
		town_hall = town_hall or b.type_id == CityAttributes.TOWN_HALL
		for n: String in serve:
			serve[n] = float(serve[n]) + CityAttributes.serve(b.type_id, n, b.level)
		var bb: float = float(b.effects().get("beds", 0))
		if bb > 0.0:
			beds += bb
			var mix: Array = CityAttributes.mix_of(b.type_id)
			for i: int in 3:
				beds_mix[i] += bb * float(mix[i])
	# Domaine skiable : techniciens des remontées et du damage, moniteurs, pisteurs-secouristes.
	jobs["technician"] = int(jobs["technician"]) + 3 * int(ctx.get("lifts", 0)) + int(ctx.get("pistes", 0)) / 2
	jobs["instructor"] = int(jobs["instructor"]) + int(ctx.get("instructors", 0))
	jobs["rescue"] = int(jobs["rescue"]) + int(ctx.get("patrollers", 0))
	var total_jobs: int = 0
	for k3: String in jobs:
		total_jobs += int(jobs[k3])

	# Quartiers : foncier, ambiance, bruit.
	var cells: Array[Dictionary] = CityDistricts.classify(ctx.get("hf", null) as Heightfield, buildings)
	var ds: Dictionary = CityDistricts.summary(cells)

	# Logement : demande (habitants attirés par les emplois + saisonniers) contre offre.
	var seasonal_need_est: float = maxf(0.0, float(total_jobs) - homes * 0.6 * WORK_SHARE)
	var wanted: float = homes * 0.6 + float(total_jobs) * 0.3 + seasonal_need_est
	var pressure: float = clampf(wanted / maxf(1.0, homes + staff_cap), 0.6, 2.0)
	var tier_guess: int = clampi(tier_max, 0, TIERS.size() - 1)
	var rent: int = int(round(9.0 * float(ds["land"]) * pressure * (1.0 + 0.12 * float(tier_guess))))
	var noise_pen: float = minf(0.15, 0.03 * float(ds["conflicts"]) * (0.5 if police else 1.0))
	var rent_pen: float = clampf((float(rent) - 14.0) / 25.0, 0.0, 0.3)
	var job_pull: float = clampf(float(total_jobs) / maxf(1.0, homes * WORK_SHARE), 0.0, 1.0)
	var occ: float = clampf(0.6 + 0.35 * job_pull - rent_pen - noise_pen, 0.35, 0.98)
	var residents_target: float = homes * occ
	var residents: float = float(pop.get("residents", residents_target))
	var local_workers: float = minf(float(total_jobs), residents * WORK_SHARE)
	var seasonal_need: float = maxf(0.0, float(total_jobs) - local_workers)
	var spare_homes: float = maxf(0.0, homes - residents) * 0.5
	var seasonal_target: float = minf(seasonal_need, staff_cap + spare_homes)
	var seasonal: float = minf(float(pop.get("seasonal", seasonal_target)), seasonal_need)
	var commute_need: float = maxf(0.0, seasonal_need - seasonal)
	var commuters: float = minf(commute_need, valley)
	var unfilled: float = commute_need - commuters
	var staffing: float = 1.0 if total_jobs == 0 else clampf((float(total_jobs) - unfilled) / float(total_jobs), 0.0, 1.0)

	# Touristes (lits occupés) et visiteurs à la journée.
	var guests: float = float(ctx.get("guests", 0.0))
	var visitors: float = float(ctx.get("visitors", 0.0))
	var mix_sum: float = beds_mix[0] + beds_mix[1] + beds_mix[2]
	var shares: Array[float] = [0.5, 0.4, 0.1]
	if mix_sum > 0.0:
		shares = [beds_mix[0] / mix_sum, beds_mix[1] / mix_sum, beds_mix[2] / mix_sum]
	var lift_w: float = 0.05 * float(mini(tier_guess, 3) - 1) if tier_guess >= 2 else 0.0
	lift_w += minf(0.1, 0.02 * float(ds["premium"]))
	shares[2] += lift_w
	shares[0] = maxf(0.0, shares[0] - lift_w * 0.6)
	shares[1] = maxf(0.0, shares[1] - lift_w * 0.4)
	var ssum: float = shares[0] + shares[1] + shares[2]
	var tourists: Dictionary = {
		"families": guests * shares[0] / ssum, "couples": guests * shares[1] / ssum, "wealthy": guests * shares[2] / ssum,
	}

	# Besoins.
	var demand: Dictionary = {
		"admin": residents + seasonal + 0.2 * guests,
		"commerce": 0.4 * (residents + seasonal + guests + 0.3 * visitors),
		"health": 0.25 * (residents + seasonal + guests + 0.3 * visitors),
		"safety": 0.25 * (residents + seasonal + guests + 0.3 * visitors),
		"leisure": 0.5 * (guests + 0.2 * visitors) + 0.1 * residents,
	}
	# Trafic : visiteurs en voiture, navetteurs, arrivées et départs des touristes, livraisons, habitants.
	var cars: float = visitors * clampf(float(ctx.get("car_share", 1.0)), 0.0, 1.0) / 2.5 + commuters / 1.3 \
			+ guests / 2.5 / 2.5 * 2.0 + 0.4 * float(buildings.size()) + 0.15 * residents
	var snowy: bool = bool(ctx.get("snowy", false))
	var road_cap: float = road * (SNOW_ROAD if snowy and not clearing else 1.0)
	var congestion: float = cars / maxf(1.0, road_cap)
	var cover: Dictionary = {}
	var unmet: Array[Dictionary] = []
	for n2: String in CityAttributes.NEEDS:
		var c: float = 1.0
		if n2 == "transport":
			c = clampf(1.0 / maxf(congestion, 0.01), 0.0, 1.0)
		elif float(demand[n2]) > 0.0:
			c = clampf(float(serve[n2]) / float(demand[n2]), 0.0, 1.0)
		cover[n2] = c
		if c < 0.8:
			unmet.append({"need": n2, "name": CityAttributes.NEED_NAMES[n2], "cover": c, "hint": NEED_HINT[n2]})

	# Population totale et palier.
	var total_tourists: float = guests
	var population: float = residents + seasonal + total_tourists
	var tier: int = 0
	for i2: int in TIERS.size():
		if population >= float(TIERS[i2]["pop"]) and _tier_ok(i2, town_hall, police, float(tourists["wealthy"]), int(ds["premium"])):
			tier = i2
	var nt: int = mini(tier + 1, TIERS.size() - 1)
	var next_need: String = "" if tier == TIERS.size() - 1 else _next_text(nt, population, town_hall, police, float(tourists["wealthy"]), int(ds["premium"]))

	# Effets sur la station.
	var attract: float = clampf(float(ds["ambience"]) * 1.2, -10.0, 35.0)
	var traffic_f: float = 1.0 - minf(0.2, maxf(0.0, congestion - 1.0) * 0.3)
	var reasons: Array[Dictionary] = _reasons(cover, demand, staffing, congestion, int(ds["conflicts"]), police,
			float(ds["ambience"]), rent, tier)
	var workers: Dictionary = {}
	for k4: String in jobs:
		workers[k4] = int(round(float(jobs[k4]) * staffing))
	var hints: Array[Dictionary] = []
	for cell: Dictionary in cells:
		if bool(cell["conflict"]):
			hints.append({"text": "Bruit", "xz": (cell["rect"] as Rect2).get_center()})
	var tax: float = float(TIERS[tier]["tax"]) * guests + (0.2 * residents if tier >= 1 else 0.0)
	return {
		"population": population, "residents": residents, "residents_target": residents_target,
		"seasonal": seasonal, "seasonal_target": seasonal_target, "seasonal_need": seasonal_need,
		"tourists": tourists, "guests": guests, "visitors": visitors,
		"jobs": jobs, "workers": workers, "total_jobs": total_jobs, "staffing": staffing,
		"local_workers": local_workers, "commuters": commuters, "unfilled": unfilled,
		"homes": homes, "staff_housing": staff_cap, "rent": rent, "pressure": pressure, "beds": beds,
		"serve": serve, "demand": demand, "cover": cover, "unmet": unmet,
		"cars": cars, "road_cap": road_cap, "congestion": congestion, "snow_clearing": clearing,
		"cells": cells, "districts": ds, "hints": hints,
		"tier": tier, "tier_name": TIERS[tier]["name"], "next_tier": next_need,
		"attract": attract, "demand_factor": float(TIERS[tier]["demand"]) * traffic_f,
		"capacity_factor": maxf(STAFF_FLOOR, staffing), "reasons": reasons, "tax": int(round(tax)),
		"town_hall": town_hall, "police": police,
	}


static func _tier_ok(i: int, town_hall: bool, police: bool, wealthy: float, premium: int) -> bool:
	match i:
		2:
			return town_hall
		3:
			return town_hall and police and (wealthy >= 20.0 or premium >= 2)
	return true


static func _next_text(i: int, population: float, town_hall: bool, police: bool, wealthy: float, premium: int) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var need: int = int(TIERS[i]["pop"])
	if population < float(need):
		parts.append("%d habitants et touristes (encore %d)" % [need, need - int(population)])
	if i >= 2 and not town_hall:
		parts.append("une mairie")
	if i >= 3 and not police:
		parts.append("une gendarmerie")
	if i >= 3 and wealthy < 20.0 and premium < 2:
		parts.append("une clientèle aisée (hôtels haut de gamme)")
	return "%s : %s" % [TIERS[i]["name"], ", ".join(parts)]


func _reasons(cover: Dictionary, demand: Dictionary, staffing: float, congestion: float, conflicts: int,
		police: bool, ambience: float, rent: int, tier: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n: String in ["admin", "commerce", "health", "safety", "leisure"]:
		var c: float = float(cover[n])
		if c < 0.8 and float(demand[n]) > float(BASE_SERVE[n]):
			var cap: int = 8 if n == "health" or n == "safety" else 5
			out.append({"text": "Ville en manque de %s : %s" % [NEED_LACK[n], NEED_HINT[n]],
				"points": -mini(cap, 1 + int((0.8 - c) * 12.0))})
	if staffing < 0.95:
		out.append({"text": "Personnel introuvable : il manque des logements saisonniers", "points": -mini(8, 1 + int((1.0 - staffing) * 30.0))})
	if congestion > 1.0:
		out.append({"text": "Bouchons sur la route de la station", "points": -mini(8, 1 + int((congestion - 1.0) * 10.0))})
	if conflicts > 0:
		var p: int = mini(5, conflicts)
		if police:
			p = maxi(1, p / 2)
		out.append({"text": "Bruit de l'après-ski près des logements", "points": -p})
	if rent > 18:
		out.append({"text": "Loyers trop chers pour les saisonniers (%d €/m²)" % rent, "points": -3})
	var neg: int = 0
	for r: Dictionary in out:
		neg += mini(0, int(r["points"]))
	if neg < -MAX_PENALTY:   # plafond : on réduit chaque plainte dans la même proportion
		for r2: Dictionary in out:
			r2["points"] = mini(-1, int(round(float(r2["points"]) * float(MAX_PENALTY) / float(-neg))))
	if ambience >= 8.0:
		out.append({"text": "Quartiers pleins de charme", "points": mini(6, int(ambience / 8.0))})
	if tier >= 2:
		out.append({"text": "Renommée : %s" % str(TIERS[tier]["name"]).to_lower(), "points": 2 * (tier - 1)})
	return out


# ---------------------------------------------------------------------------------------------
# Jour qui passe et sauvegarde
# ---------------------------------------------------------------------------------------------

## Fin de journée : la population se rapproche de sa cible, le palier est mis à jour.
## Renvoie {tier, tier_up (bool), tier_name, unlock, population, tax}.
func end_day(snap: Dictionary, visitors: float, guests: float) -> Dictionary:
	var r0: float = float(pop.get("residents", snap["residents_target"]))
	var s0: float = float(pop.get("seasonal", snap["seasonal_target"]))
	pop["residents"] = r0 + (float(snap["residents_target"]) - r0) * GROWTH
	pop["seasonal"] = s0 + (float(snap["seasonal_target"]) - s0) * GROWTH
	last_visitors = visitors
	last_guests = guests
	var tier: int = int(snap["tier"])
	var up: bool = tier > tier_max
	tier_max = maxi(tier_max, tier)
	return {"tier": tier, "tier_up": up, "tier_name": TIERS[tier]["name"], "unlock": TIERS[tier]["unlock"],
		"population": int(round(float(snap["population"]))), "tax": int(snap["tax"])}


func to_dict() -> Dictionary:
	return {"pop": pop.duplicate(), "tier_max": tier_max, "last_guests": last_guests, "last_visitors": last_visitors}


func load_dict(d: Dictionary) -> void:
	pop = {}
	var p: Variant = d.get("pop", {})
	if p is Dictionary:
		for k: Variant in p:
			pop[str(k)] = float((p as Dictionary)[k])
	tier_max = int(d.get("tier_max", 0))
	last_guests = float(d.get("last_guests", -1.0))
	last_visitors = float(d.get("last_visitors", -1.0))
