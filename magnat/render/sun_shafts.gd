class_name SunShafts
extends MultiMeshInstance3D
## Rayons du soleil : faisceaux additifs posés là où la lumière passe vraiment entre les bâtiments, donc uniquement
## aux endroits éclairés qui touchent une ombre portée. Un seul appel de dessin, aucune lampe.

const CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_col = vec3(1.0, 0.8, 0.55);
uniform float power = 0.0;
varying float side;
varying float up;
varying float seed;
varying float gain;
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	seed = INSTANCE_CUSTOM.z;
	up = VERTEX.y;
	side = VERTEX.x;
	vec3 look = normalize(base + sun_dir * INSTANCE_CUSTOM.y * 0.5 - INV_VIEW_MATRIX[3].xyz);
	vec3 across = cross(sun_dir, look);
	float edge = length(across);
	vec3 w = base + sun_dir * (INSTANCE_CUSTOM.y * up) + across / max(edge, 0.05) * side * INSTANCE_CUSTOM.x * mix(1.0, 0.72, up);
	vec4 v = VIEW_MATRIX * vec4(w, 1.0);
	VERTEX = v.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	// La brume diffuse surtout vers l'avant : plus fort en regardant vers le soleil. Rien si l'on regarde dans l'axe ou de trop près.
	float forward = 0.55 + 0.75 * max(dot(look, sun_dir), 0.0);
	gain = power * forward * smoothstep(0.12, 0.45, edge) * smoothstep(4.0, 16.0, -v.z) * (0.75 + 0.25 * sin(TIME * 0.35 + seed * 40.0));
}
void fragment() {
	float s = 1.0 - side * side;
	// Bord franc du côté de l'ombre, fondu de l'autre : c'est l'arête du toit qui découpe le faisceau.
	s *= mix(0.55, 1.0, smoothstep(-0.9, 0.7, side));
	float strands = 0.86 + 0.14 * sin(side * 7.0 + seed * 30.0) * sin(side * 13.0 + seed * 11.0 + TIME * 0.12);
	float a = s * s * strands * smoothstep(0.0, 0.16, up) * smoothstep(1.0, 0.35, up);
	ALBEDO = sun_col * a * gain;
}
"""

var mat: ShaderMaterial
var _dir: Vector3 = Vector3.ZERO
var _ver: int = -1


func _init() -> void:
	mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = CODE
	mat.shader = sh
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	multimesh = mm
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-600.0, -100.0, -600.0), Vector3(1200.0, 500.0, 1200.0))


## Force selon l'heure : soleil bas et doré au plus fort, nulle la nuit, faible à midi et sous la neige.
static func strength(c: DayCycle) -> float:
	var y: float = DayCycle.sun_dir(c.hour).y
	var low: float = 1.0 - smoothstep(0.30, 0.62, y)
	return lerpf(0.10, 0.62, low) * smoothstep(7.2, 8.0, c.hour) * (1.0 - smoothstep(17.0, 17.6, c.hour)) * (1.0 - clampf(c.fall * 1.4, 0.0, 1.0))


func set_light(c: DayCycle, k: float) -> void:
	var p: float = strength(c) * k
	visible = p > 0.01
	var l: Color = c.sun.light_color.srgb_to_linear()
	mat.set_shader_parameter("sun_dir", DayCycle.sun_dir(c.hour))
	mat.set_shader_parameter("sun_col", Vector3(l.r, l.g, l.b))
	mat.set_shader_parameter("power", p)


## `blocks` : obstacles (x, z, rayon, hauteur au-dessus du sol) ; `spots` : points au sol candidats.
## Ne recalcule que si le soleil a tourné ou si les obstacles ont changé (`version`).
func place(dir: Vector3, blocks: Array[Vector4], spots: PackedVector3Array, version: int, width: float, length_m: float, most: int) -> void:
	if version == _ver and _dir.dot(dir) > 0.9994:
		return
	_ver = version
	_dir = dir
	var flat: Vector2 = Vector2(dir.x, dir.z)
	if flat.length() < 0.01 or dir.y <= 0.02:
		multimesh.instance_count = 0
		return
	var slope: float = dir.y / flat.length()
	flat = flat.normalized()
	var nrm: Vector2 = Vector2(-flat.y, flat.x)
	var out: PackedVector3Array = PackedVector3Array()
	for s: Vector3 in spots:
		if out.size() >= most:
			break
		var p: Vector2 = Vector2(s.x, s.z)
		if _shaded(p, flat, slope, blocks) or not (_shaded(p + nrm * width * 2.6, flat, slope, blocks) or _shaded(p - nrm * width * 2.6, flat, slope, blocks)):
			continue
		var free: bool = true
		for o: Vector3 in out:
			if Vector2(o.x, o.z).distance_squared_to(p) < width * width * 7.0:
				free = false
				break
		if free:
			out.append(s)
	multimesh.instance_count = out.size()
	for i: int in out.size():
		var r: float = float(SimRng.hash2(i, int(out[i].x * 3.0), 77) % 1000) / 1000.0
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, out[i]))
		multimesh.set_instance_custom_data(i, Color(width * lerpf(0.65, 1.25, r), length_m * lerpf(0.8, 1.2, r), r, 0.0))


static func _shaded(p: Vector2, flat: Vector2, slope: float, blocks: Array[Vector4]) -> bool:
	for b: Vector4 in blocks:
		var v: Vector2 = Vector2(b.x, b.y) - p
		var along: float = v.dot(flat)
		if along < -b.z or along > 90.0:
			continue
		if absf(v.x * flat.y - v.y * flat.x) < b.z and maxf(along, 0.0) * slope < b.w:
			return true
	return false
