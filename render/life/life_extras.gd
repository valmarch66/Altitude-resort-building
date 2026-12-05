class_name LifeExtras
extends Node3D
## Petits détails vivants (étape 9) :
##   - cours de ski : un moniteur (veste rouge) en tête d'une file d'enfants qui serpente sur les vertes,
##     un groupe par moniteur utile (au plus 3), pendant les heures d'ouverture ;
##   - hélicoptère de secours : rare (un jour sur quatre environ, toujours le jour d'un accident),
##     il décolle du village, survole le domaine jusqu'à une piste, reste en vol stationnaire puis rentre.
## Rendu seul (lecture de la simulation). 1 MultiMesh pour les skieurs, 2 maillages pour l'hélicoptère.

const KIDS: int = 6
const GAP: float = 3.2
const LESSON_SPEED: float = 2.6
const MAX_GROUPS: int = 3
const HELI_START: float = 11.0 * 60.0    ## fenêtre de vol (minutes du jour)
const HELI_SPAN: float = 40.0            ## durée d'une rotation (minutes de jeu)
const HELI_ALT: float = 90.0

var sim: ResortSim
var atmosphere: Atmosphere
var _people: MultiMeshInstance3D
var _heli: MeshInstance3D
var _rotor: MeshInstance3D
var _time: float = 0.0
var _greens: Array[Array] = []          ## [path (haut → bas), cum]
var _key: String = ""


func setup(p_sim: ResortSim, p_atmosphere: Atmosphere) -> void:
	sim = p_sim
	atmosphere = p_atmosphere
	_people = LifeKit.multimesh(_person_mesh(), LifeKit.body_material(), MAX_GROUPS * (KIDS + 1), true, false)
	add_child(_people)
	_heli = MeshInstance3D.new()
	_heli.mesh = _heli_mesh()
	_heli.material_override = LifeKit.body_material()
	_heli.visible = false
	add_child(_heli)
	_rotor = MeshInstance3D.new()
	_rotor.mesh = _rotor_mesh()
	var rm: StandardMaterial3D = LifeKit.body_material()
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rotor.material_override = rm
	_rotor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heli.add_child(_rotor)


## Vrai si l'hélicoptère vole ce jour-là (déterministe : jour d'accident, sinon ~1 jour sur 4).
static func heli_day(day: int, accident: bool) -> bool:
	if accident:
		return true
	var h: int = (day * 7919 + 104729) % 97
	return h < 24


func _process(delta: float) -> void:
	if sim == null:
		return
	_time += delta
	_update_lessons()
	_update_heli()


func _update_lessons() -> void:
	var c: GameClock = sim.clock
	var groups: int = 0
	if c.is_open():
		groups = mini(MAX_GROUPS, sim.staff.useful_instructors(true))
	if groups > 0:
		_refresh_greens()
	if groups <= 0 or _greens.is_empty():
		_people.visible = false
		return
	var hf: Heightfield = sim.ski_area.heightfield
	var n: int = 0
	for g: int in groups:
		var pd: Array = _greens[g % _greens.size()]
		var path: PackedVector3Array = pd[0]
		var cum: PackedFloat32Array = pd[1]
		var total: float = cum[cum.size() - 1]
		var head: float = fmod(_time * LESSON_SPEED + total * float(g) * 0.41, total + float(KIDS) * GAP)
		for i: int in KIDS + 1:
			var s: float = head - float(i) * GAP
			if s < 0.0 or s > total:
				continue
			var smp: Array[Vector3] = LifeKit.sample(path, cum, s)
			var dir: Vector3 = smp[1]
			var side: Vector3 = dir.cross(Vector3.UP).normalized()
			# Virages en chasse-neige : la file serpente dans la trace du moniteur.
			var off: float = sin((s / 14.0) + float(g)) * 4.5 - Piste.WIDTH * 0.25
			var p: Vector3 = smp[0] + side * off
			p.y = LifeKit.ground(hf, p.x, p.z) + 0.1
			var sc: float = 1.4 if i == 0 else 0.95
			_people.multimesh.set_instance_transform(n, LifeKit.pose(p, dir, sc))
			_people.multimesh.set_instance_color(n, Color(0.82, 0.12, 0.14) if i == 0 else KID_COLORS[(i + g) % KID_COLORS.size()])
			n += 1
	_people.multimesh.visible_instance_count = n
	_people.visible = n > 0


func _refresh_greens() -> void:
	var parts: PackedStringArray = PackedStringArray()
	var list: Array[Piste] = []
	for p: Piste in sim.ski_area.pistes:
		if p.difficulty == Piste.Difficulty.GREEN and p.path.size() >= 2 and not sim.is_piste_closed(p.id):
			list.append(p)
			parts.append("%d:%d" % [p.id, p.path.size()])
	var key: String = ",".join(parts)
	if key == _key:
		return
	_key = key
	_greens.clear()
	for p: Piste in list:
		_greens.append([p.path, LifeKit.cumulative(p.path)])


func _update_heli() -> void:
	var c: GameClock = sim.clock
	var t: float = (c.minutes - HELI_START) / HELI_SPAN
	var fly: bool = not c.is_night() and t >= 0.0 and t <= 1.0 and not sim.ski_area.pistes.is_empty() \
			and heli_day(c.day, sim.staff.accident != "")
	_heli.visible = fly
	if not fly:
		return
	var hf: Heightfield = sim.ski_area.heightfield
	var home: Vector3 = sim.village_point()
	var p: Piste = sim.ski_area.pistes[c.day % sim.ski_area.pistes.size()]
	var target: Vector3 = p.path[p.path.size() / 2]
	# Aller (0-0,35), stationnaire (0,35-0,65), retour (0,65-1) ; montée et descente en douceur.
	var k: float
	if t < 0.35:
		k = smoothstep(0.0, 0.35, t)
	elif t < 0.65:
		k = 1.0
	else:
		k = 1.0 - smoothstep(0.65, 1.0, t)
	var pos: Vector3 = home.lerp(target, k)
	var lift: float = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.92, 1.0, t))
	var ground: float = maxf(hf.height_at(pos.x, pos.z), lerpf(home.y, target.y, k))
	var hover: float = lerpf(HELI_ALT, 35.0, smoothstep(0.3, 0.4, t) * (1.0 - smoothstep(0.6, 0.7, t)))
	pos.y = ground + 2.0 + hover * lift + sin(_time * 1.7) * 0.6
	var dir: Vector3 = (target - home) if t < 0.5 else (home - target)
	dir.y = 0.0
	var tilt: float = 0.12 if (t < 0.33 or t > 0.67) else 0.0
	var xf: Transform3D = LifeKit.pose(pos, dir, 1.6)
	xf.basis = xf.basis * Basis(Vector3.RIGHT, -tilt)
	_heli.transform = xf
	_rotor.rotation = Vector3(0.0, _time * 25.0, 0.0)


const KID_COLORS: Array[Color] = [Color(1.0, 0.78, 0.15), Color(0.2, 0.55, 0.95), Color(0.3, 0.75, 0.4),
	Color(0.95, 0.45, 0.65), Color(0.55, 0.35, 0.85), Color(1.0, 0.55, 0.2)]


## Skieur stylisé (instance teintée = veste) : skis, jambes, veste, tête au bonnet ; avant = -Z.
static func _person_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	for sx: float in [-0.13, 0.13]:
		k.box(Vector3(sx, 0.03, -0.1), Vector3(0.05, 0.02, 0.8), Color(0.2, 0.2, 0.22))
		k.box(Vector3(sx, 0.4, 0.0), Vector3(0.08, 0.38, 0.09), Color(0.16, 0.16, 0.2))
	k.box(Vector3(0, 1.05, 0.0), Vector3(0.22, 0.3, 0.14), Color(1, 1, 1))
	k.box(Vector3(0, 1.48, 0.0), Vector3(0.11, 0.12, 0.11), Color(0.93, 0.78, 0.66))
	k.box(Vector3(0, 1.63, 0.0), Vector3(0.12, 0.05, 0.12), Color(0.2, 0.2, 0.24))
	return k.commit()


## Hélicoptère de secours (avant = -Z) : cabine rouge et blanche, poutre de queue, patins, rotor arrière.
static func _heli_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var red: Color = Color(0.85, 0.12, 0.14)
	var white: Color = Color(0.94, 0.94, 0.92)
	k.box(Vector3(0, 1.6, 0.0), Vector3(0.95, 0.8, 1.8), red)
	k.box(Vector3(0, 1.45, -1.9), Vector3(0.8, 0.6, 0.25), Color(0.18, 0.24, 0.3))
	k.box(Vector3(0, 2.0, 0.0), Vector3(0.97, 0.12, 1.82), white)
	k.box(Vector3(0, 2.5, 0.2), Vector3(0.45, 0.25, 0.7), white)
	k.box(Vector3(0, 1.85, 3.4), Vector3(0.18, 0.2, 1.8), red)
	k.box(Vector3(0, 2.5, 5.0), Vector3(0.06, 0.6, 0.35), red)
	k.box(Vector3(0.12, 2.5, 5.0), Vector3(0.02, 0.7, 0.07), Color(0.2, 0.2, 0.2))
	for sx: float in [-0.85, 0.85]:
		k.box(Vector3(sx, 0.1, 0.0), Vector3(0.06, 0.05, 1.9), Color(0.25, 0.25, 0.27))
		k.box(Vector3(sx, 0.45, -0.6), Vector3(0.04, 0.35, 0.04), Color(0.25, 0.25, 0.27))
		k.box(Vector3(sx, 0.45, 0.7), Vector3(0.04, 0.35, 0.04), Color(0.25, 0.25, 0.27))
	return k.commit()


## Rotor principal : disque flou translucide et deux pales.
static func _rotor_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, 2.85, 0), Vector3(5.2, 0.02, 0.14), Color(0.15, 0.15, 0.15))
	k.box(Vector3(0, 2.85, 0), Vector3(0.14, 0.02, 5.2), Color(0.15, 0.15, 0.15))
	k.box(Vector3(0, 2.75, 0), Vector3(0.1, 0.12, 0.1), Color(0.3, 0.3, 0.3))
	return k.commit()
