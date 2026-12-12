extends SceneTree
## Vérifie le défilement tactile de la liste du Marché (doigt posé sur une ligne).
## xvfb-run -a godot --path . --script res://tools/scroll_check.gd

var main: Node
var hud: Hud


func _initialize() -> void:
	OS.set_environment("MAGNAT_SAVE", "off")
	DisplayServer.window_set_size(Vector2i(390, 844))
	root.size = Vector2i(390, 844)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.set_meta("capture_opts", {})
	root.add_child(main)
	await _frames(5)
	hud = main.get("hud")
	hud.visible = true
	hud.close_modal()
	hud.set_speed(1)
	hud.open_page("market", -1)
	await _frames(30)
	var sc: ScrollContainer = hud.get("_scroll")
	var page0: String = String(hud.current_page()["kind"])
	await _drag(Vector2(195, 720), Vector2(195, 420))
	await _frames(10)
	var page1: String = String(hud.current_page()["kind"])
	print("défilement %d, page %s -> %s" % [sc.scroll_vertical, page0, page1])
	var ok: bool = sc.scroll_vertical > 150 and page1 == "market"
	# Un appui simple doit toujours ouvrir la fiche.
	await _drag(Vector2(195, 700), Vector2(195, 702))
	await _frames(10)
	var page2: String = String(hud.current_page()["kind"])
	print("appui simple -> page %s" % page2)
	ok = ok and page2 == "lot"
	print("DÉFILEMENT OK" if ok else "DÉFILEMENT ÉCHEC")
	quit(0 if ok else 1)


func _drag(a: Vector2, b: Vector2) -> void:
	var t: InputEventScreenTouch = InputEventScreenTouch.new()
	t.position = a
	t.pressed = true
	Input.parse_input_event(t)
	await _frames(2)
	for i: int in range(1, 13):
		var d: InputEventScreenDrag = InputEventScreenDrag.new()
		d.position = a.lerp(b, float(i) / 12.0)
		d.relative = (b - a) / 12.0
		Input.parse_input_event(d)
		await _frames(1)
	var r: InputEventScreenTouch = InputEventScreenTouch.new()
	r.position = b
	r.pressed = false
	Input.parse_input_event(r)
	await _frames(2)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
