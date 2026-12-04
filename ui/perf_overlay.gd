class_name PerfOverlay
extends PanelContainer
## Panneau de performance discret : FPS, temps d'image, appels de dessin, triangles, mémoire, objets,
## plus une mini-courbe des temps d'image (ligne laiton = 33 ms, budget 30 FPS).
## Bascule : touche F3 (ou toggle() appelé par le HUD après un appui long sur l'argent).

const REFRESH_S: float = 0.25
const HISTORY: int = 90
const BUDGET_MS: float = 1000.0 / 30.0

var _label: Label
## Réglage de qualité (facultatif) : sa ligne s'ajoute au panneau.
var quality: QualitySettings
var _graph: Control
var _times: PackedFloat32Array = PackedFloat32Array()
var _accum: float = 0.0
var _frames: int = 0
var _sum_ms: float = 0.0
var _max_ms: float = 0.0


func _init() -> void:
	theme_type_variation = "PerfPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	_label = Label.new()
	_label.theme_type_variation = "PerfLabel"
	_label.text = "…"
	v.add_child(_label)
	_graph = Control.new()
	_graph.custom_minimum_size = Vector2(150.0, 26.0)
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_graph.draw.connect(_draw_graph)
	v.add_child(_graph)
	_times.resize(HISTORY)
	_times.fill(0.0)


func toggle() -> void:
	visible = not visible
	# Repart de zéro à l'ouverture : sinon la première mesure cumule tout le temps masqué.
	_frames = 0
	_sum_ms = 0.0
	_max_ms = 0.0
	_accum = 0.0


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k: InputEventKey = event
		if k.pressed and not k.echo and k.keycode == KEY_F3:
			toggle()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var ms: float = delta * 1000.0
	_times.remove_at(0)
	_times.append(ms)
	_frames += 1
	_sum_ms += ms
	_max_ms = maxf(_max_ms, ms)
	_accum += delta
	if not visible or _accum < REFRESH_S:
		return
	var avg: float = _sum_ms / maxf(1.0, float(_frames))
	var draws: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var vram: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	var mem: int = OS.get_static_memory_usage()
	var objs: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_label.text = "%d FPS   %.1f ms (max %.0f)\nAppels %d   Tri %s\nRAM %s   VRAM %s\nObjets %s   Nœuds %s" % [
		Engine.get_frames_per_second(), avg, _max_ms,
		draws, _k(tris),
		_mb(mem), _mb(vram),
		_k(objs), _k(nodes)]
	if quality != null:
		_label.text += "\n" + quality.summary()
	_accum = 0.0
	_frames = 0
	_sum_ms = 0.0
	_max_ms = 0.0
	_graph.queue_redraw()


func _draw_graph() -> void:
	var sz: Vector2 = _graph.size
	var top_ms: float = BUDGET_MS * 2.0
	_graph.draw_rect(Rect2(Vector2.ZERO, sz), Color(1, 1, 1, 0.06))
	var bw: float = sz.x / float(HISTORY)
	for i: int in HISTORY:
		var v: float = clampf(_times[i] / top_ms, 0.0, 1.0)
		var h: float = v * sz.y
		var col: Color = Color(0.72, 0.86, 0.78, 0.85) if _times[i] <= BUDGET_MS else Color(0.95, 0.55, 0.45, 0.95)
		_graph.draw_rect(Rect2(i * bw, sz.y - h, maxf(1.0, bw - 0.5), h), col)
	var by: float = sz.y * (1.0 - BUDGET_MS / top_ms)
	_graph.draw_line(Vector2(0.0, by), Vector2(sz.x, by), AltitudeTheme.BRASS, 1.0)


static func _mb(bytes: int) -> String:
	return "%.0f Mo" % (float(bytes) / 1048576.0)


static func _k(n: int) -> String:
	if n >= 10000:
		return "%.0f k" % (float(n) / 1000.0)
	if n >= 1000:
		return "%.1f k" % (float(n) / 1000.0)
	return str(n)
