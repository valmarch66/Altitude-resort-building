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
