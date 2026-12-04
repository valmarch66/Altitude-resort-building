class_name SkiOverlay
extends Node3D
## Lisibilité du domaine (lecture seule de la simulation) :
## - lignes de remontée d'épaisseur constante à l'écran (≈ 3 px), visibles à tout zoom : elles prennent le
##   relais du vrai câble dès qu'on s'éloigne (fondu entre 140 et 380 m de la caméra) ;
## - étiquettes de nom : « TS 2 · 2 310 m » sur la gare du haut (poteau numéroté), « TS 2 » à la gare du bas,
##   nom de piste avec sa forme (● ■ ▲ ◆) à chaque départ ; taille constante à l'écran ;
## - mise en avant d'une chaîne (set_focus) : la chaîne en rouge alpin et en clair, le reste estompé.
## - étiquettes sans chevauchement à l'écran : test de rectangles, priorité aux remontées (gares du haut,
##   puis du bas), puis aux pistes ; une étiquette gênée glisse au-dessus ou au-dessous, sinon se masque.
## Un seul maillage pour toutes les lignes (1 appel de dessin) ; reconstruit seulement quand le domaine change.

const LINE_PX: float = 3.0
const LINE_FOCUS_PX: float = 5.0
const LINE_COL: Color = Color(0.16, 0.17, 0.21)
const FOCUS_COL: Color = Color(0.784, 0.196, 0.235)     ## rouge alpin #C8323C
const PISTE_LABEL_DIST: float = 950.0                    ## au-delà, noms de pistes masqués (sauf chaîne en avant)
const SHAPES: Array[String] = ["●", "■", "▲", "◆"]

const LINE_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, fog_disabled;

uniform float near_fade = 140.0;
uniform float far_fade = 380.0;
varying float v_fade;

void vertex() {
	vec4 a = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 dir = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float depth = max(-a.z, 0.5);
	// Largeur en pixels (UV.y) convertie en mètres à cette profondeur.
	float px_m = depth * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	vec3 side = normalize(cross(dir, normalize(a.xyz)));
	a.xyz += side * UV.x * UV.y * 0.5 * px_m;
	a.xyz -= normalize(a.xyz) * min(2.0, depth * 0.004);   // devant le câble et la neige
	v_fade = mix(smoothstep(near_fade, far_fade, length(a.xyz)), 1.0, UV2.x);
	VERTEX = a.xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * v_fade;
}
"""

var area: SkiArea
var heightfield: Heightfield
## Altitude affichée (m) d'un point du monde : Callable(Vector3) -> int. Invalide = noms seuls.
## Branché par le propriétaire des altitudes (lot « domaine ») quand il existe.
var altitude_of: Callable = Callable()
## Étape 6 : (piste_id) -> bool, vrai si la piste est fermée faute de neige (étiquette grisée).
var closed_of: Callable = Callable()
## Distance de la caméra (m), relayée par la scène : masque les noms de pistes de loin.
var camera_distance: float = 500.0:
	set(v):
		camera_distance = v
		_update_label_visibility()

var _lines: MeshInstance3D
var _labels: Node3D
var _focus: Dictionary = {}          ## {} ou {"lifts": Array[int], "pistes": Array[int]}
var _dirty: bool = true
var _piste_labels: Array[Label3D] = []
var _lift_labels: Array[Label3D] = []   ## gares du haut d'abord, puis du bas (ordre de priorité)
var _declutter_key: Transform3D = Transform3D()
var _declutter_wait: float = 0.0
static var _shader: Shader = null


func _init() -> void:
	name = "SkiOverlay"
	_lines = MeshInstance3D.new()
	_lines.name = "LiftLines"
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lines.extra_cull_margin = 4000.0
	if _shader == null:
		_shader = Shader.new()
		_shader.code = LINE_SHADER
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _shader
	mat.render_priority = 2
	_lines.material_override = mat
	add_child(_lines)
	_labels = Node3D.new()
	_labels.name = "Labels"
	add_child(_labels)


func setup(p_area: SkiArea, hf: Heightfield) -> void:
	area = p_area
	heightfield = hf
	for sig: Signal in [area.piste_added, area.piste_removed, area.lift_added, area.lift_removed]:
		sig.connect(func(_x: Variant) -> void: _dirty = true)
	_dirty = true


## Chaîne mise en avant ({} = aucune) : voir SkiArea.chain_of.
func set_focus(chain: Dictionary) -> void:
	_focus = chain
	_dirty = true


func focus() -> Dictionary:
	return _focus


func _process(delta: float) -> void:
	if _dirty:
		rebuild()
	_declutter_wait -= delta
	if _declutter_wait <= 0.0:
		var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null and not cam.global_transform.is_equal_approx(_declutter_key):
			_declutter_key = cam.global_transform
			declutter(cam)
		_declutter_wait = 0.1


## Reconstruit lignes et étiquettes (appelé automatiquement quand le domaine ou la mise en avant change).
func rebuild() -> void:
	_dirty = false
	if area == null:
		return
	_build_lines()
	_build_labels()


const SHORT: Dictionary = {Lift.Kind.TBAR: "TK", Lift.Kind.CHAIR: "TS", Lift.Kind.CARPET: "TD",
	Lift.Kind.GONDOLA: "TC", Lift.Kind.CABLE_CAR: "TPH"}


## Nom court d'une remontée : « TS 2 » (télésiège), « TK 1 » (téléski).
static func short_name(l: Lift) -> String:
	var num: String = ""
	var parts: PackedStringArray = l.name.split(" ")
	if parts.size() > 1 and parts[parts.size() - 1].is_valid_int():
		num = " " + parts[parts.size() - 1]
	return String(SHORT.get(l.kind, "TK")) + num


## Texte de la gare du haut : « TS 2 · 2 310 m » si une altitude est fournie, sinon « TS 2 ».
func top_label(l: Lift) -> String:
	var t: String = short_name(l)
	if altitude_of.is_valid():
		var alt: Variant = altitude_of.call(l.top)
		if alt is int or alt is float:
			t += " · %s m" % Hud.format_thousands(int(alt))
	return t


func _state(kind: String, id: int) -> int:
	if _focus.is_empty():
		return 0
	return 1 if (_focus.get(kind + "s", []) as Array).has(id) else -1


func _build_lines() -> void:
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	for l: Lift in area.lifts:
		var st: int = _state("lift", l.id)
		var col: Color = FOCUS_COL if st > 0 else LINE_COL
		col.a = 0.92 if st >= 0 else 0.22
		var px: float = LINE_FOCUS_PX if st > 0 else LINE_PX
		var keep: float = 1.0 if st > 0 else 0.0   # ligne en avant : visible même de près
		var pts: PackedVector3Array = l.cable
		for i: int in range(1, pts.size()):
			var a: Vector3 = pts[i - 1]
			var b: Vector3 = pts[i]
			var d: Vector3 = (b - a).normalized()
			var base: int = verts.size()
			for p: Vector3 in [a, a, b, b]:
				verts.append(p)
				norms.append(d)
				cols.append(col)
				uv2s.append(Vector2(keep, 0.0))
			uvs.append_array([Vector2(-1.0, px), Vector2(1.0, px), Vector2(-1.0, px), Vector2(1.0, px)])
			idx.append_array([base, base + 1, base + 2, base + 1, base + 3, base + 2])
	if verts.is_empty():
		_lines.mesh = null
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_lines.mesh = m


func _label(text: String, pos: Vector3, col: Color, size: int, alpha: float) -> Label3D:
	var lb: Label3D = Label3D.new()
	lb.text = text
	lb.position = pos
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.fixed_size = true
	lb.no_depth_test = true
	lb.pixel_size = 0.0011
	lb.font_size = size
	lb.outline_size = maxi(6, size / 4)
	lb.outline_modulate = Color(1.0, 1.0, 1.0, 0.9 * alpha)
	lb.modulate = Color(col, alpha)
	lb.render_priority = 3
	lb.outline_render_priority = 2
	lb.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_labels.add_child(lb)
	return lb


func _build_labels() -> void:
	for c: Node in _labels.get_children():
		c.queue_free()
	_piste_labels.clear()
	_lift_labels.clear()
	var bottoms: Array[Label3D] = []
	for l: Lift in area.lifts:
		var st: int = _state("lift", l.id)
		var a: float = 1.0 if st >= 0 else 0.3
		var col: Color = FOCUS_COL.darkened(0.15) if st > 0 else Color(0.12, 0.13, 0.17)
		var top: Label3D = _label(top_label(l), l.top + Vector3.UP * 13.0, col, 30, a)
		top.set_meta("focus", st)
		_lift_labels.append(top)
		var bot: Label3D = _label(short_name(l), l.bottom + Vector3.UP * 10.0, col, 24, a)
		bot.set_meta("focus", st)
		bottoms.append(bot)
	_lift_labels.append_array(bottoms)
	_declutter_key = Transform3D()   # nouvelles étiquettes : nouveau tri au prochain passage
	_declutter_wait = 0.0
	for p: Piste in area.pistes:
		var st: int = _state("piste", p.id)
		var d: int = clampi(p.difficulty, 0, 3)
		var col: Color = PisteView.DIFFICULTY_COLORS[d]
		if d == Piste.Difficulty.BLACK:
			col = Color(0.08, 0.08, 0.1)
		# Étiquette un peu sous le départ (~120 m) : les départs voisins d'une même gare ne se chevauchent pas.
		var at: Vector3 = p.path[mini(12, p.path.size() / 3)] if p.path.size() > 2 else p.start()
		# Étape 6 : piste fermée faute de neige, étiquette grisée « fermée ».
		var shut: bool = closed_of.is_valid() and bool(closed_of.call(p.id))
		var txt: String = "%s %s" % [SHAPES[d], p.name] + (" · fermée" if shut else "")
		var lb: Label3D = _label(txt, at + Vector3.UP * 5.0, Color(0.45, 0.47, 0.5) if shut else col.darkened(0.1), 22, 1.0 if st >= 0 else 0.3)
		lb.set_meta("focus", st)
		_piste_labels.append(lb)
	_update_label_visibility()


func _update_label_visibility() -> void:
	for lb: Label3D in _piste_labels:
		if not is_instance_valid(lb):
			continue
		var st: int = int(lb.get_meta("focus", 0))
		lb.visible = st > 0 or (st == 0 and camera_distance < PISTE_LABEL_DIST)
	_declutter_key = Transform3D()


## Rectangle écran (px) d'une étiquette à taille fixe, ancrée en bas au centre ; Rect2() si hors champ.
static func label_rect(lb: Label3D, cam: Camera3D) -> Rect2:
	var pos: Vector3 = lb.global_position
	if cam.is_position_behind(pos):
		return Rect2()
	var k: float = px_per_text_px(cam, lb.pixel_size)
	var font: Font = lb.font if lb.font != null else ThemeDB.fallback_font
	var sz: Vector2 = font.get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, lb.font_size) \
			+ Vector2.ONE * float(lb.outline_size)
	sz *= k
	var p: Vector2 = cam.unproject_position(pos) + Vector2(lb.offset.x, -lb.offset.y) * k
	return Rect2(p - Vector2(sz.x * 0.5, sz.y), sz)


## Pixels écran par pixel de texte d'une Label3D fixed_size (pixel_size m à 1 m de la caméra). Le champ
## de la caméra porte sur la largeur ou la hauteur selon keep_aspect.
static func px_per_text_px(cam: Camera3D, pixel_size: float) -> float:
	var vs: Vector2 = cam.get_viewport().get_visible_rect().size
	var span: float = vs.x if cam.keep_aspect == Camera3D.KEEP_WIDTH else vs.y
	return pixel_size * span * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)


## Évite les chevauchements à l'écran : les remontées d'abord (gares du haut toujours affichées),
## puis chaque nom de piste visible essaie sa place, puis juste au-dessus, puis juste au-dessous,
## sinon il se masque jusqu'au prochain mouvement de caméra.
func declutter(cam: Camera3D) -> void:
	var placed: Array[Rect2] = []
	var k: float = px_per_text_px(cam, 0.0011)
	var n_top: int = area.lifts.size() if area != null else 0
	var all: Array[Label3D] = []
	all.append_array(_lift_labels)
	all.append_array(_piste_labels)
	for i: int in all.size():
		var lb: Label3D = all[i]
		if not is_instance_valid(lb):
			continue
		var is_piste: bool = i >= _lift_labels.size()
		if is_piste:
			_update_one(lb)
		else:
			lb.visible = true
		lb.offset = Vector2.ZERO
		if not lb.visible:
			continue
		var r: Rect2 = label_rect(lb, cam)
		if r.size == Vector2.ZERO:
			continue
		var step: float = (r.size.y + 2.0) / maxf(k, 1e-6)   # hauteur d'étiquette en px de texte
		var ok: bool = false
		for dy: float in [0.0, step, -step]:
			lb.offset = Vector2(0.0, dy)
			var rr: Rect2 = r
			rr.position.y -= dy * k
			if not _hits(rr.grow(-1.0), placed):
				placed.append(rr)
				ok = true
				break
		if not ok:
			lb.offset = Vector2.ZERO
			if i < n_top and (lb.get_meta("focus", 0) as int) >= 0:
				placed.append(r)        # gare du haut : toujours lisible
			else:
				lb.visible = false


func _update_one(lb: Label3D) -> void:
	var st: int = int(lb.get_meta("focus", 0))
	lb.visible = st > 0 or (st == 0 and camera_distance < PISTE_LABEL_DIST)


static func _hits(r: Rect2, rects: Array[Rect2]) -> bool:
	for o: Rect2 in rects:
		if r.intersects(o):
			return true
	return false
