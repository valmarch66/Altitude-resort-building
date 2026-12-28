class_name CivicLook
extends RefCounted
## Bâtiments publics dans le style du village : modèle (tools/blender/publics.py), teintes propres, sapins et véhicules du parvis.

const FIRST_ROW: int = 32          ## première ligne de la planche des teintes (KitLook.palette_texture)
const IDS: Array[String] = ["mairie", "ecole", "poste", "medical", "pompiers", "dechets", "gare", "tourisme", "parc", "fetes", "eglise", "place"]

## Teintes par équipement : emplacement -> couleur (la matière reste celle de l'emplacement). Le reste vient de COMMON.
const COMMON: Dictionary = {"beam": "6f5340", "rail": "9a7752", "siding": "a58258", "frame": "f1e8d8", "stone": "aaa196", "plaster": "efe4cf",
	"shutter": "2f5546", "door": "6d4c33", "coat": "3f5f8e", "trousers": "3f7a4c", "fabric_a": "b02a2c", "fabric_b": "f2ede2", "letters": "e3b45c", "foliage": "6f9160"}
const TINTS: Dictionary = {
	"mairie": {"plaster": "edc98c", "shutter": "2f5546", "stone": "b3a999"},
	"ecole": {"plaster": "f0d9b4", "shutter": "2c6a78", "door": "2c6a78"},
	"poste": {"plaster": "efe6d6", "shutter": "2b4a86", "coat": "f0b91e", "fabric_a": "2b4a86", "fabric_b": "f2c53a", "trousers": "24407e", "door": "2b4a86", "letters": "24407e", "paint": "f0b91e"},
	"medical": {"plaster": "eef0ec", "siding": "c39d6c", "shutter": "5f7f78", "fabric_a": "2f8f6a", "letters": "39c988", "door": "5a7a70", "beam": "8a6a4c", "paint": "f1f0ea"},
	"pompiers": {"plaster": "f0e2cc", "shutter": "9c2222", "door": "b3221f", "paint": "b8161a", "letters": "f6ead2", "coat": "4a74b8"},
	"dechets": {"siding": "8f6f4c", "coat": "4a6f9c", "fabric_a": "d9a21e", "trousers": "3b8a52", "door": "7c5136", "fabric_b": "e8e6df", "letters": "e8b23a"},
	"gare": {"siding": "b08a5c", "door": "2f5a5e", "coat": "2f5a5e", "letters": "ecb04e"},
	"tourisme": {"siding": "b58d5e", "coat": "4272a8", "trousers": "22262c", "door": "7a4a2c"},
	"parc": {"frame": "f0ece2", "coat": "3d6b5a", "rail": "a98a62"},
	"fetes": {"siding": "a87f52", "door": "7e2a26", "coat": "2f6b57"},
	"eglise": {"plaster": "f3ece0", "roof": "6b747b", "door": "5b3b28", "stone": "a89e92"},
	"place": {"ground": "c4bbac", "siding": "9a7550", "coat": "2f6b57"},
}
## Sapins du parvis : x, z, hauteur (1 = 9 m). Véhicules garés : modèle, x, z, angle, ligne de peinture (-1 : celle de l'équipement).
const FIRS: Dictionary = {
	"mairie": [Vector3(-9.0, -6.2, 0.62), Vector3(9.1, -5.8, 0.55)],
	"ecole": [Vector3(-10.0, -1.6, 0.42), Vector3(10.2, -8.0, 0.62)],
	"poste": [Vector3(6.2, -4.8, 0.58), Vector3(6.4, -1.6, 0.40)],
	"medical": [Vector3(-9.0, -5.6, 0.6), Vector3(8.6, 2.6, 0.34)],
	"pompiers": [Vector3(-9.2, -5.6, 0.58)],
	"dechets": [Vector3(9.4, -9.6, 0.6), Vector3(-10.4, -4.0, 0.55), Vector3(-10.4, 1.0, 0.48)],
	"gare": [Vector3(10.0, -6.6, 0.62), Vector3(-10.4, -5.2, 0.52)],
	"tourisme": [Vector3(6.8, -4.2, 0.62), Vector3(-6.9, -3.4, 0.5)],
	"parc": [Vector3(-7.4, -7.2, 0.78), Vector3(-4.8, -8.4, 0.52), Vector3(-8.6, -4.4, 0.46), Vector3(8.2, 7.4, 0.56), Vector3(4.4, -9.4, 0.46), Vector3(8.6, 4.6, 0.52), Vector3(-7.8, 8.2, 0.6)],
	"fetes": [Vector3(-8.9, -5.4, 0.6), Vector3(8.6, -3.2, 0.52)],
	"eglise": [Vector3(-6.2, 6.4, 0.5), Vector3(6.2, 6.4, 0.5), Vector3(-6.6, -9.4, 0.62)],
	"place": [Vector3(0.0, -5.9, 0.85)],
}
const CARS: Dictionary = {
	"poste": [["fourgon", 5.6, 2.2, 0.0, -1]],
	"medical": [["fourgon", -4.4, 5.2, 180.0, -1], ["citadine", -6.8, 5.5, 180.0, 13]],
	"gare": [["bus", -4.4, 2.35, 90.0, 13]],
}

static func has(id: String) -> bool:
	return IDS.has(id)


static func model(id: String) -> String:
	return "pub_" + id


static func row(id: String) -> int:
	return FIRST_ROW + IDS.find(id)


## Ligne de palette de l'équipement n (ordre de IDS).
static func palette(n: int) -> Dictionary:
	var id: String = IDS[n]
	var out: Dictionary = {}
	var own: Dictionary = TINTS[id] as Dictionary
	var all: Dictionary = COMMON.duplicate()
	all.merge(own, true)
	for s: String in all:
		var base: Array = KitMesh.BASE[s] as Array
		out[s] = [int(base[0]) if s != "roof" else KitMesh.L_SLATE, int(base[1]), Color(String(all[s]))]
	return out


static func data(id: String, key: int) -> Color:
	return Color(float(row(id)), 0.06, float(SimRng.hash2(key, 17, 41) % 1000) / 1000.0, 0.0)


## Pose l'équipement achevé, ses véhicules et ses sapins. Clés posées dans `houses` : "c<parcelle>" et "c<parcelle>_<n>".
static func put(houses: KitField, firs: Array[Transform3D], id: String, p: int, xf: Transform3D, radius: float = 14.0) -> Array[String]:
	var keys: Array[String] = ["c%d" % p]
	houses.put(keys[0], model(id), xf, data(id, p), radius)
	for c: Array in (CARS.get(id, []) as Array):
		var k: String = "c%d_%d" % [p, keys.size()]
		var line: int = int(c[4]) if int(c[4]) >= 0 else row(id)
		houses.put(k, String(c[0]), xf * Transform3D(Basis(Vector3.UP, deg_to_rad(float(c[3]))), Vector3(float(c[1]), 0.06, float(c[2]))), Color(float(line), 0.0, 0.0, 0.0), 5.0)
		keys.append(k)
	for f: Vector3 in (FIRS[id] as Array):
		firs.append(xf * Transform3D(Basis(Vector3.UP, f.x + f.y).scaled(Vector3.ONE * f.z), Vector3(f.x, 0.0, f.y)))
	return keys
