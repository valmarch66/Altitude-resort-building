class_name Promo
extends RefCounted
## Promotion immobilière du Hameau : projet composé (standing, étages, façade), vente sur plan (VEFA), surélévation et
## démolition d'un immeuble entier. Fonctions pures sur Game et City ; l'état vit dans les chantiers de City (`sites`) et
## dans `City.raises`.
##
## Projet (« spec ») : {standing 2-5, floors, facade 0-3, sale, price, wide = deux parcelles réunies}. Un projet vide garde les réglages du catalogue.

const COMPOSABLE: Array[String] = ["chalet", "chalet_luxe", "immeuble", "residence", "hotel", "commerce"]
const SELLABLE: Array[String] = ["chalet", "chalet_luxe", "immeuble", "residence"]
## Grands programmes sur deux parcelles voisines : deux ailes et un corps central, deux fois plus de lots, un chantier
## mutualisé un peu moins cher. La largeur du bâtiment sert de marque (aucune clé de sauvegarde en plus).
const WIDE: Array[String] = ["immeuble", "residence", "hotel"]
const WIDE_W: float = 40.0
const WIDE_COST: float = 1.86
const WIDE_DAYS: float = 1.25
## Coût de construction selon le standing. La valeur suit de près (Catalog.STANDING_MULT) : monter en gamme ne paie
## vraiment que si la clientèle existe.
const STANDING_COST: Dictionary = {2: 0.86, 3: 1.0, 4: 1.22, 5: 1.52}
## Hauteur permise selon le rang de la ville (hameau, village, commune, station).
const MAX_FLOORS: Dictionary = {"immeuble": [3, 4, 5, 5], "residence": [4, 4, 5, 5], "hotel": [4, 4, 5, 5]}
const MIN_FLOORS: Dictionary = {"immeuble": 2, "residence": 4, "hotel": 3}
## Grille de prix de la vente sur plan (part de la valeur estimée).
const PRICES: Array[Array] = [[0.90, "Lancement"], [0.96, "Marché"], [1.03, "Ambitieux"]]
const SALE_DOWN: float = 0.25        ## apport exigé pour un programme vendu sur plan
const SALE_DEPOSIT: float = 0.30     ## acompte de l'acquéreur, bloqué pour payer le chantier
const SALE_FEE: float = 0.05         ## commercialisation et garantie d'achèvement
const LAUNCH_SHARE: float = 0.4      ## part des lots à réserver avant que la banque ne débloque le chantier
const SALE_PACE: float = 0.02        ## chance de réservation par lot et par jour, au prix du marché
const DROP_FEE: float = 0.03         ## études perdues si l'on abandonne pendant la commercialisation
const RAISE_EXTRA: float = 1.25      ## surcoût d'une surélévation sur un étage construit d'un coup
const WRECK_COST: int = 90           ## démolition, au m²


# =============================================================================================
# Projet
# =============================================================================================

static func max_floors(c: City, id: String) -> int:
	if not MAX_FLOORS.has(id):
		return int(City.item(id)["floors"])
	return int((MAX_FLOORS[id] as Array)[clampi(c.tier, 0, 3)])


static func min_floors(id: String) -> int:
	return int(MIN_FLOORS.get(id, int(City.item(id)["floors"])))


static func default_spec(id: String) -> Dictionary:
	return {"standing": 5 if id == "chalet_luxe" else 3, "floors": int(City.item(id)["floors"]), "facade": 0, "sale": false, "price": 0.96, "wide": false}


## Projet remis dans les bornes permises (rang de la ville, type de bâtiment).
static func clean(c: City, id: String, spec: Dictionary) -> Dictionary:
	if spec.is_empty() or not COMPOSABLE.has(id):
		return {}
	var d: Dictionary = default_spec(id)
	d.merge(spec, true)
	d["standing"] = clampi(int(d["standing"]), 4 if id == "chalet_luxe" else 2, 5)
	d["floors"] = clampi(int(d["floors"]), min_floors(id), max_floors(c, id))
	d["facade"] = clampi(int(d["facade"]), 0, 3)
	d["sale"] = bool(d["sale"]) and SELLABLE.has(id)
	d["wide"] = bool(d["wide"]) and WIDE.has(id)
	d["price"] = clampf(float(d["price"]), 0.8, 1.1)
	return d


## Fiche du catalogue ajustée au projet : coût, étages, durée, loyer attendu.
static func item_for(id: String, spec: Dictionary) -> Dictionary:
	var it: Dictionary = City.item(id).duplicate()
	if spec.is_empty():
		return it
	var st: int = int(spec["standing"])
	var ref: int = int(default_spec(id)["standing"])
	var f0: float = float(it["floors"])
	var f: float = float(int(spec["floors"]))
	# Fondations et toit pèsent un quart du prix ; chaque étage au-delà du gabarit de base coûte un peu plus cher.
	var tall: float = 0.25 + 0.75 * f / f0 + 0.10 * maxf(0.0, f - f0)
	var gamme: float = float(STANDING_COST[st]) / float(STANDING_COST[ref])
	var wide: bool = bool(spec.get("wide", false))
	it["cost"] = int(round(float(int(it["cost"])) * tall * gamme * (WIDE_COST if wide else 1.0) / 5000.0)) * 5000
	it["rent"] = int(float(int(it.get("rent", 0))) * f / f0 * Catalog.STANDING_MULT[st] / Catalog.STANDING_MULT[ref])
	it["days"] = int(it["days"]) + int(maxf(0.0, f - f0)) * 8 + maxi(0, st - ref) * 6
	it["floors"] = int(f)
	if wide:
		it["rent"] = int(it["rent"]) * 2
		it["days"] = int(round(float(int(it["days"])) * WIDE_DAYS))
		it["w"] = WIDE_W
		it["name"] = String({"immeuble": "Grand immeuble", "residence": "Grande résidence", "hotel": "Grand hôtel"}[id])
	return it


static func is_wide(b: Building) -> bool:
	return absf(b.w - WIDE_W) < 0.05 and b.kind in WIDE


## Tirage propre à la parcelle : l'aperçu montre exactement les lots qui seront livrés.
static func seed_for(p: int, id: String) -> int:
	return int(SimRng.hash2(p, COMPOSABLE.find(id), 977)) & 0x7FFFFFFF


## Crée les lots d'un bâtiment livré.
static func make_lots(g: Game, b: Building, id: String, rng: SimRng, spec: Dictionary) -> void:
	match id:
		"chalet":
			WorldGen._add_lot(g, b, "chalet", "Chalet entier", rng, 3, 100.0, 100.0, 1, 1, 1.0)
		"garage":
			for i: int in 5:
				WorldGen._add_lot(g, b, "garage", "Box %d" % (i + 1), rng, 3, 100.0, 100.0, 2, 2, 1.0)
		"parking":
			for i2: int in 10:
				WorldGen._add_lot(g, b, "parking", "Place %d" % (i2 + 1), rng, 3, 100.0, 100.0, 2, 2, 1.0)
		_:
			if is_wide(b) and id != "hotel":
				b.w = float(City.item(id)["w"])
				for wing: String in ["Aile A", "Aile B"]:
					var from: int = b.lots.size()
					WorldGen._make_lots(g, b, rng)
					for q: int in range(from, b.lots.size()):
						g.lots[b.lots[q]].label = wing + " · " + g.lots[b.lots[q]].label
				b.w = WIDE_W
			else:
				WorldGen._make_lots(g, b, rng)
	# Programmes neufs plus compacts que les bâtisses anciennes.
	var lot0: Lot = g.lots[b.lots[0]]
	match id:
		"chalet":
			lot0.surface = rng.range_int(90, 110)
		"chalet_luxe":
			lot0.surface = rng.range_int(230, 270)
		"hotel":
			lot0.surface = int(float(rng.range_int(860, 1000)) * float(b.floors) / 4.0) * (2 if is_wide(b) else 1)
			lot0.label = "Hôtel entier (%d chambres)" % Game.hotel_rooms(lot0)
	var door: int = 0
	for i3: int in b.lots.size():
		var l: Lot = g.lots[b.lots[i3]]
		# Projet composé : un plan d'architecte régulier (un trois-pièces et un deux-pièces par palier), pas un tirage.
		if not spec.is_empty() and id in ["immeuble", "residence"]:
			match l.kind:
				"commerce":
					l.surface = rng.range_int(92, 116)
				"duplex":
					l.surface = rng.range_int(90, 104)
				"penthouse":
					l.surface = rng.range_int(132, 156)
				_:
					l.kind = "t3" if door % 2 == 0 else "t2"
					l.surface = rng.range_int(54, 64) if door % 2 == 0 else rng.range_int(35, 43)
					door += 1
		l.condition = 100.0
		l.dpe = 1
		l.is_new = true
		if not spec.is_empty():
			var top: bool = l.kind in ["duplex", "penthouse"]
			l.standing = clampi(int(spec["standing"]) + (1 if top else 0), 1, 5)
			l.dpe = 0 if int(spec["standing"]) >= 5 else 1


## Ce que donnerait le projet sur cette parcelle : {lots: [{kind, label, surface, standing, value, rent}], value, rent}.
static func preview(g: Game, id: String, p: int, spec: Dictionary) -> Dictionary:
	var it: Dictionary = item_for(id, spec)
	var c: Vector2 = City.center(p)
	var b: Building = Building.new()
	b.id = g.buildings.size()
	b.kind = String(it["kind"])
	b.district = City.district_at(c)
	b.floors = int(it["floors"])
	b.w = float(it["w"])
	b.d = float(it["d"])
	var n0: int = g.lots.size()
	g.buildings.append(b)
	make_lots(g, b, id, SimRng.new(seed_for(p, id)), spec)
	var boost: float = 1.0 + g.city.service_bonus(p)
	var out: Dictionary = {"lots": [], "value": 0, "rent": 0}
	for lid: int in b.lots:
		var l: Lot = g.lots[lid]
		l.quality *= boost
		var best: int = 0
		for m: String in g.rent_modes(l):
			best = maxi(best, g.est_month_rent(l, m, g.fair_month(l) if m == "annee" else g.fair_week(l, m)))
		var v: int = g.value_of(l)
		(out["lots"] as Array).append({"kind": l.kind, "label": l.label, "surface": l.surface, "standing": l.standing, "value": v, "rent": best})
		out["value"] = int(out["value"]) + v
		out["rent"] = int(out["rent"]) + best
	g.lots.resize(n0)
	g.buildings.pop_back()
	return out


# =============================================================================================
# Vente sur plan
# =============================================================================================

## Tension de la clientèle visée par un lot, de -1 (personne) à 1 (pénurie).
static func pull(c: City, kind: String, standing: int, district: String) -> float:
	if kind == "commerce":
		return c.demand_com
	var t: int = Population.tier_of(standing)
	var home: float = c.people.tier_tension(t)
	var tour: float = c.people.tour_tension(t)
	return maxf(home, tour) if district == "front" else maxf(home, tour * 0.6)


static func pull_word(t: float) -> String:
	if t > 0.5:
		return "très demandé"
	if t > 0.1:
		return "demandé"
	if t > -0.3:
		return "calme"
	return "saturé"


static func running_sales(c: City) -> int:
	var n: int = 0
	for k: Variant in c.sites:
		var s: Dictionary = c.sites[k]
		if int(s["owner"]) == City.PLAYER and is_sale(s):
			n += 1
	return n


## La banque suit un programme à la fois au hameau, un de plus à chaque rang.
static func sales_allowed(c: City) -> int:
	return 1 + c.tier


static func is_sale(s: Dictionary) -> bool:
	return bool((s.get("spec", {}) as Dictionary).get("sale", false))


static func is_waiting(s: Dictionary) -> bool:
	return is_sale(s) and bool(s.get("wait", false))


static func needed(s: Dictionary) -> int:
	return maxi(1, int(ceil(float((s["plan"] as Array).size()) * LAUNCH_SHARE)))


static func sold_count(s: Dictionary) -> int:
	return (s.get("sold", {}) as Dictionary).size()


## Total des prix signés.
static func sold_total(s: Dictionary) -> int:
	var t: int = 0
	var sold: Dictionary = s.get("sold", {}) as Dictionary
	for k: Variant in sold:
		t += int(sold[k])
	return t


static func unsold_share(s: Dictionary) -> float:
	var n: int = (s.get("plan", []) as Array).size()
	return 1.0 if n == 0 else 1.0 - float(sold_count(s)) / float(n)


static func unit_price(s: Dictionary, i: int) -> int:
	var lot: Dictionary = (s["plan"] as Array)[i] as Dictionary
	return int(round(float(int(lot["value"])) * float((s["spec"] as Dictionary)["price"]) / 1000.0)) * 1000


## Chance qu'un lot soit réservé aujourd'hui.
static func pace(g: Game, b: Building, s: Dictionary, i: int) -> float:
	var plan: Array = s["plan"] as Array
	var lot: Dictionary = plan[i] as Dictionary
	var price: float = float((s["spec"] as Dictionary)["price"])
	var k: float = SALE_PACE * clampf(1.0 + 0.9 * pull(g.city, String(lot["kind"]), int(lot["standing"]), b.district), 0.12, 1.9)
	k *= exp(-7.0 * (price - 0.96))
	k *= 0.8 + 0.4 * Catalog.SEASON_DEMAND[g.month_index()]
	k *= clampf(1.0 - (g.rate - Catalog.START_RATE) * 0.15, 0.5, 1.3)
	if plan.size() == 1:
		k *= 1.7
	return k


## Durée probable avant l'ouverture du chantier, en jours (pour la fiche projet).
static func launch_days(g: Game, p: int, plan: Array, spec: Dictionary) -> int:
	var b: Building = Building.new()
	b.district = City.district_at(City.center(p))
	var s: Dictionary = {"plan": plan, "spec": spec}
	var rate: float = 0.0
	for i: int in plan.size():
		rate += pace(g, b, s, i)
	return int(ceil(float(needed(s)) / maxf(rate, 0.001) * 1.15))


## Un jour de commercialisation. Renvoie true tant que le chantier attend ses réservations.
static func step_sale(g: Game, b: Building, s: Dictionary) -> bool:
	var plan: Array = s["plan"] as Array
	var sold: Dictionary = s["sold"] as Dictionary
	for i: int in plan.size():
		if sold.has(str(i)) or g.rng.next_float() >= pace(g, b, s, i):
			continue
		var price: int = unit_price(s, i)
		sold[str(i)] = price
		var lot: Dictionary = plan[i] as Dictionary
		g.push_news("Réservation sur plan : %s de %d m² à %s (%d / %d)." % [Catalog.kind_name(String(lot["kind"])).to_lower(), int(lot["surface"]),
			Catalog.money(price), sold.size(), plan.size()], "good")
		g.flags["presold"] = true
	if bool(s["wait"]) and sold.size() >= needed(s):
		s["wait"] = false
		b.phase = "build"
		g.city.version += 1
		g.push_news("Assez de réservations : la banque débloque les fonds, le chantier démarre !", "good")
	return bool(s["wait"])


static func set_price(g: Game, bid: int, price: float) -> void:
	var s: Dictionary = g.city.site_of(bid)
	if is_sale(s):
		(s["spec"] as Dictionary)["price"] = price
		g.changed.emit()


## Abandon pendant la commercialisation : les acquéreurs sont remboursés, les études sont perdues.
static func drop(g: Game, bid: int) -> String:
	var s: Dictionary = g.city.site_of(bid)
	if not is_waiting(s):
		return "Le chantier a commencé : il ira jusqu'au bout."
	var back: int = int(s["down"]) - int(float(int(s["cost"])) * DROP_FEE)
	g.cash += back
	g.acc["build"] = int(g.acc["build"]) - back
	g.city.sites.erase(str(bid))
	_erase(g, g.building(bid))
	g.push_news("Programme abandonné : %s d'apport récupérés, les études sont perdues." % Catalog.money(back), "bad")
	g.changed.emit()
	return ""


## Comptes à la livraison : les ventes paient frais, impôt et solde du chantier. Renvoie {net, paid, loan, tax, fee, gain}.
static func settle(s: Dictionary) -> Dictionary:
	var total: int = sold_total(s)
	var plan: Array = s["plan"] as Array
	var value: float = 0.0
	var gone: float = 0.0
	for i: int in plan.size():
		var v: float = float(int((plan[i] as Dictionary)["value"]))
		value += v
		if (s["sold"] as Dictionary).has(str(i)):
			gone += v
	var cost: int = int(s["cost"]) + int(s.get("land", 0))
	var fee: int = int(float(total) * SALE_FEE)
	var gain: int = total - fee - int(float(cost) * gone / maxf(1.0, value))
	var tax: int = int(float(maxi(0, gain)) * Catalog.GAIN_TAX)
	var rest: int = int(s["cost"]) - int(s["down"])
	var net: int = total - fee - tax
	var paid: int = mini(net, rest)
	return {"total": total, "fee": fee, "tax": tax, "gain": gain, "net": net - paid, "loan": rest - paid}


## Remise des clés d'un programme vendu sur plan : lots vendus aux acquéreurs, invendus au joueur avec le solde du prêt.
static func deliver(g: Game, b: Building, s: Dictionary) -> void:
	var r: Dictionary = settle(s)
	var sold: Dictionary = s["sold"] as Dictionary
	var plan: Array = s["plan"] as Array
	var left_value: float = 0.0
	var all_value: float = 0.0
	for i: int in plan.size():
		var v: float = float(int((plan[i] as Dictionary)["value"]))
		all_value += v
		if not sold.has(str(i)):
			left_value += v
	var loan: int = int(r["loan"])
	for i2: int in b.lots.size():
		var l: Lot = g.lots[b.lots[i2]]
		if sold.has(str(i2)):
			l.owner = City.PRIVATE
			continue
		var share: float = float(int((plan[i2] as Dictionary)["value"]))
		l.owner = 0
		l.buy_price = int(float(int(s["cost"])) * share / maxf(1.0, all_value))
		l.buy_day = g.day
		l.loan_left = int(float(loan) * share / maxf(1.0, left_value))
		l.loan_rate = g.loan_rate(20)
		l.loan_monthly = Catalog.monthly_payment(l.loan_left, l.loan_rate, 20)
	g.cash += int(r["net"])
	if sold.size() == plan.size():
		g.cash -= loan   # tout est vendu trop bas : le solde du chantier est payé comptant
	g.acc["sales"] = int(g.acc["sales"]) + int(r["net"])
	g.stats["sold"] = int(g.stats["sold"]) + sold.size()
	g.stats["gains"] = int(g.stats["gains"]) + int(r["gain"])
	if int(r["gain"]) > 0:
		g.flags["sold_gain"] = true
	g.flags["promo_done"] = true
	var left: int = plan.size() - sold.size()
	g.push_news("Remise des clés : %s. %d lot%s vendu%s pour %s, il vous reste %s%s." % [b.name, sold.size(), "s" if sold.size() > 1 else "",
		"s" if sold.size() > 1 else "", Catalog.money(int(r["total"])), Catalog.money(int(r["net"])),
		"" if left == 0 else " et %d lot%s à louer ou à vendre" % [left, "s" if left > 1 else ""]], "good")


# =============================================================================================
# Immeuble entier : surélever, démolir
# =============================================================================================

static func owns_all(g: Game, b: Building) -> bool:
	if b.lots.is_empty() or b.is_plot():
		return false
	for id: int in b.lots:
		if g.lots[id].owner != 0:
			return false
	return true


static func _busy(g: Game, b: Building) -> bool:
	for id: int in b.lots:
		if g.lots[id].in_works():
			return true
	return g.city.raises.has(str(b.id))


static func can_raise_kind(b: Building) -> bool:
	return b.kind == "immeuble" or b.kind == "residence"


static func raise_cost(g: Game, b: Building) -> int:
	var st: float = 0.0
	for id: int in b.lots:
		st += float(g.lots[id].standing)
	var spec: Dictionary = {"standing": clampi(int(round(st / maxf(1.0, float(b.lots.size())))), 2, 5), "floors": b.floors, "wide": is_wide(b)}
	var a: int = g.city.priced(item_for(b.kind, spec))
	spec["floors"] = b.floors + 1
	return int(round(float(g.city.priced(item_for(b.kind, spec)) - a) * RAISE_EXTRA / 1000.0)) * 1000


static func raise_error(g: Game, b: Building) -> String:
	if g.city == null or not can_raise_kind(b):
		return "Ce bâtiment ne se surélève pas."
	if not owns_all(g, b):
		return "Il faut posséder tout l'immeuble."
	if _busy(g, b):
		return "Un chantier est déjà en cours dans l'immeuble."
	if b.floors >= max_floors(g.city, b.kind):
		return "Hauteur maximale atteinte pour un %s." % g.city.tier_name().to_lower() if g.city.tier < 2 else "Hauteur maximale atteinte."
	var cost: int = raise_cost(g, b)
	if g.cash < cost:
		return "Il vous manque %s." % Catalog.money(cost - g.cash)
	return ""


static func start_raise(g: Game, b: Building) -> String:
	var err: String = raise_error(g, b)
	if err != "":
		return err
	var cost: int = raise_cost(g, b)
	g.cash -= cost
	g.acc["works"] = int(g.acc["works"]) + cost
	g.team.order_build(cost)
	g.team.book("architecte", int(float(cost) * g.city.team_rebate / maxf(0.1, 1.0 - g.city.team_rebate)))
	g.city.raises[str(b.id)] = {"left": 45, "days": 45, "cost": cost}
	g.city.version += 1
	g.push_news("Surélévation lancée : %s gagne un étage dans %s." % [b.name, Catalog.days(45)], "info")
	g.changed.emit()
	return ""


static func step_raises(g: Game) -> void:
	for k: Variant in g.city.raises.keys():
		var e: Dictionary = g.city.raises[k]
		e["left"] = int(e["left"]) - 1
		if int(e["left"]) > 0:
			continue
		g.city.raises.erase(k)
		_finish_raise(g, g.building(int(String(k))), int(e["cost"]))


static func _finish_raise(g: Game, b: Building, cost: int) -> void:
	if b == null or b.lots.is_empty():
		return
	var st: float = 0.0
	for id: int in b.lots:
		st += float(g.lots[id].standing)
	var standing: int = clampi(int(round(st / float(b.lots.size()))), 1, 5)
	b.floors += 1
	var boost: float = float(g.city.applied.get(str(b.id), 1.0))
	var doors: int = 4 if is_wide(b) else 2
	for j: int in doors:
		var kind: String = "t2" if g.rng.next_float() < 0.5 else "t3"
		var l: Lot = WorldGen._add_lot(g, b, kind, WorldGen._floor_name(b.floors - 1) + " · porte " + str(j + 1), g.rng, standing, 100.0, 100.0, 1, 1, 1.06)
		l.quality *= boost
		l.is_new = true
		l.owner = 0
		l.buy_price = cost / doors
		l.buy_day = g.day
	g.city.version += 1
	g.flags["raised"] = true
	g.push_news("Surélévation terminée : %s appartements neufs au sommet de %s." % ["quatre" if doors == 4 else "deux", b.name], "good")


## Coût pour raser l'immeuble : engins, puis remboursement des prêts en cours.
static func wreck_cost(g: Game, b: Building) -> int:
	var t: int = 0
	for id: int in b.lots:
		t += g.lots[id].surface * WRECK_COST + g.lots[id].loan_left
	return int(ceil(float(t) / 1000.0)) * 1000


static func wreck_error(g: Game, b: Building) -> String:
	if g.city == null or b.is_plot() or b.lots.is_empty():
		return "Rien à démolir."
	if not owns_all(g, b):
		return "Il faut posséder tout le bâtiment pour le démolir."
	if _busy(g, b):
		return "Attendez la fin du chantier en cours."
	if g.cash < wreck_cost(g, b):
		return "Démolition et prêts à solder : %s." % Catalog.money(wreck_cost(g, b))
	return ""


static func wreck(g: Game, b: Building) -> String:
	var err: String = wreck_error(g, b)
	if err != "":
		return err
	var cost: int = wreck_cost(g, b)
	g.cash -= cost
	g.acc["works"] = int(g.acc["works"]) + cost
	var name: String = b.name
	_erase(g, b)
	Ventures.refresh_effects(g)
	g.push_news("%s est démoli. La parcelle est à vous, prête pour un nouveau projet." % name, "info")
	g.changed.emit()
	return ""


## Libère la parcelle. Les listes de Game sont indexées par identifiant : on neutralise au lieu de retirer.
static func _erase(g: Game, b: Building) -> void:
	for id: int in b.lots:
		var l: Lot = g.lots[id]
		l.owner = GONE
		l.surface = 0
		l.listed = false
		l.selling = false
		l.tenant = false
		l.rent_mode = ""
		l.venture = ""
		l.loan_left = 0
		l.loan_monthly = 0
	b.lots.clear()
	b.kind = "gone"
	b.phase = ""
	g.city.applied.erase(str(b.id))
	for p: int in City.parcel_count():
		if g.city.bld[p] == b.id:
			g.city.bld[p] = -1
	g.city.version += 1


const GONE: int = -9
