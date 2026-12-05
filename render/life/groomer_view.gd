class_name GroomerView
extends Node3D
## Dameuses de nuit (étape 9) : après la fermeture des remontées et jusqu'à la nuit noire, des dameuses
## phares allumés et gyrophare orange montent puis redescendent les pistes ouvertes, en suivant leur tracé.
## Étape 11 : elles suivent les pistes choisies au bilan (ResortSim.groom.plan), une machine par piste
## au plus, dans la limite des dameuses du joueur.
## Le matin, les pistes damées paraissent fraîches (PisteView.set_freshness), puis se marquent dans la journée.
## Quatre MultiMesh (carrosserie, feux, gyrophares, halos au sol) : ≤ 4 appels de dessin, rien le jour.
## Mouvement en temps réel (images) : il continue pendant le bilan du soir, quand la simulation est en pause.

const SCALE: float = 1.4                ## échelle maquette (comme les personnages)
const SPEED: float = 5.5                ## m/s affichés (une vraie dameuse : 3-4 m/s)
const START_MIN: float = 1035.0         ## 17 h 15 : les pisteurs ont fait le balayage, les machines sortent
const END_NIGHT: float = 0.42           ## part de la nuit (main.night_progress) où elles rentrent
const MAX_GROOMERS: int = 8

var sim: ResortSim
var atmosphere: Atmosphere
var _body: MultiMeshInstance3D
var _lamps: MultiMeshInstance3D
var _beacons: MultiMeshInstance3D
var _halos: MultiMeshInstance3D
## Machines : {piste_id, s (m), up (bool), phase}
var _units: Array[Dictionary] = []
var _paths: Dictionary = {}             ## piste_id -> [PackedVector3Array (bas → haut), PackedFloat32Array]
var _key: String = ""
var _time: float = 0.0


func setup(p_sim: ResortSim, p_atmosphere: Atmosphere) -> void:
	sim = p_sim
	atmosphere = p_atmosphere
	_body = LifeKit.multimesh(_body_mesh(), LifeKit.body_material(), MAX_GROOMERS, false, true)
	_lamps = LifeKit.multimesh(_lamp_mesh(), LifeKit.lamp_material(false), MAX_GROOMERS, false, false)
	_beacons = LifeKit.multimesh(_beacon_mesh(), LifeKit.lamp_material(true), MAX_GROOMERS, true, false)
	_halos = LifeKit.multimesh(LifeKit.ground_quad(11.0, 24.0, Color(0.95, 0.86, 0.66)), LifeKit.halo_material(),
			MAX_GROOMERS, true, false)
	for mi: MultiMeshInstance3D in [_body, _lamps, _beacons, _halos]:
		add_child(mi)


## Nombre de dameuses pour `open_pistes` pistes ouvertes et un niveau de damage (0 léger, 1 complet).
static func groomer_count(open_pistes: int, grooming: int) -> int:
	if open_pistes <= 0:
		return 0
	if grooming >= ResortStaff.Grooming.FULL:
		return clampi(ceili(float(open_pistes) / 2.0), 2, MAX_GROOMERS)
	return clampi(ceili(float(open_pistes) / 4.0), 1, 3)


## Machines affichées pour `planned` pistes à damer et `groomers` dameuses : une par piste au moins,
## toutes les dameuses sortent (une piste peut en recevoir deux).
static func plan_groomer_count(planned: int, groomers: int) -> int:
	if planned <= 0:
		return 0
	return clampi(groomers, 1, MAX_GROOMERS)


## Pistes du plan de damage de ce soir, encore ouvertes et tracées.
func _planned_pistes() -> Array[Piste]:
	var out: Array[Piste] = []
	for p: Piste in _open_pistes():
		if sim.groom.plan.has(p.id):
			out.append(p)
	return out


## Fraîcheur du damage affichée sur les pistes (0..1) à une minute du jour donnée.
## Matin : velours frais (complet 1, léger 0,65), effacé par les skieurs vers 14 h ; le soir, il revient
## au fil du passage des machines.
static func freshness(minutes: float, night_p: float, grooming: int) -> float:
	var base: float = 1.0 if grooming >= ResortStaff.Grooming.FULL else 0.65
	if night_p > 0.0:
		return base * smoothstep(0.0, END_NIGHT, night_p)
	var h: float = minutes / 60.0
	return base * (1.0 - smoothstep(9.0, 14.0, h))


func _process(delta: float) -> void:
	if sim == null:
		return
	_time += delta
	var c: GameClock = sim.clock
	var night_p: float = _night_progress(c)
	PisteView.set_freshness(freshness(c.minutes, night_p, sim.staff.grooming))
	var active: bool = (not c.is_night() and c.minutes >= START_MIN) or (c.is_night() and night_p < END_NIGHT)
	if not active:
		if not _units.is_empty():
			_units.clear()
			_key = ""
			_hide()
		return
	_refresh_units()
	if _units.is_empty():
		_hide()
		return
	_advance(delta)
	_draw()


func _night_progress(c: GameClock) -> float:
	if not c.is_night():
		return 0.0
	var span: float = 1440.0 + GameClock.DAY_START - GameClock.DAY_END
	var m: float = c.minutes if c.minutes >= GameClock.DAY_END else c.minutes + 1440.0
	return clampf((m - GameClock.DAY_END) / span, 0.0, 1.0)


func _open_pistes() -> Array[Piste]:
	var out: Array[Piste] = []
	for p: Piste in sim.ski_area.pistes:
		if p.path.size() >= 2 and not sim.is_piste_closed(p.id):
			out.append(p)
	return out


## (Re)distribue les machines quand les pistes ouvertes ou le damage changent.
func _refresh_units() -> void:
	var open: Array[Piste] = _planned_pistes()
	var ids: PackedStringArray = PackedStringArray()
	for p: Piste in open:
		ids.append("%d:%d" % [p.id, p.path.size()])
	var key: String = "%d|%d|%s" % [sim.staff.grooming, sim.groom.groomers, ",".join(ids)]
	if key == _key:
		return
	_key = key
	_units.clear()
	_paths.clear()
	for p: Piste in open:
		# Le tracé d'une piste va du haut vers le bas : on le retourne (abscisse 0 = bas).
		var up: PackedVector3Array = PackedVector3Array()
		for i: int in range(p.path.size() - 1, -1, -1):
			var v: Vector3 = p.path[i]
			up.append(Vector3(v.x, LifeKit.ground(sim.ski_area.heightfield, v.x, v.z), v.z))
		_paths[p.id] = [up, LifeKit.cumulative(up)]
	var n: int = plan_groomer_count(open.size(), sim.groom.groomers)
	if open.is_empty():
		n = 0
	# Les pistes les plus longues d'abord ; machines réparties le long du tracé (pas toutes au pied).
	open.sort_custom(func(a: Piste, b: Piste) -> bool: return a.length > b.length)
	for i: int in n:
		var p: Piste = open[i % open.size()]
		var cum: PackedFloat32Array = (_paths[p.id] as Array)[1]
		var total: float = cum[cum.size() - 1]
		var f: float = fmod(0.23 + float(i) * 0.37, 1.0)
		_units.append({"piste": p.id, "s": total * f, "up": i % 3 != 2, "phase": float(i) * 1.7, "lane": float(i % 3 - 1) * 7.0})


func _advance(delta: float) -> void:
	var open: Array = _paths.keys()
	for u: Dictionary in _units:
		var cum: PackedFloat32Array = (_paths[int(u["piste"])] as Array)[1]
		var total: float = cum[cum.size() - 1]
		var s: float = float(u["s"]) + (SPEED if bool(u["up"]) else -SPEED * 1.3) * minf(delta, 0.1)
		if s >= total:
			s = total
			u["up"] = false
		elif s <= 0.0:
			# En bas : passe à une autre piste ouverte (tour du domaine), et remonte.
			s = 0.0
			u["up"] = true
			var idx: int = (open.find(int(u["piste"])) + 1 + int(u["phase"])) % open.size()
			u["piste"] = int(open[idx])
		u["s"] = s


func _draw() -> void:
	var hf: Heightfield = sim.ski_area.heightfield
	var dark: float = 0.0 if atmosphere == null else smoothstep(17.0, 17.9, atmosphere.hour)
	var n: int = _units.size()
	var halo_k: float = 0.15 + 1.0 * dark
	for i: int in n:
		var u: Dictionary = _units[i]
		var pd: Array = _paths[int(u["piste"])]
		var smp: Array[Vector3] = LifeKit.sample(pd[0], pd[1], float(u["s"]))
		var dir: Vector3 = smp[1] if bool(u["up"]) else -smp[1]
		var side: Vector3 = dir.cross(Vector3.UP).normalized()
		var pos: Vector3 = smp[0] + side * float(u["lane"])
		pos.y = LifeKit.ground(hf, pos.x, pos.z) + 0.15
		var xf: Transform3D = LifeKit.pose(pos, dir, SCALE)
		_body.multimesh.set_instance_transform(i, xf)
		_lamps.multimesh.set_instance_transform(i, xf)
		_beacons.multimesh.set_instance_transform(i, xf)
		# Gyrophare tournant : éclat bref ~1,3 fois par seconde.
		var ph: float = fmod(_time * 1.3 + float(u["phase"]), 1.0)
		var flash: float = 0.6 + 2.4 * pow(maxf(0.0, sin(ph * TAU)), 6.0)
		_beacons.multimesh.set_instance_color(i, LifeKit.BEACON * flash)
		var hpos: Vector3 = pos + dir.normalized() * (12.0 * SCALE * 0.7)
		hpos.y = LifeKit.ground(hf, hpos.x, hpos.z) + 0.6
		# Halo couché sur la pente (pas à plat : il s'enfoncerait dans le relief en montée).
		var hx: Transform3D = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), hpos)
		_halos.multimesh.set_instance_transform(i, hx)
		_halos.multimesh.set_instance_color(i, Color(halo_k, halo_k, halo_k, 1.0))
	for mi: MultiMeshInstance3D in [_body, _lamps, _beacons, _halos]:
		mi.multimesh.visible_instance_count = n
		mi.visible = true


func _hide() -> void:
	for mi: MultiMeshInstance3D in [_body, _lamps, _beacons, _halos]:
		if mi != null:
			mi.multimesh.visible_instance_count = 0
			mi.visible = false


## Position de la première dameuse affichée (captures), ou Vector3.INF.
func first_position() -> Vector3:
	if _units.is_empty() or _body == null or _body.multimesh.visible_instance_count == 0:
		return Vector3.INF
	return _body.multimesh.get_instance_transform(0).origin


## Nombre de dameuses affichées (tests, captures).
func active_count() -> int:
	return _units.size()


# --- Maillages (repère local : avant = -Z, sol = y 0, mètres réels avant SCALE) ---------------------

const RED: Color = Color(0.74, 0.12, 0.14)
const RED_DARK: Color = Color(0.52, 0.08, 0.10)
const TRACK: Color = Color(0.13, 0.13, 0.14)
const STEEL: Color = Color(0.34, 0.35, 0.37)
const GLASS: Color = Color(0.10, 0.14, 0.19)
const BLADE: Color = Color(0.80, 0.79, 0.74)


static func _body_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	# Chenilles : deux longs caissons sombres, crampons clairs dessus (bandes).
	for sx: float in [-1.55, 1.55]:
		k.box(Vector3(sx, 0.55, 0.0), Vector3(0.62, 0.55, 2.55), TRACK, MeshKit.KIND_PLAIN, false)
		for j: int in 7:
			k.box(Vector3(sx, 1.12, -2.1 + float(j) * 0.7), Vector3(0.64, 0.03, 0.12), STEEL)
		k.box(Vector3(sx, 0.55, -2.55), Vector3(0.5, 0.42, 0.12), STEEL)   # barbotin avant
	# Châssis et capot moteur.
	k.box(Vector3(0.0, 1.35, 0.3), Vector3(1.05, 0.35, 2.2), RED_DARK)
	k.box(Vector3(0.0, 1.95, 1.25), Vector3(1.1, 0.45, 1.0), RED)
	k.box(Vector3(0.0, 2.42, 1.55), Vector3(0.12, 0.25, 0.12), STEEL)    # échappement
	# Cabine : bas rouge, vitrage sombre tout autour, toit rouge avec rampe.
	k.box(Vector3(0.0, 1.95, -0.85), Vector3(1.1, 0.45, 0.95), RED)
	k.box(Vector3(0.0, 2.85, -0.85), Vector3(1.05, 0.45, 0.9), GLASS)
	k.box(Vector3(0.0, 3.36, -0.85), Vector3(1.12, 0.07, 0.98), RED)
	# Lame avant (en V léger) et ses bras.
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(sx * 0.7, 1.0, -2.75), Vector3(0.1, 0.12, 0.55), STEEL)
	k.box(Vector3(-1.4, 0.75, -3.45), Vector3(1.45, 0.62, 0.1), BLADE)
	k.box(Vector3(1.4, 0.75, -3.45), Vector3(1.45, 0.62, 0.1), BLADE)
	k.box(Vector3(0.0, 0.75, -3.5), Vector3(0.1, 0.62, 0.14), BLADE)
	k.box(Vector3(0.0, 1.4, -3.45), Vector3(2.9, 0.04, 0.14), STEEL)
	# Fraise arrière et finisseur (le peigne qui laisse le velours).
	k.box(Vector3(0.0, 1.05, 2.75), Vector3(0.15, 0.12, 0.45), STEEL)
	k.box(Vector3(0.0, 0.55, 3.35), Vector3(2.7, 0.38, 0.42), STEEL)
	k.box(Vector3(0.0, 0.9, 3.35), Vector3(2.75, 0.05, 0.5), RED)
	k.box(Vector3(0.0, 0.12, 4.05), Vector3(2.65, 0.05, 0.45), Color(0.86, 0.86, 0.84))
	return k.commit()


## Phares : rampe de toit (4), phares de cabine (2), feux de lame (2), feux arrière de travail (2).
static func _lamp_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var w: Color = LifeKit.LIGHT_WARM
	for x: float in [-0.75, -0.25, 0.25, 0.75]:
		k.box(Vector3(x, 3.5, -1.7), Vector3(0.22, 0.16, 0.1), w)
	for x: float in [-0.75, 0.75]:
		k.box(Vector3(x, 2.15, -1.83), Vector3(0.2, 0.15, 0.08), w)
		k.box(Vector3(x * 1.4, 1.15, -2.95), Vector3(0.18, 0.14, 0.08), w)
		k.box(Vector3(x, 3.5, 0.0), Vector3(0.12, 0.08, 0.05), Color(1.0, 0.86, 0.7))
	k.box(Vector3(-0.9, 2.0, 1.78), Vector3(0.1, 0.07, 0.04), Color(1.0, 0.12, 0.08))
	k.box(Vector3(0.9, 2.0, 1.78), Vector3(0.1, 0.07, 0.04), Color(1.0, 0.12, 0.08))
	return k.commit()


static func _beacon_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0.55, 3.62, -0.5), Vector3(0.2, 0.2, 0.2), Color.WHITE)
	k.box(Vector3(-0.55, 3.62, -0.5), Vector3(0.2, 0.2, 0.2), Color.WHITE)
	return k.commit()
