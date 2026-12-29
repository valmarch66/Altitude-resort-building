class_name Markets
extends RefCounted
## Placements financiers : livret, obligations à 12 mois, indice actions et actions du tourisme.
## Cours simulés chaque jour avec un générateur dédié (le reste de la partie n'en dépend pas).
## Dividendes trimestriels, versements programmés chaque mois, seuils de vente automatiques, trois durées d'obligations.
## Frais de courtage à l'achat et à la vente, flat tax de 30 % sur les plus-values et les intérêts,
## moins-values reportées sur les gains suivants.

const HISTORY_DAYS: int = 720
const FIRST: Array[String] = ["index", "crs", "har", "glisse"]   ## titres d'origine : leur tirage ne change pas

var rng: SimRng = SimRng.new(5150)
var prices: Dictionary = {}     ## id -> cours (float)
var history: Dictionary = {}    ## id -> Array (cours quotidiens, 360 jours au plus)
var units: Dictionary = {}      ## id -> parts détenues (float)
var basis: Dictionary = {}      ## id -> prix de revient total, frais compris (int)
var livret: int = 0
var bonds: Array[Dictionary] = []  ## {amount, rate, start, end}
var loss_carry: int = 0         ## moins-values à imputer sur les prochains gains
var realized: int = 0           ## plus-values nettes réalisées (cumul, avant impôt)
var taxes: int = 0              ## impôts payés sur les placements (cumul)
var fees: int = 0               ## frais de courtage payés (cumul)
var rng2: SimRng = SimRng.new(6262)   ## tirage des titres ajoutés ensuite
var income: int = 0             ## dividendes et intérêts reçus, nets d'impôt (cumul)
var plans: Dictionary = {}      ## id -> versement mensuel programmé
var stops: Dictionary = {}      ## id -> {hi, lo} : seuils de vente, en fraction du prix de revient (0 = aucun)
var worth: Array[int] = []      ## valeur des placements en fin de mois


func reset(seed_value: int) -> void:
	rng = SimRng.new(seed_value ^ 0x5A5A)
	prices.clear()
	history.clear()
	units.clear()
	basis.clear()
	for a: Dictionary in Catalog.ASSETS:
		var id: String = String(a["id"])
		prices[id] = float(a["start"])
		history[id] = _past(a, seed_value)
	livret = 0
	bonds.clear()
	loss_carry = 0
	realized = 0
	taxes = 0
	fees = 0
	rng2 = SimRng.new(seed_value ^ 0x6B6B)
	income = 0
	plans.clear()
	stops.clear()
	worth.clear()


## Une année de cours avant le début de la partie, pour que les courbes parlent dès le premier jour.
static func _past(a: Dictionary, seed_value: int) -> Array:
	var r: SimRng = SimRng.new((seed_value * 31 + int(float(a["start"]) * 7.0)) ^ 0x2C2C)
	var out: Array = [float(a["start"])]
	var p: float = float(a["start"])
	for i: int in 359:
		var z: float = (r.next_float() + r.next_float() + r.next_float() + r.next_float() - 2.0) * 1.7320508
		p = maxf(1.0, p / exp(float(a["mu"]) / 360.0 + float(a["sigma"]) / sqrt(360.0) * z))
		out.push_front(snappedf(p, 0.01))
	return out



func price(id: String) -> float:
	return float(prices.get(id, Catalog.asset(id)["start"]))


func units_of(id: String) -> float:
	return float(units.get(id, 0.0))


func position_value(id: String) -> int:
	return int(units_of(id) * price(id))


func position_basis(id: String) -> int:
	return int(basis.get(id, 0))


func stocks_value() -> int:
	var s: int = 0
	for a: Dictionary in Catalog.ASSETS:
		s += position_value(String(a["id"]))
	return s


func bonds_value() -> int:
	var s: int = 0
	for b: Dictionary in bonds:
		s += int(b["amount"])
	return s


## Valeur totale des placements (comptée dans le patrimoine net).
func value() -> int:
	return stocks_value() + livret + bonds_value()


## Variation du cours sur n jours (en fraction).
func change(id: String, days: int) -> float:
	var h: Array = history.get(id, []) as Array
	if h.size() < 2:
		return 0.0
	var old: float = float(h[maxi(0, h.size() - 1 - days)])
	return price(id) / maxf(0.01, old) - 1.0


static func fee_for(amount: int) -> int:
	return maxi(Catalog.BROKER_MIN, int(round(float(amount) * Catalog.BROKER_FEE)))


func bond_rate(g: Game, days: int = 360) -> float:
	for k: Array in Catalog.BOND_KINDS:
		if int(k[0]) == days:
			return maxf(0.8, g.rate + float(k[2]))
	return maxf(0.8, g.rate - 0.9)


static func yield_of(id: String) -> float:
	return float((Catalog.ASSET_MORE[id] as Array)[1])


static func family(id: String) -> String:
	return String((Catalog.ASSET_MORE[id] as Array)[0])


## Dividendes attendus sur un an, avant impôt.
func yearly_income(g: Game) -> int:
	var s: float = float(livret) * Catalog.LIVRET_RATE
	for a: Dictionary in Catalog.ASSETS:
		s += float(position_value(String(a["id"]))) * yield_of(String(a["id"]))
	for b: Dictionary in bonds:
		s += float(b["amount"]) * float(b["rate"]) / 100.0
	return int(s)


## Risque du portefeuille, de 0 (livret) à 1 (tout sur la jeune pousse) : volatilité moyenne, réduite par la diversification.
func risk() -> float:
	var v: float = float(value())
	if v <= 0.0:
		return 0.0
	var s: float = 0.0
	var sq: float = 0.0
	for a: Dictionary in Catalog.ASSETS:
		var w: float = float(position_value(String(a["id"]))) / v
		s += w * float(a["sigma"])
		sq += w * w
	return clampf(s * (0.72 + 0.28 * sqrt(sq)) / 0.45, 0.0, 1.0)


## Montant placé chaque mois sur un titre (0 : arrêt).
func set_plan(id: String, amount: int) -> void:
	if amount <= 0:
		plans.erase(id)
	else:
		plans[id] = amount


func plan_total() -> int:
	var s: int = 0
	for id: Variant in plans:
		s += int(plans[id])
	return s


## Seuils de vente automatique, en fraction du prix de revient (0.2 : vendre à +20 %). 0 : aucun.
func set_stop(id: String, hi: float, lo: float) -> void:
	if hi <= 0.0 and lo <= 0.0:
		stops.erase(id)
	else:
		stops[id] = {"hi": hi, "lo": lo}


## Tendance récente en un mot.
func trend(id: String) -> String:
	var m1: float = change(id, 30)
	var m6: float = change(id, 180)
	if m1 > 0.05 and m6 > 0.0:
		return "En forte hausse"
	if m1 < -0.05 and m6 < 0.0:
		return "En forte baisse"
	if m1 > 0.015:
		return "En hausse"
	if m1 < -0.015:
		return "En baisse"
	return "Stable"


# =============================================================================================
# Ordres
# =============================================================================================

func buy(g: Game, id: String, amount: int) -> String:
	if amount < 500:
		return "Montant minimum : 500 €."
	if amount > g.cash:
		return "Trésorerie insuffisante : on n'investit pas à découvert."
	var fee: int = fee_for(amount)
	units[id] = units_of(id) + float(amount - fee) / price(id)
	basis[id] = position_basis(id) + amount
	g.cash -= amount
	fees += fee
	g.acc["invest"] = int(g.acc.get("invest", 0)) + amount
	g.flags["invested"] = true
	g.push_news("Achat : %s de %s (frais %s)." % [Catalog.money(amount), String(Catalog.asset(id)["name"]), Catalog.money(fee)], "info")
	g._check_objectives()
	g.changed.emit()
	return ""


## Détail d'une vente de `frac` (0-1) de la ligne : brut, frais, plus-value, impôt, net.
func sale_preview(id: String, frac: float) -> Dictionary:
	var n: float = units_of(id) * clampf(frac, 0.0, 1.0)
	var gross: int = int(n * price(id))
	var fee: int = fee_for(gross) if gross > 0 else 0
	var b: int = int(float(position_basis(id)) * clampf(frac, 0.0, 1.0))
	var gain: int = gross - fee - b
	var tax: int = 0
	if gain > 0:
		tax = int(float(maxi(0, gain - loss_carry)) * Catalog.FLAT_TAX)
	return {"units": n, "gross": gross, "fee": fee, "basis": b, "gain": gain, "tax": tax, "net": gross - fee - tax}


func sell(g: Game, id: String, frac: float) -> String:
	if units_of(id) <= 0.0:
		return "Vous ne détenez pas ce titre."
	var s: Dictionary = sale_preview(id, frac)
	var gain: int = int(s["gain"])
	if gain > 0:
		loss_carry = maxi(0, loss_carry - gain)
		g.flags["market_gain"] = true
	else:
		loss_carry += -gain
	if frac >= 0.999:
		units.erase(id)
		basis.erase(id)
	else:
		units[id] = units_of(id) - float(s["units"])
		basis[id] = position_basis(id) - int(s["basis"])
	g.cash += int(s["net"])
	fees += int(s["fee"])
	taxes += int(s["tax"])
	realized += gain
	g.acc["invest"] = int(g.acc.get("invest", 0)) - int(s["net"])
	var txt: String = "Vente : %s, %s net" % [String(Catalog.asset(id)["name"]), Catalog.money(int(s["net"]))]
	if gain >= 0:
		txt += " (plus-value %s, impôt %s)." % [Catalog.money(gain), Catalog.money(int(s["tax"]))]
	else:
		txt += " (moins-value %s, reportée sur vos prochains gains)." % Catalog.money(-gain)
	g.push_news(txt, "good" if gain >= 0 else "info")
	g._check_objectives()
	g.changed.emit()
	return ""


func livret_deposit(g: Game, amount: int) -> String:
	var room: int = maxi(0, Catalog.LIVRET_CAP - livret)
	var a: int = mini(amount, room)
	if a <= 0:
		return "Le livret est plein (plafond %s)." % Catalog.money(Catalog.LIVRET_CAP)
	if a > g.cash:
		return "Trésorerie insuffisante."
	g.cash -= a
	livret += a
	g.flags["invested"] = true
	g._check_objectives()
	g.changed.emit()
	return ""


func livret_withdraw(g: Game, amount: int) -> String:
	var a: int = mini(amount, livret)
	if a <= 0:
		return "Le livret est vide."
	livret -= a
	g.cash += a
	g.changed.emit()
	return ""


func buy_bond(g: Game, amount: int, days: int = 360) -> String:
	if amount < 1000:
		return "Minimum : 1 000 €."
	if amount > g.cash:
		return "Trésorerie insuffisante."
	g.cash -= amount
	var r: float = bond_rate(g, days)
	bonds.append({"amount": amount, "rate": r, "start": g.day, "end": g.day + days})
	g.acc["invest"] = int(g.acc.get("invest", 0)) + amount
	g.flags["invested"] = true
	g.push_news("Obligations : %s placés à %s pendant %s." % [Catalog.money(amount), Catalog.pct(r / 100.0, 2), "12 mois" if days <= 360 else "%d ans" % roundi(float(days) / 360.0)], "info")
	g._check_objectives()
	g.changed.emit()
	return ""


# =============================================================================================
# Pas de temps
# =============================================================================================

## Tirage approximativement normal (somme de quatre uniformes, centrée réduite).
func _gauss() -> float:
	return (rng.next_float() + rng.next_float() + rng.next_float() + rng.next_float() - 2.0) * 1.7320508


func step_day(g: Game) -> void:
	if prices.is_empty():
		reset(int(g.day) + 5150)
	var zm: float = _gauss()
	var crash: float = 0.0
	if rng.next_float() < float(Catalog.ASSETS[0]["crash"]) / 360.0:
		crash = rng.range_float(0.15, 0.3)
		g.push_news("Krach boursier : l'indice perd %s en une séance. Les marchés finissent toujours par repartir... en général." % Catalog.pct(crash), "bad")
	var snow_mood: float = (g.station_attract() - 62.0) * 0.004 + (g.demand_boost - 1.0) * 0.8
	for a: Dictionary in Catalog.ASSETS:
		var id: String = String(a["id"])
		var old_one: bool = FIRST.has(id)
		var die: SimRng = rng if old_one else rng2
		var sigma: float = float(a["sigma"])
		var mu: float = float(a["mu"]) + float(a["snow"]) * snow_mood
		var z: float = zm
		if not old_one:
			# L'or va à contre-courant, le fonds Monde suit l'indice, le reste s'en détache.
			var g2: float = (rng2.next_float() + rng2.next_float() + rng2.next_float() + rng2.next_float() - 2.0) * 1.7320508
			var link: float = -0.15 if id == "or" else (0.85 if id == "monde" else 0.5)
			z = link * zm + sqrt(1.0 - link * link) * g2
		elif id != "index":
			z = 0.6 * zm + 0.8 * _gauss()
		# Tendance compensée des krachs : rendement géométrique attendu proche de mu.
		var comp: float = float(a["crash"]) * 0.25 + (0.0 if id == "index" else float(Catalog.ASSETS[0]["crash"]) * 0.22 * (1.0 if old_one else _shock(id)))
		var r: float = (mu + comp) / 360.0 + sigma / sqrt(360.0) * z
		var p: float = price(id) * exp(r)
		if crash > 0.0:
			p *= 1.0 - crash * (1.0 if id == "index" else die.range_float(0.6, 1.1) if old_one else _shock(id))
		elif id != "index" and die.next_float() < float(a["crash"]) / 360.0:
			var drop: float = die.range_float(0.15, 0.3)
			p *= 1.0 - drop
			g.push_news("%s : avertissement sur résultats, l'action chute de %s." % [String(a["name"]), Catalog.pct(drop)], "bad")
		p = snappedf(maxf(1.0, p), 0.0001)  # arrondi : identique après sauvegarde JSON
		prices[id] = p
		var h: Array = history.get(id, []) as Array
		h.append(snappedf(p, 0.01))
		if h.size() > HISTORY_DAYS:
			h.remove_at(0)
		history[id] = h
		var due: Dictionary = stops.get(id, {}) as Dictionary
		if not due.is_empty() and units_of(id) > 0.0:
			var ratio: float = float(position_value(id)) / maxf(1.0, float(position_basis(id))) - 1.0
			if (float(due["hi"]) > 0.0 and ratio >= float(due["hi"])) or (float(due["lo"]) > 0.0 and ratio <= -float(due["lo"])):
				g.push_news("Seuil atteint sur %s : vente automatique." % String(a["name"]), "deal")
				stops.erase(id)
				sell(g, id, 1.0)
	# Dividendes tous les trois mois, nets de flat tax.
	if g.day % (Catalog.DAYS_PER_MONTH * 3) == 0:
		_dividends(g)
	# Obligations arrivées à échéance : capital et intérêts (après flat tax) reversés.
	var keep: Array[Dictionary] = []
	for b: Dictionary in bonds:
		if g.day < int(b["end"]):
			keep.append(b)
			continue
		var years: float = maxf(1.0, float(int(b["end"]) - int(b["start"])) / 360.0)
		var interest: int = int(float(b["amount"]) * float(b["rate"]) / 100.0 * years)
		var tax: int = int(float(interest) * Catalog.FLAT_TAX)
		g.cash += int(b["amount"]) + interest - tax
		taxes += tax
		income += interest - tax
		g.acc["invest"] = int(g.acc.get("invest", 0)) - (int(b["amount"]) + interest - tax)
		g.push_news("Obligations remboursées : %s + %s d'intérêts nets." % [Catalog.money(int(b["amount"])), Catalog.money(interest - tax)], "good")
	bonds = keep


func _shock(id: String) -> float:
	return float((Catalog.ASSET_MORE[id] as Array)[3])


func _dividends(g: Game) -> void:
	var total: int = 0
	for a: Dictionary in Catalog.ASSETS:
		var id: String = String(a["id"])
		total += int(float(position_value(id)) * yield_of(id) / 4.0)
	if total <= 0:
		return
	var tax: int = int(float(total) * Catalog.FLAT_TAX)
	g.cash += total - tax
	taxes += tax
	income += total - tax
	g.acc["invest"] = int(g.acc.get("invest", 0)) - (total - tax)
	g.push_news("Dividendes du trimestre : %s nets." % Catalog.money(total - tax), "good")


## Fin de mois : intérêts du livret (nets d'impôt, capitalisés), puis versements programmés si la trésorerie suit.
func close_month(g: Game = null) -> int:
	var it: int = int(float(livret) * Catalog.LIVRET_RATE / 12.0)
	livret += it
	income += it
	if g != null:
		for id: Variant in plans.keys():
			if g.cash >= int(plans[id]) * 2:
				buy(g, String(id), int(plans[id]))
	worth.append(value())
	if worth.size() > 240:
		worth.remove_at(0)
	return it


## Réaction des cours aux événements de la station.
func on_event(id: String) -> void:
	var moves: Dictionary = {}
	match id:
		"telecabine":
			moves = {"crs": 0.12, "har": 0.04}
		"worldcup":
			moves = {"crs": 0.06, "har": 0.05, "glisse": 0.08}
		"badsnow":
			moves = {"crs": -0.1, "har": -0.06, "glisse": -0.08}
		"rateup":
			moves = {"index": -0.04, "crs": -0.03, "har": -0.04, "glisse": -0.03}
		"ratedown":
			moves = {"index": 0.03, "crs": 0.02, "har": 0.03, "glisse": 0.02}
		"train":
			moves = {"crs": 0.05, "har": 0.04}
	if id in ["rateup", "ratedown"]:
		for a: Dictionary in Catalog.ASSETS:
			if not FIRST.has(String(a["id"])):
				moves[a["id"]] = float((Catalog.ASSET_MORE[a["id"]] as Array)[2]) * (1.0 if id == "rateup" else -1.0)
	for k: String in moves.keys():
		prices[k] = price(k) * (1.0 + float(moves[k]))


# =============================================================================================
# Sauvegarde
# =============================================================================================

func to_dict() -> Dictionary:
	return {"rng": rng.state, "prices": prices.duplicate(), "history": history.duplicate(true), "units": units.duplicate(),
		"basis": basis.duplicate(), "livret": livret, "bonds": bonds.duplicate(true), "loss_carry": loss_carry,
		"realized": realized, "taxes": taxes, "fees": fees,
		"rng2": rng2.state, "income": income, "plans": plans.duplicate(), "stops": stops.duplicate(true), "worth": worth.duplicate()}


func from_dict(d: Dictionary, seed_value: int) -> void:
	reset(seed_value)
	if d.is_empty():
		return
	rng = SimRng.new(int(d.get("rng", seed_value)))
	for k: String in (d.get("prices", {}) as Dictionary).keys():
		prices[k] = float((d["prices"] as Dictionary)[k])
	for k2: String in (d.get("history", {}) as Dictionary).keys():
		var arr: Array = []
		for x: Variant in ((d["history"] as Dictionary)[k2] as Array):
			arr.append(float(x))
		history[k2] = arr
	for k3: String in (d.get("units", {}) as Dictionary).keys():
		units[k3] = float((d["units"] as Dictionary)[k3])
	for k4: String in (d.get("basis", {}) as Dictionary).keys():
		basis[k4] = int((d["basis"] as Dictionary)[k4])
	livret = int(d.get("livret", 0))
	bonds.clear()
	for b: Variant in (d.get("bonds", []) as Array):
		var bd: Dictionary = b as Dictionary
		bonds.append({"amount": int(bd.get("amount", 0)), "rate": float(bd.get("rate", 2.0)), "start": int(bd.get("start", 0)),
			"end": int(bd.get("end", 0))})
	loss_carry = int(d.get("loss_carry", 0))
	realized = int(d.get("realized", 0))
	taxes = int(d.get("taxes", 0))
	fees = int(d.get("fees", 0))
	rng2 = SimRng.new(int(d.get("rng2", seed_value ^ 0x6B6B)))
	income = int(d.get("income", 0))
	for k5: String in (d.get("plans", {}) as Dictionary).keys():
		plans[k5] = int((d["plans"] as Dictionary)[k5])
	for k6: String in (d.get("stops", {}) as Dictionary).keys():
		var st: Dictionary = (d["stops"] as Dictionary)[k6] as Dictionary
		stops[k6] = {"hi": float(st.get("hi", 0.0)), "lo": float(st.get("lo", 0.0))}
	for w: Variant in (d.get("worth", []) as Array):
		worth.append(int(w))
