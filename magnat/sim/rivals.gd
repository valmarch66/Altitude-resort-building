class_name Rivals
extends RefCounted
## Les six concurrents du Hameau : argent, humeur, terrains, chantiers, entreprises, propositions.
## Leur identité est dans Catalog.RIVALS ; un bien, une parcelle ou un chantier leur appartient quand son owner vaut indice + 1.

const LEVELS: Array[Array] = [
	["Paisible", "Ils bâtissent de leur côté et enchérissent peu."],
	["Normal", "Ils achètent des terrains, visent les bons lots et tiennent tête en salle."],
	["Compétitif", "Ils raflent les terrains près de vous et montent plus haut aux enchères."]]
const ACTIVITY: Array[float] = [0.4, 1.0, 1.7]
const OFFER_DAYS: int = 45
const TROUBLE_MONTHS: int = 7

var level: int = 1
var mood: Array[int] = []        ## 0 (ennemi) à 100 (allié), 50 au départ
var trouble: Array[int] = []     ## mois de difficulté restants
var gone: Array[bool] = []       ## racheté par le joueur
var lands: Array[Dictionary] = []    ## terrains réservés : {p, who, left (mois avant chantier)}
var offers: Array[Dictionary] = []   ## propositions : {kind "lot"|"copro", who, until, ...}
var deals: Array[Dictionary] = []    ## copromotions en cours : {who, put, left (mois)}


func _init() -> void:
	for i: int in Catalog.RIVALS.size():
		mood.append(50)
		trouble.append(0)
		gone.append(false)


## Val Sorbier garde ses trois concurrents d'origine ; le Hameau en compte six.
static func total(g: Game) -> int:
	return Catalog.RIVALS.size() if g.city != null else 3


static func who(i: int) -> Dictionary:
	return Catalog.RIVALS[i]


func active(g: Game, i: int) -> bool:
	return i < total(g) and not gone[i]


func shift(i: int, d: int) -> void:
	mood[i] = clampi(mood[i] + d, 0, 100)


static func mood_name(v: int) -> String:
	return "Allié" if v >= 75 else ("Cordial" if v >= 58 else ("Neutre" if v >= 40 else ("Tendu" if v >= 22 else "Hostile")))


# ---- Ce qu'ils possèdent --------------------------------------------------------------------------

func firms_of(g: Game, i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: Dictionary in g.firms.list:
		if int(f.get("rival", 0)) == i + 1 and float(f["share"]) < 1.0:
			out.append(f)
	return out


func lands_of(i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in lands:
		if int(d["who"]) == i + 1:
			out.append(d)
	return out


func sites_of(g: Game, i: int) -> int:
	var n: int = 0
	if g.city != null:
		for k: Variant in g.city.sites:
			if int((g.city.sites[k] as Dictionary)["owner"]) == i + 1:
				n += 1
	return n


## Biens, terrains et entreprises, sans sa caisse.
func assets(g: Game, i: int) -> int:
	var v: int = 0
	for l: Lot in g.lots:
		if l.owner == i + 1:
			v += g.value_of(l)
	if g.city != null:
		for d: Dictionary in lands_of(i):
			v += g.city.parcel_price(g, int(d["p"]))
		for f: Dictionary in firms_of(g, i):
			v += maxi(0, int(float(g.firms.worth(g, f)) * (1.0 - float(f["share"]))))
	return v


# ---- Un mois chez les concurrents -----------------------------------------------------------------

func close_month(g: Game) -> void:
	if g.city == null:
		return
	var act: float = ACTIVITY[level]
	for i: int in total(g):
		if gone[i]:
			continue
		if g.markets.stake(i) >= Markets.SEAT and mood[i] < 75:
			shift(i, 1)      # un actionnaire au conseil, ça crée des liens
		var held: int = assets(g, i)
		var pace: float = [0.7, 1.0, 1.25][level]
		g.rival_cash[i] += int((float(held) * 0.0042 + 9000.0 * float(g.city.tier + 1)) * pace * g.firms.conj())
		if trouble[i] > 0:
			_struggle(g, i)
			continue
		var weak: bool = g.firms.phase == 2 and held > 300000
		if weak and g.rng.next_float() < (0.10 if float(who(i)["deal"][1]) < 0.8 else 0.035):
			trouble[i] = TROUBLE_MONTHS
			g.rival_cash[i] = int(float(g.rival_cash[i]) * 0.35)
			g.push_news("%s est en difficulté : ses biens se vendent au rabais, et le groupe entier est à reprendre." % String(who(i)["name"]), "deal")
			continue
		if g.rng.next_float() < 0.10 * act:
			_grab_land(g, i)
	_build(g)
	if g.rng.next_float() < 0.14 * act:
		_take_firm(g)
	_expire(g)
	if offers.size() < 2 and g.rng.next_float() < 0.34:
		_propose(g)
	_step_deals(g)


func _struggle(g: Game, i: int) -> void:
	trouble[i] -= 1
	if trouble[i] <= 0:
		g.rival_cash[i] += 150000
		g.push_news("%s se redresse." % String(who(i)["name"]), "rival")
		return
	var n: int = 0
	for l: Lot in g.lots:
		if l.owner == i + 1 and not l.listed and l.kind != "hotel" and n < 2:
			g.list_private(l, "pressé")
			n += 1


## Réserve un terrain bien placé, plus près de vos biens quand les relations sont mauvaises.
func _grab_land(g: Game, i: int) -> void:
	var c: City = g.city
	var r: Dictionary = who(i)
	if lands_of(i).size() >= (2 if String(r["taste"]) == "land" else 1) or lands.size() + (g.empire.sale["ps"] as Array if not g.empire.sale.is_empty() else []).size() >= 2 + level * 2:
		return
	var mine: Array[Vector2] = []
	for q: int in City.parcel_count():
		if c.owner[q] == City.PLAYER:
			mine.append(City.center(q))
	var best: int = -1
	var bs: float = -INF
	var free: int = 0
	for p: int in City.parcel_count():
		if c.owner[p] != City.COMMUNE or not c.buildable[p] or not c.is_empty(p) or not c.road_access(p):
			continue
		if g.empire.on_sale(p):
			continue
		free += 1
		var s: float = float(c.parcel_price(g, p)) * g.rng.range_float(0.75, 1.2)
		if g.empire.at_peace(i):
			for m0: Vector2 in mine:
				if m0.distance_to(City.center(p)) < 60.0:
					s *= 0.2
					break
		elif level == 2 or mood[i] < 30:
			for m: Vector2 in mine:
				if m.distance_to(City.center(p)) < 60.0:
					s *= 1.3
					break
		if s > bs:
			bs = s
			best = p
	if best < 0 or free < 8:       # il reste toujours de quoi bâtir pour le joueur
		return
	var price: int = c.parcel_price(g, best)
	if g.rival_cash[i] < price * 3:
		return
	g.rival_cash[i] -= price
	c.owner[best] = i + 1
	c.version += 1
	lands.append({"p": best, "who": i + 1, "left": g.rng.range_int(2, 5)})
	var dk: int = Catalog.DISTRICTS.find(Catalog.district(City.district_at(City.center(best))))
	if dk >= 0:
		g.district_boost[dk] += 0.02
	g.push_news("%s achète un terrain à la commune (%s). Les prix montent autour." % [String(r["name"]), Catalog.money(price)], "rival")



func _build(g: Game) -> void:
	var c: City = g.city
	for d: Dictionary in lands.duplicate():
		d["left"] = int(d["left"]) - 1
		if int(d["left"]) > 0:
			continue
		var i: int = int(d["who"]) - 1
		var p: int = int(d["p"])
		if gone[i] or c.owner[p] != i + 1 or not c.is_empty(p):
			lands.erase(d)
			continue
		var pick: String = ""
		for id: Variant in (who(i)["builds"] as Array):
			var it: Dictionary = City.item(String(id))
			if c.permit_error(String(id)) == "" and g.rival_cash[i] >= int(float(int(it["cost"])) * 0.35):
				pick = String(id)
				break
		if pick == "" or trouble[i] > 0:
			d["left"] = 3
			continue
		lands.erase(d)
		start_site(g, i, p, pick)


func start_site(g: Game, i: int, p: int, id: String) -> void:
	var it: Dictionary = City.item(id)
	g.rival_cash[i] -= int(float(int(it["cost"])) * 0.35)
	g.city._new_site(g, it, p, g.city.facing(p), i + 1)
	g.city.owner[p] = i + 1
	g.push_news("%s lance un chantier : %s." % [String(who(i)["name"]), String(it["name"]).to_lower()], "rival")


## Qui bâtit sur une parcelle zonée : un concurrent du métier, ou un particulier (-1).
func builder(g: Game, z: int, id: String) -> int:
	if g.rng.next_float() > [0.25, 0.42, 0.62][level]:
		return City.PRIVATE
	var pool: Array[int] = []
	for i: int in total(g):
		if active(g, i) and trouble[i] <= 0 and (who(i)["zones"] as Array).has(z) and g.rival_cash[i] >= int(float(int(City.item(id)["cost"])) * 0.35):
			pool.append(i)
	if pool.is_empty():
		return City.PRIVATE
	var pick: int = pool[g.rng.range_int(0, pool.size() - 1)]
	g.rival_cash[pick] -= int(float(int(City.item(id)["cost"])) * 0.35)
	return pick + 1


## Rachat d'une affaire familiale, surtout par le groupe industriel.
func _take_firm(g: Game) -> void:
	var i: int = 4 if active(g, 4) and g.rng.next_float() < 0.75 else 0
	if not active(g, i) or trouble[i] > 0 or firms_of(g, i).size() >= 1 + level:
		return
	for f: Dictionary in g.firms.list:
		if float(f["share"]) > 0.0 or int(f.get("rival", 0)) > 0 or not Firms.is_open(g, f):
			continue
		var price: int = g.firms.buy_price(g, f, 1.0)
		if g.rival_cash[i] < price:
			continue
		g.rival_cash[i] -= price
		f["rival"] = i + 1
		g.push_news("%s rachète une affaire familiale : %s." % [String(who(i)["name"]), Firms.label(f).to_lower()], "rival")
		return


# ---- Propositions et copromotions -----------------------------------------------------------------

func _expire(g: Game) -> void:
	for o: Dictionary in offers.duplicate():
		if g.day >= int(o["until"]) or gone[int(o["who"]) - 1] or not _valid(g, o):
			offers.erase(o)


func _valid(g: Game, o: Dictionary) -> bool:
	if String(o["kind"]) == "lot":
		var l: Lot = g.lot(int(o["lot"]))
		return l != null and l.owner == 0 and not l.in_works() and not l.selling
	return true


func _propose(g: Game) -> void:
	var pool: Array[int] = []
	for i: int in total(g):
		if active(g, i) and trouble[i] <= 0 and mood[i] >= 25:
			pool.append(i)
	if pool.is_empty():
		return
	var i2: int = pool[g.rng.range_int(0, pool.size() - 1)]
	var r: Dictionary = who(i2)
	var mine: Array[Lot] = []
	for l: Lot in g.my_lots():
		if not l.in_works() and not l.selling and l.kind != "hotel" and g.value_of(l) * 1.1 < float(g.rival_cash[i2]):
			mine.append(l)
	if not mine.is_empty() and g.rng.next_float() < 0.5:
		var l2: Lot = mine[g.rng.range_int(0, mine.size() - 1)]
		var price: int = int(float(g.value_of(l2)) * (1.02 + g.rng.range_float(0.0, 0.09) + float(mood[i2]) * 0.0006) / 1000.0) * 1000
		offers.append({"kind": "lot", "who": i2 + 1, "until": g.day + OFFER_DAYS, "lot": l2.id, "price": price})
		g.push_news("%s vous propose %s pour %s." % [String(r["name"]), Catalog.money(price), l2.title().to_lower()], "deal")
		return
	if g.cash < 150000 or deals.size() >= 2:
		return
	var put: int = clampi(int(float(g.cash) * 0.16 / 10000.0) * 10000, 30000, 600000)
	offers.append({"kind": "copro", "who": i2 + 1, "until": g.day + OFFER_DAYS, "put": put, "months": g.rng.range_int(8, 13)})
	g.push_news("%s vous propose de bâtir ensemble : %s à mettre." % [String(r["name"]), Catalog.money(put)], "deal")


## Gain espéré et chance de réussite d'une copromotion, selon le caractère du partenaire et la conjoncture.
func odds(g: Game, o: Dictionary) -> Dictionary:
	var d: Array = who(int(o["who"]) - 1)["deal"] as Array
	return {"gain": float(d[0]), "chance": clampf(float(d[1]) + (g.firms.conj() - 1.0) * 0.5, 0.4, 0.98), "loss": minf(0.6, float(d[0]) * 1.8)}


func accept(g: Game, k: int) -> String:
	if k < 0 or k >= offers.size():
		return "Cette proposition n'est plus valable."
	var o: Dictionary = offers[k]
	var i: int = int(o["who"]) - 1
	if not _valid(g, o):
		offers.erase(o)
		return "Cette proposition n'est plus valable."
	if String(o["kind"]) == "lot":
		var l: Lot = g.lot(int(o["lot"]))
		var price: int = int(o["price"])
		g._complete_sale(l, price, false)
		l.owner = i + 1
		g.rival_cash[i] -= price
	else:
		var put: int = int(o["put"])
		if g.cash < put:
			return "Il vous manque %s." % Catalog.money(put - g.cash)
		g.cash -= put
		g.acc["partners"] = int(g.acc.get("partners", 0)) - put
		var q: Dictionary = odds(g, o)
		deals.append({"who": i + 1, "put": put, "left": int(o["months"]), "months": int(o["months"]), "gain": q["gain"], "chance": q["chance"], "loss": q["loss"]})
		g.push_news("Copromotion signée avec %s : %s engagés." % [String(who(i)["name"]), Catalog.money(put)], "good")
	shift(i, 9)
	g.flags["partner"] = true
	offers.erase(o)
	g.changed.emit()
	return ""


func refuse(g: Game, k: int) -> void:
	if k >= 0 and k < offers.size():
		shift(int(offers[k]["who"]) - 1, -2)
		offers.remove_at(k)
		g.changed.emit()


func deals_value() -> int:
	var v: int = 0
	for d: Dictionary in deals:
		v += int(d["put"])
	return v


func _step_deals(g: Game) -> void:
	for d: Dictionary in deals.duplicate():
		d["left"] = int(d["left"]) - 1
		var i: int = int(d["who"]) - 1
		if int(d["left"]) > 0:
			continue
		var ok: bool = g.rng.next_float() < float(d["chance"])
		var put: int = int(d["put"])
		var win: int = int(float(put) * (float(d["gain"]) if ok else -float(d["loss"])))
		var tax: int = int(float(maxi(0, win)) * (Firms.FIRM_TAX if g.firms.structure >= 1 else Catalog.FLAT_TAX))
		g.cash += put + win - tax
		g.acc["partners"] = int(g.acc.get("partners", 0)) + put + win - tax
		deals.erase(d)
		g.push_news("Copromotion avec %s : %s %s." % [String(who(i)["name"]), "vous gagnez" if ok else "les ventes ont déçu, vous perdez", Catalog.money(absi(win))], "good" if ok else "bad")
		shift(i, 4 if ok else -3)


# ---- Racheter un terrain ou un groupe -------------------------------------------------------------

func land_price(g: Game, d: Dictionary) -> int:
	return int(float(g.city.parcel_price(g, int(d["p"]))) * (1.45 - float(mood[int(d["who"]) - 1]) * 0.003) / 500.0) * 500


func buy_land(g: Game, d: Dictionary) -> String:
	if not lands.has(d):
		return "Le chantier a déjà commencé."
	var price: int = land_price(g, d)
	if g.cash < price:
		return "Il vous manque %s." % Catalog.money(price - g.cash)
	var p: int = int(d["p"])
	g.cash -= price
	g.acc["purchases"] = int(g.acc["purchases"]) + price
	g.rival_cash[int(d["who"]) - 1] += price
	g.city.owner[p] = City.PLAYER
	g.city.land_paid[str(p)] = price
	g.city.version += 1
	lands.erase(d)
	g.push_news("Terrain racheté à %s pour %s." % [String(who(int(d["who"]) - 1)["name"]), Catalog.money(price)], "good")
	g.changed.emit()
	return ""


## Prix du groupe : au rabais s'il est en difficulté, avec une forte prime s'il va bien (et seulement si vous êtes bien plus gros).
func takeover_price(g: Game, i: int) -> int:
	# Vos actions servent de monnaie d'échange : le reste se paie comptant.
	var full: float = float(assets(g, i)) * (0.86 if trouble[i] > 0 else 1.35)
	return int(maxf(full * 0.15, full - float(g.markets.position_value(Markets.rival_id(i)))) / 1000.0) * 1000


func takeover_error(g: Game, i: int) -> String:
	if gone[i]:
		return "Ce groupe est déjà à vous."
	if assets(g, i) < 50000:
		return "Ce groupe ne possède encore presque rien ici."
	if trouble[i] <= 0 and g.net_worth() < (1 if g.markets.stake(i) >= Markets.BLOCK else 3) * (assets(g, i) + maxi(0, g.rival_cash[i])):
		return "%s ne vendra que si votre patrimoine dépasse trois fois le sien, si vous détenez un tiers de ses actions, ou s'il traverse une crise." % String(who(i)["lead"])
	if g.cash < takeover_price(g, i):
		return "Il vous manque %s." % Catalog.money(takeover_price(g, i) - g.cash)
	return ""


func takeover(g: Game, i: int) -> String:
	var err: String = takeover_error(g, i)
	if err != "":
		return err
	var price: int = takeover_price(g, i)
	g.cash -= price
	g.acc["purchases"] = int(g.acc["purchases"]) + price
	absorb(g, i, price)
	g.flags["takeover"] = true
	g.push_news("Vous rachetez %s pour %s : ses biens, ses terrains et ses entreprises sont à vous." % [String(who(i)["name"]), Catalog.money(price)], "goal")
	g.changed.emit()
	return ""


## Tout ce que possède le concurrent passe au joueur, pour un prix total réparti sur chaque bien (rachat ou fusion).
func absorb(g: Game, i: int, price: int) -> void:
	var total_v: float = float(maxi(1, assets(g, i)))
	g.markets.swap(Markets.rival_id(i), float(assets(g, i)) * (0.86 if trouble[i] > 0 else 1.35) * 0.85)
	for l: Lot in g.lots:
		if l.owner == i + 1:
			l.buy_price = int(float(price) * float(g.value_of(l)) / total_v)
			l.owner = 0
			l.listed = false
			l.buy_day = g.day
			l.invested = 0
			l.loan_left = 0
			l.loan_monthly = 0
			l.rent_mode = "exploit" if l.venture != "" else ""
			l.tenant = false
			l.selling = false
	for d: Dictionary in lands_of(i):
		var p: int = int(d["p"])
		g.city.land_paid[str(p)] = int(float(price) * float(g.city.parcel_price(g, p)) / total_v)
		g.city.owner[p] = City.PLAYER
		lands.erase(d)
	for f: Dictionary in firms_of(g, i):
		f["put"] = int(f["put"]) + int(float(price) * float(maxi(0, g.firms.worth(g, f))) * (1.0 - float(f["share"])) / total_v)
		f["share"] = 1.0
		f["rival"] = 0
		g.flags["firm"] = true
	for k: Variant in g.city.sites:       # ses chantiers passent à des particuliers
		var s: Dictionary = g.city.sites[k]
		if int(s["owner"]) == i + 1:
			s["owner"] = City.PRIVATE
			g.city.owner[int(s["parcel"])] = City.PRIVATE
	gone[i] = true
	trouble[i] = 0
	g.city.version += 1
	g.firms.refresh(g)
	Ventures.refresh_effects(g)


# ---- Sauvegarde (clé optionnelle « rivals ») --------------------------------------------------------

func to_dict() -> Dictionary:
	return {"level": level, "mood": mood.duplicate(), "trouble": trouble.duplicate(), "gone": gone.duplicate(), "lands": lands.duplicate(true),
		"offers": offers.duplicate(true), "deals": deals.duplicate(true)}


static func from_dict(d: Dictionary) -> Rivals:
	var r: Rivals = Rivals.new()
	r.level = clampi(int(d.get("level", 1)), 0, 2)
	var m: Array = d.get("mood", []) as Array
	var t: Array = d.get("trouble", []) as Array
	var x: Array = d.get("gone", []) as Array
	for i: int in Catalog.RIVALS.size():
		if i < m.size():
			r.mood[i] = int(m[i])
		if i < t.size():
			r.trouble[i] = int(t[i])
		if i < x.size():
			r.gone[i] = bool(x[i])
	for e: Variant in (d.get("lands", []) as Array):
		var a: Dictionary = e as Dictionary
		r.lands.append({"p": int(a["p"]), "who": int(a["who"]), "left": int(a["left"])})
	for e2: Variant in (d.get("offers", []) as Array):
		r.offers.append((e2 as Dictionary).duplicate())
	for e3: Variant in (d.get("deals", []) as Array):
		r.deals.append((e3 as Dictionary).duplicate())
	return r
