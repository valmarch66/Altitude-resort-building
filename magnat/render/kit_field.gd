class_name KitField
extends Node3D
## Objets répétés du kit alpin (bâtiments, voitures) dessinés en MultiMesh à deux niveaux de détail : le modèle complet
## pour les plus proches, le modèle « _l » pour les autres, rien hors du champ. Les ombres viennent toujours du modèle
## léger. Une seule matière ; les teintes viennent d'une ligne de palette choisie par objet (voir KitLook).

class Item:
	var model: String
	var xf: Transform3D
	var data: Color          ## ligne de palette, usure, graine des fenêtres, libre
	var radius: float

var near_dist: float = 150.0
var near_triangles: int = 240000   ## budget de triangles du niveau complet
var far_dist: float = 230.0         ## au-delà : modèle « _x » (tools/make_far.py), aussi utilisé pour les ombres
var cast: bool = true
var mat: Material
var items: Dictionary = {}         ## clé libre -> Item
var _mm: Dictionary = {}           ## "modèle|niveau" -> MultiMeshInstance3D
var _key: int = 0
var version: int = 0               ## change avec les objets, pas avec la vue
var _last_cam: Transform3D = Transform3D.IDENTITY
var _wait: float = 0.0
static var _mesh: Dictionary = {}
static var _tris: Dictionary = {}


static func mesh_of(id: String) -> ArrayMesh:
	if not _mesh.has(id):
		_mesh[id] = KitMesh.build_slots(id)
		_tris[id] = (KitMesh.raw(id)["i"] as PackedInt32Array).size() / 3
		KitMesh.forget(id)
	return _mesh[id] as ArrayMesh


func put(id: Variant, model: String, xf: Transform3D, data: Color, radius: float) -> void:
	var it: Item = items.get(id, null) as Item
	if it == null:
		it = Item.new()
		items[id] = it
	it.model = model
	it.xf = xf
	it.data = data
	it.radius = radius
	_key += 1
	version += 1


func remove(id: Variant) -> void:
	if items.erase(id):
		_key += 1
		version += 1


## Redemande un tri à la prochaine image.
func touch() -> void:
	_key += 1


## À appeler à chaque image : ne retrie que si la vue ou les objets ont changé.
func update(cam: Camera3D, delta: float, force: bool = false) -> void:
	_wait -= delta
	if cam == null or (not force and _wait > 0.0):
		return
	var t: Transform3D = cam.global_transform
	if not force and _key == 0 and t.is_equal_approx(_last_cam):
		return
	_wait = 0.08
	_key = 0
	_last_cam = t
	var planes: Array[Plane] = cam.get_frustum()
	var near: Array[Array] = []
	var far: Dictionary = {}
	var shade: Dictionary = {}
	for k: Variant in items:
		var it: Item = items[k]
		var c: Vector3 = it.xf.origin + Vector3(0.0, it.radius * 0.4, 0.0)
		var out: float = -INF
		for p: int in planes.size():
			if p != 1:                      # le plan lointain ne coupe jamais le village
				out = maxf(out, planes[p].distance_to(c))
		if cast and out < it.radius + 45.0:
			_add(shade, it.model + ("_l" if c.distance_squared_to(t.origin) < 10000.0 and far_dist > 200.0 else "_x"), it)
		if out > it.radius:
			continue
		var d: float = c.distance_to(t.origin)
		if d < near_dist:
			near.append([d, it])
		else:
			_add(far, it.model + ("_l" if d < far_dist else "_x"), it)
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var left: int = near_triangles
	var full: Dictionary = {}
	for e: Array in near:
		var it2: Item = e[1]
		mesh_of(it2.model)
		left -= int(_tris[it2.model])
		if left > 0:
			_add(full, it2.model, it2)
		else:
			_add(far, it2.model + ("_l" if float(e[0]) < far_dist else "_x"), it2)
	_fill(full, "", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_fill(far, "far", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if cast:
		_fill(shade, "shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)


static func _add(d: Dictionary, model: String, it: Item) -> void:
	if not d.has(model):
		d[model] = [] as Array[Item]
	(d[model] as Array[Item]).append(it)


func _fill(lists: Dictionary, level: String, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	for key: String in _mm:
		if key.get_slice("|", 1) == level and not lists.has(key.get_slice("|", 0)):
			(_mm[key] as MultiMeshInstance3D).visible = false
	for model: String in lists:
		var arr: Array[Item] = lists[model]
		var key2: String = model + "|" + level
		var mi: MultiMeshInstance3D = _mm.get(key2, null) as MultiMeshInstance3D
		if mi == null:
			mi = MultiMeshInstance3D.new()
			var mm0: MultiMesh = MultiMesh.new()
			mm0.transform_format = MultiMesh.TRANSFORM_3D
			mm0.use_colors = true          # sans cela, Compatibility annule la couleur des sommets
			mm0.use_custom_data = true
			mm0.mesh = mesh_of(model)
			mi.multimesh = mm0
			mi.material_override = mat
			mi.cast_shadow = shadow
			mi.custom_aabb = AABB(Vector3(-1500.0, -300.0, -1600.0), Vector3(3000.0, 1500.0, 3000.0))
			add_child(mi)
			_mm[key2] = mi
		var mm: MultiMesh = mi.multimesh
		if mm.instance_count < arr.size():
			mm.instance_count = arr.size() + 8
		mm.visible_instance_count = arr.size()
		for i: int in arr.size():
			mm.set_instance_transform(i, arr[i].xf)
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, arr[i].data)
		mi.visible = true
