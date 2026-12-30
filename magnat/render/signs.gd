class_name Signs
extends MeshInstance3D
## Les noms sur les façades : commerces, hôtels, services publics, entreprises et monuments. Panneaux et lettres de tout le village
## forment un seul maillage (un appel de dessin), refait seulement quand un nom change. Lit la simulation, ne l'écrit jamais.

## Fond et lettres : bordeaux, vert sapin, bleu nuit, bois brun, prune, anthracite, puis local vide.
const BOARDS: Array[Array] = [["6e1f24", "f6e6c4"], ["1f4a38", "f4e7c8"], ["1d3450", "f2e6c9"], ["5a3a22", "f7e3b4"], ["74384e", "f8e9dc"], ["2b2f33", "e9c77c"], ["e8dcc2", "a3341f"]]
const RIM: Color = Color("c9a052")
## Équipements : nom, centre du panneau (x, y, z), largeur au plus, hauteur, couleurs (indice de BOARDS), panneau déjà dans le modèle.
const CIVIC: Dictionary = {
	"mairie": ["Mairie", 0.00, 7.32, 4.22, 3.9, 1.05, 2, false],
	"ecole": ["École", 4.90, 3.22, 5.64, 3.9, 1.0, 1, false],
	"poste": ["Poste", -0.50, 3.22, 3.29, 9.6, 0.98, 2, false],
	"medical": ["Centre médical", -0.90, 3.24, 5.95, 5.0, 0.86, 1, false],
	"pompiers": ["Sapeurs-pompiers", -1.60, 4.20, 2.48, 9.4, 1.0, 0, false],
	"dechets": ["Déchetterie", -1.10, 1.86, 7.59, 4.2, 0.86, 1, false],
	"gare": ["Gare routière", -2.20, 3.52, -1.64, 8.2, 0.98, 2, false],
	"tourisme": ["Office de tourisme", 0.00, 2.80, 3.33, 7.6, 0.86, 2, false],
	"fetes": ["Salle des fêtes", -0.60, 4.84, 5.54, 8.0, 1.05, 0, false],
	"scierie": ["Scierie %s", -2.40, 3.86, 1.09, 7.6, 1.05, 3, false],
	"menuiserie": ["Menuiserie %s", -0.60, 3.34, 3.19, 8.0, 1.0, 3, false],
	"btp": ["%s Bâtiment et travaux", -2.60, 4.26, 0.38, 11.0, 1.0, 5, false],
	"hydro": ["Centrale des Cimes", -1.60, 5.26, 2.45, 9.0, 1.0, 2, false],
	"fromagerie": ["Fromagerie %s", 0.00, 4.12, 4.16, 9.0, 1.1, 0, false],
	"brasserie": ["Brasserie %s", 1.00, 5.62, 1.49, 9.0, 1.2, 1, false],
	"cars": ["Autocars %s", -2.20, 5.64, 0.16, 10.0, 1.1, 2, false],
	"blanchisserie": ["Blanchisserie %s", -3.00, 3.64, 2.29, 8.6, 1.0, 2, false],
	"casino": ["Casino", -2.00, 8.02, 3.19, 5.0, 1.0, 0, false],
	"sherpa": ["", -1.0, 4.18, 3.62, 8.2, 1.62, 0, true],
	"palais": ["Palais des festivals", 0.0, 3.42, 4.62, 9.4, 1.05, 0, false],
	"belvedere": ["Belvédère", 0.0, 3.72, 6.37, 5.0, 1.15, 5, true],
	"palace": ["Grand Palace", 0.0, 16.70, 2.84, 8.8, 1.25, 0, true],
}

var _sig: String = ""
var _v: PackedVector3Array = PackedVector3Array()
var _n: PackedVector3Array = PackedVector3Array()
var _c: PackedColorArray = PackedColorArray()
static var _glyphs: Dictionary = {}     ## texte -> [sommets, largeur, hauteur], gardé d'une fois sur l'autre
static var _font: Font


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh: Shader = Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled, specular_disabled;
global uniform float near_night;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
	EMISSION = COLOR.rgb * COLOR.a * (0.42 + 0.75 * near_night);
}
"""
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = sh
	material_override = m


## places : [repère de la façade, nom, largeur au plus, hauteur, couleurs, sans panneau]
func show_all(places: Array[Array]) -> void:
	var s: String = ""
	for e: Array in places:
		s += "%s|%s|%d;" % [str((e[0] as Transform3D).origin.snapped(Vector3.ONE * 0.05)), String(e[1]), int(e[4])]
	if s == _sig:
		return
	_sig = s
	_v.clear()
	_n.clear()
	_c.clear()
	for e2: Array in places:
		_one(e2[0] as Transform3D, String(e2[1]), float(e2[2]), float(e2[3]), int(e2[4]), bool(e2[5]))
	if _v.is_empty():
		mesh = null
		return
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	var am: ArrayMesh = ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh = am


func _one(xf: Transform3D, text: String, wide: float, high: float, look: int, bare: bool) -> void:
	var g: Array = _text(text)
	if (g[0] as PackedVector3Array).is_empty():
		return
	var w: float = float(g[1])
	var k: float = minf(high * 0.52, (wide - high * 0.7) / maxf(w, 0.01))      # hauteur des capitales, en mètres
	var bw: float = w * k + high * 0.7
	var bg: Color = Color(String(BOARDS[look][0]))
	var fg: Color = Color(String(BOARDS[look][1]))
	if not bare:
		_box(xf, Vector3(bw * 0.5 + 0.09, high * 0.5 + 0.09, 0.05), Vector3(0.0, 0.0, -0.02), Color(RIM, 0.0))
		_box(xf, Vector3(bw * 0.5, high * 0.5, 0.05), Vector3(0.0, 0.0, 0.02), Color(bg, 0.10))
		_box(xf, Vector3(bw * 0.5 + 0.11, 0.07, 0.13), Vector3(0.0, high * 0.5 + 0.14, 0.02), Color(0.93, 0.95, 1.0, 0.0))
	var nrm: Vector3 = xf.basis.z.normalized()
	for p: Vector3 in (g[0] as PackedVector3Array):
		_v.append(xf * Vector3((p.x - w * 0.5) * k, (p.y - 0.5) * k, 0.085))
		_n.append(nrm)
		_c.append(Color(fg, 1.0))


func _box(xf: Transform3D, h: Vector3, at: Vector3, col: Color) -> void:
	for f: Array in [[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.UP, Vector3.RIGHT, Vector3.FORWARD], [Vector3.RIGHT, Vector3.FORWARD, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP]]:
		var o: Vector3 = at + (f[0] as Vector3) * h
		var a: Vector3 = (f[1] as Vector3) * h
		var b: Vector3 = (f[2] as Vector3) * h
		var n: Vector3 = (xf.basis * (f[0] as Vector3)).normalized()
		for q: Vector3 in [o - a - b, o + a + b, o + a - b, o - a - b, o - a + b, o + a + b]:
			_v.append(xf * q)
			_n.append(n)
			_c.append(col)


## Lettres à plat, hauteur de capitale 1, posées sur y = 0 : [sommets, largeur].
static func _text(text: String) -> Array:
	if _glyphs.has(text):
		return _glyphs[text] as Array
	if _font == null:
		_font = load("res://ui/theme/fonts/Caladea-Bold.ttf") as Font
	var tm: TextMesh = TextMesh.new()
	tm.font = _font
	tm.font_size = 32
	tm.pixel_size = 0.1
	tm.depth = 0.0
	tm.curve_step = 1.6
	tm.text = text.to_upper()
	var out: PackedVector3Array = PackedVector3Array()
	var arr: Array = tm.get_mesh_arrays()
	var lo: Vector3 = Vector3(INF, INF, INF)
	var hi: Vector3 = -lo
	if arr.size() > 0 and arr[Mesh.ARRAY_VERTEX] != null:
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var cnt: int = ix.size() if not ix.is_empty() else v.size()
		for i: int in cnt:
			var j: int = ix[i] if not ix.is_empty() else i
			if nr[j].z > 0.5:
				out.append(v[j])
				lo = lo.min(v[j])
				hi = hi.max(v[j])
	if out.is_empty():
		_glyphs[text] = [out, 0.0]
		return _glyphs[text] as Array
	# Hauteur d'une capitale, sans compter accents ni cédilles : 0,63 fois le corps dans cette police.
	var cap: float = 32.0 * 0.1 * 0.63
	var base: float = 0.0
	var probe: TextMesh = tm.duplicate() as TextMesh
	probe.text = "H"
	var pb: AABB = probe.get_aabb()
	if pb.size.y > 0.0:
		cap = pb.size.y
		base = pb.position.y
	for i2: int in out.size():
		out[i2] = Vector3((out[i2].x - lo.x) / cap, (out[i2].y - base) / cap, 0.0)
	_glyphs[text] = [out, (hi.x - lo.x) / cap]
	return _glyphs[text] as Array


## Panneaux d'un équipement posé en `xf`.
static func civic(id: String, xf: Transform3D, out: Array[Array]) -> void:
	if not CIVIC.has(id):
		return
	var e: Array = CIVIC[id]
	var t: String = String(e[0])
	if id == "sherpa":
		t = Firms.MARKET
	elif t.contains("%s"):
		t = t % String(Firms.item(id)["founder"])
	out.append([xf * Transform3D(Basis.IDENTITY, Vector3(float(e[1]), float(e[2]), float(e[3]))), t, float(e[4]), float(e[5]), int(e[6]), bool(e[7])])


## Panneaux d'un bâtiment du kit : un par commerce, côte à côte ; le nom de l'hôtel sous son balcon.
static func building(g: Game, b: Building, base: Transform3D, model: String, sc: Vector3, out: Array[Array]) -> void:
	var dims: Array = VillageLook.dims(model)
	var w: float = float(dims[0]) * sc.x
	var z: float = float(dims[1]) * sc.z * 0.5
	if b.kind == "hotel":
		out.append([base * Transform3D(Basis.IDENTITY, Vector3(0.0, 6.42 * sc.y, z + 0.30)), b.name, minf(w - 3.0, 11.5), 1.15, 5, false])
		return
	var names: Array[Array] = []
	for id: int in b.lots:
		if ShopNames.has_shop(g.lots[id]):
			names.append(ShopNames.of(g.lots[id]))
	if names.is_empty():
		return
	var n: int = mini(3, names.size())
	var one: bool = int(dims[2]) == 1
	for i: int in n:
		var x: float = (float(i) - float(n - 1) * 0.5) * w / float(n)
		# De plain-pied : au bord du toit. En immeuble : sur le garde-corps du premier balcon.
		var at: Vector3 = Vector3(x, (4.02 if one else 4.42) * sc.y, z + (1.32 if one else 1.36))
		out.append([base * Transform3D(Basis.IDENTITY, at), String(names[i][0]), w / float(n) - 0.8, 0.98, int(names[i][1]), false])
