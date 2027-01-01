class_name Population
extends RefCounted
## Habitants du mode « Hameau », simulés en agrégé (aucun individu) : sept profils, leurs logements par standing,
## leurs emplois, leurs besoins et leur satisfaction. La ville (sim/city.gd) appelle evaluate() à chaque recalcul
## (lecture seule, sauf l'initialisation) et migrate() tous les six jours (arrivées et départs, effet sur les prix).
## Aucun hasard : tout se déduit de la partie. Seuls les effectifs par profil sont sauvegardés (clé « people »).

const T_LOW: int = 0
const T_MID: int = 1
const T_HIGH: int = 2
const TIER_NAMES: Array[String] = ["bas de gamme", "milieu de gamme", "haut de gamme"]
const TIER_SHORT: Array[String] = ["Bas de gamme", "Milieu de gamme", "Haut de gamme"]

## Besoins : identifiant, libellé.
const NEEDS: Array[Array] = [["logement", "Logement"], ["emploi", "Emploi"], ["ecole", "École"], ["sante", "Santé"],
	["commerces", "Commerces"], ["transports", "Transports"], ["loisirs", "Loisirs"], ["ski", "Domaine skiable"]]

## Profils. resident : compte parmi les habitants ; home : « res » (logement à l'année) ou « tour » (lit touristique) ;
## mix : part de la demande en bas / milieu / haut de gamme ; work : actifs par personne ; needs : poids des besoins.
const PROFILES: Array[Dictionary] = [
	{"id": "permanents", "name": "Résidents permanents", "short": "Permanents", "resident": true, "home": "res",
		"mix": [0.35, 0.5, 0.15], "work": 0.5, "rate": 0.10, "budget": "loyer jusqu'à 750 € par mois",
		"blurb": "Anciens du pays, retraités, artisans.",
		"needs": {"logement": 3.0, "emploi": 1.0, "sante": 2.0, "commerces": 2.0, "loisirs": 1.0}},
	{"id": "familles", "name": "Familles", "short": "Familles", "resident": true, "home": "res",
		"mix": [0.25, 0.55, 0.2], "work": 0.45, "rate": 0.08, "budget": "loyer jusqu'à 1 100 € par mois",
		"blurb": "Parents et enfants, s'installent pour de bon.",
		"needs": {"logement": 3.0, "emploi": 2.0, "ecole": 3.0, "sante": 1.5, "commerces": 1.0, "loisirs": 1.0}},
	{"id": "jeunes", "name": "Jeunes actifs", "short": "Jeunes actifs", "resident": true, "home": "res",
		"mix": [0.6, 0.35, 0.05], "work": 0.95, "rate": 0.14, "budget": "loyer jusqu'à 600 € par mois",
		"blurb": "Moniteurs, cuisiniers, employés : ils suivent le travail.",
		"needs": {"logement": 3.0, "emploi": 3.0, "transports": 1.5, "loisirs": 1.5, "commerces": 1.0}},
	{"id": "saisonniers", "name": "Saisonniers", "short": "Saisonniers", "resident": true, "home": "res",
		"mix": [0.85, 0.15, 0.0], "work": 1.0, "rate": 0.35, "budget": "loyer jusqu'à 420 € par mois",
		"blurb": "Arrivent en décembre, repartent en avril. Il faut les loger !",
		"needs": {"logement": 3.0, "emploi": 3.0, "transports": 1.5, "commerces": 0.5}},
	{"id": "secondaires", "name": "Résidences secondaires", "short": "Secondaires", "resident": false, "home": "res",
		"mix": [0.0, 0.55, 0.45], "work": 0.0, "rate": 0.06, "budget": "achat de 400 000 € et plus",
		"blurb": "Propriétaires qui viennent skier : ils achètent mais vivent ailleurs.",
		"needs": {"logement": 2.0, "ski": 2.0, "commerces": 1.0, "loisirs": 1.0}},
	{"id": "touristes", "name": "Touristes", "short": "Touristes", "resident": false, "home": "tour",
		"mix": [0.3, 0.6, 0.1], "work": 0.0, "rate": 1.0, "budget": "environ 110 € la nuit",
		"blurb": "Une semaine de ski ou de randonnée.",
		"needs": {"logement": 3.0, "ski": 3.0, "commerces": 1.5, "loisirs": 1.5, "transports": 0.5}},
	{"id": "premium", "name": "Clientèle premium", "short": "Premium", "resident": false, "home": "tour",
		"mix": [0.0, 0.1, 0.9], "work": 0.0, "rate": 1.0, "budget": "450 € la nuit et plus",
		"blurb": "Exigeante : suites, spa, bonnes tables.",
		"needs": {"logement": 3.0, "ski": 2.0, "loisirs": 2.0, "commerces": 1.0}},
]

## Emplois par lot (année, saison) et par équipement public ouvert.
const LOT_JOBS: Dictionary = {"commerce": [2.6, 1.4], "venue": [4.0, 4.0], "hotel": [9.0, 13.0], "ferme": [1.5, 0.0],
	"garage": [0.3, 0.0], "parking": [0.2, 0.0]}
const CIVIC_JOBS: Dictionary = {"mairie": 4.0, "ecole": 4.0, "poste": 2.0, "medical": 5.0, "pompiers": 3.0, "dechets": 2.0,
	"gare": 3.0, "tourisme": 3.0, "parc": 1.0, "fetes": 1.0}
## Lits touristiques par chambre d'hôtel et par place de logement loué aux vacanciers.
const HOTEL_BEDS: float = 84.0
const TOUR_PACK: float = 1.3

## Effectifs par profil (sauvegardés).
var count: Dictionary = {}

# ---- Recalculé à chaque evaluate() (non sauvegardé) -----------------------------------------------
var want: Dictionary = {}          ## effectif souhaité (avant logement)
var target: Dictionary = {}        ## effectif logeable
var sat: Dictionary = {}           ## satisfaction 0-1 par profil
var worst: Dictionary = {}         ## besoin le moins couvert par profil
var cover: Dictionary = {}         ## couverture 0-1 des besoins communs
var res_supply: Array[float] = [0.0, 0.0, 0.0]
var res_demand: Array[float] = [0.0, 0.0, 0.0]
var tour_supply: Array[float] = [0.0, 0.0, 0.0]
var tour_demand: Array[float] = [0.0, 0.0, 0.0]   ## pointe de l'hiver
var jobs_year: float = 0.0
var jobs_season: float = 0.0       ## emplois saisonniers ouverts ce mois-ci
var jobs_peak: float = 0.0         ## emplois saisonniers au cœur de l'hiver
var workers: float = 0.0
var unemployed: float = 0.0
var vacant_jobs: float = 0.0
var shops: int = 0
var venues: int = 0
var ski_cap: float = 0.0           ## lits recherchés au cœur de l'hiver
var d_people: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var d_sat: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var d_tension: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var d_missing: Array[String] = ["", "", "", "", ""]
var demand_res: float = 0.0
var demand_tour: float = 0.0
var demand_com: float = 0.0
var last_news_month: int = -1


static func profile(id: String) -> Dictionary:
	for p: Dictionary in PROFILES:
		if String(p["id"]) == id:
			return p
	return PROFILES[0]


static func need_name(id: String) -> String:
	for n: Array in NEEDS:
		if String(n[0]) == id:
			return String(n[1])
	return id


static func tier_of(standing: int) -> int:
	if standing <= 2:
		return T_LOW
	if standing >= 4:
		return T_HIGH
	return T_MID


## Part d'un logement occupée à l'année (le reste est loué aux vacanciers ou occupé en saison).
static func res_share(l: Lot, district: String) -> float:
	if l.owner == 0:
		if l.rent_mode == "annee":
			return 1.0
		return 0.0   # loué à la semaine (lits touristiques) ou vide
	var front: bool = district == "front"
	match l.kind:
		"ferme":
			return 1.0
		"studio":
			return 0.9
		"chalet", "chalet_luxe":
			return 0.5 if front else 0.75
		"t2", "t3":
			return 0.6 if front else 0.85
	return 0.3 if front else 0.5   # duplex, penthouse


func get_count(id: String) -> float:
	return float(count.get(id, 0.0))


func residents() -> int:
	var n: float = 0.0
	for p: Dictionary in PROFILES:
		if bool(p["resident"]):
			n += get_count(String(p["id"]))
	return int(round(n))


## Satisfaction moyenne des habitants (pondérée par l'effectif), 0-1.
func resident_sat() -> float:
	var n: float = 0.0
	var s: float = 0.0
	for p: Dictionary in PROFILES:
		if bool(p["resident"]):
			var k: float = get_count(String(p["id"]))
			n += k
			s += k * float(sat.get(String(p["id"]), 0.5))
	return s / n if n > 0.0 else 0.5


static func mood_word(s: float) -> String:
	if s >= 0.75:
		return "ravis"
	if s >= 0.6:
		return "contents"
	if s >= 0.45:
		return "mitigés"
	return "mécontents"


# =============================================================================================
# Calcul
# =============================================================================================

## Recalcule offre, emplois, souhaits, besoins, satisfaction et demandes. Ne change que les chiffres affichés
## (et initialise les effectifs d'une ville qui n'en a pas encore : nouvelle partie ou ancienne sauvegarde).
func evaluate(c: City, g: Game) -> void:
	_supply_and_jobs(c, g)
	_wants(c, g)
	_house()
	_needs(c, g)
	var fresh: bool = count.is_empty()
	if fresh:
		for p: Dictionary in PROFILES:
			count[String(p["id"])] = float(target[String(p["id"])])
	# Les vacanciers ne s'installent pas : leur nombre suit la saison et les lits.
	for id: String in ["touristes", "premium"]:
		count[id] = float(target[id])
	_employment()
	_satisfaction()
	if fresh:
		_employment()
		_satisfaction()
	_districts(c, g)
	_demands(c)


func _supply_and_jobs(c: City, g: Game) -> void:
	res_supply = [0.0, 0.0, 0.0]
	tour_supply = [0.0, 0.0, 0.0]
	d_people = [0.0, 0.0, 0.0, 0.0, 0.0]
	jobs_year = 2.0     # téléski et ferme communale
	jobs_peak = 4.0
	shops = 0
	venues = 0
	for b: Building in g.buildings:
		if b.lots.is_empty():
			if b.kind == "site":
				jobs_year += 3.0   # chantier : maçons, charpentiers
			continue
		var di: int = Catalog.district_index(b.district)
		for id: int in b.lots:
			var l: Lot = g.lots[id]
			var t: int = tier_of(l.standing)
			var places: float = float(City.PEOPLE.get(l.kind, 0.0))
			if l.kind == "hotel":
				tour_supply[t] += HOTEL_BEDS
			elif places > 0.0:
				var f: float = res_share(l, b.district)
				res_supply[t] += places * f
				d_people[di] += places * f
				if l.owner != 0 or l.rent_mode in ["saison", "luxe"]:
					tour_supply[t] += places * (1.0 - f) * TOUR_PACK
			var lj: Array = LOT_JOBS.get(l.kind, [0.0, 0.0]) as Array
			jobs_year += float(lj[0])
			jobs_peak += float(lj[1])
			if l.kind == "commerce" or l.kind == "venue":
				shops += 1
			if l.kind == "venue":
				venues += 1
	for id2: String in c.civic_types():
		if not Firms.is_firm(id2):
			jobs_year += float(CIVIC_JOBS.get(id2, 1.0))
	jobs_year += c.firm_jobs
	jobs_year += 1.5 * float(c.lines.size())
	# Les lits touristiques font travailler : ménage, accueil, école de ski, location de matériel.
	var beds: float = tour_supply[0] + tour_supply[1] + tour_supply[2]
	jobs_year += beds * 0.03
	jobs_peak += beds * 0.09
	if c.has_method("ski_jobs"):
		jobs_peak += float(c.call("ski_jobs"))
	jobs_season = jobs_peak * clampf(g.season_demand(g.month_index()) / 0.8, 0.05, 1.0)


func _wants(c: City, g: Game) -> void:
	var fa: float = 0.55 + g.attract / 100.0
	var dv: float = 0.0   # envie de s'installer apportée par les équipements (école, médical, parc...)
	var dt: float = 0.0   # touristes attirés par les équipements (office de tourisme, gare...)
	for id: String in c.civic_types():
		dv += float(City.item(id).get("res", 0.0))
		dt += float(City.item(id).get("tour", 0.0))
	var places: float = float(c._places())
	# Envie de vivre ici sans y travailler (télétravail, retraite, emploi dans la vallée) : rang, places, équipements.
	var base: float = (60.0 + 60.0 * float(c.tier) + 6.0 * places + 160.0 * dv) * fa
	var j: float = jobs_year
	var school: float = 1.0 if c.has_civic("ecole") else 0.6
	want["permanents"] = 0.25 * j / 0.5 + base * 0.55
	want["familles"] = (0.35 * j / 0.45 + base * 0.3) * school
	want["jeunes"] = 0.40 * j / 0.95 + base * 0.15
	want["saisonniers"] = jobs_season
	ski_cap = (150.0 + 90.0 * float(c.tier) + 25.0 * places) * fa * (1.0 + 0.5 * dt)
	if c.has_method("ski_capacity"):
		ski_cap += float(c.call("ski_capacity")) * fa
	ski_cap *= float(Region.PLACES[g.place]["tour"]) * (1.0 + g.group_tour + g.life.tour(g) + g.empire.tour())
	for who: String in ["permanents", "familles", "jeunes"]:
		want[who] = float(want[who]) * float(Region.PLACES[g.place]["res"])
	want["secondaires"] = ((0.06 + 0.05 * float(c.tier)) * ski_cap + 10.0 * float(c.tier)) * fa
	var sd: float = g.season_demand(g.month_index())
	var prem: float = 0.12 * clampf(g.attract / 50.0, 0.5, 1.6)
	want["touristes"] = ski_cap * sd * (1.0 - prem)
	want["premium"] = ski_cap * sd * prem
	# Demande touristique de pointe (pour les promoteurs et les conseils).
	for t: int in 3:
		tour_demand[t] = ski_cap * ((1.0 - prem) * float((profile("touristes")["mix"] as Array)[t]) + prem * float((profile("premium")["mix"] as Array)[t]))


## Répartit les logements par standing entre les profils (débordement possible d'un cran vers le standing voisin).
func _house() -> void:
	for home: String in ["res", "tour"]:
		var supply: Array[float] = res_supply if home == "res" else tour_supply
		var ids: Array[String] = []
		for p: Dictionary in PROFILES:
			if String(p["home"]) == home:
				ids.append(String(p["id"]))
		var dem: Array[float] = [0.0, 0.0, 0.0]
		var asked: Dictionary = {}
		for id: String in ids:
			var mix: Array = profile(id)["mix"] as Array
			var row: Array[float] = []
			for t: int in 3:
				var a: float = float(want[id]) * float(mix[t])
				row.append(a)
				dem[t] += a
			asked[id] = row
		if home == "res":
			res_demand = dem.duplicate()
		var got: Dictionary = {}
		var left: Array[float] = [0.0, 0.0, 0.0]
		var short: Array[float] = [0.0, 0.0, 0.0]
		for id2: String in ids:
			got[id2] = 0.0
		for t2: int in 3:
			var r: float = minf(1.0, supply[t2] / dem[t2]) if dem[t2] > 0.0 else 1.0
			for id3: String in ids:
				got[id3] = float(got[id3]) + float((asked[id3] as Array)[t2]) * r
			left[t2] = maxf(0.0, supply[t2] - dem[t2])
			short[t2] = maxf(0.0, dem[t2] - supply[t2])
		# Débordement : la moitié des ménages sans logement prend un standing voisin libre.
		for t3: int in 3:
			if short[t3] <= 0.0:
				continue
			for adj: int in [t3 - 1, t3 + 1]:
				if adj < 0 or adj > 2 or left[adj] <= 0.0:
					continue
				var mv: float = minf(short[t3] * 0.5, left[adj])
				if mv <= 0.0:
					continue
				for id4: String in ids:
					var part: float = float((asked[id4] as Array)[t3]) / dem[t3]
					got[id4] = float(got[id4]) + mv * part
				left[adj] -= mv
				short[t3] -= mv
		for id5: String in ids:
			target[id5] = minf(float(got[id5]), float(want[id5]))


func _needs(c: City, g: Game) -> void:
	var pop: float = 0.0
	for id: String in ["permanents", "familles", "jeunes", "saisonniers"]:
		pop += get_count(id)
	var visitors: float = float(target.get("touristes", 0.0)) + float(target.get("premium", 0.0))
	cover["ecole"] = c.coverage(g, "ecole") if c.has_civic("ecole") else 0.0
	cover["sante"] = c.coverage(g, "medical") if c.has_civic("medical") else 0.15
	cover["commerces"] = clampf((float(shops) * 45.0 + 12.0) / maxf(1.0, pop + 0.5 * visitors + 0.3 * get_count("secondaires")), 0.0, 1.0)
	var tr: float = 0.35 + 0.2 * minf(2.0, float(c.lines.size())) + (0.15 if c.has_civic("gare") else 0.0) + (0.2 if c.rail_open() else 0.0)
	cover["transports"] = clampf(tr, 0.0, 1.0)
	var lo: float = 0.25 + 0.12 * float(c._places()) + 0.07 * float(venues)
	lo += (0.15 if c.has_civic("parc") else 0.0) + (0.15 if c.has_civic("fetes") else 0.0) + g.life.fun
	cover["loisirs"] = clampf(lo, 0.0, 1.0)
	var sk: float = 0.55 + 0.1 * float(c.tier)
	if c.has_method("ski_quality"):
		sk = float(c.call("ski_quality"))
	cover["ski"] = clampf(sk, 0.0, 1.0)


func _employment() -> void:
	var w: float = 0.0
	for id: String in ["permanents", "familles", "jeunes"]:
		w += get_count(id) * float(profile(id)["work"])
	var season_w: float = get_count("saisonniers")
	workers = w + season_w
	# Les permanents prennent les emplois à l'année, les saisonniers ceux de la saison ; les surplus se croisent.
	var free_year: float = jobs_year - w
	var free_season: float = jobs_season - season_w
	unemployed = maxf(0.0, -free_year - maxf(0.0, free_season)) + maxf(0.0, -free_season - maxf(0.0, free_year))
	vacant_jobs = maxf(0.0, jobs_year + jobs_season - workers)


## Couverture d'un besoin pour un profil (logement et emploi dépendent du profil).
func need_cover(id: String, need: String) -> float:
	match need:
		"logement":
			var wn: float = float(want.get(id, 0.0))
			return clampf(float(target.get(id, 0.0)) / wn, 0.0, 1.0) if wn > 0.5 else 1.0
		"emploi":
			if id == "saisonniers":
				var s: float = get_count("saisonniers")
				return clampf(jobs_season / s, 0.0, 1.0) if s > 0.5 else 1.0
			var w: float = workers - get_count("saisonniers")
			return clampf(1.0 - maxf(0.0, w - jobs_year) / w, 0.0, 1.0) if w > 0.5 else 1.0
	return float(cover.get(need, 1.0))


func _satisfaction() -> void:
	for p: Dictionary in PROFILES:
		var id: String = String(p["id"])
		var nd: Dictionary = p["needs"]
		var tot: float = 0.0
		var s: float = 0.0
		var low: float = 2.0
		var low_id: String = ""
		for k: Variant in nd:
			var cv: float = need_cover(id, String(k))
			var wt: float = float(nd[k])
			tot += wt
			s += wt * cv
			if cv < low - 0.001 or (absf(cv - low) < 0.001 and wt > float(nd.get(low_id, 0.0))):
				low = cv
				low_id = String(k)
		sat[id] = s / maxf(0.001, tot)
		worst[id] = low_id if low < 0.85 else ""


## Habitants, satisfaction, tension et manque principal par quartier (pour les calques de la carte).
func _districts(c: City, g: Game) -> void:
	var occ: Array[float] = [0.0, 0.0, 0.0]
	for t: int in 3:
		occ[t] = minf(1.0, res_demand[t] / res_supply[t]) if res_supply[t] > 0.0 else 0.0
	var res_total: float = 0.0
	for id: String in ["permanents", "familles", "jeunes", "saisonniers"]:
		res_total += get_count(id)
	var occupied: float = maxf(1.0, res_supply[0] * occ[0] + res_supply[1] * occ[1] + res_supply[2] * occ[2])
	var cap: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	var mix: Array[Array] = [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	var svc: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	var nb: Array[int] = [0, 0, 0, 0, 0]
	var miss: Array[Dictionary] = [{}, {}, {}, {}, {}]
	for b: Building in g.buildings:
		if b.lots.is_empty():
			continue
		var di: int = Catalog.district_index(b.district)
		var p: int = City.parcel_at(b.x, b.z)
		var homes: float = 0.0
		for id2: int in b.lots:
			var l: Lot = g.lots[id2]
			var pl: float = float(City.PEOPLE.get(l.kind, 0.0)) * res_share(l, b.district)
			var t2: int = tier_of(l.standing)
			homes += pl * occ[t2]
			(mix[di] as Array)[t2] = float((mix[di] as Array)[t2]) + pl
		cap[di] += homes
		if homes <= 0.0 or p < 0:
			continue
		# Services à portée de la maison : école, médecin, navette ou avenue, parc ou place voisine.
		var local: Dictionary = {"ecole": c.covered("ecole", p), "sante": c.covered("medical", p),
			"transports": c.served_by_line(p) or c.on_avenue(p), "loisirs": c.covered("parc", p) or c.covered("fetes", p) or _near_place(c, p) or c.charm(p) > 0}
		var ok: int = 0
		for k: Variant in local:
			if bool(local[k]):
				ok += 1
			else:
				miss[di][k] = float((miss[di] as Dictionary).get(k, 0.0)) + homes
		svc[di] += float(ok) / 4.0 * homes
		nb[di] += 1
	var gs: float = resident_sat()
	var t_res: Array[float] = [0.0, 0.0, 0.0]
	for t3: int in 3:
		t_res[t3] = clampf((res_demand[t3] - res_supply[t3]) / maxf(6.0, res_supply[t3]), -1.0, 1.0)
	var beds: float = tour_supply[0] + tour_supply[1] + tour_supply[2]
	var t_tour: float = clampf((ski_cap - beds) / maxf(60.0, beds), -1.0, 1.0)
	for di2: int in 5:
		d_people[di2] = cap[di2] / occupied * res_total
		var local_s: float = svc[di2] / cap[di2] if cap[di2] > 0.0 else 0.0
		d_sat[di2] = clampf(0.6 * gs + 0.4 * local_s, 0.0, 1.0) if cap[di2] > 0.0 else 0.0
		var m: Array = mix[di2]
		var tot: float = float(m[0]) + float(m[1]) + float(m[2])
		var tr: float = 0.0
		if tot > 0.0:
			for t4: int in 3:
				tr += t_res[t4] * float(m[t4]) / tot
		var ski: float = float(Catalog.DISTRICTS[di2]["ski"])
		d_tension[di2] = clampf(0.65 * tr + 0.35 * t_tour * ski, -1.0, 1.0)
		var best: String = ""
		var bv: float = 0.0
		for k2: Variant in (miss[di2] as Dictionary):
			if float(miss[di2][k2]) > bv:
				bv = float(miss[di2][k2])
				best = String(k2)
		d_missing[di2] = best if cap[di2] > 0.0 and bv > cap[di2] * 0.3 else ""


static func _near_place(c: City, p: int) -> bool:
	for q: int in c._neighbors(p):
		if c.feature[q] == City.F_PLACE:
			return true
	return c.feature[p] == City.F_PLACE


## Demandes de -1 à 1 pour les promoteurs : logements, commerces, hébergements touristiques.
func _demands(c: City) -> void:
	var unmet: float = 0.0
	var vacant: float = 0.0
	var supply: float = 0.0
	for t: int in 3:
		unmet += maxf(0.0, res_demand[t] - res_supply[t])
		vacant += maxf(0.0, res_supply[t] - res_demand[t])
		supply += res_supply[t]
	demand_res = clampf((unmet - 0.5 * vacant) / maxf(24.0, 0.3 * supply), -1.0, 1.0)
	var beds: float = tour_supply[0] + tour_supply[1] + tour_supply[2]
	demand_tour = clampf((ski_cap - beds) / maxf(60.0, beds * 0.6), -1.0, 1.0)
	var pop: float = float(residents())
	demand_com = clampf(((pop + beds * 0.4 + 0.3 * get_count("secondaires")) / 32.0 - float(shops)) / maxf(2.0, float(shops) + 1.0), -1.0, 1.0)
	# Des postes vacants attirent aussi des habitants (si on peut les loger).
	if vacant_jobs > 6.0:
		demand_res = clampf(demand_res + minf(0.3, vacant_jobs / 100.0), -1.0, 1.0)


## Tension par standing (-1 : beaucoup de logements vides, 1 : pénurie), logements à l'année.
func tier_tension(t: int) -> float:
	return clampf((res_demand[t] - res_supply[t]) / maxf(6.0, res_supply[t]), -1.0, 1.0)


func tier_vacancy(t: int) -> float:
	return clampf((res_supply[t] - res_demand[t]) / res_supply[t], 0.0, 1.0) if res_supply[t] > 0.0 else 0.0


func tour_tension(t: int) -> float:
	return clampf((tour_demand[t] - tour_supply[t]) / maxf(20.0, tour_supply[t]), -1.0, 1.0)


func unhoused(id: String) -> int:
	return maxi(0, int(round(float(want.get(id, 0.0)) - float(target.get(id, 0.0)))))


# =============================================================================================
# Évolution (tous les six jours)
# =============================================================================================

## Arrivées et départs selon le logement et la satisfaction ; la tension des quartiers pousse les prix.
func migrate(c: City, g: Game) -> void:
	evaluate(c, g)
	for p: Dictionary in PROFILES:
		var id: String = String(p["id"])
		if String(p["home"]) == "tour":
			continue
		var s: float = float(sat.get(id, 0.5))
		var goal: float = float(target[id]) * clampf(0.7 + 0.45 * s, 0.7, 1.0)
		var now: float = get_count(id)
		var rate: float = float(p["rate"])
		count[id] = maxf(0.0, now + (goal - now) * rate)
	for i: int in mini(5, g.district_boost.size()):
		g.district_boost[i] = clampf(g.district_boost[i] + 0.003 * d_tension[i], -0.2, 0.3)
	evaluate(c, g)
	_season_news(c, g)


func _season_news(c: City, g: Game) -> void:
	var m: int = g.month_index()
	if g.day_of_month() > 6 or m == last_news_month:
		return
	if m == 11:
		last_news_month = m
		var homeless: int = unhoused("saisonniers")
		if homeless >= 5:
			g.push_news("Les saisonniers arrivent : %d n'ont pas de logement. Un petit immeuble de studios les accueillerait." % homeless, "bad")
		elif get_count("saisonniers") >= 5.0:
			g.push_news("Les saisonniers arrivent pour l'hiver : %d logés aux %s." % [int(get_count("saisonniers")), g.city_name()], "info")
	elif m == 4 and get_count("saisonniers") >= 5.0:
		last_news_month = m
		g.push_news("Fin de saison : les saisonniers repartent, les logements bon marché se libèrent.", "info")


# =============================================================================================
# Conseils concrets (les plus urgents d'abord)
# =============================================================================================

func advice(c: City) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hs: int = unhoused("saisonniers")
	if hs >= 5:
		out.append({"sev": 3.0 + float(hs) / 20.0, "need": "logement", "text": "%d saisonniers sans logement : bâtissez un petit immeuble (studios bon marché) ou louez vos studios à l'année." % hs})
	if vacant_jobs >= 5.0:
		out.append({"sev": 2.0 + vacant_jobs / 25.0, "need": "emploi", "text": "%d postes non pourvus : il manque des logements bon marché pour les jeunes actifs. Zonez du résidentiel près des commerces." % int(vacant_jobs)})
	if unemployed >= 6.0:
		out.append({"sev": 2.5 + unemployed / 20.0, "need": "emploi", "text": "%d habitants cherchent du travail : un commerce, un hôtel ou un équipement public crée des emplois." % int(unemployed)})
	if not c.has_civic("ecole", false) and get_count("familles") + float(want.get("familles", 0.0)) > 10.0:
		out.append({"sev": 2.6, "need": "ecole", "text": "Les familles hésitent à s'installer : il n'y a pas d'école. Bâtissez-en une (Bâtir, Services)."})
	elif c.has_civic("ecole") and float(cover.get("ecole", 1.0)) < 0.6:
		out.append({"sev": 1.6, "need": "ecole", "text": "L'école est loin de nombreuses maisons : une deuxième école dans les nouveaux quartiers."})
	if not c.has_civic("medical", false) and residents() > 60:
		out.append({"sev": 2.2, "need": "sante", "text": "Pas de médecin au village : un centre médical rassure familles et retraités."})
	for t: int in [T_HIGH, T_MID, T_LOW]:
		var short: float = res_demand[t] - res_supply[t]
		if t == T_LOW and hs >= 5:
			short -= float(hs)   # les saisonniers ont déjà leur conseil
		if short >= 6.0:
			var who: String = ["jeunes actifs et ménages modestes", "familles", "acheteurs aisés"][t]
			var what: String = ["un petit immeuble de studios", "des chalets ou un petit immeuble", "une résidence (grands appartements, penthouse)"][t]
			out.append({"sev": 1.8 + short / 30.0, "need": "logement", "text": "Logements %s introuvables : %d %s cherchent. Construisez %s, les loyers montent." % [TIER_NAMES[t], int(short), who, what]})
		elif tier_vacancy(t) > 0.25 and res_supply[t] > 12.0:
			out.append({"sev": 1.2, "need": "logement", "text": "Trop de logements %s vides (%d %%) : les loyers baissent. Visez un autre standing." % [TIER_NAMES[t], int(tier_vacancy(t) * 100.0)]})
	var beds: float = tour_supply[0] + tour_supply[1] + tour_supply[2]
	if ski_cap - beds > 30.0:
		out.append({"sev": 1.7 + (ski_cap - beds) / 150.0, "need": "logement", "text": "%d skieurs repartent faute de lits en hiver : une résidence ou un hôtel près du télésiège se remplira." % int(ski_cap - beds)})
	if tour_tension(T_HIGH) > 0.3 and tour_demand[T_HIGH] - tour_supply[T_HIGH] > 10.0:
		out.append({"sev": 1.5, "need": "logement", "text": "La clientèle premium ne trouve pas de suites : un hôtel ou un penthouse haut de gamme."})
	if float(cover.get("commerces", 1.0)) < 0.6:
		out.append({"sev": 1.9, "need": "commerces", "text": "Les habitants font leurs courses dans la vallée : zonez des commerces ou ouvrez une boutique."})
	if float(cover.get("loisirs", 1.0)) < 0.5:
		out.append({"sev": 1.1, "need": "loisirs", "text": "Peu de loisirs : une place publique ou un parc rendra les habitants plus heureux."})
	if c.lines.is_empty() and get_count("saisonniers") + get_count("jeunes") > 40.0:
		out.append({"sev": 1.3, "need": "transports", "text": "Saisonniers et jeunes actifs n'ont pas tous de voiture : ouvrez une ligne de navette (outil Navette)."})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["sev"]) > float(b["sev"]))
	return out


## Ce qui manque le plus, en deux ou trois mots (bandeau du mode Construire).
func short_need(c: City) -> String:
	var adv: Array[Dictionary] = advice(c)
	if adv.is_empty():
		return "Ville équilibrée"
	var a: Dictionary = adv[0]
	var t: String = String(a["text"])
	match String(a["need"]):
		"logement":
			if t.contains("saisonniers") or t.contains("bas de gamme"):
				return "Manque : studios"
			if t.contains("skieurs") or t.contains("suites"):
				return "Manque : lits touristes"
			if t.contains("haut de gamme"):
				return "Manque : haut de gamme"
			if t.contains("vides"):
				return "Logements vides"
			return "Manque : logements"
		"emploi":
			return "Manque : bras" if vacant_jobs >= unemployed else "Manque : emplois"
		"ecole":
			return "Manque : école"
		"sante":
			return "Manque : médecin"
		"commerces":
			return "Manque : commerces"
		"loisirs":
			return "Manque : loisirs"
		"transports":
			return "Manque : navette"
	return "Ville équilibrée"


# =============================================================================================
# Sauvegarde (clé optionnelle « people » de la ville)
# =============================================================================================

func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in count:
		out[String(k)] = snappedf(float(count[k]), 0.01)
	return {"count": out, "news": last_news_month}


static func from_dict(d: Dictionary) -> Population:
	var p: Population = Population.new()
	var cd: Dictionary = d.get("count", {}) as Dictionary
	for pr: Dictionary in PROFILES:
		var id: String = String(pr["id"])
		if cd.has(id):
			p.count[id] = maxf(0.0, float(cd[id]))
	if p.count.size() < PROFILES.size():
		p.count.clear()   # incomplet : on repart de l'équilibre
	p.last_news_month = int(d.get("news", -1))
	return p
