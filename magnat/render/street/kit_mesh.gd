class_name KitMesh
extends RefCounted
## Lecture des modèles du kit alpin (assets/street/*.pkm, écrits par tools/blender/kit.py) et peinture par palette :
## chaque triangle porte un « emplacement » (mur, poutre, volet...) auquel la palette donne une matière et une teinte.
## Résultat : un seul maillage et une seule matière par bâtiment, donc un seul appel de dessin.
## Sommets : COLOR = teinte (sRGB) + occlusion ; UV = mètres ; UV2 = (couche de matière, genre + donnée libre).

const DIR: String = "res://assets/street/"
const SLOTS: Array[String] = ["plaster", "siding", "beam", "stone", "roof", "snow", "frame", "shutter", "glass", "metal", "rail", "fabric_a",
	"fabric_b", "lamp", "door", "pave", "foliage", "bark", "paint", "tyre", "carglass", "headlight", "taillight",
	"letters", "board", "skin", "coat", "trousers", "ground", "ice", "chrome", "shopglass"]
## Couches de la planche de matières (tools/blender/make_textures.py).
const L_PLASTER: int = 0
const L_SIDING: int = 1
const L_BEAM: int = 2
const L_STONE: int = 3
const L_SHINGLE: int = 4
const L_SLATE: int = 5
const L_SNOW: int = 6
const L_ASPHALT: int = 7
const L_COBBLE: int = 8
const L_BOARDS: int = 9
const L_PLAIN: int = 10
## Genres lus par le shader.
const K_STD: int = 0
const K_SNOW: int = 1
const K_GLASS: int = 2
const K_LAMP: int = 3
const K_PAINT: int = 4
const K_FOLIAGE: int = 5
const K_SHOP: int = 6
const K_HEAD: int = 7
const K_TAIL: int = 8
const K_CARGLASS: int = 9
const K_ICE: int = 10
const K_METAL: int = 11

## Palette par défaut : emplacement -> [couche, genre, teinte].
const BASE: Dictionary = {
	"plaster": [L_PLASTER, K_STD, Color("ece2cf")], "siding": [L_SIDING, K_STD, Color("8a5a36")], "beam": [L_BEAM, K_STD, Color("6b4429")],
	"stone": [L_STONE, K_STD, Color("a59c90")], "roof": [L_SHINGLE, K_STD, Color("7d6a58")], "snow": [L_SNOW, K_SNOW, Color("f3f0ea")],
	"frame": [L_PLAIN, K_STD, Color("efe6d6")], "shutter": [L_BOARDS, K_STD, Color("8e2a26")], "glass": [L_PLAIN, K_GLASS, Color("ffffff")],
	"metal": [L_PLAIN, K_METAL, Color("2b2a2c")], "rail": [L_BOARDS, K_STD, Color("9a6238")], "fabric_a": [L_PLAIN, K_STD, Color("9b2b2a")],
	"fabric_b": [L_PLAIN, K_STD, Color("efe5d2")], "lamp": [L_PLAIN, K_LAMP, Color("ffd9a0")], "door": [L_BOARDS, K_STD, Color("5d3a24")],
	"pave": [L_COBBLE, K_STD, Color("8c857d")], "foliage": [L_PLAIN, K_FOLIAGE, Color("41583c")], "bark": [L_BEAM, K_STD, Color("7a5a42")],
	"paint": [L_PLAIN, K_PAINT, Color("8d1f22")], "tyre": [L_PLAIN, K_STD, Color("1d1d20")], "carglass": [L_PLAIN, K_CARGLASS, Color("1a2028")],
	"headlight": [L_PLAIN, K_HEAD, Color("eef2f5")], "taillight": [L_PLAIN, K_TAIL, Color("a01418")], "letters": [L_PLAIN, K_LAMP, Color("e0a850")],
	"board": [L_BOARDS, K_STD, Color("3c2a20")], "skin": [L_PLAIN, K_STD, Color("d9a583")], "coat": [L_PLAIN, K_STD, Color("35506e")],
	"trousers": [L_PLAIN, K_STD, Color("2c2f38")], "ground": [L_PLASTER, K_STD, Color("b8b0a4")], "ice": [L_PLAIN, K_ICE, Color("cfe4f2")],
	"chrome": [L_PLAIN, K_METAL, Color("b9bcc0")], "shopglass": [L_PLAIN, K_SHOP, Color("ffffff")],
}

static var _raw: Dictionary = {}


## Données brutes du modèle : p, n, u (tableaux), s, a, x (octets), i (indices).
static func raw(id: String) -> Dictionary:
	if _raw.has(id):
		return _raw[id] as Dictionary
	var f: FileAccess = FileAccess.open(DIR + id + ".pkm", FileAccess.READ)
	var magic: String = f.get_buffer(4).get_string_from_ascii() if f != null else ""
	if magic == "PKM2":
		_raw[id] = _raw2(f)
		return _raw[id] as Dictionary
	if magic != "PKM1":
		push_error("Modèle illisible : " + id)
		return {}
	var nv: int = f.get_32()
	var ni: int = f.get_32()
	var size: int = f.get_32()
	var b: PackedByteArray = f.get_buffer(f.get_length() - f.get_position()).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	var p: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var u: PackedVector2Array = PackedVector2Array()
	p.resize(nv)
	n.resize(nv)
	u.resize(nv)
	var on: int = nv * 6
	var ou: int = nv * 9
	for k: int in nv:
		p[k] = Vector3(b.decode_s16(k * 6), b.decode_s16(k * 6 + 2), b.decode_s16(k * 6 + 4)) / 256.0
		n[k] = Vector3(b.decode_s8(on + k * 3), b.decode_s8(on + k * 3 + 1), b.decode_s8(on + k * 3 + 2)).normalized()
		u[k] = Vector2(b.decode_s16(ou + k * 4), b.decode_s16(ou + k * 4 + 2)) / 256.0
	var o: int = nv * 13
	var d: Dictionary = {"p": p, "n": n, "u": u, "s": b.slice(o, o + nv), "a": b.slice(o + nv, o + nv * 2),
		"x": b.slice(o + nv * 2, o + nv * 3), "i": b.slice(o + nv * 3, o + nv * 3 + ni * 4).to_int32_array()}
	_raw[id] = d
	return d


## Format « PKM2 » (tools/pack_models.gd) pour les gros modèles : tout est déjà en nombres flottants, donc lu d'un bloc.
## Un hôtel de 88 000 sommets s'ouvre ainsi sans arrêter l'image, là où la boucle ci-dessus prenait 50 ms.
static func _raw2(f: FileAccess) -> Dictionary:
	var nv: int = f.get_32()
	var ni: int = f.get_32()
	var size: int = f.get_32()
	var b: PackedByteArray = f.get_buffer(f.get_length() - f.get_position()).decompress(size, FileAccess.COMPRESSION_ZSTD)
	var d: Dictionary = {}
	var o: int = 0
	for e: Array in [["p", 12], ["n", 12], ["u", 8], ["u2", 8], ["c", 16], ["s", 1], ["a", 1], ["x", 1], ["i", 4]]:
		var n: int = (ni if String(e[0]) == "i" else nv) * int(e[1])
		var part: PackedByteArray = b.slice(o, o + n)
		o += n
		match String(e[0]):
			"p", "n": d[e[0]] = part.to_vector3_array()
			"u", "u2": d[e[0]] = part.to_vector2_array()
			"c": d["c"] = part.to_color_array()
			"i": d["i"] = part.to_int32_array()
			_: d[e[0]] = part
	return d


## Maillage peint. `palette` remplace une partie de la palette par défaut ; `scale` agrandit (montagnes).
static func build(id: String, palette: Dictionary = {}, scale: float = 1.0) -> ArrayMesh:
	var d: Dictionary = raw(id)
	if d.is_empty():
		return ArrayMesh.new()
	var tint: Array[Color] = []
	var mat: Array[Vector2] = []
	for sl: String in SLOTS:
		var e: Array = palette.get(sl, BASE[sl]) as Array
		tint.append(e[2] as Color)
		mat.append(Vector2(float(e[0]), float(e[1])))
	var s: PackedByteArray = d["s"]
	var ao: PackedByteArray = d["a"]
	var x: PackedByteArray = d["x"]
	var nv: int = s.size()
	var col: PackedColorArray = PackedColorArray()
	var uv2: PackedVector2Array = PackedVector2Array()
	col.resize(nv)
	uv2.resize(nv)
	for k: int in nv:
		var c: Color = tint[s[k]]
		c.a = float(ao[k]) / 255.0
		col[k] = c
		uv2[k] = mat[s[k]] + Vector2(0.0, float(x[k]) / 260.0)
	var p: PackedVector3Array = d["p"]
	if scale != 1.0:
		p = p.duplicate()
		for k2: int in nv:
			p[k2] *= scale
	return _mesh(p, d["n"], d["u"], uv2, col, d["i"])


## Maillage à peindre dans le shader : COLOR.r porte l'emplacement, la teinte vient de la planche de KitLook.
static func build_slots(id: String) -> ArrayMesh:
	var d: Dictionary = raw(id)
	if d.is_empty():
		return ArrayMesh.new()
	if d.has("c"):
		return _mesh(d["p"], d["n"], d["u"], d["u2"], d["c"], d["i"])
	var s: PackedByteArray = d["s"]
	var ao: PackedByteArray = d["a"]
	var x: PackedByteArray = d["x"]
	var col: PackedColorArray = PackedColorArray()
	var uv2: PackedVector2Array = PackedVector2Array()
	col.resize(s.size())
	uv2.resize(s.size())
	for k: int in s.size():
		var e: Array = BASE[SLOTS[s[k]]] as Array
		col[k] = Color(float(s[k]) / 255.0, 0.0, 0.0, float(ao[k]) / 255.0)
		uv2[k] = Vector2(float(e[0]), float(e[1]) + float(x[k]) / 260.0)
	return _mesh(d["p"], d["n"], d["u"], uv2, col, d["i"])


static func _mesh(p: PackedVector3Array, n: PackedVector3Array, u: PackedVector2Array, u2: PackedVector2Array, c: PackedColorArray,
		i: PackedInt32Array) -> ArrayMesh:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = u
	a[Mesh.ARRAY_TEX_UV2] = u2
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = i
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## Découpe un sol en tronçons le long de z (8 lampes au plus éclairent un même maillage dans ce moteur de rendu).
static func split_z(src: ArrayMesh, step: float) -> Array[ArrayMesh]:
	var a: Array = src.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var bins: Dictionary = {}
	for t: int in range(0, idx.size(), 3):
		var k: int = floori((p[idx[t]].z + p[idx[t + 1]].z + p[idx[t + 2]].z) / (3.0 * step))
		if not bins.has(k):
			bins[k] = PackedInt32Array()
		var b: PackedInt32Array = bins[k]
		b.append_array([idx[t], idx[t + 1], idx[t + 2]])
		bins[k] = b
	var out: Array[ArrayMesh] = []
	for k2: Variant in bins:
		var map: Dictionary = {}
		var np: PackedVector3Array = PackedVector3Array()
		var nn: PackedVector3Array = PackedVector3Array()
		var nu: PackedVector2Array = PackedVector2Array()
		var nu2: PackedVector2Array = PackedVector2Array()
		var nc: PackedColorArray = PackedColorArray()
		var ni: PackedInt32Array = PackedInt32Array()
		for v: int in (bins[k2] as PackedInt32Array):
			if not map.has(v):
				map[v] = np.size()
				np.append(p[v])
				nn.append((a[Mesh.ARRAY_NORMAL] as PackedVector3Array)[v])
				nu.append((a[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[v])
				nu2.append((a[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[v])
				nc.append((a[Mesh.ARRAY_COLOR] as PackedColorArray)[v])
			ni.append(int(map[v]))
		out.append(_mesh(np, nn, nu, nu2, nc, ni))
	return out


## Libère les données brutes d'un gros modèle une fois son maillage créé (plusieurs mégaoctets chacun).
static func forget(id: String) -> void:
	if _raw.has(id) and (_raw[id] as Dictionary).has("c"):
		_raw.erase(id)
