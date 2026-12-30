class_name Forest
extends Node3D
## Forêts du jeu : deux triangles par sapin (render/street/fir.gdshader) et deux pour son ombre couchée sur la pente.
## Un carré de forêt = deux MultiMesh, écartés d'un bloc quand ils sortent du champ.

const SHADOW_FAR: float = 420.0

static var _mat: ShaderMaterial
static var _shade: ShaderMaterial
static var _mesh: ArrayMesh
static var _flat: ArrayMesh

var firs: MultiMeshInstance3D
var shades: MultiMeshInstance3D


static func material() -> ShaderMaterial:
	if _mat == null:
		var sheet: Texture2D = load("res://assets/street/sapins.webp") as Texture2D
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://render/street/fir.gdshader") as Shader
		_mat.set_shader_parameter("sheet", sheet)
		_mat.set_shader_parameter("bare", load("res://assets/street/sapins_ete.webp"))
		_shade = ShaderMaterial.new()
		_shade.shader = load("res://render/street/fir_shadow.gdshader") as Shader
		_shade.set_shader_parameter("sheet", sheet)
	return _mat


static func season(cover: float, sun: Vector3, strength: float) -> void:
	material().set_shader_parameter("cover", cover)
	_shade.set_shader_parameter("sun", sun)
	_shade.set_shader_parameter("strength", strength)


## Carte de l'arbre : un trapèze qui suit la silhouette (moins de pixels vides à calculer), x et y en mètres pour un arbre de 10 m.
static func _card(top: float, m: ShaderMaterial, box: AABB) -> ArrayMesh:
	const FW: float = 12.4 * 256.0 / 384.0
	const FH: float = 12.4
	var v: PackedVector3Array = PackedVector3Array()
	var uv: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in [Vector2(-0.64, 0.97), Vector2(0.64, 0.97), Vector2(top, 0.03), Vector2(-top, 0.03)]:
		v.append(Vector3(q.x * FW * 0.5, (0.5 - q.y) * FH, 0.0))
		uv.append(Vector2(q.x * 0.5 + 0.5, q.y))
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var out: ArrayMesh = ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	out.surface_set_material(0, m)
	out.custom_aabb = box
	return out


func _init() -> void:
	if _mesh == null:
		material()
		_mesh = _card(0.26, _mat, AABB(Vector3(-4.0, -1.0, -4.0), Vector3(8.0, 13.0, 8.0)))
		_flat = _card(0.26, _shade, AABB(Vector3(-20.0, -6.0, -20.0), Vector3(40.0, 12.0, 40.0)))
	firs = _holder(_mesh, false)
	shades = _holder(_flat, true)
	shades.visibility_range_end = SHADOW_FAR + 120.0


func _holder(m: ArrayMesh, custom: bool) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.mesh = m
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


static var _normals: Dictionary = {}    ## pente sous chaque arbre, relevée une fois


func plant(xf: Array) -> void:
	firs.multimesh.instance_count = xf.size()
	shades.multimesh.instance_count = xf.size()
	for i: int in xf.size():
		var t: Transform3D = xf[i]
		firs.multimesh.set_instance_transform(i, t)
		shades.multimesh.set_instance_transform(i, t)
		var spot: Vector3i = Vector3i(roundi(t.origin.x * 4.0), roundi(t.origin.z * 4.0), City.place)
		if not _normals.has(spot):
			_normals[spot] = Terrain.normal(t.origin.x, t.origin.z)
		var n: Vector3 = _normals[spot]
		shades.multimesh.set_instance_custom_data(i, Color(-n.x / n.y, -n.z / n.y, fposmod(t.origin.x * 0.37, 1.0), 0.0))
