class_name Life
extends RefCounted
## La vie du village (mode Hameau) : note et avis des visiteurs, demandes des habitants, événements et courses à organiser,
## champion soutenu par le joueur. Tout aléa se tire de la date (SimRng.hash2) : une partie sans événement se déroule comme avant.

const MIN_NOTE: float = 1.0
const GAP: int = 3                  ## jours de démontage entre deux événements
const MAX_PLAN: int = 3
const REVIEW_EVERY: int = 5
const REQUEST_EVERY: int = 24
const REQUEST_DAYS: int = 120

## Événements. months : mois permis (0 = janvier) ; cost : budget soigné ; crowd : part du public présent ; spend : dépense par
## visiteur et par jour qui revient à l'organisateur ; tour : lits recherchés en plus pendant l'événement ; tier / level : rang du
## village et niveau de la station exigés ; race : compétition.
const EVENTS: Array[Dictionary] = [
	{"id": "bal", "name": "Bal du village", "months": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11], "days": 2, "lead": 5, "cost": 3500, "crowd": 0.45, "spend": 6.5, "tour": 0.0, "fun": 0.10, "text": "Un orchestre, des lampions, tout le monde danse."},
	{"id": "noel", "name": "Marché de Noël", "months": [11], "days": 14, "lead": 8, "cost": 19000, "crowd": 0.42, "spend": 7.5, "tour": 0.10, "fun": 0.12, "text": "Chalets de bois, vin chaud et artisans sur la place."},
	{"id": "flambeaux", "name": "Descente aux flambeaux", "months": [11, 0, 1, 2], "days": 2, "lead": 5, "cost": 7000, "crowd": 0.60, "spend": 10, "tour": 0.04, "fun": 0.08, "level": 2, "text": "Les moniteurs dévalent la piste à la nuit tombée."},
	{"id": "feu", "name": "Grand feu d'artifice", "months": [11, 0, 1, 6, 7], "days": 1, "lead": 6, "cost": 11000, "crowd": 0.85, "spend": 22, "tour": 0.05, "fun": 0.08, "text": "Dix minutes de lumière au-dessus des toits."},
	{"id": "concert", "name": "Concert sur la neige", "months": [0, 1, 2, 3], "days": 3, "lead": 12, "cost": 36000, "crowd": 0.75, "spend": 30, "tour": 0.12, "fun": 0.10, "level": 4, "text": "Une grande scène au pied des pistes."},
	{"id": "terroir", "name": "Marché des producteurs", "months": [4, 5, 6, 7, 8, 9], "days": 6, "lead": 5, "cost": 6500, "crowd": 0.38, "spend": 7, "tour": 0.03, "fun": 0.08, "text": "Fromages, miel et charcuterie de la vallée."},
	{"id": "trail", "name": "Trail des crêtes", "months": [5, 6, 7, 8], "days": 2, "lead": 10, "cost": 15000, "crowd": 0.55, "spend": 27, "tour": 0.10, "fun": 0.05, "text": "Six cents coureurs entre alpages et sommets."},
	{"id": "cinema", "name": "Cinéma sous les étoiles", "months": [5, 6, 7], "days": 5, "lead": 5, "cost": 8000, "crowd": 0.34, "spend": 10, "tour": 0.03, "fun": 0.08, "text": "Un écran géant, des plaids et des transats."},
	{"id": "festival", "name": "Festival de montagne", "months": [6, 7], "days": 6, "lead": 15, "cost": 62000, "crowd": 0.80, "spend": 22, "tour": 0.20, "fun": 0.12, "tier": 1, "text": "Trois scènes et une semaine de musique."},
	{"id": "alpage", "name": "Descente des alpages", "months": [8, 9], "days": 2, "lead": 6, "cost": 9000, "crowd": 0.75, "spend": 14, "tour": 0.06, "fun": 0.12, "text": "Les troupeaux fleuris traversent la grand-rue."},
	{"id": "r_club", "name": "Coupe du village", "race": true, "months": [11, 0, 1, 2], "days": 1, "lead": 6, "cost": 6000, "crowd": 0.60, "spend": 17, "tour": 0.03, "fun": 0.06, "level": 2, "text": "Un slalom ouvert aux clubs de la vallée."},
	{"id": "r_region", "name": "Grand Prix régional", "race": true, "months": [0, 1, 2], "days": 2, "lead": 12, "cost": 28000, "crowd": 0.75, "spend": 37, "tour": 0.10, "fun": 0.06, "level": 4, "after": "r_club", "text": "Cent vingt coureurs et leurs équipes."},
	{"id": "r_nation", "name": "Championnats nationaux", "race": true, "months": [0, 1, 2], "days": 4, "lead": 20, "cost": 98000, "crowd": 0.95, "spend": 42, "tour": 0.20, "fun": 0.06, "level": 6, "tier": 1, "fame": 25, "after": "r_region", "tv": 45000, "text": "Les meilleurs du pays, en direct à la télévision."},
	{"id": "r_monde", "name": "Étape mondiale", "race": true, "months": [0, 1], "days": 5, "lead": 30, "cost": 340000, "crowd": 1.20, "spend": 50, "tour": 0.35, "fun": 0.08, "level": 8, "tier": 2, "fame": 50, "after": "r_nation", "tv": 210000, "text": "Le grand cirque blanc s'arrête chez vous."},
]

## Budgets : nom, coût, qualité.
const BUDGETS: Array[Dictionary] = [
	{"name": "Modeste", "cost": 0.60, "q": 0.42, "crowd": 0.74},
	{"name": "Soigné", "cost": 1.0, "q": 0.66, "crowd": 1.0},
	{"name": "Grandiose", "cost": 1.6, "q": 0.88, "crowd": 1.34},
]

## Imprévus : une décision pendant l'événement. Deux choix : [libellé, part du budget à payer, effet sur la qualité, suite].
const TROUBLES: Array[Dictionary] = [
	{"id": "meteo", "text": "Le ciel se couvre et le public hésite.", "a": ["Monter des abris", 0.14, 0.06, "Les abris sont pleins, l'ambiance est restée."], "b": ["Continuer ainsi", 0.0, -0.12, "Une partie du public est rentrée trempée."]},
	{"id": "foule", "text": "Il y a bien plus de monde que prévu à l'entrée.", "a": ["Ouvrir plus grand", 0.12, 0.08, "Tout le monde est entré, on en parle encore."], "b": ["Limiter les entrées", 0.0, -0.06, "Des visiteurs déçus sont repartis."]},
	{"id": "vedette", "text": "Une invitée d'honneur propose de passer, contre un cachet.", "a": ["L'inviter", 0.18, 0.12, "Sa venue a fait la une de la vallée."], "b": ["Décliner", 0.0, 0.0, "La fête s'est très bien passée d'elle."]},
	{"id": "voisins", "text": "Des voisins se plaignent du bruit.", "a": ["Finir plus tôt", 0.0, -0.05, "Les voisins vous remercient."], "b": ["Aller au bout", 0.0, 0.04, "Belle fête, mais la mairie a reçu des lettres."]},
	{"id": "panne", "text": "Une panne coupe la moitié des lumières.", "a": ["Louer un groupe", 0.10, 0.03, "La lumière est revenue en vingt minutes."], "b": ["Bougies et lampions", 0.0, -0.05, "Joli, mais on n'y voyait plus grand-chose."]},
]

## Habitants connus : prénom, métier, profil, portrait. Ils portent les demandes du village.
const FOLK: Array[Dictionary] = [
	{"id": "rose", "name": "Rose Favre", "job": "boulangère", "who": "permanents"},
	{"id": "jules", "name": "Jules Perrin", "job": "moniteur de ski", "who": "saisonniers"},
	{"id": "amina", "name": "Amina Benali", "job": "institutrice", "who": "familles"},
	{"id": "leon", "name": "Léon Tissot", "job": "retraité, ancien guide", "who": "permanents"},
	{"id": "camille", "name": "Camille Roche", "job": "cheffe de cuisine", "who": "jeunes"},
	{"id": "oscar", "name": "Oscar Blanc", "job": "pisteur secouriste", "who": "jeunes"},
]

## Demandes : besoin couvert à relever, ou événement à organiser.
const ASKS: Dictionary = {
	"commerces": ["rose", "On descend dans la vallée pour la moindre course. Il nous faut des commerces."],
	"loisirs": ["camille", "Après le service, il n'y a rien à faire ici. Une place, un parc, un lieu de fête ?"],
	"transports": ["jules", "Sans voiture, impossible d'aller travailler. Une navette nous changerait la vie."],
	"ecole": ["amina", "Les enfants font quarante minutes de car. Le village mérite son école."],
	"sante": ["leon", "Le médecin le plus proche est en bas. À mon âge, ça compte."],
	"logement": ["oscar", "Mes collègues dorment dans leur camion. Il manque des logements pour nous."],
	"fete": ["rose", "Le village s'endort. Organisez quelque chose, on viendra tous !"],
	"course": ["oscar", "Les jeunes du club rêvent d'une vraie course à la maison."],
}

## Jeunes skieurs à soutenir : talent (plafond), départ, soutien mensuel, régularité.
const CHAMPIONS: Array[Dictionary] = [
	{"id": "lea", "name": "Léa Montaz", "age": 17, "event": "Slalom", "start": 34, "top": 92, "wage": 1800, "steady": 0.55, "text": "Très douée, encore irrégulière."},
	{"id": "noe", "name": "Noé Girod", "age": 19, "event": "Descente", "start": 46, "top": 82, "wage": 2400, "steady": 0.80, "text": "Solide et constant, déjà régulier."},
	{"id": "maya", "name": "Maya Cordier", "age": 16, "event": "Géant", "start": 26, "top": 98, "wage": 1500, "steady": 0.65, "text": "La plus jeune. Le plus grand potentiel."},
]
const TRAIN: Array[Dictionary] = [{"name": "Léger", "cost": 1.0, "gain": 1.6}, {"name": "Sérieux", "cost": 2.2, "gain": 3.0}, {"name": "Élite", "cost": 4.5, "gain": 4.6}]
const RACE_MONTHS: Array[int] = [11, 0, 1, 2]
const FIELD: int = 40

const VISITORS: Array[String] = ["Famille Gaudin", "Sofia", "Pieter", "Marion et Luc", "Akira", "Les Dubreuil", "Elena", "Tom", "Yasmine", "Groupe des Six", "Ingrid", "Paul", "Famille Okoye", "Clémence", "Rafael", "Nina"]

var note: float = 3.4               ## note des visiteurs, sur 5
var fame: float = 0.0               ## renommée, 0-100 : gagnée par les fêtes et les courses, elle s'use lentement
var fun: float = 0.0                ## loisirs apportés par la dernière fête (s'efface en trois mois)
var plan: Array[Dictionary] = []    ## événements à venir ou en cours, dans l'ordre : {id, budget, start, extra, trouble, answer}
var log: Array[Dictionary] = []     ## souvenirs : {id, day, stars, crowd, cost, income, line, edition}
var editions: Dictionary = {}       ## événement -> nombre d'éditions
var best: Dictionary = {}           ## événement -> meilleure note obtenue
var reviews: Array[Dictionary] = [] ## derniers avis : {who, stars, text, day}
var request: Dictionary = {}        ## demande en cours : {kind, from, goal, until, day}
var granted: int = 0
var champion: Dictionary = {}       ## {id, form, train, wins, podiums, points, races, last, since}
var _next_ask: int = 30


static func event(id: String) -> Dictionary:
	for e: Dictionary in EVENTS:
		if String(e["id"]) == id:
			return e
	return {}


static func folk(id: String) -> Dictionary:
	for f: Dictionary in FOLK:
		if String(f["id"]) == id:
			return f
	return FOLK[0]


static func trouble_of(id: String) -> Dictionary:
	for t: Dictionary in TROUBLES:
		if String(t["id"]) == id:
			return t
	return {}


static func athlete(id: String) -> Dictionary:
	for c: Dictionary in CHAMPIONS:
		if String(c["id"]) == id:
			return c
	return {}


static func _luck(day: int, salt: int, place: int) -> float:
	return float(SimRng.hash2(day, salt, 6007 + place * 13) % 1000) / 1000.0


# =============================================================================================
# Effets sur le village
# =============================================================================================

## Lits recherchés en plus (part) : l'événement en cours, la renommée, et une bonne ou mauvaise note.
func tour(g: Game) -> float:
	var t: float = fame * 0.0012 + clampf((note - 3.4) * 0.035, -0.04, 0.05) * (1.0 if not reviews.is_empty() else 0.0)
	var e: Dictionary = running(g)
	if not e.is_empty():
		t += float(event(String(e["id"]))["tour"]) * float(BUDGETS[int(e["budget"])]["crowd"])
	return t


## Attractivité apportée par la renommée.
func charm() -> float:
	return fame * 0.08


# =============================================================================================
# Agenda
# =============================================================================================

func running(g: Game) -> Dictionary:
	for e: Dictionary in plan:
		if int(e["start"]) <= g.day:
			return e
	return {}


func planned(id: String) -> Dictionary:
	for e: Dictionary in plan:
		if String(e["id"]) == id:
			return e
	return {}


static func days_of(id: String) -> int:
	return int(event(id)["days"])


## Premier jour possible : délai de préparation, mois permis, et pas pendant un autre événement.
func next_date(g: Game, id: String) -> int:
	var e: Dictionary = event(id)
	var d: int = g.day + int(e["lead"])
	for i: int in 720:
		var m0: int = (10 + d / Catalog.DAYS_PER_MONTH) % 12
		var m1: int = (10 + (d + int(e["days"]) - 1) / Catalog.DAYS_PER_MONTH) % 12
		var free: bool = (e["months"] as Array).has(m0) and (e["months"] as Array).has(m1)
		for q: Dictionary in plan:
			var a: int = int(q["start"])
			if d < a + days_of(String(q["id"])) + GAP and a < d + int(e["days"]) + GAP:
				free = false
		if free:
			return d
		d += 1
	return -1


static func cost_of(g: Game, id: String, budget: int) -> int:
	var size: float = 0.55 + 0.45 * clampf(float(g.city.pop + g.city.tourists) / 350.0, 0.0, 1.0) + 0.25 * float(g.city.tier)   # une petite fête pour un petit village
	return int(float(int(event(id)["cost"])) * float(BUDGETS[budget]["cost"]) * size / 100.0) * 100


## Ce qui manque encore pour organiser l'événement ("" : possible, hors trésorerie).
func locked(g: Game, id: String) -> String:
	var e: Dictionary = event(id)
	if g.city.domain.level < int(e.get("level", 0)):
		return "Station de niveau %d" % int(e["level"])
	if g.city.tier < int(e.get("tier", 0)):
		return "Rang %s" % String(City.TIERS[int(e["tier"])]["name"])
	if e.has("after") and int(best.get(String(e["after"]), 0)) < 4:
		return "Réussir « %s » avec 4 étoiles" % String(event(String(e["after"]))["name"])
	if fame < float(e.get("fame", 0)):
		return "Renommée %d" % int(e["fame"])
	return ""


func error(g: Game, id: String, budget: int) -> String:
	var l: String = locked(g, id)
	if l != "":
		return "Il faut : %s." % l
	if not planned(id).is_empty():
		return "Déjà au programme."
	if plan.size() >= MAX_PLAN:
		return "Trois événements au plus sont préparés à la fois."
	if g.cash < cost_of(g, id, budget):
		return "Il vous manque %s." % Catalog.money(cost_of(g, id, budget) - g.cash)
	return ""


## Public attendu par jour.
func crowd(g: Game, id: String, budget: int) -> int:
	var e: Dictionary = event(id)
	var base: float = 75.0 + float(g.city.pop) * 0.6 + float(maxi(g.city.tourists, int(g.city.people.ski_cap * 0.35))) * 0.7 + 25.0 * float(g.city.domain.level)
	base *= float(e["crowd"]) * float(BUDGETS[budget]["crowd"]) * (0.90 + 0.10 * note / 3.4 + fame * 0.004)
	if g.prestige.is_open(g, "palais"):
		base *= Prestige.PARTY_CROWD
	return int(base * (1.0 + 0.06 * float(mini(5, int(editions.get(id, 0))))))


## Recettes attendues pour une qualité donnée (0-1).
func income(g: Game, id: String, budget: int, q: float) -> int:
	var e: Dictionary = event(id)
	var per: float = float(crowd(g, id, budget)) * float(int(e["days"])) * float(e["spend"]) * 1.45 * (0.45 + 0.85 * q)
	var tv: float = float(e.get("tv", 0)) * (0.5 + 0.75 * q)
	return int((per + tv) / 100.0) * 100


func add(g: Game, id: String, budget: int) -> String:
	var err: String = error(g, id, budget)
	if err != "":
		return err
	var c: int = cost_of(g, id, budget)
	g.cash -= c
	g.acc["life"] = int(g.acc.get("life", 0)) - c
	var d: int = next_date(g, id)
	plan.append({"id": id, "budget": budget, "start": d, "paid": c, "extra": 0, "trouble": "", "answer": -1})
	plan.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["start"]) < int(b["start"]))
	g.push_news("%s : c'est annoncé. Ouverture dans %s." % [String(event(id)["name"]), Catalog.days(d - g.day)], "good")
	g.changed.emit()
	return ""


## Annuler avant l'ouverture : la moitié du budget est perdue.
func cancel(g: Game, id: String) -> String:
	var e: Dictionary = planned(id)
	if e.is_empty() or int(e["start"]) <= g.day:
		return "Trop tard pour annuler."
	var back: int = int(e["paid"]) / 2
	plan.erase(e)
	g.cash += back
	g.acc["life"] = int(g.acc.get("life", 0)) + back
	g.changed.emit()
	return ""


## Imprévu qui attend une réponse, ou {}.
func pending(g: Game) -> Dictionary:
	var e: Dictionary = running(g)
	return e if not e.is_empty() and String(e["trouble"]) != "" and int(e["answer"]) < 0 else {}


static func answer_cost(e: Dictionary, choice: int) -> int:
	var t: Dictionary = trouble_of(String(e["trouble"]))
	return int(float(int(e["paid"])) * float((t["a" if choice == 0 else "b"] as Array)[1]) / 100.0) * 100


func answer(g: Game, choice: int) -> String:
	var e: Dictionary = pending(g)
	if e.is_empty():
		return "Tout est déjà réglé."
	var c: int = answer_cost(e, choice)
	if g.cash < c:
		return "Il vous manque %s." % Catalog.money(c - g.cash)
	g.cash -= c
	g.acc["life"] = int(g.acc.get("life", 0)) - c
	e["extra"] = int(e["extra"]) + c
	e["answer"] = choice
	if String(e["trouble"]) == "voisins":
		g.mairie = clampf(g.mairie + (2.0 if choice == 0 else -3.0), 0.0, 100.0)
	g.changed.emit()
	return ""


func quality(g: Game, e: Dictionary) -> float:
	var q: float = float(BUDGETS[int(e["budget"])]["q"])
	q += (_luck(int(e["start"]), 5, g.place) - 0.5) * 0.16
	if String(e["trouble"]) != "":
		var t: Dictionary = trouble_of(String(e["trouble"]))
		q += float((t["a" if int(e["answer"]) == 0 else "b"] as Array)[2])
	q += 0.02 * float(mini(4, int(editions.get(String(e["id"]), 0)))) + (note - 3.4) * 0.04
	return clampf(q, 0.05, 1.0)


func _finish(g: Game, e: Dictionary) -> void:
	var id: String = String(e["id"])
	var ev: Dictionary = event(id)
	var q: float = quality(g, e)
	var stars: int = clampi(1 + int(q * 5.0), 1, 5)
	var inc: int = income(g, id, int(e["budget"]), q)
	var people: int = crowd(g, id, int(e["budget"])) * int(ev["days"])
	var line: String = ["Le public est resté sur sa faim.", "Une édition discrète.", "Une belle journée pour le village.", "Un vrai succès, on en redemande.", "Inoubliable : toute la vallée en parle."][stars - 1]
	if String(e["trouble"]) != "":
		var t: Dictionary = trouble_of(String(e["trouble"]))
		line += " " + String((t["a" if int(e["answer"]) == 0 else "b"] as Array)[3])
	var home: String = _home_race(g, id) if ev.has("race") else ""
	if home != "":
		line += " " + home
	g.cash += inc
	g.acc["life"] = int(g.acc.get("life", 0)) + inc
	editions[id] = int(editions.get(id, 0)) + 1
	best[id] = maxi(int(best.get(id, 0)), stars)
	log.push_front({"id": id, "day": g.day, "stars": stars, "crowd": people, "cost": int(e["paid"]) + int(e["extra"]), "income": inc, "line": line, "edition": int(editions[id])})
	if log.size() > 12:
		log.pop_back()
	plan.erase(e)
	fun = maxf(fun, float(ev["fun"]) * (0.4 + 0.8 * q))
	fame = clampf(fame + (float(stars) - 2.0) * (1.0 + sqrt(float(int(ev["cost"])) / 9000.0)) * (1.25 if ev.has("race") else 1.0), 0.0, 100.0)
	note = clampf(note + (float(stars) - 3.0) * 0.05, MIN_NOTE, 5.0)
	g.mairie = clampf(g.mairie + float(stars) - 2.0, 0.0, 100.0)
	g.push_news("%s : %d étoile%s sur 5, %d visiteurs, recettes %s." % [String(ev["name"]), stars, "s" if stars > 1 else "", people, Catalog.money(inc)], "good" if stars >= 3 else "info")
	g.city.compute(g)


# =============================================================================================
# Avis et demandes
# =============================================================================================

## Note que mériterait la station aujourd'hui.
func deserved(g: Game) -> float:
	var pp: Population = g.city.people
	var s: float = 0.7 * float(pp.sat.get("touristes", 0.6)) + 0.3 * float(pp.sat.get("premium", 0.6))
	var price: float = float(g.city.domain.pass_price) / float(maxi(1, Resort.fair_price(g.city.domain)))
	return clampf(1.5 + 3.3 * s - clampf(price - 1.0, 0.0, 0.8) * 1.2 + fame * 0.006 + fun * 1.5, MIN_NOTE, 5.0)


func _review(g: Game) -> void:
	var pp: Population = g.city.people
	var h: int = SimRng.hash2(g.day, 71, 88 + g.place)
	var who: String = "premium" if h % 5 == 0 else "touristes"
	var x: float = deserved(g) + (float((h / 7) % 100) / 100.0 - 0.5) * 1.9
	var stars: int = clampi(roundi(x), 1, 5)
	var good: String = ""
	var bad: String = ""
	var hi: float = -1.0
	var lo: float = 2.0
	for n: Variant in (Population.profile(who)["needs"] as Dictionary):
		var c: float = pp.need_cover(who, String(n)) + float((h / 11 + String(n).length() * 31) % 45) / 100.0
		if c > hi:
			hi = c
			good = String(n)
		if c < lo:
			lo = c
			bad = String(n)
	var plus: Dictionary = {"ski": "Des pistes superbes", "logement": "Un logement impeccable", "commerces": "De bonnes adresses partout", "loisirs": "Toujours quelque chose à faire", "transports": "Tout se fait sans voiture"}
	var minus: Dictionary = {"ski": "trop peu de pistes", "logement": "dur de trouver où dormir", "commerces": "il manque des commerces", "loisirs": "les soirées sont trop calmes", "transports": "sans voiture, c'est compliqué"}
	var text: String = ""
	if stars >= 4 and fun > 0.05 and h % 3 == 0:
		text = "Quelle ambiance pendant la fête ! On reviendra."
	elif float(g.city.domain.pass_price) > float(Resort.fair_price(g.city.domain)) * 1.25 and h % 2 == 0:
		text = "Le forfait est trop cher pour ce que c'est."
		stars = mini(stars, 3)
	elif stars >= 5:
		text = "%s. Un séjour parfait." % String(plus.get(good, "Un village magnifique"))
	elif stars >= 3:
		text = "%s, mais %s." % [String(plus.get(good, "Un village charmant")), String(minus.get(bad, "il manque un petit rien"))]
	else:
		var m: String = String(minus.get(bad, "déçus par le séjour"))
		text = m.left(1).to_upper() + m.substr(1) + ". Dommage."
	reviews.push_front({"who": VISITORS[(h / 13) % VISITORS.size()], "stars": stars, "text": text, "day": g.day})
	if reviews.size() > 12:
		reviews.pop_back()
	note = clampf(lerpf(note, float(stars) * 0.35 + deserved(g) * 0.65, 0.12), MIN_NOTE, 5.0)


## Où en est la demande, de 0 à 1.
func request_progress(g: Game) -> float:
	if request.is_empty():
		return 0.0
	var k: String = String(request["kind"])
	if k in ["fete", "course"]:
		return 1.0 if int(request.get("done", 0)) == 1 else 0.0
	return clampf(_covered(g, k) / maxf(0.01, float(request["goal"])), 0.0, 1.0)


static func _covered(g: Game, kind: String) -> float:
	if kind == "logement":
		return g.city.people.need_cover("saisonniers" if g.city.people.unhoused("saisonniers") > 0 else "jeunes", "logement")
	return float(g.city.people.cover.get(kind, 1.0))


static func gift(g: Game) -> int:
	return 6000 + 6000 * g.city.tier


func _ask(g: Game) -> void:
	var pp: Population = g.city.people
	var picks: Array[Array] = []
	for k: String in ["commerces", "loisirs", "transports", "ecole", "sante", "logement"]:
		var c: float = _covered(g, k)
		if c < 0.70 and (k != "ecole" or pp.get_count("familles") > 12.0) and (k != "sante" or g.city.pop > 60):
			picks.append([k, c])
	picks.append(["fete", 0.55])
	if g.city.domain.level >= 2 and g.month_index() in [9, 10, 11, 0]:
		picks.append(["course", 0.50])
	var last: String = String(request.get("kind", ""))
	picks = picks.filter(func(a: Array) -> bool: return String(a[0]) != last)
	if picks.is_empty():
		return
	picks.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	var p: Array = picks[SimRng.hash2(g.day, 41, 19 + g.place) % mini(3, picks.size())]
	var kind: String = String(p[0])
	request = {"kind": kind, "from": String((ASKS[kind] as Array)[0]), "goal": minf(0.9, float(p[1]) + 0.15), "until": g.day + REQUEST_DAYS, "day": g.day}
	var f: Dictionary = folk(String(request["from"]))
	g.push_news("%s, %s, a une demande pour vous (Station, Vie du village)." % [String(f["name"]), String(f["job"])], "info")


func _step_request(g: Game) -> void:
	if not request.is_empty() and not request.has("closed"):
		if String(request["kind"]) in ["fete", "course"] and not log.is_empty() and int(log[0]["day"]) > int(request["day"]):
			if String(request["kind"]) == "fete" or event(String(log[0]["id"])).has("race"):
				request["done"] = 1
		var f: Dictionary = folk(String(request["from"]))
		if request_progress(g) >= 1.0:
			var v: int = gift(g)
			g.cash += v
			g.acc["life"] = int(g.acc.get("life", 0)) + v
			g.mairie = clampf(g.mairie + 4.0, 0.0, 100.0)
			fame = clampf(fame + 1.5, 0.0, 100.0)
			granted += 1
			request["closed"] = true
			_next_ask = g.day + REQUEST_EVERY
			g.push_news("%s vous remercie : demande satisfaite. La mairie verse %s." % [String(f["name"]), Catalog.money(v)], "good")
		elif g.day >= int(request["until"]):
			request["closed"] = true
			_next_ask = g.day + REQUEST_EVERY
			g.push_news("%s n'attend plus : sa demande est restée sans suite." % String(f["name"]), "info")
	elif g.day >= _next_ask:
		_ask(g)


# =============================================================================================
# Champion
# =============================================================================================

func support(g: Game, id: String) -> String:
	var a: Dictionary = athlete(id)
	if a.is_empty() or not champion.is_empty():
		return "Vous soutenez déjà quelqu'un."
	if g.city.domain.level < 2:
		return "Il faut une station de niveau 2."
	champion = {"id": id, "form": float(int(a["start"])), "train": 0, "wins": 0, "podiums": 0, "points": 0, "races": 0, "last": [], "since": g.day}
	g.push_news("%s court désormais sous les couleurs de %s." % [String(a["name"]), g.city_name()], "good")
	g.changed.emit()
	return ""


func drop_champion(g: Game) -> void:
	champion = {}
	g.changed.emit()


func champion_cost() -> int:
	return 0 if champion.is_empty() else int(float(int(athlete(String(champion["id"]))["wage"])) * float(TRAIN[int(champion["train"])]["cost"]))


static func age(c: Dictionary, g: Game) -> int:
	return int(athlete(String(c["id"]))["age"]) + (g.day - int(c["since"])) / 360


## Place à l'arrivée : la forme, la régularité et un peu de chance.
func _rank(g: Game, salt: int, home: float) -> int:
	var a: Dictionary = athlete(String(champion["id"]))
	var swing: float = (1.0 - float(a["steady"])) * 46.0
	var x: float = float(champion["form"]) + home + (_luck(g.day, salt, g.place) - 0.5) * swing
	return clampi(1 + int(pow(clampf((100.0 - x) / 78.0, 0.0, 1.0), 1.25) * float(FIELD)), 1, FIELD)


func _book_race(g: Game, name: String, r: int, weight: float) -> void:
	champion["races"] = int(champion["races"]) + 1
	if r <= 3:
		champion["podiums"] = int(champion["podiums"]) + 1
		fame = clampf(fame + (3.0 if r == 1 else 1.4) * weight, 0.0, 100.0)
	if r == 1:
		champion["wins"] = int(champion["wins"]) + 1
	var pts: int = [100, 80, 60, 50, 45, 40, 36, 32, 29, 26][r - 1] if r <= 10 else maxi(0, 31 - r)
	champion["points"] = int(champion["points"]) + pts
	var last: Array = champion["last"]
	last.push_front([name, r, g.day])
	if last.size() > 5:
		last.pop_back()


static func ordinal(r: int) -> String:
	return "1re place" if r == 1 else "%de place" % r


func _home_race(g: Game, id: String) -> String:
	if champion.is_empty():
		return ""
	var hard: float = {"r_club": 24.0, "r_region": 10.0, "r_nation": 0.0, "r_monde": -10.0}[id]
	var r: int = _rank(g, 9, 6.0 + hard)
	_book_race(g, String(event(id)["name"]), r, 1.5)
	return "%s : %s devant son public." % [String(athlete(String(champion["id"]))["name"]), ordinal(r)]


func _champion_month(g: Game) -> void:
	if champion.is_empty():
		return
	var cost: int = champion_cost()
	if g.cash < cost:
		champion["train"] = 0
		cost = champion_cost()
	g.cash -= cost
	g.acc["life"] = int(g.acc.get("life", 0)) - cost
	var a: Dictionary = athlete(String(champion["id"]))
	var room: float = clampf((float(int(a["top"])) - float(champion["form"])) / 40.0, 0.0, 1.0)
	champion["form"] = minf(float(int(a["top"])), float(champion["form"]) + float(TRAIN[int(champion["train"])]["gain"]) * (0.25 + 0.75 * room))
	var m: int = (g.month_index() + 11) % 12
	if m in RACE_MONTHS:
		var r: int = _rank(g, 23, 0.0)
		_book_race(g, "Course de %s" % Catalog.MONTH_NAMES[m].to_lower() if not Catalog.MONTH_NAMES[m].left(1) in ["A", "O"] else "Course d'%s" % Catalog.MONTH_NAMES[m].to_lower(), r, 1.0)
		var prize: int = [14000, 8000, 5000][r - 1] if r <= 3 else 0
		g.cash += prize
		g.acc["life"] = int(g.acc.get("life", 0)) + prize
		g.push_news("%s : %s sur %d.%s" % [String(a["name"]), ordinal(r), FIELD, " Prime de sponsor : %s." % Catalog.money(prize) if prize > 0 else ""], "good" if r <= 10 else "info")
	if m == 3:
		champion["points"] = 0


# =============================================================================================
# Temps
# =============================================================================================

func step_day(g: Game) -> void:
	fun = maxf(0.0, fun - 0.0016)
	fame = maxf(0.0, fame - 0.02 - fame * 0.0012)
	var e: Dictionary = running(g)
	if not e.is_empty():
		var id: String = String(e["id"])
		var day_n: int = g.day - int(e["start"])
		if day_n == 0:
			g.push_news("%s : c'est ouvert !" % String(event(id)["name"]), "good")
			if _luck(g.day, 3, g.place) < 0.62:
				e["trouble"] = String(TROUBLES[SimRng.hash2(g.day, 17, 5 + g.place) % TROUBLES.size()]["id"])
			g.city.compute(g)
		if day_n >= days_of(id):
			_finish(g, e)
	if g.day % REVIEW_EVERY == 0 and g.city.tourists >= 5:
		_review(g)
	_step_request(g)


func close_month(g: Game) -> void:
	_champion_month(g)


# =============================================================================================
# Sauvegarde (clé optionnelle « life »)
# =============================================================================================

func to_dict() -> Dictionary:
	return {"note": snappedf(note, 0.001), "fame": snappedf(fame, 0.001), "fun": snappedf(fun, 0.0001), "plan": plan.duplicate(true), "log": log.duplicate(true),
		"editions": editions.duplicate(), "best": best.duplicate(), "reviews": reviews.duplicate(true), "request": request.duplicate(), "granted": granted,
		"champion": champion.duplicate(true), "next_ask": _next_ask}


static func from_dict(d: Dictionary) -> Life:
	var l: Life = Life.new()
	l.note = clampf(float(d.get("note", 3.4)), MIN_NOTE, 5.0)
	l.fame = clampf(float(d.get("fame", 0.0)), 0.0, 100.0)
	l.fun = clampf(float(d.get("fun", 0.0)), 0.0, 1.0)
	for e: Variant in d.get("plan", []) as Array:
		var p: Dictionary = (e as Dictionary).duplicate()
		if event(String(p.get("id", ""))).is_empty():
			continue
		for k: String in ["budget", "start", "paid", "extra", "answer"]:
			p[k] = int(p.get(k, 0))
		l.plan.append(p)
	for e2: Variant in d.get("log", []) as Array:
		if not event(String((e2 as Dictionary).get("id", ""))).is_empty():
			var q: Dictionary = (e2 as Dictionary).duplicate()
			for k2: String in ["day", "stars", "crowd", "cost", "income", "edition"]:
				q[k2] = int(q.get(k2, 0))
			l.log.append(q)
	for k3: Variant in d.get("editions", {}) as Dictionary:
		l.editions[String(k3)] = int((d["editions"] as Dictionary)[k3])
	for k4: Variant in d.get("best", {}) as Dictionary:
		l.best[String(k4)] = int((d["best"] as Dictionary)[k4])
	for r: Variant in d.get("reviews", []) as Array:
		var v: Dictionary = (r as Dictionary).duplicate()
		v["stars"] = int(v.get("stars", 3))
		v["day"] = int(v.get("day", 0))
		l.reviews.append(v)
	var rq: Dictionary = (d.get("request", {}) as Dictionary).duplicate()
	if ASKS.has(String(rq.get("kind", ""))):
		for k5: String in ["until", "day"]:
			rq[k5] = int(rq.get(k5, 0))
		l.request = rq
	l.granted = int(d.get("granted", 0))
	var c: Dictionary = (d.get("champion", {}) as Dictionary).duplicate(true)
	if not athlete(String(c.get("id", ""))).is_empty():
		for k6: String in ["train", "wins", "podiums", "points", "races", "since"]:
			c[k6] = int(c.get(k6, 0))
		for t: Variant in c.get("last", []) as Array:
			(t as Array)[1] = int((t as Array)[1])
			(t as Array)[2] = int((t as Array)[2])
		l.champion = c
	l._next_ask = int(d.get("next_ask", 30))
	return l
