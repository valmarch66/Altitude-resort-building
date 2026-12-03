class_name Heightfield
extends RefCounted
## Relief de montagne généré par graine. Simulation pure : aucun nœud, aucune dépendance au rendu.
## Bruit purement entier (hash) ; la mise en forme utilise pow/exp, donc des écarts de l'ordre
## du dernier bit sont possibles entre plateformes : sans effet sur le gameplay (la sauvegarde
## stocke la graine et les écarts sont invisibles), mais à ne pas utiliser pour un hash d'état.

var size: int            ## nombre de sommets par côté
var cell: float          ## taille d'une maille en mètres
var seed_value: int
var heights: PackedFloat32Array


func _init(p_size: int = 129, p_cell: float = 8.0, p_seed: int = 1) -> void:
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


func _ridged_fbm(px: float, pz: float) -> float:
	var total: float = 0.0
	var amp: float = 0.5
	var freq: float = 1.0
	for octave: int in 5:
		var n: float = _value_noise(px * freq, pz * freq, seed_value + octave * 101)
		n = 1.0 - absf(n * 2.0 - 1.0)  # crêtes
		total += n * n * amp
		amp *= 0.5
		freq *= 2.03
	return total


func _generate() -> void:
	var n: float = float(size - 1)
	for z: int in size:
		for x: int in size:
			var u: float = x / n          # 0..1 gauche→droite
			var v: float = z / n          # 0 = sommet (fond), 1 = vallée (devant)
			# Profil général : vallée devant, montagne derrière, courbe concave.
			var base: float = pow(1.0 - v, 1.5) * 820.0
			# Combe centrale légèrement creusée (futur domaine skiable).
			var combe: float = -70.0 * exp(-pow((u - 0.52) / 0.22, 2.0)) * (1.0 - v)
			# Crêtes latérales qui encadrent la combe.
			var ridges: float = 380.0 * (pow(absf(u - 0.52) * 2.0, 2.2)) * (1.0 - v * 0.8)
			var detail: float = _ridged_fbm(u * 3.2, v * 3.2) * 120.0 * (0.25 + (1.0 - v) * 1.0)
			var h: float = base + combe + ridges + detail
			# Fond de vallée adouci (village).
			if v > 0.82:
				var t: float = (v - 0.82) / 0.18
				h = lerpf(h, 12.0 + detail * 0.05, t * t * (3.0 - 2.0 * t))
			heights[idx(x, z)] = h
