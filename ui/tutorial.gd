class_name Tutorial
extends ProgressionSheet
## Tutoriel du premier lancement : 7 bulles courtes, non bloquantes (le jeu reste jouable dessous),
## passables à tout moment (« Passer »). Chaque bulle peut montrer une cible : un halo laiton pulsé
## et une flèche vers un bouton (Rect2 écran) ou vers un point du monde (Vector2 écran).
## Les étapes avancent sur des événements de jeu transmis par notify(event).
##
## Événements attendus (chaînes) :
##   "tool_selected:lifts", "tool_selected:pistes" (hud.tool_selected), "built:lift", "built:piste"
##   (construction validée), "speed:0".."speed:3" (hud.speed_selected), "objectives_opened".
##   Un événement d'une étape plus loin fait sauter directement après elle (le joueur va plus vite).
##
## Cibles demandées au fournisseur (set_target_provider) : "tool:lifts", "tool:pistes", "hud:speed",
## "hud:objectives", "world:lift_spot" (pied de pente près du village), "world:lift_top" (sommet du
## premier téléski). Le fournisseur renvoie un Rect2 (pixels du viewport), un Vector2 (point, pixels du
## viewport) ou null (pas de cible : bulle seule, centrée).
##
## Sauvegarde « tutoriel fini » : save_path (ConfigFile) ; "" pour ne rien écrire (tests).

signal step_changed(index: int, id: String)
signal finished(skipped: bool)

const STEPS: Array[Dictionary] = [
	{"id": "welcome", "title": "BIENVENUE À ALTITUDE",
		"text": "Ta mission : faire de cette vallée une station 5 étoiles. On commence par une remontée !",
		"target": "", "wait": ["next"], "button": "C'est parti"},
	{"id": "open_lifts", "title": "REMONTÉES",
		"text": "Touche « Remontées » en bas de l'écran.",
		"target": "tool:lifts", "wait": ["tool_selected:lifts"]},
	{"id": "place_lift", "title": "TON PREMIER TÉLÉSKI",
		"text": "Touche le bas de la pente près du village, puis plus haut. Valide avec « Construire ».",
		"target": "world:lift_spot", "wait": ["built:lift"]},
	{"id": "open_pistes", "title": "BRAVO !",
		"text": "Maintenant, une descente : touche « Pistes ».",
		"target": "tool:pistes", "wait": ["tool_selected:pistes"]},
	{"id": "draw_piste", "title": "UNE PISTE VERTE",
		"text": "Pars du sommet du téléski et descends doucement vers le village : pente douce = piste verte.",
		"target": "world:lift_top", "wait": ["built:piste"]},
	{"id": "speed", "title": "LE TEMPS",
		"text": "Accélère le temps : les skieurs arrivent dès 8 h 30.",
		"target": "hud:speed", "wait": ["speed:2", "speed:3"]},
	{"id": "objectives", "title": "TES OBJECTIFS",
		"text": "Chaque objectif rapporte de l'argent et fait gagner des étoiles à ta station. Ils sont ici.",
		"target": "hud:objectives", "wait": ["next", "objectives_opened"], "button": "Compris"},
]
const BUBBLE_MAX_W: float = 330.0
const GAP: float = 16.0

var save_path: String = "user://tutorial.cfg"

var _step: int = -1
var _done: bool = false
var _provider: Callable = Callable()
var _overlay: Overlay
var _bubble: PanelContainer
var _title: Label
var _text: Label
var _skip: Button
var _next: Button
var _counter: Label
var _bubble_tween: Tween
var _time: float = 0.0
var _target_kind: int = 0          ## 0 aucune, 1 rectangle, 2 point
var _target_rect: Rect2 = Rect2()  ## en pt
var _target_point: Vector2 = Vector2.ZERO


func _ready() -> void:
	layer = 30
	super._ready()
	if save_path != "" and was_completed(save_path):
		_done = true


## Fournisseur de cibles : func(target_id: String) -> Variant (Rect2 | Vector2 | null), en pixels du viewport.
func set_target_provider(fn: Callable) -> void:
	_provider = fn


## Démarre (ou reprend) le tutoriel, sauf s'il est déjà fini (force = recommencer).
func start(force: bool = false) -> void:
	if force:
		_done = false
	if _done:
		return
	_go(0 if _step < 0 or force else _step)


func is_running() -> bool:
	return _step >= 0 and not _done


func is_done() -> bool:
	return _done


func current_step() -> int:
	return _step


func current_id() -> String:
	return String(STEPS[_step]["id"]) if _step >= 0 and _step < STEPS.size() else ""


## Transmet un événement de jeu. Renvoie vrai si le tutoriel a avancé.
func notify(event: String) -> bool:
	if not is_running():
		return false
	for i: int in range(_step, STEPS.size()):
		if (STEPS[i]["wait"] as Array).has(event):
			_go(i + 1)
			return true
	return false


func skip() -> void:
	if _done:
		return
	_finish(true)


func to_dict() -> Dictionary:
	return {"done": _done, "step": _step}


func load_dict(d: Dictionary) -> void:
	_done = bool(d.get("done", false))
	_step = int(d.get("step", -1))
	if _done:
		_hide_all()


static func was_completed(path: String) -> bool:
	var cf: ConfigFile = ConfigFile.new()
	if cf.load(path) != OK:
		return false
	return bool(cf.get_value("tutorial", "done", false))


func _save_done() -> void:
	if save_path == "":
		return
	var cf: ConfigFile = ConfigFile.new()
	cf.load(save_path)
	cf.set_value("tutorial", "done", true)
	cf.save(save_path)


func _go(index: int) -> void:
	if index >= STEPS.size():
		_finish(false)
		return
	_step = index
	_show_step()
	step_changed.emit(_step, current_id())


func _finish(skipped: bool) -> void:
	_done = true
	_save_done()
	_hide_all()
	finished.emit(skipped)


func _hide_all() -> void:
	if _bubble == null:
		return
	if not is_inside_tree():
		_bubble.visible = false
		_overlay.visible = false
		return
	if _bubble_tween != null and _bubble_tween.is_valid():
		_bubble_tween.kill()
	_bubble_tween = create_tween().set_parallel(true)
	_bubble_tween.tween_property(_bubble, "modulate:a", 0.0, 0.2)
	_bubble_tween.tween_property(_overlay, "modulate:a", 0.0, 0.2)
	_bubble_tween.chain().tween_callback(func() -> void:
		_bubble.visible = false
		_overlay.visible = false)


# --- Construction et placement --------------------------------------------------------------------

func _build_content(_c: bool) -> void:
	_overlay = Overlay.new()
	_overlay.visible = false
	root.add_child(_overlay)
	_bubble = PanelContainer.new()
	_bubble.theme_type_variation = "BubblePanel"
	_bubble.mouse_filter = Control.MOUSE_FILTER_STOP
	_bubble.visible = false
	root.add_child(_bubble)
	var v: VBoxContainer = make_vbox(6)
	_bubble.add_child(v)
	var th: HBoxContainer = make_hbox(8)
	_title = make_label("", "BubbleTitle")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(_title)
	_counter = make_label("", "BubbleTitle", HORIZONTAL_ALIGNMENT_RIGHT)
	_counter.modulate.a = 0.6
	th.add_child(_counter)
	v.add_child(th)
	_text = make_label("", "BubbleLabel")
	v.add_child(_text)
	var bh: HBoxContainer = make_hbox(8)
	_skip = make_button("Passer", "SkipButton")
	_skip.name = "SkipButton"
	_skip.pressed.connect(skip)
	bh.add_child(_skip)
	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bh.add_child(sp)
	_next = make_button("", "BrassButton")
	_next.name = "NextButton"
	_next.pressed.connect(func() -> void: notify("next"))
	bh.add_child(_next)
	v.add_child(bh)
	if is_running():
		_show_step()


func _bubble_w() -> float:
	return minf(safe_rect().size.x - 24.0, BUBBLE_MAX_W)


func _show_step() -> void:
	if _bubble == null or _step < 0:
		return
	var s: Dictionary = STEPS[_step]
	_title.text = String(s["title"])
	_counter.text = "%d/%d" % [_step + 1, STEPS.size()]
	var sb: StyleBox = root.theme.get_stylebox("panel", "BubblePanel")
	var inner: float = _bubble_w() - sb.content_margin_left - sb.content_margin_right
	_text.text = AltitudeTheme.wrap_text(String(s["text"]), _text.get_theme_font("font"),
			_text.get_theme_font_size("font_size"), inner)
	_next.visible = s.has("button")
	_next.text = String(s.get("button", ""))
	_skip.visible = _step < STEPS.size() - 1
	_bubble.visible = true
	_overlay.visible = true
	_overlay.modulate.a = 1.0
	_update_target()
	_place()
	if not is_inside_tree():
		_bubble.modulate.a = 1.0
		return
	if _bubble_tween != null and _bubble_tween.is_valid():
		_bubble_tween.kill()
	_bubble.pivot_offset = _bubble.size * 0.5
	_bubble.modulate.a = 0.0
	_bubble.scale = Vector2(0.9, 0.9)
	_bubble_tween = create_tween().set_parallel(true)
	_bubble_tween.tween_property(_bubble, "modulate:a", 1.0, 0.2)
	_bubble_tween.tween_property(_bubble, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_target() -> void:
	_target_kind = 0
	if _step < 0 or _step >= STEPS.size():
		return
	var id: String = String(STEPS[_step]["target"])
	if id == "" or not _provider.is_valid():
		return
	var v: Variant = _provider.call(id)
	if v is Rect2:
		var r: Rect2 = vp_to_pt(v as Rect2)
		if r.size.x > 0.0 and r.size.y > 0.0:
			_target_kind = 1
			_target_rect = r
	elif v is Vector2:
		var p: Vector2 = vp_point_to_pt(v as Vector2)
		if Rect2(Vector2.ZERO, root.size).has_point(p):
			_target_kind = 2
			_target_point = p


func _target_center() -> Vector2:
	return _target_rect.get_center() if _target_kind == 1 else _target_point


func _place() -> void:
	if _bubble == null or not _bubble.visible:
		return
	var sr: Rect2 = safe_rect()
	_overlay.position = Vector2.ZERO
	_overlay.size = root.size
	_bubble.size = Vector2.ZERO
	var bs: Vector2 = _bubble.get_combined_minimum_size()
	bs.x = _bubble_w()
	_bubble.size = bs
	var pos: Vector2
	var arrow_up: bool = false
	if _target_kind == 0:
		pos = Vector2(sr.position.x + (sr.size.x - bs.x) * 0.5, sr.position.y + sr.size.y * 0.42 - bs.y * 0.5)
	else:
		var c: Vector2 = _target_center()
		var top: float = _target_rect.position.y if _target_kind == 1 else c.y - 22.0
		var bottom: float = _target_rect.end.y if _target_kind == 1 else c.y + 22.0
		if c.y > sr.position.y + sr.size.y * 0.5:
			pos = Vector2(c.x - bs.x * 0.5, top - GAP - bs.y)       # bulle au-dessus de la cible
		else:
			pos = Vector2(c.x - bs.x * 0.5, bottom + GAP)           # bulle en dessous
			arrow_up = true
		pos.x = clampf(pos.x, sr.position.x + 12.0, sr.end.x - 12.0 - bs.x)
		pos.y = clampf(pos.y, sr.position.y + 8.0, sr.end.y - 8.0 - bs.y)
	_bubble.position = pos
	_bubble.pivot_offset = bs * 0.5
	_overlay.kind = _target_kind
	_overlay.target_rect = _target_rect.grow(4.0)
	_overlay.target_point = _target_point
	_overlay.bubble_rect = Rect2(pos, bs)
	_overlay.arrow_up = arrow_up
	_overlay.queue_redraw()


## La cible peut bouger (caméra, mise en page) : on la relit à chaque image.
func _process(delta: float) -> void:
	if not is_running() or _overlay == null:
		return
	_time += delta
	_overlay.time = _time
	var k: int = _target_kind
	var r: Rect2 = _target_rect
	var p: Vector2 = _target_point
	_update_target()
	if k != _target_kind or not r.is_equal_approx(_target_rect) or not p.is_equal_approx(_target_point):
		_place()
	else:
		_overlay.queue_redraw()


## Halo pulsé autour de la cible et flèche bulle → cible (n'intercepte aucun toucher).
class Overlay extends Control:
	var kind: int = 0
	var target_rect: Rect2 = Rect2()
	var target_point: Vector2 = Vector2.ZERO
	var bubble_rect: Rect2 = Rect2()
	var arrow_up: bool = false
	var time: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if kind == 0:
			return
		var pulse: float = 0.5 + 0.5 * sin(time * 4.0)
		var brass: Color = AltitudeTheme.BRASS
		var c: Vector2
		if kind == 1:
			c = target_rect.get_center()
			var grow: float = 2.0 + 6.0 * pulse
			_round_rect(target_rect.grow(grow), Color(brass, 0.25 + 0.35 * (1.0 - pulse)), 3.0)
			_round_rect(target_rect, Color(AltitudeTheme.BRASS_LIGHT, 0.95), 2.5)
		else:
			c = target_point
			for i: int in 2:
				var ph: float = fmod(time * 0.9 + float(i) * 0.5, 1.0)
				draw_arc(c, 10.0 + ph * 30.0, 0.0, TAU, 48, Color(brass, 0.9 * (1.0 - ph)), 3.0, true)
			draw_circle(c, 8.0, Color(AltitudeTheme.SNOW_WHITE, 0.95), true, -1.0, true)
			draw_circle(c, 5.0, AltitudeTheme.BRASS_DARK, true, -1.0, true)
		# Flèche : triangle collé à la bulle, pointe vers la cible (oscillation douce).
		var bob: float = 3.0 * sin(time * 5.0)
		var ax: float = clampf(c.x, bubble_rect.position.x + 22.0, bubble_rect.end.x - 22.0)
		var base_y: float = bubble_rect.position.y if arrow_up else bubble_rect.end.y
		var d: float = -1.0 if arrow_up else 1.0
		var tip: Vector2 = Vector2(ax, base_y + d * (12.0 + bob))
		var col: Color = ProgressionSheet.BUBBLE_BG
		draw_colored_polygon(PackedVector2Array([Vector2(ax - 10.0, base_y - d * 1.0), Vector2(ax + 10.0, base_y - d * 1.0), tip]), col)
		draw_polyline(PackedVector2Array([Vector2(ax - 10.0, base_y), tip, Vector2(ax + 10.0, base_y)]), brass, 1.2, true)

	func _round_rect(r: Rect2, col: Color, w: float) -> void:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = col
		sb.set_border_width_all(int(ceil(w)))
		sb.set_corner_radius_all(14)
		sb.anti_aliasing = true
		draw_style_box(sb, r)
