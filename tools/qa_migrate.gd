extends SceneTree
## QA : charge une vraie sauvegarde ancienne dans la scène principale complète (chargement, migration,
## vues, une journée jouée, réécriture puis rechargement). Écrit dans user://qa_migrate.json (jamais la
## vraie partie). Usage : godot --headless --path . --script res://tools/qa_migrate.gd -- res://tests/fixtures/save_v1_advanced.json

const TMP: String = "user://qa_migrate.json"


func _initialize() -> void:
	OS.set_environment("ALTITUDE_TUTORIAL", "off")
	var src: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "res://tests/fixtures/save_v1_advanced.json"
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(src))
	DirAccess.copy_absolute(ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(TMP))
	print("AVANT  argent=%d jour=%d pistes=%d remontées=%d bâtiments=%d" % [
		int(raw["resort"]["economy"]["money"]), int(raw["resort"]["clock"]["day"]),
		(raw["ski_area"]["pistes"] as Array).size(), (raw["ski_area"]["lifts"] as Array).size(),
		(raw["village"]["buildings"] as Array).size()])
	for pass_i: int in 2:
		var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
		main.set("save_path", TMP)
		root.add_child(main)
		while main.get("progression") == null or main.get("hud") == null:
			await process_frame
		for i: int in 30:
			await process_frame
		_report("CHARGÉ%d" % pass_i, main)
		var sim: ResortSim = main.get("sim")
		var d0: int = sim.clock.day
		var guard: int = 0
		while sim.clock.day == d0 and guard < 200000:
			sim.step(0.5)
			guard += 1
			if guard % 40 == 0:
				main.call("evaluate_progression")
		_report("JOUÉ%d" % pass_i, main)
		print("save_now=", main.call("save_now"))
		main.queue_free()
		await process_frame
		await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	quit()


func _report(tag: String, main: Node) -> void:
	var sim: ResortSim = main.get("sim")
	var area: SkiArea = main.get("ski_area")
	var village: Village = main.get("village")
	var prog: Progression = main.get("progression")
	var dom: Domain = main.get("domain")
	var bad: int = 0
	for p: Piste in area.pistes:
		bad += 0 if p.is_valid() else 1
	print("%s argent=%d jour=%d étoiles=%d objectifs=%d pistes=%d remontées=%d bâtiments=%d secteurs=%d invalides=%d skieurs=%d notice=%s" % [
		tag, sim.economy.money, sim.clock.day, prog.tier(), prog.done_count(), area.pistes.size(), area.lifts.size(),
		village.buildings.size(), dom.owned_count() if dom != null else -1, bad, sim.skiers.size(), str(main.get("_migration_notice"))])
