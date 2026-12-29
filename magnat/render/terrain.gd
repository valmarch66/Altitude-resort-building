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


## Caractère du relief par territoire : montagne (pente, courbure), balcon est (début, pente, crête), versant ouest (début, crête),
## pente du village, massifs lointains, bosses du plateau. La première ligne est la vallée d'origine, à ne jamais modifier.
const SHAPES: Array[Array] = [
	[0.30, 0.00048, 150.0, 0.16, 370.0, 520.0, -330.0, -480.0, 0.035, 1.0, 2.5],
	[0.26, 0.00034, 120.0, 0.10, 430.0, 640.0, -300.0, -440.0, 0.045, 0.7, 3.5],
	[0.27, 0.00042, 210.0, 0.06, 400.0, 560.0, -370.0, -520.0, 0.030, 1.2, 1.6],
	[0.36, 0.00064, 190.0, 0.14, 318.0, 420.0, -300.0, -400.0, 0.025, 1.5, 1.8],
	[0.27, 0.00040, 170.0, 0.12, 350.0, 480.0, -320.0, -430.0, 0.040, 1.0, 4.6],
	[0.33, 0.00078, 180.0, 0.10, 360.0, 470.0, -330.0, -440.0, 0.030, 1.9, 2.2],
]
const WIDE: float = 400.0          ## élargissement de la face nord, de chaque côté
const SKI_DEPTH: float = 830.0     ## profondeur skiable au-dessus du village
static var _for: int = 0
static var _for_bare: bool = false
static var _s: PackedFloat64Array = PackedFloat64Array(SHAPES[0])
static var _lake: float = 0.0     ## niveau du lac
static var bare: bool = false     ## Val Sorbier : ni lac ni secteurs, relief d'origine
static var _pads: Array[Vector3] = []   ## replats des secteurs : x, z, hauteur


static func _load() -> void:
	_for = City.place
	_for_bare = bare
	_s = PackedFloat64Array(SHAPES[_for])
	var l: Vector4 = City.LAKES[_for]
	# Le lac se cale sur la rive la plus basse : jamais d'eau en surplomb.
	_lake = INF
	for i: int in 12:
		var a: float = TAU * float(i) / 12.0
		_lake = minf(_lake, _land(l.x + cos(a) * l.z * 1.2, l.y + sin(a) * l.w * 1.2))
	_lake -= 0.8
	_pads.clear()
	if _for == 3:
		_pads.append(Vector3(SectorLook.FORGE.x, SectorLook.FORGE.y, _land(SectorLook.FORGE.x, SectorLook.FORGE.y)))
	for s: Dictionary in Sectors.LIST:
		var q: Vector2 = Sectors.at(_for, String(s["id"]))
		_pads.append(Vector3(q.x, q.y, maxf(_land(q.x, q.y), _lake + 1.6)))


static func lake_level() -> float:
	if _for != City.place or _lake == 0.0:
		_load()
	return _lake


static func height(x: float, z: float) -> float:
	if _for != City.place or _for_bare != bare or _lake == 0.0:
		_load()
	var h: float = _land(x, z)
	if bare:
		return h
	for p: Vector3 in _pads:
		var r: float = Vector2(x - p.x, z - p.y).length()
		if r < 46.0:
			h = lerpf(p.z, h, _sstep(27.0, 46.0, r))
	var d: float = City.lake_d(x, z)
	if d < 1.35:
		h = lerpf(_lake - 2.6 * _sstep(1.0, 0.8, d) + 1.2 * _sstep(0.97, 1.1, d), h, _sstep(1.08, 1.35, d))
	return h


static func _land(x: float, z: float) -> float:
	var sd: int = _for * 100
	var h: float = -_s[8] * z
	# Face nord : montée progressive puis raide jusqu'aux sommets.
	var t: float = maxf(0.0, -215.0 - z)
	var ph: float = float(_for) * 1.7
	var ridge: float = 1.0 + 0.35 * sin(x * 0.0052 + 1.3 + ph) + 0.18 * sin(x * 0.013 + 0.4 + ph)
	var mount: float = 0.0
	var wide: float = 0.0
	if bare:
		mount = (t * _s[0] + t * t * _s[1]) * ridge
		mount += noise(x, z, 160.0, 3 + sd) * 45.0 * _sstep(0.0, 300.0, t) + noise(x, z, 70.0, 5 + sd) * 14.0 * _sstep(0.0, 200.0, t)
		mount += noise(x, z, 110.0, 7 + sd) * 26.0 * _sstep(100.0, 500.0, t)
	t = t if bare else maxf(0.0, -242.0 - z)      # front de neige : une bande plate au pied des pistes
	if not bare and t > 0.0:
		# Domaine skiable : un pan large et régulier (1 400 m de front), les parois ne se dressent qu'au-dessus.
		wide = WIDE * _sstep(0.0, 260.0, t)
		var up: float = maxf(0.0, t - SKI_DEPTH)
		var soft: float = 1.0 + (ridge - 1.0) * (0.30 + 0.70 * _sstep(SKI_DEPTH, SKI_DEPTH + 260.0, t))
		mount = (t * (_s[0] - 0.02) * _sstep(-20.0, 70.0, t) + t * t * 0.00016 + up * up * 0.0015) * soft
		var wild: float = _sstep(SKI_DEPTH - 60.0, SKI_DEPTH + 240.0, t)
		mount += noise(x, z, 210.0, 3 + sd) * lerpf(24.0, 52.0, wild) * _sstep(0.0, 300.0, t)
		mount += noise(x, z, 80.0, 5 + sd) * lerpf(4.5, 20.0, wild) * _sstep(0.0, 200.0, t) + noise(x, z, 120.0, 7 + sd) * 30.0 * wild
	h += mount
	# Adret (est) : pente douce habitée, puis crête.
	var e: float = x - _s[2] - wide
	if e > 0.0:
		h += e * _s[3] + _flank(maxf(0.0, x - _s[4] - wide) * 0.55 + maxf(0.0, x - _s[5] - wide) * 0.9, x, z)
	# Ouest : versant boisé.
	var wv: float = _s[6] - wide - x
	if wv > 0.0:
		h += _flank(wv * 0.45 + maxf(0.0, _s[7] - wide - x) * 0.8, x, z)
	# Sud lointain : la vallée descend.
	h -= maxf(0.0, z - 380.0) * 0.12
	# Massifs d'arrière-plan au sud-est et au sud-ouest (cadre de carte postale).
	var sw: float = maxf(0.0, absf(x) - 420.0) * _sstep(300.0, 700.0, z)
	if sw > 0.0:
		# Crêtes et couloirs : un versant plan se lirait comme un mur quand la caméra se tourne vers la vallée.
		var r1: float = 1.0 - absf(noise(x, z, 330.0, 17 + sd))
		var r2: float = 1.0 - absf(noise(x + z * 0.4, z, 130.0, 19 + sd))
		h += (sw * (0.22 + 0.42 * r1 * r1 + 0.10 * r2) + _sstep(40.0, 260.0, sw) * (r1 * r1 * 95.0 + r2 * r2 * 34.0 - 50.0)) * _s[9]
	# Petites ondulations du plateau.
	h += noise(x, z, 90.0, 11 + sd) * _s[10]
	return h


## Versant latéral : la pente régulière s'incurve en crête découpée au-delà de 60 m, au lieu de monter en plan incliné.
static func _flank(lin: float, x: float, z: float) -> float:
	if lin < 60.0:
		return lin
	var r1: float = 1.0 - absf(noise(x * 0.8, z, 380.0, 23 + _for * 100))
	var r2: float = 1.0 - absf(noise(x + z * 0.35, z - x * 0.35, 150.0, 29 + _for * 100))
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
	return int(round(float(int(Region.PLACES[City.place]["alt"])) + y))
