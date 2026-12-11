extends SceneTree
func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(390, 844))
	root.size = Vector2i(390, 844)
	await process_frame
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i: int in 4:
		await process_frame
	var v: StationView = main.get("view")
	var mode: String = OS.get_cmdline_user_args()[0]
	if mode == "nofog":
		v.env.fog_enabled = false
	elif mode == "linear":
		v.env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	elif mode == "nosun":
		v.sun.visible = false
	elif mode == "noamb":
		v.env.ambient_light_energy = 0.0
	for i: int in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	print(mode, " ", img.get_pixel(100, 700), " ", img.get_pixel(60, 150))
	quit()
