extends Node3D
## Scène principale (étape 1) : montagne, décor, lumière de la journée de ski, caméra tactile.
## Pour les captures, la variable d'environnement ALTITUDE_HOUR fixe l'heure (ex. 17.6).

const WORLD_SEED: int = 7

var heightfield: Heightfield
var rig: CameraRig
var atmosphere: Atmosphere


func _ready() -> void:
	heightfield = Heightfield.new(161, 12.0, WORLD_SEED)
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	var terrain: TerrainView = TerrainView.new()
	add_child(terrain)
	terrain.build(heightfield)
	var forest: ForestView = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31)
	var s: float = heightfield.world_size()
	rig = CameraRig.new()
	add_child(rig)
	rig.target = Vector3(s * 0.5, heightfield.height_at(s * 0.5, s * 0.5), s * 0.5)
	rig.bounds_min = Vector3(s * 0.25, -100.0, s * 0.25)
	rig.bounds_max = Vector3(s * 0.75, 900.0, s * 0.9)
	rig.distance = 1250.0
	rig.pitch_deg = 13.0
	rig.yaw_deg = 14.0
	atmosphere.attach_snowfall(rig.camera)
	var h: String = OS.get_environment("ALTITUDE_HOUR")
	atmosphere.set_hour(float(h) if h != "" else 16.4)
