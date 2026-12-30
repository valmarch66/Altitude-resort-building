class_name StreetView
extends Node3D
## Rue témoin : la scène de référence de la direction artistique (phase 1). Elle ne lit ni n'écrit aucune partie.

signal progress(ratio: float)

## Implantation, identique à tools/blender/build_all.py : modèle, z, côté, recul, variante de façade.
const LAYOUT: Array[Array] = [
	["chalet", 11.5, -1, 12.4, 0], ["immeuble", -6.0, -1, 12.9, 1], ["chalet", -23.0, -1, 12.6, 2], ["commerce", -36.0, -1, 11.6, 3], ["chalet", -50.0, -1, 13.0, 1],
	["commerce", 8.0, 1, 11.6, 0], ["chalet", -5.5, 1, 12.6, 3], ["immeuble", -23.0, 1, 13.0, 2], ["chalet", -40.0, 1, 12.8, 0], ["immeuble", -58.0, 1, 14.0, 1]]
const STYLES: Array[String] = ["Tradition", "Couleurs", "Prestige"]
const SPREAD: int = 75
## Les sommets sont tassés en hauteur pour garder du ciel dans un écran de téléphone en portrait.
const HILL_Y: float = 0.44

var cycle: DayCycle
var cam: StreetCam
var style: int = 0
var quality: int = 2          ## 0 économe, 1 équilibré, 2 complet
var _mat: ShaderMaterial
var _tree_mat: ShaderMaterial
var _street_mat: ShaderMaterial
var _hill_mat: ShaderMaterial
var _snow_mat: ShaderMaterial
var _walk_mats: Array[ShaderMaterial] = []
var _bld: Array[MeshInstance3D] = []
var _cache: Dictionary = {}
var _omni: Array[OmniLight3D] = []
var _lamp_power: PackedFloat32Array = PackedFloat32Array()
var _cars: Array[Node3D] = []
var _walkers: Array[Node3D] = []
var _walk_info: Array[Vector3] = []       ## latéral, vitesse, z courant
var _heads: Array[SpotLight3D] = []
var shafts: SunShafts
var _flakes: MultiMeshInstance3D
var _glow_on: bool = true


static func center(z: float) -> float:
	return 2.2 * sin((z - 6.0) / 30.0)


static func palette(st: int, v: int) -> Dictionary:
	var k: KitMesh
	var walls: Array[Array] = [
		# crépi, bardage, volets, garde-corps, encadrements, bois de structure, pierre
		[["ecdfc8", "b0895f", "8a2420", "a8835c", "f1e8d8", "785a42", "a89e92"], ["e2cba4", "9b7755", "2f5546", "947251", "efe4cf", "6a503c", "a0968a"],
			["ddd5c8", "896b53", "31495f", "82664d", "ece5da", "5d4738", "9d978e"], ["e6d3bd", "b89166", "6b3a26", "b28c65", "f0e6d6", "81624a", "aba193"]],
		[["e6ba86", "a88157", "2d5a41", "9c7a4f", "f3ead8", "6d533c", "a89e92"], ["d9b49a", "9d7a5a", "f0e4cc", "917151", "f3e9d9", "684e3c", "a0968a"],
			["b7beab", "8f7156", "7e2a22", "82664d", "f0e9dc", "5d4738", "9d978e"], ["cfa08c", "b18b64", "e9dcc2", "a88461", "f3e8d6", "7a5d46", "aba193"]],
		[["f3eee4", "b49a75", "6d6357", "bda37f", "3b3734", "9f8464", "c4bbad"], ["ece7de", "9f8869", "4a4744", "a89273", "34312f", "90785d", "beb6aa"],
			["e6e0d6", "a89171", "5b5148", "b19c7b", "3b3734", "987e66", "bbb3a7"], ["f1ebe0", "bca27e", "7a4038", "c4ac89", "3a3533", "a28768", "c6bdaf"]]]
	var c: Array = walls[st][v] as Array
	var fab: Array[String] = ["9b2b2a", "2f5546", "31495f", "9a5a2c"]
	return {
		"plaster": [k.L_PLASTER, k.K_STD, Color(String(c[0]))], "siding": [k.L_SIDING, k.K_STD, Color(String(c[1]))],
		"shutter": [k.L_BOARDS, k.K_STD, Color(String(c[2]))], "rail": [k.L_BOARDS, k.K_STD, Color(String(c[3]))],
		"frame": [k.L_PLAIN, k.K_STD, Color(String(c[4]))], "beam": [k.L_BEAM, k.K_STD, Color(String(c[5]))],
		"stone": [k.L_STONE, k.K_STD, Color(String(c[6]))],
		"roof": [k.L_SLATE if st == 2 else k.L_SHINGLE, k.K_STD, Color("62666c") if st == 2 else Color("7d6a58")],
		"fabric_a": [k.L_PLAIN, k.K_STD, Color(fab[v]) if st < 2 else Color("4a4642")],
		"door": [k.L_BOARDS, k.K_STD, Color("7d5b40") if v % 2 == 0 else Color("4c6656")],
		"foliage": [k.L_PLAIN, k.K_FOLIAGE, Color("6f9160")],
	}


## Construit la scène en plusieurs images pour que l'écran d'attente reste vivant.
func build() -> void:
	var arr_a: TextureLayered = KitLook.albedo()
	var arr_n: TextureLayered = KitLook.normals()
	_mat = _material("alpine", arr_a, arr_n)
	_tree_mat = KitLook.tree_material()
	_street_mat = _material("street", arr_a, arr_n)
	_hill_mat = _material("mountain", null, null)
	_hill_mat.set_shader_parameter("rock_tex", load("res://assets/street/rock.webp") as Texture2D)
	cycle = DayCycle.new()
	add_child(cycle)
	cam = StreetCam.new()
	add_child(cam)
	cam.make_current()
	await _step(0.08)
	for part: ArrayMesh in KitMesh.split_z(KitMesh.build("rue"), 28.0):
		_inst(part, _street_mat, Transform3D.IDENTITY)
	await _step(0.18)
	var hills: MeshInstance3D = _inst(KitMesh.build("montagnes", {}, 20.0), _hill_mat, Transform3D(Basis.from_scale(Vector3(1.0, HILL_Y, 1.0)), Vector3.ZERO))
	hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await _step(0.3)
	for i: int in LAYOUT.size():
		var e: Array = LAYOUT[i]
		var side: float = float(e[2])
		var z: float = float(e[1])
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0 * side)), Vector3(center(z) + side * float(e[3]), 0.12, z))
		_bld.append(_inst(_building(String(e[0]), int(e[4])), _mat, xf))
		await _step(0.3 + 0.045 * float(i + 1))
	_trees()
	await _step(0.85)
	_furniture()
	_traffic()
	_people()
	await _step(0.95)
	_snowfall()
	shafts = SunShafts.new()
	add_child(shafts)
	cam.view(Vector3(-0.4, 4.0, -5.0), 5.0, 9.0, 34.0, true)
	refresh()
	await _step(1.0)


func _step(r: float) -> void:
	progress.emit(r)
	await get_tree().process_frame


func _material(id: String, a: TextureLayered, n: TextureLayered) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load("res://render/street/%s.gdshader" % id) as Shader
	if a != null:
		m.set_shader_parameter("mat_a", a)
		m.set_shader_parameter("mat_n", n)
		m.set_shader_parameter("snow_tex", load("res://assets/street/neige.webp") as Texture2D)
	return m


func _inst(m: Mesh, mat: Material, xf: Transform3D, parent: Node3D = self) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.transform = xf
	parent.add_child(mi)
	return mi


func _building(id: String, v: int) -> ArrayMesh:
	var key: String = "%s/%d/%d" % [id, v, style]
	if not _cache.has(key):
		_cache[key] = KitMesh.build(id, palette(style, v))
	return _cache[key] as ArrayMesh


func set_style(s: int) -> void:
	style = s
	for i: int in _bld.size():
		_bld[i].mesh = _building(String(LAYOUT[i][0]), int(LAYOUT[i][4]))


# ------------------------------------------------------------------------------------------------ végétation
func _multi(m: Mesh, mat: Material, xfs: Array[Transform3D], shadow: bool) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = xfs.size()
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _trees() -> void:
	var rng: SimRng = SimRng.new(77)
	var tr: Callable = func(p: Vector3, s: float) -> Transform3D:
		return Transform3D(Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3(s, s * rng.range_float(0.94, 1.1), s)), p)
	# Arbres de premier plan, choisis à la main entre les maisons.
	var a: Array[Transform3D] = []
	var b: Array[Transform3D] = []
	for q: Vector3 in [Vector3(-9.6, 0.2, 21.0), Vector3(-20.0, 0.2, 3.4), Vector3(10.6, 0.1, 15.8), Vector3(20.5, 0.2, 1.5), Vector3(-19.5, 0.2, -15.6), Vector3(9.4, 0.1, -13.2)]:
		a.append(tr.call(q, 0.95))
	for q2: Vector3 in [Vector3(-12.6, 0.2, 22.6), Vector3(-7.9, 0.1, 4.0), Vector3(13.2, 0.2, 17.6), Vector3(17.5, 0.2, -12.8), Vector3(-9.4, 0.1, -30.0), Vector3(9.0, 0.1, -32.5), Vector3(15.6, 0.2, 21.0), Vector3(-17.8, 0.2, 20.8)]:
		b.append(tr.call(q2, 0.9))
	_multi(KitMesh.build("epicea_a"), _tree_mat, a, true)
	_multi(KitMesh.build("epicea_b"), _tree_mat, b, true)
	# Lisières et versants : positions calculées avec le relief.
	var f: FileAccess = FileAccess.open("res://assets/street/foret.pkf", FileAccess.READ)
	var mid: Array[Transform3D] = []
	var bins: Dictionary = {}
	while f.get_position() < f.get_length():
		var p: Vector3 = Vector3(f.get_float(), f.get_float(), f.get_float())
		p.y *= HILL_Y
		var h: float = f.get_float()
		if p.z > -SPREAD and absf(p.x) < 48.0:
			mid.append(tr.call(p, h / 9.4))
		else:
			var key: int = (0 if p.x < 0.0 else 1) + 2 * clampi(int((-p.z) / 260.0), 0, 3)
			if not bins.has(key):
				bins[key] = [] as Array[Transform3D]
			(bins[key] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3.ONE * h), p))
	_multi(KitMesh.build("epicea_c"), _tree_mat, mid, true)
	var fm: ArrayMesh = KitMesh.build("sapin_loin")
	for k: Variant in bins:
		_multi(fm, _tree_mat, bins[k] as Array[Transform3D], false)
	# Chalets semés sur les versants : leurs fenêtres s'allument le soir.
	var hf: FileAccess = FileAccess.open("res://assets/street/hameau.pkf", FileAccess.READ)
	var far_houses: Array[Transform3D] = []
	while hf.get_position() < hf.get_length():
		var q: Vector3 = Vector3(hf.get_float(), hf.get_float() * HILL_Y, hf.get_float())
		far_houses.append(Transform3D(Basis(Vector3.UP, deg_to_rad(hf.get_float())), q))
	_multi(KitMesh.build("chalet_loin"), _mat, far_houses, false)


# ------------------------------------------------------------------------------------------------ mobilier, lampes
func _lamp(p: Vector3, r: float, e: float, c: Color) -> void:
	var o: OmniLight3D = OmniLight3D.new()
	o.position = p
	o.omni_range = r
	o.omni_attenuation = 1.25
	o.light_color = c
	o.light_specular = 0.4
	o.shadow_enabled = false
	add_child(o)
	_omni.append(o)
	_lamp_power.append(e)


func _furniture() -> void:
	var posts: Array[Transform3D] = []
	var i: int = 0
	for z: float in [15.5, 1.5, -14.5, -30.0, -45.0]:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var x: float = center(z) + side * 3.95
		posts.append(Transform3D(Basis(Vector3.UP, 0.0), Vector3(x, 0.13, z)))
		_lamp(Vector3(x - side * 0.2, 3.7, z), 14.0, 3.6, Color(1.0, 0.70, 0.40))
		i += 1
	_multi(KitMesh.build("lampadaire"), _mat, posts, true)
	# Lueur des vitrines sur la neige du trottoir.
	_lamp(Vector3(center(8.0) + 5.2, 1.9, 8.0), 6.5, 1.5, Color(1.0, 0.66, 0.36))
	_lamp(Vector3(center(-6.0) - 5.4, 2.0, -9.5), 7.0, 1.4, Color(1.0, 0.68, 0.40))
	var benches: Array[Transform3D] = []
	for q: Vector2 in [Vector2(-1.0, 3.2), Vector2(1.0, -14.6)]:
		benches.append(Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0 * q.x)), Vector3(center(q.y) + q.x * 5.55, 0.16, q.y)))
	_multi(KitMesh.build("banc"), _mat, benches, true)
	var bush: Array[Transform3D] = []
	for q2: Vector3 in [Vector3(-7.4, 0.1, 17.6), Vector3(-7.2, 0.1, 5.6), Vector3(7.8, 0.1, 13.4), Vector3(8.2, 0.1, -11.4), Vector3(7.9, 0.1, 0.4), Vector3(-7.7, 0.1, -16.4)]:
		bush.append(Transform3D(Basis(Vector3.UP, q2.z), q2))
	_multi(KitMesh.build("buisson"), _tree_mat, bush, true)
	var wires: Array[Transform3D] = []
	for z2: float in [4.5, -13.5, -29.0]:
		wires.append(Transform3D(Basis(Vector3.UP, 0.04 * z2), Vector3(center(z2), 7.6, z2)))
	_multi(KitMesh.build("guirlande"), _mat, wires, false)


# ------------------------------------------------------------------------------------------------ véhicules, passants
func _car(id: String, col: Color, p: Vector3, yaw: float) -> Node3D:
	var n: Node3D = Node3D.new()
	add_child(n)
	n.position = p
	n.rotation.y = yaw
	_inst(KitMesh.build(id, {"paint": [KitMesh.L_PLAIN, KitMesh.K_PAINT, col]}), _mat, Transform3D.IDENTITY, n)
	return n


func _traffic() -> void:
	_car("suv", Color("24424a"), Vector3(center(-2.0) + 2.55, 0.02, -2.6), PI + 0.03)
	_car("citadine", Color("c9c2b4"), Vector3(center(-20.0) - 2.6, 0.02, -19.0), 0.02)
	_cars.append(_car("citadine", Color("8d1f22"), Vector3.ZERO, 0.0))
	_cars.append(_car("fourgon", Color("d8d2c4"), Vector3.ZERO, 0.0))
	for c: Node3D in _cars:
		var s: SpotLight3D = SpotLight3D.new()
		s.position = Vector3(0.0, 0.75, 2.2)
		s.rotation = Vector3(deg_to_rad(-7.0), PI, 0.0)
		s.spot_range = 17.0
		s.spot_angle = 27.0
		s.spot_attenuation = 1.1
		s.light_color = Color(1.0, 0.90, 0.74)
		s.shadow_enabled = false
		c.add_child(s)
		_heads.append(s)
	_drive(0.0)


## Va-et-vient : chaque voiture suit sa file (circulation à droite) puis réapparaît au bout de la rue.
func _drive(t: float) -> void:
	for i: int in _cars.size():
		var dir: float = 1.0 if i == 0 else -1.0
		var z: float = -88.0 + fposmod(t * (5.2 if i == 0 else 4.3) + (76.0 if i == 0 else 40.0), 150.0)
		z = z if dir > 0.0 else -26.0 - z
		var lane: float = (0.95 if dir < 0.0 else -0.95)
		if (i == 1 and absf(z + 2.6) < 9.0) or (i == 0 and absf(z + 19.0) < 9.0):
			lane *= lerpf(0.05, 1.0, smoothstep(5.0, 9.0, absf(z + (2.6 if i == 1 else 19.0))))
		var ahead: float = center(z + dir * 0.5) - center(z - dir * 0.5)
		_cars[i].position = Vector3(center(z) + lane * 1.7, 0.03, z)
		_cars[i].rotation.y = atan2(ahead, dir)


func _people() -> void:
	var who: Array[Array] = [["passant_a", "4a5f74", "94433f", -4.55, 12.0, 0.95], ["passant_b", "8f5044", "e8dcc4", 4.6, 1.0, -1.05], ["passant_c", "b58d4a", "2f5546", 4.35, 14.0, -0.9],
		["passant_a", "4c5a48", "d8b46a", -4.7, -12.0, 1.0], ["passant_b", "e6ddcd", "31495f", -4.3, -26.0, -0.85], ["passant_d", "a84a42", "f0e4cc", -4.1, 12.4, 0.95]]
	for i: int in who.size():
		var w: Array = who[i]
		var m: ShaderMaterial = _mat.duplicate() as ShaderMaterial
		m.set_shader_parameter("walk", 1.0)
		m.set_shader_parameter("phase", float(i) * 1.9)
		_walk_mats.append(m)
		var n: MeshInstance3D = _inst(KitMesh.build(String(w[0]), {"coat": [KitMesh.L_PLAIN, KitMesh.K_STD, Color(String(w[1]))],
			"fabric_a": [KitMesh.L_PLAIN, KitMesh.K_STD, Color(String(w[2]))], "bark": [KitMesh.L_PLAIN, KitMesh.K_STD, Color("4a3426")],
			"shutter": [KitMesh.L_PLAIN, KitMesh.K_STD, Color("5a5348")]}), m, Transform3D.IDENTITY)
		_walkers.append(n)
		_walk_info.append(Vector3(float(w[3]), float(w[5]), float(w[4])))


func _snowfall() -> void:
	_snow_mat = ShaderMaterial.new()
	_snow_mat.shader = load("res://render/street/snowfall.gdshader") as Shader
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = 2600
	var rng: SimRng = SimRng.new(5)
	for i: int in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.next_float(), rng.next_float(), rng.next_float(), rng.next_float()))
	_flakes = MultiMeshInstance3D.new()
	_flakes.multimesh = mm
	_flakes.material_override = _snow_mat
	_flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flakes.custom_aabb = AABB(Vector3(-200, -50, -200), Vector3(400, 200, 400))
	add_child(_flakes)


# ------------------------------------------------------------------------------------------------ état
## Applique heure, enneigement et chute de neige à toutes les matières et lampes.
func refresh() -> void:
	cycle.apply()
	var n: float = cycle.night
	var all: Array[ShaderMaterial] = [_mat, _tree_mat]
	all.append_array(_walk_mats)
	for m: ShaderMaterial in all:
		m.set_shader_parameter("night", n)
		m.set_shader_parameter("lit", cycle.lit_rooms())
		m.set_shader_parameter("cover", cycle.cover)
	_street_mat.set_shader_parameter("cover", cycle.cover)
	_hill_mat.set_shader_parameter("cover", cycle.cover)
	for i: int in _omni.size():
		_omni[i].light_energy = _lamp_power[i] * n
		_omni[i].visible = n > 0.03 and (quality > 0 or i < 3)
	for s: SpotLight3D in _heads:
		s.light_energy = 2.6 * n
		s.visible = n > 0.05 and quality > 0
	shafts.set_light(cycle, 1.05 if quality > 0 else 0.0)
	_place_shafts()
	_flakes.visible = cycle.fall > 0.02
	_snow_mat.set_shader_parameter("amount", cycle.fall)
	_snow_mat.set_shader_parameter("tint", Vector3(0.95, 0.96, 1.0) * lerpf(0.95, 0.42, n))
	var glow: bool = _glow_on and n > 0.05 and quality == 2
	cycle.env.glow_enabled = glow
	if glow:
		cycle.env.glow_intensity = 0.55 * n
		cycle.env.glow_strength = 1.0
		cycle.env.glow_bloom = 0.0
		cycle.env.glow_hdr_threshold = 0.9
		cycle.env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN


func _place_shafts() -> void:
	var blocks: Array[Vector4] = []
	for e: Array in LAYOUT:
		var tall: bool = String(e[0]) == "immeuble"
		blocks.append(Vector4(center(float(e[1])) + float(e[2]) * float(e[3]), float(e[1]), 6.6 if tall else 5.4, 16.0 if tall else 9.5))
	var spots: PackedVector3Array = PackedVector3Array()
	for i: int in 44:
		var z: float = 16.0 - float(i) * 1.9
		for off: float in [0.0, 3.5, -3.5, 6.0, -6.0]:
			spots.append(Vector3(center(z) + off, 0.1, z))
	shafts.place(DayCycle.sun_dir(cycle.hour), blocks, spots, 0, 0.95, 30.0, 40)


var _scale_before: float = 1.0
var _msaa_before: Viewport.MSAA = Viewport.MSAA_2X


func _enter_tree() -> void:
	_scale_before = get_viewport().scaling_3d_scale
	_msaa_before = get_viewport().msaa_3d


## La rue ne doit rien changer aux réglages d'affichage des parties.
func _exit_tree() -> void:
	get_viewport().scaling_3d_scale = _scale_before
	get_viewport().msaa_3d = _msaa_before


func set_quality(q: int) -> void:
	quality = q
	cycle.sun.directional_shadow_max_distance = [70.0, 95.0, 120.0][q]
	get_viewport().scaling_3d_scale = [0.7, 0.85, 1.0][q]
	get_viewport().msaa_3d = Viewport.MSAA_2X if q > 0 else Viewport.MSAA_DISABLED
	refresh()


var _t: float = 0.0


func _process(delta: float) -> void:
	if _flakes == null:
		return
	_t += delta
	_drive(_t)
	for i: int in _walkers.size():
		var w: Vector3 = _walk_info[i]
		w.z += w.y * delta
		if w.z > 24.0:
			w.z = -62.0
		elif w.z < -62.0:
			w.z = 24.0
		_walk_info[i] = w
		_walkers[i].position = Vector3(center(w.z) + w.x, 0.15, w.z)
		_walkers[i].rotation.y = 0.0 if w.y > 0.0 else PI
