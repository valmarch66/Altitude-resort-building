extends Node3D
## Scène principale (étape 1) : montagne, décor, lumière de la journée de ski, caméra tactile, interface.
## Pour les captures : ALTITUDE_HOUR fixe l'heure (ex. 17.6), ALTITUDE_VIEW = "near" | "village" | "far".

const WORLD_SEED: int = 7

var heightfield: Heightfield
var rig: CameraRig
var atmosphere: Atmosphere
var hud: Hud
var village: VillageView


func _ready() -> void:
	heightfield = Heightfield.new(161, 12.0, WORLD_SEED)
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	var terrain: TerrainView = TerrainView.new()
	add_child(terrain)
	terrain.build(heightfield)
	# Le relief s'éclaire par ses facettes ; ses ombres portées géantes crénelaient (ADR-004).
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var backdrop: BackdropView = BackdropView.new()
	add_child(backdrop)
	backdrop.build(heightfield)
	for child: Node in backdrop.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var village_area: Rect2 = heightfield.village_rect()
	var clear: Array[Rect2] = [village_area.grow(10.0), heightfield.ski_area_rect()]
	var forest: ForestView = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31, 3000, clear)
	var rocks: RockField = RockField.new()
	add_child(rocks)
	rocks.build(heightfield, WORLD_SEED * 53, 240, clear, forest.edge_points)
	village = VillageView.new()
	add_child(village)
	village.build(heightfield, village_area, WORLD_SEED * 97)
	atmosphere.window_glow_changed.connect(village.set_window_glow)

	var s: float = heightfield.world_size()
	rig = CameraRig.new()
	add_child(rig)
	rig.set_height_sampler(heightfield.height_at)
	rig.max_distance = 1900.0
	rig.pitch_far_deg = 20.0  # = PITCH_MIN : vue panoramique basse au loin (courbe inversée volontairement)
	rig.pitch_near_deg = 26.0
	rig.bounds_min = Vector3(s * 0.2, -100.0, s * 0.15)
	rig.bounds_max = Vector3(s * 0.8, 1200.0, s * 0.95)
	_apply_start_view(village_area)
	atmosphere.attach_snowfall(rig.camera)

	hud = Hud.new()
	add_child(hud)
	hud.set_money(12500)
	hud.set_stars(0)

	var h: String = OS.get_environment("ALTITUDE_HOUR")
	atmosphere.set_hour(float(h) if h != "" else 16.9)
	village.set_window_glow(atmosphere.window_glow)
	hud.set_clock(1, int(atmosphere.hour * 60.0))


func _apply_start_view(village_area: Rect2) -> void:
	var s: float = heightfield.world_size()
	var view: String = OS.get_environment("ALTITUDE_VIEW")
	var c: Vector2 = village_area.get_center()
	match view:
		"village":
			rig.target = Vector3(c.x, heightfield.height_at(c.x, c.y), c.y)
			rig.distance = 190.0
			rig.yaw_deg = 24.0
		"near":
			var z: float = s * 0.62
			rig.target = Vector3(s * 0.5, heightfield.height_at(s * 0.5, z), z)
			rig.distance = 420.0
			rig.yaw_deg = 10.0
		_:
			var zf: float = s * 0.6
			rig.target = Vector3(s * 0.5, heightfield.height_at(s * 0.5, zf), zf)
			rig.distance = 1500.0
			rig.yaw_deg = 16.0
