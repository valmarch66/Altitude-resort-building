class_name CivicLook
extends RefCounted
## Bâtiments publics dans le style du village : modèle (tools/blender/publics.py), teintes propres, sapins et véhicules du parvis.

const FIRST_ROW: int = 32          ## première ligne de la planche des teintes (KitLook.palette_texture)
const IDS: Array[String] = ["mairie", "ecole", "poste", "medical", "pompiers", "dechets", "gare", "tourisme", "parc", "fetes", "eglise", "place",
	"scierie", "menuiserie", "btp", "hydro", "fromagerie", "brasserie", "cars", "blanchisserie", "casino",
	"sherpa", "palais", "belvedere", "palace",
	"lavoir", "verger", "jeux", "auguste", "marche", "salon", "glace"]
const BASE_COUNT: int = 25        ## les espaces de charme suivent, rangés après toutes les autres teintes
const MORE_ROW: int = 82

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
	"scierie": {"siding": "a37a4c", "rail": "d9b27a", "coat": "c2571f", "beam": "7a5a3c", "letters": "f0cf8e"},
	"menuiserie": {"plaster": "ecd9b6", "siding": "b08350", "rail": "d2a868", "shutter": "3c6350", "door": "3c6350", "beam": "80583a"},
	"btp": {"stone": "b0a79b", "siding": "8d9096", "door": "d08a1c", "letters": "f2b32a", "coat": "d2691e", "ground": "a8a29a", "fabric_a": "a8492f", "fabric_b": "d8cdb8", "shutter": "4b5a66"},
	"hydro": {"stone": "a9a299", "door": "2c4f63", "shutter": "4d6a58", "coat": "2f5f70", "letters": "eec56c", "roof": "5f6b74"},
	"fromagerie": {"siding": "a9804f", "shutter": "9c2f28", "door": "8a3a26", "fabric_a": "c03a30", "chrome": "d08a55", "coat": "b8622e", "letters": "f0c04e", "beam": "6b4a33"},
	"brasserie": {"plaster": "e3b56c", "siding": "8b6642", "chrome": "d08a55", "coat": "b8622e", "door": "2e4a3a", "shutter": "2e4a3a", "letters": "f2cf7a", "fabric_a": "2e4a3a"},
	"cars": {"plaster": "e6e2d8", "siding": "8f9aa2", "door": "1f4e7a", "coat": "1f4e7a", "letters": "f3d27c", "shutter": "1f4e7a", "ground": "a9a49c"},
	"casino": {"plaster": "fbe9c4", "ground": "f1e6d0", "stone": "b9ae9f", "beam": "d8cbb4", "rail": "cdbfa6", "frame": "fbf6ec", "roof": "8b8a86", "chrome": "d9ad55", "door": "5a2329", "fabric_a": "9e2430", "letters": "e8bd62", "metal": "5b6a63", "foliage": "4f7a52"},
	"blanchisserie": {"plaster": "f1eee6", "siding": "b9d0d6", "door": "3b7d8c", "shutter": "3b7d8c", "coat": "8fc0cc", "fabric_a": "bcdbe2", "fabric_b": "f8f7f2", "letters": "3b7d8c"},
	"sherpa": {"siding": "a87b4b", "stone": "b3a797", "fabric_a": "a3222b", "fabric_b": "f3ede0", "door": "6b7f3e", "letters": "e9a53a", "ground": "a9a39a", "beam": "6d4d35", "board": "7d1f26", "trousers": "4f7d3c"},
	"palais": {"plaster": "f1e6d2", "stone": "b6ab9a", "fabric_a": "a01f2b", "coat": "28435f", "letters": "dba945", "beam": "8a6038", "chrome": "e2b45a", "roof": "5f6a72"},
	"belvedere": {"stone": "c0b5a4", "siding": "b48655", "beam": "74553a", "chrome": "c98a55", "coat": "24516b", "door": "5b3f2b", "board": "24333f", "metal": "6b5a4a"},
	"palace": {"plaster": "f6e3bd", "ground": "f3ead8", "stone": "bdb1a0", "frame": "fbf6ec", "roof": "5b646b", "chrome": "dcae55", "door": "3e2430", "fabric_a": "8f1f2c", "letters": "e6bb62", "beam": "d9cdb6", "metal": "4f5a55", "rail": "cdbfa6"},
	"lavoir": {"ground": "a98f74", "siding": "9c7448", "beam": "6b4c33", "roof": "7a7672", "stone": "aca294", "door": "8c2a26", "coat": "31506b", "chrome": "8a8f93"},
	"verger": {"siding": "a87d4e", "door": "3f6a5a", "coat": "4f86a8", "letters": "e0a93c", "fabric_a": "b9402f", "fabric_b": "f1e8d6", "trousers": "5f8f5a", "rail": "b88d5c"},
	"jeux": {"rail": "c0925c", "fabric_a": "bf3a30", "letters": "e6b23c", "trousers": "3b7a6b", "coat": "2f6596", "siding": "b78a58", "chrome": "c9d0d4"},
	"auguste": {"ground": "a98f74", "stone": "a69d90", "chrome": "8d6238", "fabric_a": "7f1d28", "coat": "24425f"},
	"marche": {"ground": "a98f74", "siding": "96683f", "rail": "b98a56", "fabric_a": "a3222b", "fabric_b": "f5eddd", "coat": "2b5a4b", "letters": "e6ae45"},
	"salon": {"rail": "b58a5c", "siding": "8f6540", "beam": "5f432e", "fabric_a": "8b2430", "fabric_b": "f3ead9", "ground": "a98f74", "letters": "d9a441"},
	"glace": {"rail": "a87b4c", "siding": "9a6e45", "beam": "63462f", "door": "8c2a26", "letters": "e6b455", "ice": "bcd9e8"},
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
	"scierie": [Vector3(10.4, -9.0, 0.6), Vector3(-10.4, -8.6, 0.55)],
	"menuiserie": [Vector3(-8.4, -6.8, 0.6), Vector3(-8.6, -3.6, 0.42)],
	"btp": [Vector3(-10.2, -8.4, 0.5)],
	"hydro": [Vector3(-9.6, -8.0, 0.66), Vector3(9.8, -8.4, 0.7), Vector3(3.0, -8.6, 0.5)],
	"fromagerie": [Vector3(-8.6, -6.4, 0.6), Vector3(8.6, -6.8, 0.66)],
	"brasserie": [Vector3(-10.0, -7.6, 0.55), Vector3(10.0, 0.4, 0.4)],
	"cars": [Vector3(-10.6, -8.6, 0.5)],
	"casino": [Vector3(-10.3, -8.6, 0.6), Vector3(10.2, -8.4, 0.62), Vector3(-8.6, 3.3, 0.24), Vector3(-6.9, 3.5, 0.20), Vector3(3.2, 3.4, 0.20), Vector3(9.8, 3.0, 0.30)],
	"blanchisserie": [Vector3(-8.4, -6.4, 0.5)],
	"sherpa": [Vector3(-10.2, -9.0, 0.55), Vector3(10.4, 8.4, 0.32)],
	"palais": [Vector3(-10.4, -9.2, 0.7), Vector3(10.4, -9.2, 0.66), Vector3(-10.4, 9.0, 0.34), Vector3(10.4, 9.0, 0.34)],
	"belvedere": [Vector3(-8.4, -8.0, 0.85), Vector3(8.2, -8.2, 0.95), Vector3(-8.8, -3.4, 0.6), Vector3(8.8, -2.6, 0.5)],
	"lavoir": [Vector3(-8.6, -8.4, 0.72), Vector3(8.8, -8.6, 0.6), Vector3(8.6, -2.4, 0.44)],
	"verger": [Vector3(-9.0, -9.2, 0.5)],
	"jeux": [Vector3(-9.0, -9.0, 0.66), Vector3(0.8, -9.2, 0.54), Vector3(-9.2, 8.6, 0.42)],
	"auguste": [Vector3(-8.8, -8.8, 0.8), Vector3(8.8, -8.8, 0.74), Vector3(-9.0, 2.6, 0.40), Vector3(9.0, 2.6, 0.40)],
	"marche": [Vector3(0.0, 0.0, 0.84)],
	"salon": [Vector3(-9.6, -9.4, 0.62), Vector3(9.6, -9.4, 0.7), Vector3(9.6, 8.8, 0.36)],
	"glace": [Vector3(-9.4, -8.8, 0.66), Vector3(9.2, -9.0, 0.72), Vector3(9.6, 3.4, 0.42)],
	"palace": [Vector3(-10.8, -9.0, 0.7), Vector3(10.8, -9.0, 0.7), Vector3(-7.6, 9.0, 0.24), Vector3(7.6, 9.0, 0.24)],
}
const CARS: Dictionary = {
	"poste": [["fourgon", 5.6, 2.2, 0.0, -1]],
	"medical": [["fourgon", -4.4, 5.2, 180.0, -1], ["citadine", -6.8, 5.5, 180.0, 13]],
	"gare": [["bus", -4.4, 2.35, 90.0, 13]],
	"menuiserie": [["fourgon", -3.2, 5.8, 0.0, 14]],
	"btp": [["fourgon", 3.6, 3.2, 90.0, 19]],
	"cars": [["bus", -7.0, 5.4, 0.0, 15], ["bus", -2.6, 5.4, 0.0, 12]],
	"brasserie": [["fourgon", 4.4, 5.0, 0.0, 18]],
	"fromagerie": [["fourgon", 7.6, 0.6, 0.0, 14]],
	"blanchisserie": [["fourgon", 1.8, 5.0, 0.0, 14]],
	"sherpa": [["fourgon", 9.4, -0.8, 180.0, -1], ["citadine", -8.65, 7.3, 0.0, 13], ["break", -3.25, 7.3, 180.0, 17], ["suv", -0.55, 7.3, 0.0, 15]],
	"palace": [["break", -5.6, 5.9, 90.0, 16], ["suv", 5.8, 5.9, 90.0, 16]],
}

static func has(id: String) -> bool:
	return IDS.has(id)


static func model(id: String) -> String:
	return "pub_" + id


static func row(id: String) -> int:
	var i: int = IDS.find(id)
	return FIRST_ROW + i if i < BASE_COUNT else MORE_ROW + i - BASE_COUNT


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
