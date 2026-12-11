extends SceneTree
## Capture « iPhone » : 390×844 pt en portrait, qualité mobile par défaut (niveau 1, comme sur téléphone),
## station chargée depuis une sauvegarde, météo imposée, outil de construction ouvert en option.
## Usage :
##   xvfb-run -a -s "-screen 0 1200x2600x24" godot --path . --script res://tools/capture_mobile.gd -- out.png \
##       [--save=res://tests/fixtures/save_v1_advanced.json] [--weather=0|1|2] [--tool=pistes] [--scale=2] [--frames=40]
## Sert à vérifier que le téléphone ressemble aux captures « carte postale » (étape 15, retour iPhone).

var main: Node
var _dst: String = ""
var _backup: PackedByteArray = PackedByteArray()


func _initialize() -> void:
	var pos: Array[String] = []
	var opts: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
		else:
			pos.append(a)
	var out: String = pos[0] if pos.size() > 0 else "user://mobile.png"
	var sc: float = float(opts.get("scale", "2"))
	OS.set_environment("ALTITUDE_SCREEN_SCALE", str(sc))
	OS.set_environment("ALTITUDE_SAVE", "off")
	OS.set_environment("ALTITUDE_TITLE", "off")
	var px: Vector2i = Vector2i(roundi(390.0 * sc), roundi(844.0 * sc))
	DisplayServer.window_set_position(Vector2i.ZERO)
	DisplayServer.window_set_size(px)
	root.size = px
	for i: int in 3:
		await process_frame
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	var save_src: String = String(opts.get("save", ""))
	if save_src != "":
		OS.set_environment("ALTITUDE_SAVE", "")
		# La scène lit la sauvegarde de la carrière (GameSession) : copie de la sauvegarde d'essai à sa place,
		# l'originale est remise en fin de capture.
		_dst = ProjectSettings.globalize_path(GameSession.current_save_path())
		if FileAccess.file_exists(_dst):
			_backup = FileAccess.get_file_as_bytes(_dst)
		DirAccess.copy_absolute(ProjectSettings.globalize_path(save_src), _dst)
	root.add_child(main)
	while main.get("build") == null:
		await process_frame
	for i: int in 5:
		await process_frame
	var tut: Tutorial = main.get("tutorial")
	if tut != null and not opts.has("tutorial"):
		tut.skip()
	var q: QualitySettings = main.get("quality")
	q.mobile_override = 1
	q.density_override = 3.0
	q.base_level = 1
	q.set_mode(QualitySettings.Mode.HIGH if opts.has("high") else QualitySettings.Mode.AUTO, false)
	if opts.has("weather"):
		var w: int = int(opts["weather"])
		(main.get("sim") as ResortSim).events.weather_today = w
		var look: Vector2 = EventView.weather_look(w)
		var atmo: Atmosphere = main.get("atmosphere")
		atmo.set_weather(look.x, look.y)
		atmo.settle_weather()
		atmo.set_hour(atmo.hour)
	var tool: String = String(opts.get("tool", ""))
	if tool != "":
		var hud: Hud = main.get("hud")
		var idx: int = {"pistes": 0, "lifts": 1, "village": 2, "demolish": 3}.get(tool, 0)
		(hud._tool_buttons[idx] as HudButton).button_pressed = true
	var frames: int = int(opts.get("frames", "40"))
	for i: int in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(out)
	var rig: CameraRig = main.get("rig")
	print("camera pitch=%.1f base=%.1f dist=%.0f fov=%.1f" % [rig.view_pitch_deg, rig.pitch_deg, rig.distance, rig.vertical_fov()])
	print("capture ", out, " -> ", error_string(err), " ", img.get_size())
	main.set("save_path", "")
	if _dst != "":
		if _backup.is_empty():
			DirAccess.remove_absolute(_dst)
		else:
			var f: FileAccess = FileAccess.open(_dst, FileAccess.WRITE)
			f.store_buffer(_backup)
			f.close()
	quit(0 if err == OK else 1)
