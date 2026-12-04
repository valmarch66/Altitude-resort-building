class_name Piste
extends RefCounted
## Piste de ski : tracé posé sur le relief, du départ (haut) à l'arrivée (bas). Simulation pure.
## Le joueur donne des points de passage (plan xz, mètres monde) ; la piste est rééchantillonnée
## tous les SAMPLE_STEP mètres sur le relief, et sa difficulté se déduit de la pente la plus forte.

enum Difficulty { GREEN, BLUE, RED, BLACK }

const SAMPLE_STEP: float = 10.0       ## pas de rééchantillonnage (m)
const SLOPE_WINDOW: float = 30.0      ## pente mesurée sur 30 m (lisse les bosses de maille)
const WIDTH: float = 28.0             ## largeur damée (m)
const MIN_LENGTH: float = 120.0
const MIN_DROP: float = 25.0          ## dénivelé minimal départ → arrivée
const MAX_CLIMB: float = 8.0          ## remontée tolérée (m) : petites bosses permises ; au-delà, on pousse sur les bâtons
const MAX_SLOPE_PCT: float = 100.0    ## 45° : au-delà, c'est de l'alpinisme
## Seuils de pente (en %, sur la fenêtre la plus raide) : vert ≤ 25 %, bleu ≤ 40 %, rouge ≤ 60 %, noir au-delà.
const LIMITS_PCT: Array[float] = [25.0, 40.0, 60.0]
const MAX_TURN_DEG: float = 115.0     ## changement de direction maximal à un point de passage
const COST_BASE: int = 500
const COST_PER_M: int = 6             ## damage, balisage, filets

var id: int = 0
var name: String = ""
var waypoints: PackedVector2Array = PackedVector2Array()   ## points donnés par le joueur (xz)
var path: PackedVector3Array = PackedVector3Array()        ## tracé rééchantillonné sur le relief
var length: float = 0.0
var drop: float = 0.0
var max_slope_pct: float = 0.0
var difficulty: int = Difficulty.GREEN
var errors: PackedStringArray = PackedStringArray()       ## raisons d'invalidité, en français, pour l'interface
## Jonction (calculée par SkiArea, jamais sauvegardée : elle se déduit du tracé) : piste rejointe (0 = aucune)
## et premier échantillon de la queue commune avec elle (-1 = aucune). Le rendu ne redessine pas la queue.
var join_id: int = 0
var shared_from: int = -1
## Embranchement (calculé par SkiArea, jamais sauvegardé) : piste dont celle-ci part (0 = départ d'une
## gare) et échantillon de cette piste où elle s'en détache (-1 = aucun).
var branch_of: int = 0
var branch_at: int = -1


## Construit une piste à partir de points de passage. Vérifier `is_valid()` ensuite.
static func create(hf: Heightfield, points: PackedVector2Array) -> Piste:
	var p: Piste = Piste.new()
	p.waypoints = points
	p.rebuild(hf)
	return p


func is_valid() -> bool:
	return errors.is_empty()


func cost() -> int:
	return COST_BASE + int(round(length * COST_PER_M))


func start() -> Vector3:
	return path[0] if not path.is_empty() else Vector3.ZERO


func finish() -> Vector3:
	return path[path.size() - 1] if not path.is_empty() else Vector3.ZERO


## Recalcule le tracé, les mesures et les erreurs (après modification des points).
func rebuild(hf: Heightfield) -> void:
	errors = PackedStringArray()
	path = resample(hf, waypoints, SAMPLE_STEP)
	length = 0.0
	for i: int in range(1, path.size()):
		length += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
	if waypoints.size() < 2 or path.size() < 2:
		drop = 0.0
		max_slope_pct = 0.0
		errors.append("Trace au moins deux points.")
		return
	drop = path[0].y - path[path.size() - 1].y
	_measure_slopes()
	difficulty = difficulty_for(max_slope_pct)
	var s: float = hf.world_size()
	for wp: Vector2 in waypoints:
		if wp.x < 0.0 or wp.y < 0.0 or wp.x > s or wp.y > s:
			errors.append("La piste sort de la carte : reste dans la vallée.")
			break
	if length < MIN_LENGTH:
		errors.append("Piste trop courte (%d m sur %d) : touche plus bas pour l'allonger." % [int(length), int(MIN_LENGTH)])
	if drop < MIN_DROP:
		errors.append("La piste doit descendre (%d m seulement) : finis-la plus bas dans la pente." % int(drop))
	if max_slope_pct > MAX_SLOPE_PCT:
		errors.append("Trop raide (%d %%) : passe en biais, ou ajoute un virage pour adoucir." % int(max_slope_pct))
	if _max_climb() > MAX_CLIMB:
		errors.append("La piste remonte de %d m : évite le creux en passant à côté, ou annule le dernier point." % int(round(_max_climb())))
	if _max_turn_deg() > MAX_TURN_DEG:
		errors.append("Virage trop serré : ajoute un point intermédiaire pour l'arrondir.")
	if _overlaps_itself():
		errors.append("La piste se recoupe : écarte les virages.")


static func difficulty_for(slope_pct: float) -> int:
	for i: int in LIMITS_PCT.size():
		if slope_pct <= LIMITS_PCT[i]:
			return i
	return Difficulty.BLACK


static func difficulty_name(d: int) -> String:
	return ["Verte", "Bleue", "Rouge", "Noire"][clampi(d, 0, 3)]


## Rééchantillonne une polyligne xz tous les `step` mètres et pose chaque point sur le relief.
static func resample(hf: Heightfield, points: PackedVector2Array, step: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if points.is_empty():
		return out
	out.append(Vector3(points[0].x, hf.height_at(points[0].x, points[0].y), points[0].y))
	var carry: float = 0.0
	for i: int in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var seg: float = a.distance_to(b)
		var d: float = step - carry
		while d < seg:
			var q: Vector2 = a.lerp(b, d / seg)
			out.append(Vector3(q.x, hf.height_at(q.x, q.y), q.y))
			d += step
		carry = seg - (d - step)
	var last: Vector2 = points[points.size() - 1]
	if out.size() == 1 or Vector2(out[out.size() - 1].x, out[out.size() - 1].z).distance_to(last) > 0.5:
		out.append(Vector3(last.x, hf.height_at(last.x, last.y), last.y))
	return out


func _measure_slopes() -> void:
	max_slope_pct = 0.0
	var n: int = maxi(1, int(round(SLOPE_WINDOW / SAMPLE_STEP)))
	for i: int in range(0, path.size() - 1):
		var j: int = mini(i + n, path.size() - 1)
		var run: float = 0.0
		for k: int in range(i + 1, j + 1):
			run += Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z).length()
		if run < 1.0:
			continue
		var fall: float = path[i].y - path[j].y
		max_slope_pct = maxf(max_slope_pct, fall / run * 100.0)


## Plus fort changement de direction (°) aux points de passage du joueur.
func _max_turn_deg() -> float:
	var worst: float = 0.0
	for i: int in range(1, waypoints.size() - 1):
		var a: Vector2 = waypoints[i] - waypoints[i - 1]
		var b: Vector2 = waypoints[i + 1] - waypoints[i]
		if a.length() > 0.5 and b.length() > 0.5:
			worst = maxf(worst, rad_to_deg(absf(a.angle_to(b))))
	return worst


## Vrai si deux portions éloignées le long du tracé se superposent (zig-zag trop serré).
func _overlaps_itself() -> bool:
	var gap: int = int(ceil(WIDTH * 2.5 / SAMPLE_STEP))   # points voisins le long du tracé : ignorés
	var min_d2: float = (WIDTH * 0.8) * (WIDTH * 0.8)
	for i: int in range(0, path.size(), 2):
		for j: int in range(i + gap, path.size(), 2):
			var dx: float = path[i].x - path[j].x
			var dz: float = path[i].z - path[j].z
			if dx * dx + dz * dz < min_d2:
				return true
	return false


## Plus forte remontée cumulée sur le tracé (m) : un creux entre deux points plus hauts.
func _max_climb() -> float:
	var lowest: float = INF
	var worst: float = 0.0
	for p: Vector3 in path:
		lowest = minf(lowest, p.y)
		worst = maxf(worst, p.y - lowest)
	return worst


func to_dict() -> Dictionary:
	var pts: Array[float] = []
	for w: Vector2 in waypoints:
		pts.append(w.x)
		pts.append(w.y)
	return {"id": id, "name": name, "points": pts}


static func from_dict(hf: Heightfield, d: Dictionary) -> Piste:
	var pts: PackedVector2Array = PackedVector2Array()
	var raw: Array = d.get("points", [])
	for i: int in range(0, raw.size() - 1, 2):
		pts.append(Vector2(float(raw[i]), float(raw[i + 1])))
	var p: Piste = Piste.create(hf, pts)
	p.id = int(d.get("id", 0))
	p.name = String(d.get("name", ""))
	return p
