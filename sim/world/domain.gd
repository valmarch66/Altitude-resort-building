class_name Domain
extends RefCounted
## Secteurs du domaine skiable, à acheter pour l'étendre (façon SimCity). Simulation pure.
## Le versant est découpé en quatre secteurs nommés, d'après le relief (Heightfield) :
##   · « Front de neige » (ouvert au départ) : fond de vallée, tablier débutant sur toute la largeur du
##     versant (vertes des trois couloirs) et secteur central jusqu'au bas de la rouge (verte, bleue,
##     replat de mi-pente, premier mur rouge) — étape 9 : domaine de départ élargi ;
##   · « Versant Soleil » : secteur gauche (longue bleue, rouge en haut) ;
##   · « Combe Noire » : secteur droit (rouge près du village, mur noir) ;
##   · « Les Crêtes » : haut du secteur central (rouge, noire, sous le mur sommital).
## Les frontières suivent les épaulements boisés (Heightfield.SPUR_X), qui rejoignent les sommets latéraux.
## On ne trace pistes et remontées que dans un secteur ouvert (is_open, check_piste, check_lift).
## Sauvegarde : to_dict / load_dict ; champ facultatif. À chaque chargement, tout secteur qui contient
## déjà une construction du joueur est ouvert (une partie existante garde toutes ses pistes, ADR-005).

enum Sector { FRONT, SOLEIL, COMBE, CRETES }

## Données des secteurs (index = Sector). price en pièces, stars = étoiles requises (Progression.tier()).
const SECTORS: Array[Dictionary] = [
	{"id": "front", "name": "Front de neige", "price": 0, "stars": 0,
		"pitch": "Tablier débutant et bas de la combe centrale."},
	{"id": "soleil", "name": "Versant Soleil", "price": 26000, "stars": 2,
		"pitch": "Longues bleues ensoleillées, rouge sous les crêtes."},
	{"id": "combe", "name": "Combe Noire", "price": 40000, "stars": 3,
		"pitch": "Rouge près du village et mur noir pour les experts."},
	{"id": "cretes", "name": "Les Crêtes", "price": 62000, "stars": 4,
		"pitch": "Le haut du domaine : fin de la rouge, noires sous les sommets."},
]

## Limites, en mètres de conception (d = distance horizontale au-dessus du pied du versant).
## Étape 9 : front de neige élargi (avant : 480 m, 1 000-1 890 m, 1 240 m). Une partie existante garde ses
## secteurs achetés (identifiants sauvegardés) et gagne simplement la zone élargie : pas de migration.
const APRON_D: float = 560.0           ## haut du tablier débutant (front de neige sur toute sa largeur)
const APRON_X: Vector2 = Vector2(740.0, 2140.0)    ## largeur du front de neige sur le tablier (3 couloirs)
const MID_D: float = 1470.0            ## haut du front de neige dans le secteur central (bas de la rouge)
## Enveloppe où le terrain verrouillé est voilé (au-delà : cadre de montagne, jamais voilé).
const VEIL_X: Vector2 = Vector2(430.0, 2450.0)
const VEIL_TOP_D: float = 2250.0

signal sector_opened(sector: int)

var heightfield: Heightfield
var _open: Array[bool] = [true, false, false, false]
## Étape 10 : secteurs et limites du site (SiteCatalog) ; site d'origine = constantes ci-dessus.
var sectors: Array[Dictionary] = SECTORS
var apron_d: float = APRON_D
var apron_x: Vector2 = APRON_X
var mid_d: float = MID_D
var anchors: Array[Vector2] = [Vector2(Heightfield.Lane.CENTER, 500.0), Vector2(Heightfield.Lane.LEFT, 1050.0),
	Vector2(Heightfield.Lane.RIGHT, 1000.0), Vector2(Heightfield.Lane.CENTER, 1600.0)]


func _init(hf: Heightfield) -> void:
	heightfield = hf
	var site: Dictionary = SiteCatalog.get_site(hf.site_id)
	var secs: Array = site.get("sectors", []) as Array
	if not secs.is_empty():
		sectors = []
		for d: Variant in secs:
			sectors.append(d as Dictionary)
	if site.has("anchors"):
		anchors.assign(site["anchors"])
	var dm: Dictionary = site.get("domain", {}) as Dictionary
	apron_d = float(dm.get("apron_d", apron_d))
	mid_d = float(dm.get("mid_d", mid_d))
	apron_x = dm.get("apron_x", apron_x) as Vector2


## Domaine d'un site du catalogue (relief construit si non fourni).
static func for_site(id: String, hf: Heightfield = null) -> Domain:
	return Domain.new(hf if hf != null else Heightfield.for_site(id))


## Nom, prix, étoiles, accroche et identifiant d'un secteur de CE site.
func name_of(s: int) -> String:
	return String(sectors[clampi(s, 0, sectors.size() - 1)]["name"])


func price_of(s: int) -> int:
	return int(sectors[clampi(s, 0, sectors.size() - 1)]["price"])


func stars_of(s: int) -> int:
	return int(sectors[clampi(s, 0, sectors.size() - 1)]["stars"])


func pitch_of(s: int) -> String:
	return String(sectors[clampi(s, 0, sectors.size() - 1)]["pitch"])


func id_of(s: int) -> String:
	return String(sectors[clampi(s, 0, sectors.size() - 1)]["id"])


func index_of_id(id: String) -> int:
	for i: int in sectors.size():
		if String(sectors[i]["id"]) == id:
			return i
	return -1


static func count() -> int:
	return SECTORS.size()


static func sector_name(s: int) -> String:
	return String(SECTORS[clampi(s, 0, SECTORS.size() - 1)]["name"])


static func sector_price(s: int) -> int:
	return int(SECTORS[clampi(s, 0, SECTORS.size() - 1)]["price"])


static func sector_stars(s: int) -> int:
	return int(SECTORS[clampi(s, 0, SECTORS.size() - 1)]["stars"])


static func sector_id(s: int) -> String:
	return String(SECTORS[clampi(s, 0, SECTORS.size() - 1)]["id"])


static func index_of(id: String) -> int:
	for i: int in SECTORS.size():
		if String(SECTORS[i]["id"]) == id:
			return i
	return -1


## Abscisse (m de conception) de l'épaulement i (0 gauche, 1 droite) à d m du pied : même tracé que
## Heightfield._shape (l'épaulement rejoint en montant le sommet latéral).
static func spur_x(i: int, d: float) -> float:
	var ax: float = lerpf(Heightfield.SPUR_X[i], Heightfield.SPUR_PEAK_X[i], smoothstep(1450.0, 2400.0, d))
	return ax + 30.0 * sin(d / 260.0 + i)


## Épaulement i de CE site (frontière entre secteurs), m de conception.
func site_spur_x(i: int, d: float) -> float:
	var ax: float = lerpf(heightfield.spur_x[i], heightfield.spur_peak_x[i], smoothstep(1450.0, 2400.0, d))
	return ax + 30.0 * sin(d / 260.0 + i)


## Secteur d'un point (xz en mètres monde). Tout point de la carte appartient à un secteur.
func sector_at(xz: Vector2) -> int:
	var p: Vector2 = xz / heightfield.scale()
	var d: float = Heightfield.FOOT_Z - p.y
	if d < 0.0:
		return Sector.FRONT          # fond de vallée, village
	if d < apron_d:
		if p.x < apron_x.x:
			return Sector.SOLEIL
		if p.x > apron_x.y:
			return Sector.COMBE
		return Sector.FRONT
	if p.x < site_spur_x(0, d):
		return Sector.SOLEIL
	if p.x > site_spur_x(1, d):
		return Sector.COMBE
	return Sector.FRONT if d < mid_d else Sector.CRETES


## Vrai si le terrain voilé (verrouillé) doit être assombri à ce point : seulement dans l'enveloppe du
## domaine skiable, jamais sur le cadre de montagne lointain.
func in_veil(xz: Vector2) -> bool:
	var p: Vector2 = xz / heightfield.scale()
	var d: float = Heightfield.FOOT_Z - p.y
	return d >= 0.0 and d <= VEIL_TOP_D and p.x >= VEIL_X.x and p.x <= VEIL_X.y


func is_sector_open(s: int) -> bool:
	return s >= 0 and s < _open.size() and _open[s]


## Vrai si l'on peut construire (piste, remontée) à ce point.
func is_open(xz: Vector2) -> bool:
	return is_sector_open(sector_at(xz))


func open_count() -> int:
	var n: int = 0
	for o: bool in _open:
		if o:
			n += 1
	return n


## Secteurs achetés (hors front de neige, ouvert d'office).
func owned_count() -> int:
	return open_count() - 1


func locked_sectors() -> Array[int]:
	var out: Array[int] = []
	for s: int in _open.size():
		if not _open[s]:
			out.append(s)
	return out


## Raison pour laquelle le secteur ne peut pas être acheté ("" = possible).
func buy_block_reason(s: int, stars: int, money: int) -> String:
	if is_sector_open(s):
		return "%s est déjà ouvert." % name_of(s)
	if stars < stars_of(s):
		return "%s demande %d étoiles (tu en as %d)." % [name_of(s), stars_of(s), stars]
	if money < price_of(s):
		return "Il manque %d pièces pour acheter %s." % [price_of(s) - money, name_of(s)]
	return ""


## Ouvre un secteur (l'appelant a débité le prix). Renvoie false s'il était déjà ouvert.
func open_sector(s: int) -> bool:
	if s < 0 or s >= _open.size() or _open[s]:
		return false
	_open[s] = true
	sector_opened.emit(s)
	return true


func open_all() -> void:
	for s: int in _open.size():
		open_sector(s)


## Premier secteur fermé traversé par ces points (xz monde), -1 s'ils sont tous dans le domaine ouvert.
func first_locked(points: PackedVector2Array) -> int:
	for q: Vector2 in points:
		var s: int = sector_at(q)
		if not _open[s]:
			return s
	return -1


func _locked_message(s: int, what: String) -> String:
	return "%s hors domaine : achète %s (%s pièces) pour construire ici." % [what, name_of(s), _thousands(price_of(s))]


## Ajoute une erreur à la piste si son tracé sort du domaine ouvert.
func check_piste(p: Piste) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for q: Vector3 in p.path:
		pts.append(Vector2(q.x, q.z))
	if pts.is_empty():
		for q2: Vector2 in p.waypoints:
			pts.append(q2)
	var s: int = first_locked(pts)
	if s >= 0:
		p.errors.append(_locked_message(s, "Piste"))


## Ajoute une erreur à la remontée si une gare ou la ligne sort du domaine ouvert.
func check_lift(l: Lift) -> void:
	var s: int = first_locked(_lift_points(l))
	if s >= 0:
		l.errors.append(_locked_message(s, "Remontée"))


static func _lift_points(l: Lift) -> PackedVector2Array:
	var a: Vector2 = Vector2(l.bottom.x, l.bottom.z)
	var b: Vector2 = Vector2(l.top.x, l.top.z)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in 9:
		pts.append(a.lerp(b, i / 8.0))
	return pts


## Ouvre tout secteur qui contient déjà une piste ou une remontée (migration, ADR-005).
## Renvoie les secteurs ouverts ainsi.
func open_for_existing(area: SkiArea) -> Array[int]:
	var opened: Array[int] = []
	var pts: PackedVector2Array = PackedVector2Array()
	for l: Lift in area.lifts:
		pts.append_array(_lift_points(l))
	for p: Piste in area.pistes:
		for q: Vector3 in p.path:
			pts.append(Vector2(q.x, q.z))
	for q2: Vector2 in pts:
		var s: int = sector_at(q2)
		if not _open[s]:
			_open[s] = true
			opened.append(s)
	return opened


## Centre (xz monde) d'un secteur, pour y poser son panneau : point de l'axe du couloir correspondant.
func sector_anchor(s: int) -> Vector2:
	var a: Vector2 = anchors[clampi(s, 0, anchors.size() - 1)]
	return heightfield.fall_line(a.y, int(a.x))


# --- Altitudes réelles ---------------------------------------------------------------------------

const VALLEY_ALTITUDE: float = 1450.0   ## altitude affichée du fond de vallée (m)


## Altitude affichée (m au-dessus de la mer) d'une hauteur du relief (m monde) : le fond de vallée
## (Heightfield.FLOOR_H) vaut 1 450 m, l'échelle de conception est rétablie (carte de test comprise).
static func display_altitude(hf: Heightfield, h: float) -> int:
	var k: float = hf.scale()
	return int(round(hf.valley_altitude + (h - Heightfield.FLOOR_H * k) / k))


## Altitude affichée au point xz (m monde).
static func altitude_at(hf: Heightfield, xz: Vector2) -> int:
	return display_altitude(hf, hf.height_at(xz.x, xz.y))


## « 2 310 m » (espace fine insécable des milliers).
static func altitude_text(alt: int) -> String:
	return "%s m" % _thousands(alt)


## Dénivelé affiché (m) entre deux hauteurs du relief.
static func display_drop(hf: Heightfield, h_top: float, h_bottom: float) -> int:
	return int(round(absf(h_top - h_bottom) / hf.scale()))


static func _thousands(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# --- Sauvegarde ----------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var ids: Array[String] = []
	for s: int in _open.size():
		if _open[s]:
			ids.append(id_of(s))
	return {"open": ids}


## Recharge (sans signal). `d` vide ou absent (sauvegarde antérieure aux secteurs) : front de neige seul.
## Dans tous les cas, les secteurs qui contiennent déjà une construction de `area` sont ouverts.
## Renvoie les secteurs ouverts par cette règle (migration).
func load_dict(d: Dictionary, area: SkiArea = null) -> Array[int]:
	_open = [true, false, false, false]
	var ids: Variant = d.get("open", [])
	if ids is Array:
		for id: Variant in ids:
			var s: int = index_of_id(String(id))
			if s >= 0:
				_open[s] = true
	if area == null:
		return []
	return open_for_existing(area)
