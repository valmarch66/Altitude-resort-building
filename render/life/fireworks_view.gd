class_name FireworksView
extends Node3D
## Feu d'artifice léger au-dessus du village (étape 11, lot R) les soirs d'événement : à la tombée du
## jour d'un événement, puis pendant le bilan du soir. Fusées (traînée montante) et gerbes sphériques
## en CPUParticles3D (compatibles avec le renderer Compatibility), quads additifs à dégradé radial.
## Pool fixe de SLOTS fusées : au plus 2 × SLOTS appels de dessin (12), seulement pendant le spectacle.
## Rendu seul : lit l'horloge et les événements, n'écrit jamais la simulation ; rythme en temps réel
## (le spectacle continue quand le jeu est en pause derrière le bilan).

const SLOTS: int = 6
const RISE_TIME: float = 1.1
const PALETTE: Array[Color] = [Color(1.0, 0.82, 0.45), Color(1.0, 0.36, 0.32), Color(0.55, 0.78, 1.0),
	Color(0.85, 0.95, 1.0), Color(1.0, 0.6, 0.85), Color(0.6, 1.0, 0.7)]

var sim: ResortSim
var force: bool = false                 ## captures et tests : spectacle permanent
var _bursts: Array[CPUParticles3D] = []
var _trails: Array[CPUParticles3D] = []
var _rockets: Array[Dictionary] = []    ## t (s depuis le départ, < 0 : libre), from, to
var _next: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _mat: StandardMaterial3D


func setup(p_sim: ResortSim) -> void:
	sim = p_sim
	_rng.seed = 2026
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mat.vertex_color_use_as_albedo = true
	_mat.albedo_texture = LifeKit.halo_texture()
	_mat.disable_receive_shadows = true
	for i: int in SLOTS:
		_bursts.append(_make_burst())
		_trails.append(_make_trail())
		_rockets.append({"t": -1.0, "from": Vector3.ZERO, "to": Vector3.ZERO})


## Vrai le soir d'un événement : fin d'après-midi du jour J, puis le début de la nuit (bilan).
static func show_time(minutes: float, night: bool, event_today: bool, event_just_ended: bool) -> bool:
	if night:
		return event_just_ended and minutes >= float(GameClock.DAY_END) and minutes < 22.0 * 60.0
	return event_today and minutes >= 16.5 * 60.0


func is_showing() -> bool:
	if sim == null:
		return false
	if force:
		return true
	var c: GameClock = sim.clock
	var ended: bool = int(sim.events.last_result.get("day", -99)) >= c.day - 1
	return show_time(c.minutes, c.is_night(), sim.events.active != ResortEvents.NONE, ended)


func _process(delta: float) -> void:
	if sim == null:
		return
	var on: bool = is_showing()
	if on:
		_next -= delta
		if _next <= 0.0:
			_next = _rng.randf_range(0.35, 0.9)
			_launch()
	for i: int in SLOTS:
		var r: Dictionary = _rockets[i]
		var t: float = float(r["t"])
		if t < 0.0:
			continue
		t += delta
		r["t"] = t
		var tr: CPUParticles3D = _trails[i]
		if t < RISE_TIME:
			var k: float = 1.0 - pow(1.0 - t / RISE_TIME, 2.0)
			tr.global_position = (r["from"] as Vector3).lerp(r["to"], k)
		elif tr.emitting:
			tr.emitting = false
			var b: CPUParticles3D = _bursts[i]
			b.global_position = r["to"]
			b.color = PALETTE[_rng.randi_range(0, PALETTE.size() - 1)]
			b.restart()
		if t > RISE_TIME + 3.4:
			r["t"] = -1.0


func _launch() -> void:
	for i: int in SLOTS:
		var r: Dictionary = _rockets[i]
		if float(r["t"]) >= 0.0:
			continue
		var base: Vector3 = sim.village_point()
		var hf: Heightfield = sim.ski_area.heightfield
		var from: Vector3 = base + Vector3(_rng.randf_range(-30.0, 30.0), 0.0, _rng.randf_range(-20.0, 20.0))
		from.y = hf.height_at(from.x, from.z) + 2.0
		var to: Vector3 = from + Vector3(_rng.randf_range(-25.0, 25.0), _rng.randf_range(130.0, 190.0), _rng.randf_range(-15.0, 15.0))
		r["t"] = 0.0
		r["from"] = from
		r["to"] = to
		var tr: CPUParticles3D = _trails[i]
		tr.global_position = from
		tr.emitting = true
		return


func _make_burst() -> CPUParticles3D:
	var p: CPUParticles3D = _particles(140, 3.0)
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 34.0
	p.initial_velocity_max = 46.0
	p.gravity = Vector3(0.0, -5.0, 0.0)
	p.damping_min = 1.5
	p.damping_max = 2.5
	p.scale_amount_min = 6.0
	p.scale_amount_max = 9.0
	var g: Gradient = Gradient.new()
	g.set_color(0, Color(2.2, 2.2, 2.2, 1.0))
	g.set_color(1, Color(0.5, 0.3, 0.2, 0.0))
	g.add_point(0.6, Color(1.0, 1.0, 1.0, 0.75))
	p.color_ramp = g
	return p


func _make_trail() -> CPUParticles3D:
	var p: CPUParticles3D = _particles(24, 0.6)
	p.emitting = false
	p.direction = Vector3.DOWN
	p.spread = 12.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 3.0
	p.scale_amount_max = 4.5
	p.color = Color(1.0, 0.85, 0.55)
	var g: Gradient = Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 0.6, 0.3, 0))
	p.color_ramp = g
	return p


func _particles(amount: int, life: float) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2(2.5, 2.5)
	p.mesh = q
	p.material_override = _mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-300.0, -300.0, -300.0), Vector3(600.0, 600.0, 600.0))
	add_child(p)
	return p
