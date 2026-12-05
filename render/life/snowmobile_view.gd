class_name SnowmobileView
extends Node3D
## Base motoneige (étape 9) : rendu de chaque Base motoneige du village (BuildingCatalog.SNOWMOBILE) :
## hangar bois et pierre au toit enneigé, machines garées, pompe, drapeaux ; circuit balisé (trace tassée
## et jalons orange) en boucle autour de la base, côté montagne ; motoneiges qui y circulent en journée
## et convoi aux phares le soir (17 h 15 → début de nuit, y compris pendant le bilan).
## Le bâtiment lui-même (dalle, repère, fiche) reste celui de BuildingView ; cette vue ajoute le modèle.
## Appels de dessin : par base 3 (hangar, feux du hangar, trace) + 1 (jalons) ; machines : 3 MultiMesh partagés.

const SCALE: float = 1.4
const LOOP_A: float = 80.0              ## demi-grand axe du circuit (m)
const LOOP_B: float = 48.0              ## demi-petit axe
const DAY_SPEED: float = 9.0            ## m/s affichés
const CONVOY_SPEED: float = 6.5
const CONVOY_GAP: float = 13.0
const MAX_SLEDS: int = 12
const DAY_FROM: float = 570.0           ## 9 h 30 : premières balades
const DAY_TO: float = 990.0             ## 16 h 30
const EVENING_FROM: float = 1035.0      ## 17 h 15 : sortie aux phares

var sim: ResortSim
var atmosphere: Atmosphere
var _key: String = ""
var _bases: Array[Dictionary] = []      ## {root, lamps (MeshInstance3D), loop, cum, level}
var _sleds: MultiMeshInstance3D
var _sled_lamps: MultiMeshInstance3D
var _halos: MultiMeshInstance3D
var _time: float = 0.0
var _hangar_lamp_mat: StandardMaterial3D


func setup(p_sim: ResortSim, p_atmosphere: Atmosphere) -> void:
	sim = p_sim
	atmosphere = p_atmosphere
	_sleds = LifeKit.multimesh(sled_mesh(), LifeKit.body_material(), MAX_SLEDS * 2, true, true)
	_sled_lamps = LifeKit.multimesh(_sled_lamp_mesh(), LifeKit.lamp_material(false), MAX_SLEDS * 2, false, false)
	_halos = LifeKit.multimesh(LifeKit.ground_quad(5.0, 11.0, Color(0.5, 0.46, 0.38)), LifeKit.halo_material(),
			MAX_SLEDS * 2, true, false)
	_hangar_lamp_mat = LifeKit.lamp_material(false)
	for mi: MultiMeshInstance3D in [_sleds, _sled_lamps, _halos]:
		add_child(mi)


## Machines en circulation pour un niveau de base : en journée, puis en convoi le soir.
static func day_count(level: int) -> int:
	return [3, 5, 6][clampi(level, 1, 3) - 1]


static func convoy_count(level: int) -> int:
	return [5, 7, 9][clampi(level, 1, 3) - 1]


func _process(delta: float) -> void:
	if sim == null or sim.village == null:
		return
	_time += delta
	_refresh_bases()
	if _bases.is_empty():
		_sleds.visible = false
		_sled_lamps.visible = false
		_halos.visible = false
		return
	var c: GameClock = sim.clock
	var m: float = c.minutes
	var evening: bool = (not c.is_night() and m >= EVENING_FROM) or (c.is_night() and _night_p(c) < GroomerView.END_NIGHT)
	var day: bool = not c.is_night() and m >= DAY_FROM and m <= DAY_TO
	var dark: float = 0.0 if atmosphere == null else smoothstep(16.8, 17.8, atmosphere.hour)
	_hangar_lamp_mat.albedo_color = Color(1.0, 0.82, 0.55) * lerpf(0.35, 1.7, dark)
	var n: int = 0
	var hf: Heightfield = sim.ski_area.heightfield
	for b: Dictionary in _bases:
		var count: int = convoy_count(int(b["level"])) if evening else (day_count(int(b["level"])) if day else 0)
		var loop: PackedVector3Array = b["loop"]
		var cum: PackedFloat32Array = b["cum"]
		var total: float = cum[cum.size() - 1]
		for i: int in count:
			if n >= MAX_SLEDS * 2:
				break
			var s: float
			if evening:
				s = fmod(_time * CONVOY_SPEED - float(i) * CONVOY_GAP + total * 10.0, total)
			else:
				var sp: float = DAY_SPEED * (0.85 + 0.1 * float(i % 3))
				s = fmod(_time * sp + total * float(i) / float(count), total)
			var smp: Array[Vector3] = LifeKit.sample(loop, cum, s)
			var pos: Vector3 = smp[0]
			pos.y = LifeKit.ground(hf, pos.x, pos.z) + 0.1
			var xf: Transform3D = LifeKit.pose(pos, smp[1], SCALE)
			_sleds.multimesh.set_instance_transform(n, xf)
			_sleds.multimesh.set_instance_color(n, JACKETS[(i + int(b["level"])) % JACKETS.size()])
			_sled_lamps.multimesh.set_instance_transform(n, xf)
			var d: Vector3 = Vector3(smp[1].x, 0.0, smp[1].z).normalized()
			var hp: Vector3 = pos + d * 8.0
			hp.y = LifeKit.ground(hf, hp.x, hp.z) + 0.4
			_halos.multimesh.set_instance_transform(n, Transform3D(Basis.looking_at(d, Vector3.UP), hp))
			var hk: float = dark * 0.9
			_halos.multimesh.set_instance_color(n, Color(hk, hk, hk, 1.0))
			n += 1
	_sleds.multimesh.visible_instance_count = n
	_sled_lamps.multimesh.visible_instance_count = n
	_halos.multimesh.visible_instance_count = n if dark > 0.05 else 0
	_sleds.visible = n > 0
	_sled_lamps.visible = n > 0
	_halos.visible = n > 0 and dark > 0.05


func _night_p(c: GameClock) -> float:
	var span: float = 1440.0 + GameClock.DAY_START - GameClock.DAY_END
	return clampf((c.minutes - GameClock.DAY_END) / span, 0.0, 1.0)


## Nombre de motoneiges affichées (tests, captures).
func moving_count() -> int:
	return _sleds.multimesh.visible_instance_count if _sleds != null else 0


func _refresh_bases() -> void:
	var parts: PackedStringArray = PackedStringArray()
	var list: Array[Building] = []
	for b: Building in sim.village.buildings:
		if b.type_id == BuildingCatalog.SNOWMOBILE:
			list.append(b)
			parts.append("%d:%d:%s:%d" % [b.id, b.level, str(b.xz), b.rotation])
	var key: String = ",".join(parts)
	if key == _key:
		return
	_key = key
	for b: Dictionary in _bases:
		(b["root"] as Node3D).queue_free()
	_bases.clear()
	for b: Building in list:
		_bases.append(_build_base(b))


func _build_base(b: Building) -> Dictionary:
	var hf: Heightfield = sim.ski_area.heightfield
	var root: Node3D = Node3D.new()
	root.name = "SnowmobileBase%d" % b.id
	add_child(root)
	var f: Vector2 = b.facing()
	var basis: Basis = Basis(Vector3.UP, atan2(f.x, f.y))
	var y: float = hf.height_at(b.xz.x, b.xz.y)
	var xf: Transform3D = Transform3D(basis, Vector3(b.xz.x, y + 0.05, b.xz.y))
	var lv: int = clampi(b.level, 1, 3)
	var hangar: MeshInstance3D = MeshInstance3D.new()
	hangar.mesh = base_mesh(lv)
	hangar.material_override = LifeKit.body_material()
	hangar.transform = xf
	root.add_child(hangar)
	var lamps: MeshInstance3D = MeshInstance3D.new()
	lamps.mesh = _base_lamp_mesh(lv)
	lamps.material_override = _hangar_lamp_mat
	lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamps.transform = xf
	root.add_child(lamps)
	# Circuit : boucle posée à côté de la base, dans la direction qui coupe le moins de pistes et de
	# remontées (8 directions × 2 tailles essayées), de préférence côté opposé au village.
	var vc: Vector2 = sim.village.buildable_rect().get_center()
	var away: Vector2 = (b.xz - vc).normalized()
	if away.length() < 0.5:
		away = Vector2(0, -1)
	var obstacles: PackedVector2Array = _obstacle_points()
	var best: PackedVector3Array = PackedVector3Array()
	var best_score: float = INF
	for size: float in [1.0, 0.7]:
		for i: int in 8:
			var dir: Vector2 = away.rotated(TAU * float(i) / 8.0)
			var cand: PackedVector3Array = _loop(b.xz, dir, size)
			var hits: int = 0
			for p: Vector3 in cand:
				for o: Vector2 in obstacles:
					if absf(o.x - p.x) < 24.0 and absf(o.y - p.z) < 24.0 and o.distance_to(Vector2(p.x, p.z)) < 22.0:
						hits += 1
						break
			var score: float = float(hits) * 10.0 + float(i if i <= 4 else 8 - i) + (1.0 - size) * 6.0
			if score < best_score:
				best_score = score
				best = cand
	var loop: PackedVector3Array = best
	var cum: PackedFloat32Array = LifeKit.cumulative(loop)
	root.add_child(_track_mesh(loop))
	root.add_child(_poles(loop, cum))
	return {"root": root, "loop": loop, "cum": cum, "level": lv}


## Boucle irrégulière (un vrai circuit plutôt qu'un anneau) à côté de `base`, dans la direction `dir`.
func _loop(base: Vector2, dir: Vector2, size: float) -> PackedVector3Array:
	var hf: Heightfield = sim.ski_area.heightfield
	var s: float = hf.world_size()
	var center: Vector2 = base + dir * (LOOP_B * size + 22.0)
	var major: Vector2 = Vector2(-dir.y, dir.x)
	var loop: PackedVector3Array = PackedVector3Array()
	var steps: int = 72
	for i: int in steps + 1:
		var a: float = TAU * float(i) / float(steps)
		var r: float = (1.0 + 0.12 * sin(a * 2.0 + 0.7) + 0.06 * sin(a * 3.0)) * size
		var p: Vector2 = center + (major * cos(a) * LOOP_A - dir * sin(a) * LOOP_B) * r
		p = p.clamp(Vector2(8, 8), Vector2(s - 8, s - 8))
		loop.append(Vector3(p.x, LifeKit.ground(hf, p.x, p.y), p.y))
	return loop


## Points (xz) des pistes et des lignes de remontée, tous les ~10 m, à éviter par le circuit.
func _obstacle_points() -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for p: Piste in sim.ski_area.pistes:
		for v: Vector3 in p.path:
			out.append(Vector2(v.x, v.z))
	for l: Lift in sim.ski_area.lifts:
		var a: Vector2 = Vector2(l.bottom.x, l.bottom.z)
		var c: Vector2 = Vector2(l.top.x, l.top.z)
		var n: int = maxi(1, int(a.distance_to(c) / 10.0))
		for i: int in n + 1:
			out.append(a.lerp(c, float(i) / float(n)))
	return out


## Trace tassée du circuit : ruban gris bleuté translucide, 5 m de large, posé sur les facettes.
func _track_mesh(loop: PackedVector3Array) -> MeshInstance3D:
	var hf: Heightfield = sim.ski_area.heightfield
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: float = 2.6
	var prev_l: Vector3 = Vector3.ZERO
	var prev_r: Vector3 = Vector3.ZERO
	for i: int in loop.size():
		var a: Vector3 = loop[maxi(i - 1, 0)]
		var bb: Vector3 = loop[mini(i + 1, loop.size() - 1)]
		var d: Vector3 = Vector3(bb.x - a.x, 0.0, bb.z - a.z).normalized()
		var side: Vector3 = d.cross(Vector3.UP) * half
		var l: Vector3 = loop[i] + side
		var r: Vector3 = loop[i] - side
		l.y = LifeKit.ground(hf, l.x, l.z) + 0.18
		r.y = LifeKit.ground(hf, r.x, r.z) + 0.18
		if i > 0:
			for v: Vector3 in [prev_l, prev_r, r, prev_l, r, l]:
				st.set_color(Color(0.80, 0.83, 0.90, 0.55))
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		prev_l = l
		prev_r = r
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Jalons orange et noirs des deux côtés, tous les 16 m (un MultiMesh).
func _poles(loop: PackedVector3Array, cum: PackedFloat32Array) -> MultiMeshInstance3D:
	var hf: Heightfield = sim.ski_area.heightfield
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, 0.6, 0), Vector3(0.07, 0.6, 0.07), Color(0.95, 0.45, 0.08))
	k.box(Vector3(0, 1.35, 0), Vector3(0.075, 0.15, 0.075), Color(0.1, 0.1, 0.1))
	k.box(Vector3(0, 1.62, 0), Vector3(0.075, 0.12, 0.075), Color(0.95, 0.45, 0.08))
	var total: float = cum[cum.size() - 1]
	var count: int = int(total / 16.0)
	var mi: MultiMeshInstance3D = LifeKit.multimesh(k.commit(), LifeKit.body_material(), count * 2, false, false)
	for i: int in count:
		var smp: Array[Vector3] = LifeKit.sample(loop, cum, float(i) * 16.0)
		var d: Vector3 = Vector3(smp[1].x, 0.0, smp[1].z).normalized()
		var side: Vector3 = d.cross(Vector3.UP)
		for j: int in 2:
			var p: Vector3 = smp[0] + side * (4.2 if j == 0 else -4.2)
			p.y = LifeKit.ground(hf, p.x, p.z)
			mi.multimesh.set_instance_transform(i * 2 + j, Transform3D(Basis().scaled(Vector3.ONE * SCALE), p))
	mi.multimesh.visible_instance_count = count * 2
	return mi


# --- Maillages ----------------------------------------------------------------------------------------

const JACKETS: Array[Color] = [Color(1, 1, 1), Color(0.92, 0.95, 1.0), Color(1.0, 0.96, 0.9), Color(0.95, 1.0, 0.95)]
const SLED_RED: Color = Color(0.78, 0.13, 0.13)
const SLED_DARK: Color = Color(0.12, 0.12, 0.13)
const WOOD: Color = Color(0.45, 0.30, 0.19)
const WOOD_DARK: Color = Color(0.32, 0.21, 0.13)
const STONE: Color = Color(0.56, 0.55, 0.53)
const SNOW: Color = Color(0.95, 0.96, 0.98)
const RIDERS: Array[Color] = [Color(0.12, 0.20, 0.38), Color(0.86, 0.86, 0.84), Color(0.10, 0.10, 0.12), Color(0.55, 0.12, 0.14)]


## Motoneige et pilote (avant = -Z) : chenille, carénage rouge, pare-brise, skis, pilote casqué.
static func sled_mesh(with_rider: bool = true) -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	_sled(k, Vector3.ZERO, with_rider, 0)
	return k.commit()


static func _sled(k: MeshKit, o: Vector3, with_rider: bool, variant: int) -> void:
	k.box(o + Vector3(0, 0.3, 0.45), Vector3(0.36, 0.22, 0.95), SLED_DARK)              # chenille
	k.box(o + Vector3(0, 0.55, 0.55), Vector3(0.4, 0.1, 0.75), Color(0.2, 0.2, 0.22))   # selle
	k.box(o + Vector3(0, 0.55, -0.55), Vector3(0.48, 0.25, 0.6), SLED_RED)              # carénage
	k.box(o + Vector3(0, 0.42, -1.2), Vector3(0.42, 0.14, 0.18), SLED_RED)
	k.box(o + Vector3(0, 0.92, -0.85), Vector3(0.36, 0.14, 0.03), Color(0.25, 0.32, 0.38))  # pare-brise
	for sx: float in [-0.5, 0.5]:
		k.box(o + Vector3(sx, 0.06, -1.15), Vector3(0.07, 0.04, 0.55), SLED_DARK)       # skis
		k.box(o + Vector3(sx, 0.25, -1.0), Vector3(0.04, 0.18, 0.04), SLED_DARK)
	if with_rider:
		var jacket: Color = RIDERS[variant % RIDERS.size()]
		k.box(o + Vector3(0, 0.95, 0.35), Vector3(0.26, 0.38, 0.2), jacket)              # torse
		k.box(o + Vector3(0, 0.7, 0.5), Vector3(0.24, 0.12, 0.3), Color(0.15, 0.15, 0.17))  # jambes
		for sx: float in [-0.25, 0.25]:
			k.box(o + Vector3(sx, 1.05, 0.0), Vector3(0.07, 0.07, 0.3), jacket)          # bras vers le guidon
		k.box(o + Vector3(0, 1.48, 0.33), Vector3(0.15, 0.16, 0.16), Color(0.85, 0.12, 0.12))  # casque


static func _sled_lamp_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, 0.62, -1.16), Vector3(0.2, 0.06, 0.03), LifeKit.LIGHT_WARM)
	k.box(Vector3(0, 0.5, 1.42), Vector3(0.18, 0.04, 0.02), Color(1.0, 0.1, 0.06))
	return k.commit()


## Hangar de la base (repère du bâtiment, façade +Z, 24 × 24 m) selon le niveau.
static func base_mesh(level: int) -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var w: float = 8.0 + 2.0 * float(level - 1)    # demi-largeur
	var d: float = 5.0
	var cz: float = -5.0
	var wall_h: float = 4.6
	# Soubassement de pierre, bardage bois, chaînes d'angle sombres.
	k.box(Vector3(0, 0.6, cz), Vector3(w, 0.6, d), STONE)
	k.box(Vector3(0, 0.6 + wall_h * 0.5 + 0.6, cz), Vector3(w - 0.05, wall_h * 0.5, d - 0.05), WOOD)
	for sx: float in [-w, w]:
		k.box(Vector3(sx, 3.4, cz + d), Vector3(0.22, 2.8, 0.22), WOOD_DARK)
	# Toit à deux pans (faîtage parallèle à la façade), débord, neige épaisse.
	var top: float = 1.2 + wall_h
	var ridge: float = top + d * 0.7
	var ow: float = w + 1.2
	var front: float = cz + d + 1.3
	var back: float = cz - d - 1.3
	k.quad(Vector3(-ow, top, front), Vector3(ow, top, front), Vector3(ow, ridge, cz), Vector3(-ow, ridge, cz), WOOD_DARK, MeshKit.KIND_PLAIN, Vector3(0, -1, 0))
	k.quad(Vector3(-ow, top + 0.45, front), Vector3(ow, top + 0.45, front), Vector3(ow, ridge + 0.45, cz), Vector3(-ow, ridge + 0.45, cz), SNOW, MeshKit.KIND_SNOW, Vector3(0, 1, 1))
	k.quad(Vector3(-ow, top + 0.45, back), Vector3(ow, top + 0.45, back), Vector3(ow, ridge + 0.45, cz), Vector3(-ow, ridge + 0.45, cz), SNOW, MeshKit.KIND_SNOW, Vector3(0, 1, -1))
	k.quad(Vector3(-ow, top, front), Vector3(ow, top, front), Vector3(ow, top + 0.45, front), Vector3(-ow, top + 0.45, front), SNOW, MeshKit.KIND_SNOW, Vector3(0, 0, 1))
	for sx: float in [-1.0, 1.0]:
		k.tri(Vector3(sx * w, top, cz + d), Vector3(sx * w, top, cz - d), Vector3(sx * w, ridge, cz), WOOD, MeshKit.KIND_PLAIN, Vector3(sx, 0, 0))
	# Portes de garage : grandes baies sombres (ouvertes) encadrées de rouge.
	var doors: int = 2 + (level - 1)
	for i: int in doors:
		var x: float = -w + (2.0 * w) * (float(i) + 0.5) / float(doors)
		k.box(Vector3(x, 2.4, cz + d + 0.02), Vector3(1.7, 1.8, 0.05), Color(0.08, 0.08, 0.09))
		k.box(Vector3(x, 4.3, cz + d + 0.08), Vector3(1.85, 0.12, 0.1), SLED_RED)
		for sx: float in [-1.85, 1.85]:
			k.box(Vector3(x + sx, 2.4, cz + d + 0.08), Vector3(0.1, 1.8, 0.1), SLED_RED)
	# Enseigne : panneau émaillé rouge à liseré clair au-dessus des portes.
	k.box(Vector3(0, top + 1.4, cz + d + 0.9), Vector3(3.2, 0.6, 0.08), SLED_RED)
	k.box(Vector3(0, top + 1.4, cz + d + 0.95), Vector3(2.6, 0.12, 0.04), Color(0.96, 0.94, 0.88))
	# Machines garées en épi devant le hangar.
	var parked: int = 3 + level
	for i: int in parked:
		var x: float = -w + 1.4 + (2.0 * w - 2.8) * float(i) / float(maxi(parked - 1, 1))
		var saved: Transform3D = k.xform
		k.xform = saved * Transform3D(Basis(Vector3.UP, PI + 0.35), Vector3(x, 0.05, 5.5))
		_sled(k, Vector3.ZERO, false, i)
		k.xform = saved
	# Pompe à essence, râtelier de casques, drapeaux rouges.
	k.box(Vector3(w + 2.4, 0.9, 1.0), Vector3(0.45, 0.9, 0.35), SLED_RED)
	k.box(Vector3(w + 2.4, 1.95, 1.0), Vector3(0.55, 0.12, 0.45), Color(0.9, 0.9, 0.88))
	k.box(Vector3(-w - 2.0, 0.8, 2.0), Vector3(1.2, 0.8, 0.3), WOOD_DARK)
	for i: int in level + 1:
		var fx: float = -w + 1.0 + float(i) * 3.0
		k.box(Vector3(fx, 4.0, 10.0), Vector3(0.07, 4.0, 0.07), Color(0.85, 0.85, 0.85))
		k.box(Vector3(fx + 0.8, 7.2, 10.0), Vector3(0.75, 0.5, 0.03), SLED_RED)
	return k.commit()


## Feux du hangar : lanternes de façade et projecteurs (allumés le soir via le matériau partagé).
static func _base_lamp_mesh(level: int) -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var w: float = 8.0 + 2.0 * float(level - 1)
	for sx: float in [-w + 0.6, w - 0.6, 0.0]:
		k.box(Vector3(sx, 5.0, 0.15), Vector3(0.22, 0.22, 0.12), Color(1.0, 0.9, 0.7))
	var doors: int = 2 + (level - 1)
	for i: int in doors:
		var x: float = -w + (2.0 * w) * (float(i) + 0.5) / float(doors)
		k.box(Vector3(x, 3.7, 0.04), Vector3(1.5, 0.35, 0.03), Color(0.9, 0.7, 0.45))
	return k.commit()
