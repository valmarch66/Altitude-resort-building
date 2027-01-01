class_name Quarters
extends RefCounted
## Les quartiers du village. Chacun a une cote (0 à 5 étoiles) qui suit ce qu'on y trouve : services, parcs, commerces, transports, vie.
## La cote et les embellissements payés par le joueur font monter le prix du terrain et des biens ; un quartier favorisé attire
## d'abord les promoteurs. Clé de sauvegarde facultative « quarters » : sans elle, toutes les cotes partent de zéro.

const IDS: Array[String] = ["centre", "front", "adret", "granges", "bois"]
const NAMES: Dictionary = {"centre": "Vieille ville", "front": "Front de neige", "adret": "Quartier de l'Adret", "granges": "Hameau des Granges", "bois": "Nouveau quartier des Bois"}
const TEXTS: Dictionary = {"centre": "Le cœur ancien : la chapelle, les premières maisons, les commerces.", "front": "Skis aux pieds, au départ des remontées.",
	"adret": "Plein soleil, pour les belles adresses.", "granges": "Vieilles fermes et calme, à l'ouest.", "bois": "Terrains neufs sous les mélèzes : tout reste à dessiner."}

## Embellissements : cost et days ; lift : hausse durable du foncier ; only : quartiers concernés (vide : tous).
const WORKS: Array[Dictionary] = [
	{"id": "rues", "name": "Rues pavées et lanternes", "cost": 160000, "days": 45, "lift": 0.05, "only": [], "text": "Pavés, trottoirs dégagés et lumière chaude le soir."},
	{"id": "jardins", "name": "Allées plantées et jardins", "cost": 110000, "days": 35, "lift": 0.04, "only": [], "text": "Arbres, bancs et petites places entre les maisons."},
	{"id": "patrimoine", "name": "Façades restaurées", "cost": 260000, "days": 70, "lift": 0.08, "only": ["centre", "granges"], "text": "Fresques, vieux bois et toits de lauze remis en état."},
	{"id": "pieton", "name": "Cœur piéton", "cost": 190000, "days": 50, "lift": 0.06, "only": ["centre", "front"], "text": "Les voitures restent à l'entrée, les terrasses gagnent la rue."},
	{"id": "eco", "name": "Écoquartier", "cost": 280000, "days": 75, "lift": 0.08, "only": ["bois", "adret"], "text": "Chaufferie au bois, réseaux neufs et cheminements doux."},
	{"id": "vue", "name": "Promenade et belvédère", "cost": 150000, "days": 40, "lift": 0.05, "only": ["adret", "front", "bois", "granges"], "text": "Un sentier éclairé, des bancs, et tout le massif en face."},
]
## Ce qui fait la cote : clé, libellé, poids.
const PARTS: Array[Array] = [["services", "Services publics", 0.30], ["parcs", "Parcs et places", 0.20], ["commerces", "Commerces", 0.20], ["transports", "Rues et transports", 0.15], ["vie", "Vie de quartier", 0.15]]
const SERVICES: Array[String] = ["ecole", "medical", "poste", "pompiers"]
const STAR_LIFT: float = 0.03          ## par étoile
const FOCUS_WAIT: int = 90             ## jours avant de changer de quartier favorisé
const FOCUS_PULL: float = 1.7          ## les promoteurs y bâtissent d'abord

var note: Dictionary = {}              ## quartier -> cote, 0 à 5
var works: Dictionary = {}             ## quartier -> {embellissement -> jours restants, 0 = fini}
var focus: String = ""
var focus_day: int = -999
var paid: int = 0


static func work(id: String) -> Dictionary:
	for w: Dictionary in WORKS:
		if String(w["id"]) == id:
			return w
	return {}


static func at(p: int) -> String:
	return City.district_at(City.center(p))


static func options(q: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w: Dictionary in WORKS:
		if (w["only"] as Array).is_empty() or (w["only"] as Array).has(q):
			out.append(w)
	return out


func stars(q: String) -> float:
	return float(note.get(q, 0.0))


func works_lift(q: String) -> float:
	var t: float = 0.0
	var d: Dictionary = works.get(q, {}) as Dictionary
	for k: Variant in d:
		if int(d[k]) <= 0:
			t += float(work(String(k)).get("lift", 0.0))
	return t


## Coefficient du quartier sur le prix du terrain (1 = quartier sans atout).
func lift(q: String) -> float:
	return 1.0 + stars(q) * STAR_LIFT + works_lift(q)


func pull(p: int) -> float:
	return FOCUS_PULL if focus != "" and at(p) == focus else 1.0


## Notes de 0 à 1 par critère, pour un quartier.
func parts(g: Game, q: String) -> Dictionary:
	var c: City = g.city
	var ps: Array[int] = []
	var homes: int = 0
	var shops: float = 0.0
	for b: Building in g.buildings:
		if b.lots.is_empty() or b.kind == "gone":
			continue
		var bp: int = City.parcel_at(b.x, b.z)
		if bp < 0 or at(bp) != q:
			continue
		ps.append(bp)
		homes += 1
		for id: int in b.lots:
			if g.lots[id].kind in ["commerce", "venue"]:
				shops += 1.0
	for f: Dictionary in g.firms.list:
		if String(f["id"]) == "sherpa" and Firms.is_open(g, f) and at(int(f["p"])) == q:
			shops += 2.0 + float(int(f["level"]))
	var out: Dictionary = {"services": 0.0, "parcs": 0.0, "commerces": clampf(shops / 6.0, 0.0, 1.0), "transports": 0.0, "vie": clampf(float(homes) / 12.0, 0.0, 1.0)}
	if ps.is_empty():
		return out
	var sv: float = 0.0
	var pk: float = 0.0
	var tr: float = 0.0
	for p: int in ps:
		var n: float = 0.2 if c.has_civic("mairie") else 0.0
		for s: String in SERVICES:
			n += 0.2 if c.covered(s, p) else 0.0
		sv += n
		var green: float = 0.7 if c.covered("parc", p) else 0.0
		green += 0.35 * float(c.charm(p))
		for o: int in c._neighbors(p):
			if c.feature[o] == City.F_PLACE:
				green += 0.4
				break
		pk += minf(1.0, green)
		tr += minf(1.0, (0.5 if c.on_avenue(p) else 0.0) + (0.5 if c.served_by_line(p) else 0.0) + (0.4 if c.rail_open() and City.center(c.station_parcel()).distance_to(City.center(p)) <= City.RAIL_RADIUS else 0.0))
	out["services"] = sv / float(ps.size())
	out["parcs"] = pk / float(ps.size())
	out["transports"] = tr / float(ps.size())
	return out


static func score(p: Dictionary) -> float:
	var t: float = 0.0
	for k: Array in PARTS:
		t += float(p[k[0]]) * float(k[2])
	return t * 5.0


## Prix moyen d'un terrain constructible du quartier.
static func land_price(g: Game, q: String) -> int:
	var t: float = 0.0
	var n: int = 0
	for p: int in City.parcel_count():
		if g.city.buildable[p] and at(p) == q and g.city.road_access(p):
			t += float(g.city.parcel_price(g, p))
			n += 1
	return int(t / float(maxi(1, n)) / 500.0) * 500


## Terrains à la commune encore à vendre au bord d'une rue.
static func free_land(g: Game, q: String) -> int:
	var n: int = 0
	for p: int in City.parcel_count():
		if g.city.owner[p] == City.COMMUNE and g.city.buildable[p] and g.city.is_empty(p) and at(p) == q and g.city.road_access(p):
			n += 1
	return n


## Ce que le quartier vous rapporte : vos biens et vos terrains à l'intérieur.
static func holdings(g: Game, q: String) -> int:
	var t: int = 0
	for l: Lot in g.lots:
		if l.owner == 0:
			var b: Building = g.building_of(l)
			var p: int = City.parcel_at(b.x, b.z)
			if p >= 0 and at(p) == q:
				t += g.value_of(l)
	for p2: int in City.parcel_count():
		if g.city.owner[p2] == City.PLAYER and g.city.is_empty(p2) and at(p2) == q:
			t += g.city.parcel_price(g, p2)
	return t


## Conseil : le critère le plus faible.
static func advice(p: Dictionary) -> String:
	var worst: String = "vie"
	var v: float = 2.0
	for k: Array in PARTS:
		if float(p[k[0]]) < v:
			v = float(p[k[0]])
			worst = String(k[0])
	match worst:
		"services":
			return "Il manque surtout des services : école, centre médical, poste ou caserne à portée."
		"parcs":
			return "Il manque surtout du vert : un parc ou une place publique."
		"commerces":
			return "Il manque surtout des commerces : zone Commerce, boutiques ou supermarché."
		"transports":
			return "Il manque surtout une avenue ou un arrêt de navette."
	return "Il manque surtout des habitants : bâtissez, ou favorisez ce quartier."


# ---- Décisions ------------------------------------------------------------------------------------------

func work_error(g: Game, q: String, id: String) -> String:
	var w: Dictionary = work(id)
	if w.is_empty() or not options(q).has(w):
		return "Ces travaux ne vont pas à ce quartier."
	var d: Dictionary = works.get(q, {}) as Dictionary
	if d.has(id):
		return "Déjà fait." if int(d[id]) <= 0 else "Travaux en cours."
	for k: Variant in d:
		if int(d[k]) > 0:
			return "Un chantier à la fois dans ce quartier."
	return "" if g.cash >= int(w["cost"]) else "Il vous manque %s." % Catalog.money(int(w["cost"]) - g.cash)


func start_work(g: Game, q: String, id: String) -> String:
	var err: String = work_error(g, q, id)
	if err != "":
		return err
	var w: Dictionary = work(id)
	g.cash -= int(w["cost"])
	g.acc["build"] = int(g.acc["build"]) + int(w["cost"])
	paid += int(w["cost"])
	if not works.has(q):
		works[q] = {}
	(works[q] as Dictionary)[id] = int(w["days"])
	g.flags["quarter"] = true
	g.push_news("%s : %s, fini dans %s." % [String(NAMES[q]), String(w["name"]).to_lower(), Catalog.days(int(w["days"]))], "info")
	g.changed.emit()
	return ""


func focus_error(g: Game, q: String) -> String:
	if q == focus:
		return "Ce quartier est déjà favorisé."
	if not g.city.has_civic("mairie"):
		return "Il faut une mairie pour orienter les promoteurs."
	if g.day - focus_day < FOCUS_WAIT:
		return "Le plan d'urbanisme se révise dans %s." % Catalog.days(FOCUS_WAIT - (g.day - focus_day))
	return ""


func set_focus(g: Game, q: String) -> String:
	var err: String = focus_error(g, q)
	if err != "":
		return err
	focus = q
	focus_day = g.day
	g.push_news("La commune favorise désormais : %s. Les promoteurs y bâtiront d'abord." % String(NAMES[q]), "good")
	g.changed.emit()
	return ""


# ---- Le temps qui passe -----------------------------------------------------------------------------------

func step_day(g: Game) -> void:
	for q: Variant in works:
		var d: Dictionary = works[q]
		for k: Variant in d:
			if int(d[k]) <= 0:
				continue
			d[k] = int(d[k]) - 1
			if int(d[k]) == 0:
				var w: Dictionary = work(String(k))
				g.city._apply_services(g)
				g.city.version += 1
				g.push_news("%s : %s, terminé. Le foncier y prend %s." % [String(NAMES[q]), String(w["name"]).to_lower(), Catalog.pct(float(w["lift"]))], "good")


func close_month(g: Game) -> void:
	for q: String in IDS:
		var was: float = stars(q)
		var want: float = score(parts(g, q))
		var up: float = 0.45 if q == focus else 0.28
		note[q] = clampf(was + clampf(want - was, -0.12, up), 0.0, 5.0)
		if int(stars(q)) > int(was) and int(stars(q)) >= 2:
			g.push_news("%s passe à %d étoiles : son foncier prend de la valeur." % [String(NAMES[q]), int(stars(q))], "good")


func to_dict() -> Dictionary:
	return {"note": note.duplicate(), "works": works.duplicate(true), "focus": focus, "focus_day": focus_day, "paid": paid}


static func from_dict(d: Dictionary) -> Quarters:
	var o: Quarters = Quarters.new()
	for q: String in IDS:
		if (d.get("note", {}) as Dictionary).has(q):
			o.note[q] = clampf(float((d.get("note", {}) as Dictionary).get(q, 0.0)), 0.0, 5.0)
		var src: Dictionary = (d.get("works", {}) as Dictionary).get(q, {}) as Dictionary
		var w: Dictionary = {}
		for k: Variant in src:
			if not work(String(k)).is_empty():
				w[String(k)] = int(src[k])
		if not w.is_empty():
			o.works[q] = w
	o.focus = String(d.get("focus", "")) if IDS.has(String(d.get("focus", ""))) else ""
	o.focus_day = int(d.get("focus_day", -999))
	o.paid = int(d.get("paid", 0))
	return o
