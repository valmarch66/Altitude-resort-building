class_name ResortGroup
extends RefCounted
## Groupe de stations (étape 10, lot N) : simulation pure, sans Node ni fichier.
##
## Le joueur possède une station d'origine (« Val d'Altitude » par défaut, renommable) : c'est la carrière
## existante (user://save.json, jamais touchée ici). Il peut ouvrir d'autres sites du massif quand sa station
## d'origine a atteint un palier (étoiles, puis rangs) et que la trésorerie du groupe couvre le prix.
## La trésorerie du groupe est un solde à part, alimenté par des virements depuis les stations
## (station → groupe) et qui peut repartir vers une station (groupe → station).
##
## Les reliefs et données détaillées des sites viennent de SiteCatalog (agent « sites ») quand il existe ;
## sinon SITES ci-dessous sert de repli (nom et altitudes). Les conditions d'ouverture et les prix restent ici.
## Persistance : to_dict()/from_dict() (fichier user://group.json, voir GameSession) ; absent = groupe neuf.

const ORIGIN: String = "origin"
const ORDER: Array[String] = ["origin", "alpage", "haute_altitude", "grand_domaine"]
const DEFAULT_ORIGIN_NAME: String = "Val d'Altitude"
const NAME_MAX: int = 24
const CATALOG_SCRIPT: String = "res://sim/world/site_catalog.gd"

## Données de repli et conditions d'ouverture. tier : palier de la station d'origine (1-5 = étoiles,
## 6-10 = rang 1-5, voir ObjectiveCatalog). map : position de la pastille sur la carte du massif (0..1).
const SITES: Dictionary = {
	"origin": {"name": "Val d'Altitude", "village_alt": 1450, "top_alt": 2858, "tier": 0, "price": 0,
		"pitch": "Votre première station, trois secteurs au-dessus du village.", "map": Vector2(0.50, 0.66)},
	"alpage": {"name": "Village d'alpage", "village_alt": 1100, "top_alt": 2150, "tier": 2, "price": 90000,
		"pitch": "Village bas, versants doux et boisés. La station des familles.", "map": Vector2(0.24, 0.80)},
	"haute_altitude": {"name": "Haute altitude", "village_alt": 1850, "top_alt": 3300, "tier": 4, "price": 240000,
		"pitch": "Village à 1 850 m, glacier au sommet, pentes raides. Neige assurée.", "map": Vector2(0.70, 0.30)},
	"grand_domaine": {"name": "Grand domaine relié", "village_alt": 1300, "top_alt": 2950, "tier": 6, "price": 600000,
		"pitch": "Deux vallées séparées par un col, à relier par les remontées.", "map": Vector2(0.27, 0.40)},
	# Étape 13 (lot U) : stations des autres massifs (carte du monde). geo : (longitude, latitude) du site ;
	# world : pastille sur la carte du monde (fractions du cadre, reliée au site par un trait) ;
	# potential : gains attendus (€/min) une fois la station lancée, affichés avant l'ouverture.
	"arolles": {"name": "Les Arolles", "village_alt": 1550, "top_alt": 3050, "tier": 5, "price": 350000,
		"pitch": "Deux vallées d'alpage reliées, sous les glaciers.", "region": "Alpes du Nord",
		"geo": Vector2(7.2, 45.6), "world": Vector2(0.84, 0.62), "potential": 32.0},
	"neste": {"name": "Port de Neste", "village_alt": 1700, "top_alt": 2600, "tier": 3, "price": 150000,
		"pitch": "Station de col ensoleillée, idéale pour les familles.", "region": "Pyrénées",
		"geo": Vector2(0.4, 42.8), "world": Vector2(0.50, 0.62), "potential": 18.0},
	"elk_basin": {"name": "Elk Basin", "village_alt": 2500, "top_alt": 3750, "tier": 7, "price": 750000,
		"pitch": "Grand bassin d'altitude, poudreuse sèche et couloirs raides.", "region": "Rocheuses",
		"geo": Vector2(-106.8, 39.6), "world": Vector2(0.20, 0.36), "potential": 55.0},
	"shirayuki": {"name": "Shirayuki Kōgen", "village_alt": 800, "top_alt": 1900, "tier": 6, "price": 520000,
		"pitch": "Forêts de bouleaux et poudreuse tous les jours.", "region": "Japon",
		"geo": Vector2(138.5, 36.7), "world": Vector2(0.42, 0.30), "potential": 44.0},
	"fjellby": {"name": "Fjellby", "village_alt": 600, "top_alt": 1500, "tier": 4, "price": 220000,
		"pitch": "Village de bois au bord du fjord, pistes éclairées.", "region": "Scandinavie",
		"geo": Vector2(12.5, 61.8), "world": Vector2(0.38, 0.50), "potential": 24.0},
}
## Stations des autres massifs, dans l'ordre de la carte du monde.
const WORLD_ORDER: Array[String] = ["neste", "fjellby", "arolles", "shirayuki", "elk_basin"]
## Massif d'origine sur la carte du monde (Alpes du Nord) : pastille qui ramène à la carte du massif.
const HOME_GEO: Vector2 = Vector2(6.3, 45.9)
const HOME_WORLD: Vector2 = Vector2(0.80, 0.47)
## Gains hors ligne : plafond de 8 h et part des gains récents (la station tourne au ralenti sans toi).
const OFFLINE_CAP_S: int = 8 * 3600
const OFFLINE_MIN_S: int = 120
const OFFLINE_RATE: float = 1.0

## Noms choisis par le joueur (id → nom) ; absent = nom du site.
var names: Dictionary = {}
## Sites ouverts, dans l'ordre d'ouverture (l'origine toujours en premier).
var open: Array[String] = [ORIGIN]
## Trésorerie propre au groupe (€).
var treasury: int = 0
## Revenus cumulés de chaque station depuis son entrée dans le groupe (id → €).
var revenue: Dictionary = {}
## Dernier état connu de chaque station (id → {tier, money, day, visitors, satisfaction}).
var stats: Dictionary = {}
## Dernière station jouée (Continuer la reprend).
var last_played: String = ORIGIN
## Virements cumulés (id → solde net versé au groupe), pour l'historique.
var transfers: Dictionary = {}
## Étape 11 : résultats (bénéfice net) des derniers jours de chaque station (id → Array[int], au plus
## EARNINGS_DAYS), pour les gains par minute affichés sur la Carte du massif.
var earnings: Dictionary = {}

## Étape 14 (lot W) : enseignes et établissements (clé facultative « chains » ; absente = aucune enseigne).
var chains: ChainNetwork = ChainNetwork.new()
## Étape 15 : lignes de train du massif et aéroport (clés facultatives « rail_links » et « airport »).
var transport: GroupTransport = GroupTransport.new()

const EARNINGS_DAYS: int = 5
## Minutes de jeu d'une journée complète (horloge de 24 h) : base des gains « par minute ».
const DAY_MINUTES: float = 1440.0


# --- Catalogue ----------------------------------------------------------------------------------------

## Données d'un site : repli SITES complété par SiteCatalog.info(id) s'il existe.
static func info(id: String) -> Dictionary:
	var base: Dictionary = (SITES.get(id, {}) as Dictionary).duplicate()
	var cat: Script = _catalog()
	if cat != null:
		var v: Variant = cat.call("info", id)
		if v is Dictionary:
			for k: Variant in (v as Dictionary):
				if not (String(k) in ["tier", "price", "map"]):
					base[k] = (v as Dictionary)[k]
	return base


static func _catalog() -> Script:
	# TODO(étape 10, lot O) : SiteCatalog est fourni par l'agent « sites » ; lecture dynamique pour que ce
	# fichier compile avec ou sans lui. Une fois fusionné, on peut l'appeler directement.
	if not ResourceLoader.exists(CATALOG_SCRIPT):
		return null
	var s: Script = load(CATALOG_SCRIPT) as Script
	return s if s != null and s.has_method("info") else null


static func is_site(id: String) -> bool:
	return SITES.has(id)


static func is_world(id: String) -> bool:
	return WORLD_ORDER.has(id)


## Région affichée d'un site (« Alpes du Nord » pour le massif d'origine).
static func region_of(id: String) -> String:
	return String((SITES.get(id, {}) as Dictionary).get("region", "Alpes du Nord"))


## Gains par minute affichés : moyenne récente si la station a joué, sinon son potentiel annoncé.
func shown_per_minute(id: String) -> float:
	if is_open(id) and (earnings.get(id, []) as Array).size() > 0:
		return earnings_per_minute(id)
	return float((SITES.get(id, {}) as Dictionary).get("potential", 0.0))


## Nombre de stations ouvertes hors du massif d'origine (succès « Ambassadeur »).
func world_open_count() -> int:
	var n: int = 0
	for id: String in open:
		if is_world(id):
			n += 1
	return n


## Gains hors ligne (€) : `seconds_away` secondes réelles d'absence, plafonnées à 8 h, au rythme
## récent de la station (€ par minute). Rien sous OFFLINE_MIN_S ni si la station perd de l'argent.
static func offline_income(per_minute: float, seconds_away: int) -> int:
	if seconds_away < OFFLINE_MIN_S or per_minute <= 0.0:
		return 0
	var s: int = mini(seconds_away, OFFLINE_CAP_S)
	return int(floor(per_minute * OFFLINE_RATE * float(s) / 60.0))


## Palier demandé (nombre affiché : « 3 étoiles » ou « rang 2 »).
static func tier_label(tier: int) -> String:
	if tier <= 0:
		return ""
	if tier <= 5:
		return "%d étoile%s" % [tier, "s" if tier > 1 else ""]
	return "rang %d" % (tier - 5)


# --- Noms -----------------------------------------------------------------------------------------------

func display_name(id: String) -> String:
	var n: String = String(names.get(id, ""))
	if n != "":
		return n
	return DEFAULT_ORIGIN_NAME if id == ORIGIN else String(info(id).get("name", id))


## Renomme une station du groupe (nom vide = nom d'origine). Renvoie false si refusé.
func rename(id: String, new_name: String) -> bool:
	if not is_site(id):
		return false
	var n: String = new_name.strip_edges().replace("\n", " ").left(NAME_MAX)
	if n == "":
		names.erase(id)
	else:
		names[id] = n
	return true


# --- Ouverture ------------------------------------------------------------------------------------------

func is_open(id: String) -> bool:
	return open.has(id)


func origin_tier() -> int:
	return int((stats.get(ORIGIN, {}) as Dictionary).get("tier", 0))


## Raison du refus d'ouverture ("" si possible).
func open_block_reason(id: String) -> String:
	if not is_site(id):
		return "Site inconnu."
	if is_open(id):
		return "Station déjà ouverte."
	var s: Dictionary = SITES[id]
	var need: int = int(s["tier"])
	if origin_tier() < need:
		return "%s doit atteindre %s." % [display_name(ORIGIN), tier_label(need)]
	if treasury < int(s["price"]):
		return "Trésorerie du groupe insuffisante : %s\u00A0€ à réunir." % _thousands(int(s["price"]) - treasury)
	return ""


func can_open(id: String) -> bool:
	return open_block_reason(id) == ""


## Ouvre un site : prélève le prix sur la trésorerie du groupe. Renvoie true si ouvert.
func open_site(id: String) -> bool:
	if not can_open(id):
		return false
	treasury -= int((SITES[id] as Dictionary)["price"])
	open.append(id)
	revenue[id] = 0
	return true


# --- Trésorerie -----------------------------------------------------------------------------------------

## Virement station → groupe. station_money : solde actuel de la station. Renvoie le montant viré (0 si refusé).
func deposit(id: String, amount: int, station_money: int) -> int:
	if not is_open(id) or amount <= 0 or amount > station_money:
		return 0
	treasury += amount
	transfers[id] = int(transfers.get(id, 0)) + amount
	return amount


## Virement groupe → station. Renvoie le montant viré (0 si refusé).
func withdraw(id: String, amount: int) -> int:
	if not is_open(id) or amount <= 0 or amount > treasury:
		return 0
	treasury -= amount
	transfers[id] = int(transfers.get(id, 0)) - amount
	return amount


# --- Suivi des stations ---------------------------------------------------------------------------------

## Fin de journée d'une station : revenus cumulés (recettes du jour, sans les dépenses).
func record_day(id: String, income: int) -> void:
	if is_open(id) and income > 0:
		revenue[id] = int(revenue.get(id, 0)) + income


## Fin de journée d'une station : bénéfice net du jour, gardé sur les EARNINGS_DAYS derniers jours.
func record_profit(id: String, profit: int) -> void:
	if not is_open(id):
		return
	var arr: Array = (earnings.get(id, []) as Array).duplicate()
	arr.append(profit)
	while arr.size() > EARNINGS_DAYS:
		arr.remove_at(0)
	earnings[id] = arr


## Gains moyens par minute de jeu (€/min) sur les derniers jours ; 0 sans journée enregistrée.
func earnings_per_minute(id: String) -> float:
	var arr: Array = earnings.get(id, []) as Array
	if arr.is_empty():
		return 0.0
	var t: float = 0.0
	for v: Variant in arr:
		t += float(v)
	return t / float(arr.size()) / DAY_MINUTES


## Gains par minute du groupe : somme des stations ouvertes.
func total_earnings_per_minute() -> float:
	var t: float = 0.0
	for id: String in open:
		t += earnings_per_minute(id)
	return t


## Texte court « 12,4 €/min » (une décimale sous 100 €/min).
static func per_minute_text(v: float) -> String:
	var minus: String = "−" if v < 0.0 else ""
	var a: float = absf(v)
	if a >= 100.0:
		return "%s%s\u00A0€/min" % [minus, _thousands(int(round(a)))]
	return "%s%s\u00A0€/min" % [minus, ("%.1f" % a).replace(".", ",")]


## Dernier état connu d'une station (affiché sur la carte et utilisé pour les conditions d'ouverture).
func note_station(id: String, tier: int, money: int, day: int, visitors: int = 0, satisfaction: int = 0) -> void:
	if not is_open(id):
		return
	stats[id] = {"tier": tier, "money": money, "day": day, "visitors": visitors, "satisfaction": satisfaction}


func station_tier(id: String) -> int:
	return int((stats.get(id, {}) as Dictionary).get("tier", 0))


## Classement des stations ouvertes : revenus cumulés, puis palier, puis ordre d'ouverture.
func ranking() -> Array[String]:
	var out: Array[String] = open.duplicate()
	out.sort_custom(func(a: String, b: String) -> bool:
		var ra: int = int(revenue.get(a, 0))
		var rb: int = int(revenue.get(b, 0))
		if ra != rb:
			return ra > rb
		if station_tier(a) != station_tier(b):
			return station_tier(a) > station_tier(b)
		return open.find(a) < open.find(b))
	return out


func total_revenue() -> int:
	var t: int = 0
	for id: String in open:
		t += int(revenue.get(id, 0))
	return t


# --- Sauvegarde -----------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var d: Dictionary = {"names": names.duplicate(), "open": open.duplicate(), "treasury": treasury,
		"revenue": revenue.duplicate(), "stats": stats.duplicate(true), "last_played": last_played,
		"transfers": transfers.duplicate(), "earnings": earnings.duplicate(true)}
	if not chains.is_empty():
		d["chains"] = chains.to_dict()
	if not transport.links.is_empty():
		d["rail_links"] = transport.links_to_array()
	if transport.airport > 0:
		d["airport"] = transport.airport_to_dict()
	return d


## Charge un groupe ; tout champ absent ou invalide reprend sa valeur par défaut (l'origine reste ouverte).
static func from_dict(d: Dictionary) -> ResortGroup:
	var g: ResortGroup = ResortGroup.new()
	var n: Variant = d.get("names", {})
	if n is Dictionary:
		for k: Variant in (n as Dictionary):
			g.rename(String(k), String((n as Dictionary)[k]))
	var o: Variant = d.get("open", [])
	if o is Array:
		for id: Variant in (o as Array):
			if is_site(String(id)) and not g.open.has(String(id)):
				g.open.append(String(id))
	g.treasury = maxi(0, int(d.get("treasury", 0)))
	for key: String in ["revenue", "transfers"]:
		var v: Variant = d.get(key, {})
		if v is Dictionary:
			for k: Variant in (v as Dictionary):
				if g.open.has(String(k)):
					(g.get(key) as Dictionary)[String(k)] = int((v as Dictionary)[k])
	var s: Variant = d.get("stats", {})
	if s is Dictionary:
		for k: Variant in (s as Dictionary):
			if g.open.has(String(k)) and (s as Dictionary)[k] is Dictionary:
				g.stats[String(k)] = ((s as Dictionary)[k] as Dictionary).duplicate()
	var e: Variant = d.get("earnings", {})   # facultatif (étape 11)
	if e is Dictionary:
		for k: Variant in (e as Dictionary):
			if g.open.has(String(k)) and (e as Dictionary)[k] is Array:
				var arr: Array = []
				for v: Variant in ((e as Dictionary)[k] as Array).slice(-EARNINGS_DAYS):
					arr.append(int(v))
				g.earnings[String(k)] = arr
	var ch: Variant = d.get("chains", {})   # facultatif (étape 14)
	if ch is Dictionary:
		g.chains = ChainNetwork.from_dict(ch as Dictionary)
	g.transport.load_links(d.get("rail_links", []), g)   # facultatif (étape 15)
	g.transport.load_airport(d.get("airport", {}), g)    # facultatif (étape 15, lot Z)
	var lp: String = String(d.get("last_played", ORIGIN))
	g.last_played = lp if g.open.has(lp) else ORIGIN
	return g


static func _thousands(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out
