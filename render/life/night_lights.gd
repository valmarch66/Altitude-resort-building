class_name NightLights
extends Node3D
## Lumières du soir (étape 11, lot R) : halos chauds sur la neige sous chaque lampadaire du village et
## devant la porte de chaque bâtiment, plus une lueur douce autour de la lanterne. Les fenêtres
## éclairées et les ampoules viennent déjà des matériaux partagés (BuildingView, RoadView).
## Bon marché : 2 MultiMesh de quads additifs sans écriture de profondeur ni ombre (2 appels de dessin),
## masqués le jour ; l'intensité suit Atmosphere.window_glow. Lecture seule de la simulation.

const MAX_HALOS: int = 160
const LAMP_HEAD: float = 4.35            ## hauteur de la lanterne (RoadView._lamp)
const LAMP_REACH: float = 1.0            ## déport de la crosse vers la chaussée
const WARM: Color = Color(1.0, 0.66, 0.32)

var sim: ResortSim
var halo_count: int = 0
var _ground: MultiMeshInstance3D
var _heads: MultiMeshInstance3D
var _ground_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D
var _glow: float = 0.0
var _key: String = "?"
var _check: float = 0.0


func setup(p_sim: ResortSim, atmosphere: Atmosphere) -> void:
	sim = p_sim
	_ground_mat = LifeKit.halo_material()
	_ground = LifeKit.multimesh(LifeKit.ground_quad(1.0, 1.0, WARM), _ground_mat, MAX_HALOS, false, false)
	_ground.name = "GroundHalos"
	add_child(_ground)
	_head_mat = LifeKit.halo_material()
	_heads = LifeKit.multimesh(_cross_quads(), _head_mat, MAX_HALOS, false, false)
	_heads.name = "LampGlows"
	add_child(_heads)
	if atmosphere != null:
		atmosphere.window_glow_changed.connect(set_window_glow)
		set_window_glow(atmosphere.window_glow)
	_rebuild()


func set_window_glow(t: float) -> void:
	_glow = clampf(t, 0.0, 1.0)
	var on: bool = _glow > 0.02
	_ground.visible = on
	_heads.visible = on
	_ground_mat.albedo_color = Color(_glow * 0.75, _glow * 0.75, _glow * 0.75)
	_head_mat.albedo_color = Color(_glow * 0.9, _glow * 0.9, _glow * 0.9)


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 1.5
	_rebuild()


func _rebuild() -> void:
	if sim == null or sim.village == null:
		return
	var parts: PackedStringArray = PackedStringArray()
	for b: Building in sim.village.buildings:
		parts.append("%d:%d:%d:%d" % [b.id, int(b.xz.x), int(b.xz.y), b.rotation])
	var key: String = ",".join(parts)
	if key == _key:
		return
	_key = key
	var hf: Heightfield = sim.ski_area.heightfield
	var net: RoadNetwork = sim.village.roads
	var gm: MultiMesh = _ground.multimesh
	var hm: MultiMesh = _heads.multimesh
	var n: int = 0
	var nh: int = 0
	for p: Vector2 in net.lamps:
		if n >= MAX_HALOS:
			break
		var near: Array = net.nearest_on_road(p)
		var to_road: Vector2 = (near[0] as Vector2) - p
		var d: Vector2 = to_road.normalized() if to_road.length() > 0.1 else Vector2(0.0, -1.0)
		var head: Vector2 = p + d * LAMP_REACH
		var y: float = hf.height_at(head.x, head.y)
		gm.set_instance_transform(n, Transform3D(Basis.IDENTITY.scaled(Vector3(11.0, 1.0, 11.0)), Vector3(head.x, y + 0.12, head.y)))
		n += 1
		hm.set_instance_transform(nh, Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 1.6, 1.6)), Vector3(head.x, hf.height_at(p.x, p.y) + LAMP_HEAD - 0.35, head.y)))
		nh += 1
	# Lumière des portes et vitrines sur la neige.
	for b: Building in sim.village.buildings:
		if n >= MAX_HALOS or b.type_id == "parking":
			continue
		var f: Vector2 = b.facing()
		var s: Vector2 = b.size()
		var at: Vector2 = b.xz + f * (absf(f.x) * s.x * 0.5 + absf(f.y) * s.y * 0.5 + 1.8)
		var w: float = clampf(absf(f.y) * s.x + absf(f.x) * s.y, 6.0, 16.0)
		var bs: Basis = Basis(Vector3.UP, atan2(f.x, f.y)).scaled(Vector3(w * 0.8, 1.0, 5.0))
		gm.set_instance_transform(n, Transform3D(bs, Vector3(at.x, hf.height_at(at.x, at.y) + 0.12, at.y)))
		n += 1
	gm.visible_instance_count = n
	hm.visible_instance_count = nh
	halo_count = n + nh


## Lueur de lanterne : trois quads verticaux croisés (visible sous tous les angles), dégradé radial.
static func _cross_quads() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for a: float in [0.0, PI / 3.0, 2.0 * PI / 3.0]:
		var r: Vector3 = Vector3(cos(a), 0.0, sin(a)) * 0.5
		var pts: Array[Vector3] = [-r + Vector3.UP * 0.5, r + Vector3.UP * 0.5, r - Vector3.UP * 0.5, -r - Vector3.UP * 0.5]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(1.0, 0.78, 0.45))
			st.set_normal(Vector3.UP)
			st.set_uv(uvs[i])
			st.add_vertex(pts[i])
	return st.commit()
