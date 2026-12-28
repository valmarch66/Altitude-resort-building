extends Node3D
## Rue témoin jouable : scène à part, ouverte depuis l'écran titre. Aucune sauvegarde n'est lue ni écrite.

var view: StreetView
var ui: StreetUi


func _ready() -> void:
	view = StreetView.new()
	add_child(view)
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	ui = StreetUi.new()
	layer.add_child(ui)
	ui.setup(view)
	await view.build()
	ui.ready_to_play()
