class_name TitleScreen
extends ProgressionSheet
## Écran d'accueil (lot J), par-dessus la scène 3D (la station du joueur, caméra qui tourne lentement) :
## titre ALTITUDE, puis Continuer (partie Carrière), Nouvelle carrière (avec confirmation : n'efface
## jamais sans un second choix explicite), Scénarios (cartes avec médailles), Bac à sable, Réglages.
##
## Branchement (scènes/main.gd) : set_career(existe, résumé) puis show_page("home") ; signaux ci-dessous.

signal continue_pressed
signal new_career_confirmed
signal scenario_selected(id: String, restart: bool)
signal sandbox_selected(restart: bool)

var quality: QualitySettings
var audio: GameAudio
var has_career: bool = false
var career_summary: String = ""
var has_sandbox: bool = false
## Infos des cartes de scénario : id → {"saved": bool, "medals": int} (GameSession.scenario_card).
var cards: Dictionary = {}

var page: String = "home"
var _top: TextureRect
var _bottom: TextureRect
var _title_box: VBoxContainer
var _scroll_page: ScrollContainer
var _page_box: VBoxContainer
var _settings_buttons: Array[Button] = []


func _ready() -> void:
	layer = 60
	close_on_outside = false
	super._ready()
	if is_inside_tree():
		root.modulate.a = 0.0
		var tw: Tween = create_tween()
		tw.tween_property(root, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)


func set_career(exists: bool, summary: String) -> void:
	has_career = exists
	career_summary = summary
	if _page_box != null:
		show_page(page)


func _build_content(_c: bool) -> void:
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_top = _gradient(Color(0.06, 0.09, 0.14, 0.82), Color(0.06, 0.09, 0.14, 0.0))
	_bottom = _gradient(Color(0.06, 0.09, 0.14, 0.0), Color(0.06, 0.09, 0.14, 0.92))
	_title_box = make_vbox(2)
	root.add_child(_title_box)
	var t: Label = make_label("ALTITUDE", "BigLabel", HORIZONTAL_ALIGNMENT_CENTER)
	t.add_theme_font_size_override("font_size", 54)
	t.add_theme_color_override("font_color", AltitudeTheme.SNOW_WHITE)
	t.add_theme_constant_override("shadow_offset_y", 2)
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	_title_box.add_child(t)
	var sub: Label = make_label("RESORT  BUILDER", "CaptionLabel", HORIZONTAL_ALIGNMENT_CENTER)
	sub.add_theme_color_override("font_color", AltitudeTheme.BRASS_LIGHT)
	sub.add_theme_font_size_override("font_size", 14)
	_title_box.add_child(sub)
	_scroll_page = ScrollContainer.new()
	_scroll_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll_page.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(_scroll_page)
	_page_box = make_vbox(10)
	_page_box.alignment = BoxContainer.ALIGNMENT_END
	_page_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_page.add_child(_page_box)
	show_page(page)


func _gradient(a: Color, b: Color) -> TextureRect:
	var g: Gradient = Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	var gt: GradientTexture2D = GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	gt.width = 4
	gt.height = 128
	var r: TextureRect = TextureRect.new()
	r.texture = gt
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(r)
	return r


func _page_width() -> float:
	return minf(safe_rect().size.x - 32.0, 380.0)


func _place() -> void:
	if _scroll_page == null:
		return
	var sr: Rect2 = safe_rect()
	_top.position = Vector2.ZERO
	_top.size = Vector2(root.size.x, root.size.y * 0.42)
	_bottom.position = Vector2(0.0, root.size.y * 0.42)
	_bottom.size = Vector2(root.size.x, root.size.y * 0.58)
	var w: float = _page_width()
	var tm: Vector2 = _title_box.get_combined_minimum_size()
	_title_box.size = Vector2(sr.size.x, tm.y)
	_title_box.position = Vector2(sr.position.x, sr.position.y + sr.size.y * 0.09)
	# Pages secondaires (scénarios, réglages) : le titre s'efface, la liste prend la hauteur de l'écran.
	_title_box.visible = page == "home" or page == "confirm_new"
	var top: float = sr.position.y + (sr.size.y * 0.24 if _title_box.visible else 12.0)
	_scroll_page.position = Vector2(sr.position.x + (sr.size.x - w) * 0.5, top)
	_scroll_page.size = Vector2(w, sr.end.y - 14.0 - top)
	_page_box.custom_minimum_size = Vector2(w, _scroll_page.size.y)


func show_page(p: String) -> void:
	page = p
	if _page_box == null:
		return
	for c: Node in _page_box.get_children():
		_page_box.remove_child(c)
		c.queue_free()
	_settings_buttons.clear()
	match p:
		"scenarios":
			_build_scenarios()
		"settings":
			_build_settings()
		"confirm_new":
			_build_confirm()
		_:
			_build_home()
	_place()
	_scroll_page.scroll_vertical = 0 if p != "scenarios" else 0


func _big_button(text: String, variation: String) -> Button:
	var b: Button = make_button(text, variation, Vector2(0.0, 54.0))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 18)
	return b


func _on_light(text: String, variation: String = "CaptionLabel") -> Label:
	var l: Label = make_label(text, variation, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.82))
	return l


func _build_home() -> void:
	if has_career:
		var cont: Button = _big_button("Continuer", "PrimaryButton")
		cont.name = "ContinueButton"
		cont.pressed.connect(func() -> void: continue_pressed.emit())
		_page_box.add_child(cont)
		if career_summary != "":
			_page_box.add_child(_on_light(career_summary))
	var nc: Button = _big_button("Nouvelle carrière", "Button" if has_career else "PrimaryButton")
	nc.name = "NewCareerButton"
	nc.pressed.connect(func() -> void:
		if has_career:
			show_page("confirm_new")
		else:
			new_career_confirmed.emit())
	_page_box.add_child(nc)
	var row: HBoxContainer = make_hbox(10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_box.add_child(row)
	var sc: Button = _big_button("Scénarios", "Button")
	sc.name = "ScenariosButton"
	sc.pressed.connect(func() -> void: show_page("scenarios"))
	row.add_child(sc)
	var sb: Button = _big_button("Bac à sable", "Button")
	sb.name = "SandboxButton"
	sb.pressed.connect(func() -> void: sandbox_selected.emit(false))
	row.add_child(sb)
	var st: Button = make_button("Réglages", "GhostButton", Vector2(0.0, TOUCH_MIN))
	st.name = "SettingsButton"
	st.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	st.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	st.pressed.connect(func() -> void: show_page("settings"))
	_page_box.add_child(st)


func _header(text: String) -> void:
	var h: HBoxContainer = make_hbox(8)
	var back: Button = make_button("‹  Retour", "GhostButton", Vector2(0.0, TOUCH_MIN))
	back.name = "BackButton"
	back.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	back.pressed.connect(func() -> void: show_page("home"))
	h.add_child(back)
	var l: Label = make_label(text, "SheetTitle", HORIZONTAL_ALIGNMENT_RIGHT)
	l.add_theme_color_override("font_color", AltitudeTheme.SNOW_WHITE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	_page_box.add_child(h)


func _build_scenarios() -> void:
	_header("Scénarios")
	var w: float = _page_width()
	for sid: String in ScenarioRun.ORDER:
		var sp: Dictionary = ScenarioRun.spec_of(sid)
		var info: Dictionary = cards.get(sid, {}) as Dictionary
		var card: PanelContainer = PanelContainer.new()
		card.theme_type_variation = "CardPanel"
		card.name = "Card_" + sid
		var v: VBoxContainer = make_vbox(6)
		card.add_child(v)
		var top: HBoxContainer = make_hbox(6)
		var t: Label = make_label(String(sp["title"]), "StrongLabel")
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(t)
		var got: int = int(info.get("medals", 0))
		for i: int in 3:
			top.add_child(MedalIcon.new(i < got, 18.0))
		v.add_child(top)
		v.add_child(make_wrapped(String(sp["pitch"]), "BodyLabel", w - 40.0))
		var run: ScenarioRun = ScenarioRun.create(sid)
		var facts: String = "Objectif : %s · date limite : %s" % [run.goal_text(), run.deadline_label()]
		v.add_child(make_wrapped(facts, "SoftLabel", w - 40.0))
		v.add_child(make_wrapped(" · ".join(sp["constraints"] as Array), "SoftLabel", w - 40.0))
		var bh: HBoxContainer = make_hbox(8)
		var saved: bool = bool(info.get("saved", false))
		var play: Button = make_button("Reprendre" if saved else "Jouer", "PrimaryButton", Vector2(0.0, TOUCH_MIN))
		play.name = "Play_" + sid
		play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		play.pressed.connect(func() -> void: scenario_selected.emit(sid, false))
		bh.add_child(play)
		if saved:
			var again: Button = make_button("Recommencer", "Button", Vector2(0.0, TOUCH_MIN))
			again.pressed.connect(func() -> void: scenario_selected.emit(sid, true))
			bh.add_child(again)
		v.add_child(bh)
		_page_box.add_child(card)


func _build_settings() -> void:
	_header("Réglages")
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	var v: VBoxContainer = make_vbox(8)
	card.add_child(v)
	_page_box.add_child(card)
	if audio != null:
		var m: Button = make_button("", "Button", Vector2(0.0, TOUCH_MIN))
		m.pressed.connect(func() -> void:
			audio.cycle_music()
			_update_settings())
		v.add_child(m)
		var e: Button = make_button("", "Button", Vector2(0.0, TOUCH_MIN))
		e.pressed.connect(func() -> void:
			audio.cycle_sfx()
			_update_settings())
		v.add_child(e)
		_settings_buttons.append(m)
		_settings_buttons.append(e)
	if quality != null:
		var q: Button = make_button("", "Button", Vector2(0.0, TOUCH_MIN))
		q.pressed.connect(func() -> void:
			quality.cycle_mode()
			_update_settings())
		v.add_child(q)
		_settings_buttons.append(q)
	_update_settings()


func _update_settings() -> void:
	var i: int = 0
	if audio != null and _settings_buttons.size() >= 2:
		_settings_buttons[0].text = "Musique : %s" % GameAudio.percent_label(audio.music_volume)
		_settings_buttons[1].text = "Effets sonores : %s" % GameAudio.percent_label(audio.sfx_volume)
		i = 2
	if quality != null and _settings_buttons.size() > i:
		_settings_buttons[i].text = "Qualité d'image : %s" % QualitySettings.MODE_NAMES[int(quality.mode)]


func _build_confirm() -> void:
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	var v: VBoxContainer = make_vbox(10)
	card.add_child(v)
	v.add_child(make_label("Nouvelle carrière ?", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(make_wrapped("Votre station actuelle sera effacée définitivement : argent, pistes, village et étoiles. "
		+ "Les scénarios et le bac à sable ne sont pas touchés.", "BodyLabel", _page_width() - 40.0, HORIZONTAL_ALIGNMENT_CENTER))
	var ok: Button = make_button("Effacer et recommencer", "Button", Vector2(0.0, TOUCH_MIN))
	ok.name = "ConfirmNewCareer"
	ok.add_theme_color_override("font_color", NEGATIVE)
	ok.pressed.connect(func() -> void: new_career_confirmed.emit())
	v.add_child(ok)
	var cancel: Button = make_button("Garder ma station", "PrimaryButton", Vector2(0.0, TOUCH_MIN))
	cancel.name = "CancelNewCareer"
	cancel.pressed.connect(func() -> void: show_page("home"))
	v.add_child(cancel)
	_page_box.add_child(card)


## Fermeture en fondu, puis libération.
func dismiss() -> void:
	if not is_inside_tree():
		queue_free()
		return
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw: Tween = create_tween()
	tw.tween_property(root, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(queue_free)
