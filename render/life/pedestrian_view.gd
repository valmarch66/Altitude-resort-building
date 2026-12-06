class_name PedestrianView
extends Node3D
## Piétons du village (étape 11, lot R) : allers-retours à pied par les rues entre hébergements,
## commerces et place du Front de neige. Un seul MultiMesh (1 appel de dessin, sans ombre portée) ;
## la marche (jambes et bras) est animée dans le shader à partir des données d'instance.
## Le nombre de passants suit l'heure : départ vers les pistes le matin, calme à midi, pic de
## l'après-ski, quelques promeneurs le soir, presque personne en pleine nuit.
## Étape 12 : le mélange des passants suit la population de la ville (CitySim) : habitants, saisonniers,
## familles (avec enfants), couples, clientèle aisée, et en tenue de travail moniteurs, techniciens,
## secours et agents municipaux. Leur nombre suit la population.
## Rendu seul : lit la simulation (horloge, village), ne l'écrit jamais.

const MAX_WALKERS: int = 140
const MAX_ROUTES: int = 32
const SCALE: float = 1.4                ## personnages affichés à ×1,4 (bible graphique)
const KIND_LEG_L: float = 4.0
const KIND_LEG_R: float = 5.0
const KIND_ARM_L: float = 6.0
const KIND_ARM_R: float = 7.0
const JACKETS: Array[Color] = [Color("C8323C"), Color("2F5F9E"), Color("E0A430"), Color("2E7D5B"),
	Color("6A4C93"), Color("1F2A36"), Color("E8E4DA"), Color("D9733B")]
const LODGINGS: Array[String] = ["hotel", "chalet"]
const CHILD_SCALE: float = 0.72
## Vestes par profil (teintes de la bible ; les tenues de travail sont unies et reconnaissables).
const PALETTES: Dictionary = {
	"residents": [Color("7A5C44"), Color("5B6B4E"), Color("8A8F96"), Color("3E4A5C")],
	"seasonal": [Color("4A5A66"), Color("2B3036"), Color("5E4B3C")],
	"families": [Color("E0A430"), Color("C8323C"), Color("2E7D5B"), Color("D9733B"), Color("6A4C93")],
	"couples": [Color("2F5F9E"), Color("E8E4DA"), Color("1F2A36"), Color("8C2F39")],
	"wealthy": [Color("1F2A36"), Color("E8E4DA"), Color("B08D57"), Color("F4EEE2")],
	"instructor": [Color("C8323C")], "technician": [Color("E07A28")], "rescue": [Color("D9433B")],
	"municipal": [Color("B8C43A")],
}
const WORK_PROFILES: Array[String] = ["instructor", "technician", "rescue", "municipal"]

const SHADER: String = """
shader_type spatial;
render_mode cull_back;
varying vec3 v_col;
void vertex() {
	float kind = UV.y;
	float ph = INSTANCE_CUSTOM.a * 6.2831853;
	float sw = sin(TIME * 7.0 + ph);
	if (kind > 3.5) {
		bool leg = kind < 5.5;
		float sgn = (kind > 4.5 && kind < 5.5) || kind > 6.5 ? -1.0 : 1.0;
		float pivot = leg ? 0.82 : 1.36;
		float a = sw * sgn * (leg ? 0.42 : 0.32);
		vec3 v = VERTEX - vec3(0.0, pivot, 0.0);
		float c = cos(a);
		float s = sin(a);
		VERTEX = vec3(v.x, v.y * c - v.z * s, v.y * s + v.z * c) + vec3(0.0, pivot, 0.0);
	}
	VERTEX.y += abs(sw) * 0.035;
	v_col = ((kind > 0.5 && kind < 1.5) || kind > 5.5) ? INSTANCE_CUSTOM.rgb : COLOR.rgb;
}
void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = 0.85;
}
"""

var sim: ResortSim
var visible_walkers: int = 0
var _mmi: MultiMeshInstance3D
var _hf: Heightfield
var _routes: Array[Array] = []           ## [PackedVector3Array, PackedFloat32Array cumul]
var _walkers: Array[Dictionary] = []     ## route, phase, speed, lat, color, swing
var _key: String = "?"
var _time: float = 0.0
var _check: float = 0.0
var _mix_key: String = "?"
var _size_k: float = 0.5
var profile_counts: Dictionary = {}      ## profil -> passants (tests, captures)


func setup(p_sim: ResortSim) -> void:
	sim = p_sim
	_hf = sim.ski_area.heightfield
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = walker_mesh()
	mm.instance_count = MAX_WALKERS
	mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "Walkers"
	_mmi.multimesh = mm
	var mat: ShaderMaterial = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = SHADER
	mat.shader = sh
	_mmi.material_override = mat
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-200.0, -200.0, -200.0), Vector3(4000.0, 4000.0, 4000.0))
	add_child(_mmi)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7411
	for i: int in MAX_WALKERS:
		_walkers.append({"route": i, "phase": rng.randf() * 2000.0, "speed": rng.randf_range(1.05, 1.5),
			"lat": rng.randf_range(2.2, 3.4) * (1.0 if rng.randf() < 0.5 else -1.0),
			"color": JACKETS[rng.randi_range(0, JACKETS.size() - 1)], "swing": rng.randf(), "scale": 1.0,
			"profile": "couples", "pick": rng.randf()})


## Part des passants visibles selon l'heure de jeu (minutes depuis minuit) et la nuit.
static func crowd_factor(minutes: float, night: bool) -> float:
	var h: float = minutes / 60.0
	if night:
		# Après-ski puis soirée (17 h 30 → 22 h), presque personne ensuite.
		if h >= 17.5 and h < 22.0:
			return lerpf(0.85, 0.3, (h - 17.5) / 4.5)
		return 0.06
	if h < 8.0:
		return 0.1
	if h < 9.5:
		return 0.8          # départ vers les pistes
	if h < 12.0:
		return 0.35
	if h < 14.0:
		return 0.6          # pause de midi
	if h < 16.0:
		return 0.35
	return 1.0              # retour des pistes, après-ski


func _process(delta: float) -> void:
	if sim == null or sim.village == null:
		return
	_time += delta
	_check -= delta
	if _check <= 0.0:
		_check = 1.0
		_refresh_routes()
		_refresh_mix()
	if _routes.is_empty():
		_mmi.visible = false
		visible_walkers = 0
		return
	var c: GameClock = sim.clock
	var n: int = mini(MAX_WALKERS, int(round(float(MAX_WALKERS) * crowd_factor(c.minutes, c.is_night()) * _size_k)))
	var mm: MultiMesh = _mmi.multimesh
	for i: int in n:
		var w: Dictionary = _walkers[i]
		var rd: Array = _routes[int(w["route"]) % _routes.size()]
		var path: PackedVector3Array = rd[0]
		var cum: PackedFloat32Array = rd[1]
		var total: float = cum[cum.size() - 1]
		# Aller-retour le long de l'itinéraire, côté trottoir selon le sens de marche.
		var q: float = fposmod(float(w["phase"]) + _time * float(w["speed"]), total * 2.0)
		var back: bool = q > total
		var s: float = total * 2.0 - q if back else q
		var smp: Array[Vector3] = LifeKit.sample(path, cum, s)
		var dir: Vector3 = smp[1]
		dir.y = 0.0
		if back:
			dir = -dir
		var side: Vector3 = dir.normalized().cross(Vector3.UP)
		var lat: float = absf(float(w["lat"])) if s > 6.0 and s < total - 6.0 else absf(float(w["lat"])) * clampf(minf(s, total - s) / 6.0, 0.0, 1.0)
		var p: Vector3 = smp[0] + side * lat
		p.y = _hf.height_at(p.x, p.z) + 0.05
		mm.set_instance_transform(i, LifeKit.pose(p, dir, SCALE * float(w["scale"])))
		var col: Color = w["color"]
		mm.set_instance_custom_data(i, Color(col.r, col.g, col.b, float(w["swing"])))
	mm.visible_instance_count = n
	visible_walkers = n
	_mmi.visible = n > 0


## Profils des passants d'après la population de la ville (recalculé quand le mélange change).
func _refresh_mix() -> void:
	var ci: Dictionary = sim.city_info()
	if ci.is_empty():
		_size_k = clampf(float(sim.village.buildings.size()) / 14.0, 0.3, 1.0)
		return
	var weights: Dictionary = mix_weights(ci)
	var parts: PackedStringArray = PackedStringArray()
	for k: String in weights:
		parts.append("%s%d" % [k, int(float(weights[k]) * 100.0)])
	var key: String = ",".join(parts)
	_size_k = clampf(float(ci["population"]) / 500.0, 0.3, 1.0)
	if key == _mix_key:
		return
	_mix_key = key
	assign_profiles(_walkers, weights)
	profile_counts.clear()
	for w: Dictionary in _walkers:
		profile_counts[w["profile"]] = int(profile_counts.get(w["profile"], 0)) + 1


## Poids de chaque profil parmi les passants : touristes surtout dehors, habitants et saisonniers un peu
## moins, travailleurs en tenue selon les postes pourvus.
static func mix_weights(ci: Dictionary) -> Dictionary:
	var t: Dictionary = ci["tourists"]
	var workers: Dictionary = ci["workers"]
	var out: Dictionary = {
		"families": float(t["families"]) + 0.15 * float(ci["visitors"]), "couples": float(t["couples"]) + 0.1 * float(ci["visitors"]),
		"wealthy": float(t["wealthy"]), "residents": 0.5 * float(ci["residents"]), "seasonal": 0.4 * float(ci["seasonal"]),
	}
	for k: String in WORK_PROFILES:
		out[k] = 0.6 * float(workers.get(k, 0))
	var total: float = 0.0
	for k2: String in out:
		total += float(out[k2])
	for k3: String in out:
		out[k3] = float(out[k3]) / maxf(total, 1.0)
	return out


## Donne un profil, une veste et une taille (enfants des familles) à chaque passant, de façon stable.
static func assign_profiles(walkers: Array[Dictionary], weights: Dictionary) -> void:
	var keys: Array = weights.keys()
	keys.sort()
	for i: int in walkers.size():
		var w: Dictionary = walkers[i]
		var u: float = float(w["pick"])
		var prof: String = str(keys[keys.size() - 1])
		var acc: float = 0.0
		for k: Variant in keys:
			acc += float(weights[k])
			if u < acc:
				prof = str(k)
				break
		var pal: Array = PALETTES.get(prof, JACKETS)
		w["profile"] = prof
		w["color"] = pal[(i * 7 + 3) % pal.size()]
		w["scale"] = CHILD_SCALE if prof == "families" and i % 3 == 0 else 1.0


## Recalcule les itinéraires quand le village change (bâtiments ajoutés, retirés ou déplacés).
func _refresh_routes() -> void:
	var parts: PackedStringArray = PackedStringArray()
	for b: Building in sim.village.buildings:
		parts.append("%d:%d:%d" % [b.id, int(b.xz.x), int(b.xz.y)])
	var key: String = ",".join(parts)
	if key == _key:
		return
	_key = key
	_routes.clear()
	var net: RoadNetwork = sim.village.roads
	var front: Vector2 = _front_of_snow(net)
	var lodgings: Array[Vector2] = []
	var shops: Array[Vector2] = []
	for b: Building in sim.village.buildings:
		if b.type_id == "parking":
			continue
		var f: Vector2 = b.facing()
		var s: Vector2 = b.size()
		var door: Vector2 = b.xz + f * (absf(f.x) * s.x * 0.5 + absf(f.y) * s.y * 0.5 + 1.5)
		if b.type_id in LODGINGS:
			lodgings.append(door)
		else:
			shops.append(door)
	var pairs: Array[Array] = []
	var origins: Array[Vector2] = lodgings if not lodgings.is_empty() else shops
	for i: int in MAX_ROUTES:
		if origins.is_empty():
			break
		var a: Vector2 = origins[(i * 7) % origins.size()]
		var b2: Vector2 = front
		match i % 3:
			1:
				if not shops.is_empty():
					b2 = shops[(i * 5 + 3) % shops.size()]
			2:
				if not shops.is_empty():
					a = shops[(i * 3 + 1) % shops.size()]
		if a.distance_to(b2) > 8.0:
			pairs.append([a, b2])
	for pr: Array in pairs:
		var a2: Vector2 = pr[0]
		var b3: Vector2 = pr[1]
		var axis: PackedVector2Array = net.route_between(a2, b3)
		var pts: PackedVector3Array = PackedVector3Array()
		pts.append(Vector3(a2.x, 0.0, a2.y))
		for q: Vector2 in axis:
			pts.append(Vector3(q.x, 0.0, q.y))
		pts.append(Vector3(b3.x, 0.0, b3.y))
		var cum: PackedFloat32Array = LifeKit.cumulative(pts)
		if cum[cum.size() - 1] > 15.0:
			_routes.append([pts, cum])


## Place du Front de neige (centre de la place), sinon le point du village côté pistes.
func _front_of_snow(net: RoadNetwork) -> Vector2:
	for r: Dictionary in net.roads:
		if str(r["kind"]) == RoadNetwork.KIND_SQUARE:
			var pts: PackedVector2Array = r["points"]
			return (pts[0] + pts[pts.size() - 1]) * 0.5
	var v: Vector3 = sim.village_point()
	return Vector2(v.x, v.z)


## Passant (avant = -Z) : chaussures, jambes (animées), veste teintée, bras (animés), tête, bonnet.
static func walker_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var pants: Color = Color(0.17, 0.18, 0.22)
	for sx: float in [-0.1, 0.1]:
		var kind: float = KIND_LEG_L if sx < 0.0 else KIND_LEG_R
		k.box(Vector3(sx, 0.43, 0.0), Vector3(0.075, 0.4, 0.085), pants, kind)
		k.box(Vector3(sx, 0.05, -0.04), Vector3(0.08, 0.05, 0.13), Color(0.12, 0.1, 0.09), kind)
	k.box(Vector3(0.0, 1.1, 0.0), Vector3(0.2, 0.3, 0.13), Color.WHITE, MeshKit.KIND_TINT)
	for sx2: float in [-0.26, 0.26]:
		k.box(Vector3(sx2, 1.08, 0.0), Vector3(0.055, 0.27, 0.06), Color.WHITE, KIND_ARM_L if sx2 < 0.0 else KIND_ARM_R)
	k.box(Vector3(0.0, 1.52, 0.0), Vector3(0.1, 0.11, 0.1), Color(0.93, 0.78, 0.66))
	k.box(Vector3(0.0, 1.66, 0.0), Vector3(0.11, 0.05, 0.11), Color(0.88, 0.86, 0.8))
	return k.commit()
