extends RefCounted
class_name AutoPlayer
## Joueur automatique simple (équilibrage, captures) : achète, loue, rénove, revend.


static func play(g: Game) -> void:
	# Achète la meilleure affaire finançable.
	var best: Lot = null
	var best_k: float = 9.0
	for l: Lot in g.listings():
		var k: float = float(l.ask) / float(g.value_of(l))
		var q: Dictionary = g.quote(l, int(float(l.ask) * 0.95), 0.1, 25)
		if bool(q["ok"]) and k < best_k:
			best = l
			best_k = k
	if best != null:
		var r: Dictionary = g.make_offer(best, int(float(best.ask) * 0.95))
		var price: int = int(r.get("price", 0))
		if String(r["result"]) != "refused":
			g.buy(best, price, 0.1, 25)
	for l2: Lot in g.my_lots():
		if l2.in_works() or l2.selling:
			continue
		if l2.condition < 60.0 and g.cash > g.works_cost(l2, Catalog.work("full"), 1) * 0.6:
			g.start_works(l2, "full", 1)
		elif l2.rent_mode == "":
			var m: String = g.rent_modes(l2)[0]
			g.set_rent(l2, m, g.fair_week(l2, m) if m != "annee" else g.fair_month(l2))
		elif g.day - l2.buy_day > 500 and g.value_of(l2) > l2.buy_price + l2.invested + 30000:
			g.list_for_sale(l2, g.value_of(l2))


## Joueur automatique du Hameau (équilibrage) : loue ses lots, met de côté pour les équipements qui ouvrent le rang
## suivant, sinon prolonge les rues, zone, achète et construit (City.autoplay).
static func play_hameau(g: Game) -> void:
	var c: City = g.city
	if c == null:
		return
	for l: Lot in g.my_lots():
		if l.rent_mode == "" and not l.in_works() and not l.selling:
			var m: String = g.rent_modes(l)[0]
			g.set_rent(l, m, g.fair_week(l, m) if m != "annee" else g.fair_month(l))
	_zone_by_demand(g)
	var miss: Array[String] = []
	if c.tier + 1 < City.TIERS.size():
		for id: Variant in (City.TIERS[c.tier + 1]["need"] as Array):
			if not c.has_civic(String(id), false):
				miss.append(String(id))
	if not miss.is_empty() and c.pop >= int(float(c.next_tier_pop()) * 0.6):
		var id2: String = miss[0]
		if g.cash >= int(City.item(id2)["cost"]) + 5000:
			var p: int = c.civic_spot(g, id2)
			if p >= 0:
				c.start_build(g, id2, p, c.facing(p))
		return   # on économise pour l'équipement
	c.autoplay(g)


## Zone gratuitement les parcelles desservies selon la demande la plus forte (habitants, commerces, tourisme).
static func _zone_by_demand(g: Game) -> void:
	var c: City = g.city
	var free: int = 0
	for p: int in City.parcel_count():
		if c.zone[p] in [City.Z_RES, City.Z_TOUR] and c.owner[p] == City.COMMUNE and c.is_empty(p) and c.buildable[p]:
			free += 1
	var n: int = 0
	for p2: int in City.parcel_count():
		if free + n >= 6 or n >= 4:
			return
		if c.zone[p2] == City.Z_NONE and c.owner[p2] == City.COMMUNE and c.is_empty(p2) and c.buildable[p2] and c.road_access(p2):
			var z: int = City.Z_RES
			if c.demand_tour > c.demand_res + 0.1 or (c.demand_tour > 0.5 and n % 3 == 2):
				z = City.Z_TOUR
			elif c.demand_com > c.demand_res:
				z = City.Z_COM
			if c.set_zone(g, p2, z) == "":
				n += 1
