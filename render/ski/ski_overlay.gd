class_name SkiOverlay
extends Node3D
## Lisibilité du domaine (lecture seule de la simulation) :
## - lignes de remontée d'épaisseur constante à l'écran (≈ 3 px), visibles à tout zoom : elles prennent le
##   relais du vrai câble dès qu'on s'éloigne (fondu entre 140 et 380 m de la caméra) ;
## - étiquettes de nom : « TS 2 · 2 310 m » sur la gare du haut (poteau numéroté), « TS 2 » à la gare du bas,
##   nom de piste avec sa forme (● ■ ▲ ◆) à chaque départ ; taille constante à l'écran ;
## - mise en avant d'une chaîne (set_focus) : la chaîne en rouge alpin et en clair, le reste estompé.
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


func _process(_delta: float) -> void:
	if _dirty:
		rebuild()


## Reconstruit lignes et étiquettes (appelé automatiquement quand le domaine ou la mise en avant change).
func rebuild() -> void:
	_dirty = false
	if area == null:
		return
	_build_lines()
	_build_labels()


## Nom court d'une remontée : « TS 2 » (télésiège), « TK 1 » (téléski).
static func short_name(l: Lift) -> String:
	var num: String = ""
	var parts: PackedStringArray = l.name.split(" ")
	if parts.size() > 1 and parts[parts.size() - 1].is_valid_int():
		num = " " + parts[parts.size() - 1]
	return ("TS" if l.kind == Lift.Kind.CHAIR else "TK") + num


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
	for l: Lift in area.lifts:
		var st: int = _state("lift", l.id)
		var a: float = 1.0 if st >= 0 else 0.3
		var col: Color = FOCUS_COL.darkened(0.15) if st > 0 else Color(0.12, 0.13, 0.17)
		_label(top_label(l), l.top + Vector3.UP * 13.0, col, 30, a)
		_label(short_name(l), l.bottom + Vector3.UP * 10.0, col, 24, a)
	for p: Piste in area.pistes:
		var st: int = _state("piste", p.id)
		var d: int = clampi(p.difficulty, 0, 3)
		var col: Color = PisteView.DIFFICULTY_COLORS[d]
		if d == Piste.Difficulty.BLACK:
			col = Color(0.08, 0.08, 0.1)
		# Étiquette un peu sous le départ (~120 m) : les départs voisins d'une même gare ne se chevauchent pas.
		var at: Vector3 = p.path[mini(12, p.path.size() / 3)] if p.path.size() > 2 else p.start()
		var lb: Label3D = _label("%s %s" % [SHAPES[d], p.name], at + Vector3.UP * 5.0, col.darkened(0.1), 22, 1.0 if st >= 0 else 0.3)
		lb.set_meta("focus", st)
		_piste_labels.append(lb)
	_update_label_visibility()


func _update_label_visibility() -> void:
	for lb: Label3D in _piste_labels:
		if not is_instance_valid(lb):
			continue
		var st: int = int(lb.get_meta("focus", 0))
		lb.visible = st > 0 or (st == 0 and camera_distance < PISTE_LABEL_DIST)
