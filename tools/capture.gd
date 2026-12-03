extends SceneTree
## Capture d'écran déterministe de la scène principale.
## Usage : xvfb-run -a -s "-screen 0 1600x900x24" godot --script res://tools/capture.gd -- out.png [frames] [res://scene.tscn]

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://capture.png"
	var frames: int = int(args[1]) if args.size() > 1 else 12
	var scene_path: String = args[2] if args.size() > 2 else "res://scenes/main.tscn"
	var scene: Node = (load(scene_path) as PackedScene).instantiate()
	root.add_child(scene)
	for i: int in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(out)
	print("capture ", out, " -> ", error_string(err), " ", img.get_size())
	quit(0 if err == OK else 1)
