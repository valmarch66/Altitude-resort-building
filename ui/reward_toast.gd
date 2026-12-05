class_name RewardToast
extends ProgressionSheet
## Bandeau animé de récompense, en haut de l'écran (sous la barre du HUD, jamais dessus) :
##   [médaille dorée]  OBJECTIF ATTEINT
##                     Premier téléski              (pièce) +3 000
## Entrée : glisse du haut avec un léger rebond, reflet doré qui balaie le bandeau, éclats d'or.
## File d'attente : une annonce à la fois ; celles qui arrivent ensemble (même image, ou pendant qu'une
## autre est affichée) sont regroupées : « 3 OBJECTIFS ATTEINTS … +6 500 », « Débloqué : A, B ».
## set_held(true) (bilan du soir ouvert) : le bandeau s'efface et la file attend set_held(false).
## Toujours sous la barre du HUD et sous la pastille d'objectif (set_top_px = hud.top_reserved_px()).
##
## Branchement : progression.objective_completed → toast.show_objective(obj, reward) ;
## progression.unlocked → toast.show_unlock(feature) ; progression.tier_completed → toast.show_tier(n).

## Durée d'affichage (s), hors animations.
var hold_time: float = 2.2

var _queue: Array[Dictionary] = []
var _busy: bool = false
var _panel: PanelContainer
var _over: Label
var _text: Label
var _reward: HBoxContainer
var _reward_label: Label
var _medal: Medal
var _shine: Shine
var _tween: Tween
## Entrée : décalage vertical animé (−40 → 0) ajouté à la place de repos, recalculée à chaque image
## (la bulle du tutoriel peut changer pendant l'animation ou l'affichage).
var _drop: float = 0.0
var _rest_y: float = 0.0
var _leaving: bool = false
var _top_px: float = -1.0
var _held: bool = false
var _hold_reasons: Dictionary = {}
var _avoid: Callable = Callable()
var _current: Dictionary = {}
var _start_queued: bool = false


func _ready() -> void:
	layer = 25
	super._ready()


## Haut de la zone libre, en pixels du viewport (ex. hud.top_reserved_px()). Négatif = automatique.
func set_top_px(px: float) -> void:
	_top_px = px
	_place()


func show_objective(obj: Dictionary, reward: int) -> void:
	_push({"over": "OBJECTIF ATTEINT", "text": String(obj.get("title", "")), "reward": reward, "kind": "objective"})


func show_unlock(feature: String) -> void:
	var n: String = ObjectiveCatalog.feature_name(feature)
	_push({"over": "NOUVEAU", "text": "Débloqué : " + n, "names": [n], "reward": 0, "kind": "unlock"})


func show_tier(tier: int) -> void:
	_push({"over": "PALIER %d ATTEINT" % tier, "text": ("%s · %d étoile%s" % [ObjectiveCatalog.tier_name(tier), tier, "s" if tier > 1 else ""]) if tier <= ObjectiveCatalog.MAX_STARS
			else "%s · 5 étoiles, rang %d" % [ObjectiveCatalog.tier_name(tier), ObjectiveCatalog.rank_of(tier)],
		"reward": 0, "kind": "tier"})


## Annonce libre (titre en petites capitales, texte, montant facultatif).
func show_message(over: String, text: String, reward: int = 0) -> void:
	_push({"over": over, "text": text, "reward": reward, "kind": "message"})


## Nombre d'annonces en attente ou affichée (avant regroupement).
func queued() -> int:
	return _queue.size() + (1 if _busy else 0)


## Bandeau affiché (pixels du viewport), Rect2() s'il n'y en a pas : la bulle du tutoriel l'évite.
func panel_rect_px() -> Rect2:
	if _panel == null or not _panel.visible or not _busy:
		return Rect2()
	return Rect2(root.position + _panel.position * root.scale, _panel.size * root.scale)


## Retient la file (bilan du soir ouvert, étape « monde » du tutoriel…) : l'annonce en cours s'efface et
## reviendra ensuite. Plusieurs raisons peuvent retenir la file en même temps (reason).
func set_held(held: bool, reason: String = "report") -> void:
	var was: bool = _held
	if held:
		_hold_reasons[reason] = true
	else:
		_hold_reasons.erase(reason)
	_held = not _hold_reasons.is_empty()
	if _held == was:
		return
	if _held:
		if _busy and _current.size() > 0:
			_queue.push_front(_current)
		_current = {}
		if _tween != null and _tween.is_valid():
			_tween.kill()
		if _panel != null:
			_panel.visible = false
		_busy = false
	else:
		_schedule()


## Efface tout de suite l'annonce en cours (déjà vue) sans la remettre en file.
func hurry() -> void:
	if not _busy:
		return
	_current = {}
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _panel != null:
		_panel.visible = false
	_busy = false
	_schedule()


func is_held() -> bool:
	return _held


## Regroupe les annonces de même nature en attente : objectifs (montants additionnés), déblocages.
static func merge(items: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var objs: Array[Dictionary] = []
	var unlocks: Array[String] = []
	var first_obj: int = -1
	var first_unlock: int = -1
	for it: Dictionary in items:
		match String(it["kind"]):
			"objective":
				if first_obj < 0:
					first_obj = out.size()
					out.append({})
				objs.append(it)
			"unlock":
				if first_unlock < 0:
					first_unlock = out.size()
					out.append({})
				for n: String in (it.get("names", [String(it["text"])]) as Array):
					unlocks.append(n)
			_:
				out.append(it)
	if first_obj >= 0:
		if objs.size() == 1:
			out[first_obj] = objs[0]
		else:
			var total: int = 0
			var titles: PackedStringArray = PackedStringArray()
			for o: Dictionary in objs:
				total += int(o["reward"])
				for t: String in (o.get("titles", [String(o["text"])]) as Array):
					titles.append(t)
			var txt: String = " · ".join(titles.slice(0, 2)) + (" …" if titles.size() > 2 else "")
			out[first_obj] = {"over": "%d OBJECTIFS ATTEINTS" % titles.size(), "text": txt, "reward": total,
				"kind": "objective", "titles": Array(titles)}
	if first_unlock >= 0:
		if unlocks.size() == 1:
			out[first_unlock] = {"over": "NOUVEAU", "text": "Débloqué : " + unlocks[0], "names": unlocks,
				"reward": 0, "kind": "unlock"}
		else:
			out[first_unlock] = {"over": "NOUVEAUTÉS", "text": "Débloqué : " + ", ".join(PackedStringArray(unlocks)),
				"reward": 0, "kind": "unlock", "names": unlocks}
	return out


func is_showing() -> bool:
	return _busy


func _push(item: Dictionary) -> void:
	_queue.append(item)
	_schedule()


## Démarre l'annonce suivante à la fin de l'image : celles qui arrivent ensemble sont regroupées.
func _schedule() -> void:
	if _busy or _held or _start_queued:
		return
	if not is_inside_tree():
		_next()
		return
	_start_queued = true
	_next.call_deferred()


func _build_content(_c: bool) -> void:
	_panel = PanelContainer.new()
	_panel.theme_type_variation = "ToastPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.gui_input.connect(_on_input)
	_panel.visible = false
	_panel.clip_contents = false
	root.add_child(_panel)
	var h: HBoxContainer = make_hbox(12)
	_panel.add_child(h)
	_medal = Medal.new()
	h.add_child(_medal)
	var v: VBoxContainer = make_vbox(-1)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_over = make_label("", "ToastTitle")
	v.add_child(_over)
	_text = make_label("", "ToastText")
	v.add_child(_text)
	_reward = make_hbox(5)
	var coin: HudIcon = HudIcon.new(HudIcon.Kind.COIN, 22.0)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_reward.add_child(coin)
	_reward_label = make_label("", "ToastReward")
	_reward.add_child(_reward_label)
	_reward.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_reward)
	_shine = Shine.new()
	_panel.add_child(_shine)


func _top_limit() -> float:
	var sr: Rect2 = safe_rect()
	var top: float = sr.position.y + 8.0
	if _top_px >= 0.0 and root.scale.y > 0.0:
		return maxf(top, (_top_px - root.position.y) / root.scale.y + 4.0)
	var hud: Node = get_tree().get_first_node_in_group("altitude_hud") if is_inside_tree() else null
	if hud != null and hud.has_method("top_reserved_px") and root.scale.y > 0.0:
		return maxf(top, float(hud.call("top_reserved_px")) / root.scale.y + 4.0)
	return top


func _rest_pos() -> Vector2:
	var sr: Rect2 = safe_rect()
	var pos: Vector2 = Vector2(sr.position.x + (sr.size.x - _panel.size.x) * 0.5, _top_limit())
	# Zone à éviter (bulle du tutoriel) : le bandeau se range dessous, la bulle ne bouge jamais sous
	# le doigt du joueur.
	if _avoid.is_valid() and root.scale.y > 0.0:
		var v: Variant = _avoid.call()
		if v is Rect2 and (v as Rect2).size.y > 0.0:
			var a: Rect2 = vp_to_pt(v as Rect2)
			if a.intersects(Rect2(pos, _panel.size).grow(4.0)):
				pos.y = a.end.y + 8.0
	return pos


## Le bandeau glisse vers sa place si la zone à éviter change pendant qu'il est affiché.
func _process(delta: float) -> void:
	super._process(delta)
	if not _busy or _panel == null or not _panel.visible or _leaving:
		return
	var y: float = _rest_pos().y
	if absf(_rest_y - y) > 0.5:
		_rest_y = lerpf(_rest_y, y, 1.0 - exp(-12.0 * delta))
	_panel.position.y = _rest_y + _drop


## Zone à éviter : func() -> Rect2 en pixels du viewport (Rect2() = rien), ex. la bulle du tutoriel.
func set_avoid_provider(fn: Callable) -> void:
	_avoid = fn


func _place() -> void:
	if _panel == null:
		return
	var sr: Rect2 = safe_rect()
	var max_w: float = minf(sr.size.x - 20.0, 440.0)
	_panel.custom_minimum_size.x = 0.0
	_panel.size = Vector2.ZERO
	var want: Vector2 = _panel.get_combined_minimum_size()
	_panel.size = Vector2(clampf(want.x, minf(280.0, max_w), max_w), maxf(want.y, 56.0))
	if _tween == null or not _tween.is_running():
		_panel.position = _rest_pos()
		_rest_y = _panel.position.y


func _next() -> void:
	_start_queued = false
	if _queue.is_empty() or _panel == null or _held:
		_busy = false
		return
	_busy = true
	_queue = merge(_queue)
	var item: Dictionary = _queue.pop_front()
	_current = item
	_over.text = String(item["over"])
	var sr: Rect2 = safe_rect()
	var max_text: float = minf(sr.size.x - 20.0, 440.0) - 28.0 - 52.0 - 12.0 \
			- (110.0 if int(item["reward"]) > 0 else 0.0)
	_text.text = AltitudeTheme.wrap_text(String(item["text"]), _text.get_theme_font("font"),
			_text.get_theme_font_size("font_size"), maxf(max_text, 80.0))
	_reward.visible = int(item["reward"]) > 0
	_reward_label.text = "+" + Hud.format_thousands(int(item["reward"]))
	_medal.kind = String(item["kind"])
	_panel.visible = true
	_place()
	var rest: Vector2 = _rest_pos()
	_leaving = false
	_rest_y = rest.y
	_drop = -40.0
	_panel.pivot_offset = _panel.size * 0.5
	_panel.position = rest - Vector2(0.0, 40.0)
	_panel.modulate.a = 0.0
	_panel.scale = Vector2(0.92, 0.92)
	_medal.burst = 0.0
	_shine.t = 0.0
	if not is_inside_tree():
		_panel.position = rest
		_drop = 0.0
		_panel.modulate.a = 1.0
		_panel.scale = Vector2.ONE
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "_drop", 0.0, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.2)
	_tween.tween_property(_panel, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_medal, "burst", 1.0, 0.9).set_delay(0.15).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_shine, "t", 1.0, 0.85).set_delay(0.3).set_trans(Tween.TRANS_SINE)
	_tween.chain().tween_interval(hold_time)
	_tween.chain().tween_callback(_dismiss)


func _dismiss() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_current = {}
	_leaving = true
	if not is_inside_tree():
		_panel.visible = false
		_next()
		return
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_panel, "position:y", _panel.position.y - 30.0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(_panel, "modulate:a", 0.0, 0.22)
	_tween.chain().tween_callback(func() -> void:
		_panel.visible = false
		_busy = false
		_schedule())


## Toucher le bandeau le fait partir tout de suite.
func _on_input(event: InputEvent) -> void:
	var released: bool = false
	if event is InputEventMouseButton:
		released = (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch:
		released = not (event as InputEventScreenTouch).pressed
	if released and _busy:
		_dismiss()


## Médaille de laiton sur ruban rouge alpin (étoile / cadenas ouvert), avec éclats qui s'écartent.
class Medal extends Control:
	var kind: String = "objective":
		set(v):
			kind = v
			queue_redraw()
	var burst: float = 1.0:
		set(v):
			burst = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(46.0, 46.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 2.0
		# Éclats : 8 petites étoiles à 4 branches qui s'écartent puis s'effacent.
		if burst > 0.0 and burst < 1.0:
			var a: float = 1.0 - burst
			for i: int in 8:
				var ang: float = TAU * float(i) / 8.0 + 0.3
				var d: float = r + 4.0 + burst * 16.0
				_spark(c + Vector2(cos(ang), sin(ang)) * d, 2.5 + 2.0 * (1.0 - burst), Color(AltitudeTheme.BRASS_LIGHT, a))
		c.y -= 3.0
		r -= 3.0
		# Ruban : deux pans rouges en V sous la médaille, liseré crème.
		var red: Color = AltitudeTheme.ALPINE_RED
		for sgn: float in [-1.0, 1.0]:
			var tail: PackedVector2Array = PackedVector2Array([
				c + Vector2(sgn * r * 0.15, 0.0), c + Vector2(sgn * r * 0.85, r * 0.2),
				c + Vector2(sgn * r * 0.95, r * 1.55), c + Vector2(sgn * r * 0.62, r * 1.3),
				c + Vector2(sgn * r * 0.35, r * 1.6)])
			draw_colored_polygon(tail, red.darkened(0.12 if sgn > 0.0 else 0.0))
			draw_line(c + Vector2(sgn * r * 0.5, r * 0.15), c + Vector2(sgn * r * 0.63, r * 1.4), Color(AltitudeTheme.CREAM, 0.7), 1.2, true)
		draw_circle(c, r, AltitudeTheme.BRASS_DARK, true, -1.0, true)
		draw_circle(c, r - 2.5, AltitudeTheme.BRASS, true, -1.0, true)
		draw_circle(c + Vector2(-r * 0.25, -r * 0.3), r * 0.45, Color(1, 1, 1, 0.18), true, -1.0, true)
		draw_arc(c, r - 2.5, 0.0, TAU, 40, AltitudeTheme.BRASS_LIGHT, 1.2, true)
		var ink: Color = AltitudeTheme.SLATE
		if kind == "unlock":
			# Cadenas ouvert.
			var body: Rect2 = Rect2(c.x - r * 0.4, c.y - r * 0.05, r * 0.8, r * 0.6)
			draw_rect(body, ink, true)
			draw_arc(c + Vector2(r * 0.12, -r * 0.1), r * 0.28, PI, TAU * 0.98, 16, ink, 2.6, true)
		elif kind == "tier" or kind == "objective":
			_star(c, r * 0.55, ink)
		else:
			_star(c, r * 0.5, ink)

	func _star(c: Vector2, r: float, col: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in 10:
			var ang: float = -PI * 0.5 + PI * float(i) / 5.0
			var rr: float = r if i % 2 == 0 else r * 0.45
			pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
		draw_colored_polygon(pts, col)

	func _spark(p: Vector2, s: float, col: Color) -> void:
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s * 1.6), p + Vector2(s * 0.4, 0),
				p + Vector2(0, s * 1.6), p + Vector2(-s * 0.4, 0)]), col)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 1.6, 0), p + Vector2(0, s * 0.4),
				p + Vector2(s * 1.6, 0), p + Vector2(0, -s * 0.4)]), col)


## Reflet doré oblique qui traverse le bandeau (t de 0 à 1).
class Shine extends Control:
	var t: float = 1.0:
		set(v):
			t = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func _draw() -> void:
		if t <= 0.0 or t >= 1.0:
			return
		var x: float = lerpf(-60.0, size.x + 60.0, t)
		var w: float = 34.0
		var sk: float = size.y * 0.5
		var a: float = 0.22 * sin(t * PI)
		var pts: PackedVector2Array = PackedVector2Array([
			Vector2(x - w * 0.5 + sk, 3.0), Vector2(x + w * 0.5 + sk, 3.0),
			Vector2(x + w * 0.5 - sk, size.y - 3.0), Vector2(x - w * 0.5 - sk, size.y - 3.0)])
		draw_colored_polygon(pts, Color(AltitudeTheme.BRASS_LIGHT, a))
