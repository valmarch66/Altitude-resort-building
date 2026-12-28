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
	# On attend la fin de l'élan et on vise le milieu d'une ligne : à hauteur fixe, l'appui tombait parfois entre deux lignes.
	while absf(float(hud.get("_fling_v"))) > 30.0:
		await process_frame
	var y: float = _row_y(sc)
	print("sous le doigt à y=700 : %s ; ligne visée à y=%d" % ["une ligne" if _on_row(sc, 700.0) else "un espace vide", int(y)])
	await _drag(Vector2(195, y), Vector2(195, y + 2.0))
	await _frames(10)
	var page2: String = String(hud.current_page()["kind"])
	print("appui simple -> page %s" % page2)
	ok = ok and page2 == "lot"
	print("DÉFILEMENT OK" if ok else "DÉFILEMENT ÉCHEC")
	quit(0 if ok else 1)


func _rows(sc: ScrollContainer) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for n: Node in sc.find_children("*", "Button", true, false):
		var r: Rect2 = (n as Button).get_global_rect()
		if r.size.x > 250.0 and r.size.y > 40.0 and (n as Button).is_visible_in_tree():
			out.append(r)
	return out


func _on_row(sc: ScrollContainer, y: float) -> bool:
	for r: Rect2 in _rows(sc):
		if r.has_point(Vector2(195, y)):
			return true
	return false


func _row_y(sc: ScrollContainer) -> float:
	var view: Rect2 = sc.get_global_rect()
	for r: Rect2 in _rows(sc):
		var y: float = r.get_center().y
		if y > view.position.y + 40.0 and y < minf(view.end.y, 740.0) - 10.0:
			return y
	return 700.0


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
