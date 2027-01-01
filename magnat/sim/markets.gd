class_name Markets
extends RefCounted
## Placements financiers : livret, obligations, indices mondiaux, actions de la montagne, actions des concurrents.
## Les indices, l'or et le bitcoin rejouent chaque année de jeu une année réelle tirée au sort entre 2015 et 2025, la même
## pour tous, dévoilée une fois l'année finie. L'action d'un concurrent suit la fortune de son groupe (sim/rivals.gd).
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
var rng3: SimRng = SimRng.new(7373)   ## tirage des années rejouées et des actions des concurrents
var replay: int = 0             ## année réelle en cours (0 : à tirer)
var left: int = 0               ## jours restants dans l'année rejouée
var goals: Dictionary = {}      ## id -> cours visé en fin d'année
var played: Array = []          ## années déjà rejouées, de la plus ancienne à la plus récente
var fair: Dictionary = {}       ## id de concurrent -> cours justifié par la fortune du groupe
var holdings: Holdings = Holdings.new()   ## grands domaines : immeubles, hôtels, resorts, terres (sim/holdings.gd)
var seen: Dictionary = {}       ## id de concurrent -> dernière fortune relevée {place, v}


func reset(seed_value: int) -> void:
	holdings.reset(seed_value)
	rng = SimRng.new(seed_value ^ 0x5A5A)
	prices.clear()
	history.clear()
	units.clear()
	basis.clear()
	for a: Dictionary in Catalog.ASSETS:
		var id: String = String(a["id"])
		prices[id] = float(a["start"])
		history[id] = _past_real(a, seed_value) if a.has("years") else _past(a, seed_value)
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
	rng3 = SimRng.new(seed_value ^ 0x7C7C)
	replay = 0
	left = 0
	goals.clear()
	played.clear()
	fair.clear()
	seen.clear()


static func real_return(a: Dictionary, year: int) -> float:
	return float((a["years"] as Array)[year - Catalog.FIRST_YEAR]) / 100.0


static func last_year() -> int:
	return Catalog.FIRST_YEAR + (Catalog.ASSETS[0]["years"] as Array).size() - 1


## Avant la partie : la dernière année réelle connue, qui s'achève au cours de départ.
static func _past_real(a: Dictionary, seed_value: int) -> Array:
	var r: SimRng = SimRng.new((seed_value * 37 + int(float(a["start"]) * 11.0)) ^ 0x3D3D)
	var end: float = log(float(a["start"]))
	var x: float = end - log(1.0 + real_return(a, last_year()))
	var out: Array = []
	for i: int in 360:
		out.append(snappedf(exp(x), 0.01))
		var n: float = float(360 - i)
		x += (end - x) / n + float(a["sigma"]) / sqrt(360.0) * _bell(r) * sqrt((n - 1.0) / n)
	return out


static func _bell(r: SimRng) -> float:
	return (r.next_float() + r.next_float() + r.next_float() + r.next_float() - 2.0) * 1.7320508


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
	return stocks_value() + livret + bonds_value() + holdings.value()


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
# Actions des concurrents
# =============================================================================================

const FLOAT_MAX: float = 0.49        ## part du capital en bourse : le reste appartient à la famille
const SEAT: float = 0.10             ## siège au conseil : dividende et relations
const BLOCK: float = 0.33            ## minorité de blocage : le groupe n'enchérit plus contre vous


static func rival_id(i: int) -> String:
	return "r_" + String(Catalog.RIVALS[i]["id"])


static func shares_total(i: int) -> float:
	return float(Catalog.RIVALS[i]["cash"]) * 1.4 / 100.0


## Part du capital d'un concurrent détenue par le joueur (0 à 0,49).
func stake(i: int) -> float:
	return units_of(rival_id(i)) / shares_total(i)


## Titres proposés dans cette partie : les concurrents absents de la vallée ne sont pas cotés.
static func listed(g: Game, a: Dictionary) -> bool:
	return not a.has("rival") or (g.city != null and int(a["rival"]) < Rivals.total(g))


## Montant encore achetable sur un titre.
func room(g: Game, id: String) -> int:
	if Catalog.ASSET_CAP.has(id):
		return int(Catalog.ASSET_CAP[id]) - position_basis(id)
	var a: Dictionary = Catalog.asset(id)
	if a.has("rival"):
		var i: int = int(a["rival"])
		if not listed(g, a) or g.rivals.gone[i]:
			return 0
		return maxi(0, int((FLOAT_MAX - stake(i)) * shares_total(i) * price(id)))
	return 0x7FFFFFFF


## Actions échangées lors du rachat du groupe, à hauteur de `amount` au plus.
func swap(id: String, amount: float) -> void:
	var v: float = float(position_value(id))
	if v <= 0.0:
		return
	var keep: float = 1.0 - minf(1.0, amount / v)
	if keep < 0.001:
		units.erase(id)
		basis.erase(id)
		stops.erase(id)
		plans.erase(id)
	else:
		units[id] = units_of(id) * keep
		basis[id] = int(float(position_basis(id)) * keep)


func _step_rival(g: Game, a: Dictionary, zm: float) -> float:
	var id: String = String(a["id"])
	var i: int = int(a["rival"])
	var f: float = float(fair.get(id, price(id)))
	if g.city != null and g.day % Catalog.DAYS_PER_MONTH == 0:
		# Une fois par mois : l'action suit l'enrichissement du groupe dans la vallée où vous êtes.
		var v: float = float(maxi(1, g.rivals.assets(g, i) + maxi(0, g.rival_cash[i])))
		var was: Dictionary = seen.get(id, {}) as Dictionary
		if not was.is_empty() and String(was["place"]) == str(g.place) and not g.rivals.gone[i]:
			f = clampf(f * clampf(pow(v / maxf(1.0, float(was["v"])), 0.6), 0.85, 1.12), 12.0, 900.0)
		seen[id] = {"place": str(g.place), "v": v}
	fair[id] = snappedf(f, 0.0001)
	var goal: float = f * (0.58 if g.city != null and g.rivals.trouble[i] > 0 else 1.0)
	return price(id) * exp(log(goal / price(id)) * 0.022 + float(a["sigma"]) / sqrt(360.0) * (0.4 * zm + 0.92 * _bell(rng3)))


# =============================================================================================
# Années réelles rejouées
# =============================================================================================

func _open_year() -> void:
	var y: int = replay
	while y == replay:
		y = Catalog.FIRST_YEAR + mini(int(rng3.next_float() * float(last_year() - Catalog.FIRST_YEAR + 1)), last_year() - Catalog.FIRST_YEAR)
	replay = y
	left = 360
	for a: Dictionary in Catalog.ASSETS:
		if a.has("years"):
			goals[a["id"]] = price(String(a["id"])) * (1.0 + real_return(a, y))


func _close_year(g: Game) -> void:
	played.append(replay)
	if played.size() > 40:
		played.remove_at(0)
	var best: Dictionary = {}
	var worst: Dictionary = {}
	for a: Dictionary in Catalog.ASSETS:
		if family(String(a["id"])) == "Indices":
			if best.is_empty() or real_return(a, replay) > real_return(best, replay):
				best = a
			if worst.is_empty() or real_return(a, replay) < real_return(worst, replay):
				worst = a
	g.push_news("Bourse : l'année écoulée a rejoué %d. Meilleur indice : %s (%s). Dernier : %s (%s)." % [replay, String(best["name"]), signed(real_return(best, replay)),
		String(worst["name"]), signed(real_return(worst, replay))], "info")


static func signed(v: float) -> String:
	return ("+" if v >= 0.0 else "") + Catalog.pct(v, 1)


## Pas quotidien d'un indice : bruit de marché, ramené vers le cours réel de fin d'année.
func _step_real(a: Dictionary, zm: float) -> float:
	var id: String = String(a["id"])
	var n: float = float(maxi(1, left))
	var link: float = float(a["link"])
	var z: float = link * zm + sqrt(1.0 - link * link) * _bell(rng3)
	return price(id) * exp(log(float(goals.get(id, price(id))) / price(id)) / n + float(a["sigma"]) / sqrt(360.0) * z * sqrt((n - 1.0) / n))


# =============================================================================================
# Ordres
# =============================================================================================

func buy(g: Game, id: String, amount: int) -> String:
	if amount < 500:
		return "Montant minimum : 500 €."
	if amount > g.cash:
		return "Trésorerie insuffisante : on n'investit pas à découvert."
	if amount > room(g, id):
		return "Il reste %s à acheter au plus sur ce titre." % Catalog.money(maxi(0, room(g, id)))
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


## Paniers tout faits : un seul geste, plusieurs placements. [titre, part].
const BASKETS: Array[Dictionary] = [
	{"id": "calme", "name": "Prudent", "text": "Surtout des intérêts et des loyers, un peu de bourse.", "mix": [["credit", 0.40], ["scpi", 0.25], ["monde", 0.20], ["or", 0.10], ["foret", 0.05]]},
	{"id": "juste", "name": "Équilibré", "text": "La moitié en bourse mondiale, le reste pour amortir.", "mix": [["monde", 0.35], ["emergents", 0.08], ["japon", 0.07], ["credit", 0.20], ["scpi", 0.18], ["or", 0.12]]},
	{"id": "vif", "name": "Dynamique", "text": "Le monde entier en actions, avec une part de technologie.", "mix": [["monde", 0.30], ["usa", 0.20], ["tech", 0.20], ["emergents", 0.12], ["france", 0.10], ["luxe", 0.08]]},
]


func buy_basket(g: Game, id: String, amount: int) -> String:
	if amount < 10000:
		return "Montant minimum d'un panier : 10 000 €."
	if amount > g.cash:
		return "Trésorerie insuffisante : on n'investit pas à découvert."
	for b: Dictionary in BASKETS:
		if String(b["id"]) != id:
			continue
		for part: Array in (b["mix"] as Array):
			var err: String = buy(g, String(part[0]), int(float(amount) * float(part[1])))
			if err != "":
				return err
		return ""
	return "Panier inconnu."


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
	if left <= 0:
		_open_year()
	var snow_mood: float = (g.station_attract() - 62.0) * 0.004 + (g.demand_boost - 1.0) * 0.8
	for a: Dictionary in Catalog.ASSETS:
		var id: String = String(a["id"])
		var p: float
		if a.has("years"):
			p = _step_real(a, zm) * (1.0 - crash * _shock(id))
		elif a.has("rival"):
			p = _step_rival(g, a, zm) * (1.0 - crash * _shock(id))
		else:
			p = _step_sim(g, a, zm, crash, snow_mood)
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
	left -= 1
	if left <= 0:
		_close_year(g)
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


## Pas quotidien d'une action simulée (sans modèle réel).
func _step_sim(g: Game, a: Dictionary, zm: float, crash: float, snow_mood: float) -> float:
	var id: String = String(a["id"])
	var old_one: bool = FIRST.has(id)
	var die: SimRng = rng if old_one else rng2
	var sigma: float = float(a["sigma"])
	var mu: float = float(a["mu"]) + float(a["snow"]) * snow_mood
	var z: float = zm
	if not old_one:
		var g2: float = (rng2.next_float() + rng2.next_float() + rng2.next_float() + rng2.next_float() - 2.0) * 1.7320508
		var link: float = 0.5
		z = link * zm + sqrt(1.0 - link * link) * g2
	else:
		z = 0.6 * zm + 0.8 * _gauss()
	# Tendance compensée des krachs : rendement géométrique attendu proche de mu.
	var comp: float = float(a["crash"]) * 0.25 + float(Catalog.ASSETS[0]["crash"]) * 0.22 * (1.0 if old_one else _shock(id))
	var r: float = (mu + comp) / 360.0 + sigma / sqrt(360.0) * z
	var p: float = price(id) * exp(r)
	if crash > 0.0:
		p *= 1.0 - crash * (die.range_float(0.6, 1.1) if old_one else _shock(id))
	elif die.next_float() < float(a["crash"]) / 360.0:
		var drop: float = die.range_float(0.15, 0.3)
		p *= 1.0 - drop
		g.push_news("%s : avertissement sur résultats, l'action chute de %s." % [String(a["name"]), Catalog.pct(drop)], "bad")
	return p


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
	if g != null:
		holdings.close_month(g)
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
	return {"rng": rng.state, "prices": prices.duplicate(), "history": _thin(history), "units": units.duplicate(),
		"basis": basis.duplicate(), "livret": livret, "bonds": bonds.duplicate(true), "loss_carry": loss_carry,
		"realized": realized, "taxes": taxes, "fees": fees,
		"rng2": rng2.state, "income": income, "plans": plans.duplicate(), "stops": stops.duplicate(true), "worth": worth.duplicate(),
		"rng3": rng3.state, "replay": replay, "left": left, "goals": goals.duplicate(), "played": played.duplicate(), "fair": fair.duplicate(), "seen": seen.duplicate(true), "holdings": holdings.to_dict()}


## Courbes allégées pour la sauvegarde : 120 derniers jours complets, un point tous les cinq jours avant.
static func _thin(h: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in h:
		var v: Array = h[k] as Array
		var cut: int = maxi(0, v.size() - 120)
		cut -= cut % 5
		var old: Array = []
		for i: int in range(0, cut, 5):
			old.append(v[i])
		out[k] = {"o": old, "d": v.slice(cut)}
	return out


static func _thick(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for x: Variant in (v as Array):
			out.append(float(x))
		return out
	var d: Dictionary = v as Dictionary
	var old: Array = d.get("o", []) as Array
	var fresh: Array = d.get("d", []) as Array
	for i: int in old.size():
		var a: float = float(old[i])
		var b: float = float(old[i + 1]) if i + 1 < old.size() else (float(fresh[0]) if not fresh.is_empty() else a)
		for j: int in 5:
			out.append(snappedf(lerpf(a, b, float(j) / 5.0), 0.01))
	for y: Variant in fresh:
		out.append(float(y))
	return out


func from_dict(d: Dictionary, seed_value: int) -> void:
	reset(seed_value)
	if d.is_empty():
		return
	rng = SimRng.new(int(d.get("rng", seed_value)))
	holdings.from_dict(d.get("holdings", {}) as Dictionary)
	for k: String in (d.get("prices", {}) as Dictionary).keys():
		prices[k] = float((d["prices"] as Dictionary)[k])
	for k2: String in (d.get("history", {}) as Dictionary).keys():
		history[k2] = _thick((d["history"] as Dictionary)[k2])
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
	rng3 = SimRng.new(int(d.get("rng3", seed_value ^ 0x7C7C)))
	replay = int(d.get("replay", 0))
	left = int(d.get("left", 0))
	for k7: String in (d.get("goals", {}) as Dictionary).keys():
		goals[k7] = float((d["goals"] as Dictionary)[k7])
	for y: Variant in (d.get("played", []) as Array):
		played.append(int(y))
	for k8: String in (d.get("fair", {}) as Dictionary).keys():
		fair[k8] = float((d["fair"] as Dictionary)[k8])
	for k9: String in (d.get("seen", {}) as Dictionary).keys():
		var sn: Dictionary = (d["seen"] as Dictionary)[k9] as Dictionary
		seen[k9] = {"place": String(sn.get("place", "")), "v": float(sn.get("v", 1.0))}
