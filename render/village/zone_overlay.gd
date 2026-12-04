class_name ZoneOverlay
extends Node3D
## Calque des quartiers (VillageZones) affiché en mode construction Village : aplats de couleur douce
## posés sur le sol (1 maillage transparent, 1 appel de dessin), liseré plus soutenu et nom du quartier
## (Label3D toujours face à la caméra). Le quartier conseillé pour le bâtiment choisi est mis en avant.
## Caché hors du mode construction : aucun coût en jeu.

const FILL_ALPHA: float = 0.20
const EDGE_ALPHA: float = 0.75

const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 focus = vec4(-1.0);
uniform float pulse = 0.0;
varying float zone_id;
varying float edge;

void vertex() {
	zone_id = UV.x;
	edge = UV.y;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	float a = COLOR.a;
	bool hot = abs(zone_id - focus.x) < 0.5;
	if (focus.x >= 0.0) {
		a *= hot ? (1.35 + 0.35 * pulse) : 0.45;
	}
	ALPHA = clamp(a, 0.0, 0.95);
}
"""

var _hf: Heightfield
var _mat: ShaderMaterial
var _labels: Dictionary = {}   ## zone → Label3D
var _time: float = 0.0


func build(hf: Heightfield) -> void:
	_hf = hf
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for zi: int in VillageZones.ALL.size():
		var z: String = VillageZones.ALL[zi]
		var r: Rect2 = VillageZones.rect_of(hf, z).grow(-1.0)
		var col: Color = VillageZones.zone_color(z)
		_fill(st, r, Color(col.r, col.g, col.b, FILL_ALPHA), float(zi))
		_frame(st, r, Color(col.r * 0.85, col.g * 0.85, col.b * 0.85, EDGE_ALPHA), float(zi))
		var lb: Label3D = Label3D.new()
		lb.text = VillageZones.zone_name(z).to_upper()
		lb.font_size = 72
		lb.pixel_size = 0.05
		lb.outline_size = 18
		lb.outline_modulate = Color(0.1, 0.1, 0.12, 0.55)
		lb.modulate = Color(1, 1, 1).lerp(col, 0.25)
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.fixed_size = false
		var c: Vector2 = r.get_center()
		lb.position = Vector3(c.x, VillageView.ground_height(hf, c.x, c.y) + 10.0, c.y)
		add_child(lb)
		_labels[z] = lb
	var mesh: ArrayMesh = st.commit()
	_mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = SHADER_CODE
	_mat.shader = sh
	_mat.render_priority = 1
	mesh.surface_set_material(0, _mat)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Zones"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	visible = false
	set_process(false)


## Met en avant le quartier conseillé ("" : tous à égalité).
func set_focus(zone: String) -> void:
	if _mat == null:
		return
	var i: int = VillageZones.ALL.find(zone)
	_mat.set_shader_parameter("focus", Vector4(float(i), 0, 0, 0))
	for z: Variant in _labels:
		(_labels[z] as Label3D).modulate.a = 1.0 if (i < 0 or str(z) == zone) else 0.45


func show_overlay(on: bool) -> void:
	visible = on
	set_process(on)


func _process(delta: float) -> void:
	_time += delta
	if _mat != null:
		_mat.set_shader_parameter("pulse", 0.5 + 0.5 * sin(_time * 3.0))


func _y(x: float, z: float) -> float:
	return VillageView.ground_height(_hf, x, z) + 0.45


func _fill(st: SurfaceTool, r: Rect2, col: Color, id: float) -> void:
	var nx: int = maxi(1, int(ceil(r.size.x / 24.0)))
	var nz: int = maxi(1, int(ceil(r.size.y / 24.0)))
	for iz: int in nz:
		for ix: int in nx:
			var x0: float = r.position.x + r.size.x * float(ix) / nx
			var x1: float = r.position.x + r.size.x * float(ix + 1) / nx
			var z0: float = r.position.y + r.size.y * float(iz) / nz
			var z1: float = r.position.y + r.size.y * float(iz + 1) / nz
			_quad(st, Vector3(x0, _y(x0, z0), z0), Vector3(x1, _y(x1, z0), z0), Vector3(x1, _y(x1, z1), z1), Vector3(x0, _y(x0, z1), z1), col, id, 0.0)


func _frame(st: SurfaceTool, r: Rect2, col: Color, id: float) -> void:
	var w: float = 1.6
	var c: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i: int in 4:
		var a: Vector2 = c[i]
		var b: Vector2 = c[(i + 1) % 4]
		var d: Vector2 = (b - a).normalized()
		var n: Vector2 = Vector2(-d.y, d.x) * w
		var len: float = a.distance_to(b)
		var steps: int = maxi(1, int(ceil(len / 24.0)))
		for j: int in steps:
			var p0: Vector2 = a + d * len * float(j) / steps
			var p1: Vector2 = a + d * len * float(j + 1) / steps
			_quad(st, Vector3(p0.x, _y(p0.x, p0.y) + 0.05, p0.y), Vector3(p1.x, _y(p1.x, p1.y) + 0.05, p1.y),
					Vector3(p1.x + n.x, _y(p1.x + n.x, p1.y + n.y) + 0.05, p1.y + n.y), Vector3(p0.x + n.x, _y(p0.x + n.x, p0.y + n.y) + 0.05, p0.y + n.y), col, id, 1.0)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, id: float, edge: float) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(id, edge))
		st.add_vertex(p)
