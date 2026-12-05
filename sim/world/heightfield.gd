class_name Heightfield
extends RefCounted
## Relief de montagne généré par graine. Simulation pure : aucun nœud, aucune dépendance au rendu.
## Bruit purement entier (hash) ; la mise en forme utilise pow/exp, donc des écarts de l'ordre
## du dernier bit sont possibles entre plateformes : sans effet sur le gameplay (la sauvegarde
## stocke la graine et les écarts sont invisibles), mais à ne pas utiliser pour un hash d'état.
##
## Repère : x de gauche à droite, z du fond (z = 0, sommets) vers l'avant (z = world_size, vallée).
## Les formes sont conçues à l'échelle DESIGN (2 880 m, taille par défaut 241 × 12 m) puis mises à
## l'échelle de la carte réelle (altitudes comprises) : une petite carte de test garde les mêmes pentes.
##
## Composition (en mètres de conception, d = distance horizontale au-dessus du pied du versant) :
## - fond de vallée plat devant (z > FOOT_Z ≈ 2 470) : village au centre, large zone constructible ;
## - un grand versant skiable de ~1 900 m de large, en trois secteurs (couloirs) qui partagent le même
##   tablier débutant en bas, séparés plus haut par deux épaulements boisés :
##   · centre : progression classique — verte (≈ 15 %) jusqu'à d ≈ 470, bleue (≈ 31 %) de 600 à 1 040,
##     replat (gare) vers 1 100–1 220, rouge (≈ 47 %) de 1 300 à 1 640, noire (≈ 78 %) au-dessus ;
##   · gauche : longue bleue de croisière (≈ 27 %) jusqu'à d ≈ 1 500, puis rouge ;
##   · droite : secteur raide près du village — rouge (≈ 42 %) dès d ≈ 520, replat vers 950–1 040,
##     mur noir (≈ 72 %) jusqu'à un épaulement haut (replat de gare) vers 1 440–1 850 ;
## - cadre : crêtes latérales et mur sommital rocheux, trois sommets au fond.
## Fonctions de guidage : suggest_zone(difficulté), suggest_run(difficulté), fall_line(d, couloir).

const DESIGN: float = 2880.0          ## échelle de conception (m)
const DEFAULT_SIZE: int = 241         ## sommets par côté par défaut
const DEFAULT_CELL: float = 12.0      ## maille par défaut (m) : 240 × 12 = 2 880 m

const FOOT_Z: float = 2470.0          ## pied du versant (début du fond de vallée), m de conception
const DOMAIN_TOP_D: float = 2080.0    ## haut du domaine skiable (pied du mur sommital), d en m
const FOOT_V: float = FOOT_Z / DESIGN               ## (compatibilité) pied du versant, normalisé
const TOP_V: float = (FOOT_Z - DOMAIN_TOP_D) / DESIGN  ## (compatibilité) haut du domaine, normalisé
const FLOOR_H: float = 6.0            ## altitude du fond de vallée (m)

enum Lane { CENTER, LEFT, RIGHT }
## Abscisses (m de conception) des axes des trois secteurs.
const LANE_X: Array[float] = [1440.0, 820.0, 2060.0]
## Profils de pente des secteurs : couples (d en m, pente en %), pente linéaire entre deux nœuds ;
## l'altitude est l'intégrale de la pente (en %).
const LANE_GRADES: Array = [
	# Centre : verte, bleue, replat, rouge, noire, mur.
	[Vector2(0, 2), Vector2(60, 12), Vector2(110, 14.5), Vector2(470, 15), Vector2(600, 31), Vector2(1040, 31),
		Vector2(1100, 12), Vector2(1220, 12), Vector2(1300, 47), Vector2(1640, 47), Vector2(1720, 78),
		Vector2(2080, 78), Vector2(2200, 60), Vector2(3000, 40)],
	# Gauche : longue bleue de croisière, rouge en haut.
	[Vector2(0, 2), Vector2(60, 12), Vector2(110, 14.5), Vector2(440, 15), Vector2(570, 27), Vector2(1500, 28),
		Vector2(1600, 46), Vector2(1950, 52), Vector2(2150, 70), Vector2(3000, 40)],
	# Droite : rouge près du village, replat, mur noir, épaulement haut.
	[Vector2(0, 2), Vector2(60, 12), Vector2(110, 14.5), Vector2(420, 15), Vector2(520, 42), Vector2(900, 43),
		Vector2(950, 13), Vector2(1040, 13), Vector2(1110, 72), Vector2(1380, 72), Vector2(1440, 12),
		Vector2(1850, 12), Vector2(1950, 75), Vector2(2200, 60), Vector2(3000, 40)],
]
## Bandes de difficulté de chaque secteur (d min, d max) : [vert, bleu, rouge, noir] ; Vector2.ZERO = absent.
const LANE_BANDS: Array = [
	[Vector2(30, 450), Vector2(620, 1030), Vector2(1310, 1630), Vector2(1730, 2060)],
	[Vector2(30, 430), Vector2(590, 1480), Vector2(1610, 1940), Vector2.ZERO],
	[Vector2(30, 410), Vector2.ZERO, Vector2(530, 890), Vector2(1120, 1370)],
]
## Secteur suggéré par difficulté (le plus proche du village) : vert et bleu au centre,
## rouge et noir à droite.
const SUGGEST_LANE: Array[int] = [Lane.CENTER, Lane.CENTER, Lane.RIGHT, Lane.RIGHT]
const SPUR_X: Array[float] = [1130.0, 1760.0]     ## épaulements boisés entre secteurs
const SPUR_PEAK_X: Array[float] = [720.0, 2190.0]  ## sommets latéraux que ces épaulements rejoignent
const PROFILE_STEP: float = 4.0

const SUMMIT_UV: Vector2 = Vector2(0.5, 0.035)
const SUMMIT_H: float = 1420.0
const VILLAGE_SIZE: Vector2 = Vector2(420.0, 220.0)
const VILLAGE_CENTER: Vector2 = Vector2(1440.0, 2650.0)   ## m de conception
const VILLAGE_CENTER_UV: Vector2 = VILLAGE_CENTER / DESIGN
const V1_SIZE: float = 1920.0                              ## carte v1 : 161 × 12 m
const V1_VILLAGE_CENTER: Vector2 = Vector2(960.0, 1728.0)  ## carte v1 : centre du village (m)

var size: int            ## nombre de sommets par côté
var cell: float          ## taille d'une maille en mètres
var seed_value: int
var heights: PackedFloat32Array

# --- Paramètres du site (SiteCatalog, étape 10). Par défaut : les constantes du site d'origine. ---
var site_id: String = SiteCatalog.ORIGIN
var lane_x: Array[float] = LANE_X.duplicate()
var lane_grades: Array = LANE_GRADES
var lane_bands: Array = LANE_BANDS
var suggest_lane: Array[int] = SUGGEST_LANE.duplicate()
var spur_x: Array[float] = SPUR_X.duplicate()
var spur_peak_x: Array[float] = SPUR_PEAK_X.duplicate()
var spur_k: float = 1.0                     ## amplitude des épaulements (0 : aucun)
var summit_h: float = SUMMIT_H
var summit_grade: float = 1.05
var side_peaks: Array[Vector3] = [Vector3(720.0, 140.0, 1250.0), Vector3(2190.0, 170.0, 1300.0)]
var side_peak_grade: float = 1.0
var crest_h: float = 1000.0
var crest_z: float = 300.0
var back_grade: float = 0.95
var domain_top_d: float = DOMAIN_TOP_D
var divide: Dictionary = {}                 ## arête centrale et col (grand domaine) ; vide : aucune
var glacier_d: float = -1.0                 ## début du glacier (d, m de conception) ; < 0 : aucun
var valley_altitude: float = 1450.0         ## altitude affichée du fond de vallée (m)
var open_design: Array = []                 ## zones sans forêt [x0, z0, x1, z1] ; vide : celles d'origine
var _prof: Array[PackedFloat32Array] = []

static var _profiles: Array[PackedFloat32Array] = []
static var _site_profiles: Dictionary = {}


func _init(p_size: int = DEFAULT_SIZE, p_cell: float = DEFAULT_CELL, p_seed: int = 1, p_site: String = SiteCatalog.ORIGIN) -> void:
	size = p_size
	cell = p_cell
	seed_value = p_seed
	_apply_site(p_site)
	heights = PackedFloat32Array()
	heights.resize(size * size)
	_generate()


## Relief d'un site du catalogue (taille par défaut, graine du site).
static func for_site(id: String, p_size: int = DEFAULT_SIZE, p_cell: float = DEFAULT_CELL) -> Heightfield:
	return Heightfield.new(p_size, p_cell, SiteCatalog.seed_of(id), id if SiteCatalog.has(id) else SiteCatalog.ORIGIN)


func _apply_site(id: String) -> void:
	site_id = id
	var r: Dictionary = SiteCatalog.relief(id)
	valley_altitude = float(SiteCatalog.get_site(id)["village_alt"])
	if r.has("lane_x"):
		lane_x.assign(r["lane_x"])
	if r.has("lane_grades"):
		lane_grades = r["lane_grades"]
	if r.has("lane_bands"):
		lane_bands = r["lane_bands"]
	if r.has("suggest_lane"):
		suggest_lane.assign(r["suggest_lane"])
	if r.has("spur_x"):
		spur_x.assign(r["spur_x"])
	if r.has("spur_peak_x"):
		spur_peak_x.assign(r["spur_peak_x"])
	if r.has("side_peaks"):
		side_peaks.assign(r["side_peaks"])
	spur_k = float(r.get("spur_k", spur_k))
	summit_h = float(r.get("summit_h", summit_h))
	summit_grade = float(r.get("summit_grade", summit_grade))
	side_peak_grade = float(r.get("side_peak_grade", side_peak_grade))
	crest_h = float(r.get("crest_h", crest_h))
	crest_z = float(r.get("crest_z", crest_z))
	back_grade = float(r.get("back_grade", back_grade))
	domain_top_d = float(r.get("domain_top_d", domain_top_d))
	glacier_d = float(r.get("glacier_d", glacier_d))
	divide = r.get("divide", {}) as Dictionary
	open_design = r.get("open_rects", []) as Array
	if id == SiteCatalog.ORIGIN or not r.has("lane_grades"):
		if _profiles.is_empty():
			_build_profiles()
		_prof = _profiles
	else:
		if not _site_profiles.has(id):
			_site_profiles[id] = _profiles_for(lane_grades)
		_prof.assign(_site_profiles[id])


func idx(x: int, z: int) -> int:
	return z * size + x


func height_at_vertex(x: int, z: int) -> float:
	return heights[idx(clampi(x, 0, size - 1), clampi(z, 0, size - 1))]


## Hauteur interpolée en coordonnées monde (x, z en mètres, origine au coin).
func height_at(wx: float, wz: float) -> float:
	var fx: float = clampf(wx / cell, 0.0, float(size - 1) - 0.001)
	var fz: float = clampf(wz / cell, 0.0, float(size - 1) - 0.001)
	var x0: int = int(floor(fx))
	var z0: int = int(floor(fz))
	var tx: float = fx - x0
	var tz: float = fz - z0
	var a: float = lerpf(height_at_vertex(x0, z0), height_at_vertex(x0 + 1, z0), tx)
	var b: float = lerpf(height_at_vertex(x0, z0 + 1), height_at_vertex(x0 + 1, z0 + 1), tx)
	return lerpf(a, b, tz)


## Pente en degrés au point monde (différences finies).
func slope_deg(wx: float, wz: float) -> float:
	var d: float = cell
	var dx: float = (height_at(wx + d, wz) - height_at(wx - d, wz)) / (2.0 * d)
	var dz: float = (height_at(wx, wz + d) - height_at(wx, wz - d)) / (2.0 * d)
	return rad_to_deg(atan(sqrt(dx * dx + dz * dz)))


func world_size() -> float:
	return cell * float(size - 1)


## Facteur conception → monde (1 pour la carte par défaut).
func scale() -> float:
	return world_size() / DESIGN


## Rectangle en mètres de conception → mètres monde.
func _rect(x0: float, z0: float, x1: float, z1: float) -> Rect2:
	var k: float = scale()
	return Rect2(Vector2(x0, z0) * k, Vector2(x1 - x0, z1 - z0) * k)


## Zone constructible du village (mètres monde, plan xz : position = coin x/z, size = largeur/profondeur).
func village_rect() -> Rect2:
	var c: Vector2 = VILLAGE_CENTER - VILLAGE_SIZE * 0.5
	return _rect(c.x, c.y, c.x + VILLAGE_SIZE.x, c.y + VILLAGE_SIZE.y)


## Secteur central dégagé (pas de forêt) : du pied du versant jusqu'au pied du mur sommital.
## Les secteurs latéraux (boisés) restent skiables : voir ski_domain_rect().
func ski_area_rect() -> Rect2:
	return _rect(1185.0, FOOT_Z - domain_top_d, 1705.0, FOOT_Z + 20.0)


## Tablier débutant (bas du versant, toute la largeur) : dégagé lui aussi.
func beginner_rect() -> Rect2:
	return _rect(1060.0, FOOT_Z - 470.0, 1820.0, FOOT_Z + 20.0)


## Zones à garder sans forêt (secteur central et tablier débutant).
func open_rects() -> Array[Rect2]:
	if open_design.is_empty():
		return [ski_area_rect(), beginner_rect()]
	var out: Array[Rect2] = []
	for r: Variant in open_design:
		var a: Array = r as Array
		out.append(_rect(float(a[0]), float(a[1]), float(a[2]), float(a[3])))
	return out


## Emprise de tout le domaine skiable (trois secteurs), en mètres monde : sert aux limites de caméra
## et au niveau de détail du rendu.
func ski_domain_rect() -> Rect2:
	return _rect(520.0, FOOT_Z - domain_top_d, 2360.0, FOOT_Z)


## Zone où se joue la partie (domaine + village) : rendue en pleine résolution. Elle ne touche pas
## les bords de la carte (le décor lointain se raccorde à un bord en mailles de 2).
func playable_rect() -> Rect2:
	return _rect(400.0, 250.0, 2480.0, DESIGN - 30.0)


## Pied du versant (z monde) au droit du village.
func foot_z() -> float:
	return FOOT_Z * scale()


## Point (xz monde) sur l'axe d'un secteur, à `d` mètres (horizontaux, échelle de conception)
## au-dessus du pied du versant. d = 0 : pied ; d croissant : vers le sommet.
func fall_line(d: float, lane: int = Lane.CENTER) -> Vector2:
	return Vector2(lane_axis_x(lane, d), FOOT_Z - d) * scale()


## Bande (d min, d max) où une piste de cette difficulté se trace facilement dans le secteur donné
## (Vector2.ZERO si le secteur n'en a pas).
static func difficulty_band(difficulty: int, lane: int = -1) -> Vector2:
	var l: int = SUGGEST_LANE[clampi(difficulty, 0, 3)] if lane < 0 else lane
	return LANE_BANDS[l][clampi(difficulty, 0, 3)]


## Bande de difficulté du site (instance) : comme difficulty_band, avec les couloirs de ce site.
func band(difficulty: int, lane: int = -1) -> Vector2:
	var l: int = suggest_lane[clampi(difficulty, 0, 3)] if lane < 0 else lane
	return lane_bands[l][clampi(difficulty, 0, 3)]


## Vrai si ce site offre une piste de cette couleur dans son couloir suggéré.
func has_band(difficulty: int) -> bool:
	return band(difficulty) != Vector2.ZERO


## Centre (xz monde) d'une zone où une piste de cette couleur (Piste.Difficulty) est facile à tracer,
## dans le secteur le plus proche du village qui l'offre. Pour guider le joueur (caméra, bulle).
func suggest_zone(difficulty: int) -> Vector2:
	var d: int = clampi(difficulty, 0, 3)
	var b: Vector2 = band(d)
	return fall_line((b.x + b.y) * 0.5, suggest_lane[d])


## Tracé type (xz monde, du haut vers le bas) d'une piste de cette couleur dans la pente de ligne :
## points de passage le long de l'axe du secteur suggéré, de la bande de difficulté jusqu'au
## bas de cette bande (vert : du haut du tablier jusqu'au pied).
func suggest_run(difficulty: int, points: int = 6) -> PackedVector2Array:
	var d: int = clampi(difficulty, 0, 3)
	var b: Vector2 = band(d)
	var lane: int = suggest_lane[d]
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in points:
		out.append(fall_line(lerpf(b.y - 20.0, b.x + 20.0, float(i) / float(points - 1)), lane))
	return out


## Point (xz) de la carte v1 (1 920 m, sauvegardes de version 1, anciennes scènes de dev) → carte actuelle :
## translation du centre de l'ancien village vers le nouveau (même position par rapport au village et au
## pied du versant, à 7 m près).
func from_v1(p: Vector2) -> Vector2:
	return p + village_rect().get_center() - V1_VILLAGE_CENTER


## Idem en coordonnées normalisées de la carte v1 (u, v de 0 à 1 sur 1 920 m).
func from_v1_uv(u: float, v: float) -> Vector2:
	return from_v1(Vector2(u, v) * V1_SIZE)


## Point culminant du relief (sommet de maille le plus haut), en mètres monde.
func summit_position() -> Vector3:
	var best: int = 0
	for i: int in heights.size():
		if heights[i] > heights[best]:
			best = i
	var x: int = best % size
	var z: int = best / size
	return Vector3(x * cell, heights[best], z * cell)


## (Compatibilité) abscisse normalisée de l'axe du secteur central.
static func combe_axis_u(v: float) -> float:
	return _lane_axis_x(Lane.CENTER, FOOT_Z - v * DESIGN) / DESIGN


## Altitude théorique (m de conception, hors bruit et hors fond de vallée) d'un secteur à d m du pied.
static func lane_profile(lane: int, d: float) -> float:
	if _profiles.is_empty():
		_build_profiles()
	if d <= 0.0:
		return 0.0
	var tab: PackedFloat32Array = _profiles[lane]
	var f: float = d / PROFILE_STEP
	var i: int = int(f)
	if i >= tab.size() - 1:
		return tab[tab.size() - 1]
	return lerpf(tab[i], tab[i + 1], f - i)


## Altitude théorique d'un couloir de CE site (même calcul que lane_profile).
func profile(lane: int, d: float) -> float:
	if d <= 0.0:
		return 0.0
	var tab: PackedFloat32Array = _prof[lane]
	var f: float = d / PROFILE_STEP
	var i: int = int(f)
	if i >= tab.size() - 1:
		return tab[tab.size() - 1]
	return lerpf(tab[i], tab[i + 1], f - i)


## (Compatibilité) altitude théorique du secteur central pour v normalisé.
static func combe_profile(v: float) -> float:
	return lane_profile(Lane.CENTER, FOOT_Z - v * DESIGN)


static func _grade(knots: Array, d: float) -> float:
	for k: int in range(1, knots.size()):
		var b: Vector2 = knots[k]
		if d <= b.x:
			var a: Vector2 = knots[k - 1]
			return lerpf(a.y, b.y, clampf((d - a.x) / (b.x - a.x), 0.0, 1.0)) / 100.0
	return (knots[knots.size() - 1] as Vector2).y / 100.0


static func _build_profiles() -> void:
	_profiles = _profiles_for(LANE_GRADES)


static func _profiles_for(grades: Array) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	for lane: int in grades.size():
		var tab: PackedFloat32Array = PackedFloat32Array()
		var n: int = int(3000.0 / PROFILE_STEP) + 1
		tab.resize(n)
		var h: float = 0.0
		tab[0] = 0.0
		for i: int in range(1, n):
			var dm: float = (i - 0.5) * PROFILE_STEP
			h += _grade(grades[lane], dm) * PROFILE_STEP
			tab[i] = h
		out.append(tab)
	return out


## Axe d'un secteur (m de conception) : légèrement sinueux vers le haut.
static func _lane_axis_x(lane: int, d: float) -> float:
	var wig: float = 28.0 * sin(d / 340.0 + 0.8 + lane * 1.7) * smoothstep(300.0, 900.0, d)
	return LANE_X[lane] + wig


## Axe d'un couloir de CE site (m de conception).
func lane_axis_x(lane: int, d: float) -> float:
	var wig: float = 28.0 * sin(d / 340.0 + 0.8 + lane * 1.7) * smoothstep(300.0, 900.0, d)
	return lane_x[lane] + wig


func _value_noise(px: float, pz: float, s: int) -> float:
	var x0: int = int(floor(px))
	var z0: int = int(floor(pz))
	var tx: float = px - x0
	var tz: float = pz - z0
	tx = tx * tx * (3.0 - 2.0 * tx)
	tz = tz * tz * (3.0 - 2.0 * tz)
	var inv: float = 1.0 / 4294967295.0
	var v00: float = SimRng.hash2(x0, z0, s) * inv
	var v10: float = SimRng.hash2(x0 + 1, z0, s) * inv
	var v01: float = SimRng.hash2(x0, z0 + 1, s) * inv
	var v11: float = SimRng.hash2(x0 + 1, z0 + 1, s) * inv
	return lerpf(lerpf(v00, v10, tx), lerpf(v01, v11, tx), tz)


## Bruit doux centré sur 0 (environ −1..1), pour onduler sans hacher.
func _fbm(px: float, pz: float, salt: int, octaves: int = 3) -> float:
	var total: float = 0.0
	var amp: float = 0.6
	var freq: float = 1.0
	for octave: int in octaves:
		total += (_value_noise(px * freq, pz * freq, seed_value + salt + octave * 31) * 2.0 - 1.0) * amp
		amp *= 0.45
		freq *= 2.1
	return total


func _ridged_fbm(px: float, pz: float) -> float:
	var total: float = 0.0
	var amp: float = 0.5
	var freq: float = 1.0
	for octave: int in 4:
		var n: float = _value_noise(px * freq, pz * freq, seed_value + octave * 101)
		n = 1.0 - absf(n * 2.0 - 1.0)  # crêtes
		total += n * n * amp
		amp *= 0.5
		freq *= 2.03
	return total


## Maximum adouci (raccord arrondi au pied des crêtes et des pics).
static func _smax(a: float, b: float, k: float) -> float:
	var h: float = clampf(0.5 + 0.5 * (a - b) / k, 0.0, 1.0)
	return lerpf(b, a, h) + k * h * (1.0 - h)


## Pic pyramidal (m de conception) : altitude décroissant avec la distance, pente `grade`.
static func _peak(x: float, z: float, c: Vector2, top: float, grade: float, stretch: float) -> float:
	var d: Vector2 = Vector2(x - c.x, (z - c.y) * stretch)
	return top - d.length() * grade


## Altitude (m de conception) au point (x, z) de conception.
func _shape(x: float, z: float) -> float:
	var ax: float = absf(x - VILLAGE_CENTER.x)
	# Pied du versant : rectiligne devant le village, irrégulier sur les côtés.
	var foot: float = FOOT_Z + 45.0 * _fbm(x / 420.0, 0.5, 71) * smoothstep(380.0, 700.0, ax)
	var d: float = foot - z
	# Mélange des trois secteurs selon x.
	var w_l: float = 1.0 - smoothstep(980.0, 1260.0, x)
	var w_r: float = smoothstep(1580.0, 1980.0, x)
	var w_c: float = 1.0 - w_l - w_r
	# Courbes de niveau organiques : le tablier débutant reste droit ; plus haut, les bandes de pente
	# ondulent (bruit) et chaque secteur se creuse en combe (lignes de niveau qui remontent sur l'axe).
	var warp_m: float = smoothstep(150.0, 700.0, d)
	var dw: float = d + 70.0 * _fbm(x / 450.0, z / 450.0, 13) * warp_m
	var bowl_m: float = smoothstep(350.0, 950.0, d) * 0.0007
	var w: Array[float] = [w_c, w_l, w_r]
	var h: float = 0.0
	for lane: int in 3:
		if w[lane] <= 0.0:
			continue
		var dx: float = minf(absf(x - lane_axis_x(lane, d)), 320.0)
		h += w[lane] * profile(lane, dw + dx * dx * bowl_m)
	var up: float = smoothstep(-40.0, 80.0, d)   # 0 dans le fond de vallée, 1 sur le versant
	# Épaulements boisés entre secteurs (nuls sur le tablier débutant) qui deviennent, en montant,
	# des arêtes rocheuses rejoignant les sommets latéraux : trois combes lisibles.
	var spur_a: float = (75.0 * smoothstep(480.0, 1300.0, d) + 230.0 * smoothstep(1650.0, 2350.0, d)) * spur_k
	var sharp: float = smoothstep(1500.0, 2200.0, d)
	for i: int in (spur_x.size() if spur_k > 0.0 else 0):
		var ax_x: float = lerpf(spur_x[i], spur_peak_x[i], smoothstep(1450.0, 2400.0, d))
		var width: float = lerpf(105.0, 150.0, sharp)
		var off: float = (x - ax_x - 30.0 * sin(d / 260.0 + i)) / width
		var bump: float = lerpf(exp(-off * off), exp(-absf(off) * 1.6) * (1.0 + 0.25 * _fbm(d / 90.0, i * 3.0, 97)), sharp)
		h += spur_a * bump
	if not divide.is_empty():
		h += _divide(x, d)
	# Ondulations dans le sens de la pente (côtes et couloirs), plus marquées en montant ;
	# bosses très douces sur le tablier débutant.
	var rib_a: float = 2.0 + 6.0 * smoothstep(520.0, 1000.0, d) + 4.0 * smoothstep(1250.0, 1800.0, d)
	h += _fbm(x / 190.0, d / lerpf(420.0, 240.0, smoothstep(1400.0, 2100.0, d)), 23) * rib_a * up
	h += _fbm(x / 320.0, z / 320.0, 11) * 2.5 * up * (1.0 - smoothstep(600.0, 1000.0, d))
	# Cadre : crêtes latérales qui montent vers l'extérieur (plus basses devant, sur la vallée).
	var edge_l: float = 500.0 + 60.0 * _fbm(z / 380.0, 1.5, 41)
	var edge_r: float = 2380.0 + 60.0 * _fbm(z / 380.0, 3.5, 43)
	var e: float = maxf(edge_l - x, x - edge_r)
	var side_grade: float = lerpf(0.32, 0.85, smoothstep(-300.0, 1500.0, d))
	var frame: float = 0.0
	if e > 0.0:
		frame = minf(side_grade * (e - 160.0 * (1.0 - exp(-e / 160.0))), 420.0)
		frame += _fbm(x / 260.0, z / 260.0, 37) * 30.0 * smoothstep(0.0, 300.0, e)
	# Collines qui bordent le fond de vallée hors du village.
	var hills: float = 70.0 * smoothstep(700.0, 1300.0, ax) * (1.0 - up)
	h += frame + hills
	# Mur sommital : crête festonnée et trois sommets au fond.
	var c_z: float = crest_z + 150.0 * _fbm(x / 380.0, 7.5, 53)
	var c_h: float = crest_h + 170.0 * _fbm(x / 260.0, 2.5, 59)
	var back: float = c_h - maxf(0.0, z - c_z) * back_grade - maxf(0.0, c_z - z) * 0.9
	var peaks: float = _peak(x, z, SUMMIT_UV * DESIGN, summit_h, summit_grade, 1.6)
	for sp: Vector3 in side_peaks:
		peaks = maxf(peaks, _peak(x, z, Vector2(sp.x, sp.y), sp.z, side_peak_grade, 1.3))
	var base: float = h
	h = _smax(h, maxf(back, peaks), 40.0)
	# Détail rocheux : sur le haut du versant, le cadre et les sommets.
	var rock_mask: float = maxf(smoothstep(4.0, 80.0, h - base), smoothstep(1600.0, 2100.0, d) * 0.7)
	rock_mask = maxf(rock_mask, smoothstep(120.0, 400.0, e) * 0.8)
	h += (_ridged_fbm(x / 576.0, z / 576.0) - 0.35) * 55.0 * rock_mask
	# Fond de vallée : légère ondulation, plus aucune au centre du village.
	var floor_h: float = FLOOR_H + _fbm(x / 640.0, z / 640.0, 53) * 3.0
	return floor_h + maxf(h, 0.0)


## Arête centrale entre deux vallées, abaissée en un col (site « grand domaine »).
func _divide(x: float, d: float) -> float:
	var amp: float = float(divide["low"]) * smoothstep(450.0, 950.0, d) + float(divide["high"]) * smoothstep(1500.0, 2250.0, d)
	var col: float = (d - float(divide["col_d"])) / float(divide["col_w"])
	amp *= 1.0 - float(divide["col_depth"]) * exp(-col * col)
	var off: float = (x - float(divide["x"]) - 35.0 * sin(d / 300.0)) / float(divide["width"])
	return amp * exp(-off * off) * (1.0 + 0.15 * _fbm(d / 120.0, 4.0, 89))


## Altitude affichée (m) au-dessus de laquelle commence le glacier (-1 : pas de glacier) : hauteur
## du couloir central à glacier_d.
func glacier_height() -> float:
	if glacier_d < 0.0:
		return -1.0
	return (FLOOR_H + profile(Lane.CENTER, glacier_d) - 25.0) * scale()


func _generate() -> void:
	var n: float = float(size - 1)
	var k: float = scale()
	for z: int in size:
		for x: int in size:
			heights[idx(x, z)] = _shape(x / n * DESIGN, z / n * DESIGN) * k
