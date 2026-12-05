class_name TerrainView
extends MeshInstance3D
## Maillage low-poly facetté du relief jouable, construit depuis la simulation (lecture seule).
## Facettes : normales plates par triangle (lumière low-poly) ; couleurs PAR SOMMET, continues d'une
## facette à l'autre : pente lissée sur le voisinage (~2 mailles), bruit doux de plaques de neige et
## occlusion des creux. La limite neige / roche est ainsi un dégradé qui suit le relief, jamais une
## suite de marches de 12 m (une couleur par facette basculait d'une maille à l'autre).
## Diagonale de chaque maille choisie pour suivre le relief (crêtes nettes, pas d'escalier).
## Niveau de détail : pleine résolution (une maille = 2 triangles) dans la zone de jeu
## (Heightfield.playable_rect) ; au-delà (crêtes du cadre, mur sommital), blocs de 2 × 2 mailles
## (2 triangles). Sur la frontière, le sommet milieu de l'arête d'un bloc grossier est rabaissé
## (rendu seulement) sur la droite de l'arête : aucune fissure entre les deux résolutions.
## Budget : environ 86 000 triangles pour 241 × 241 (115 200 sans niveau de détail).
## Découpé en CHUNKS × CHUNKS tuiles (MeshInstance3D enfants) : les tuiles hors de l'écran ne sont pas
## dessinées (vue station sur iPhone : environ la moitié du relief). Aucune couture : les facettes ont
## déjà leurs propres sommets.

const SNOW: Color = Color(0.765, 0.75, 0.725)     ## neige au soleil, blanc chaud (sous la damée : pistes lisibles)
const SNOW_COOL: Color = Color(0.68, 0.715, 0.79)  ## neige dans les creux, bleutée (adoucie, étape 9 : pas de stries)
const SNOW_DUST: Color = Color(0.71, 0.72, 0.76)   ## neige soufflée sur roche
const ROCK: Color = Color(0.45, 0.42, 0.39)        ## roche calcaire gris-brun (étape 9 : moins bleue, lit comme de la roche)
const ROCK_DARK: Color = Color(0.29, 0.27, 0.27)
const SCREE: Color = Color(0.62, 0.60, 0.58)       ## éboulis saupoudrés de neige au pied des barres
const ROCK_START: float = 41.0                     ## pente (°) où la roche commence à percer (neige soufflée)
const ROCK_FULL: float = 64.0                      ## pente (°) au-delà de laquelle tout est roche
const SLOPE_SMOOTH_R: int = 2                      ## rayon (mailles) du lissage de la pente par sommet
## Part de la normale lissée du sommet mêlée à la normale plate de la facette : les facettes restent
## lisibles (low-poly) mais la limite ombre / lumière ne dessine plus de marches de 12 m sur les versants.
const NORMAL_SOFTEN: float = 0.7
const CHUNKS: int = 6                              ## tuiles par côté (frustum culling)
## Étape 10 (sites) : glace de glacier bleutée, crevasses, herbe sous neige fine (alpage).
const ICE: Color = Color(0.62, 0.74, 0.84)
const ICE_DEEP: Color = Color(0.36, 0.52, 0.66)
const GRASS: Color = Color(0.47, 0.49, 0.36)
const SERAC_MAX: int = 90


func build(hf: Heightfield) -> void:
	var n: int = hf.size
	var ao: PackedFloat32Array = _occlusion(hf)
	var slopes: PackedFloat32Array = PackedFloat32Array()
	slopes.resize(n * n)
	for z: int in n:
		for x: int in n:
			slopes[hf.idx(x, z)] = hf.slope_deg(x * hf.cell, z * hf.cell)
	var smooth_slopes: PackedFloat32Array = _smooth(hf, slopes, SLOPE_SMOOTH_R)
	var vcols: PackedColorArray = _vertex_colors(hf, ao, smooth_slopes)
	if hf.site_id != SiteCatalog.ORIGIN:
		_site_colors(hf, smooth_slopes, vcols)
	_vnorms = _vertex_normals(hf)
	var fine: PackedByteArray = _fine_blocks(hf)
	var nb: int = (n - 1) / 2
	_rh = hf.heights.duplicate()
	# Milieux des arêtes des blocs grossiers posés sur la droite de l'arête (pas de fissure).
	for bz: int in nb:
		for bx: int in nb:
			if fine[bz * nb + bx] == 0:
				var x0: int = bx * 2
				var z0: int = bz * 2
				_flatten_mid(hf, Vector2i(x0, z0), Vector2i(x0 + 2, z0))
				_flatten_mid(hf, Vector2i(x0, z0 + 2), Vector2i(x0 + 2, z0 + 2))
				_flatten_mid(hf, Vector2i(x0, z0), Vector2i(x0, z0 + 2))
				_flatten_mid(hf, Vector2i(x0 + 2, z0), Vector2i(x0 + 2, z0 + 2))
	var fine_count: int = 0
	for f: int in fine:
		fine_count += f
	var tri_count: int = fine_count * 8 + (nb * nb - fine_count) * 2
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	verts.resize(tri_count * 3)
	norms.resize(tri_count * 3)
	cols.resize(tri_count * 3)
	var k: int = 0
	if (n - 1) % 2 != 0:
		# Taille impaire : pas de blocs, pleine résolution partout.
		verts.resize((n - 1) * (n - 1) * 6)
		norms.resize(verts.size())
		cols.resize(verts.size())
		for z: int in n - 1:
			for x: int in n - 1:
				k = _quad(hf, vcols, x, z, 1, verts, norms, cols, k)
		nb = 0
	# Parcours tuile par tuile : chaque tuile occupe une plage contiguë des tableaux.
	var ranges: Array[Vector2i] = [Vector2i(0, k)]
	if nb > 0:
		ranges.clear()
		var per: int = ceili(float(nb) / float(CHUNKS))
		for cz: int in CHUNKS:
			for cx: int in CHUNKS:
				var k0: int = k
				for bz: int in range(cz * per, mini(nb, (cz + 1) * per)):
					for bx: int in range(cx * per, mini(nb, (cx + 1) * per)):
						if fine[bz * nb + bx] == 1:
							for dz: int in 2:
								for dx: int in 2:
									k = _quad(hf, vcols, bx * 2 + dx, bz * 2 + dz, 1, verts, norms, cols, k)
						else:
							k = _quad(hf, vcols, bx * 2, bz * 2, 2, verts, norms, cols, k)
				if k > k0:
					ranges.append(Vector2i(k0, k))
	triangles = k / 3
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	var mat: Material = make_material()
	for r: Vector2i in ranges:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts.slice(r.x, r.y)
		arrays[Mesh.ARRAY_NORMAL] = norms.slice(r.x, r.y)
		arrays[Mesh.ARRAY_COLOR] = cols.slice(r.x, r.y)
		var am: ArrayMesh = ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		am.surface_set_material(0, mat)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = am
		# Le relief ne porte pas d'ombre (ADR-004 : ombres portées géantes crénelées) ; il les reçoit.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	mesh = null
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if hf.glacier_height() > 0.0:
		_build_seracs(hf, smooth_slopes, mat)


var triangles: int = 0                 ## triangles du maillage construit
var _rh: PackedFloat32Array = PackedFloat32Array()   ## altitudes de rendu (milieux de frontière rabaissés)


## Blocs de 2 × 2 mailles rendus en pleine résolution (1) ou en une seule maille (0).
static func _fine_blocks(hf: Heightfield) -> PackedByteArray:
	var nb: int = (hf.size - 1) / 2
	var out: PackedByteArray = PackedByteArray()
	out.resize(nb * nb)
	var keep: Rect2 = hf.playable_rect()
	for bz: int in nb:
		for bx: int in nb:
			var r: Rect2 = Rect2(bx * 2.0 * hf.cell, bz * 2.0 * hf.cell, 2.0 * hf.cell, 2.0 * hf.cell)
			out[bz * nb + bx] = 1 if keep.intersects(r) else 0
	return out


func _flatten_mid(hf: Heightfield, a: Vector2i, b: Vector2i) -> void:
	var m: Vector2i = (a + b) / 2
	_rh[hf.idx(m.x, m.y)] = (_rh[hf.idx(a.x, a.y)] + _rh[hf.idx(b.x, b.y)]) * 0.5


## Une maille de côté `st` (1 ou 2 mailles du relief) : deux triangles, diagonale qui suit le relief.
func _quad(hf: Heightfield, vcols: PackedColorArray, x: int, z: int, st: int,
		verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, k: int) -> int:
	var i00: Vector2i = Vector2i(x, z)
	var i10: Vector2i = Vector2i(x + st, z)
	var i01: Vector2i = Vector2i(x, z + st)
	var i11: Vector2i = Vector2i(x + st, z + st)
	var d1: float = absf(_h(hf, i00) - _h(hf, i11))
	var d2: float = absf(_h(hf, i10) - _h(hf, i01))
	if d1 <= d2:
		k = _tri(hf, vcols, i00, i11, i10, verts, norms, cols, k)
		k = _tri(hf, vcols, i00, i01, i11, verts, norms, cols, k)
	else:
		k = _tri(hf, vcols, i00, i01, i10, verts, norms, cols, k)
		k = _tri(hf, vcols, i10, i01, i11, verts, norms, cols, k)
	return k


func _h(hf: Heightfield, i: Vector2i) -> float:
	return _rh[hf.idx(i.x, i.y)] if not _rh.is_empty() else hf.height_at_vertex(i.x, i.y)


## Matériau commun au terrain et au décor lointain (couleur de sommet, mat).
## Shader de neige partagé (render/materials/snow_surface.gd) : couleurs de sommet sRGB comme avant.
static func make_material() -> Material:
	return SnowSurface.terrain_material()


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
	# Éboulis : plaques grises sur les pentes soutenues, sous les barres (bruit de plaque, jamais au replat).
	var scree: float = smoothstep(29.0, 38.0, slope) * (1.0 - smoothstep(44.0, 52.0, slope)) * smoothstep(0.58, 0.78, patch)
	col = col.lerp(SCREE, scree * 0.45 * (1.0 - r))
	# Les pentes fortes reçoivent moins de ciel : légèrement plus soutenues (lisible même à contre-jour).
	col = col.darkened(0.06 * smoothstep(15.0, 50.0, slope))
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
			out[i] = base.lerp(SNOW_COOL * 0.92, ao[i] * 0.28)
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
	var a: Vector3 = Vector3(ia.x * hf.cell, _h(hf, ia), ia.y * hf.cell)
	var b: Vector3 = Vector3(ib.x * hf.cell, _h(hf, ib), ib.y * hf.cell)
	var c: Vector3 = Vector3(ic.x * hf.cell, _h(hf, ic), ic.y * hf.cell)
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


var serac_count: int = 0               ## séracs posés (site à glacier)


## Teintes propres au site (jamais sur le site d'origine) : glacier bleuté et crevasses au-dessus de
## Heightfield.glacier_height ; herbe qui perce une neige fine sur les replats bas (alpage, forêt dense).
func _site_colors(hf: Heightfield, slopes: PackedFloat32Array, cols: PackedColorArray) -> void:
	var gh: float = hf.glacier_height()
	var grass: float = 1.0 if float(SiteCatalog.forest(hf.site_id)["density"]) > 1.2 else 0.0
	var k: float = hf.scale()
	for z: int in hf.size:
		for x: int in hf.size:
			var i: int = hf.idx(x, z)
			var h: float = hf.heights[i]
			var sl: float = slopes[i]
			var wx: float = x * hf.cell
			var wz: float = z * hf.cell
			if gh > 0.0:
				var g: float = smoothstep(gh - 30.0 * k, gh + 60.0 * k, h) * (1.0 - smoothstep(34.0, 46.0, sl))
				if g > 0.0:
					# Crevasses : bandes transverses (perpendiculaires à la pente), plus marquées dans les ruptures.
					var band: float = absf(sin(wz / (26.0 * k) + patch_noise(wx * 2.0, wz) * 5.0))
					var crev: float = smoothstep(0.93, 0.995, band) * smoothstep(14.0, 28.0, sl)
					var ice: Color = ICE.lerp(ICE_DEEP, crev * 0.6 + patch_noise(wx * 1.7, wz * 1.7) * 0.2)
					cols[i] = cols[i].lerp(ice, g * (0.42 + 0.25 * crev))
			if grass > 0.0 and h < 260.0 * k:
				var low: float = 1.0 - smoothstep(120.0 * k, 260.0 * k, h)
				var thin: float = smoothstep(0.5, 0.85, patch_noise(wx * 0.8 + 400.0, wz * 0.8)) * smoothstep(3.0, 12.0, sl)
				cols[i] = cols[i].lerp(GRASS, low * thin * 0.3 * grass)


## Séracs : blocs de glace inclinés dans les ruptures de pente du glacier (un seul maillage).
func _build_seracs(hf: Heightfield, slopes: PackedFloat32Array, mat: Material) -> void:
	var gh: float = hf.glacier_height()
	var k: float = hf.scale()
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng: SimRng = SimRng.new(hf.seed_value * 13 + 5)
	serac_count = 0
	for z: int in range(1, hf.size - 1, 2):
		for x: int in range(1, hf.size - 1, 2):
			if serac_count >= SERAC_MAX:
				break
			var i: int = hf.idx(x, z)
			var h: float = hf.heights[i]
			var sl: float = slopes[i]
			if h < gh + 10.0 * k or h > gh + 420.0 * k or sl < 24.0 or sl > 40.0:
				continue
			if rng.next_float() > 0.35:
				continue
			var at: Vector3 = Vector3(x * hf.cell, h, z * hf.cell)
			var cluster: int = rng.range_int(2, 4)
			for c: int in cluster:
				var off: Vector3 = Vector3(rng.range_float(-9.0, 9.0), 0.0, rng.range_float(-6.0, 6.0)) * k
				var p: Vector3 = at + off
				p.y = hf.height_at(p.x, p.z) - 2.0 * k
				var w: float = rng.range_float(7.0, 14.0) * k
				var hh: float = rng.range_float(8.0, 17.0) * k
				var basis: Basis = Basis(Vector3.UP, rng.range_float(-0.4, 0.4)) * Basis(Vector3.RIGHT, rng.range_float(-0.25, 0.1))
				_serac(st, p, basis, Vector3(w, hh, w * rng.range_float(0.5, 0.8)), rng.next_float())
			serac_count += 1
	if serac_count == 0:
		return
	st.generate_normals()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Seracs"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Un sérac : prisme à sommet biseauté, faces bleutées, dessus enneigé.
static func _serac(st: SurfaceTool, at: Vector3, b: Basis, sz: Vector3, tint: float) -> void:
	var hx: float = sz.x * 0.5
	var hz: float = sz.z * 0.5
	var bot: Array[Vector3] = [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]
	var top: Array[Vector3] = [Vector3(-hx * 0.8, sz.y * 0.85, -hz * 0.7), Vector3(hx * 0.7, sz.y, -hz * 0.6),
		Vector3(hx * 0.8, sz.y * 0.7, hz * 0.8), Vector3(-hx * 0.7, sz.y * 0.6, hz * 0.7)]
	var side: Color = ICE.lerp(ICE_DEEP, 0.35 + tint * 0.4)
	for j: int in 4:
		var a: Vector3 = at + b * bot[j]
		var c: Vector3 = at + b * bot[(j + 1) % 4]
		var d: Vector3 = at + b * top[(j + 1) % 4]
		var e: Vector3 = at + b * top[j]
		var col: Color = side.darkened(0.12 * float(j % 2))
		for v: Vector3 in [a, d, c, a, e, d]:
			st.set_color(col)
			st.add_vertex(v)
	var cap: Color = SNOW.lerp(ICE, 0.25)
	for v2: Vector3 in [top[0], top[2], top[1], top[0], top[3], top[2]]:
		st.set_color(cap)
		st.add_vertex(at + b * v2)
