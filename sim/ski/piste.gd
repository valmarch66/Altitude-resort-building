class_name Piste
extends RefCounted
## Piste de ski : tracé posé sur le relief, du départ (haut) à l'arrivée (bas). Simulation pure.
## Le joueur donne des points de passage (plan xz, mètres monde) ; la piste est rééchantillonnée
## tous les SAMPLE_STEP mètres sur le relief, et sa difficulté se déduit de la pente la plus forte.

enum Difficulty { GREEN, BLUE, RED, BLACK }

const SAMPLE_STEP: float = 10.0       ## pas de rééchantillonnage (m)
const SLOPE_WINDOW: float = 30.0      ## pente mesurée sur 30 m (lisse les bosses de maille)
const WIDTH: float = 28.0             ## largeur damée par défaut (m) : pistes des anciennes sauvegardes
const MIN_WIDTH: float = 18.0         ## passage étroit (les skieurs gardent leur couloir)
const MAX_WIDTH: float = 48.0         ## boulevard
const WIDTH_STEP: float = 4.0         ## un appui sur « élargir » ou « rétrécir »
## Largeur proposée selon la couleur voulue : verte large et rassurante, noire étroite.
const DEFAULT_WIDTHS: Array[float] = [34.0, 28.0, 24.0, 20.0]
const SECTION_MIN: float = 70.0       ## un tronçon affiché fait au moins 70 m…
const SECTION_MAX: float = 220.0      ## … et au plus 220 m
## Défauts par échantillon (Piste.flags) : couleur de faisabilité de l'éditeur.
const FLAG_STEEP: int = 1
const FLAG_CLIMB: int = 2
const FLAG_CONFLICT: int = 4
const MIN_LENGTH: float = 120.0
const MIN_DROP: float = 25.0          ## dénivelé minimal départ → arrivée
const MAX_CLIMB: float = 8.0          ## remontée tolérée (m) : petites bosses permises ; au-delà, on pousse sur les bâtons
const MAX_SLOPE_PCT: float = 100.0    ## 45° : au-delà, c'est de l'alpinisme
## Seuils de pente (en %, sur la fenêtre la plus raide) : vert ≤ 25 %, bleu ≤ 40 %, rouge ≤ 60 %, noir au-delà.
const LIMITS_PCT: Array[float] = [25.0, 40.0, 60.0]
const MAX_TURN_DEG: float = 115.0     ## changement de direction maximal à un point de passage
const COST_BASE: int = 500
const COST_PER_M: int = 6             ## damage, balisage, filets

var id: int = 0
var name: String = ""
var waypoints: PackedVector2Array = PackedVector2Array()   ## points donnés par le joueur (xz)
## Largeur (m) de chaque tronçon entre deux points de passage (taille = points - 1). Vide = WIDTH partout
## (pistes des anciennes sauvegardes : clé « widths » absente).
var widths: PackedFloat32Array = PackedFloat32Array()
var path: PackedVector3Array = PackedVector3Array()        ## tracé rééchantillonné sur le relief
var length: float = 0.0
var drop: float = 0.0
var max_slope_pct: float = 0.0
var mean_slope_pct: float = 0.0                           ## dénivelé / longueur (%)
var seg_of: PackedInt32Array = PackedInt32Array()          ## tronçon du joueur de chaque échantillon
var half_widths: PackedFloat32Array = PackedFloat32Array() ## demi-largeur (m) à chaque échantillon, transitions douces
var sample_slope: PackedFloat32Array = PackedFloat32Array()  ## pente (%) sur la fenêtre qui part de l'échantillon
var flags: PackedByteArray = PackedByteArray()             ## défauts par échantillon (FLAG_*), pour l'éditeur
var difficulty: int = Difficulty.GREEN
var errors: PackedStringArray = PackedStringArray()       ## raisons d'invalidité, en français, pour l'interface
## Jonction (calculée par SkiArea, jamais sauvegardée : elle se déduit du tracé) : piste rejointe (0 = aucune)
## et premier échantillon de la queue commune avec elle (-1 = aucune). Le rendu ne redessine pas la queue.
var join_id: int = 0
var shared_from: int = -1
## Embranchement (calculé par SkiArea, jamais sauvegardé) : piste dont celle-ci part (0 = départ d'une
## gare) et échantillon de cette piste où elle s'en détache (-1 = aucun).
var branch_of: int = 0
var branch_at: int = -1


## Construit une piste à partir de points de passage. Vérifier `is_valid()` ensuite.
static func create(hf: Heightfield, points: PackedVector2Array, p_widths: PackedFloat32Array = PackedFloat32Array()) -> Piste:
	var p: Piste = Piste.new()
	p.waypoints = points
	p.widths = p_widths
	p.rebuild(hf)
	return p


## Largeur du tronçon `seg` (entre les points seg et seg + 1).
func width_of(seg: int) -> float:
	if seg >= 0 and seg < widths.size():
		return clampf(widths[seg], MIN_WIDTH, MAX_WIDTH)
	return WIDTH


## Demi-largeur la plus grande (dégagement de la forêt, emprise interdite aux bâtiments).
func max_half_width() -> float:
	var m: float = WIDTH * 0.5 if half_widths.is_empty() else 0.0
	for h: float in half_widths:
		m = maxf(m, h)
	return m


## Demi-largeur à l'échantillon i (WIDTH / 2 hors du tracé).
func half_width_at(i: int) -> float:
	return half_widths[clampi(i, 0, half_widths.size() - 1)] if not half_widths.is_empty() else WIDTH * 0.5


## Largeur moyenne (m), pondérée par la longueur : le prix en dépend.
func mean_width() -> float:
	if half_widths.is_empty():
		return WIDTH
	var t: float = 0.0
	for h: float in half_widths:
		t += h
	return t / float(half_widths.size()) * 2.0


static func default_width(difficulty: int) -> float:
	return DEFAULT_WIDTHS[clampi(difficulty, 0, 3)]


## Marque un défaut sur les échantillons [from, to] (couleur de faisabilité de l'éditeur).
func mark(from: int, to: int, flag: int) -> void:
	for i: int in range(maxi(from, 0), mini(to, flags.size() - 1) + 1):
		flags[i] |= flag


## Tronçons affichés par l'éditeur : coupés aux points de passage, regroupés pour faire au moins
## SECTION_MIN m et au plus SECTION_MAX m. Chacun : {from, to (échantillons), mean, max (pente %),
## ok (aucun défaut), width (m), mid (Vector3), seg (tronçon du joueur au milieu)}.
func sections() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n: int = path.size()
	if n < 2:
		return out
	var cuts: PackedInt32Array = PackedInt32Array([0])
	var run: float = 0.0
	for i: int in range(1, n):
		run += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
		var at_wp: bool = i < n - 1 and seg_of[i] != seg_of[i - 1]
		if (at_wp and run >= SECTION_MIN) or run >= SECTION_MAX:
			cuts.append(i)
			run = 0.0
	if cuts.size() > 1 and run < SECTION_MIN * 0.6:
		cuts.remove_at(cuts.size() - 1)   # dernier bout trop court : rattaché au tronçon précédent
	cuts.append(n - 1)
	for c: int in range(1, cuts.size()):
		var a: int = cuts[c - 1]
		var b: int = cuts[c]
		if b <= a:
			continue
		var len_ab: float = 0.0
		var mx: float = 0.0
		var ok: bool = true
		for i: int in range(a + 1, b + 1):
			len_ab += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
		for i: int in range(a, b + 1):
			if i < b or b == n - 1:
				mx = maxf(mx, sample_slope[i] if i < sample_slope.size() else 0.0)
			if i < flags.size() and flags[i] != 0:
				ok = false
		var mid: int = (a + b) / 2
		out.append({"from": a, "to": b, "mean": (path[a].y - path[b].y) / maxf(len_ab, 1.0) * 100.0,
			"max": mx, "ok": ok, "width": half_widths[mid] * 2.0, "mid": path[mid], "seg": seg_of[mid],
			"length": len_ab})
	return out


func is_valid() -> bool:
	return errors.is_empty()


## Prix : la largeur moyenne compte (une piste de 28 m garde le prix d'avant).
func cost() -> int:
	return COST_BASE + int(round(length * COST_PER_M * mean_width() / WIDTH))


func start() -> Vector3:
	return path[0] if not path.is_empty() else Vector3.ZERO


func finish() -> Vector3:
	return path[path.size() - 1] if not path.is_empty() else Vector3.ZERO


## Recalcule le tracé, les mesures et les erreurs (après modification des points).
func rebuild(hf: Heightfield) -> void:
	errors = PackedStringArray()
	var rs: Array = resample_segs(hf, waypoints, SAMPLE_STEP)
	path = rs[0]
	seg_of = rs[1]
	_compute_half_widths()
	flags = PackedByteArray()
	flags.resize(path.size())
	sample_slope = PackedFloat32Array()
	sample_slope.resize(path.size())
	length = 0.0
	for i: int in range(1, path.size()):
		length += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
	if waypoints.size() < 2 or path.size() < 2:
		drop = 0.0
		max_slope_pct = 0.0
		mean_slope_pct = 0.0
		errors.append("Trace au moins deux points.")
		return
	drop = path[0].y - path[path.size() - 1].y
	mean_slope_pct = drop / maxf(length, 1.0) * 100.0
	_measure_slopes()
	difficulty = difficulty_for(max_slope_pct)
	var s: float = hf.world_size()
	for wp: Vector2 in waypoints:
		if wp.x < 0.0 or wp.y < 0.0 or wp.x > s or wp.y > s:
			errors.append("La piste sort de la carte : reste dans la vallée.")
			break
	if length < MIN_LENGTH:
		errors.append("Piste trop courte (%d m sur %d) : touche plus bas pour l'allonger." % [int(length), int(MIN_LENGTH)])
	if drop < MIN_DROP:
		errors.append("La piste doit descendre (%d m seulement) : finis-la plus bas dans la pente." % int(drop))
	if max_slope_pct > MAX_SLOPE_PCT:
		errors.append("Trop raide (%d %%) : passe en biais, ou ajoute un virage pour adoucir." % int(max_slope_pct))
	if _max_climb() > MAX_CLIMB:
		errors.append("La piste remonte de %d m : évite le creux en passant à côté, ou annule le dernier point." % int(round(_max_climb())))
	if _max_turn_deg() > MAX_TURN_DEG:
		errors.append("Virage trop serré : ajoute un point intermédiaire pour l'arrondir.")
	if _overlaps_itself():
		errors.append("La piste se recoupe : écarte les virages.")


static func difficulty_for(slope_pct: float) -> int:
	for i: int in LIMITS_PCT.size():
		if slope_pct <= LIMITS_PCT[i]:
			return i
	return Difficulty.BLACK


static func difficulty_name(d: int) -> String:
	return ["Verte", "Bleue", "Rouge", "Noire"][clampi(d, 0, 3)]


## Rééchantillonne une polyligne xz tous les `step` mètres et pose chaque point sur le relief.
static func resample(hf: Heightfield, points: PackedVector2Array, step: float) -> PackedVector3Array:
	return resample_segs(hf, points, step)[0]


## Comme resample ; renvoie [échantillons, tronçon (point de départ) de chaque échantillon].
static func resample_segs(hf: Heightfield, points: PackedVector2Array, step: float) -> Array:
	var out: PackedVector3Array = PackedVector3Array()
	if points.is_empty():
		return [out, PackedInt32Array()]
	var sg: PackedInt32Array = PackedInt32Array([0])
	out.append(Vector3(points[0].x, hf.height_at(points[0].x, points[0].y), points[0].y))
	var carry: float = 0.0
	for i: int in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var seg: float = a.distance_to(b)
		var d: float = step - carry
		while d < seg:
			var q: Vector2 = a.lerp(b, d / seg)
			out.append(Vector3(q.x, hf.height_at(q.x, q.y), q.y))
			sg.append(i - 1)
			d += step
		carry = seg - (d - step)
	var last: Vector2 = points[points.size() - 1]
	if out.size() == 1 or Vector2(out[out.size() - 1].x, out[out.size() - 1].z).distance_to(last) > 0.5:
		out.append(Vector3(last.x, hf.height_at(last.x, last.y), last.y))
		sg.append(maxi(points.size() - 2, 0))
	return [out, sg]


## Demi-largeur par échantillon : largeur du tronçon, transitions adoucies sur ±20 m.
func _compute_half_widths() -> void:
	var n: int = path.size()
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(n)
	for i: int in n:
		raw[i] = width_of(seg_of[i] if i < seg_of.size() else 0) * 0.5
	half_widths = PackedFloat32Array()
	half_widths.resize(n)
	for i: int in n:
		var t: float = 0.0
		var c: int = 0
		for k: int in range(maxi(i - 2, 0), mini(i + 3, n)):
			t += raw[k]
			c += 1
		half_widths[i] = t / float(c)


func _measure_slopes() -> void:
	max_slope_pct = 0.0
	var n: int = maxi(1, int(round(SLOPE_WINDOW / SAMPLE_STEP)))
	for i: int in range(0, path.size() - 1):
		var j: int = mini(i + n, path.size() - 1)
		var run: float = 0.0
		for k: int in range(i + 1, j + 1):
			run += Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z).length()
		if run < 1.0:
			continue
		var fall: float = path[i].y - path[j].y
		var pct: float = fall / run * 100.0
		sample_slope[i] = pct
		max_slope_pct = maxf(max_slope_pct, pct)
		if pct > MAX_SLOPE_PCT:
			mark(i, j, FLAG_STEEP)
	if path.size() >= 2:
		sample_slope[path.size() - 1] = sample_slope[path.size() - 2]


## Plus fort changement de direction (°) aux points de passage du joueur.
func _max_turn_deg() -> float:
	var worst: float = 0.0
	for i: int in range(1, waypoints.size() - 1):
		var a: Vector2 = waypoints[i] - waypoints[i - 1]
		var b: Vector2 = waypoints[i + 1] - waypoints[i]
		if a.length() > 0.5 and b.length() > 0.5:
			var deg: float = rad_to_deg(absf(a.angle_to(b)))
			worst = maxf(worst, deg)
			if deg > MAX_TURN_DEG:
				var k: int = sample_of_waypoint(i)
				mark(k - 1, k + 1, FLAG_CONFLICT)
	return worst


## Premier échantillon du tronçon qui part du point de passage i (≈ position du point i).
func sample_of_waypoint(i: int) -> int:
	if i <= 0:
		return 0
	for k: int in seg_of.size():
		if seg_of[k] >= i:
			return k
	return path.size() - 1


## Vrai si deux portions éloignées le long du tracé se superposent (zig-zag trop serré).
func _overlaps_itself() -> bool:
	var gap: int = int(ceil(WIDTH * 2.5 / SAMPLE_STEP))   # points voisins le long du tracé : ignorés
	var min_d2: float = (WIDTH * 0.8) * (WIDTH * 0.8)
	for i: int in range(0, path.size(), 2):
		for j: int in range(i + gap, path.size(), 2):
			var dx: float = path[i].x - path[j].x
			var dz: float = path[i].z - path[j].z
			if dx * dx + dz * dz < min_d2:
				mark(i - 1, i + 1, FLAG_CONFLICT)
				mark(j - 1, j + 1, FLAG_CONFLICT)
				return true
	return false


## Plus forte remontée cumulée sur le tracé (m) : un creux entre deux points plus hauts.
func _max_climb() -> float:
	var lowest: float = INF
	var worst: float = 0.0
	for i: int in path.size():
		var p: Vector3 = path[i]
		lowest = minf(lowest, p.y)
		worst = maxf(worst, p.y - lowest)
		if p.y - lowest > MAX_CLIMB and i < flags.size():
			flags[i] |= FLAG_CLIMB
	return worst


func to_dict() -> Dictionary:
	var pts: Array[float] = []
	for w: Vector2 in waypoints:
		pts.append(w.x)
		pts.append(w.y)
	var d: Dictionary = {"id": id, "name": name, "points": pts}
	if not widths.is_empty():
		var ws: Array[float] = []
		for w: float in widths:
			ws.append(w)
		d["widths"] = ws   # clé facultative (étape 12) : absente = WIDTH partout
	return d


static func from_dict(hf: Heightfield, d: Dictionary) -> Piste:
	var pts: PackedVector2Array = PackedVector2Array()
	var raw: Array = d.get("points", [])
	for i: int in range(0, raw.size() - 1, 2):
		pts.append(Vector2(float(raw[i]), float(raw[i + 1])))
	var ws: PackedFloat32Array = PackedFloat32Array()
	var raw_w: Variant = d.get("widths", [])
	if raw_w is Array:
		for w: Variant in raw_w:
			ws.append(clampf(float(w), MIN_WIDTH, MAX_WIDTH))
	var p: Piste = Piste.create(hf, pts, ws)
	p.id = int(d.get("id", 0))
	p.name = String(d.get("name", ""))
	return p
