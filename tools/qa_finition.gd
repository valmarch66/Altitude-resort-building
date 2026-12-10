extends SceneTree
## Contrôle qualité du lot V (finition) en portrait 390×844 pt (×2) : HUD d'une station avancée,
## fantôme rouge avec sa raison, pastille « Annuler » après une construction, réglages.
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/qa_finition.gd -- OUT_DIR [étapes]
## Étapes (par défaut toutes) : hud,ghost,undo,settings

var main: Node
var out_dir: String = "res://out"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else out_dir
	var steps: String = args[1] if args.size() > 1 else "hud,ghost,undo,settings"
	OS.set_environment("ALTITUDE_SCREEN_SCALE", "2")
	OS.set_environment("ALTITUDE_TITLE", "off")
	var px: Vector2i = Vector2i(780, 1688)
	DisplayServer.window_set_size(px)
	root.size = px
	await _frames(3)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/fixtures/save_v1_advanced.json"),
			ProjectSettings.globalize_path("user://qa_finition.json"))
	main.set("save_path", "user://qa_finition.json")
	root.add_child(main)
	while main.get("build") == null:
		await process_frame
	await _frames(8)
	var tut: Tutorial = main.get("tutorial")
	if tut != null:
		tut.skip()
	await _frames(20)
	if steps.contains("hud"):
		(main.get("hud") as Hud).toggle_stats()
		(main.get("tips") as FeatureTips).show_once("city")
		await _frames(6)
		_shot("hud")
		(main.get("hud") as Hud).toggle_stats()
		(main.get("tips") as FeatureTips).dismiss()
	var b: BuildController = main.get("build")
	var village: Village = main.get("village")
	if steps.contains("ghost"):
		(main.get("hud") as Hud).press_tool("village")
		await _frames(4)
		b.select_building_type("chalet")
		var b0: Building = village.buildings[0]
		b.tap_ground(b0.xz + Vector2(b0.rect().size.x * 0.8, 0.0))   # à cheval sur un bâtiment : refusé
		_focus(b)
		(main.get("tips") as FeatureTips).dismiss()
		await _frames(12)
		_shot("ghost")
		print("QA ghost errors=", b.draft_building.errors if b.draft_building != null else [])
	if steps.contains("undo"):
		if b.tool != "village":
			(main.get("hud") as Hud).press_tool("village")
			await _frames(4)
		b.select_building_type("chalet")
		var z2: Rect2 = village.buildable_rect()
		for i: int in 200:
			var p: Vector2 = z2.position + Vector2(randf() * z2.size.x, randf() * z2.size.y)
			b.tap_ground(p)
			if b.draft_building != null and b.draft_building.is_valid():
				break
		var m0: int = b.money
		var id: int = b.confirm()
		await _frames(10)
		_shot("undo")
		print("QA undo id=%d can=%s money=%d→%d" % [id, b.can_undo_build(), m0, b.money])
		var r: int = b.undo_last_build()
		await _frames(4)
		print("QA undo refund=%d money=%d" % [r, b.money])
		(main.get("hud") as Hud).clear_tool()
	if steps.contains("settings"):
		var st: ObjectivesPanel = main.get("objectives")
		st.open()
		await _frames(10)
		st.call("_on_new_game")
		st.call("_on_new_game")
		await _frames(4)
		var sc: ScrollContainer = st.get("_scroll")
		sc.scroll_vertical = 5000
		await _frames(6)
		_shot("settings")
	quit()


func _focus(b: BuildController) -> void:
	if b.draft_building != null and b.rig != null:
		var xz: Vector2 = b.draft_building.xz
		b.rig.focus_on(Vector3(xz.x, b.heightfield.height_at(xz.x, xz.y), xz.y), 220.0, 0.01)


func _shot(name: String) -> void:
	var img: Image = root.get_texture().get_image()
	var path: String = out_dir.path_join("qa_%s.png" % name)
	img.save_png(path)
	print("QA shot ", path)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
