extends SceneTree
## Lanceur de tests minimal, sans dépendance externe.
## Usage : godot --headless --script res://tests/run_tests.gd
## Chaque fichier tests/test_*.gd expose des méthodes test_*() ; échec = assertion fausse,
## erreur du moteur pendant le test (plantage de script, accès invalide…), ou fichier qui ne charge pas.

## Compte les erreurs du moteur et des scripts (un test qui plante doit compter comme un échec).
class ErrorCounter extends Logger:
	var count: int = 0
	var last: String = ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1
		last = "%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function]


var failures: int = 0
var passed: int = 0
var current: String = ""
var _errors: ErrorCounter = ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	var dir: DirAccess = DirAccess.open("res://tests")
	var files: PackedStringArray = dir.get_files()
	files.sort()
	var only: String = OS.get_environment("TESTS_ONLY")   # filtre facultatif : TESTS_ONLY=piste_router
	for f: String in files:
		if f.begins_with("test_") and f.ends_with(".gd") and (only == "" or f.contains(only)):
			_run_file("res://tests/" + f)
	OS.remove_logger(_errors)
	print("\n%d réussis, %d échecs" % [passed, failures])
	quit(1 if failures > 0 else 0)


func _run_file(path: String) -> void:
	current = path.get_file()
	var script: GDScript = load(path) as GDScript
	if script == null or not script.can_instantiate():
		check(false, "le fichier de test ne se charge pas (erreur de syntaxe ?)")
		return
	var suite: Object = script.new()
	if suite == null:
		check(false, "le fichier de test ne s'instancie pas")
		return
	suite.set("runner", self)
	for m: Dictionary in script.get_script_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			current = path.get_file() + "::" + name
			var before: int = failures
			var errors_before: int = _errors.count
			suite.call(name)
			if _errors.count != errors_before:
				check(false, "erreur pendant le test : " + _errors.last)
			if failures == before:
				passed += 1
				print("  ok   ", current)


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		printerr("  ÉCHEC ", current, " : ", msg)
