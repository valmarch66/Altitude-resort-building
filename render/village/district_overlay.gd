class_name DistrictOverlay
extends Node3D
## Calque des quartiers de la ville (étape 12, CityDistricts) : un aplat teinté par îlot bâti, le nom de
## chaque quartier, et les indications de la ville sur la carte (bruit près des logements, besoins non
## couverts). Affiché en mode construction (avec le calque des zones) ou depuis le panneau Ville.
## Un seul maillage transparent (1 appel de dessin) ; reconstruit seulement quand la ville change.
## Rendu seul : lit ResortSim.city_info(), n'écrit rien.

const FILL_ALPHA: float = 0.62
const INSET: float = 2.0
const MAX_HINTS: int = 6

var sim: ResortSim
var zones: Node3D = null          ## calque des zones du mode construction : on s'affiche avec lui
var force_on: bool = false        ## panneau Ville : « Voir sur la carte »
var _hf: Heightfield
var _mi: MeshInstance3D
var _labels: Node3D
var _key: String = "?"
var _check: float = 0.0


func setup(p_sim: ResortSim) -> void:
	sim = p_sim
	_hf = sim.ski_area.heightfield
	_mi = MeshInstance3D.new()
	_mi.name = "DistrictCells"
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	mat.render_priority = 2
	_mi.material_override = mat
	add_child(_mi)
	_labels = Node3D.new()
	_labels.name = "DistrictLabels"
	add_child(_labels)
	visible = false


func _process(delta: float) -> void:
	if sim == null:
		return
	var on: bool = force_on or (zones != null and zones.visible)
	visible = on
	if not on:
		return
	_check -= delta
	if _check > 0.0:
		return
	_check = 1.0
	var ci: Dictionary = sim.city_info()
	var cells: Array = ci.get("cells", [])
	var parts: PackedStringArray = PackedStringArray([str(force_on)])
	for c: Variant in cells:
		var cd: Dictionary = c
		parts.append("%s%s%s" % [cd["key"], cd["district"], cd["conflict"]])
	for u: Variant in ci.get("unmet", []):
		parts.append(str((u as Dictionary)["need"]))
	var key: String = ",".join(parts)
	if key != _key:
		_key = key
		_rebuild(ci)


func _rebuild(ci: Dictionary) -> void:
	for c: Node in _labels.get_children():
		c.queue_free()
	var cells: Array = ci.get("cells", [])
	if cells.is_empty():
		_mi.mesh = null
		return
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centers: Dictionary = {}   ## quartier -> [somme, n]
	for c: Variant in cells:
		var cd: Dictionary = c
		var r: Rect2 = (cd["rect"] as Rect2).grow(-INSET)
		var d: String = cd["district"]
		var col: Color = CityDistricts.color_of(d)
		_tile(st, r, Color(col.r, col.g, col.b, FILL_ALPHA))
		var acc: Array = centers.get(d, [Vector2.ZERO, 0])
		centers[d] = [(acc[0] as Vector2) + r.get_center(), int(acc[1]) + 1]
	_mi.mesh = st.commit()
	for d2: Variant in centers:
		var acc2: Array = centers[d2]
		var p: Vector2 = (acc2[0] as Vector2) / float(acc2[1])
		_label(CityDistricts.district_name(str(d2)), p, CityDistricts.color_of(str(d2)), 64, 9.0)
	var n: int = 0
	for h: Variant in ci.get("hints", []):
		if n >= MAX_HINTS:
			break
		var hd: Dictionary = h
		_label("⚠ " + str(hd["text"]), hd["xz"] as Vector2, Color(0.95, 0.45, 0.35), 44, 13.0)
		n += 1
	var unmet: Array = ci.get("unmet", [])
	if force_on and not unmet.is_empty():
		var names: PackedStringArray = PackedStringArray()
		for u: Variant in unmet:
			names.append(str((u as Dictionary)["name"]).to_lower())
		var v: Vector3 = sim.village_point()
		_label("Il manque : " + ", ".join(names), Vector2(v.x, v.z), Color(1.0, 0.86, 0.6), 52, 22.0)


func _label(text: String, xz: Vector2, col: Color, fs: int, lift: float) -> void:
	var lb: Label3D = Label3D.new()
	lb.text = text
	lb.font_size = fs
	lb.pixel_size = 0.00048
	lb.fixed_size = true
	lb.outline_size = 16
	lb.outline_modulate = Color(0.1, 0.1, 0.12, 0.6)
	lb.modulate = Color(1, 1, 1).lerp(col, 0.35)
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.position = Vector3(xz.x, _hf.height_at(xz.x, xz.y) + lift, xz.y)
	_labels.add_child(lb)


func _tile(st: SurfaceTool, r: Rect2, col: Color) -> void:
	var y: float = 0.6
	var a: Vector2 = r.position
	var b: Vector2 = r.end
	var pts: Array[Vector3] = [
		Vector3(a.x, _hf.height_at(a.x, a.y) + y, a.y), Vector3(b.x, _hf.height_at(b.x, a.y) + y, a.y),
		Vector3(b.x, _hf.height_at(b.x, b.y) + y, b.y), Vector3(a.x, _hf.height_at(a.x, b.y) + y, b.y)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.add_vertex(pts[i])
