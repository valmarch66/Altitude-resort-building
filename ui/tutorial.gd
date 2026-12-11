class_name Tutorial
extends ProgressionSheet
## Tutoriel du premier lancement : 7 bulles courtes, non bloquantes (le jeu reste jouable dessous, les
## touchers traversent la bulle hors de ses boutons), passables à tout moment (« Passer »). Chaque bulle
## peut montrer une cible : un halo laiton pulsé et une flèche vers un bouton (Rect2 écran) ou vers un
## point du monde (Vector2 écran).
##
## Événements attendus (chaînes, via notify) :
##   "tool_selected:<id>" (hud.tool_selected, "" = aucun outil), "built:lift", "built:piste"
##   (construction validée, piste desservie par une remontée), "built:piste_unlinked" (piste construite
##   qui ne part d'aucune remontée : ne compte pas, la bulle l'explique), "speed:0".."speed:3" (hud.speed_selected), "objectives_opened", "next".
## Le tutoriel garde les faits du jeu (outil ouvert, téléski / piste construits, vitesse) et n'avance que
## si l'étape COURANTE est satisfaite ; il enchaîne ensuite les étapes déjà faites. Si le joueur fait
## autre chose (mauvais outil, outil refermé), la bulle se reformule (texte et cible « alt ») sans casser.
##
## Cibles demandées au fournisseur (set_target_provider) : "tool:lifts", "tool:pistes", "hud:speed",
## "hud:objectives", "world:lift_spot" (pied de pente près du village), "world:lift_top" (sommet du
## premier téléski). Le fournisseur renvoie un Rect2 (pixels du viewport), un Vector2 (point, pixels du
## viewport) ou null (pas de cible : bulle seule, centrée).
## Zone libre (set_zone_provider) : func() -> {"top": px, "bottom": px} (pixels du viewport) : bas du HUD
## du haut et des bandeaux, haut de la barre de construction et de ses messages. La bulle y reste
## toujours ; pour une cible « monde », elle se cale en haut de la zone (ou en bas si la cible y est).
##
## Sauvegarde « tutoriel fini » : save_path (ConfigFile) ; "" pour ne rien écrire (tests).

signal step_changed(index: int, id: String)
signal finished(skipped: bool)

const STEPS: Array[Dictionary] = [
	{"id": "welcome", "title": "LA VALLÉE EST À TOI",
		"text": "Objectif : une station cinq étoiles. Une route, quelques chalets, de la neige jusqu'aux sommets : première étape, une remontée.",
		"target": "", "button": "Commencer"},
	{"id": "open_lifts", "title": "REMONTÉES",
		"text": "Touche « Remontées » en bas de l'écran.",
		"target": "tool:lifts",
		"alt": "Ce n'est pas le bon outil : « Remontées », en bas."},
	{"id": "place_lift", "title": "LE PREMIER TÉLÉSKI",
		"text": "Pose la gare du bas près du village, puis celle du haut. La gare de départ va au pied de la pente, l'arrivée plus haut ; valide avec « Construire ».",
		"target": "world:lift_spot", "need_tool": "lifts",
		"alt": "Le téléski d'abord : rouvre « Remontées ».", "alt_target": "tool:lifts"},
	{"id": "open_pistes", "title": "TÉLÉSKI EN SERVICE",
		"text": "Touche « Pistes » : il faut une descente.",
		"target": "tool:pistes"},
	{"id": "draw_piste", "title": "LA PREMIÈRE PISTE",
		"text": "Touche le cercle doré en haut du téléski. La piste se trace jusqu'en bas ; choisis d'abord une couleur (la verte pour les débutants), ou glisse le doigt depuis le cercle pour la dessiner toi-même.",
		"unlinked": "Fais partir la piste du haut du téléski. Celle-ci ne part pas de la gare d'arrivée : personne n'y accède.",
		"target": "world:lift_top", "need_tool": "pistes",
		"alt": "Rouvre « Pistes ».", "alt_target": "tool:pistes"},
	{"id": "speed", "title": "OUVERTURE",
		"text": "Lance l'horloge. Les remontées ouvrent à 8 h 30, les premiers skieurs arrivent.",
		"target": "hud:speed"},
	{"id": "objectives", "title": "LE CAHIER DES CHARGES",
		"text": "La liste des objectifs est ici. Chaque palier rempli vaut une étoile à la station.",
		"target": "hud:objectives", "button": "Fermer"},
]
const BUBBLE_MAX_W: float = 330.0
const GAP: float = 16.0
## Cible « monde » : marge libre (pt) entre la bulle et le point à toucher (anneau pulsé compris).
const WORLD_CLEAR: float = 44.0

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
var _zone_provider: Callable = Callable()
var _world_side: int = 0           ## cible « monde » : 0 bulle en haut de la zone libre, 1 en bas
var _place_key: String = ""
var _more: Button                  ## étape 15 : ⓘ, déplie le texte complet (la bulle montre une phrase)
var _expanded: bool = false
var _shown_off: int = -1           ## dernier affichage : 0 texte normal, 1 reformulé (alt)
## Faits du jeu, tenus à jour par notify().
var _tool: String = ""
var _has_lift: bool = false
var _has_piste: bool = false
var _unlinked_piste: bool = false  ## dernière piste construite sans remontée à son départ
var _speed: int = 1


func _ready() -> void:
	layer = 30
	super._ready()
	if save_path != "" and was_completed(save_path):
		_done = true


## Fournisseur de cibles : func(target_id: String) -> Variant (Rect2 | Vector2 | null), en pixels du viewport.
func set_target_provider(fn: Callable) -> void:
	_provider = fn


## Faits de départ (partie rechargée : téléski / piste déjà construits).
func set_facts(has_lift: bool, has_piste: bool) -> void:
	_has_lift = _has_lift or has_lift
	_has_piste = _has_piste or has_piste


## Zone libre pour la bulle : func() -> Dictionary {"top": px, "bottom": px} en pixels du viewport.
func set_zone_provider(fn: Callable) -> void:
	_zone_provider = fn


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


## Transmet un événement de jeu. Renvoie vrai si le tutoriel a avancé. On n'avance que si l'étape
## courante est satisfaite (puis on passe les étapes déjà faites) ; sinon la bulle se reformule au besoin.
func notify(event: String) -> bool:
	_learn(event)
	if not is_running():
		return false
	if _satisfied(_step, event):
		var i: int = _step + 1
		while i < STEPS.size() and _satisfied(i, ""):
			i += 1
		_go(i)
		return true
	if _bubble != null and _bubble.visible and _off_track_state() != _shown_off:
		_show_step(false)
	return false


func _learn(event: String) -> void:
	if event.begins_with("tool_selected:"):
		_tool = event.substr(14)
	elif event == "built:lift":
		_has_lift = true
	elif event == "built:piste":
		_has_piste = true
		_unlinked_piste = false
	elif event == "built:piste_unlinked":
		_unlinked_piste = true
	elif event.begins_with("speed:"):
		_speed = int(event.substr(6))


## Vrai si l'étape i est faite, d'après les faits du jeu et l'événement qui vient d'arriver.
func _satisfied(i: int, event: String) -> bool:
	match String(STEPS[i]["id"]):
		"welcome":
			# Lire puis « C'est parti », ou se lancer directement en ouvrant un outil.
			return event == "next" or (event.begins_with("tool_selected:") and _tool != "")
		"open_lifts":
			return _tool == "lifts" or _has_lift
		"place_lift":
			return _has_lift
		"open_pistes":
			return _tool == "pistes" or _has_piste
		"draw_piste":
			return _has_piste
		"speed":
			return _speed >= 2
		"objectives":
			return event == "next" or event == "objectives_opened"
	return false


## 1 si le joueur s'écarte de l'étape (mauvais outil, outil refermé) : la bulle montre son texte « alt ».
func _off_track_state() -> int:
	if _step < 0 or _step >= STEPS.size():
		return 0
	var s: Dictionary = STEPS[_step]
	if _unlinked_piste and s.has("unlinked"):
		return 2
	if not s.has("alt"):
		return 0
	if s.has("need_tool"):
		return 1 if _tool != String(s["need_tool"]) else 0
	# Étape « ouvre tel outil » : un autre outil est ouvert.
	var want: String = String(s["target"]).trim_prefix("tool:")
	return 1 if _tool != "" and _tool != want else 0


func is_off_track() -> bool:
	return _off_track_state() != 0


## Texte affiché par la bulle (tests, contrôle qualité).
func bubble_text() -> String:
	return _text.text.replace("\n", " ") if _text != null else ""


func bubble_rect_px() -> Rect2:
	if _bubble == null or not _bubble.visible:
		return Rect2()
	return Rect2(root.position + _bubble.position * root.scale, _bubble.size * root.scale)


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
	_expanded = false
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
	# Les touchers traversent la bulle (sauf ses boutons) : on peut toucher / tracer la carte dessous.
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.visible = false
	root.add_child(_bubble)
	var v: VBoxContainer = make_vbox(2)
	_bubble.add_child(v)
	# En-tête compact : TITRE · 3/7 · Passer (une seule ligne, la bulle reste basse).
	var th: HBoxContainer = make_hbox(6)
	_title = make_label("", "BubbleTitle")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	th.add_child(_title)
	_counter = make_label("", "BubbleTitle", HORIZONTAL_ALIGNMENT_RIGHT)
	_counter.modulate.a = 0.6
	th.add_child(_counter)
	_skip = make_button("Passer", "SkipButton")   # cible ≥ 44 pt (bible graphique)
	_skip.name = "SkipButton"
	_skip.pressed.connect(skip)
	th.add_child(_skip)
	v.add_child(th)
	# Texte (une phrase) et ⓘ à droite : le reste du texte se déplie au toucher.
	var tr: HBoxContainer = make_hbox(4)
	_text = make_label("", "BubbleLabel")
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.add_child(_text)
	_more = make_button("", "SkipButton")
	_more.name = "MoreButton"
	_more.tooltip_text = "Plus de détails"
	_more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var mi: BuildIcon = BuildIcon.new(BuildIcon.Kind.HINT, 20.0)
	mi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mi.position = Vector2(12.0, 12.0)
	_more.add_child(mi)
	_more.pressed.connect(func() -> void:
		_expanded = not _expanded
		_show_step(false))
	tr.add_child(_more)
	v.add_child(tr)
	var bh: HBoxContainer = make_hbox(8, BoxContainer.ALIGNMENT_END)
	_next = make_button("", "BrassButton")
	_next.name = "NextButton"
	_next.pressed.connect(func() -> void: notify("next"))
	bh.add_child(_next)
	bh.name = "ButtonRow"
	v.add_child(bh)
	if is_running():
		_show_step()


func _bubble_w() -> float:
	return minf(safe_rect().size.x - 24.0, BUBBLE_MAX_W)


func _show_step(animate: bool = true) -> void:
	if _bubble == null or _step < 0:
		return
	var s: Dictionary = STEPS[_step]
	_shown_off = _off_track_state()
	_title.text = String(s["title"])
	_counter.text = "%d/%d" % [_step + 1, STEPS.size()]
	var sb: StyleBox = root.theme.get_stylebox("panel", "BubblePanel")
	var inner: float = _bubble_w() - sb.content_margin_left - sb.content_margin_right
	var txt: String = String(s["text"])
	if _shown_off == 1:
		txt = String(s["alt"])
	elif _shown_off == 2:
		txt = String(s["unlinked"])
	# Étape 15 : une phrase ; le reste derrière ⓘ.
	var short: String = BuildBar.short_text(txt)
	_more.visible = short != txt
	if not _expanded:
		txt = short
	_text.text = AltitudeTheme.wrap_text(txt, _text.get_theme_font("font"),
			_text.get_theme_font_size("font_size"), inner - (TOUCH_MIN + 4.0 if _more.visible else 0.0))
	_text.visible = true
	_next.visible = s.has("button")
	(_next.get_parent() as Control).visible = s.has("button")
	_next.text = String(s.get("button", ""))
	_skip.visible = _step < STEPS.size() - 1
	_bubble.visible = true
	_overlay.visible = true
	_overlay.modulate.a = 1.0
	_world_side = 0
	_update_target()
	_place()
	if not animate:
		return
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


func _target_id() -> String:
	if _step < 0 or _step >= STEPS.size():
		return ""
	var s: Dictionary = STEPS[_step]
	if _off_track_state() == 1 and s.has("alt_target"):
		return String(s["alt_target"])
	return String(s["target"])


func _update_target() -> void:
	_target_kind = 0
	var id: String = _target_id()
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


## Zone libre (pt) : [haut, bas], entre le HUD du haut (et les bandeaux) et la barre de construction.
func zone_pt() -> Vector2:
	var sr: Rect2 = safe_rect()
	var top: float = sr.position.y + 8.0
	var bottom: float = sr.end.y - 8.0
	if _zone_provider.is_valid() and root.scale.y > 0.0:
		var z: Variant = _zone_provider.call()
		if z is Dictionary:
			var d: Dictionary = z
			if d.has("top"):
				top = maxf(top, (float(d["top"]) - root.position.y) / root.scale.y + 6.0)
			if d.has("bottom"):
				bottom = minf(bottom, (float(d["bottom"]) - root.position.y) / root.scale.y - 6.0)
	return Vector2(top, bottom)


func _place() -> void:
	if _bubble == null or not _bubble.visible:
		return
	var sr: Rect2 = safe_rect()
	var zone: Vector2 = zone_pt()
	_overlay.position = Vector2.ZERO
	_overlay.size = root.size
	(_text.get_parent() as Control).visible = true
	_text.visible = true   # taille mesurée avec le texte (la bulle réduite est décidée plus bas)
	_bubble.size = Vector2.ZERO
	var bs: Vector2 = _bubble.get_combined_minimum_size()
	bs.x = _bubble_w()
	_bubble.size = bs
	var pos: Vector2 = Vector2(sr.position.x + (sr.size.x - bs.x) * 0.5, 0.0)
	var arrow_up: bool = false
	var lo: float = zone.x                       # plus haut possible
	var hi: float = maxf(zone.x, zone.y - bs.y)  # plus bas possible
	if _target_kind == 0:
		pos.y = clampf(sr.position.y + sr.size.y * 0.42 - bs.y * 0.5, lo, hi)
	elif _target_kind == 1:
		var c: Vector2 = _target_center()
		pos.x = clampf(c.x - bs.x * 0.5, sr.position.x + 12.0, sr.end.x - 12.0 - bs.x)
		if c.y > sr.position.y + sr.size.y * 0.5:
			pos.y = clampf(_target_rect.position.y - GAP - bs.y, lo, hi)   # au-dessus de la cible
		else:
			pos.y = clampf(_target_rect.end.y + GAP, lo, hi)               # en dessous
			arrow_up = true
	else:
		# Cible « monde » : la bulle ne se pose jamais sur la zone d'action. En haut de la zone libre
		# (sous le HUD et les bandeaux) si le point est assez bas, sinon en bas (au-dessus de la barre).
		var p: Vector2 = _target_point
		var clear_top: bool = p.y > lo + bs.y + WORLD_CLEAR
		var clear_bottom: bool = p.y < hi - WORLD_CLEAR
		# En haut de préférence : le geste (tracé vers le village, second point) se fait vers le bas
		# ou au milieu ; en bas seulement si la cible est collée au HUD du haut.
		var down: bool = String(STEPS[_step].get("action", "")) == "down"
		var compact: bool = false
		if clear_top:
			_world_side = 0
		elif down:
			# Le geste descend depuis la cible : jamais de bulle en dessous. Bulle réduite à son
			# en-tête, en haut (le texte a déjà été lu ; « Passer » reste accessible).
			_world_side = 0
			compact = true
		elif clear_bottom:
			_world_side = 1
		else:
			_world_side = 0 if p.y - (lo + bs.y) > hi - p.y else 1
		if compact:
			# Hauteur retirée calculée à la main : la taille minimale mise en cache ne suit pas
			# toujours tout de suite un changement de visibilité.
			bs.y -= (_text.get_parent() as Control).get_combined_minimum_size().y + 2.0
			(_text.get_parent() as Control).visible = false
			_bubble.size = bs
			hi = maxf(zone.x, zone.y - bs.y)
		pos.y = lo if _world_side == 0 else hi
		arrow_up = _world_side == 1
	pos.y = clampf(pos.y, sr.position.y + 4.0, maxf(sr.position.y + 4.0, sr.end.y - 4.0 - bs.y))
	_bubble.position = pos
	_bubble.pivot_offset = bs * 0.5
	_overlay.kind = _target_kind
	_overlay.target_rect = _target_rect.grow(4.0)
	_overlay.target_point = _target_point
	_overlay.bubble_rect = Rect2(pos, bs)
	_overlay.arrow_up = arrow_up
	_overlay.queue_redraw()


## La cible et la zone libre peuvent bouger (caméra, bandeau, barre) : on les relit à chaque image.
func _process(delta: float) -> void:
	if not is_running() or _overlay == null:
		return
	_time += delta
	_overlay.time = _time
	_update_target()
	var z: Vector2 = zone_pt()
	var key: String = "%d|%s|%s|%s" % [_target_kind, _target_rect, _target_point.round(), z.round()]
	if key != _place_key:
		_place_key = key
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
		draw_polyline(PackedVector2Array([Vector2(ax - 10.0, base_y), tip, Vector2(ax + 10.0, base_y)]), AltitudeTheme.ALPINE_RED, 2.0, true)

	func _round_rect(r: Rect2, col: Color, w: float) -> void:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = col
		sb.set_border_width_all(int(ceil(w)))
		sb.set_corner_radius_all(14)
		sb.anti_aliasing = true
		draw_style_box(sb, r)
