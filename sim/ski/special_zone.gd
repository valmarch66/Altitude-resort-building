class_name SpecialZone
extends RefCounted
## Zone spéciale posée sur une portion de piste (simulation pure) :
## - Snowpark : modules (bosses, tremplins, rails) sur une piste verte ou bleue ;
## - Stade de slalom géant : portes sur une piste rouge.
## La zone suit la piste : elle couvre les échantillons [from_i, to_i] de son tracé.
## Elle coûte à la construction et à l'entretien, et attire des visiteurs (demande de ResortSim).
## L'« Accueil de compétition » (événement) s'appuiera sur SkiArea.special_zones().

enum Kind { SNOWPARK, GS_STADIUM }

const SPECS: Dictionary = {
	Kind.SNOWPARK: {"name": "Snowpark", "short": "Park", "length": 160.0, "cost": 18000, "upkeep": 150,
		"demand": 45.0, "satisfaction": 4, "colors": [Piste.Difficulty.GREEN, Piste.Difficulty.BLUE]},
	Kind.GS_STADIUM: {"name": "Stade de slalom géant", "short": "Stade", "length": 260.0, "cost": 30000, "upkeep": 250,
		"demand": 55.0, "satisfaction": 5, "colors": [Piste.Difficulty.RED]},
}

var id: int = 0
var kind: int = Kind.SNOWPARK
var piste_id: int = 0
var from_i: int = 0
var to_i: int = 0
var errors: PackedStringArray = PackedStringArray()


func spec() -> Dictionary:
	return SPECS.get(kind, SPECS[Kind.SNOWPARK])


func display_name() -> String:
	return String(spec()["name"])


func cost() -> int:
	return int(spec()["cost"])


func is_valid() -> bool:
	return errors.is_empty()


## Zone centrée sur l'échantillon le plus proche de `xz` sur la piste `p`, de la longueur du type, tenue
## dans le tracé (ni sur le départ ni sur l'arrivée). Vérifier is_valid() ensuite.
static func create(p_kind: int, p: Piste, xz: Vector2) -> SpecialZone:
	var z: SpecialZone = SpecialZone.new()
	z.kind = p_kind
	if p == null:
		z.errors.append("Touche une piste pour y poser la zone.")
		return z
	z.piste_id = p.id
	var n: int = p.path.size()
	var span: int = int(ceil(float(z.spec()["length"]) / Piste.SAMPLE_STEP))
	if n < span + 4:
		z.errors.append("Piste trop courte pour un %s (il faut %d m)." % [z.display_name(), int(z.spec()["length"]) + 40])
		return z
	var best: int = 0
	var best_d: float = INF
	for i: int in n:
		var d: float = Vector2(p.path[i].x, p.path[i].z).distance_to(xz)
		if d < best_d:
			best_d = d
			best = i
	z.from_i = clampi(best - span / 2, 2, n - 3 - span)
	z.to_i = z.from_i + span
	var colors: Array = z.spec()["colors"]
	if not colors.has(p.difficulty):
		var names: PackedStringArray = PackedStringArray()
		for c: int in colors:
			names.append(Piste.difficulty_name(c).to_lower())
		z.errors.append("Un %s se pose sur une piste %s (celle-ci est %s)." % [z.display_name(), " ou ".join(names),
				Piste.difficulty_name(p.difficulty).to_lower()])
	return z


func to_dict() -> Dictionary:
	return {"id": id, "kind": kind, "piste": piste_id, "from": from_i, "to": to_i}


static func from_dict(d: Dictionary) -> SpecialZone:
	var z: SpecialZone = SpecialZone.new()
	z.id = int(d.get("id", 0))
	z.kind = clampi(int(d.get("kind", 0)), 0, Kind.size() - 1)
	z.piste_id = int(d.get("piste", 0))
	z.from_i = int(d.get("from", 0))
	z.to_i = int(d.get("to", 0))
	return z
