extends SceneTree
## Échantillon des hauteurs du site d'origine (test de non-régression de SiteCatalog).
## Usage : godot --headless --path . --script res://tools/dump_heights.gd -- tests/fixtures/heights_origin.json


func _initialize() -> void:
	var hf: Heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	var out: Array[float] = []
	for z: int in range(0, hf.size, 8):
		for x: int in range(0, hf.size, 8):
			out.append(snappedf(hf.height_at_vertex(x, z), 0.001))
	var path: String = OS.get_cmdline_user_args()[0]
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"seed": 7, "step": 8, "heights": out}))
	f.close()
	print("échantillons : %d" % out.size())
	quit()
