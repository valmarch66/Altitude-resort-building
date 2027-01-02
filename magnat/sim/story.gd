class_name Story
extends RefCounted
## « L'après Wall Street » : l'histoire du jeu en six chapitres (étape 12). Chaque chapitre ouvre sur une scène, propose
## trois ou quatre missions vérifiées sur la vraie partie, puis se conclut par une seconde scène, parfois avec un choix.
## L'histoire appartient au groupe (Region.story) : elle suit le joueur d'un village à l'autre. Clé facultative « story ».

const PLAY: String = "play"
const INTRO: String = "intro"
const OUTRO: String = "outro"
const END: String = "end"
const THIN_DAYS: int = 60        ## chapitre 4 : hiver sans neige
const THIN: float = 0.72         ## neige restante pendant cet hiver, sans canons

## Ton : sec, précis, sûr de lui. Le joueur a fait fortune à Wall Street et vient investir à la montagne. Chaque chapitre s'ouvre sur
## une de ses règles (le narrateur, entre guillemets) ; Victoire Delmas, son associée, et Armand Valbrune, son rival, lui répondent.
## Répliques : [personnage, humeur, texte]. Personnage vide : le narrateur. {v} : nom du village. {avant} : phrase selon un choix passé.
const PROLOGUE: Dictionary = {"art": "prologue", "title": "Dernier jour à Wall Street", "lines": [
	["", "", "Vingt ans de marchés. Une dernière signature.\nCe soir, vous coupez l'écran."],
	["victoire", "", "Victoire Delmas, votre associée. Votre fortune est à l'abri. Vous gardez un million, et {v}.", "chapitre1"],
]}

const CHAPTERS: Array[Dictionary] = [
	{"id": "village", "title": "Première position", "art": "chapitre1", "keep": "La clé du premier immeuble", "reward": 60000, "mairie": 5,
		"goal": "Prendre position : des biens, des loyers, une mairie.",
		"intro": [
			["", "", "« Règle n° 1 : acheter quand personne ne regarde. »"],
			["victoire", "", "Ici, personne ne regarde. Trois adresses, deux baux signés, et le marché nous verra arriver."],
		],
		"outro": [
			["victoire", "joie", "Première ligne au bilan, premiers loyers. Joli début pour un retraité."],
			["victoire", "", "La mairie veut vous rencontrer. À New York, on vous évitait."],
		],
		"missions": [
			{"id": "own3", "text": "Possédez 3 biens", "go": "market", "say": "Trois adresses. C'est un portefeuille."},
			{"id": "rent2", "text": "Louez 2 de vos biens", "go": "mine", "say": "Le rendement tombe, même quand vous skiez."},
			{"id": "tier1", "text": "Faites du hameau un Village", "go": "city", "say": "Une mairie, donc des permis. Bien joué."},
		]},
	{"id": "saison", "title": "Effet de levier", "art": "chapitre2", "keep": "Le premier forfait vendu", "reward": 150000, "fame": 5,
		"goal": "Faire de la neige un actif : des pistes, des services, des skieurs.",
		"intro": [
			["", "", "« Règle n° 2 : ne vendez pas un lit. Vendez la vue. »"],
			["victoire", "", "Chaque piste ouverte fait monter vos murs. Le domaine skiable, voilà votre levier."],
		],
		"outro": [
			["victoire", "joie", "Files d'attente aux caisses, hôtels complets. Le mètre carré suit."],
			["victoire", "grave", "Quelqu'un d'autre l'a vu. Armand Valbrune demande un rendez-vous."],
		],
		"missions": [
			{"id": "ski3", "text": "Portez la station au niveau 3", "go": "domain", "say": "L'offre est là. La demande va suivre."},
			{"id": "desk2", "text": "Ouvrez 2 équipements de ski", "go": "domain", "say": "Le forfait attire, les services font la marge."},
			{"id": "riders", "text": "Accueillez 250 skieurs par jour", "go": "domain", "say": "Deux cent cinquante clients avant midi."},
		]},
	{"id": "offre", "title": "L'offre hostile", "art": "chapitre3", "keep": "L'offre de Valbrune, non signée", "reward": 250000,
		"goal": "Devenir trop gros pour être racheté.",
		"intro": [
			["valbrune", "", "Armand Valbrune. Nous nous sommes croisés à New York. Vous étiez de l'autre côté du trade."],
			["victoire", "grave", "Il rachète des vallées entières. Grandissons avant qu'il ne fixe le prix."],
		],
		"outro": [
			["valbrune", "", "Bel actif. Cédez-moi votre étude du domaine, et restons bons voisins."],
			["victoire", "grave", "C'est du cash immédiat, ou un avantage que lui n'aura jamais. À vous de trancher."],
		],
		"choice": {"id": "plans", "a": ["Refuser l'offre", "La mairie et la presse vous suivent : relation et renommée en hausse."],
			"b": ["Vendre l'étude", "900 000 € tout de suite, mais le village se sent trahi."],
			"say_a": ["victoire", "joie", "Il est parti sans finir son verre. Je ne l'avais jamais vu faire."],
			"say_b": ["victoire", "grave", "Neuf cent mille, encaissés. Faites en sorte qu'ils rapportent plus que lui."]},
		"missions": [
			{"id": "tier2", "text": "Passez au rang Commune", "go": "city", "say": "On ne rachète pas une commune qui grandit."},
			{"id": "firm1", "text": "Dirigez une entreprise", "go": "firms", "say": "Loyers et bénéfices : deux moteurs valent mieux qu'un."},
			{"id": "worth10", "text": "Atteignez 10 M€ de patrimoine", "go": "wealth", "say": "Huit chiffres. Les banques rappellent enfin."},
		]},
	{"id": "sansneige", "title": "Marché baissier", "art": "chapitre4", "keep": "La courbe du pire hiver", "reward": 350000, "mairie": 5,
		"goal": "Couvrir le risque : une station qui gagne sa vie même sans neige.",
		"intro": [
			["", "", "« Règle n° 4 : le risque que l'on ignore est le seul qui ruine. »"],
			["victoire", "grave", "Dix degrés en janvier. Deux mois sans neige. Il nous faut une couverture, vite."],
		],
		"outro": [
			["victoire", "joie", "Les concurrents bradent. Nous, nous sommes dans le vert."],
			["victoire", "", "J'ai lu les comptes de Valbrune. Il a tout misé à crédit sur la neige."],
		],
		"missions": [
			{"id": "snow", "text": "Équipez-vous de canons à neige", "go": "domain", "say": "Une assurance qui travaille la nuit."},
			{"id": "luge", "text": "Ouvrez la luge d'été", "go": "domain", "say": "Des recettes en juillet. Enfin un actif qui ne dort pas."},
			{"id": "party", "text": "Organisez une fête au village", "go": "life", "say": "La confiance aussi, cela se finance."},
			{"id": "sat", "text": "Portez la satisfaction à 62 %", "go": "city", "say": "Un habitant satisfait ne négocie pas son bail."},
		]},
	{"id": "tous", "title": "La main de Valbrune", "art": "chapitre5", "keep": "La poignée de main", "reward": 700000, "fame": 8,
		"goal": "Prendre la première place, et loger ceux qui font tourner la station.",
		"intro": [
			["", "", "« Règle n° 5 : quand tout le monde vend, regardez ce qui est solide. »"],
			["victoire", "", "Valbrune vend ses actifs un par un. La place de numéro un est à prendre."],
		],
		"outro": [
			["valbrune", "", "Vous aviez raison sur la neige. Mes banquiers, eux, me donnent jusqu'à vendredi."],
			["valbrune", "", "Je ne demande pas un cadeau. Je propose une alliance. Vous auriez fait quoi, à ma place ?"],
		],
		"choice": {"id": "valbrune", "a": ["S'allier avec lui", "Son carnet d'adresses s'ouvre : Valbrune devient votre allié."],
			"b": ["Le laisser tomber", "Le village salue votre fermeté, il restera un rival."],
			"say_a": ["valbrune", "", "Marché conclu. Vous ne regretterez pas de m'avoir de votre côté de la table."],
			"say_b": ["victoire", "", "Froid, et propre. Il aurait fait exactement la même chose."]},
		"missions": [
			{"id": "ski6", "text": "Portez la station au niveau 6", "go": "domain", "say": "On parle de nous à Genève et à Londres."},
			{"id": "annee6", "text": "Louez 6 logements à l'année", "go": "mine", "say": "Des équipes logées, des équipes qui restent."},
			{"id": "tier3", "text": "Passez au rang Station", "go": "city", "say": "Une gare, un office : nous sommes une destination."},
		]},
	{"id": "centans", "title": "L'indépendance", "art": "chapitre6", "keep": "La coupe du dernier soir", "reward": 2000000, "fame": 15, "mairie": 10,
		"goal": "Bâtir un empire qui tourne sans vous. C'est cela, la liberté.",
		"intro": [
			["", "", "« Dernière règle : savoir pourquoi on joue encore. »"],
			["victoire", "", "Un monument à votre nom, une seconde vallée, les pistes jusqu'aux crêtes. Après, vous pourrez vous arrêter."],
		],
		"outro": [
			["", "", "Les torches descendent la montagne.\nTout ce qui brille en bas vous appartient."],
			["victoire", "joie", "New York a appelé. J'ai répondu que vous skiiez. {avant}"],
			["victoire", "", "La retraite, donc ? C'est bien ce que je pensais. Lundi, neuf heures."],
		],
		"missions": [
			{"id": "ski9", "text": "Portez la station au niveau 9", "go": "domain", "say": "Plus haut, il n'y a que le ciel. Et il n'est pas à vendre."},
			{"id": "monument", "text": "Inaugurez un projet de prestige", "go": "empire", "say": "Votre signature, visible de toute la vallée."},
			{"id": "vale2", "text": "Ouvrez un second village", "go": "map", "say": "Un village, c'est un succès. Deux, c'est un groupe."},
			{"id": "party4", "text": "Réussissez une fête notée 4 étoiles", "go": "life", "say": "Tout Gstaad en parle. Discrètement."},
		]},
]

var chapter: int = 0
var phase: String = INTRO
var met: Dictionary = {}          ## missions remplies (elles le restent)
var choices: Dictionary = {}      ## choix -> « a » ou « b »
var thin_left: int = 0            ## jours restants de l'hiver sans neige
var prologue: bool = false        ## prologue vu
var unseen: bool = true           ## une scène attend d'être ouverte et n'a pas encore été signalée


func current() -> Dictionary:
	return CHAPTERS[mini(chapter, CHAPTERS.size() - 1)]


func missions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if phase != END:
		out.assign(current()["missions"] as Array)
	return out


func is_met(id: String) -> bool:
	return met.has(id)


func done_count() -> int:
	var n: int = 0
	for m: Dictionary in missions():
		n += 1 if met.has(String(m["id"])) else 0
	return n


## Mission à mettre en avant : la première qui reste.
func next_mission() -> Dictionary:
	if phase == PLAY:
		for m: Dictionary in missions():
			if not met.has(String(m["id"])):
				return m
	return {}


## Une scène (ouverture ou conclusion) attend le joueur.
func waiting() -> bool:
	return phase == INTRO or phase == OUTRO


# =============================================================================================
# Mesure des missions
# =============================================================================================

static func _villages(g: Game) -> Array[Game]:
	var out: Array[Game] = [g]
	if g.region != null:
		for p: int in g.region.away:
			out.append(g.region.away[p] as Game)
	return out


static func _parties(v: Game, stars: int) -> int:
	var n: int = 0
	for id: Variant in v.life.best:
		n += 1 if int(v.life.best[id]) >= stars else 0
	return n


## [valeur, but]. Le meilleur de vos villages compte.
static func measure(g: Game, id: String) -> Array[int]:
	var need: int = {"own3": 3, "rent2": 2, "tier1": 1, "ski3": 3, "desk2": 2, "riders": 250, "tier2": 2, "firm1": 1, "worth10": 10000000, "snow": 1, "luge": 1,
		"party": 1, "sat": 62, "ski6": 6, "annee6": 6, "tier3": 3, "ski9": 9, "monument": 1, "vale2": 2, "party4": 1}.get(id, 1)
	var best: int = 0
	if id == "worth10":
		return [maxi(0, g.group_worth()), need]
	if id == "vale2":
		return [1 + (g.region.away.size() if g.region != null else 0), need]
	for v: Game in _villages(g):
		var x: int = 0
		match id:
			"own3":
				x = v.my_lots().size()
			"rent2":
				for l: Lot in v.my_lots():
					x += 1 if l.rent_mode != "" else 0
			"tier1", "tier2", "tier3":
				x = v.city.tier
			"ski3", "ski6", "ski9":
				x = v.city.domain.level
			"desk2":
				for u: Dictionary in Resort.UPGRADES:
					x += 1 if Resort.has(v.city.domain, String(u["id"])) else 0
			"snow", "luge":
				x = 1 if Resort.has(v.city.domain, id) else 0
			"riders":
				x = int(v.city.domain.last.get("riders", 0))
			"firm1":
				x = v.firms.mine().size()
			"party":
				x = _parties(v, 1)
			"party4":
				x = _parties(v, 4)
			"sat":
				x = int(v.city.people.resident_sat() * 100.0)
			"annee6":
				for l2: Lot in v.my_lots():
					x += 1 if l2.rent_mode == "annee" else 0
			"monument":
				for it: Dictionary in Prestige.ITEMS:
					x += 1 if v.prestige.is_open(v, String(it["id"])) else 0
		best = maxi(best, x)
	return [best, need]


## « 52 / 80 habitants », vide si la mission se fait en une fois.
static func progress_text(g: Game, id: String) -> String:
	if id.begins_with("tier"):
		var ti: int = int(id.substr(4))
		var need: int = int(City.TIERS[ti]["pop"])
		var txt: String = "%d / %d habitants" % [mini(g.city.pop, need), need]
		for cid: Variant in (City.TIERS[ti]["need"] as Array):
			if not g.city.has_civic(String(cid)):
				txt += " · %s %s" % [String(City.item(String(cid))["name"]).to_lower(), "en chantier" if g.city.has_civic(String(cid), false) else "à bâtir"]
		return txt
	var a: Array[int] = measure(g, id)
	match id:
		"worth10":
			return "%s sur %s" % [Catalog.money(a[0]), Catalog.money(a[1])]
		"sat":
			return "%d %% aujourd'hui" % a[0]
		"riders":
			return "%d par jour le mois dernier" % a[0]
		"ski3", "ski6", "ski9":
			return "niveau %d, travaux en cours" % a[0] if g.city.domain.level_left > 0 else "niveau %d / %d" % [a[0], a[1]]
	if a[1] > 1:
		return "%d / %d" % [mini(a[0], a[1]), a[1]]
	return ""


static func share(g: Game, id: String) -> float:
	if id.begins_with("tier"):
		return clampf(float(g.city.pop) / float(int(City.TIERS[int(id.substr(4))]["pop"])), 0.0, 1.0)
	var a: Array[int] = measure(g, id)
	return clampf(float(a[0]) / maxf(1.0, float(a[1])), 0.0, 1.0)


# =============================================================================================
# Déroulé
# =============================================================================================

func step_day(g: Game) -> void:
	if thin_left > 0:
		thin_left -= 1
		if thin_left == 0:
			g.region.refresh(g)
			g.push_news("Victoire : « Il neige. Le marché se retourne. »", "good")
	_look(g, true)


## Note les missions remplies ; quand toutes le sont, la scène de conclusion est prête.
func _look(g: Game, tell: bool) -> void:
	if phase != PLAY:
		return
	for m: Dictionary in missions():
		var id: String = String(m["id"])
		if met.has(id):
			continue
		var a: Array[int] = measure(g, id)
		if a[0] >= a[1]:
			met[id] = true
			if tell:
				g.push_news("%s : mission réussie. Victoire : « %s »" % [String(m["text"]), String(m["say"])], "goal")
	if done_count() == missions().size():
		phase = OUTRO
		unseen = true


## La scène qui attend : {art, title, kick, lines, choice}. Vide s'il n'y en a pas.
func scene(g: Game) -> Dictionary:
	if not waiting():
		return {}
	var c: Dictionary = current()
	var lines: Array = []
	for l: Variant in (c[phase] as Array):
		var a: Array = (l as Array).duplicate()
		a[2] = _fill(g, String(a[2]))
		lines.append(a)
	return {"art": String(c["art"]), "title": String(c["title"]), "kick": "CHAPITRE %d SUR %d" % [chapter + 1, CHAPTERS.size()], "lines": lines,
		"choice": c.get("choice", {}) if phase == OUTRO else {}, "phase": phase}


func prologue_scene(g: Game) -> Dictionary:
	var lines: Array = []
	for l: Variant in (PROLOGUE["lines"] as Array):
		var a: Array = (l as Array).duplicate()
		a[2] = _fill(g, String(a[2]))
		lines.append(a)
	return {"art": "prologue", "title": String(PROLOGUE["title"]), "kick": "PROLOGUE", "lines": lines, "choice": {}, "phase": "prologue"}


func _fill(g: Game, t: String) -> String:
	var friend: String = "Armand, lui, en est à sa troisième coupe." if String(choices.get("valbrune", "")) == "a" else "Et Valbrune vous a envoyé du champagne."
	return t.replace("{v}", g.city_name()).replace("{avant}", friend)


func goal_text(g: Game) -> String:
	return _fill(g, String(current()["goal"]))


## Le joueur a lu la scène. À l'ouverture : les missions commencent. À la conclusion : récompense, puis chapitre suivant.
## Rend la récompense versée (0 à l'ouverture).
func advance(g: Game, pick: String = "") -> int:
	var c: Dictionary = current()
	var paid: int = 0
	if phase == INTRO:
		phase = PLAY
		if String(c["id"]) == "sansneige":
			thin_left = THIN_DAYS
			g.region.refresh(g)
		_look(g, false)
	elif phase == OUTRO:
		if c.has("choice") and not pick in ["a", "b"]:
			return 0
		paid = int(c["reward"])
		g.mairie = clampf(g.mairie + float(c.get("mairie", 0)), 0.0, 100.0)
		g.life.fame = clampf(g.life.fame + float(c.get("fame", 0)), 0.0, 100.0)
		if c.has("choice"):
			paid += _choose(g, String((c["choice"] as Dictionary)["id"]), pick)
		g.cash += paid
		met.clear()
		if chapter + 1 >= CHAPTERS.size():
			phase = END
		else:
			chapter += 1
			phase = INTRO
		g.push_news("Chapitre terminé : %s. Prime de %s." % [String(c["title"]), Catalog.money(int(c["reward"]))], "goal")
	unseen = waiting()
	g.changed.emit()
	return paid


func _choose(g: Game, id: String, pick: String) -> int:
	choices[id] = pick
	match id + ":" + pick:
		"plans:a":
			g.mairie = clampf(g.mairie + 12.0, 0.0, 100.0)
			g.life.fame = clampf(g.life.fame + 10.0, 0.0, 100.0)
			g.rivals.shift(0, -15)
		"plans:b":
			g.mairie = clampf(g.mairie - 12.0, 0.0, 100.0)
			g.life.fame = clampf(g.life.fame - 6.0, 0.0, 100.0)
			g.rivals.shift(0, 10)
			return 900000
		"valbrune:a":
			g.rivals.shift(0, 45)
		"valbrune:b":
			g.life.fame = clampf(g.life.fame + 6.0, 0.0, 100.0)
			g.mairie = clampf(g.mairie + 6.0, 0.0, 100.0)
	return 0


## Souvenirs gagnés : un par chapitre fini.
func keepsakes() -> Array[String]:
	var out: Array[String] = []
	for i: int in CHAPTERS.size():
		if i < chapter or phase == END:
			out.append(String(CHAPTERS[i]["keep"]))
	return out


## Neige d'un village (Region.refresh) : l'hiver du chapitre 4 en retire, sauf avec des canons.
func snow_factor(v: Game) -> float:
	return THIN if thin_left > 0 and not Resort.has(v.city.domain, "snow") else 1.0


# =============================================================================================
# Sauvegarde
# =============================================================================================

func to_dict() -> Dictionary:
	return {"chapter": chapter, "phase": phase, "met": met.keys(), "choices": choices.duplicate(), "thin": thin_left, "prologue": prologue}


static func from_dict(d: Dictionary) -> Story:
	var s: Story = Story.new()
	s.chapter = clampi(int(d.get("chapter", 0)), 0, CHAPTERS.size() - 1)
	var ph: String = String(d.get("phase", INTRO))
	s.phase = ph if ph in [INTRO, PLAY, OUTRO, END] else INTRO
	for id: Variant in (d.get("met", []) as Array):
		s.met[String(id)] = true
	var ch: Dictionary = d.get("choices", {}) as Dictionary
	for k: Variant in ch:
		s.choices[String(k)] = String(ch[k])
	s.thin_left = maxi(0, int(d.get("thin", 0)))
	s.prologue = bool(d.get("prologue", false))
	s.unseen = s.waiting()
	return s
