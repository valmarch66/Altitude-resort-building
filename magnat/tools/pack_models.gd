extends SceneTree
## Convertit les gros modèles « PKM1 » (écrits par tools/blender/kit.py) en « PKM2 », lus d'un bloc par KitMesh._raw2.
## À lancer après toute reconstruction dans Blender : godot --headless --path . --script res://tools/pack_models.gd
const MIN_VERTS: int = 3000


func _initialize() -> void:
	var before: int = 0
	var after: int = 0
	for file: String in DirAccess.get_files_at(KitMesh.DIR):
		if not file.ends_with(".pkm"):
			continue
		var path: String = KitMesh.DIR + file
		var h: FileAccess = FileAccess.open(path, FileAccess.READ)
		var magic: String = h.get_buffer(4).get_string_from_ascii()
		var nv: int = h.get_32()
		var len0: int = h.get_length()
		h.close()
		if magic == "PKM2" and "--again" in OS.get_cmdline_user_args():
			_squeeze(path)
		if magic != "PKM1" or nv < MIN_VERTS:
			continue
		var d: Dictionary = KitMesh.raw(file.trim_suffix(".pkm"))
		var s: PackedByteArray = d["s"]
		var a: PackedByteArray = d["a"]
		var x: PackedByteArray = d["x"]
		var u2: PackedVector2Array = PackedVector2Array()
		var c: PackedColorArray = PackedColorArray()
		var n: PackedVector3Array = PackedVector3Array()
		u2.resize(nv)
		c.resize(nv)
		n.resize(nv)
		for k: int in nv:
			var e: Array = KitMesh.BASE[KitMesh.SLOTS[s[k]]] as Array
			u2[k] = Vector2(float(e[0]), float(e[1]) + float(x[k]) / 260.0)
			c[k] = Color(float(s[k]) / 255.0, 0.0, 0.0, float(a[k]) / 255.0)
			n[k] = (d["n"] as PackedVector3Array)[k].snapped(Vector3.ONE / 128.0)
		var b: PackedByteArray = PackedByteArray()
		for part: PackedByteArray in [(d["p"] as PackedVector3Array).to_byte_array(), n.to_byte_array(), (d["u"] as PackedVector2Array).to_byte_array(),
				u2.to_byte_array(), c.to_byte_array(), s, a, x, (d["i"] as PackedInt32Array).to_byte_array()]:
			b.append_array(part)
		var z: PackedByteArray = b.compress(FileAccess.COMPRESSION_ZSTD)
		var o: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		o.store_buffer("PKM2".to_ascii_buffer())
		o.store_32(nv)
		o.store_32((d["i"] as PackedInt32Array).size())
		o.store_32(b.size())
		o.store_buffer(z)
		o.close()
		before += len0
		after += z.size()
	print("gros modèles : %d Ko avant, %d Ko après" % [before / 1024, after / 1024])
	quit()


## Recompresse un modèle déjà converti (après un changement de niveau de compression dans project.godot).
func _squeeze(path: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	var head: PackedByteArray = f.get_buffer(16)
	var b: PackedByteArray = f.get_buffer(f.get_length() - 16).decompress(head.decode_u32(12), FileAccess.COMPRESSION_ZSTD)
	f.close()
	var o: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	o.store_buffer(head)
	o.store_buffer(b.compress(FileAccess.COMPRESSION_ZSTD))
	o.close()
