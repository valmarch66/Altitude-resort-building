class_name Terrain
extends RefCounted
## Relief analytique de Val Sorbier : plateau du village au centre, grande face nord (-Z) avec les pistes,
## versant de l'Adret à l'est, vallée qui descend vers le sud. Fonction pure, partagée par le rendu,
## la caméra et le placement des bâtiments.

const SUMMIT: Vector3 = Vector3(-70.0, 0.0, -980.0)


static func _sstep(a: float, b: float, x: float) -> float:
	var t: float = clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Bruit de valeur lissé déterministe (sans état).
static func noise(x: float, z: float, scale: float, seed_value: int) -> float:
	var fx: float = x / scale
	var fz: float = z / scale
	var ix: int = floori(fx)
	var iz: int = floori(fz)
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	tx = tx * tx * (3.0 - 2.0 * tx)
	tz = tz * tz * (3.0 - 2.0 * tz)
	var a: float = float(SimRng.hash2(ix, iz, seed_value)) / 4294967295.0
	var b: float = float(SimRng.hash2(ix + 1, iz, seed_value)) / 4294967295.0
	var c: float = float(SimRng.hash2(ix, iz + 1, seed_value)) / 4294967295.0
	var d: float = float(SimRng.hash2(ix + 1, iz + 1, seed_value)) / 4294967295.0
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz) * 2.0 - 1.0


static func height(x: float, z: float) -> float:
	var h: float = -0.035 * z
	# Face nord : montée progressive puis raide jusqu'aux sommets.
	var t: float = maxf(0.0, -215.0 - z)
	var ridge: float = 1.0 + 0.35 * sin(x * 0.0052 + 1.3) + 0.18 * sin(x * 0.013 + 0.4)
	var mount: float = (t * 0.30 + t * t * 0.00048) * ridge
	mount += noise(x, z, 160.0, 3) * 45.0 * _sstep(0.0, 300.0, t) + noise(x, z, 70.0, 5) * 14.0 * _sstep(0.0, 200.0, t)
	mount += noise(x, z, 110.0, 7) * 26.0 * _sstep(100.0, 500.0, t)
	h += mount
	# Adret (est) : pente douce habitée, puis crête.
	var e: float = x - 150.0
	if e > 0.0:
		h += e * 0.16 + _flank(maxf(0.0, x - 370.0) * 0.55 + maxf(0.0, x - 520.0) * 0.9, x, z)
	# Ouest : versant boisé.
	var wv: float = -330.0 - x
	if wv > 0.0:
		h += _flank(wv * 0.45 + maxf(0.0, -480.0 - x) * 0.8, x, z)
	# Sud lointain : la vallée descend.
	h -= maxf(0.0, z - 380.0) * 0.12
	# Massifs d'arrière-plan au sud-est et au sud-ouest (cadre de carte postale).
	var sw: float = maxf(0.0, absf(x) - 420.0) * _sstep(300.0, 700.0, z)
	if sw > 0.0:
		# Crêtes et couloirs : un versant plan se lirait comme un mur quand la caméra se tourne vers la vallée.
		var r1: float = 1.0 - absf(noise(x, z, 330.0, 17))
		var r2: float = 1.0 - absf(noise(x + z * 0.4, z, 130.0, 19))
		h += sw * (0.22 + 0.42 * r1 * r1 + 0.10 * r2) + _sstep(40.0, 260.0, sw) * (r1 * r1 * 95.0 + r2 * r2 * 34.0 - 50.0)
	# Petites ondulations du plateau.
	h += noise(x, z, 90.0, 11) * 2.5
	return h


## Versant latéral : la pente régulière s'incurve en crête découpée au-delà de 60 m, au lieu de monter en plan incliné.
static func _flank(lin: float, x: float, z: float) -> float:
	if lin < 60.0:
		return lin
	var r1: float = 1.0 - absf(noise(x * 0.8, z, 380.0, 23))
	var r2: float = 1.0 - absf(noise(x + z * 0.35, z - x * 0.35, 150.0, 29))
	var top: float = 170.0 + 330.0 * r1 * r1
	var over: float = lin - 60.0
	return 60.0 + top * (1.0 - exp(-over / top)) + _sstep(20.0, 260.0, over) * (r2 * r2 * 90.0 - 45.0)


static func normal(x: float, z: float) -> Vector3:
	var e: float = 2.0
	var hx: float = height(x + e, z) - height(x - e, z)
	var hz: float = height(x, z + e) - height(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()


## Altitude affichée (m) : le centre du village est à 1 850 m.
static func altitude(y: float) -> int:
	return int(round(1850.0 + y))
