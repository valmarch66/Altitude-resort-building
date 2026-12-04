class_name TerrainView
extends MeshInstance3D
## Maillage low-poly facetté du relief jouable, construit depuis la simulation (lecture seule).
## Facettes : normales plates par triangle (lumière low-poly) ; couleurs PAR SOMMET, continues d'une
## facette à l'autre : pente lissée sur le voisinage (~2 mailles), bruit doux de plaques de neige et
## occlusion des creux. La limite neige / roche est ainsi un dégradé qui suit le relief, jamais une
## suite de marches de 12 m (une couleur par facette basculait d'une maille à l'autre).
## Diagonale de chaque maille choisie pour suivre le relief (crêtes nettes, pas d'escalier).
## Budget : (taille − 1)² × 2 triangles, soit 51 200 pour 161 × 161.

const SNOW: Color = Color(0.765, 0.75, 0.725)     ## neige au soleil, blanc chaud (sous la damée : pistes lisibles)
const SNOW_COOL: Color = Color(0.60, 0.66, 0.80)   ## neige dans les creux, bleutée
const SNOW_DUST: Color = Color(0.68, 0.69, 0.74)   ## neige soufflée sur roche
const ROCK: Color = Color(0.40, 0.41, 0.47)        ## roche (gris froid : le soleil doré la réchauffe)
const ROCK_DARK: Color = Color(0.28, 0.29, 0.34)
const ROCK_START: float = 41.0                     ## pente (°) où la roche commence à percer (neige soufflée)
const ROCK_FULL: float = 60.0                      ## pente (°) au-delà de laquelle tout est roche
const SLOPE_SMOOTH_R: int = 2                      ## rayon (mailles) du lissage de la pente par sommet
## Part de la normale lissée du sommet mêlée à la normale plate de la facette : les facettes restent
## lisibles (low-poly) mais la limite ombre / lumière ne dessine plus de marches de 12 m sur les versants.
const NORMAL_SOFTEN: float = 0.5


func build(hf: Heightfield) -> void:
	var n: int = hf.size
	var ao: PackedFloat32Array = _occlusion(hf)
	var slopes: PackedFloat32Array = PackedFloat32Array()
	slopes.resize(n * n)
	for z: int in n:
		for x: int in n:
			slopes[hf.idx(x, z)] = hf.slope_deg(x * hf.cell, z * hf.cell)
	var vcols: PackedColorArray = _vertex_colors(hf, ao, _smooth(hf, slopes, SLOPE_SMOOTH_R))
	_vnorms = _vertex_normals(hf)
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	var tri_count: int = (n - 1) * (n - 1) * 2
	verts.resize(tri_count * 3)
	norms.resize(tri_count * 3)
	cols.resize(tri_count * 3)
	var k: int = 0
	for z: int in n - 1:
		for x: int in n - 1:
			var i00: Vector2i = Vector2i(x, z)
			var i10: Vector2i = Vector2i(x + 1, z)
			var i01: Vector2i = Vector2i(x, z + 1)
			var i11: Vector2i = Vector2i(x + 1, z + 1)
			var d1: float = absf(hf.height_at_vertex(x, z) - hf.height_at_vertex(x + 1, z + 1))
			var d2: float = absf(hf.height_at_vertex(x + 1, z) - hf.height_at_vertex(x, z + 1))
			if d1 <= d2:
				k = _tri(hf, vcols, i00, i11, i10, verts, norms, cols, k)
				k = _tri(hf, vcols, i00, i01, i11, verts, norms, cols, k)
			else:
				k = _tri(hf, vcols, i00, i01, i10, verts, norms, cols, k)
				k = _tri(hf, vcols, i10, i01, i11, verts, norms, cols, k)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	var am: ArrayMesh = ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(0, make_material())
	mesh = am
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Matériau commun au terrain et au décor lointain (couleur de sommet, mat).
static func make_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true  # couleurs de sommet exprimées comme en peinture (sRGB)
	mat.roughness = 0.95
	mat.metallic_specular = 0.2
	return mat


## Couleur du sol : pente (°), occlusion 0..1 (creux), alea 0..1 (variation), patch 0..1 (bruit
## spatial cohérent : plaques de neige accrochées sur la roche). Continue (pas de seuil dur) :
## interpolée entre sommets, la limite neige/roche suit le relief au lieu de dessiner des escaliers.
## Partagée avec BackdropView pour un raccord sans couture.
static func ground_color(slope: float, occl: float, jitter: float, patch: float = 0.5) -> Color:
	var r: float = clampf((slope + (patch - 0.5) * 10.0 - ROCK_START) / (ROCK_FULL - ROCK_START), 0.0, 1.0)
	r = smoothstep(0.0, 1.0, r)
	var snow: Color = SNOW.lerp(SNOW_COOL, clampf(slope / 40.0 * 0.18 + jitter * 0.10, 0.0, 1.0))
	var rock: Color = ROCK.lerp(ROCK_DARK, clampf(jitter * 0.35 + occl * 0.4, 0.0, 1.0))
	var col: Color = snow.lerp(SNOW_DUST, smoothstep(0.0, 0.4, r)).lerp(rock, smoothstep(0.25, 1.0, r))
	# Les pentes fortes reçoivent moins de ciel : légèrement plus soutenues (lisible même à contre-jour).
	col = col.darkened(0.10 * smoothstep(15.0, 50.0, slope))
	# Occlusion : creux et pieds de pente plus sombres et plus bleus.
	col = col.lerp(SNOW_COOL * 0.92, occl * 0.55)
	return col


## Bruit de valeur lissé (~70 m) pour les plaques de neige sur roche : 0..1.
static func patch_noise(x: float, z: float) -> float:
	var px: float = x / 70.0
	var pz: float = z / 70.0
	var x0: int = int(floor(px))
	var z0: int = int(floor(pz))
	var tx: float = smoothstep(0.0, 1.0, px - x0)
	var tz: float = smoothstep(0.0, 1.0, pz - z0)
	var inv: float = 1.0 / 4294967295.0
	var a: float = lerpf(SimRng.hash2(x0, z0, 5) * inv, SimRng.hash2(x0 + 1, z0, 5) * inv, tx)
	var b: float = lerpf(SimRng.hash2(x0, z0 + 1, 5) * inv, SimRng.hash2(x0 + 1, z0 + 1, 5) * inv, tx)
	return lerpf(a, b, tz)


## Occlusion par sommet : différence entre l'altitude moyenne du voisinage et celle du sommet.
func _occlusion(hf: Heightfield) -> PackedFloat32Array:
	var n: int = hf.size
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n * n)
	var r: int = 3
	for z: int in n:
		for x: int in n:
			var h: float = hf.height_at_vertex(x, z)
			var sum: float = 0.0
			sum += hf.height_at_vertex(x - r, z) + hf.height_at_vertex(x + r, z)
			sum += hf.height_at_vertex(x, z - r) + hf.height_at_vertex(x, z + r)
			sum += hf.height_at_vertex(x - r, z - r) + hf.height_at_vertex(x + r, z + r)
			sum += hf.height_at_vertex(x + r, z - r) + hf.height_at_vertex(x - r, z + r)
			var concave: float = sum / 8.0 - h
			out[hf.idx(x, z)] = clampf(concave / (hf.cell * 2.5), 0.0, 1.0)
	return out


## Pente moyenne pondérée (noyau en tente) sur un carré de rayon r autour de chaque sommet.
static func _smooth(hf: Heightfield, src: PackedFloat32Array, r: int) -> PackedFloat32Array:
	var n: int = hf.size
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n * n)
	for z: int in n:
		for x: int in n:
			var sum: float = 0.0
			var wsum: float = 0.0
			for dz: int in range(-r, r + 1):
				var zz: int = z + dz
				if zz < 0 or zz >= n:
					continue
				for dx: int in range(-r, r + 1):
					var xx: int = x + dx
					if xx < 0 or xx >= n:
						continue
					var w: float = float(r + 1 - absi(dx)) * float(r + 1 - absi(dz))
					sum += src[hf.idx(xx, zz)] * w
					wsum += w
			# Un peu de la pente locale reste : les arêtes vraiment raides gardent leur roche.
			out[hf.idx(x, z)] = lerpf(sum / wsum, src[hf.idx(x, z)], 0.3)
	return out


## Couleur de chaque sommet (partagée par toutes ses facettes : aucune marche entre facettes).
func _vertex_colors(hf: Heightfield, ao: PackedFloat32Array, slopes: PackedFloat32Array) -> PackedColorArray:
	var n: int = hf.size
	var out: PackedColorArray = PackedColorArray()
	out.resize(n * n)
	var inv: float = 1.0 / 4294967295.0
	for z: int in n:
		for x: int in n:
			var i: int = hf.idx(x, z)
			var wx: float = x * hf.cell
			var wz: float = z * hf.cell
			var jitter: float = SimRng.hash2(x, z, 9) * inv
			var base: Color = ground_color(slopes[i], 0.0, jitter, patch_noise(wx, wz))
			out[i] = base.lerp(SNOW_COOL * 0.92, ao[i] * 0.42)
	return out


var _vnorms: PackedVector3Array = PackedVector3Array()


## Normale lissée de chaque sommet (différences centrées sur le relief).
static func _vertex_normals(hf: Heightfield) -> PackedVector3Array:
	var n: int = hf.size
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(n * n)
	for z: int in n:
		for x: int in n:
			var dx: float = hf.height_at_vertex(x + 1, z) - hf.height_at_vertex(x - 1, z)
			var dz: float = hf.height_at_vertex(x, z + 1) - hf.height_at_vertex(x, z - 1)
			out[hf.idx(x, z)] = Vector3(-dx, 2.0 * hf.cell, -dz).normalized()
	return out


func _tri(hf: Heightfield, vcols: PackedColorArray, ia: Vector2i, ib: Vector2i, ic: Vector2i,
		verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, k: int) -> int:
	var a: Vector3 = Vector3(ia.x * hf.cell, hf.height_at_vertex(ia.x, ia.y), ia.y * hf.cell)
	var b: Vector3 = Vector3(ib.x * hf.cell, hf.height_at_vertex(ib.x, ib.y), ib.y * hf.cell)
	var c: Vector3 = Vector3(ic.x * hf.cell, hf.height_at_vertex(ic.x, ic.y), ic.y * hf.cell)
	var nrm: Vector3 = (c - a).cross(b - a).normalized()  # sens horaire = face avant (Godot)
	if nrm.y < 0.0:
		nrm = -nrm
		var tv: Vector3 = b
		b = c
		c = tv
		var ti: Vector2i = ib
		ib = ic
		ic = ti
	var pts: Array[Vector3] = [a, b, c]
	var ids: Array[Vector2i] = [ia, ib, ic]
	for j: int in 3:
		verts[k + j] = pts[j]
		var vn: Vector3 = _vnorms[hf.idx(ids[j].x, ids[j].y)] if not _vnorms.is_empty() else nrm
		norms[k + j] = nrm.lerp(vn, NORMAL_SOFTEN).normalized()
		cols[k + j] = vcols[hf.idx(ids[j].x, ids[j].y)]
	return k + 3
