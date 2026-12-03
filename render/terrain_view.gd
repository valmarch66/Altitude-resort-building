class_name TerrainView
extends MeshInstance3D
## Construit le maillage low-poly facetté du relief à partir de la simulation (lecture seule).

const SNOW: Color = Color(0.88, 0.87, 0.85)
const SNOW_SHADE: Color = Color(0.74, 0.79, 0.88)
const ROCK: Color = Color(0.42, 0.40, 0.42)
const ROCK_WARM: Color = Color(0.55, 0.48, 0.42)


func build(hf: Heightfield) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = hf.size
	for z: int in n - 1:
		for x: int in n - 1:
			var p00: Vector3 = _v(hf, x, z)
			var p10: Vector3 = _v(hf, x + 1, z)
			var p01: Vector3 = _v(hf, x, z + 1)
			var p11: Vector3 = _v(hf, x + 1, z + 1)
			if (x + z) % 2 == 0:
				_tri(st, hf, p00, p10, p11)
				_tri(st, hf, p00, p11, p01)
			else:
				_tri(st, hf, p00, p10, p01)
				_tri(st, hf, p10, p11, p01)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	st.set_material(mat)
	mesh = st.commit()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _v(hf: Heightfield, x: int, z: int) -> Vector3:
	return Vector3(x * hf.cell, hf.height_at_vertex(x, z), z * hf.cell)


func _tri(st: SurfaceTool, hf: Heightfield, a: Vector3, b: Vector3, c: Vector3) -> void:
	var nrm: Vector3 = (c - a).cross(b - a).normalized()
	if nrm.y < 0.0:
		nrm = -nrm
		var t: Vector3 = b
		b = c
		c = t
	var slope: float = rad_to_deg(acos(clampf(nrm.y, -1.0, 1.0)))
	var centre: Vector3 = (a + b + c) / 3.0
	var col: Color
	if slope > 47.0:
		var k: float = clampf(SimRng.hash2(int(centre.x), int(centre.z), 3) / 4294967295.0, 0.0, 1.0)
		col = ROCK.lerp(ROCK_WARM, k)
	elif slope > 38.0:
		col = SNOW_SHADE.lerp(ROCK, (slope - 38.0) / 9.0 * 0.5)
	else:
		# Légère variation de neige pour casser l'uniformité.
		var j: float = (SimRng.hash2(int(centre.x * 0.5), int(centre.z * 0.5), 9) / 4294967295.0) * 0.05
		col = SNOW.lerp(SNOW_SHADE, j + slope / 38.0 * 0.3)
	st.set_color(col)
	st.set_normal(nrm)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
