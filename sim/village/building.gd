class_name Building
extends RefCounted
## Bâtiment du village posé par le joueur. Simulation pure.
## Position = centre de l'emprise dans le plan xz (mètres monde), aimantée à la grille de 6 m :
## les bords de l'emprise tombent sur la grille. Rotation en degrés : 0, 90, 180 ou 270
## (0 = façade principale vers +z, c'est-à-dire vers l'aval de la vallée).

var id: int = 0
var type_id: String = ""
var level: int = 1
var xz: Vector2 = Vector2.ZERO
var rotation: int = 0
## Étape 12 : personnalisation (style, façade, toit, étages, étoiles d'hôtel… voir BuildingStyle).
## Vide pour une sauvegarde ancienne : effets et rendu identiques.
var custom: Dictionary = {}
## Messages d'erreur (français) remplis par Village.check_building ; vide = constructible.
var errors: Array[String] = []


static func create(p_type: String, p_xz: Vector2, p_rotation: int = 0, p_level: int = 1) -> Building:
	var b: Building = Building.new()
	b.type_id = p_type
	b.rotation = normalize_rotation(p_rotation)
	b.level = clampi(p_level, 1, maxi(1, BuildingCatalog.max_level(p_type)))
	b.xz = snap_center(p_xz, b.size())
	return b


static func normalize_rotation(r: int) -> int:
	var q: int = int(round(float(r) / 90.0)) % 4
	if q < 0:
		q += 4
	return q * 90


## Centre aimanté : les bords d'une emprise de taille `sz` tombent sur la grille.
static func snap_center(p: Vector2, sz: Vector2) -> Vector2:
	var g: float = BuildingCatalog.GRID
	var corner: Vector2 = p - sz * 0.5
	corner = Vector2(round(corner.x / g) * g, round(corner.y / g) * g)
	return corner + sz * 0.5


func is_valid() -> bool:
	return errors.is_empty()


func spec() -> Dictionary:
	return BuildingCatalog.spec(type_id)


func display_name() -> String:
	return BuildingCatalog.display_name(type_id)


## Emprise (x, z) tenant compte de la rotation.
func size() -> Vector2:
	var s: Vector2 = BuildingCatalog.size_of(type_id)
	return Vector2(s.y, s.x) if rotation % 180 != 0 else s


## Rectangle d'emprise dans le plan xz (position = coin x/z minimal).
func rect() -> Rect2:
	var s: Vector2 = size()
	return Rect2(xz - s * 0.5, s)


## Direction de la façade principale dans le plan xz (unitaire).
func facing() -> Vector2:
	match rotation:
		90:
			return Vector2(1.0, 0.0)
		180:
			return Vector2(0.0, -1.0)
		270:
			return Vector2(-1.0, 0.0)
	return Vector2(0.0, 1.0)


func max_level() -> int:
	return BuildingCatalog.max_level(type_id)


func can_upgrade() -> bool:
	return level < max_level()


## Coût du niveau suivant, -1 si déjà au maximum.
func upgrade_cost() -> int:
	return BuildingCatalog.upgrade_cost(type_id, level)


## Somme déjà investie (construction + améliorations) : sert au remboursement partiel éventuel.
func invested() -> int:
	var c: Array = spec().get("cost", [])
	var total: int = 0
	for i: int in mini(level, c.size()):
		total += int(c[i])
	return total + int(custom.get(BuildingStyle.PAID, 0))


func upkeep() -> int:
	return BuildingStyle.upkeep(type_id, level, custom, BuildingCatalog.upkeep(type_id, level))


## Effets du niveau, corrigés par la personnalisation (BuildingStyle) et les étoiles d'un hôtel.
func effects() -> Dictionary:
	return BuildingStyle.apply(type_id, level, custom, BuildingCatalog.effects(type_id, level))


func to_dict() -> Dictionary:
	var d: Dictionary = {"id": id, "type": type_id, "level": level, "x": xz.x, "z": xz.y, "rot": rotation}
	if not custom.is_empty():
		d["cust"] = custom.duplicate(true)
	return d


static func from_dict(d: Dictionary) -> Building:
	var b: Building = Building.new()
	b.id = int(d.get("id", 0))
	b.type_id = str(d.get("type", ""))
	b.rotation = normalize_rotation(int(d.get("rot", 0)))
	b.level = clampi(int(d.get("level", 1)), 1, maxi(1, BuildingCatalog.max_level(b.type_id)))
	b.xz = Vector2(float(d.get("x", 0.0)), float(d.get("z", 0.0)))
	b.custom = BuildingStyle.sanitize(d.get("cust", {}))   # facultatif (étape 12)
	return b
