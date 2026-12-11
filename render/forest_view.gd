class_name ForestView
extends Node3D
## Forêt de sapins enneigés low-poly, instanciée en MultiMesh.
## Un seul maillage (tronc + 4 « jupes » coniques coiffées de neige) et un seul matériau :
## la teinte du feuillage et la silhouette (répartition des étages) varient par instance via
## INSTANCE_CUSTOM dans le shader. LOD par arbre : deux MultiMesh (détaillé / simplifié) dont le
## contenu est réparti selon la distance à la caméra, recalculé quand la caméra s'est déplacée.
## Forêt découpée en tuiles (CHUNKS × CHUNKS, chacune ses deux MultiMesh) : les tuiles hors de l'écran
## sont écartées par le moteur (frustum culling) ; une tuile sans arbre détaillé ne dessine qu'une fois.
## Vue station sur iPhone : ~1/3 des arbres dessinés au lieu de tous (budget de triangles mobile).

const MODEL_HEIGHT: float = 10.0
const TREELINE: float = 540.0
## Étape 10 (sites) : limite des arbres du site (hauteur du relief, m) ; TREELINE sur le site d'origine.
var treeline: float = TREELINE
const MAX_SLOPE: float = 33.0
const GRID: float = 9.0             ## pas de la grille de candidats (m)
const LOD_DISTANCE: float = 420.0   ## distance caméra → arbre au-delà de laquelle on simplifie
const LOD_REFRESH: float = 12.0     ## déplacement de caméra (m) qui déclenche un nouveau tri
const ROW_STRIDE: int = 20         ## floats par instance : transform 12 + couleur 4 + données 4
const CHUNKS: int = 6               ## tuiles par côté (frustum culling ; 2 appels de dessin par tuile visible au plus)
const CULL_MARGIN: float = 16.0      ## marge de la boîte d'une tuile : ombres au sol déplacées par le shader
const MAX_DETAILED: int = 700       ## plafond d'arbres détaillés (budget ≤ 150 k triangles pour ~3 000 arbres)
const CLEAR_FADE: float = 18.0      ## lisière douce autour des zones dégagées (m)

## Étape 13 (affiche) : vert sapin profond et bleuté, presque noir sous les branches, neige blanc crème
## en couches épaisses : la silhouette d'affiche (aplats sombres coiffés de blanc).
const FOLIAGE_LIGHT: Color = Color(0.13, 0.29, 0.25)
const FOLIAGE_DARK: Color = Color(0.05, 0.15, 0.15)
const SNOW: Color = Color(0.98, 0.96, 0.91)
const TRUNK: Color = Color(0.30, 0.20, 0.15)
const SHADOW: Color = Color(0.50, 0.53, 0.58)   ## neige à l'ombre (linéaire), éclairée par le seul ciel
const KIND_SHADOW: float = 6.0
const SHADOW_ON: Color = Color(1.0, 1.0, 1.0, 0.0)  ## couleur d'instance : alpha 0 = ombre au sol modelée

const SHADER_CODE: String = """
shader_type spatial;
render_mode cull_back;
uniform vec3 foliage_light : source_color;
uniform vec3 foliage_dark : source_color;
uniform float model_height = 10.0;
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.4);   // vers le soleil (monde)
// Étape 14 : brume de vallée (même dosage que SnowSurface) : les sapins lointains du fond s'y fondent.
uniform float mist = 0.0;
uniform vec3 mist_color : source_color = vec3(0.93, 0.94, 0.97);
uniform float valley_y = 0.0;
uniform float mist_depth = 150.0;

varying float v_shadow;

void vertex() {
	v_shadow = 0.0;
	if (UV.y > 5.5) {
		// Ombre au sol (genre 6) : hexagone construit ici selon le soleil, UV.x = rôle du sommet
		// (0 arrière du pied, 1 et 5 flancs, 2 et 4 milieu, 3 pointe projetée à l'opposé du soleil).
		// Couleur d'instance alpha < 0,5 = ombre demandée (forêt) ; sinon la géométrie est repliée.
		v_shadow = 1.0;
		mat3 b = mat3(MODEL_MATRIX);
		vec3 off = vec3(0.0, -2.0, 0.0);
		if (COLOR.a < 0.5) {
			vec3 sd = normalize(sun_dir);
			float h = model_height * length(b[1]) * 0.8;
			float r = 2.5 * length(b[0]);
			vec2 lv = -sd.xz / max(sd.y, 0.08) * h;
			float l = clamp(length(lv), r * 1.2, h * 3.2);
			vec2 d = length(lv) > 0.001 ? normalize(lv) : vec2(0.0, -1.0);
			vec2 p = vec2(-d.y, d.x);
			float role = UV.x;
			vec2 q = -d * r * 0.55;
			if (role > 0.5 && role < 1.5) q = p * r;
			else if (role < 2.5 && role > 1.5) q = p * r * 0.62 + d * l * 0.55;
			else if (role < 3.5 && role > 2.5) q = d * l;
			else if (role < 4.5 && role > 3.5) q = -p * r * 0.62 + d * l * 0.55;
			else if (role > 4.5) q = -p * r;
			// Pente du sol (INSTANCE_CUSTOM.ba = dh/dx, dh/dz) : l'ombre épouse le versant.
			off = vec3(q.x, dot(INSTANCE_CUSTOM.ba, q) + 0.4 + 0.015 * length(q), q.y);
		}
		VERTEX = inverse(b) * off;
		COLOR.a = 1.0;
	} else {
		COLOR.a = 1.0;
		// UV.x : hauteur normalisée ; UV.y : genre (0 tronc, 1 feuillage, 2 neige).
		float h = UV.x;
		if (h > 0.0) {
			// Silhouette : déplace les étages vers le haut ou le bas selon l'instance.
			VERTEX.y += (pow(h, INSTANCE_CUSTOM.g) - h) * model_height;
		}
		float r = INSTANCE_CUSTOM.r;
		// Teinte : du vert sapin clair au vert bleuté sombre, légère dérive chaude ou froide par arbre.
		vec3 fol = mix(foliage_light, foliage_dark, r);
		float hue = fract(r * 13.7);
		fol *= mix(vec3(1.06, 1.04, 0.90), vec3(0.94, 0.98, 1.08), hue);
		// Plus sombre en bas de l'arbre (sous les étages), plus clair vers la cime.
		fol *= 0.62 + 0.5 * clamp(h * 1.1, 0.0, 1.0);
		if (UV.y > 0.5 && UV.y < 1.5) {
			COLOR.rgb *= fol;
		} else if (UV.y > 1.5 && UV.y < 2.5) {
			// Neige sur les branches : chargée (affiche), un peu moins sur certains arbres.
			float snowy = fract(r * 7.31 + 0.2);
			COLOR.rgb = mix(fol * 2.2, COLOR.rgb, 0.72 + 0.28 * snowy);
		}
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	if (mist > 0.001) {
		vec3 v_wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float mh = 1.0 - smoothstep(valley_y + mist_depth * 0.15, valley_y + mist_depth * 0.8, v_wpos.y);
		float md = smoothstep(280.0, 950.0, length(v_wpos - CAMERA_POSITION_WORLD));
		ALBEDO = mix(ALBEDO, mist_color, clamp(mist * mh * md * 0.8, 0.0, 0.8));
	}
	ROUGHNESS = 0.92;
	SPECULAR = v_shadow > 0.5 ? 0.0 : 0.25;
}

void light() {
	// Lambert ; l'ombre au sol ne reçoit que la lumière du ciel (bleutée, jamais noire).
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR / PI * (1.0 - v_shadow);
}
"""

## Positions (monde) d'arbres en lisière, utiles pour placer rochers et détails.
var edge_points: PackedVector3Array = PackedVector3Array()
var tree_count: int = 0
var lod_distance: float = LOD_DISTANCE
var near_count: int = 0             ## arbres actuellement en version détaillée

var _nearest_dist: float = 0.0    ## distance caméra → arbre le plus proche au dernier tri
var _rows: PackedFloat32Array = PackedFloat32Array()   ## tampon MultiMesh de référence (tous les arbres)
var _origins: PackedVector3Array = PackedVector3Array()
var _xforms: Array[Transform3D] = []  ## transformations et données d'instance (remplissage sans tampon, headless)
var _customs: Array[Color] = []
var _chunks: Array[Dictionary] = []   ## {idx: indices d'arbres, near: détaillés envoyés, high/low: MultiMesh}
var _near_mask: PackedByteArray = PackedByteArray()
var _last_cam: Vector3 = Vector3(INF, INF, INF)
var _world_size: float = 0.0
var _mask_dirty: bool = false
const FLOOR_MASK_RES: int = 192      ## étape 14 : résolution du masque du sous-bois (≈ 15 m par texel)

static var _shared_material: ShaderMaterial
static var _shared_meshes: Dictionary = {}


## Zones dégagées par défaut : domaine skiable et village fournis par le relief s'il les expose
## (ski_area_rect / village_rect), sinon combe centrale et fond de vallée (ancien comportement).
static func default_keep_clear(hf: Heightfield) -> Array[Rect2]:
	var s: float = hf.world_size()
	var out: Array[Rect2] = []
	if hf.has_method("ski_area_rect") and hf.has_method("village_rect"):
		out.append(hf.call("ski_area_rect") as Rect2)
		out.append((hf.call("village_rect") as Rect2).grow(10.0))
		return out
	out.append(Rect2(s * 0.42, 0.0, s * 0.20, s * 0.85))
	out.append(Rect2(0.0, s * 0.9, s, s * 0.1))
	return out


## Construit la forêt ; renvoie le nombre d'arbres. `keep_clear` : rectangles (x, z en mètres)
## où aucun arbre ne pousse (vide = zones par défaut).
func build(hf: Heightfield, seed_value: int, max_trees: int = 3000, keep_clear: Array[Rect2] = []) -> int:
	var clear: Array[Rect2] = keep_clear if not keep_clear.is_empty() else default_keep_clear(hf)
	var s: float = hf.world_size()
	_world_size = s
	# Étape 14 : fond de vallée (brume du matin) : point le plus bas du relief, épaisseur ∝ limite des arbres.
	var floor_y: float = INF
	for vz: int in 33:
		for vx: int in 33:
			floor_y = minf(floor_y, hf.height_at(s * (0.02 + 0.96 * vx / 32.0), s * (0.02 + 0.96 * vz / 32.0)))
	if is_inside_tree():
		SnowSurface.set_valley(floor_y, maxf(70.0, treeline * 0.28))
	var n: int = int(s / GRID)
	# 1) Champ de densité « brut » par case (bosquets) et facteurs de terrain.
	var dens: PackedFloat32Array = PackedFloat32Array()
	var fade: PackedFloat32Array = PackedFloat32Array()
	var pos: PackedVector3Array = PackedVector3Array()
	for gz: int in n:
		for gx: int in n:
			var jx: float = float(SimRng.hash2(gx, gz, seed_value)) / 4294967295.0
			var jz: float = float(SimRng.hash2(gz, gx, seed_value + 5)) / 4294967295.0
			var x: float = (gx + 0.15 + jx * 0.7) * GRID
			var z: float = (gz + 0.15 + jz * 0.7) * GRID
			if x < 4.0 or z < 4.0 or x > s - 4.0 or z > s - 4.0:
				continue
			var slope: float = hf.slope_deg(x, z)
			if slope > MAX_SLOPE:
				continue
			var y: float = hf.height_at(x, z)
			var line: float = treeline + (vnoise(x / 90.0, z / 90.0, seed_value + 41) - 0.5) * 90.0
			var alt_f: float = clampf((line - y) / 130.0, 0.0, 1.0)
			if alt_f <= 0.0:
				continue
			# Lisière irrégulière : la forêt recule de 0 à 35 m selon un bruit (jamais dans la zone).
			var cf: float = _clear_factor(clear, x, z, vnoise(x / 55.0, z / 55.0, seed_value + 3) * 35.0)
			if cf <= 0.0:
				continue
			var slope_f: float = clampf((MAX_SLOPE - slope) / 7.0, 0.0, 1.0)
			# Massifs larges + bosquets + détail ; les bas de versants sont plus boisés.
			var d: float = vnoise(x / 260.0, z / 260.0, seed_value) * 0.55 \
				+ vnoise(x / 80.0, z / 80.0, seed_value + 17) * 0.30 \
				+ vnoise(x / 26.0, z / 26.0, seed_value + 29) * 0.15 \
				+ clampf((treeline - y) / treeline, 0.0, 1.0) * 0.18
			dens.append(d)
			fade.append(sqrt(alt_f) * slope_f * cf)
			pos.append(Vector3(x, y, z))
	# 2) Seuil ajusté par dichotomie pour viser max_trees : forêts denses, clairières nettes.
	var lo: float = 0.0
	var hi: float = 1.0
	for it: int in 16:
		var mid: float = (lo + hi) * 0.5
		var total: float = 0.0
		for i: int in dens.size():
			total += _prob(dens[i], fade[i], mid)
		if total > float(max_trees) * 0.96:
			lo = mid
		else:
			hi = mid
	var thr: float = hi
	# 3) Tirage, taille et variante.
	var rng: SimRng = SimRng.new(seed_value)
	var transforms: Array[Transform3D] = []
	var customs: Array[Color] = []
	edge_points = PackedVector3Array()
	for i: int in dens.size():
		var p: float = _prob(dens[i], fade[i], thr)
		var r: float = rng.next_float()
		if r >= p or transforms.size() >= max_trees:
			continue
		var at: Vector3 = pos[i]
		var interior: float = clampf((dens[i] - thr) / 0.25, 0.0, 1.0)
		# Étape 9 : tailles plus variées (jeunes sapins en lisière, vieux sujets au cœur des massifs).
		var size: float = lerpf(0.95, 1.95, interior) * lerpf(0.6, 1.0, fade[i]) * rng.range_float(0.62, 1.3)
		if rng.next_float() < 0.12:
			size *= 0.55
		var variant: int = rng.range_int(0, 2)
		var sx: float = size
		var sy: float = size
		var gamma: float = 1.0
		match variant:
			0:  # sapin classique
				gamma = rng.range_float(0.95, 1.05)
			1:  # épicéa élancé (colonne fine des affiches)
				sx *= 0.68
				sy *= 1.22
				gamma = rng.range_float(1.08, 1.2)
			_:  # trapu, étages bas
				sx *= 1.08
				sy *= 0.86
				gamma = rng.range_float(0.82, 0.92)
		var basis: Basis = Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3(sx, sy, sx))
		var slope_here: float = hf.slope_deg(at.x, at.z)
		transforms.append(Transform3D(basis, at + Vector3(0.0, -0.25 - slope_here * 0.02 * size, 0.0)))
		# Pente du sol au pied (dh/dx, dh/dz) : l'ombre au sol du shader épouse le versant.
		var gx: float = (hf.height_at(at.x + 3.0, at.z) - hf.height_at(at.x - 3.0, at.z)) / 6.0
		var gz: float = (hf.height_at(at.x, at.z + 3.0) - hf.height_at(at.x, at.z - 3.0)) / 6.0
		customs.append(Color(clampf(rng.next_float() * 0.8 + (1.0 - interior) * 0.2, 0.0, 1.0), gamma, gx, gz))
		if p < 0.55 and p > 0.08:
			edge_points.append(at)
	tree_count = transforms.size()
	_build_chunks(transforms, customs)
	return tree_count


const EDGE_MAX: int = 1500          ## plafond d'arbres de lisière ajoutés (budget de triangles)
const EDGE_STEP: float = 6.5        ## pas le long d'un couloir (m)
const EDGE_ROW: float = 6.0         ## écart entre rangées de lisière (m)
const EDGE_CELL: float = 5.0        ## maille de la grille « interdit » (couloirs, zones)
var edge_tree_count: int = 0


## Étape 10 : lisières denses le long des couloirs skiables. Plante 2 à 3 rangées de sapins serrés de
## part et d'autre de chaque tracé de `paths`, à partir de `inner` m de l'axe, avec quelques trouées
## naturelles. Jamais à moins de `inner` - 2 m d'un tracé de `blockers` (pistes), à moins de 11 m d'une
## ligne de `lines` (câbles, pylônes), à 32 m d'une gare, ni dans `no_rects` ; respecte la limite des
## arbres et la pente. Renvoie le nombre d'arbres ajoutés.
## Étape 12 (largeur variable) : si `halfs` est donné (demi-largeur par échantillon de chaque tracé),
## `inner` devient une marge ajoutée à la demi-largeur locale : la lisière serre les passages étroits.
## `blocker_halfs` : demi-largeur par échantillon de chaque tracé de `blockers` (même convention).
func plant_edges(hf: Heightfield, paths: Array[PackedVector3Array], inner: float,
		blockers: Array[PackedVector3Array], lines: Array[PackedVector3Array], no_rects: Array[Rect2],
		seed_value: int, halfs: Array[PackedFloat32Array] = [], blocker_halfs: Array[PackedFloat32Array] = []) -> int:
	if edge_tree_count >= EDGE_MAX or paths.is_empty():
		return 0
	var banned: Dictionary = {}
	for bi: int in blockers.size():
		if bi < blocker_halfs.size() and not blocker_halfs[bi].is_empty():
			_ban_path_var(banned, blockers[bi], blocker_halfs[bi], inner - 2.0)
		else:
			_ban_path(banned, blockers[bi], inner - 2.0)
	for l: PackedVector3Array in lines:
		_ban_path(banned, l, 11.0)
		if not l.is_empty():
			_ban_disc(banned, Vector2(l[0].x, l[0].z), 32.0)
			_ban_disc(banned, Vector2(l[l.size() - 1].x, l[l.size() - 1].z), 32.0)
	var occupied: Dictionary = {}
	for o: Vector3 in _origins:
		occupied[Vector2i(floori(o.x / 4.0), floori(o.z / 4.0))] = true
	var s: float = hf.world_size()
	var rng: SimRng = SimRng.new(seed_value)
	var xf: Array[Transform3D] = _xforms.duplicate()
	var cu: Array[Color] = _customs.duplicate()
	var added: int = 0
	for path_i: int in paths.size():
		var path: PackedVector3Array = paths[path_i]
		var ph: PackedFloat32Array = halfs[path_i] if path_i < halfs.size() else PackedFloat32Array()
		if path.size() < 2:
			continue
		var walked: float = 0.0
		var total: float = 0.0
		for i: int in range(1, path.size()):
			total += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
		var next_at: float = 28.0
		for i: int in range(1, path.size()):
			var a: Vector2 = Vector2(path[i - 1].x, path[i - 1].z)
			var b: Vector2 = Vector2(path[i].x, path[i].z)
			var seg: float = a.distance_to(b)
			if seg < 0.01:
				continue
			var dir: Vector2 = (b - a) / seg
			var nrm: Vector2 = Vector2(-dir.y, dir.x)
			while next_at <= walked + seg and next_at < total - 28.0:
				var c: Vector2 = a + dir * (next_at - walked)
				for side: int in [-1, 1]:
					for row: int in 3:
						# Trouées naturelles et rangées extérieures plus clairsemées.
						var gap: float = vnoise(next_at / 45.0, float(side * 3 + row) * 1.7, seed_value + 7)
						if gap < 0.2 or rng.next_float() > [0.95, 0.8, 0.45][row]:
							continue
						# Lisière naturelle : la limite ondule lentement (±2,5 m), jamais tirée au cordeau.
						var meander: float = (vnoise(next_at / 70.0, float(side) * 5.3, seed_value + 13) - 0.5) * 5.0 if not ph.is_empty() else 0.0
						var local: float = inner + (ph[mini(i, ph.size() - 1)] if not ph.is_empty() else 0.0)
						var off: float = local + meander + row * EDGE_ROW + rng.range_float(-1.0, 2.2)
						var q: Vector2 = c + nrm * (off * side) + dir * rng.range_float(-2.6, 2.6)
						if q.x < 4.0 or q.y < 4.0 or q.x > s - 4.0 or q.y > s - 4.0:
							continue
						if banned.has(Vector2i(floori(q.x / EDGE_CELL), floori(q.y / EDGE_CELL))):
							continue
						var key: Vector2i = Vector2i(floori(q.x / 4.0), floori(q.y / 4.0))
						if occupied.has(key) or _in_rects(no_rects, q):
							continue
						var y: float = hf.height_at(q.x, q.y)
						var line_y: float = TREELINE + (vnoise(q.x / 90.0, q.y / 90.0, seed_value + 41) - 0.5) * 90.0
						var alt_f: float = clampf((line_y - y) / 130.0, 0.0, 1.0)
						if alt_f <= 0.05 or hf.slope_deg(q.x, q.y) > MAX_SLOPE + 4.0:
							continue
						occupied[key] = true
						var size: float = lerpf(0.8, 1.35, float(row) / 2.0) * lerpf(0.65, 1.0, sqrt(alt_f)) * rng.range_float(0.8, 1.2)
						var variant: int = rng.range_int(0, 2)
						var sx: float = size * (0.76 if variant == 1 else (1.08 if variant == 2 else 1.0))
						var sy: float = size * (1.16 if variant == 1 else (0.86 if variant == 2 else 1.0))
						var gamma: float = [1.0, 1.14, 0.87][variant] * rng.range_float(0.96, 1.04)
						var at: Vector3 = Vector3(q.x, y, q.y)
						var slope_here: float = hf.slope_deg(q.x, q.y)
						var basis: Basis = Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3(sx, sy, sx))
						xf.append(Transform3D(basis, at + Vector3(0.0, -0.25 - slope_here * 0.02 * size, 0.0)))
						var gx: float = (hf.height_at(q.x + 3.0, q.y) - hf.height_at(q.x - 3.0, q.y)) / 6.0
						var gz: float = (hf.height_at(q.x, q.y + 3.0) - hf.height_at(q.x, q.y - 3.0)) / 6.0
						cu.append(Color(rng.next_float() * 0.8 + 0.1, gamma, gx, gz))
						if row == 2:
							edge_points.append(at)
						added += 1
						if edge_tree_count + added >= EDGE_MAX:
							break
				next_at += EDGE_STEP
				if edge_tree_count + added >= EDGE_MAX:
					break
			walked += seg
			if edge_tree_count + added >= EDGE_MAX:
				break
	if added > 0:
		edge_tree_count += added
		_build_chunks(xf, cu)
		tree_count = _origins.size()
	return added


static func _ban_path(banned: Dictionary, path: PackedVector3Array, r: float) -> void:
	for i: int in path.size():
		var a: Vector2 = Vector2(path[i].x, path[i].z)
		var b: Vector2 = a if i == path.size() - 1 else Vector2(path[i + 1].x, path[i + 1].z)
		var n: int = maxi(1, ceili(a.distance_to(b) / (EDGE_CELL * 0.8)))
		for k: int in n:
			_ban_disc(banned, a.lerp(b, float(k) / float(n)), r)


## Comme _ban_path, rayon = demi-largeur locale (`hs`, par échantillon) + `margin`.
static func _ban_path_var(banned: Dictionary, path: PackedVector3Array, hs: PackedFloat32Array, margin: float) -> void:
	for i: int in path.size():
		var a: Vector2 = Vector2(path[i].x, path[i].z)
		var b: Vector2 = a if i == path.size() - 1 else Vector2(path[i + 1].x, path[i + 1].z)
		var n: int = maxi(1, ceili(a.distance_to(b) / (EDGE_CELL * 0.8)))
		var r0: float = hs[mini(i, hs.size() - 1)] + margin
		var r1: float = hs[mini(i + 1, hs.size() - 1)] + margin
		for k: int in n:
			var t: float = float(k) / float(n)
			_ban_disc(banned, a.lerp(b, t), lerpf(r0, r1, t))


static func _ban_disc(banned: Dictionary, c: Vector2, r: float) -> void:
	var rc: int = ceili(r / EDGE_CELL) + 1
	var cx: int = floori(c.x / EDGE_CELL)
	var cz: int = floori(c.y / EDGE_CELL)
	for dz: int in range(-rc, rc + 1):
		for dx: int in range(-rc, rc + 1):
			# Cellule interdite dès que son point le plus proche du centre est dans le disque.
			var px: float = clampf(c.x, (cx + dx) * EDGE_CELL, (cx + dx + 1) * EDGE_CELL)
			var pz: float = clampf(c.y, (cz + dz) * EDGE_CELL, (cz + dz + 1) * EDGE_CELL)
			if (px - c.x) * (px - c.x) + (pz - c.y) * (pz - c.y) < r * r:
				banned[Vector2i(cx + dx, cz + dz)] = true


static func _in_rects(rects: Array[Rect2], q: Vector2) -> bool:
	for r: Rect2 in rects:
		if r.has_point(q):
			return true
	return false


static func _prob(d: float, f: float, thr: float) -> float:
	var t: float = clampf((d - thr) / 0.12, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	# Quelques arbres isolés hors des bosquets.
	return (t * 0.99 + 0.004) * f


static func _clear_factor(rects: Array[Rect2], x: float, z: float, recede: float = 0.0) -> float:
	var f: float = 1.0
	for r: Rect2 in rects:
		var dx: float = maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
		var dz: float = maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
		if dx == 0.0 and dz == 0.0:
			return 0.0
		var d: float = sqrt(dx * dx + dz * dz) - recede
		f = minf(f, clampf(d / CLEAR_FADE, 0.0, 1.0))
	return f


## Bruit de valeur déterministe (entiers hachés), 0..1.
static func vnoise(px: float, pz: float, s: int) -> float:
	var x0: int = int(floor(px))
	var z0: int = int(floor(pz))
	var tx: float = px - x0
	var tz: float = pz - z0
	tx = tx * tx * (3.0 - 2.0 * tx)
	tz = tz * tz * (3.0 - 2.0 * tz)
	var inv: float = 1.0 / 4294967295.0
	var a: float = SimRng.hash2(x0, z0, s) * inv
	var b: float = SimRng.hash2(x0 + 1, z0, s) * inv
	var c: float = SimRng.hash2(x0, z0 + 1, s) * inv
	var d: float = SimRng.hash2(x0 + 1, z0 + 1, s) * inv
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


func _build_chunks(transforms: Array[Transform3D], customs: Array[Color]) -> void:
	_xforms = transforms.duplicate()
	_customs = customs.duplicate()
	_rows = PackedFloat32Array()
	_origins = PackedVector3Array()
	if not transforms.is_empty():
		# Tampon de référence construit via l'API (format garanti) : lignes recopiées ensuite par tuile.
		var ref: MultiMesh = _new_mm(tree_mesh(true), transforms.size())
		for i: int in transforms.size():
			ref.set_instance_transform(i, transforms[i])
			ref.set_instance_color(i, SHADOW_ON)
			ref.set_instance_custom_data(i, customs[i])
			_origins.append(transforms[i].origin)
		_rows = ref.buffer
	_assign_chunks()


## (Re)crée les tuiles d'après _origins : tous les arbres en version simplifiée, tri LOD à l'image suivante.
func _assign_chunks() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_chunks.clear()
	near_count = 0
	_near_mask = PackedByteArray()
	_near_mask.resize(_origins.size())
	_last_cam = Vector3(INF, INF, INF)
	_mask_dirty = true
	if _origins.is_empty():
		return
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	for o: Vector3 in _origins:
		lo = Vector2(minf(lo.x, o.x), minf(lo.y, o.z))
		hi = Vector2(maxf(hi.x, o.x), maxf(hi.y, o.z))
	var cell: Vector2 = ((hi - lo) / float(CHUNKS)).max(Vector2.ONE)
	var groups: Array[PackedInt32Array] = []
	groups.resize(CHUNKS * CHUNKS)
	for i: int in _origins.size():
		var cx: int = clampi(int((_origins[i].x - lo.x) / cell.x), 0, CHUNKS - 1)
		var cz: int = clampi(int((_origins[i].z - lo.y) / cell.y), 0, CHUNKS - 1)
		groups[cz * CHUNKS + cx].append(i)
	for g: PackedInt32Array in groups:
		if g.is_empty():
			continue
		var c: Dictionary = {"idx": g, "near": PackedInt32Array(),
			"high": _new_mm(tree_mesh(true), g.size()), "low": _new_mm(tree_mesh(false), g.size())}
		for key: String in ["high", "low"]:
			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.multimesh = c[key]
			mmi.extra_cull_margin = CULL_MARGIN
			# Ombres au sol modelées dans le maillage (tous les arbres, proches comme lointains, même
			# direction que le soleil) : aucune passe d'ombre pour la forêt (budget de primitives mobile).
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			c[key + "_node"] = mmi
		_chunks.append(c)
		_fill_chunk(c, PackedInt32Array())


## Remplit les deux MultiMesh d'une tuile : `near` (indices globaux) en détaillé, le reste en simplifié.
## Tampons ordonnés (proches puis lointains / lointains puis proches) + nombre d'instances visibles.
func _fill_chunk(c: Dictionary, near: PackedInt32Array) -> void:
	var idx: PackedInt32Array = c["idx"]
	var far: PackedInt32Array = PackedInt32Array()
	for i: int in idx:
		if _near_mask[i] == 0:
			far.append(i)
	var high: MultiMesh = c["high"]
	var low: MultiMesh = c["low"]
	var order_high: PackedInt32Array = near.duplicate()
	order_high.append_array(far)
	var order_low: PackedInt32Array = far.duplicate()
	order_low.append_array(near)
	_write(high, order_high)
	_write(low, order_low)
	high.visible_instance_count = near.size()
	low.visible_instance_count = far.size()
	(c["high_node"] as Node3D).visible = near.size() > 0
	(c["low_node"] as Node3D).visible = far.size() > 0
	c["near"] = near


func _write(mm: MultiMesh, order: PackedInt32Array) -> void:
	if _rows.size() >= _origins.size() * ROW_STRIDE and _rows.size() > 0:
		var buf: PackedFloat32Array = PackedFloat32Array()
		for i: int in order:
			buf.append_array(_rows.slice(i * ROW_STRIDE, (i + 1) * ROW_STRIDE))
		mm.buffer = buf
		return
	# Rendu headless : le serveur ne renvoie pas de tampon ; on remplit via l'API.
	for k: int in order.size():
		mm.set_instance_transform(k, _xforms[order[k]])
		mm.set_instance_color(k, SHADOW_ON)
		mm.set_instance_custom_data(k, _customs[order[k]])


## Nombre d'instances de toutes les tuiles (version simplifiée) : égal à tree_count (tests).
func instance_total() -> int:
	var n: int = 0
	for c: Dictionary in _chunks:
		n += (c["low"] as MultiMesh).instance_count
	return n


## Nombre de tuiles (tests, banc de mesure).
func chunk_count() -> int:
	return _chunks.size()


static func _new_mm(mesh: ArrayMesh, count: int) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true  # requis : sans couleurs, COLOR arrive à zéro en Compatibility
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	return mm


func _process(_delta: float) -> void:
	if _mask_dirty:
		_publish_floor_mask()
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		update_lod(cam.global_position)


## Étape 14 : masque du sous-bois publié au relief (SnowSurface) : densité d'arbres par texel, adoucie
## (un flou 3×3) ; recalculé une fois après chaque changement (construction, couloirs dégagés).
func _publish_floor_mask() -> void:
	_mask_dirty = false
	if _world_size <= 0.0 or not is_inside_tree():
		return
	var n: int = FLOOR_MASK_RES
	var acc: PackedFloat32Array = PackedFloat32Array()
	acc.resize(n * n)
	var k: float = float(n) / _world_size
	for o: Vector3 in _origins:
		var ix: int = int(o.x * k)
		var iz: int = int(o.z * k)
		if ix >= 0 and iz >= 0 and ix < n and iz < n:
			acc[iz * n + ix] += 1.0
	for pass_i: int in 1:
		var b: PackedFloat32Array = PackedFloat32Array()
		b.resize(n * n)
		for z: int in n:
			for x: int in n:
				var t: float = 0.0
				for dz: int in range(-1, 2):
					for dx: int in range(-1, 2):
						t += acc[clampi(z + dz, 0, n - 1) * n + clampi(x + dx, 0, n - 1)]
				b[z * n + x] = t / 9.0
		acc = b
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(n * n)
	for i: int in n * n:
		bytes[i] = int(clampf(acc[i] / 1.8, 0.0, 1.0) * 255.0)
	var img: Image = Image.create_from_data(n, n, false, Image.FORMAT_L8, bytes)
	SnowSurface.set_forest_mask(ImageTexture.create_from_image(img), _world_size)


## Répartit les arbres entre version détaillée et simplifiée selon `cam_pos` (repère monde).
## Le tri n'est relancé qu'après un déplacement proportionnel à la distance de vue, et les tampons
## ne sont renvoyés au GPU que si la répartition a réellement changé.
func update_lod(cam_pos: Vector3, force: bool = false) -> void:
	# Sans tampon (rendu headless) ou sans arbre, il n'y a rien à répartir.
	if _chunks.is_empty() or _origins.is_empty() or _rows.size() < _origins.size() * ROW_STRIDE:
		return
	var local_cam: Vector3 = global_transform.affine_inverse() * cam_pos
	var refresh: float = maxf(LOD_REFRESH, _nearest_dist * 0.1)
	if not force and local_cam.distance_squared_to(_last_cam) < refresh * refresh:
		return
	_last_cam = local_cam
	var n: int = _origins.size()
	var d2: float = lod_distance * lod_distance
	var dists: PackedFloat32Array = PackedFloat32Array()
	dists.resize(n)
	var nearest: float = INF
	for i: int in n:
		dists[i] = _origins[i].distance_squared_to(local_cam)
		nearest = minf(nearest, dists[i])
	_nearest_dist = sqrt(nearest)
	if n > MAX_DETAILED and nearest <= d2:
		# Si trop d'arbres sont proches, on resserre la distance au N-ième plus proche.
		var sorted: PackedFloat32Array = dists.duplicate()
		sorted.sort()
		d2 = minf(d2, sorted[MAX_DETAILED - 1])
	var total: int = 0
	for i: int in n:
		_near_mask[i] = 1 if dists[i] <= d2 else 0
		total += _near_mask[i]
	near_count = total
	for c: Dictionary in _chunks:
		var near: PackedInt32Array = PackedInt32Array()
		for i: int in (c["idx"] as PackedInt32Array):
			if _near_mask[i] == 1:
				near.append(i)
		if force or near != (c["near"] as PackedInt32Array):
			_fill_chunk(c, near)


## Matériau partagé des sapins (utilisable par d'autres vues, ex. le hameau).
static func tree_material() -> ShaderMaterial:
	if _shared_material == null:
		var sh: Shader = Shader.new()
		sh.code = SHADER_CODE
		_shared_material = ShaderMaterial.new()
		_shared_material.shader = sh
		_shared_material.set_shader_parameter("foliage_light", FOLIAGE_LIGHT)
		_shared_material.set_shader_parameter("foliage_dark", FOLIAGE_DARK)
		_shared_material.set_shader_parameter("model_height", MODEL_HEIGHT)
	return _shared_material


## Direction monde vers le soleil (Atmosphere.set_hour) : oriente les ombres au sol des sapins.
static func set_sun(to_sun: Vector3) -> void:
	tree_material().set_shader_parameter("sun_dir", to_sun.normalized())


## Maillage de sapin (hauteur MODEL_HEIGHT à l'échelle 1). detailed = proche, sinon simplifié.
static func tree_mesh(detailed: bool) -> ArrayMesh:
	if _shared_meshes.has(detailed):
		return _shared_meshes[detailed]
	var k: MeshKit = MeshKit.new()
	if detailed:
		# Étape 13 : silhouette élancée d'affiche, cinq strates de branches chargées de neige qui
		# rétrécissent vers une cime fine (même budget : moins de segments par strate).
		_trunk(k, 5, 0.28, 0.16, -0.8, 2.2)
		# base, sommet, rayon, segments, décalage du centre
		_tier(k, 0.9, 3.7, 2.55, 8, Vector2(0.10, -0.06), 0.0, true, true)
		_tier(k, 2.7, 5.4, 2.05, 7, Vector2(-0.12, 0.08), 0.4, true, false)
		_tier(k, 4.4, 7.0, 1.55, 6, Vector2(0.07, 0.10), 0.9, true, false)
		_tier(k, 6.1, 8.6, 1.05, 6, Vector2(-0.05, -0.05), 1.3, true, false)
		_tier(k, 7.8, 10.4, 0.55, 4, Vector2(0.0, 0.0), 0.2, false, false)
	else:
		# Loin : silhouettes pleines, sombres en bas et coiffées de blanc (masse lisible à l'affiche).
		_tier(k, 1.0, 5.6, 2.6, 6, Vector2.ZERO, 0.0, true, false)
		_tier(k, 4.2, 10.3, 1.6, 5, Vector2.ZERO, 0.5, false, false)
	_ground_shadow(k)
	var m: ArrayMesh = k.commit()
	m.surface_set_material(0, tree_material())
	_shared_meshes[detailed] = m
	return m


## Ombre au sol : 6 sommets (rôles 0..5 dans UV.x), 4 triangles ; positions recalculées par le shader
## selon le soleil. Les positions ci-dessous sont celles d'un soleil au sud (+Z) : même sens de rotation.
static func _ground_shadow(k: MeshKit) -> void:
	var pts: Array[Vector3] = [Vector3(0.0, 0.0, 1.4), Vector3(2.5, 0.0, 0.0), Vector3(1.55, 0.0, -5.0),
		Vector3(0.0, 0.0, -9.0), Vector3(-1.55, 0.0, -5.0), Vector3(-2.5, 0.0, 0.0)]
	for i: int in range(1, 5):
		k.tri(pts[0], pts[i], pts[i + 1], SHADOW, KIND_SHADOW, Vector3.UP, 0.0, float(i), float(i + 1))


static func _trunk(k: MeshKit, segs: int, r0: float, r1: float, y0: float, y1: float) -> void:
	for i: int in segs:
		var a0: float = TAU * i / segs
		var a1: float = TAU * (i + 1) / segs
		var p0: Vector3 = Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p1: Vector3 = Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var q0: Vector3 = Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		var q1: Vector3 = Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		var out: Vector3 = Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		var col: Color = MeshKit.jitter(TRUNK, i, 0.12)
		k.tri(p0, p1, q1, col, MeshKit.KIND_PLAIN, out, 0.0, 0.0, 0.0)
		k.tri(p0, q1, q0, col, MeshKit.KIND_PLAIN, out, 0.0, 0.0, 0.0)


## Un étage : jupe verte dentelée (pointes de branches tombantes) puis calotte de neige
## légèrement débordante (épaisseur visible).
static func _tier(k: MeshKit, yb: float, yt: float, r: float, segs: int, off: Vector2, phase: float, jagged: bool, underside: bool) -> void:
	var hgt: float = yt - yb
	# Part verte de la strate (le reste est la calotte de neige) : étape 13, neige plus couvrante.
	var f: float = 0.24 if jagged else 0.42
	var c0: Vector3 = Vector3(off.x * r, 0.0, off.y * r)
	var apex: Vector3 = Vector3(c0.x * 0.4, yt, c0.z * 0.4)
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	var snow: Array[Vector3] = []
	for i: int in segs:
		var a: float = phase + TAU * i / segs
		var dir: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var tip: bool = (i % 2 == 0) or not jagged
		var rr: float = r if tip else r * 0.72
		var yy: float = yb - 0.45 if tip else yb + 0.25
		ring0.append(c0 + dir * rr + Vector3(0.0, yy, 0.0))
		var y1: float = yb + hgt * f
		var r1: float = r * (1.0 - f)
		var cm: Vector3 = c0.lerp(apex * Vector3(1, 0, 1), f)
		ring1.append(cm + dir * r1 * (0.97 if tip else 0.88) + Vector3(0.0, y1 + (0.0 if tip else 0.12), 0.0))
		# Rebord de neige : un peu plus large et plus bas que la jupe (débord moelleux).
		var drip: float = -0.38 if tip else 0.02
		snow.append(cm + dir * r1 * (1.12 if tip else 0.94) + Vector3(0.0, y1 + drip, 0.0))
	for i: int in segs:
		var j: int = (i + 1) % segs
		var shade: float = 0.86 + 0.2 * (float(SimRng.hash2(i, int(yb * 10.0), 77)) / 4294967295.0)
		var col: Color = Color(shade, shade, shade)
		var a0: Vector3 = ring0[i]
		var a1: Vector3 = ring0[j]
		var b0: Vector3 = ring1[i]
		var b1: Vector3 = ring1[j]
		var mid: Vector3 = (a0 + a1 + b0 + b1) * 0.25
		var out: Vector3 = mid - Vector3(c0.x, mid.y - 0.6, c0.z)
		k.tri(a0, a1, b1, col, MeshKit.KIND_TINT, out, a0.y / MODEL_HEIGHT, a1.y / MODEL_HEIGHT, b1.y / MODEL_HEIGHT)
		k.tri(a0, b1, b0, col * 0.94, MeshKit.KIND_TINT, out, a0.y / MODEL_HEIGHT, b1.y / MODEL_HEIGHT, b0.y / MODEL_HEIGHT)
		var sc: Color = MeshKit.jitter(SNOW, i * 13 + int(yb * 7.0), 0.03)
		var s0: Vector3 = snow[i]
		var s1: Vector3 = snow[j]
		var sout: Vector3 = (s0 + s1 + apex) / 3.0 - Vector3(c0.x, yb, c0.z)
		k.tri(s0, s1, apex, sc, MeshKit.KIND_SNOW, sout, s0.y / MODEL_HEIGHT, s1.y / MODEL_HEIGHT, apex.y / MODEL_HEIGHT)
		if underside:
			var u: Vector3 = Vector3(c0.x, yb + 0.9, c0.z)
			k.tri(a0, a1, u, Color(0.55, 0.55, 0.55), MeshKit.KIND_TINT, Vector3.DOWN, a0.y / MODEL_HEIGHT, a1.y / MODEL_HEIGHT, u.y / MODEL_HEIGHT)


## Dégage un couloir (piste) : retire les arbres dont le pied est à moins de `half_width` mètres
## (plan xz, repère local de la forêt) de la polyligne `path`. Met à jour les tampons MultiMesh et le
## LOD (nouveau tri à la prochaine image). Fonctionne aussi en headless (tampon vide). Renvoie le
## nombre d'arbres retirés.
func clear_corridor(path: PackedVector3Array, half_width: float) -> int:
	if _origins.is_empty() or path.is_empty() or _chunks.is_empty():
		return 0
	var keep: PackedInt32Array = PackedInt32Array()
	var removed: int = 0
	var box: Rect2 = _path_rect(path, half_width)
	for i: int in _origins.size():
		if box.has_point(Vector2(_origins[i].x, _origins[i].z)) and corridor_distance(path, _origins[i].x, _origins[i].z, half_width) < half_width:
			removed += 1
		else:
			keep.append(i)
	if removed == 0:
		return 0
	var has_rows: bool = _rows.size() >= _origins.size() * ROW_STRIDE
	var origins: PackedVector3Array = PackedVector3Array()
	var rows: PackedFloat32Array = PackedFloat32Array()
	var xforms: Array[Transform3D] = []
	var customs: Array[Color] = []
	for i: int in keep:
		origins.append(_origins[i])
		xforms.append(_xforms[i])
		customs.append(_customs[i])
		if has_rows:
			rows.append_array(_rows.slice(i * ROW_STRIDE, (i + 1) * ROW_STRIDE))
	_origins = origins
	_rows = rows
	_xforms = xforms
	_customs = customs
	tree_count = _origins.size()
	var edges: PackedVector3Array = PackedVector3Array()
	for p: Vector3 in edge_points:
		if corridor_distance(path, p.x, p.z, half_width) >= half_width:
			edges.append(p)
	edge_points = edges
	# Tuiles refaites (bornes et contenus) ; nouveau tri LOD à la prochaine image.
	_assign_chunks()
	return removed


## Emprise (plan xz) de la polyligne élargie de `margin`.
static func _path_rect(path: PackedVector3Array, margin: float) -> Rect2:
	var r: Rect2 = Rect2(path[0].x, path[0].z, 0.0, 0.0)
	for p: Vector3 in path:
		r = r.expand(Vector2(p.x, p.z))
	return r.grow(margin)


## Distance (plan xz) du point (x, z) à la polyligne `path` ; s'arrête dès qu'elle passe sous `stop`.
static func corridor_distance(path: PackedVector3Array, x: float, z: float, stop: float = 0.0) -> float:
	var q: Vector2 = Vector2(x, z)
	if path.size() == 1:
		return q.distance_to(Vector2(path[0].x, path[0].z))
	var best2: float = INF
	var stop2: float = stop * stop
	for i: int in range(1, path.size()):
		var a: Vector2 = Vector2(path[i - 1].x, path[i - 1].z)
		var b: Vector2 = Vector2(path[i].x, path[i].z)
		var ab: Vector2 = b - a
		var l2: float = ab.length_squared()
		var t: float = clampf((q - a).dot(ab) / l2, 0.0, 1.0) if l2 > 1e-9 else 0.0
		var d2: float = q.distance_squared_to(a + ab * t)
		if d2 < best2:
			best2 = d2
			if best2 < stop2:
				break
	return sqrt(best2)
