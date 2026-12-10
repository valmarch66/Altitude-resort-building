class_name GroomerDrive
extends RefCounted
## Dameuse pilotée (étape 13, lot U) : simulation pure d'une séance de damage à la main.
##
## La piste est découpée en cellules : une rangée tous les ROW_STEP mètres le long du tracé, LANES
## couloirs sur sa largeur. Rouler sur une cellule la dame. À la fin (chrono écoulé ou « Terminer »),
## la qualité de neige de la piste monte selon la part damée (PisteGrooming.hand_groom) et un score
## est calculé (cellules, couverture, temps restant).
## Commandes : `step(dt, input)` avec input.y = accélérateur (-1 recul .. 1 avant), input.x = direction.

const DURATION: float = 90.0          ## secondes de chrono
const MAX_SPEED: float = 11.0         ## m/s (maquette : un peu plus vite qu'une vraie dameuse)
const REVERSE_SPEED: float = 4.0
const ACCEL: float = 6.0
const TURN_RATE: float = 1.6          ## rad/s à pleine vitesse
const ROW_STEP: float = 10.0          ## = Piste.SAMPLE_STEP
const LANES: int = 3
const BLADE: float = 4.5              ## demi-largeur de la lame (m) : une passe couvre un peu plus qu'un couloir étroit
const MAX_GAIN: float = 70.0          ## points de qualité gagnés pour une piste entièrement damée
const POINTS_PER_CELL: int = 10

var piste_id: int = -1
var piste_name: String = ""
var path: PackedVector3Array = PackedVector3Array()
var half_widths: PackedFloat32Array = PackedFloat32Array()
var pos: Vector2 = Vector2.ZERO
var heading: float = 0.0              ## angle (rad) dans le plan xz : direction = (sin, cos)
var speed: float = 0.0
var time_left: float = DURATION
var groomed: PackedByteArray = PackedByteArray()
var groomed_count: int = 0
var finished: bool = false
var result: Dictionary = {}
var _near_i: int = 0


## Prépare la séance sur une piste : départ au sommet, dans le sens de la descente.
func setup(p: Piste) -> bool:
	if p == null or p.path.size() < 3:
		return false
	piste_id = p.id
	piste_name = p.name
	path = p.path
	half_widths = p.half_widths
	groomed = PackedByteArray()
	groomed.resize(path.size() * LANES)
	groomed_count = 0
	pos = Vector2(path[0].x, path[0].z)
	var d: Vector3 = path[mini(2, path.size() - 1)] - path[0]
	heading = atan2(d.x, d.z)
	speed = 0.0
	time_left = DURATION
	finished = false
	result = {}
	_near_i = 0
	_mark()
	return true


func cell_count() -> int:
	return groomed.size()


func coverage() -> float:
	return float(groomed_count) / float(maxi(1, groomed.size()))


func direction() -> Vector2:
	return Vector2(sin(heading), cos(heading))


func half_width_at(i: int) -> float:
	if i >= 0 and i < half_widths.size():
		return half_widths[i]
	return Piste.WIDTH * 0.5


## Avance d'un pas. Renvoie false une fois la séance terminée.
func step(dt: float, input: Vector2) -> bool:
	if finished:
		return false
	time_left = maxf(0.0, time_left - dt)
	var throttle: float = clampf(input.y, -1.0, 1.0)
	var target: float = throttle * (MAX_SPEED if throttle >= 0.0 else REVERSE_SPEED)
	speed = move_toward(speed, target, ACCEL * dt)
	var grip: float = clampf(absf(speed) / 3.0, 0.0, 1.0)
	heading -= clampf(input.x, -1.0, 1.0) * TURN_RATE * grip * dt * signf(speed if absf(speed) > 0.01 else 1.0)
	pos += direction() * speed * dt
	_mark()
	if time_left <= 0.0:
		return false
	return true


## Indice de l'échantillon du tracé le plus proche (recherche locale autour du dernier).
func nearest_index() -> int:
	var n: int = path.size()
	var best: int = _near_i
	var best_d: float = INF
	var lo: int = maxi(0, _near_i - 8)
	var hi: int = mini(n - 1, _near_i + 8)
	if _near_i == 0 or absf(Vector2(path[_near_i].x, path[_near_i].z).distance_to(pos)) > 60.0:
		lo = 0
		hi = n - 1
	for i: int in range(lo, hi + 1):
		var d: float = Vector2(path[i].x, path[i].z).distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = i
	_near_i = best
	return best


## Écart latéral signé (m) au tracé à l'échantillon i (positif à droite de la descente).
func lateral_offset(i: int) -> float:
	var n: int = path.size()
	var a: Vector3 = path[maxi(0, i - 1)]
	var b: Vector3 = path[mini(n - 1, i + 1)]
	var t: Vector2 = Vector2(b.x - a.x, b.z - a.z).normalized()
	var rel: Vector2 = pos - Vector2(path[i].x, path[i].z)
	return t.x * rel.y - t.y * rel.x


## Vrai si la dameuse est sur la piste (dans sa largeur, avec une petite marge).
func on_piste() -> bool:
	var i: int = nearest_index()
	return absf(lateral_offset(i)) <= half_width_at(i) + 2.0


func _mark() -> void:
	if path.is_empty():
		return
	var i: int = nearest_index()
	var hw: float = maxf(half_width_at(i), 1.0)
	var off: float = lateral_offset(i)
	if absf(off) > hw + BLADE:
		return
	var lane_w: float = 2.0 * hw / float(LANES)
	for lane: int in LANES:
		var c: float = -hw + lane_w * (float(lane) + 0.5)
		if absf(c - off) <= lane_w * 0.5 + BLADE * 0.5:
			for di: int in [-1, 0]:
				var row: int = i + di
				if row < 0 or row >= path.size():
					continue
				var k: int = row * LANES + lane
				if groomed[k] == 0:
					groomed[k] = 1
					groomed_count += 1


func is_groomed(row: int, lane: int) -> bool:
	var k: int = row * LANES + lane
	return k >= 0 and k < groomed.size() and groomed[k] == 1


func score() -> int:
	var s: int = groomed_count * POINTS_PER_CELL
	if coverage() >= 0.95:
		s += int(time_left * 10.0)   # bonus de chrono pour une piste entière
	return s


## Étoiles (0..3) selon la couverture.
func stars() -> int:
	var c: float = coverage()
	if c >= 0.9:
		return 3
	if c >= 0.6:
		return 2
	if c >= 0.25:
		return 1
	return 0


## Termine la séance et applique le damage à la piste. Renvoie le résultat (aussi gardé dans `result`).
func finish(groom: PisteGrooming) -> Dictionary:
	if finished:
		return result
	finished = true
	var before: float = groom.quality_of(piste_id) if groom != null else 0.0
	var gain: float = MAX_GAIN * coverage()
	var after: float = groom.hand_groom(piste_id, gain) if groom != null and gain > 0.0 else before
	result = {"piste_id": piste_id, "piste_name": piste_name, "coverage": coverage(), "score": score(),
		"stars": stars(), "before": before, "after": after, "time_left": time_left}
	return result
