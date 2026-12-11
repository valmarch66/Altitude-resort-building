class_name PlayerVillageView
extends Node3D
## Vue du village construit par le joueur : écoute les signaux de Village et crée, retire ou met à jour
## les BuildingView. Ajoute un repère lointain par bâtiment (pastille de couleur + pictogramme, toujours
## face à la caméra, taille constante à l'écran) qui n'apparaît qu'au-delà de PIN_FADE_NEAR m :
## de loin, chaque type reste reconnaissable alors que les façades ne font plus que quelques pixels.
## Tous les repères tiennent dans un seul MultiMesh (1 appel de dessin, sans ombre). Le petit décor
## (BuildingCatalog.has_pin faux) n'a pas de repère : il n'encombre pas la vue lointaine.
##
## Utilisation :
##   var pv := PlayerVillageView.new(); add_child(pv); pv.setup(heightfield, village)
##   atmosphere.window_glow_changed.connect(pv.set_window_glow)
## Aperçu pendant la pose : show_preview(building, valid, good_zone) / clear_preview().
## Ville (étape 5) : routes (RoadView), calque des quartiers en mode construction (show_zones), voitures
## (attach_traffic(resort_sim) : TrafficView).

const PIN_SCREEN: float = 0.0095    ## rayon de la pastille = 0,95 % de la distance (≈ 24 points à l'écran)
const PIN_FADE_NEAR: float = 600.0  ## en deçà : pas de repère (les enseignes 3D se lisent)
const PIN_FADE_FAR: float = 850.0   ## au-delà : repère à pleine taille

const PIN_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;
uniform float screen_size = 0.0095;
uniform float fade_near = 600.0;
uniform float fade_far = 850.0;
varying float part;

void vertex() {
	vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float d = -c.z;
	float s = d * screen_size * smoothstep(fade_near, fade_far, d);
	float g = UV.x;
	part = UV.y;
	float show = (g < 0.0 || abs(g - INSTANCE_CUSTOM.r) < 0.5) ? 1.0 : 0.0;
	VERTEX = c.xyz + vec3(VERTEX.x * s * show, VERTEX.y * s * show, VERTEX.z * s);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec3 cream = vec3(0.96, 0.95, 0.93);
	vec3 rim = vec3(0.26, 0.17, 0.11);
	ALBEDO = part > 1.5 ? cream : (part > 0.5 ? rim : COLOR.rgb);
}
"""

var heightfield: Heightfield
var village: Village
var show_pins: bool = true:
	set(v):
		show_pins = v
		if _pins != null:
			_pins.visible = v

var _views: Dictionary = {}   ## id → BuildingView
var _preview: BuildingView = null
var _pins: MultiMeshInstance3D = null
var _far: MeshInstance3D = null           ## lot V : imposteur lointain du village (voir _far_block)
const FAR_LOD: float = 1000.0   ## étape 15 : objectif portrait plus serré (34°), bâtiments plus grands à l'écran
## Lot du village : maillages fusionnés de tous les bâtiments posés et immobiles (1 appel + ombres).
var _batch: MeshInstance3D = null
var _batch_dirty: bool = false
var _smoke: ChimneySmoke = null   ## étape 14 : fumée des cheminées (1 appel de dessin)
## Ombre lointaine du lot : un pavé par bâtiment (ombre seule), à la place des vrais maillages quand la
## caméra est à plus de SHADOW_PROXY_DIST m du village (l'ombre n'y fait que quelques pixels).
var _shadow_proxy: MeshInstance3D = null
var _proxy_wait: float = 0.0
const SHADOW_PROXY_DIST: float = 700.0
var _glow: float = 0.0
var roads_view: RoadView = null
var zones_view: ZoneOverlay = null
var traffic_view: TrafficView = null

static var _pin_mesh: ArrayMesh = null
static var _pin_material: ShaderMaterial = null


func setup(hf: Heightfield, v: Village) -> void:
	heightfield = hf
	village = v
	v.building_added.connect(_on_added)
	v.building_removed.connect(_on_removed)
	v.building_upgraded.connect(_on_upgraded)
	_pins = MultiMeshInstance3D.new()
	_pins.name = "Pins"
	_pins.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pins.multimesh = MultiMesh.new()
	_pins.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_pins.multimesh.use_colors = true
	_pins.multimesh.use_custom_data = true
	_pins.multimesh.mesh = pin_mesh()
	_pins.material_override = _pin_mat()
	# Les sommets sont déplacés dans le shader : boîte englobante large pour éviter le masquage.
	_pins.custom_aabb = AABB(Vector3(-4000, -1000, -4000), Vector3(8000, 4000, 8000))
	_pins.visible = show_pins
	add_child(_pins)
	_batch = MeshInstance3D.new()
	_batch.name = "Batch"
	add_child(_batch)
	_smoke = ChimneySmoke.new()
	add_child(_smoke)
	_far = MeshInstance3D.new()
	_far.name = "FarBatch"
	_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_far)
	_set_far_range(FAR_LOD)
	_shadow_proxy = MeshInstance3D.new()
	_shadow_proxy.name = "ShadowProxy"
	_shadow_proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_shadow_proxy.visible = false
	add_child(_shadow_proxy)
	roads_view = RoadView.new()
	roads_view.name = "Roads"
	add_child(roads_view)
	roads_view.build(hf, v.roads)
	zones_view = ZoneOverlay.new()
	zones_view.name = "Zones"
	add_child(zones_view)
	zones_view.build(hf)
	for b: Building in v.buildings:
		_create(b, false)
	_update_pins()


func view_for(id: int) -> BuildingView:
	return _views.get(id, null)


func view_count() -> int:
	return _views.size()


## Voitures du village, pilotées par l'horloge et la fréquentation de la station.
func attach_traffic(resort: ResortSim) -> void:
	if traffic_view == null:
		traffic_view = TrafficView.new()
		traffic_view.name = "Traffic"
		add_child(traffic_view)
	traffic_view.setup(heightfield, village, resort)
	traffic_view.set_window_glow(_glow)


## Calque des quartiers (mode construction Village) ; `focus` = quartier mis en avant ("" : aucun).
func show_zones(on: bool, focus: String = "") -> void:
	if zones_view != null:
		zones_view.show_overlay(on)
		zones_view.set_focus(focus)


func set_window_glow(t: float) -> void:
	_glow = t
	ChimneySmoke.set_evening(t)
	if roads_view != null:
		roads_view.set_window_glow(t)
	if traffic_view != null:
		traffic_view.set_window_glow(t)
	if not _views.is_empty():
		(_views.values()[0] as BuildingView).set_window_glow(t)
	elif _preview != null:
		_preview.set_window_glow(t)


## Aperçu fantôme d'un bâtiment en cours de pose (créé au besoin, reconstruit à chaque appel).
func show_preview(b: Building, valid: bool, good_zone: bool = true) -> BuildingView:
	if _preview == null:
		_preview = BuildingView.new()
		_preview.name = "Preview"
		add_child(_preview)
	_preview.build(heightfield, b)
	_preview.set_preview(valid, good_zone)
	return _preview


func clear_preview() -> void:
	if _preview != null:
		_preview.queue_free()
		_preview = null


## Triangles de tous les bâtiments (mesures).
func triangle_count() -> int:
	var n: int = 0
	for v: BuildingView in _views.values():
		n += v.triangle_count()
	return n


func _create(b: Building, animate: bool) -> void:
	var view: BuildingView = BuildingView.new()
	view.name = "Building%d" % b.id
	add_child(view)
	view.build(heightfield, b)
	view.commit()
	if not animate:
		view.finish_animation()
	_views[b.id] = view
	view.settled.connect(_mark_batch)
	_mark_batch()


func _on_added(b: Building) -> void:
	_create(b, true)
	_update_pins()


func _on_removed(id: int) -> void:
	var v: BuildingView = _views.get(id, null)
	if v != null:
		_views.erase(id)
		v.queue_free()
		if v.batched:
			_mark_batch()
	_update_pins()


func _on_upgraded(b: Building) -> void:
	var v: BuildingView = _views.get(b.id, null)
	if v != null:
		v.set_level(b.level)
		if v.batched:
			_mark_batch()
	_update_pins()


func _mark_batch() -> void:
	_batch_dirty = true
	set_process(true)


func _process(delta: float) -> void:
	if _batch_dirty:
		rebuild_batch()
	_proxy_wait -= delta
	if _proxy_wait <= 0.0:
		_proxy_wait = 0.25
		_update_shadow_mode()


## Ombre détaillée (lot) de près, pavés de loin ; hystérésis de 60 m.
func _update_shadow_mode() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or _batch == null or _batch.mesh == null:
		return
	var d: float = cam.global_position.distance_to(_batch.global_transform * _batch.get_aabb().get_center())
	var far: bool = d > SHADOW_PROXY_DIST + (-60.0 if _shadow_proxy.visible else 0.0)
	if far == _shadow_proxy.visible:
		return
	_shadow_proxy.visible = far
	_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if far \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Refait le lot : chaque bâtiment posé et immobile y est recopié dans le repère du village (tableaux non
## indexés de MeshKit, transformés d'un bloc) ; les autres (animés) dessinent leur propre corps.
func rebuild_batch() -> void:
	_batch_dirty = false
	if _batch == null:
		return
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	var proxy: MeshKit = MeshKit.new()
	var far: MeshKit = MeshKit.new()
	if _smoke != null:
		var pts: PackedVector3Array = PackedVector3Array()
		for sv: BuildingView in _views.values():
			pts.append_array(sv.smoke_points)
		_smoke.set_points(pts)
	for v: BuildingView in _views.values():
		var m: ArrayMesh = v.batch_mesh()
		var a: Array = m.surface_get_arrays(0) if m != null else []
		if a.is_empty() or a[Mesh.ARRAY_INDEX] != null or a[Mesh.ARRAY_NORMAL] == null \
				or a[Mesh.ARRAY_COLOR] == null or a[Mesh.ARRAY_TEX_UV] == null:
			v.batched = false
			continue
		var xf: Transform3D = v.transform
		verts.append_array(xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		norms.append_array(Transform3D(xf.basis, Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		cols.append_array(a[Mesh.ARRAY_COLOR] as PackedColorArray)
		uvs.append_array(a[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
		v.batched = true
		# Pavé d'ombre : cœur du bâtiment (60 % de l'emprise, 55 % de la hauteur). Étape 9 : l'ancien pavé
		# (emprise entière, 85 %) englobait parvis et bas des toits, qui se retrouvaient dans son ombre
		# (toits et parvis bleus de près) ; le pavé réduit reste sous les toits et hors des parvis.
		var box: AABB = m.get_aabb()
		_far_block(far, xf, box, a[Mesh.ARRAY_VERTEX] as PackedVector3Array, a[Mesh.ARRAY_COLOR] as PackedColorArray)
		proxy.xform = xf
		proxy.box(Vector3(box.get_center().x, box.position.y + box.size.y * 0.275, box.get_center().z),
				Vector3(box.size.x * 0.3, box.size.y * 0.275, box.size.z * 0.3), Color.WHITE)
	_shadow_proxy.mesh = proxy.commit() if not verts.is_empty() else null
	_far.mesh = far.commit() if not verts.is_empty() else null
	if _far.mesh != null:
		_far.mesh.surface_set_material(0, BuildingView.shared_material())
	if verts.is_empty():
		_batch.mesh = null
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, BuildingView.shared_material())
	_batch.mesh = mesh


## Lot V : LOD lointain (imposteur). Au-delà de FAR_LOD m, le village détaillé laisse place à un bloc
## par bâtiment (murs + toit à deux pans, couleurs moyennes) : ~14 triangles au lieu de plusieurs centaines.
## Bascule gérée par le moteur (visibility_range), sans script par image.
func _set_far_range(d: float) -> void:
	_batch.visibility_range_end = d
	_batch.visibility_range_end_margin = 30.0
	_far.visibility_range_begin = d
	_far.visibility_range_begin_margin = 30.0


static func _far_block(k: MeshKit, xf: Transform3D, box: AABB, vs: PackedVector3Array, cs: PackedColorArray) -> void:
	var eave: float = box.position.y + box.size.y * 0.6
	var wall: Color = Color(0, 0, 0, 0)
	var roof: Color = Color(0, 0, 0, 0)
	var nw: int = 0
	var nr: int = 0
	for i: int in range(0, vs.size(), 3):
		if vs[i].y > eave:
			roof += cs[i]
			nr += 1
		else:
			wall += cs[i]
			nw += 1
	wall = wall / float(maxi(nw, 1)) if nw > 0 else Color(0.75, 0.68, 0.58)
	roof = roof / float(maxi(nr, 1)) if nr > 0 else Color(0.92, 0.94, 0.97)
	wall.a = 1.0
	roof.a = 1.0
	k.xform = xf
	var c: Vector3 = box.get_center()
	var hx: float = box.size.x * 0.4
	var hz: float = box.size.z * 0.4
	var y0: float = box.position.y
	k.box(Vector3(c.x, (y0 + eave) * 0.5, c.z), Vector3(hx, (eave - y0) * 0.5, hz), wall)
	# Toit à deux pans, faîtage le long du grand côté.
	var top: float = box.end.y
	var ex: float = box.size.x * 0.48
	var ez: float = box.size.z * 0.48
	if hx >= hz:
		var r0: Vector3 = Vector3(c.x - ex, top, c.z)
		var r1: Vector3 = Vector3(c.x + ex, top, c.z)
		k.quad(Vector3(c.x - ex, eave, c.z - ez), Vector3(c.x + ex, eave, c.z - ez), r1, r0, roof, MeshKit.KIND_PLAIN, Vector3(0, 1, -1))
		k.quad(Vector3(c.x - ex, eave, c.z + ez), Vector3(c.x + ex, eave, c.z + ez), r1, r0, roof, MeshKit.KIND_PLAIN, Vector3(0, 1, 1))
		k.tri(Vector3(c.x - ex, eave, c.z - ez), Vector3(c.x - ex, eave, c.z + ez), r0, wall, MeshKit.KIND_PLAIN, Vector3.LEFT)
		k.tri(Vector3(c.x + ex, eave, c.z - ez), Vector3(c.x + ex, eave, c.z + ez), r1, wall, MeshKit.KIND_PLAIN, Vector3.RIGHT)
	else:
		var r0: Vector3 = Vector3(c.x, top, c.z - ez)
		var r1: Vector3 = Vector3(c.x, top, c.z + ez)
		k.quad(Vector3(c.x - ex, eave, c.z - ez), Vector3(c.x - ex, eave, c.z + ez), r1, r0, roof, MeshKit.KIND_PLAIN, Vector3(-1, 1, 0))
		k.quad(Vector3(c.x + ex, eave, c.z - ez), Vector3(c.x + ex, eave, c.z + ez), r1, r0, roof, MeshKit.KIND_PLAIN, Vector3(1, 1, 0))
		k.tri(Vector3(c.x - ex, eave, c.z - ez), Vector3(c.x + ex, eave, c.z - ez), r0, wall, MeshKit.KIND_PLAIN, Vector3.FORWARD)
		k.tri(Vector3(c.x - ex, eave, c.z + ez), Vector3(c.x + ex, eave, c.z + ez), r1, wall, MeshKit.KIND_PLAIN, Vector3.BACK)


func _update_pins() -> void:
	if _pins == null:
		return
	var mm: MultiMesh = _pins.multimesh
	var shown: Array[BuildingView] = []
	for v: BuildingView in _views.values():
		if BuildingCatalog.has_pin(v.type_id):
			shown.append(v)
	mm.instance_count = shown.size()
	var i: int = 0
	for v: BuildingView in shown:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, v.pin_position + Vector3.UP * 1.0))
		mm.set_instance_color(i, BuildingCatalog.color_of(v.type_id))
		mm.set_instance_custom_data(i, Color(float(BuildingGlyphs.index_of(BuildingCatalog.glyph_of(v.type_id))), 0, 0, 0))
		i += 1


static func _pin_mat() -> ShaderMaterial:
	if _pin_material == null:
		_pin_material = ShaderMaterial.new()
		var sh: Shader = Shader.new()
		sh.code = PIN_SHADER
		_pin_material.shader = sh
		_pin_material.set_shader_parameter("screen_size", PIN_SCREEN)
		_pin_material.set_shader_parameter("fade_near", PIN_FADE_NEAR)
		_pin_material.set_shader_parameter("fade_far", PIN_FADE_FAR)
	return _pin_material


## Repère : pointe en bas à l'origine, disque de couleur (rayon 1) cerclé de bois, tous les pictogrammes
## superposés (UV.x = index du pictogramme, -1 pour le disque ; le shader ne garde que celui de l'instance).
## UV.y : 0 = couleur de l'instance, 1 = liseré, 2 = crème.
static func pin_mesh() -> ArrayMesh:
	if _pin_mesh != null:
		return _pin_mesh
	var v: PackedVector3Array = PackedVector3Array()
	var uv: PackedVector2Array = PackedVector2Array()
	var c: PackedColorArray = PackedColorArray()
	var lift: float = 1.75
	var segs: int = 16
	var add: Callable = func(p: Vector3, g: float, part: float) -> void:
		v.append(p + Vector3(0, lift, 0))
		uv.append(Vector2(g, part))
		c.append(Color.WHITE)
	for i: int in segs:
		var a0: float = TAU * i / segs
		var a1: float = TAU * (i + 1) / segs
		add.call(Vector3.ZERO, -1.0, 1.0)
		add.call(Vector3(cos(a0), sin(a0), 0) * 1.18, -1.0, 1.0)
		add.call(Vector3(cos(a1), sin(a1), 0) * 1.18, -1.0, 1.0)
		add.call(Vector3(0, 0, 0.01), -1.0, 0.0)
		add.call(Vector3(cos(a0), sin(a0), 0.01), -1.0, 0.0)
		add.call(Vector3(cos(a1), sin(a1), 0.01), -1.0, 0.0)
	# Pointe vers le bâtiment.
	add.call(Vector3(-0.5, -0.85, 0), -1.0, 1.0)
	add.call(Vector3(0.5, -0.85, 0), -1.0, 1.0)
	add.call(Vector3(0, -lift, 0), -1.0, 1.0)
	for gi: int in BuildingGlyphs.ALL.size():
		var tris: PackedVector2Array = BuildingGlyphs.triangles(BuildingGlyphs.ALL[gi])
		for p: Vector2 in tris:
			add.call(Vector3(p.x * 0.68, p.y * 0.68, 0.02), float(gi), 2.0)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = c
	var n: PackedVector3Array = PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.BACK)
	arr[Mesh.ARRAY_NORMAL] = n
	_pin_mesh = ArrayMesh.new()
	_pin_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _pin_mesh
