class_name FloatingText
extends CanvasLayer
## Textes flottants « +30 » dorés au-dessus de l'endroit où l'argent rentre (billetterie, gare,
## restaurant…), branchés sur ResortSim.money_gained(amount, world_pos, kind).
## Agrégation : les gains d'un même lieu (cellule de AGG_CELL m) sont cumulés et affichés au plus une
## fois toutes les AGG_WINDOW s : jamais de pluie de chiffres. Au plus MAX_LABELS textes à la fois
## (réserve de Label réutilisés), projetés chaque image avec la caméra : ils restent collés au lieu.

const AGG_WINDOW: float = 0.5
const AGG_CELL: float = 24.0
const LIFE: float = 1.3
const RISE_PT: float = 34.0
const MAX_LABELS: int = 14
const GOLD: Color = Color("F2C14E")
const GOLD_EDGE: Color = Color("6B4A12")

var camera: Camera3D
var ui_scale: float = 1.0
## Nombre total de textes affichés (tests, mesures).
var shown_count: int = 0

var _root: Control
var _pending: Dictionary = {}    ## clé de lieu → {amount, pos, t}
var _last_shown: Dictionary = {} ## clé de lieu → temps du dernier affichage
var _live: Array[Dictionary] = []   ## {label, pos, age}
var _pool: Array[Label] = []
var _time: float = 0.0
var _font: Font


func _init() -> void:
	layer = 9
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_font = AltitudeTheme.base_font()


## Branché sur ResortSim.money_gained.
func add_gain(amount: int, world_pos: Vector3, _kind: String = "") -> void:
	if amount <= 0:
		return
	var key: Vector2i = Vector2i(floori(world_pos.x / AGG_CELL), floori(world_pos.z / AGG_CELL))
	var p: Dictionary = _pending.get(key, {})
	if p.is_empty():
		p = {"amount": 0, "pos": world_pos}
		_pending[key] = p
	p["amount"] = int(p["amount"]) + amount
	p["pos"] = world_pos


## Nombre de gains en attente d'affichage (tests).
func pending_count() -> int:
	return _pending.size()


## Avance le temps (appelé par _process ; public pour les tests sans arbre de rendu).
func advance(delta: float) -> void:
	_time += delta
	for key: Vector2i in _pending.keys():
		if _time - float(_last_shown.get(key, -100.0)) < AGG_WINDOW:
			continue
		var p: Dictionary = _pending[key]
		_pending.erase(key)
		_last_shown[key] = _time
		_spawn(int(p["amount"]), p["pos"] as Vector3)
	var cam: Camera3D = camera if camera != null else (get_viewport().get_camera_3d() if is_inside_tree() else null)
	var u: float = AltitudeTheme.units_per_pt(get_viewport()) * ui_scale if is_inside_tree() else 1.0
	for i: int in range(_live.size() - 1, -1, -1):
		var e: Dictionary = _live[i]
		e["age"] = float(e["age"]) + delta
		var lbl: Label = e["label"]
		var a: float = float(e["age"]) / LIFE
		if a >= 1.0 or cam == null:
			lbl.visible = false
			_pool.append(lbl)
			_live.remove_at(i)
			continue
		var wp: Vector3 = e["pos"]
		if cam.is_position_behind(wp):
			lbl.visible = false
			continue
		var sp: Vector2 = cam.unproject_position(wp)
		var k: float = 1.0 - pow(1.0 - a, 3.0)
		lbl.visible = true
		lbl.scale = Vector2(u, u) * (0.8 + 0.25 * minf(a * 6.0, 1.0))
		var ls: Vector2 = lbl.get_minimum_size()
		lbl.position = sp - Vector2(ls.x * 0.5, ls.y + k * RISE_PT) * lbl.scale
		lbl.modulate.a = 1.0 if a < 0.6 else 1.0 - (a - 0.6) / 0.4


func _process(delta: float) -> void:
	advance(delta)


func _spawn(amount: int, pos: Vector3) -> void:
	shown_count += 1
	var lbl: Label
	if not _pool.is_empty():
		lbl = _pool.pop_back()
	elif _live.size() < MAX_LABELS:
		lbl = Label.new()
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_override("font", _font)
		lbl.add_theme_font_size_override("font_size", 17)
		lbl.add_theme_color_override("font_color", GOLD)
		lbl.add_theme_color_override("font_outline_color", GOLD_EDGE)
		lbl.add_theme_constant_override("outline_size", 5)
		_root.add_child(lbl)
	else:
		# Réserve pleine : on recycle le plus ancien.
		var old: Dictionary = _live.pop_front()
		lbl = old["label"]
	lbl.text = "+%s" % Hud.format_thousands(amount)
	lbl.size = Vector2.ZERO
	lbl.visible = false
	_live.append({"label": lbl, "pos": pos + Vector3(0.0, 9.0, 0.0), "age": 0.0})
