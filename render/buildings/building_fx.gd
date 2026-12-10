class_name BuildingFx
extends Node3D
## Animations légères d'un bâtiment du village, décrites par BuildingModels (info["fx"]) :
## - "skaters" / "sledgers" : petits personnages qui suivent un chemin (boucle ou aller simple) ;
##   tous ceux d'un bâtiment tiennent dans un MultiMesh (1 appel de dessin, sans ombre) ;
## - "steam" : vapeur d'un bassin chauffé (CPUParticles3D, quelques quads, 1 appel de dessin).
## Repère local du bâtiment (enfant du maillage, suit donc les animations de construction).
## Coût : quelques transformations par image, aucun calcul si le nœud est caché.

const FIGURE_SCALE: float = 1.4   ## bible : personnages affichés à ×1,4

const FIG_SHADER: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley, shadows_disabled;
varying vec3 jacket;
varying float kind;

void vertex() {
	jacket = INSTANCE_CUSTOM.rgb;
	kind = UV.y;
}

void fragment() {
	ALBEDO = (kind > 0.5 && kind < 1.5) ? jacket : COLOR.rgb;
	ROUGHNESS = 0.85;
}
"""

var _movers: Array[Dictionary] = []   ## {mmi, path, cum, loop, count, speed, sway, sled}
var _time: float = 0.0

static var _fig_mesh: ArrayMesh = null
static var _sled_mesh: ArrayMesh = null
static var _fig_mat: ShaderMaterial = null
static var _steam_mat: StandardMaterial3D = null
static var _steam_mesh: QuadMesh = null


## Crée les animations ; `seed_value` décale les phases (deux bâtiments voisins ne sont pas synchrones).
func setup(fx: Array, seed_value: int) -> void:
	_time = float(seed_value % 97) * 0.37
	for item: Variant in fx:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		match str(d.get("type", "")):
			"skaters", "sledgers":
				_add_movers(d, str(d["type"]) == "sledgers")
			"steam":
				_add_steam(d)
	set_process(not _movers.is_empty())
	if not _movers.is_empty():
		_update_movers()


func mover_count() -> int:
	var n: int = 0
	for m: Dictionary in _movers:
		n += int(m["count"])
	return n


func steam_count() -> int:
	var n: int = 0
	for c: Node in get_children():
		if c is CPUParticles3D:
			n += 1
	return n


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_update_movers()


func _add_movers(d: Dictionary, sled: bool) -> void:
	var path: PackedVector3Array = d.get("path", PackedVector3Array())
	var count: int = int(d.get("count", 0))
	if path.size() < 2 or count <= 0:
		return
	var loop: bool = bool(d.get("loop", true))
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	var n: int = path.size() + (1 if loop else 0)
	for i: int in range(1, n):
		cum.append(cum[i - 1] + path[i - 1].distance_to(path[i % path.size()]))
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_far_cull(mmi, MOVERS_RANGE)   # lot V : figurines invisibles de loin (quelques pixels), un appel de dessin de moins
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _sled() if sled else _figure()
	mm.instance_count = count
	for i: int in count:
		mm.set_instance_custom_data(i, BuildingKit.JACKETS[(i * 3 + int(_time * 10.0)) % BuildingKit.JACKETS.size()])
	mmi.multimesh = mm
	mmi.material_override = _figure_mat()
	add_child(mmi)
	_movers.append({"mm": mm, "path": path, "cum": cum, "loop": loop, "count": count,
			"speed": float(d.get("speed", 2.0)), "sway": float(d.get("sway", 0.0)), "sled": sled})


func _update_movers() -> void:
	for m: Dictionary in _movers:
		var mm: MultiMesh = m["mm"]
		var path: PackedVector3Array = m["path"]
		var cum: PackedFloat32Array = m["cum"]
		var total: float = cum[cum.size() - 1]
		var count: int = m["count"]
		var speed: float = m["speed"]
		var sway: float = m["sway"]
		for i: int in count:
			var s: float = fposmod(_time * speed + total * float(i) / count + float(i) * 0.37, total)
			var seg: int = cum.bsearch(s, true) - 1
			seg = clampi(seg, 0, cum.size() - 2)
			var a: Vector3 = path[seg]
			var b: Vector3 = path[(seg + 1) % path.size()]
			var t: float = (s - cum[seg]) / maxf(cum[seg + 1] - cum[seg], 0.001)
			var p: Vector3 = a.lerp(b, t)
			var dir: Vector3 = (b - a) * signf(speed)
			var flat: Vector3 = Vector3(dir.x, 0.0, dir.z)
			if flat.length_squared() < 1e-6:
				flat = Vector3.FORWARD
			var yaw: float = atan2(flat.x, flat.z)
			var basis: Basis = Basis(Vector3.UP, yaw)
			if sway > 0.0:
				var ph: float = _time * 3.2 + float(i) * 1.7
				basis = basis * Basis(Vector3.FORWARD, sin(ph) * 0.18 * sway)
				p += basis.x * sin(ph) * 0.25 * sway
			if bool(m["sled"]):
				var pitch: float = atan2(-(b.y - a.y), Vector2(b.x - a.x, b.z - a.z).length())
				basis = basis * Basis(Vector3.RIGHT, pitch)
			mm.set_instance_transform(i, Transform3D(basis.scaled(Vector3.ONE * FIGURE_SCALE), p))


## Lot V : LOD par distance (géré par le moteur, sans script par image) avec un fondu court.
const MOVERS_RANGE: float = 380.0
const STEAM_RANGE: float = 520.0


static func _far_cull(g: GeometryInstance3D, end: float) -> void:
	g.visibility_range_end = end
	g.visibility_range_end_margin = 40.0
	g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


func _add_steam(d: Dictionary) -> void:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.amount = int(d.get("amount", 12))
	p.lifetime = 3.2
	p.preprocess = 3.2
	p.local_coords = false
	p.mesh = _steam_quad()
	p.material_override = _steam_material()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = d.get("at", Vector3.ZERO)
	_far_cull(p, STEAM_RANGE)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = d.get("extent", Vector3.ONE)
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0.15, 0.25, 0.0)
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.1
	var sz: float = float(d.get("size", 1.5))
	p.scale_amount_min = sz * 0.7
	p.scale_amount_max = sz
	var curve: Curve = Curve.new()
	curve.add_point(Vector2(0.0, 0.5))
	curve.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = curve
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.0))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	ramp.add_point(0.2, Color(1, 1, 1, 0.9))
	p.color_ramp = ramp
	add_child(p)


static func _steam_quad() -> QuadMesh:
	if _steam_mesh == null:
		_steam_mesh = QuadMesh.new()
		_steam_mesh.size = Vector2.ONE
	return _steam_mesh


## Matériau de vapeur : quad face caméra, disque doux (dégradé radial), sans éclairage.
static func _steam_material() -> StandardMaterial3D:
	if _steam_mat == null:
		_steam_mat = StandardMaterial3D.new()
		_steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_steam_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_steam_mat.vertex_color_use_as_albedo = true
		_steam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_steam_mat.albedo_color = Color(0.98, 0.98, 1.0, 0.42)
		var g: Gradient = Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var tex: GradientTexture2D = GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 32
		tex.height = 32
		_steam_mat.albedo_texture = tex
	return _steam_mat


static func _figure_mat() -> ShaderMaterial:
	if _fig_mat == null:
		_fig_mat = ShaderMaterial.new()
		var sh: Shader = Shader.new()
		sh.code = FIG_SHADER
		_fig_mat.shader = sh
	return _fig_mat


## Patineur : jambes sombres, veste teintée par instance, tête (1/5 de la hauteur), bonnet rouge.
## Hauteur 1,25 m avant l'échelle ×1,4 ; regarde vers +z.
static func _figure() -> ArrayMesh:
	if _fig_mesh != null:
		return _fig_mesh
	var k: MeshKit = MeshKit.new()
	var pants: Color = Color(0.20, 0.22, 0.28)
	k.box(Vector3(-0.09, 0.27, 0.0), Vector3(0.07, 0.27, 0.08), pants)
	k.box(Vector3(0.09, 0.27, 0.0), Vector3(0.07, 0.27, 0.08), pants)
	k.box(Vector3(0.0, 0.03, 0.04), Vector3(0.2, 0.02, 0.16), BuildingKit.METAL)
	k.box(Vector3(0.0, 0.73, 0.0), Vector3(0.18, 0.21, 0.12), Color.WHITE, MeshKit.KIND_TINT)
	k.box(Vector3(-0.24, 0.72, 0.06), Vector3(0.05, 0.17, 0.05), Color.WHITE, MeshKit.KIND_TINT)
	k.box(Vector3(0.24, 0.72, 0.06), Vector3(0.05, 0.17, 0.05), Color.WHITE, MeshKit.KIND_TINT)
	k.box(Vector3(0.0, 1.06, 0.0), Vector3(0.11, 0.12, 0.11), BuildingKit.SKIN)
	k.box(Vector3(0.0, 1.2, 0.0), Vector3(0.12, 0.05, 0.12), BuildingKit.RED)
	_fig_mesh = k.commit()
	return _fig_mesh


## Luge en bois et lugeur assis (veste teintée).
static func _sled() -> ArrayMesh:
	if _sled_mesh != null:
		return _sled_mesh
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0.0, 0.18, 0.0), Vector3(0.24, 0.04, 0.5), BuildingKit.WOOD)
	for sx: float in [-0.22, 0.22]:
		k.box(Vector3(sx, 0.07, 0.0), Vector3(0.03, 0.06, 0.55), BuildingKit.RED)
	k.box(Vector3(0.0, 0.4, -0.12), Vector3(0.16, 0.2, 0.12), Color.WHITE, MeshKit.KIND_TINT)
	k.box(Vector3(0.0, 0.3, 0.22), Vector3(0.14, 0.07, 0.2), Color(0.20, 0.22, 0.28))
	k.box(Vector3(0.0, 0.7, -0.1), Vector3(0.1, 0.11, 0.1), BuildingKit.SKIN)
	k.box(Vector3(0.0, 0.83, -0.1), Vector3(0.11, 0.04, 0.11), BuildingKit.RED)
	_sled_mesh = k.commit()
	return _sled_mesh
