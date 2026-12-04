class_name OccupancyOverlay
extends CanvasLayer
## Pastilles d'occupation au-dessus des hébergements (étape 8, lot G) : « 82 % » sur fond coloré
## (vert ≥ 75 %, ambre ≥ 40 %, rouge en dessous ; gris italique = prévision avant la première nuit).
## Lecture seule : `source` renvoie ResortSim.lodging_overview(). Taille constante à l'écran, lisible à
## tout zoom ; une seule couche 2D (layer 7, sous le HUD), dessin groupé (fonds, puis textes) : peu d'appels.

const REFRESH_S: float = 0.5
const FONT_SIZE: float = 13.0
const GOOD: Color = Color("2E7D57")
const MID: Color = Color("C08A2B")
const LOW: Color = Color("B5483D")
const FORECAST: Color = Color(0.32, 0.36, 0.42)
## Hauteur de la pastille au-dessus du sol (m), selon le type (au-dessus du toit).
const TOP: Dictionary = {"hotel": 15.0, "chalet": 9.0, "residence": 17.0, "luxury_hotel": 19.0}

var source: Callable = Callable()        ## () -> Dictionary (ResortSim.lodging_overview)
var village: Village
var heightfield: Heightfield
var _canvas: Control
var _rows: Array[Dictionary] = []
var _anchors: Dictionary = {}            ## id -> Vector3
var _timer: float = 0.0
var _cam_key: Transform3D = Transform3D()
var _font: Font


func _ready() -> void:
	layer = 7
	_canvas = Control.new()
	_canvas.name = "OccupancyPills"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_pills)
	add_child(_canvas)
	_font = AltitudeTheme.base_font() if AltitudeTheme.base_font() != null else ThemeDB.fallback_font


func refresh() -> void:
	_timer = 0.0


func pill_count() -> int:
	return _rows.size()


func _process(delta: float) -> void:
	_timer -= delta
	var dirty: bool = false
	if _timer <= 0.0:
		_timer = REFRESH_S
		_pull()
		dirty = true
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and cam.global_transform != _cam_key:
		_cam_key = cam.global_transform
		dirty = true
	if dirty:
		_canvas.queue_redraw()


func _pull() -> void:
	_rows = []
	if not source.is_valid():
		return
	var ov: Variant = source.call()
	if not (ov is Dictionary):
		return
	for r: Variant in (ov as Dictionary).get("rows", []):
		_rows.append(r as Dictionary)
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["beds"]) > int(b["beds"]))
	_anchors = {}
	if village == null:
		return
	for r: Dictionary in _rows:
		var b: Building = village.get_building(int(r["id"]))
		if b == null:
			continue
		var y: float = heightfield.height_at(b.xz.x, b.xz.y) if heightfield != null else 0.0
		var top: float = float(TOP.get(b.type_id, 12.0)) + 1.5 * float(b.level - 1)
		_anchors[int(r["id"])] = Vector3(b.xz.x, y + top, b.xz.y)


static func rate_color(rate: int) -> Color:
	return GOOD if rate >= 75 else (MID if rate >= 40 else LOW)


func _draw_pills() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or _rows.is_empty():
		return
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var k: float = clampf(minf(vs.x / 390.0, vs.y / 844.0), 1.0, 3.0)
	var fs: int = roundi(FONT_SIZE * k)
	var pad: Vector2 = Vector2(6.0, 2.0) * k
	var items: Array[Array] = []   ## [rect, texte, couleur, ligne de base]
	for r: Dictionary in _rows:
		var id: int = int(r["id"])
		if not _anchors.has(id):
			continue
		var pos: Vector3 = _anchors[id]
		if cam.is_position_behind(pos):
			continue
		var p: Vector2 = cam.unproject_position(pos)
		var forecast: bool = not bool(r.get("known", false))
		var txt: String = "%d %%" % int(r["rate"])
		var tw: Vector2 = _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs)
		var sz: Vector2 = Vector2(tw.x, float(fs) * 1.05) + pad * 2.0
		var rc: Rect2 = Rect2(p - Vector2(sz.x * 0.5, sz.y), sz)
		if not Rect2(Vector2.ZERO, vs).intersects(rc):
			continue
		# Sans chevauchement : les plus grands établissements d'abord (_rows triées), une pastille gênée
		# monte d'un cran, sinon se masque (hameau de chalets serrés).
		var placed: bool = false
		for dy: float in [0.0, -sz.y - 2.0 * k]:
			var cand: Rect2 = Rect2(rc.position + Vector2(0.0, dy), rc.size)
			var hit: bool = false
			for other: Array in items:
				if (other[0] as Rect2).grow(1.0 * k).intersects(cand):
					hit = true
					break
			if not hit:
				rc = cand
				placed = true
				break
		if not placed:
			continue
		var col: Color = FORECAST if forecast else rate_color(int(r["rate"]))
		items.append([rc, txt, col, Vector2(rc.position.x + pad.x, rc.end.y - pad.y - _font.get_descent(fs) * 0.6)])
	# Fonds (pastille arrondie : rectangle + deux disques), puis pointe, puis textes : lots groupés.
	for it: Array in items:
		var rc: Rect2 = it[0]
		var col: Color = it[2]
		var rad: float = rc.size.y * 0.5
		var shadow: Rect2 = Rect2(rc.position + Vector2(0.0, 1.5 * k), rc.size)
		_canvas.draw_rect(Rect2(shadow.position + Vector2(rad, 0.0), Vector2(shadow.size.x - 2.0 * rad, shadow.size.y)), Color(0, 0, 0, 0.22))
		_canvas.draw_rect(Rect2(rc.position + Vector2(rad, 0.0), Vector2(rc.size.x - 2.0 * rad, rc.size.y)), col)
		_canvas.draw_circle(rc.position + Vector2(rad, rad), rad, col)
		_canvas.draw_circle(Vector2(rc.end.x - rad, rc.position.y + rad), rad, col)
		var tip: Vector2 = Vector2(rc.get_center().x, rc.end.y + 4.0 * k)
		_canvas.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-4.0 * k, -4.5 * k), tip + Vector2(4.0 * k, -4.5 * k)]), col)
	for it: Array in items:
		_canvas.draw_string(_font, it[3], String(it[1]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, Color.WHITE)

