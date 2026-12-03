class_name ObjectivesPanel
extends ProgressionSheet
## Feuille « Objectifs » (portrait d'abord) : palier d'étoiles en cours, objectif principal en grand
## avec barre de progression et récompense, puis 2 objectifs secondaires. Fermeture : bouton ✕ ou
## toucher hors de la feuille.
##
## Branchement : panel.bind(progression) ; hud.objectives_pressed → panel.toggle().
## Le panneau se met à jour seul sur les signaux de Progression ; appeler refresh() après evaluate()
## pour les barres de progression si le panneau est ouvert (ou laisser refresh_interval le faire).

## Rafraîchissement automatique (s) quand le panneau est ouvert ; 0 = jamais.
var refresh_interval: float = 0.5

var progression: Progression
var _since: float = 0.0
var _last_key: String = ""


func _ready() -> void:
	layer = 20
	super._ready()


func bind(p: Progression) -> void:
	if progression != null:
		for s: Array in [[progression.objective_completed, _on_changed2], [progression.objective_started, _on_changed1]]:
			if (s[0] as Signal).is_connected(s[1] as Callable):
				(s[0] as Signal).disconnect(s[1] as Callable)
	progression = p
	if p != null:
		p.objective_completed.connect(_on_changed2)
		p.objective_started.connect(_on_changed1)
	refresh()


func open() -> void:
	refresh()
	open_sheet()


func close() -> void:
	close_sheet()


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func _on_changed1(_o: Dictionary) -> void:
	if is_open():
		refresh()


func _on_changed2(_o: Dictionary, _r: int) -> void:
	if is_open():
		refresh()


func _process(delta: float) -> void:
	super._process(delta)
	if is_open() and refresh_interval > 0.0:
		_since += delta
		if _since >= refresh_interval:
			_since = 0.0
			# Ne reconstruire que si quelque chose a changé (un bouton pressé n'est pas remplacé sous le doigt).
			if _state_key() != _last_key:
				refresh()


func _build_content(_c: bool) -> void:
	_make_sheet()
	refresh()


## Reconstruit le contenu à partir de la progression (peu de nœuds : rapide).
func refresh() -> void:
	if _content == null:
		return
	_last_key = _state_key()
	var keep_scroll: int = _scroll.scroll_vertical
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var w: float = sheet_inner_width()
	var p: Progression = progression if progression != null else Progression.new()
	var t: int = p.current_tier()
	var finished: bool = p.is_finished()

	# En-tête : fanion, palier, bouton fermer.
	var head: HBoxContainer = make_hbox(10)
	var flag: HudIcon = HudIcon.new(HudIcon.Kind.FLAG, 26.0)
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(flag)
	var hv: VBoxContainer = make_vbox(-2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(make_label("OBJECTIFS · PALIER %d SUR %d" % [t, ObjectiveCatalog.tier_count()], "OverLabel"))
	hv.add_child(make_label(ObjectiveCatalog.tier_name(t), "SheetTitle"))
	head.add_child(hv)
	var close_b: Button = make_close_button()
	close_b.name = "CloseButton"
	close_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(close)
	head.add_child(close_b)
	_content.add_child(head)

	# Palier : étoiles gagnées + avancement du palier.
	var tier_box: PanelContainer = PanelContainer.new()
	tier_box.theme_type_variation = "SoftPanel"
	var tv: VBoxContainer = make_vbox(6)
	tier_box.add_child(tv)
	var tr: HBoxContainer = make_hbox(10)
	tr.add_child(make_stars(p.tier(), 20.0))
	var tp: Vector2i = p.tier_progress()
	var tl: Label = make_label("Palier terminé" if finished else "%d / %d objectifs" % [tp.x, tp.y], "SoftLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.add_child(tl)
	tv.add_child(tr)
	var tbar: ProgressBarPt = ProgressBarPt.new(6.0)
	tbar.ratio = 1.0 if finished else (float(tp.x) / float(maxi(1, tp.y)))
	tv.add_child(tbar)
	tv.add_child(make_wrapped(ObjectiveCatalog.tier_goal(t), "SoftLabel", w - 24.0))
	_content.add_child(tier_box)

	if finished:
		var card: PanelContainer = PanelContainer.new()
		card.theme_type_variation = "CardPanel"
		var cv: VBoxContainer = make_vbox(6)
		card.add_child(cv)
		cv.add_child(make_label("Station de légende !", "BigLabel"))
		cv.add_child(make_wrapped("Tous les objectifs sont remplis. Continue à faire grandir ton domaine librement.", "BodyLabel", w - 28.0))
		_content.add_child(card)
		_place_sheet()
		return

	var actives: Array[Dictionary] = p.active_objectives()
	_content.add_child(_main_card(p, actives[0], w))
	if actives.size() > 1:
		_content.add_child(make_label("ENSUITE", "OverLabel"))
		for i: int in range(1, actives.size()):
			_content.add_child(_secondary_row(p, actives[i], w))
	_place_sheet()
	_scroll.scroll_vertical = keep_scroll


func _main_card(p: Progression, o: Dictionary, w: float) -> PanelContainer:
	var id: String = String(o["id"])
	var card: PanelContainer = PanelContainer.new()
	card.name = "MainCard"
	card.theme_type_variation = "CardPanel"
	var v: VBoxContainer = make_vbox(6)
	card.add_child(v)
	v.add_child(make_label("OBJECTIF PRINCIPAL", "OverLabel"))
	v.add_child(make_wrapped(String(o["title"]), "BigLabel", w - 28.0))
	v.add_child(make_wrapped(String(o["desc"]), "BodyLabel", w - 28.0))
	var pr: Vector2i = p.progress_of(id)
	var ph: HBoxContainer = make_hbox(10)
	var bar: ProgressBarPt = ProgressBarPt.new(10.0)
	bar.ratio = p.progress_ratio(id)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ph.add_child(bar)
	ph.add_child(make_label(_progress_text(o, pr), "StrongLabel"))
	v.add_child(ph)
	var rh: HBoxContainer = make_hbox(8)
	rh.add_child(make_label("Récompense", "SoftLabel"))
	rh.add_child(make_reward(int(o["reward"])))
	var unlocks: Array = o["unlocks"]
	v.add_child(rh)
	if not unlocks.is_empty():
		var names: PackedStringArray = PackedStringArray()
		for f: Variant in unlocks:
			names.append(ObjectiveCatalog.feature_name(String(f)))
		v.add_child(make_wrapped("Débloque : " + ", ".join(names), "RewardLabel", w - 28.0))
	return card


func _secondary_row(p: Progression, o: Dictionary, w: float) -> PanelContainer:
	var id: String = String(o["id"])
	var row: PanelContainer = PanelContainer.new()
	row.theme_type_variation = "SoftPanel"
	row.custom_minimum_size.y = TOUCH_MIN
	var h: HBoxContainer = make_hbox(10)
	row.add_child(h)
	h.add_child(CheckMark.new(p.is_done(id), 22.0))
	var reward: HBoxContainer = make_reward(int(o["reward"]), "RewardLabel", 15.0)
	var reward_w: float = 15.0 + 4.0 + _text_w("+" + Hud.format_thousands(int(o["reward"])), "RewardLabel")
	var text_w: float = w - 24.0 - 22.0 - 20.0 - reward_w
	var v: VBoxContainer = make_vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pr: Vector2i = p.progress_of(id)
	var title: String = String(o["title"])
	if pr.y > 1:
		title += " · " + _progress_text(o, pr)
	v.add_child(make_wrapped(title, "StrongLabel", text_w))
	v.add_child(make_wrapped(String(o["desc"]), "SoftLabel", text_w))
	h.add_child(v)
	reward.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(reward)
	return row


func _progress_text(o: Dictionary, pr: Vector2i) -> String:
	if String(o["metric"]) == "profit_last_day":
		return "%s / %s" % [Hud.format_thousands(pr.x), Hud.format_thousands(pr.y)]
	if pr.y <= 1:
		return "Fait" if pr.x >= pr.y else "À faire"
	return "%d / %d" % [pr.x, pr.y]


func _text_w(text: String, variation: String) -> float:
	return root.theme.get_font("font", variation).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			root.theme.get_font_size("font_size", variation)).x + 2.0


func _state_key() -> String:
	if progression == null:
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for o: Dictionary in progression.active_objectives():
		parts.append("%s:%s" % [o["id"], progression.progress_of(String(o["id"]))])
	return "|".join(parts) + "#%d" % progression.tier()
