class_name Region
extends RefCounted
## Le groupe et ses territoires. Chaque village ouvert est une vraie partie (`Game`) avec sa caisse, ses biens et ses chantiers ;
## ceux où le joueur n'est pas continuent d'avancer au même rythme. Un seul village est affiché : `Game.region` n'existe que chez lui.
## Au-dessus : liaisons entre villages, services mutualisés, mouvements de trésorerie, fiscalité commune.

## Coefficients de chaque territoire : price (immobilier), land (terrains), build (chantiers), res (habitants), tour (visiteurs),
## snow (skieurs), firm (débouchés des entreprises), summer (saison d'été), charm (attractivité).
const PLACES: Array[Dictionary] = [
	{"id": "arcelles", "name": "Arcelles", "kind": "Village traditionnel", "alt": 1850, "at": Vector2(0.47, 0.55), "cost": 0, "worth": 0,
		"price": 1.0, "land": 1.0, "build": 1.0, "res": 1.0, "tour": 1.0, "snow": 1.0, "firm": 1.0, "summer": 0.0, "charm": 0.0,
		"text": "Là où tout a commencé.", "plus": "Équilibré en tout"},
	{"id": "soleane", "name": "Soléane", "kind": "Station familiale", "alt": 1420, "at": Vector2(0.79, 0.46), "cost": 450000, "worth": 2000000,
		"price": 1.05, "land": 1.05, "build": 1.03, "res": 1.25, "tour": 1.0, "snow": 1.1, "firm": 1.0, "summer": 0.25, "charm": 3.0,
		"text": "Un balcon plein sud, des familles qui cherchent à s'installer et des pistes douces.", "plus": "Beaucoup d'habitants, location à l'année"},
	{"id": "valmire", "name": "Valmire", "kind": "Vallée touristique", "alt": 980, "at": Vector2(0.22, 0.74), "cost": 700000, "worth": 3500000,
		"price": 1.2, "land": 1.5, "build": 1.22, "res": 1.0, "tour": 1.25, "snow": 0.55, "firm": 1.0, "summer": 1.0, "charm": 5.0,
		"text": "Un grand lac et une promenade. L'été y rapporte autant que l'hiver ailleurs.", "plus": "Pleine saison en juillet et août"},
	{"id": "forgeval", "name": "Forgeval", "kind": "Vallée industrielle", "alt": 760, "at": Vector2(0.68, 0.80), "cost": 600000, "worth": 4500000,
		"price": 0.72, "land": 0.55, "build": 0.76, "res": 1.35, "tour": 0.45, "snow": 0.5, "firm": 1.4, "summer": 0.0, "charm": -4.0,
		"text": "Des forges, des ateliers et des logements ouvriers. Peu de touristes, beaucoup de travail.", "plus": "Entreprises +40 %, chantiers 24 % moins chers"},
	{"id": "aulneval", "name": "Aulneval", "kind": "Réserve naturelle", "alt": 1300, "at": Vector2(0.17, 0.42), "cost": 850000, "worth": 6500000,
		"price": 1.35, "land": 2.0, "build": 1.38, "res": 0.7, "tour": 1.1, "snow": 0.8, "firm": 0.7, "summer": 0.6, "charm": 12.0,
		"text": "Forêts anciennes et silence. Peu de place pour bâtir, mais tout ce qui s'y construit est recherché.", "plus": "Attractivité très forte, biens rares"},
	{"id": "hautecime", "name": "Hautecime", "kind": "Station de prestige", "alt": 2340, "at": Vector2(0.55, 0.24), "cost": 1800000, "worth": 9000000,
		"price": 1.8, "land": 2.8, "build": 1.8, "res": 0.75, "tour": 1.35, "snow": 1.6, "firm": 0.8, "summer": 0.0, "charm": 10.0,
		"text": "Le plus haut village de la région, neige de novembre à mai et clientèle fortunée.", "plus": "Prix +80 %, skieurs +60 %"},
]

const GRANTS: Array[int] = [300000, 600000, 1000000]      ## dotation de départ proposée

## Routes possibles : [village, village, liaison rapide]. Un autocar partout ; en vallée le train, en altitude le téléphérique.
const ROUTES: Array[Array] = [[0, 1, "train"], [0, 2, "train"], [0, 3, "train"], [2, 3, "train"], [1, 3, "train"], [0, 4, "cable"], [2, 4, "cable"], [0, 5, "cable"], [1, 5, "cable"]]
const LINKS: Dictionary = {
	"bus": {"name": "Ligne d'autocars", "cost": 90000, "days": 20, "month": 3200, "fare": 5.0, "charm": 1.2, "tour": 0.05},
	"train": {"name": "Ligne de train", "cost": 1500000, "days": 150, "month": 9500, "fare": 21.0, "charm": 3.0, "tour": 0.16},
	"cable": {"name": "Téléphérique", "cost": 2200000, "days": 180, "month": 11500, "fare": 27.0, "charm": 4.5, "tour": 0.20},
}

## Services mutualisés du groupe : need = villages ouverts exigés.
const SERVICES: Array[Dictionary] = [
	{"id": "achats", "name": "Centrale d'achats", "cost": 140000, "month": 3500, "need": 2, "text": "Les chantiers coûtent 5 % de moins dans tous vos villages."},
	{"id": "forfait", "name": "Forfait commun", "cost": 160000, "month": 3000, "need": 2, "text": "Un seul forfait pour toutes vos pistes : 15 % de skieurs en plus dans les villages reliés."},
	{"id": "marque", "name": "Marque du groupe", "cost": 260000, "month": 6500, "need": 3, "text": "Une image commune et des campagnes : attractivité +4 partout."},
	{"id": "fiscal", "name": "Intégration fiscale", "cost": 90000, "month": 1200, "need": 2, "text": "Les pertes d'un village réduisent l'impôt des autres. Demande la holding."},
]

var away: Dictionary = {}                 ## numéro de territoire -> Game (villages ouverts où vous n'êtes pas)
var links: Array[Dictionary] = []         ## {a, b, kind, left, days}
var services: Array[String] = []
var pool: bool = false                    ## trésorerie centralisée
var keep: int = 100000                    ## caisse laissée à chaque village quand elle l'est
var last: Dictionary = {}                 ## dernier bilan du groupe {links, services, moved}
var lazy: bool = false                    ## en jeu : les villages lointains avancent par petites étapes
var story: Story = Story.new()             ## histoire et missions (sim/story.gd), clé facultative « story »
var _due: Dictionary = {}
var _month_due: bool = false
var _worth_day: int = -1
var _worth: int = 0


static func place(p: int) -> Dictionary:
	return PLACES[clampi(p, 0, PLACES.size() - 1)]


static func pname(p: int) -> String:
	return String(place(p)["name"])


## « de Soléane », « d'Arcelles ».
static func of_name(p: int) -> String:
	return ("d'" if pname(p).left(1) in ["A", "É", "O"] else "de ") + pname(p)


static func alt_text(p: int) -> String:
	return Catalog.money(int(place(p)["alt"])).replace(" €", "").replace("€", "").strip_edges()


# =============================================================================================
# Lecture
# =============================================================================================

func is_open(g: Game, p: int) -> bool:
	return p == g.place or away.has(p)


func opened(g: Game) -> Array[int]:
	var out: Array[int] = []
	for p: int in PLACES.size():
		if is_open(g, p):
			out.append(p)
	return out


func game_of(g: Game, p: int) -> Game:
	return g if p == g.place else away.get(p, null) as Game


## Valeur des villages où vous n'êtes pas, droits d'aménagement compris (recalculée une fois par jour).
func others_worth(g: Game) -> int:
	if _worth_day != g.day:
		_worth_day = g.day
		_worth = 0
		for p: int in away:
			_worth += (away[p] as Game).net_worth()
	return _worth + rights(g)


## Droits d'aménagement et liaisons, au prix payé (90 % pour les liaisons).
func rights(g: Game) -> int:
	var v: int = 0
	for p: int in opened(g):
		v += int(place(p)["cost"])
	for l: Dictionary in links:
		v += int(float(int((LINKS[String(l["kind"])] as Dictionary)["cost"])) * 0.9)
	return v


func link(a: int, b: int) -> Dictionary:
	for l: Dictionary in links:
		if (int(l["a"]) == a and int(l["b"]) == b) or (int(l["a"]) == b and int(l["b"]) == a):
			return l
	return {}


func linked(p: int) -> bool:
	for l: Dictionary in links:
		if int(l["left"]) <= 0 and (int(l["a"]) == p or int(l["b"]) == p):
			return true
	return false


# =============================================================================================
# Ouvrir un territoire, voyager
# =============================================================================================

func found_error(g: Game, p: int, grant: int) -> String:
	if is_open(g, p):
		return "Vous y êtes déjà installé."
	var home: Game = game_of(g, 0)
	if home != null and home.city.tier < 1:
		return "Arcelles doit d'abord devenir un village."
	var w: int = int(place(p)["worth"])
	if g.group_worth() < w:
		return "La région attend un groupe de %s de patrimoine. Vous en êtes à %s." % [Catalog.money(w), Catalog.money(g.group_worth())]
	var need: int = int(place(p)["cost"]) + grant
	if g.cash < need:
		return "Il vous manque %s." % Catalog.money(need - g.cash)
	return ""


func found(g: Game, p: int, grant: int) -> String:
	var err: String = found_error(g, p, grant)
	if err != "":
		return err
	var cost: int = int(place(p)["cost"])
	g.cash -= cost + grant
	g.acc["group_costs"] = int(g.acc.get("group_costs", 0)) + cost + grant
	var v: Game = Game.new()
	v.new_village(p, 20261212 + p * 977 + g.day, grant)
	_align(g, v)
	v.day = g.day
	v.next_auction_day = g.day + 30
	v.branch = true
	away[p] = v
	City.place = g.place
	_worth_day = -1
	refresh(g)
	g.flags["region_%d" % p] = true
	g.push_news("Vous vous installez à %s : droits d'aménagement %s, dotation %s." % [pname(p), Catalog.money(cost), Catalog.money(grant)], "goal")
	g.changed.emit()
	return ""


## Ce qui est commun au groupe : taux, conjoncture, structure fiscale, niveau de concurrence.
func _align(g: Game, v: Game) -> void:
	v.rate = g.rate
	v.firms.structure = g.firms.structure
	v.firms.phase = g.firms.phase
	v.firms.phase_left = g.firms.phase_left
	v.rivals.level = g.rivals.level


## Le joueur part pour un autre village : la partie affichée change de contenu, l'ancienne continue en arrière-plan.
func travel(g: Game, to: int) -> String:
	if to == g.place:
		return "Vous y êtes déjà."
	if not away.has(to):
		return "Ce territoire n'est pas encore ouvert."
	flush(g)
	g.region = null                  # le groupe voyage avec le joueur, pas avec le village
	var here_d: Dictionary = g.to_dict()
	var here: Game = Game.new()
	var there_d: Dictionary = (away[to] as Game).to_dict()
	there_d["markets"] = here_d["markets"]          # les placements sont ceux du groupe
	here_d.erase("markets")
	here.from_dict(here_d)
	here.branch = true
	here.region = null
	var done: Dictionary = {}
	for k: Variant in g.flags:
		if String(k).begins_with("m_") or String(k).begins_with("region_"):
			done[k] = g.flags[k]
	g.from_dict(there_d)
	g.flags.merge(done, true)        # un défi réussi ne se rejoue pas ailleurs
	g.branch = false
	away.erase(to)
	away[here.place] = here
	g.region = self
	City.place = g.place
	_worth_day = -1
	refresh(g)
	g.changed.emit()
	return ""


# =============================================================================================
# Trésorerie
# =============================================================================================

func transfer(g: Game, from: int, to: int, amount: int) -> String:
	var a: Game = game_of(g, from)
	var b: Game = game_of(g, to)
	if a == null or b == null or a == b or amount <= 0:
		return "Choisissez deux villages ouverts."
	if a.cash < amount:
		return "%s n'a que %s en caisse." % [pname(from), Catalog.money(a.cash)]
	a.cash -= amount
	b.cash += amount
	_worth_day = -1
	g.changed.emit()
	return ""


## Caution du groupe : une part de la capacité d'emprunt des autres villages profite à celui-ci.
func backing(g: Game) -> int:
	var t: int = 0
	for p: int in away:
		t += maxi(0, (away[p] as Game).borrow_room())
	return int(float(t) * 0.5)


# =============================================================================================
# Liaisons et services
# =============================================================================================

func link_error(g: Game, a: int, b: int, kind: String) -> String:
	if not is_open(g, a) or not is_open(g, b):
		return "Il faut être installé aux deux bouts de la ligne."
	var route: bool = false
	for r: Array in ROUTES:
		if ((int(r[0]) == a and int(r[1]) == b) or (int(r[0]) == b and int(r[1]) == a)) and (kind == "bus" or String(r[2]) == kind):
			route = true
	if not route:
		return "Le relief ne permet pas cette liaison."
	var l: Dictionary = link(a, b)
	if not l.is_empty() and (String(l["kind"]) == kind or kind == "bus"):
		return "Cette liaison existe déjà."
	if not l.is_empty() and int(l["left"]) > 0:
		return "Attendez la fin du chantier."
	var cost: int = int((LINKS[kind] as Dictionary)["cost"])
	return "Il vous manque %s." % Catalog.money(cost - g.cash) if g.cash < cost else ""


func build_link(g: Game, a: int, b: int, kind: String) -> String:
	var err: String = link_error(g, a, b, kind)
	if err != "":
		return err
	var d: Dictionary = LINKS[kind]
	g.cash -= int(d["cost"])
	g.acc["build"] = int(g.acc["build"]) + int(d["cost"])
	links.erase(link(a, b))
	links.append({"a": a, "b": b, "kind": kind, "left": int(d["days"]), "days": int(d["days"])})
	refresh(g)
	g.push_news("%s entre %s et %s : ouverture dans %s." % [String(d["name"]), pname(a), pname(b), Catalog.days(int(d["days"]))], "good")
	g.changed.emit()
	return ""


## Recettes moins exploitation d'une liaison, par mois.
func link_month(g: Game, a: int, b: int, kind: String) -> int:
	var d: Dictionary = LINKS[kind]
	var people: float = 0.0
	for p: int in [a, b]:
		var v: Game = game_of(g, p)
		if v != null:
			people += float(v.city.pop) + float(v.city.tourists) * 0.7
	return int(people * float(d["fare"])) - int(d["month"])


func service_error(g: Game, id: String) -> String:
	for s: Dictionary in SERVICES:
		if String(s["id"]) != id:
			continue
		if services.has(id):
			return "Déjà en place."
		if opened(g).size() < int(s["need"]):
			return "Demande %d villages ouverts." % int(s["need"])
		if id == "fiscal" and g.firms.structure < 2:
			return "Demande la holding (Banque, puis Structure)."
		if g.cash < int(s["cost"]):
			return "Il vous manque %s." % Catalog.money(int(s["cost"]) - g.cash)
		return ""
	return "Service inconnu."


func start_service(g: Game, id: String) -> String:
	var err: String = service_error(g, id)
	if err != "":
		return err
	for s: Dictionary in SERVICES:
		if String(s["id"]) == id:
			g.cash -= int(s["cost"])
			g.acc["group_costs"] = int(g.acc.get("group_costs", 0)) + int(s["cost"])
			services.append(id)
			g.push_news("%s : en place dans tout le groupe." % String(s["name"]), "good")
	refresh(g)
	g.changed.emit()
	return ""


func stop_service(g: Game, id: String) -> void:
	services.erase(id)
	refresh(g)
	g.changed.emit()


## Recalcule ce que le groupe apporte à chaque village.
func refresh(g: Game) -> void:
	for p: int in opened(g):
		var v: Game = game_of(g, p)
		var charm: float = 4.0 if services.has("marque") else 0.0
		var tour: float = 0.0
		for l: Dictionary in links:
			if int(l["left"]) > 0 or (int(l["a"]) != p and int(l["b"]) != p):
				continue
			var o: Game = game_of(g, int(l["b"]) if int(l["a"]) == p else int(l["a"]))
			var k: float = 0.55 + 0.25 * float(o.city.tier)
			charm += float((LINKS[String(l["kind"])] as Dictionary)["charm"]) * k
			tour += float((LINKS[String(l["kind"])] as Dictionary)["tour"]) * k
		v.group_charm = charm
		v.group_tour = tour
		v.city.group_rebate = 0.05 if services.has("achats") else 0.0
		v.city.domain.reach = float(place(p)["snow"]) * (1.15 if services.has("forfait") and linked(p) else 1.0) * story.snow_factor(v)


# =============================================================================================
# Le temps
# =============================================================================================

## Un jour du groupe. En jeu (`lazy`), les villages lointains n'avancent pas tous dans la même image : `tick` les
## rattrape un par un juste après, et tout est à jour avant un voyage, une sauvegarde ou une clôture.
func step_day(g: Game) -> void:
	for p: int in away:
		_due[p] = int(_due.get(p, 0)) + 1
	if g.day % Catalog.DAYS_PER_MONTH == 0:
		_month_due = true
	for l: Dictionary in links:
		if int(l["left"]) > 0:
			l["left"] = int(l["left"]) - 1
			if int(l["left"]) == 0:
				g.push_news("%s ouverte entre %s et %s." % [String((LINKS[String(l["kind"])] as Dictionary)["name"]), pname(int(l["a"])), pname(int(l["b"]))], "good")
				refresh(g)
	story.step_day(g)
	if not lazy:
		flush(g)


## Avance un village lointain d'un jour. Rend vrai s'il reste du travail.
func tick(g: Game) -> bool:
	for p: int in _due:
		var v: Game = away.get(p, null) as Game
		if v != null:
			_align(g, v)
			v.step_day()
			City.place = g.place
		_due[p] = int(_due[p]) - 1
		if int(_due[p]) <= 0 or v == null:
			_due.erase(p)
		return true
	if _month_due:
		_month_due = false
		_close_month(g)
	return false


func flush(g: Game) -> void:
	while tick(g):
		pass


func _close_month(g: Game) -> void:
	refresh(g)
	var got: int = 0
	for l: Dictionary in links:
		if int(l["left"]) <= 0:
			got += link_month(g, int(l["a"]), int(l["b"]), String(l["kind"]))
	var fees: int = 0
	for s: Dictionary in SERVICES:
		if services.has(String(s["id"])):
			fees += int(s["month"])
	g.cash += got - fees
	var moved: int = 0
	if pool:
		for p: int in away:
			var v: Game = away[p]
			var x: int = v.cash - keep
			if x > 0:
				v.cash -= x
				g.cash += x
				moved += x
			elif v.cash < 0 and g.cash > 0:
				var help: int = mini(g.cash, -v.cash)
				v.cash += help
				g.cash -= help
				moved -= help
	if services.has("fiscal"):
		_share_losses(g)
	last = {"links": got, "services": fees, "moved": moved}
	g.acc["group"] = int(g.acc.get("group", 0)) + got - fees + moved
	_worth_day = -1


## Les déficits de tous les villages vont à celui qui paie le plus d'impôt.
func _share_losses(g: Game) -> void:
	var sum: int = 0
	var best: Game = null
	for p: int in opened(g):
		var v: Game = game_of(g, p)
		sum += v.firms.deficit
		v.firms.deficit = 0
		if best == null or int(v.last_report.get("tax", 0)) > int(best.last_report.get("tax", 0)):
			best = v
	best.firms.deficit = sum


# =============================================================================================
# Sauvegarde
# =============================================================================================

func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for p: int in away:
		var d: Dictionary = (away[p] as Game).to_dict()
		d.erase("markets")   # les placements voyagent avec le joueur
		out[str(p)] = d
	return {"away": out, "links": links.duplicate(true), "services": services.duplicate(), "pool": pool, "keep": keep, "last": last.duplicate(), "story": story.to_dict()}


static func from_dict(d: Dictionary) -> Region:
	var r: Region = Region.new()
	var aw: Dictionary = d.get("away", {}) as Dictionary
	for key: Variant in aw:
		var p: int = int(String(key))
		var v: Game = Game.new()
		if p >= 0 and p < PLACES.size() and v.from_dict(aw[key] as Dictionary) and v.city != null:
			v.branch = true
			v.region = null
			r.away[p] = v
	for l: Variant in (d.get("links", []) as Array):
		var e: Dictionary = l as Dictionary
		if LINKS.has(String(e.get("kind", ""))):
			r.links.append({"a": int(e["a"]), "b": int(e["b"]), "kind": String(e["kind"]), "left": int(e.get("left", 0)), "days": maxi(1, int(e.get("days", 1)))})
	for s: Variant in (d.get("services", []) as Array):
		r.services.append(String(s))
	r.pool = bool(d.get("pool", false))
	r.keep = int(d.get("keep", 100000))
	r.last = (d.get("last", {}) as Dictionary).duplicate()
	r.story = Story.from_dict(d.get("story", {}) as Dictionary)
	return r
