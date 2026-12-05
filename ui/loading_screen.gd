class_name LoadingScreen
extends CanvasLayer
## Écran de chargement : la salle d'attente de la gare de départ (WaitingRoomView, même décor que la
## page web). La jauge du tableau des départs suit la génération du monde.
## Sur le web, il prend le relais de la page HTML (window.altitudeHandoff) sans saut visible : la page
## a déjà rempli la moitié de la jauge pendant le téléchargement.

var _root: Control
var _view: WaitingRoomView
var _base: float = 0.0


func _init() -> void:
	layer = 100


func _ready() -> void:
	if OS.has_feature("web"):
		_base = 0.5
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_fit_root()
	_view = WaitingRoomView.new()
	_root.add_child(_view)
	_view.set_progress(0.0, "Montée des cabines", _base)
	get_viewport().size_changed.connect(_fit_root)
	if OS.has_feature("web"):
		_handoff.call_deferred()


## Relais avec la page web : deux images Godot affichées, puis la page s'efface en fondu.
func _handoff() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	JavaScriptBridge.eval("window.altitudeHandoff && window.altitudeHandoff()")


## Met à jour la jauge (0..1) et la ligne du tableau.
func set_progress(value: float, status: String) -> void:
	if _view != null:
		_view.set_progress(value, status, _base)


## Termine : jauge pleine, fondu, puis libération.
func finish() -> void:
	set_progress(1.0, "Embarquement")
	var tw: Tween = create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE).set_delay(0.25)
	tw.tween_callback(queue_free)


## Le contenu est en points, mis à l'échelle du viewport.
func _fit_root() -> void:
	var vp: Viewport = get_viewport()
	var u: float = AltitudeTheme.units_per_pt(vp)
	var vis: Rect2 = vp.get_visible_rect()
	_root.position = vis.position
	_root.scale = Vector2(u, u)
	_root.size = vis.size / u
