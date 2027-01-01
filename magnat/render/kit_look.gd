class_name KitLook
extends RefCounted
## Passage de la simulation au kit alpin : quel modèle et quelle façade pour quel bâtiment, matières partagées.

## Modèle -> largeur et profondeur des murs, étages, sorties de cheminée (tools/blender/batiments.py).
const MODELS: Dictionary = {
	"chalet": [9.6, 11.0, 2, [Vector3(1.9, 10.5, -1.5)]],
	"chalet_luxe": [13.2, 13.5, 2, [Vector3(2.6, 11.5, -1.8), Vector3(-3.3, 11.3, -2.7)]],
	"ferme": [13.0, 14.5, 2, [Vector3(2.6, 9.9, -2.0)]],
	"boutique": [14.6, 10.6, 1, [Vector3(-4.4, 8.7, -1.3), Vector3(4.1, 8.7, -1.3)]],
	"immeuble3": [17.6, 11.8, 3, [Vector3(-5.3, 14.6, -1.3), Vector3(4.9, 14.6, -1.3)]],
	"immeuble": [15.5, 11.5, 4, [Vector3(-4.6, 17.3, -1.3), Vector3(4.3, 17.3, -1.3)]],
	"residence": [20.6, 13.6, 4, [Vector3(-6.2, 17.4, -1.3), Vector3(5.8, 17.4, -1.3)]],
	"hotel": [20.6, 14.4, 4, [Vector3(-6.2, 17.6, -1.3), Vector3(5.8, 17.6, -1.3)]],
}
const PAVILION_W: float = 8.6      ## largeur du corps central des grands programmes
const PISTE_ROW: int = 77          ## jalons de piste : vert, bleu, rouge, noir, orange fluo
const PISTE_PAINTS: Array[String] = ["1c8a48", "1c5cc0", "c42226", "14151b", "ff6a10"]
const ROWS: int = 89               ## façades, peintures, tenues, équipements publics (CivicLook), villages (VillageLook), jalons, espaces de charme
const PAINT_ROW: int = 12
const PAINTS: Array[String] = ["a31a1e", "1f3d5c", "e2e1dc", "8f959b", "15161a", "5c6166", "2f4a3c", "c2c6cb", "ecebe7"]

## Tenues de ski : veste, pantalon, casque (une ligne de palette chacune).
const OUTFIT_ROW: int = 21
const OUTFITS: Array[Array] = [["b3262a", "23252c", "e9e6df"], ["1f4e8c", "2b2f3a", "d8a02a"], ["e2a32b", "1d1f26", "1d1f26"], ["1f6b52", "c9c4b8", "2a2c33"],
	["e8e6e1", "394456", "b3262a"], ["5a3a72", "1f2128", "e9e6df"], ["1a93ab", "2a2c33", "f0eee8"], ["26282e", "5b2f2c", "c8552a"], ["d9668a", "e6e3dc", "3a3d48"],
	["d2571f", "28303f", "28303f"], ["6f8f3a", "3b3632", "e2a32b"]]

static var _tex: ImageTexture
static var _arr_a: TextureLayered
static var _arr_n: TextureLayered


static func albedo() -> TextureLayered:
	if _arr_a == null:
		_arr_a = load("res://assets/street/mat_albedo.webp") as TextureLayered
	return _arr_a


static func normals() -> TextureLayered:
	if _arr_n == null:
		_arr_n = load("res://assets/street/mat_normal.webp") as TextureLayered
	return _arr_n


## Planche des teintes : une ligne par façade (3 styles × 4) puis une par peinture de voiture ; alpha = couche de matière.
static func palette_texture() -> ImageTexture:
	if _tex != null:
		return _tex
	var img: Image = Image.create(KitMesh.SLOTS.size(), ROWS, false, Image.FORMAT_RGBA8)
	for row: int in ROWS:
		var pal: Dictionary = StreetView.palette(int(row / 4.0), row % 4) if row < PAINT_ROW else {}
		if row >= PAINT_ROW and row - PAINT_ROW < PAINTS.size():
			pal = {"paint": [KitMesh.L_PLAIN, KitMesh.K_PAINT, Color(PAINTS[row - PAINT_ROW])]}
		elif row >= CivicLook.MORE_ROW:
			pal = CivicLook.palette(CivicLook.BASE_COUNT + row - CivicLook.MORE_ROW)
		elif row >= PISTE_ROW:
			pal = {"paint": [KitMesh.L_PLAIN, KitMesh.K_STD, Color(PISTE_PAINTS[row - PISTE_ROW])], "fabric_b": [KitMesh.L_PLAIN, KitMesh.K_STD, Color("c9a66b")]}
		elif row >= VillageLook.FIRST_ROW:
			pal = VillageLook.palette(row - VillageLook.FIRST_ROW)
		elif row >= CivicLook.FIRST_ROW:
			pal = CivicLook.palette(row - CivicLook.FIRST_ROW)
		elif row >= OUTFIT_ROW:
			var o: Array = OUTFITS[row - OUTFIT_ROW]
			var o2: Array = OUTFITS[(row - OUTFIT_ROW + 4) % OUTFITS.size()]
			pal = {}
			for e2: Array in [["coat", o[0]], ["trousers", o[1]], ["fabric_a", o[2]], ["fabric_b", o2[2]], ["shutter", o2[0]], ["door", o2[1]]]:
				pal[e2[0]] = [KitMesh.L_PLAIN, KitMesh.K_STD, Color(String(e2[1]))]
		for s: int in KitMesh.SLOTS.size():
			var e: Array = pal.get(KitMesh.SLOTS[s], KitMesh.BASE[KitMesh.SLOTS[s]]) as Array
			var c: Color = e[2] as Color
			c.a = float(e[0]) / 32.0
			img.set_pixel(s, row, c)
	_tex = ImageTexture.create_from_image(img)
	return _tex


## Matière du kit pour des objets instanciés (palette lue dans la planche).
static func instanced_material() -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load("res://render/street/alpine.gdshader") as Shader
	m.set_shader_parameter("mat_a", albedo())
	m.set_shader_parameter("mat_n", normals())
	m.set_shader_parameter("snow_tex", load("res://assets/street/neige.webp") as Texture2D)
	m.set_shader_parameter("pal", palette_texture())
	m.set_shader_parameter("use_pal", 1.0)
	return m


## Même matière, visible des deux côtés (rameaux des sapins), teintes dans les sommets.
static func tree_material() -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = (load("res://render/street/alpine.gdshader") as Shader).code.replace("render_mode cull_back", "render_mode cull_disabled")
	m.shader = sh
	m.set_shader_parameter("tree", 1.0)
	m.set_shader_parameter("mat_a", albedo())
	m.set_shader_parameter("mat_n", normals())
	m.set_shader_parameter("snow_tex", load("res://assets/street/neige.webp") as Texture2D)
	return m


## Modèle du kit pour ce bâtiment, ou "" s'il garde son maillage d'origine (garages, parkings, chantiers...).
static func model_for(b: Building) -> String:
	return VillageLook.local(_model_for(b))


static func _model_for(b: Building) -> String:
	match b.kind:
		"chalet":
			return "chalet" if b.w < 15.0 or b.floors < 2 or b.style_seed % 3 != 0 else "chalet_luxe"
		"chalet_luxe", "ferme":
			return b.kind
		"hotel":
			return "hotel" if b.floors >= 3 else "immeuble3"
		"immeuble", "residence":
			if b.floors <= 1:
				return "boutique"
			if b.floors <= 3:
				return "immeuble3"
			return "immeuble" if b.w < 18.0 else "residence"
	return ""


## Étirement du modèle vers l'emprise réelle, tenu dans des bornes où les fenêtres gardent de bonnes proportions.
static func scale_for(b: Building, model: String) -> Vector3:
	var m: Array = VillageLook.dims(model)
	if VillageLook.is_house(model):
		var s: float = 0.96 + 0.10 * float(b.style_seed % 7) / 6.0
		if VillageLook.MODELS.has(model) and (b.kind == "ferme" or _model_for(b) == "chalet_luxe"):
			s *= 1.2
		return Vector3(s, s, s)
	var fl: float = float(int(m[2]))
	return Vector3(clampf(b.w / float(m[0]), 0.86, 1.16), clampf((float(b.floors) + 1.2) / (fl + 1.2), 0.85, 1.32), clampf(b.d / float(m[1]), 0.86, 1.16))


## Façade : le standing moyen choisit le style (Tradition, Couleurs, Prestige), le tirage du bâtiment sa variante.
static func row_for(b: Building, standing: float) -> int:
	var st: int = 0 if standing < 2.6 else (1 if standing < 4.0 else 2)
	if b.kind == "ferme":
		st = 0
	if VillageLook.family() != "":
		return VillageLook.row(b.facade + b.style_seed)
	return st * 4 + (b.facade + b.style_seed) % 4


## Pièces du bâtiment : [modèle, repère local]. Un grand programme (deux parcelles) assemble deux ailes et un corps central.
static func parts(b: Building) -> Array[Array]:
	var out: Array[Array] = []
	if not Promo.is_wide(b):
		var model: String = model_for(b)
		if model != "":
			out.append([model, Transform3D(Basis.from_scale(scale_for(b, model)), Vector3.ZERO)])
		return out
	var wing: Building = Building.new()
	wing.kind = b.kind
	wing.floors = b.floors
	wing.w = (Promo.WIDE_W - PAVILION_W) * 0.5
	wing.d = b.d
	for side: int in [-1, 1]:
		var m: String = model_for(wing)
		if side > 0 and m == "hotel":
			m = "residence"                     # une seule tourelle et une seule enseigne
		var s: Vector3 = scale_for(wing, m)
		out.append([m, Transform3D(Basis.from_scale(s), Vector3(float(side) * (PAVILION_W * 0.5 - 0.15 + float(VillageLook.dims(m)[0]) * s.x * 0.5), 0.0, 0.0))])
	out.append(["pub_pavillon", Transform3D(Basis.from_scale(Vector3(1.0, clampf((float(b.floors) + 1.2) / 5.2, 0.62, 1.24), clampf(b.d / 13.6, 0.9, 1.1))), Vector3.ZERO)])
	return out


## Sorties de cheminée dans le repère du bâtiment.
static func smoke_points(pieces: Array[Array]) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for part: Array in pieces:
		var m: String = String(part[0])
		if MODELS.has(m) or VillageLook.MODELS.has(m):
			for c: Vector3 in (VillageLook.dims(m)[3] as Array):
				out.append((part[1] as Transform3D) * c + Vector3(0.0, 0.4, 0.0))
	return out
