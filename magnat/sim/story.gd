class_name Story
extends RefCounted
## « L'héritage d'Auguste » : l'histoire du jeu en six chapitres (étape 12). Chaque chapitre ouvre sur une scène, propose
## trois ou quatre missions vérifiées sur la vraie partie, puis se conclut par une seconde scène, parfois avec un choix.
## L'histoire appartient au groupe (Region.story) : elle suit le joueur d'un village à l'autre. Clé facultative « story ».

const PLAY: String = "play"
const INTRO: String = "intro"
const OUTRO: String = "outro"
const END: String = "end"
const THIN_DAYS: int = 60        ## chapitre 4 : hiver sans neige
const THIN: float = 0.72         ## neige restante pendant cet hiver, sans canons

## Répliques : [personnage, humeur, texte]. Personnage vide : le narrateur. {v} : nom du village. {avant} : phrase selon un choix passé.
const PROLOGUE: Dictionary = {"art": "prologue", "title": "L'héritage d'Auguste", "lines": [
	["", "", "Enfant, vous dévoriez le carnet de votre grand-père Auguste. Il vous le laisse, avec une clé et un vieux télésiège."],
	["", "", "Sur la première page, une phrase : « {v} dort. Réveille-la. »"],
	["odette", "", "Ah, vous voilà ! Odette. J'ai fait tourner cette remontée avec Auguste pendant trente ans."],
	["odette", "joie", "Le village entier peut revivre. Venez, je vous montre par où commencer."],
]}

const CHAPTERS: Array[Dictionary] = [
	{"id": "village", "title": "Un village endormi", "art": "chapitre1", "keep": "La clé du premier chalet", "reward": 60000, "mairie": 5,
		"goal": "Rallumer les fenêtres : des logements, des habitants, une mairie.",
		"intro": [
			["odette", "", "Regardez ces volets fermés. Un village sans lumière, ça s'éteint tout doucement."],
			["odette", "", "Achetez, louez, bâtissez. Quand il y aura assez de monde pour une mairie, on parlera du reste."],
		],
		"outro": [
			["odette", "joie", "Vous entendez ? Des enfants dans la rue. Je n'avais plus entendu ça depuis dix ans !"],
			["odette", "", "Auguste gardait cette clé pour le jour où {v} se réveillerait. Elle est à vous."],
		],
		"missions": [
			{"id": "own3", "text": "Possédez 3 biens", "go": "market", "say": "Trois maisons à vous. Auguste a commencé avec une seule."},
			{"id": "rent2", "text": "Louez 2 de vos biens", "go": "mine", "say": "Des fenêtres allumées, enfin !"},
			{"id": "tier1", "text": "Faites du hameau un Village", "go": "city", "say": "Une vraie mairie. On existe sur la carte."},
		]},
	{"id": "saison", "title": "La première saison", "art": "chapitre2", "keep": "Les ciseaux du ruban", "reward": 150000, "fame": 5,
		"goal": "Faire venir les skieurs, et leur donner envie de revenir.",
		"intro": [
			["odette", "", "Le télésiège d'Auguste tient bon, mais une seule piste, on en a vite fait le tour."],
			["odette", "joie", "Il en avait dessiné dix dans son carnet. On commence par les deux suivantes ?"],
		],
		"outro": [
			["odette", "joie", "Une file d'attente ! Chez nous ! J'ai failli embrasser le premier skieur."],
			["odette", "grave", "Par contre, une grosse voiture noire est restée garée devant la mairie toute la journée."],
		],
		"missions": [
			{"id": "ski3", "text": "Portez la station au niveau 3", "go": "domain", "say": "Deux pistes de plus, exactement comme sur le carnet."},
			{"id": "desk2", "text": "Ouvrez 2 équipements de ski", "go": "domain", "say": "Des skis à louer, un café chaud : voilà comment on garde les gens."},
			{"id": "riders", "text": "Accueillez 250 skieurs par jour", "go": "domain", "say": "Deux cent cinquante par jour ! Le vieux compteur de la gare a fait un tour complet."},
		]},
	{"id": "offre", "title": "L'offre de Valbrune", "art": "chapitre3", "keep": "L'enveloppe cachetée", "reward": 250000,
		"goal": "Devenir assez solide pour ne dépendre de personne.",
		"intro": [
			["valbrune", "", "Armand Valbrune. J'ai connu votre grand-père. Nous étions associés, il ne vous l'a pas dit ?"],
			["valbrune", "", "Vous avez du charme, mais pas les reins solides. Je repasserai avec une offre."],
			["odette", "grave", "Lui… Il est parti un matin avec la moitié des plans et toute la caisse. Montrons-lui qui nous sommes."],
		],
		"outro": [
			["valbrune", "", "Je l'avoue, je ne vous attendais pas si haut. Alors voici mon offre pour les plans d'Auguste."],
			["odette", "grave", "Ces dessins, c'est toute sa vie. Mais la caisse, c'est vous qui la tenez. Décidez."],
		],
		"choice": {"id": "plans", "a": ["Garder les plans", "Le village vous admire : relation avec la mairie et renommée en hausse."],
			"b": ["Vendre une copie", "900 000 € tout de suite, mais le village est déçu."],
			"say_a": ["odette", "joie", "Il en a oublié son chapeau. Auguste aurait adoré voir ça !"],
			"say_b": ["odette", "grave", "Une copie seulement… Bon. L'argent servira au village, promettez-le-moi."]},
		"missions": [
			{"id": "tier2", "text": "Passez au rang Commune", "go": "city", "say": "Une école ! Il faut que je prévienne mes petits-neveux."},
			{"id": "firm1", "text": "Dirigez une entreprise", "go": "firms", "say": "Du travail à l'année, voilà ce qui retient les jeunes."},
			{"id": "worth10", "text": "Atteignez 10 M€ de patrimoine", "go": "wealth", "say": "Même Valbrune devra vous dire bonjour le premier."},
		]},
	{"id": "sansneige", "title": "L'hiver sans neige", "art": "chapitre4", "keep": "Le flocon d'argent", "reward": 350000, "mairie": 5,
		"goal": "Préparer un village qui vit même quand la neige se fait attendre.",
		"intro": [
			["odette", "grave", "Dix degrés en plein hiver, la neige fond à vue d'œil. J'ai vu ça deux fois dans ma vie, et la seconde a failli nous fermer."],
			["odette", "", "Pendant deux mois, la neige manquera. Des canons limiteraient la casse. Et si on pensait aussi à l'été ?"],
		],
		"outro": [
			["odette", "joie", "La fête a duré jusqu'à minuit, et personne n'a parlé de la neige !"],
			["odette", "", "En rangeant, j'ai trouvé une lettre d'Auguste, jamais envoyée. Elle est adressée à Armand Valbrune."],
		],
		"missions": [
			{"id": "snow", "text": "Équipez-vous de canons à neige", "go": "domain", "say": "On dirait des étoiles qui sortent d'un tuyau."},
			{"id": "luge", "text": "Ouvrez la luge d'été", "go": "domain", "say": "Je l'ai essayée. Deux fois. Ne le dites à personne."},
			{"id": "party", "text": "Organisez une fête au village", "go": "life", "say": "J'ai dansé, figurez-vous."},
			{"id": "sat", "text": "Portez la satisfaction à 62 %", "go": "city", "say": "Les gens sourient, même sous la pluie."},
		]},
	{"id": "tous", "title": "La montagne pour tous", "art": "chapitre5", "keep": "La lettre d'Auguste", "reward": 700000, "fame": 8,
		"goal": "Grandir sans laisser personne au bord du chemin.",
		"intro": [
			["odette", "", "La lettre dit ceci : « Armand, tu as pris l'argent pour soigner ta fille. J'aurais dit oui, il suffisait de demander. »"],
			["odette", "grave", "Trente ans de colère pour rien. Auguste voulait une montagne ouverte à tout le monde. Finissons ça."],
		],
		"outro": [
			["valbrune", "", "Vous m'avez envoyé sa lettre. Je l'ai lue trois fois. Ma fille va bien, elle dirige mon premier hôtel."],
			["valbrune", "", "Le village fêtera bientôt ses cent ans. Je comprendrais que ma place n'y soit pas."],
		],
		"choice": {"id": "valbrune", "a": ["L'inviter à la fête", "Une vieille querelle se termine : Valbrune devient votre allié."],
			"b": ["Fêter sans lui", "Le village salue votre fermeté, il restera un rival."],
			"say_a": ["valbrune", "", "Merci. Je sais encore faire tourner un télésiège, si cela peut servir."],
			"say_b": ["odette", "", "Je comprends. Certaines portes mettent plus de temps que d'autres à se rouvrir."]},
		"missions": [
			{"id": "ski6", "text": "Portez la station au niveau 6", "go": "domain", "say": "D'en haut, on voit le lac. Auguste me l'avait promis."},
			{"id": "annee6", "text": "Louez 6 logements à l'année", "go": "mine", "say": "Les saisonniers dorment enfin au chaud, et au village."},
			{"id": "tier3", "text": "Passez au rang Station", "go": "city", "say": "Une gare, un office de tourisme : c'est officiel !"},
		]},
	{"id": "centans", "title": "La fête des cent ans", "art": "chapitre6", "keep": "Le fanion des cent ans", "reward": 2000000, "fame": 15, "mairie": 10,
		"goal": "Offrir à {v} l'anniversaire dont Auguste rêvait.",
		"intro": [
			["odette", "joie", "Cent ans ! Il nous faut des pistes jusqu'aux crêtes, un monument, et une fête dont on parlera encore dans cent ans."],
			["odette", "", "Et la dernière page du carnet montre une autre vallée. Il n'a jamais osé. Vous, si."],
		],
		"outro": [
			["", "", "Deux cents torches descendent la montagne. Sur la place, tout le village lève les yeux."],
			["odette", "joie", "La dernière page est pleine. {avant}"],
			["odette", "", "Il reste un carnet neuf dans le tiroir. Le vôtre. Qu'est-ce qu'on y dessine ?"],
		],
		"missions": [
			{"id": "ski9", "text": "Portez la station au niveau 9", "go": "domain", "say": "Je n'étais jamais montée si haut. J'ai pleuré un peu, c'est le vent."},
			{"id": "monument", "text": "Inaugurez un projet de prestige", "go": "empire", "say": "On le voit depuis la vallée !"},
			{"id": "vale2", "text": "Ouvrez un second village", "go": "map", "say": "La dernière page du carnet. Vous l'avez fait."},
			{"id": "party4", "text": "Réussissez une fête notée 4 étoiles", "go": "life", "say": "Quatre étoiles, et la fanfare n'a joué faux qu'une fois."},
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
			g.push_news("Odette : « Il neige ! Sortez voir, il neige ! »", "good")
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
				g.push_news("%s : mission réussie. Odette : « %s »" % [String(m["text"]), String(m["say"])], "goal")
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
	var friend: String = "Et regardez Armand, là-bas : il distribue le vin chaud." if String(choices.get("valbrune", "")) == "a" else "Auguste aurait été si fier de vous."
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
