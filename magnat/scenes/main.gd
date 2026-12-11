extends Node
## Assemblage : simulation, carte 3D, caméra, interface, sauvegarde.

var game: Game
var view: StationView
var rig: CameraRig


func _ready() -> void:
	game = Game.new()
	game.new_game()
	view = StationView.new()
	add_child(view)
	view.setup(game)
	rig = CameraRig.new()
	rig.min_distance = 90.0
	rig.max_distance = 1300.0
	rig.distance = 420.0
	rig.pitch_near_deg = 20.0
	rig.pitch_far_deg = 40.0
	rig.bounds_min = Vector3(-420.0, -100.0, -700.0)
	rig.bounds_max = Vector3(420.0, 600.0, 380.0)
	add_child(rig)
	rig.set_height_sampler(Terrain.height)
	rig.focus_on(Vector3(0.0, 0.0, -90.0), 340.0, 0.0)
