class_name LifeKit
extends RefCounted
## Outils partagés des véhicules de la vie de station (dameuses, motoneiges, hélicoptère) :
## MultiMesh prêts à l'emploi, matériaux (carrosserie à couleurs de sommet, feux émissifs, halo additif),
## pose sur le relief. Rendu seul : lit la simulation, ne l'écrit jamais.

const LIGHT_WARM: Color = Color(1.0, 0.93, 0.78)
const BEACON: Color = Color(1.0, 0.55, 0.08)

static var _halo_tex: GradientTexture2D = null


## MultiMeshInstance3D d'un maillage, `count` instances (toutes masquées au départ), couleurs par instance
## si `colors`. Ombre portée seulement pour les carrosseries (`shadow`).
static func multimesh(mesh: Mesh, mat: Material, count: int, colors: bool, shadow: bool) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Le volume englobant suit la carte entière (les instances circulent partout).
	mi.custom_aabb = AABB(Vector3(-200.0, -200.0, -200.0), Vector3(4000.0, 4000.0, 4000.0))
	return mi


## Carrosserie : couleurs de sommet, mate, ombrée normalement.
static func body_material() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.55
	m.metallic_specular = 0.45
	return m


## Feux (phares, gyrophare, vitres éclairées) : non éclairés, couleur × intensité (au-delà de 1 : lueur).
static func lamp_material(colors_per_instance: bool) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(2.2, 2.2, 2.2) if not colors_per_instance else Color(1.0, 1.0, 1.0)
	m.disable_receive_shadows = true
	return m


## Halo de phares posé sur la neige : quad additif à dégradé radial, sans écriture de profondeur.
static func halo_material() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = halo_texture()
	m.disable_receive_shadows = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 10   # après les rubans de piste (transparents) : sinon le ruban le recouvre
	return m


static func halo_texture() -> GradientTexture2D:
	if _halo_tex == null:
		var g: Gradient = Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.45))
		_halo_tex = GradientTexture2D.new()
		_halo_tex.gradient = g
		_halo_tex.fill = GradientTexture2D.FILL_RADIAL
		_halo_tex.fill_from = Vector2(0.5, 0.5)
		_halo_tex.fill_to = Vector2(0.5, 0.0)
		_halo_tex.width = 64
		_halo_tex.height = 64
	return _halo_tex


## Quad horizontal (plan xz), centré, pour un halo au sol.
static func ground_quad(w: float, l: float, col: Color) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [Vector3(-w * 0.5, 0, -l * 0.5), Vector3(w * 0.5, 0, -l * 0.5),
		Vector3(w * 0.5, 0, l * 0.5), Vector3(-w * 0.5, 0, l * 0.5)]
	var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.set_uv(uvs[i])
		st.add_vertex(pts[i])
	return st.commit()


## Repère d'un véhicule posé en `pos`, avant (-Z local) vers `dir` (pente comprise), à l'échelle `s`.
static func pose(pos: Vector3, dir: Vector3, s: float) -> Transform3D:
	var d: Vector3 = dir.normalized() if dir.length() > 0.001 else Vector3.FORWARD
	if absf(d.y) > 0.95:
		d = Vector3(d.x, signf(d.y) * 0.95, d.z).normalized()
	return Transform3D(Basis.looking_at(d, Vector3.UP).scaled(Vector3(s, s, s)), pos)


## Abscisses cumulées (m, en 3D) d'un tracé.
static func cumulative(path: PackedVector3Array) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(path.size())
	var acc: float = 0.0
	for i: int in path.size():
		if i > 0:
			acc += path[i].distance_to(path[i - 1])
		out[i] = acc
	return out


## Point et direction (vers les abscisses croissantes) à l'abscisse `s` d'un tracé.
static func sample(path: PackedVector3Array, cum: PackedFloat32Array, s: float) -> Array[Vector3]:
	var n: int = path.size()
	if n < 2:
		return [path[0] if n == 1 else Vector3.ZERO, Vector3.FORWARD]
	var x: float = clampf(s, 0.0, cum[n - 1])
	var lo: int = 0
	var hi: int = n - 1
	while hi - lo > 1:
		var mid: int = (lo + hi) >> 1
		if cum[mid] <= x:
			lo = mid
		else:
			hi = mid
	var seg: float = maxf(cum[hi] - cum[lo], 0.001)
	var t: float = (x - cum[lo]) / seg
	return [path[lo].lerp(path[hi], t), path[hi] - path[lo]]


## Hauteur du sol affiché (facettes du relief) en xz.
static func ground(hf: Heightfield, x: float, z: float) -> float:
	return PisteView.facet_height(hf, x, z)
