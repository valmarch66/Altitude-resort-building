class_name RaceView
extends Node3D
## Course du stade (étape 13, lot U) : rendu seul d'une course Competition.
## Les coureurs partent un par un de la cabane de départ et descendent le stade en contournant les
## portes rouges et bleues de ZoneView (mêmes positions : un échantillon de 10 m sur 2,6, ±5 m).
## Une banderole d'arche rouge alpin marque l'arrivée pendant la course ; des spectateurs (silhouettes)
## bordent la ligne. Durée réelle d'une manche ≈ RUN_S, proportionnelle au temps simulé du coureur.

signal racer_started(index: int)
signal racer_finished(index: int)
signal race_finished

const RUN_S: float = 5.5
const GAP_S: float = 1.2
const SCALE: float = 2.0             ## coureur exagéré : lisible au niveau « détail »
const GATE_STEP: float = 2.6
const GATE_LAT: float = 5.0

var race: Dictionary = {}
var heightfield: Heightfield
var _path: PackedVector3Array = PackedVector3Array()
var _from: float = 0.0
var _to: float = 0.0
var _mm: MultiMeshInstance3D
var _arch: MeshInstance3D
var _order: Array[int] = []           ## ordre de départ (dossards)
var _current: int = -1
var _t: float = 0.0
var _best: float = 0.0
var running: bool = false


## Prépare la course sur le stade : piste (tracé) et bornes de la zone (échantillons).
func start(p_race: Dictionary, piste_path: PackedVector3Array, from_i: int, to_i: int, hf: Heightfield) -> void:
	race = p_race
	heightfield = hf
	_path = piste_path
	_from = float(from_i) + 0.5
	_to = float(to_i) - 0.5
	if _mm == null:
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = SkierView.skier_mesh("ski")
		mm.instance_count = 1
		_mm = MultiMeshInstance3D.new()
		_mm.multimesh = mm
		_mm.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(4000, 4000, 4000))
		add_child(_mm)
		_arch = MeshInstance3D.new()
		_arch.material_override = LifeKit.body_material()
		add_child(_arch)
	_arch.mesh = _arch_mesh()
	_arch.transform = _frame(_to, 0.0)
	_arch.visible = true
	_order.clear()
	for i: int in (race["racers"] as Array).size():
		_order.append(i)
	_current = -1
	_t = GAP_S * 0.5
	_best = INF
	for r: Variant in race["racers"]:
		_best = minf(_best, float((r as Dictionary)["time"]))
	_mm.multimesh.visible_instance_count = 0
	running = true
	set_process(true)


func stop() -> void:
	running = false
	set_process(false)
	if _mm != null:
		_mm.multimesh.visible_instance_count = 0
	if _arch != null:
		_arch.visible = false


## Durée réelle de la manche d'un coureur.
func run_seconds(index: int) -> float:
	var t: float = float((race["racers"] as Array)[index]["time"])
	return RUN_S * t / maxf(_best, 1.0)


func current_racer() -> int:
	return _order[_current] if _current >= 0 and _current < _order.size() else -1


## Avancement (0..1) de la manche en cours.
func progress() -> float:
	var r: int = current_racer()
	return clampf(_t / run_seconds(r), 0.0, 1.0) if r >= 0 else 0.0


func _process(delta: float) -> void:
	if not running:
		return
	_t += delta
	if _current < 0 or _t >= run_seconds(_order[_current]) + GAP_S:
		_current += 1
		_t = 0.0
		if _current >= _order.size():
			stop()
			race_finished.emit()
			return
		racer_started.emit(_order[_current])
	var idx: int = _order[_current]
	var dur: float = run_seconds(idx)
	if _t > dur:
		if _mm.multimesh.visible_instance_count > 0:
			_mm.multimesh.visible_instance_count = 0
			racer_finished.emit(idx)
		return
	var f: float = _t / dur
	var s: float = lerpf(_from, _to, f)
	# Slalom : passe à l'intérieur de chaque porte (sinusoïde calée sur les portes de ZoneView).
	var phase: float = (s - (_from - 0.5 + 1.5)) / GATE_STEP
	var lane: float = float((race["racers"] as Array)[idx].get("lane", 0.0))
	var lat: float = -cos(phase * PI) * (GATE_LAT - 1.6) + lane
	var tr: Transform3D = _frame(s, lat)
	var ahead: Transform3D = _frame(minf(s + 0.3, _to), -cos((phase + 0.3 / GATE_STEP) * PI) * (GATE_LAT - 1.6) + lane)
	var dir: Vector3 = ahead.origin - tr.origin
	_mm.multimesh.visible_instance_count = 1
	_mm.multimesh.set_instance_transform(0, LifeKit.pose(tr.origin, dir, SCALE))
	_mm.multimesh.set_instance_color(0, Color.WHITE)
	var col: Color = Color.html(String((race["racers"] as Array)[idx].get("color", "c8323c")))
	_mm.multimesh.set_instance_custom_data(0, Color(col.r, col.g, col.b, 2.0 + fmod(_t * 2.0, 1.0)))


func _frame(s: float, lateral: float) -> Transform3D:
	var i: int = clampi(int(s), 0, _path.size() - 2)
	var t: float = s - float(i)
	var a: Vector3 = _path[i].lerp(_path[i + 1], t)
	var d: Vector3 = _path[mini(i + 1, _path.size() - 1)] - _path[maxi(i - 1, 0)]
	d.y = 0.0
	var fwd: Vector3 = d.normalized() if d.length() > 0.01 else Vector3.FORWARD
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var p: Vector3 = a + right * lateral
	p.y = LifeKit.ground(heightfield, p.x, p.z) + 0.05
	return Transform3D(Basis(right, Vector3.UP, -fwd), p)


## Arche d'arrivée gonflable (rouge alpin, bandeau crème) et quelques spectateurs de part et d'autre.
static func _arch_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var red: Color = Color(0.784, 0.196, 0.235)
	var cream: Color = Color(0.96, 0.93, 0.87)
	for sx: float in [-11.0, 11.0]:
		k.box(Vector3(sx, 3.2, 0), Vector3(0.9, 3.2, 0.9), red)
	k.box(Vector3(0, 6.9, 0), Vector3(11.9, 0.9, 0.9), red)
	k.box(Vector3(0, 6.9, -0.95), Vector3(7.0, 0.5, 0.06), cream)
	var jackets: Array[Color] = [Color(0.16, 0.36, 0.62), Color(0.86, 0.62, 0.16), Color(0.22, 0.48, 0.36),
		Color(0.48, 0.24, 0.52), Color(0.85, 0.3, 0.25)]
	for i: int in 14:
		var sx: float = (-1.0 if i % 2 == 0 else 1.0) * (13.5 + float(i % 3) * 1.1)
		var z: float = -4.0 - float(i / 2) * 2.2
		k.box(Vector3(sx, 0.55, z), Vector3(0.22, 0.55, 0.18), Color(0.2, 0.22, 0.28))
		k.box(Vector3(sx, 1.45, z), Vector3(0.3, 0.4, 0.22), jackets[i % jackets.size()])
		k.box(Vector3(sx, 2.0, z), Vector3(0.16, 0.16, 0.16), Color(0.95, 0.95, 0.93))
	return k.commit()
