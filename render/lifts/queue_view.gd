class_name QueueView
extends Node3D
## Files d'attente des gares (étape 11, lot Q), lues dans ResortSim. Lecture seule de la simulation.
## - Chicane de barrières en bois (piquets et deux lisses) le long du serpentin de ResortSim.queue_slot :
##   un seul MultiMesh pour toutes les gares (1 appel de dessin, ~40 triangles par travée).
##   Les skieurs qui patientent sont ceux de SkierView (MultiMesh, état QUEUE), déjà placés dans la chicane.
## - Pastille d'attente au-dessus de chaque gare aval (« 6 min », « Lent », « Arrêt », « Fermé ») :
##   dessinée en 2D sur une couche commune (quelques appels), taille fixe à l'écran, couleur toujours doublée
##   d'un mot (bible graphique). Masquée sans attente ni vent, et de très loin.

const MAX_LANES: int = 4                  ## couloirs dessinés au plus par gare
const POST_COL: Color = Color(0.45, 0.31, 0.19)   ## bois
const RAIL_COL: Color = Color(0.66, 0.48, 0.30)   ## lisses en bois clair (lisibles sur la neige)
const STRAP_COL: Color = Color(0.784, 0.196, 0.235)   ## sangle rouge alpin (petite touche)
const BADGE_MAX_DIST: float = 1300.0
const BADGE_MIN_WAIT: float = 1.0

var sim: ResortSim
var camera: Camera3D
var _mm: MultiMeshInstance3D
var _layer: CanvasLayer
var _badges: Control
var _key: String = ""
var _timer: float = 0.0
var _font: Font


func setup(p_sim: ResortSim) -> void:
	sim = p_sim
	_mm = MultiMeshInstance3D.new()
	_mm.name = "QueueBarriers"
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = barrier_mesh()
	_mm.multimesh = mm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	_mm.material_override = mat
	add_child(_mm)
	_layer = CanvasLayer.new()
	_layer.layer = 6
	add_child(_layer)
	_badges = Control.new()
	_badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badges.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_badges.draw.connect(_draw_badges)
	_layer.add_child(_badges)
	_font = AltitudeTheme.base_font()
	rebuild()


## Travée de barrière de QUEUE_SPACING m le long de l'axe x local : deux piquets, deux lisses, une sangle.
static func barrier_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: float = ResortSim.QUEUE_SPACING * 0.5
	for x: float in [-half, half]:
		_box(st, Vector3(x, 0.5, 0.0), Vector3(0.12, 1.05, 0.12), POST_COL)
	_box(st, Vector3(0.0, 0.92, 0.0), Vector3(ResortSim.QUEUE_SPACING, 0.09, 0.07), RAIL_COL)
	_box(st, Vector3(0.0, 0.55, 0.0), Vector3(ResortSim.QUEUE_SPACING, 0.05, 0.04), RAIL_COL)
	_box(st, Vector3(0.0, 0.74, 0.0), Vector3(0.7, 0.22, 0.04), STRAP_COL)
	st.generate_normals()
	return st.commit()


static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h: Vector3 = s * 0.5
	var faces: Array = [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	]
	st.set_color(col)
	for f: Array in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var o: Vector3 = c + n * h
		var du: Vector3 = u * h
		var dv: Vector3 = v * h
		var a: Vector3 = o - du - dv
		var b: Vector3 = o + du - dv
		var cc: Vector3 = o + du + dv
		var d: Vector3 = o - du + dv
		for p: Vector3 in [a, cc, b, a, d, cc]:
			st.add_vertex(p)


func _process(delta: float) -> void:
	if sim == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.5
		rebuild()
	_badges.queue_redraw()


## Couloirs à dessiner pour une file de `slots` skieurs simulés (au moins un : la chicane reste en place).
static func lanes_for(slots: int) -> int:
	var rows: int = (slots + 1) / 2
	return clampi((rows + ResortSim.QUEUE_ROW_LEN - 1) / ResortSim.QUEUE_ROW_LEN, 1, MAX_LANES)


## Travées (Transform3D) de la chicane d'une gare : lignes de barrières entre couloirs, avec un passage
## alterné (loin puis près de la ligne), comme le serpentin de ResortSim.queue_slot.
func barrier_transforms(l: Lift, lanes: int) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var hf: Heightfield = sim.ski_area.heightfield
	var d: Vector2 = Vector2(l.top.x - l.bottom.x, l.top.z - l.bottom.z).normalized()
	var side: Vector2 = Vector2(-d.y, d.x)
	var lane_w: Dictionary = {Lift.Kind.CHAIR: 3.0, Lift.Kind.CARPET: 1.2, Lift.Kind.GONDOLA: 5.6, Lift.Kind.CABLE_CAR: 7.4}
	var base_side: float = float(lane_w.get(l.kind, 2.0)) + ResortSim.QUEUE_SIDE
	var sp: float = ResortSim.QUEUE_SPACING
	var n: int = ResortSim.QUEUE_ROW_LEN
	var basis: Basis = Basis(Vector3(side.x, 0.0, side.y), Vector3.UP, Vector3(side.x, 0.0, side.y).cross(Vector3.UP))
	for line: int in lanes + 1:
		var along: float = ResortSim.QUEUE_START + (float(line) - 0.5) * ResortSim.QUEUE_LANE_GAP
		for k: int in n:
			# Passage entre le couloir line-1 et le couloir line : au bout éloigné (pair) ou proche (impair).
			if line > 0 and line < lanes:
				var gap_k: int = n - 1 if (line - 1) % 2 == 0 else 0
				if k == gap_k:
					continue
			var xz: Vector2 = Vector2(l.bottom.x, l.bottom.z) + side * (base_side + float(k) * sp) + d * along
			out.append(Transform3D(basis, Vector3(xz.x, hf.height_at(xz.x, xz.y), xz.y)))
	return out


## Reconstruit la chicane si le nombre de couloirs d'une gare a changé.
func rebuild() -> void:
	if sim == null or sim.ski_area == null:
		return
	var parts: PackedStringArray = PackedStringArray()
	for l: Lift in sim.ski_area.lifts:
		parts.append("%d:%d:%.0f:%.0f" % [l.id, lanes_for((sim.queues.get(l.id, []) as Array).size()), l.bottom.x, l.bottom.z])
	var key: String = ",".join(parts)
	if key == _key:
		return
	_key = key
	var xs: Array[Transform3D] = []
	for l: Lift in sim.ski_area.lifts:
		xs.append_array(barrier_transforms(l, lanes_for((sim.queues.get(l.id, []) as Array).size())))
	var mm: MultiMesh = _mm.multimesh
	mm.instance_count = xs.size()
	for i: int in xs.size():
		mm.set_instance_transform(i, xs[i])


func instance_count() -> int:
	return _mm.multimesh.instance_count if _mm != null else 0


## Texte et alerte de la pastille d'une gare : {"text": String, "alert": bool} ou {} (rien à montrer).
func badge_for(l: Lift) -> Dictionary:
	var st: int = sim.ops.status(l, sim.clock.minutes)
	if not sim.clock.is_open():
		return {}
	match st:
		LiftOps.Status.CLOSED:
			return {"text": "Fermé · vent", "alert": true}
		LiftOps.Status.STOPPED:
			return {"text": "Arrêt · vent", "alert": true}
	var w: float = sim.queue_wait_minutes(l.id)
	var slow: String = " · lent" if st == LiftOps.Status.SLOWED else ""
	if w < BADGE_MIN_WAIT and slow == "":
		return {}
	return {"text": "%d min%s" % [int(round(w)), slow], "alert": w > ResortSim.WAIT_LIMIT_MIN}


func _draw_badges() -> void:
	var cam: Camera3D = camera if camera != null else get_viewport().get_camera_3d()
	if cam == null or sim == null or sim.ski_area == null:
		return
	var u: float = AltitudeTheme.units_per_pt(get_viewport())
	var fs: int = int(round(14.0 * u))
	for l: Lift in sim.ski_area.lifts:
		var b: Dictionary = badge_for(l)
		if b.is_empty():
			continue
		var at: Vector3 = l.bottom + Vector3(0.0, float(l.spec()["station_h"]) + 7.0, 0.0)
		if cam.is_position_behind(at) or cam.global_position.distance_to(at) > BADGE_MAX_DIST:
			continue
		var p: Vector2 = cam.unproject_position(at) - Vector2(0.0, 26.0 * u)   # au-dessus du nom de la gare
		var text: String = String(b["text"])
		var ts: Vector2 = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var pad: Vector2 = Vector2(9.0, 4.0) * u
		var r: Rect2 = Rect2(p - Vector2(ts.x * 0.5 + pad.x, ts.y + pad.y * 2.0), Vector2(ts.x + pad.x * 2.0, ts.y + pad.y * 2.0))
		var alert: bool = bool(b["alert"])
		var sb: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.ALPINE_RED if alert else AltitudeTheme.CREAM,
				AltitudeTheme.BRASS, maxi(1, int(round(1.5 * u))), int(round(r.size.y * 0.5)))
		_badges.draw_style_box(sb, r)
		_badges.draw_string(_font, Vector2(r.position.x + pad.x, r.position.y + pad.y + ts.y * 0.78), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, AltitudeTheme.CREAM if alert else AltitudeTheme.INK)
		_badges.draw_line(p, p + Vector2(0.0, 14.0 * u), AltitudeTheme.BRASS, maxf(1.0, 1.5 * u))
