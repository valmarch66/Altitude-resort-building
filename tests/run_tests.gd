extends SceneTree
## Lanceur de tests minimal, sans dépendance externe.
## Usage : godot --headless --script res://tests/run_tests.gd
## Chaque fichier tests/test_*.gd expose des méthodes test_*() ; échec = assertion fausse.

var failures: int = 0
var passed: int = 0
var current: String = ""


func _initialize() -> void:
	var dir: DirAccess = DirAccess.open("res://tests")
	var files: PackedStringArray = dir.get_files()
	files.sort()
	for f: String in files:
		if f.begins_with("test_") and f.ends_with(".gd"):
			_run_file("res://tests/" + f)
	print("\n%d réussis, %d échecs" % [passed, failures])
	quit(1 if failures > 0 else 0)


func _run_file(path: String) -> void:
	var script: GDScript = load(path) as GDScript
	var suite: Object = script.new()
	suite.set("runner", self)
	for m: Dictionary in script.get_script_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			current = path.get_file() + "::" + name
			var before: int = failures
			suite.call(name)
			if failures == before:
				passed += 1
				print("  ok   ", current)


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		printerr("  ÉCHEC ", current, " : ", msg)
