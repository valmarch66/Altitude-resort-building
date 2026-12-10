class_name BackdropView
extends MeshInstance3D
## Chaîne de montagnes lointaines tout autour du terrain jouable : plus aucun bord de carte visible.
## Anneau basse résolution : l'anneau intérieur reprend exactement les sommets du bord du terrain
## (même altitude, même pas), donc aucune couture ; il s'élève ensuite vers des crêtes lointaines
## de plus en plus pâles et bleutées (perspective atmosphérique).
## Le bord du relief est rendu en mailles doubles (TerrainView : niveau de détail) : l'anneau intérieur
## prend un sommet sur deux du bord (EDGE_STEP), exactement ceux du maillage du relief.
## Budget : environ 17 000 triangles pour 241 × 241 (voir triangle_count()).

## Anneaux proches (un sommet sur EDGE_STEP du bord) puis lointains (1 colonne sur FAR_STEP de plus).
const NEAR_RINGS: Array[float] = [0.0, 30.0, 80.0, 150.0]
const EDGE_STEP: int = 2
const FAR_STEP: int = 2
const FAR_START: float = 230.0
const FAR_END: float = 4300.0
const HAZE: Color = Color(0.70, 0.79, 0.92)         ## couleur d'horizon (bleu pâle, étape 13 : moins gris)
const FOREST_FAR: Color = Color(0.15, 0.24, 0.25)   ## forêts lointaines enneigées (vert-bleu sombre d'affiche)

var _seed: int = 0
var _verts: PackedVector3Array
var _norms: PackedVector3Array
var _colors: PackedColorArray


## Étape 10 : relief lointain propre au site (SiteCatalog "backdrop" ; 1 = site d'origine).
var _h_k: float = 1.0
var _back_k: float = 1.0


func build(hf: Heightfield) -> void:
	_seed = hf.seed_value * 7919 + 17
	var bd: Dictionary = SiteCatalog.backdrop(hf.site_id)
	_h_k = float(bd.get("height", 1.0))
	_back_k = float(bd.get("back", 1.0))
	_verts = PackedVector3Array()
	_norms = PackedVector3Array()
	_colors = PackedColorArray()
	var edge: Array[Vector2i] = _perimeter(hf.size, EDGE_STEP if (hf.size - 1) % EDGE_STEP == 0 else 1)
	var s: float = hf.world_size()
	var centre: Vector2 = Vector2(s, s) * 0.5
	var bases: Array[Vector3] = []   # (x, z, altitude du bord) par colonne
	var dirs: Array[Vector2] = []
	for e: Vector2i in edge:
		var p0: Vector2 = Vector2(e.x * hf.cell, e.y * hf.cell)
		bases.append(Vector3(p0.x, p0.y, hf.height_at_vertex(e.x, e.y)))
		dirs.append((p0 - centre).normalized())
	# Anneaux proches.
	var prev: PackedVector3Array = _ring(bases, dirs, 0.0, 1, s)
	var prev_r: float = 0.0
	for k: int in range(1, NEAR_RINGS.size()):
		var cur: PackedVector3Array = _ring(bases, dirs, NEAR_RINGS[k], 1, s)
		_band(prev, cur, (prev_r + NEAR_RINGS[k]) * 0.5)
		prev = cur
		prev_r = NEAR_RINGS[k]
	# Raccord pleine résolution → résolution réduite, puis anneaux lointains de plus en plus espacés.
	var r: float = FAR_START
	var far: PackedVector3Array = _ring(bases, dirs, r, FAR_STEP, s)
	_stitch(prev, far, (prev_r + r) * 0.5)
	while r < FAR_END:
		var nr: float = minf(r * 1.12 + 40.0, FAR_END)
		var cur2: PackedVector3Array = _ring(bases, dirs, nr, FAR_STEP, s)
		_band(far, cur2, (r + nr) * 0.5)
		far = cur2
		r = nr
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _norms
	arrays[Mesh.ARRAY_COLOR] = _colors
	var am: ArrayMesh = ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(0, TerrainView.make_material())
	mesh = am
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Le décor est immense : on évite qu'il soit écarté par le test de visibilité.
	extra_cull_margin = 2000.0


## Nombre de triangles du décor construit.
func triangle_count() -> int:
	return _verts.size() / 3


## Un anneau à la distance r du bord, une colonne sur `step`.
func _ring(bases: Array[Vector3], dirs: Array[Vector2], r: float, step: int, s: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in range(0, bases.size(), step):
		var b: Vector3 = bases[i]
		var p: Vector2 = Vector2(b.x, b.y) + dirs[i] * r
		var y: float = b.z
		if r > 0.0:
			var w: float = smoothstep(0.0, 1100.0, r)
			y = lerpf(b.z + r * 0.1, _range_height(p, dirs[i], r, s), w)
		out.append(Vector3(p.x, y, p.y))
	return out


## Bande entre deux anneaux de même résolution (fermée en boucle).
func _band(inner: PackedVector3Array, outer: PackedVector3Array, r: float) -> void:
	var n: int = inner.size()
	for i: int in n:
		var i2: int = (i + 1) % n
		var a: Vector3 = inner[i]
		var b: Vector3 = inner[i2]
		var c: Vector3 = outer[i]
		var d: Vector3 = outer[i2]
		if absf(a.y - d.y) <= absf(b.y - c.y):
			_tri(a, d, b, r)
			_tri(a, c, d, r)
		else:
			_tri(a, c, b, r)
			_tri(b, c, d, r)


## Raccord entre un anneau fin (FAR_STEP fois plus de colonnes) et un anneau grossier, sans trou.
func _stitch(fine: PackedVector3Array, coarse: PackedVector3Array, r: float) -> void:
	var m: int = coarse.size()
	var half: int = FAR_STEP / 2
	for j: int in m:
		var o0: Vector3 = coarse[j]
		var o1: Vector3 = coarse[(j + 1) % m]
		for q: int in FAR_STEP:
			var f0: Vector3 = fine[(j * FAR_STEP + q) % fine.size()]
			var f1: Vector3 = fine[(j * FAR_STEP + q + 1) % fine.size()]
			_tri(f0, f1, o0 if q < half else o1, r)
		_tri(fine[(j * FAR_STEP + half) % fine.size()], o1, o0, r)


## Sommets du bord du terrain, dans l'ordre autour de la carte (un par maille).
func _perimeter(n: int, step: int = 1) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x: int in range(0, n - 1, step):
		out.append(Vector2i(x, 0))
	for z: int in range(0, n - 1, step):
		out.append(Vector2i(n - 1, z))
	for x: int in range(n - 1, 0, -step):
		out.append(Vector2i(x, n - 1))
	for z: int in range(n - 1, 0, -step):
		out.append(Vector2i(0, z))
	return out


## Altitude de la chaîne lointaine en p (mètres monde), selon la direction depuis le centre.
func _range_height(p: Vector2, dir: Vector2, r: float, s: float) -> float:
	# Derrière (dir.y < 0) : haute chaîne ; côtés : chaînes moyennes ; devant : la vallée continue.
	var back: float = clampf(-dir.y, 0.0, 1.0)
	var front: float = clampf(dir.y, 0.0, 1.0)
	var base: float = 520.0 + 520.0 * back * _back_k - 260.0 * front
	var amp: float = (900.0 + 500.0 * back * _back_k) * _h_k
	var ridged: float = _ridged(p.x / 2100.0, p.y / 2100.0)
	var broad: float = _noise(p.x / 2600.0, p.y / 2600.0, 5)
	var h: float = base + amp * (ridged - 0.35) + 380.0 * (broad - 0.5)
	# Vallée qui file vers l'avant (sortie de la station), légèrement sinueuse.
	var vx: float = p.x - s * 0.5 - 260.0 * sin(p.y / 900.0)
	var valley: float = smoothstep(0.0, 0.6, front) * (1.0 - smoothstep(180.0, 650.0, absf(vx)))
	valley *= 1.0 - smoothstep(2600.0, 3800.0, r)
	# Devant la station, une large plaine enneigée prolonge la carte (décor : render/props/valley_decor.gd)
	# avant les premières collines : vue de près (outil Village), plus de grands pans de roche grise.
	var plain: float = smoothstep(0.35, 0.75, front) * (1.0 - smoothstep(450.0, 1000.0, r))
	h = lerpf(h, 10.0 + r * 0.02, maxf(valley, plain))
	# Les crêtes les plus lointaines remontent un peu : ligne d'horizon franche.
	h += 260.0 * smoothstep(2200.0, 4000.0, r)
	return maxf(h, 4.0)


func _noise(px: float, pz: float, salt: int) -> float:
	var x0: int = int(floor(px))
	var z0: int = int(floor(pz))
	var tx: float = px - x0
	var tz: float = pz - z0
	tx = tx * tx * (3.0 - 2.0 * tx)
	tz = tz * tz * (3.0 - 2.0 * tz)
	var inv: float = 1.0 / 4294967295.0
	var s: int = _seed + salt
	var v00: float = SimRng.hash2(x0, z0, s) * inv
	var v10: float = SimRng.hash2(x0 + 1, z0, s) * inv
	var v01: float = SimRng.hash2(x0, z0 + 1, s) * inv
	var v11: float = SimRng.hash2(x0 + 1, z0 + 1, s) * inv
	return lerpf(lerpf(v00, v10, tx), lerpf(v01, v11, tx), tz)


func _ridged(px: float, pz: float) -> float:
	var total: float = 0.0
	var amp: float = 0.62
	var freq: float = 1.0
	for octave: int in 2:
		var n: float = 1.0 - absf(_noise(px * freq, pz * freq, 100 + octave * 37) * 2.0 - 1.0)
		total += n * n * amp
		amp *= 0.38
		freq *= 2.3
	return total


func _tri(a: Vector3, b: Vector3, c: Vector3, r: float) -> void:
	var nrm: Vector3 = (c - a).cross(b - a).normalized()
	if nrm.y < 0.0:
		nrm = -nrm
		var t: Vector3 = b
		b = c
		c = t
	var slope: float = rad_to_deg(acos(clampf(nrm.y, -1.0, 1.0)))
	var centre: Vector3 = (a + b + c) / 3.0
	var jitter: float = SimRng.hash2(int(centre.x * 0.7), int(centre.z * 0.7), 9) / 4294967295.0
	# Au loin, la neige tient visuellement sur des pentes plus fortes : sommets enneigés.
	var col: Color = TerrainView.ground_color(slope - 9.0 * smoothstep(100.0, 900.0, r), 0.0, jitter, TerrainView.patch_noise(centre.x, centre.z))
	# Forêts lointaines sur les pentes douces de basse altitude (s'installent loin du bord).
	var forest: float = smoothstep(150.0, 450.0, r) * (1.0 - smoothstep(380.0, 560.0, centre.y))
	forest *= 1.0 - smoothstep(26.0, 36.0, slope)
	forest *= smoothstep(0.35, 0.6, _noise(centre.x / 420.0, centre.z / 420.0, 77))
	if centre.y < 30.0:
		forest = 0.0
	col = col.lerp(FOREST_FAR.lerp(col, jitter * 0.3), forest * 0.85)
	# Perspective atmosphérique : plus pâle et plus bleu vers l'horizon.
	col = col.lerp(HAZE, smoothstep(1100.0, 4300.0, r) * 0.45)   # plaine proche : neige franche
	_verts.append(a)
	_verts.append(b)
	_verts.append(c)
	for j: int in 3:
		_norms.append(nrm)
		_colors.append(col)
