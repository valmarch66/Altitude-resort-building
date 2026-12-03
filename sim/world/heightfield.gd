class_name Heightfield
extends RefCounted
## Relief de montagne généré par graine. Simulation pure : aucun nœud, aucune dépendance au rendu.
## Bruit purement entier (hash) ; la mise en forme utilise pow/exp, donc des écarts de l'ordre
## du dernier bit sont possibles entre plateformes : sans effet sur le gameplay (la sauvegarde
## stocke la graine et les écarts sont invisibles), mais à ne pas utiliser pour un hash d'état.
##
## Repère : x de gauche à droite, z du fond (z = 0, sommet) vers l'avant (z = world_size, vallée).
## Composition (coordonnées normalisées u = x / taille, v = z / taille) :
## - fond de vallée plat devant (v > 0.82) : zone du village ;
## - combe skiable centrale, profil concave : douce en bas (5–12°), raide en haut (30–38°) ;
## - deux crêtes rocheuses qui encadrent la combe et convergent vers le sommet ;
## - un sommet marquant au fond et deux sommets secondaires ;
## - des épaulements latéraux arrondis (pentes modérées : forêts).
## Les formes sont pensées pour la taille par défaut (161 sommets × 12 m = 1920 m).

const FOOT_V: float = 0.81       ## pied de la combe (début du fond de vallée)
const TOP_V: float = 0.10        ## haut de la combe (pied du mur sommital)
const COMBE_DROP: float = 700.0  ## dénivelé de la combe (m)
const SUMMIT_UV: Vector2 = Vector2(0.5, 0.03)
const SUMMIT_H: float = 1080.0
const VILLAGE_SIZE: Vector2 = Vector2(250.0, 150.0)
const VILLAGE_CENTER_UV: Vector2 = Vector2(0.5, 0.9)

var size: int            ## nombre de sommets par côté
var cell: float          ## taille d'une maille en mètres
var seed_value: int
var heights: PackedFloat32Array


func _init(p_size: int = 161, p_cell: float = 12.0, p_seed: int = 1) -> void:
	size = p_size
	cell = p_cell
	seed_value = p_seed
	heights = PackedFloat32Array()
	heights.resize(size * size)
	_generate()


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


## Zone constructible du village (mètres monde, plan xz : position = coin x/z, size = largeur/profondeur).
func village_rect() -> Rect2:
	var s: float = world_size()
	var c: Vector2 = VILLAGE_CENTER_UV * s
	return Rect2(c - VILLAGE_SIZE * 0.5, VILLAGE_SIZE)


## Emprise du domaine skiable (la combe, du pied jusqu'au pied du mur sommital), en mètres monde xz.
func ski_area_rect() -> Rect2:
	var s: float = world_size()
	return Rect2(Vector2(0.34, TOP_V + 0.04) * s, Vector2(0.32, FOOT_V + 0.02 - TOP_V - 0.04) * s)


## Point culminant du relief (sommet de maille le plus haut), en mètres monde.
func summit_position() -> Vector3:
	var best: int = 0
	for i: int in heights.size():
		if heights[i] > heights[best]:
			best = i
	var x: int = best % size
	var z: int = best / size
	return Vector3(x * cell, heights[best], z * cell)


## Abscisse normalisée de l'axe de la combe (légèrement sinueux).
static func combe_axis_u(v: float) -> float:
	return 0.5 + 0.022 * sin(v * 6.0 + 0.8)


## Altitude théorique du fond de combe (hors bruit) pour v normalisé : profil concave.
static func combe_profile(v: float) -> float:
	var t: float = clampf((FOOT_V - v) / (FOOT_V - TOP_V), 0.0, 1.0)
	return COMBE_DROP * (0.2 * t + 0.8 * pow(t, 1.7))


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
func _fbm(px: float, pz: float, salt: int) -> float:
	var total: float = 0.0
	var amp: float = 0.6
	var freq: float = 1.0
	for octave: int in 3:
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


## Pic pyramidal : altitude décroissant linéairement avec la distance (m), pente `grade`.
static func _peak(u: float, v: float, c: Vector2, top: float, grade: float, s: float, stretch: float) -> float:
	var d: Vector2 = Vector2((u - c.x) * s, (v - c.y) * s * stretch)
	return top - d.length() * grade


func _shape(u: float, v: float) -> float:
	var s: float = 1920.0  # échelle de conception (mètres) : formes indépendantes de la résolution
	var t: float = clampf((FOOT_V - v) / (FOOT_V - TOP_V), 0.0, 1.0)
	var side: float = signf(u - combe_axis_u(v))
	var combe: float = combe_profile(v)
	# Lignes de crête : elles partent du sommet et s'écartent vers l'aval (forme de cirque),
	# avec des inflexions différentes à gauche et à droite (bruit sur leur position).
	# Largeur : sortie évasée en bas (débutants), goulet vers t = 0.3, cirque large au-dessus, resserré au sommet.
	var crest_off: float = 0.125 + 0.12 * (1.0 - smoothstep(0.0, 0.32, t))
	crest_off += 0.05 * smoothstep(0.3, 0.6, t) - 0.07 * smoothstep(0.75, 1.0, t)
	crest_off += 0.03 * _fbm(v * 6.0, side * 3.0, 61) * (0.4 + t)
	var du: float = absf(u - combe_axis_u(v))
	# Distance à la crête, arrondie sur ~2,5 mailles : évite les arêtes en dents de scie sur la grille.
	var cd: float = (du - crest_off) * s
	var crest_d: float = sqrt(cd * cd + 30.0 * 30.0) - 30.0
	var ridge_amp: float = (30.0 + 190.0 * pow(t, 1.9)) * smoothstep(0.02, 0.3, t)
	var crest_h: float = combe + ridge_amp + _fbm(u * 9.0, v * 9.0, 37) * 20.0 * t
	# Raideur de l'arête : franche en haut (roche), émoussée en bas (neige, forêt).
	var sharp: float = ridge_amp * 0.6 * smoothstep(0.3, 0.85, t)
	var h: float
	if du < crest_off:
		# Intérieur de la combe : fond en berceau, parois raccordées en douceur.
		var q: float = du / crest_off
		var bowl: float = -30.0 * (1.0 - q * q) * smoothstep(0.0, 0.35, t)
		var floor_in: float = combe + bowl + _fbm(u * 4.0, v * 4.0, 11) * 8.0 * t
		var wall: float = crest_h - sharp * (1.0 - exp(-crest_d / 45.0)) - crest_d * 0.75
		h = _smax(floor_in, wall, 45.0)
	else:
		# Versants extérieurs : concaves, de plus en plus doux (épaulements boisés).
		var d: float = crest_d
		var drop: float = sharp * (1.0 - exp(-d / 70.0)) + 0.62 * d - 0.00042 * minf(d, 700.0) * minf(d, 700.0)
		var flank: float = crest_h - drop
		# Épaulements : replat à mi-versant (sans cuvette fermée), puis ondulations douces.
		var shoulder_v: float = 0.5 if side < 0.0 else 0.44
		flank += 60.0 * smoothstep(150.0, 450.0, d) * exp(-pow((v - shoulder_v) / 0.2, 2.0))
		flank += _fbm(u * 6.0, v * 6.0, 23) * 30.0 * smoothstep(60.0, 260.0, d)
		var side_floor: float = 20.0 + combe * 0.25
		h = _smax(flank, side_floor, 40.0)
	# Couloirs : sillons étirés dans le sens de la pente, sur les parois proches des crêtes.
	var gully_mask: float = (1.0 - smoothstep(30.0, 220.0, crest_d)) * smoothstep(0.25, 0.7, t)
	h += _fbm(u * 26.0, v * 5.0, 83) * 22.0 * gully_mask
	# Sommet principal et sommets secondaires (pyramides).
	var peaks: float = _peak(u, v, SUMMIT_UV, SUMMIT_H, 1.05, s, 2.4)
	peaks = maxf(peaks, _peak(u, v, Vector2(0.24, 0.035), 860.0, 0.95, s, 1.5))
	peaks = maxf(peaks, _peak(u, v, Vector2(0.78, 0.06), 930.0, 0.95, s, 1.5))
	var base: float = h
	h = _smax(h, peaks, 30.0)
	# Détail rocheux uniquement près des crêtes et sur les pics.
	var rock_mask: float = maxf(smoothstep(4.0, 60.0, h - base), (1.0 - smoothstep(0.0, 120.0, crest_d)) * t)
	h += (_ridged_fbm(u * 5.0, v * 5.0) - 0.35) * 45.0 * rock_mask
	# Fond de vallée plat (village), lisière irrégulière, remontée douce vers les bords latéraux.
	var floor_h: float = 6.0 + _fbm(u * 3.0, v * 3.0, 53) * 3.0
	floor_h += 60.0 * smoothstep(0.32, 0.5, absf(u - 0.5))
	var edge_v: float = v + 0.025 * _fbm(u * 7.0, 0.5, 71)
	var fv: float = smoothstep(FOOT_V - 0.05, FOOT_V + 0.05, edge_v)
	return lerpf(maxf(h, floor_h), floor_h, fv)


func _generate() -> void:
	var n: float = float(size - 1)
	for z: int in size:
		for x: int in size:
			heights[idx(x, z)] = _shape(x / n, z / n)
