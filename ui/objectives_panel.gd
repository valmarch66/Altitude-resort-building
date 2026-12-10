class_name ObjectivesPanel
extends ProgressionSheet
## Feuille « Objectifs » (portrait d'abord) : palier d'étoiles en cours, objectif principal en grand
## avec barre de progression et récompense, puis 2 objectifs secondaires. Fermeture : bouton ✕ ou
## toucher hors de la feuille.
##
## Branchement : panel.bind(progression) ; hud.objectives_pressed → panel.toggle().
## Le panneau se met à jour seul sur les signaux de Progression ; appeler refresh() après evaluate()
## pour les barres de progression si le panneau est ouvert (sinon il se relit seul à chaque image).
## En bas, discret : « Nouvelle partie… » (deux touchers : le second confirme) → new_game_requested.

## Le joueur a confirmé « Nouvelle partie » (tout effacer) ; la scène appelle main.new_game().
signal new_game_requested
## Lot V : « Réinitialiser la carrière » confirmé deux fois (station d'origine, sites, groupe, tutoriel).
signal reset_career_requested
## Lot J : « Menu principal » (écran d'accueil : scénarios, bac à sable, réglages).
signal menu_requested
## Étape 10 : carte du massif (groupe de stations).
signal group_requested

const NEW_GAME_CONFIRM_MS: int = 4000

var progression: Progression
## Réglage de qualité d'image (facultatif) : bouton discret en bas, « Qualité : Auto » (touche = suivant).
var quality: QualitySettings
var _quality_button: Button
var audio: GameAudio
var _music_button: Button
var _sfx_button: Button
var _new_game_button: Button
var _new_game_armed_ms: int = -100000
var _reset_step: int = 0          ## carrière : 0 = repos, 1 = « Sûr ? », 2 = dernière confirmation
## Carrière en cours : le bouton du bas réinitialise toute la carrière (double confirmation).
var career: bool = false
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
	# Une seule source : progression.progress_of, comme la pastille du HUD (hint_text). La clé est relue à
	# chaque image (quelques objectifs : négligeable) pour que panneau et pastille ne divergent jamais.
	if is_open() and _state_key() != _last_key:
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
	if not finished:
		var prize: String = ("l'étoile n° %d" % (p.tier() + 1)) if p.tier() < ObjectiveCatalog.MAX_STARS else ("le rang %d (%s)" % [ObjectiveCatalog.rank_of(p.tier() + 1), ObjectiveCatalog.tier_name(p.tier() + 1)])
		tv.add_child(make_wrapped("%d objectifs à remplir, dans l'ordre de ton choix, pour gagner %s. Les bonus rapportent sans bloquer." % [tp.y, prize], "SoftLabel", w - 24.0))
	_content.add_child(tier_box)

	if finished:
		var card: PanelContainer = PanelContainer.new()
		card.theme_type_variation = "CardPanel"
		var cv: VBoxContainer = make_vbox(6)
		card.add_child(cv)
		cv.add_child(make_label("%s" % ObjectiveCatalog.tier_name(ObjectiveCatalog.tier_count()), "BigLabel"))
		cv.add_child(make_wrapped("Tous les objectifs sont remplis. Le domaine est à toi.", "BodyLabel", w - 28.0))
		_content.add_child(card)
		_add_new_game_button()
		_place_sheet()
		return

	var actives: Array[Dictionary] = p.active_objectives()
	_content.add_child(_main_card(p, actives[0], w))
	if actives.size() > 1:
		_content.add_child(make_label("EN MÊME TEMPS", "OverLabel"))
		for i: int in range(1, actives.size()):
			_content.add_child(_secondary_row(p, actives[i], w))
	_add_new_game_button()
	_place_sheet()
	_scroll.scroll_vertical = keep_scroll


func _add_new_game_button() -> void:
	_content.add_child(make_label("RÉGLAGES", "OverLabel", HORIZONTAL_ALIGNMENT_CENTER))
	if quality != null:
		_quality_button = make_button("", "SkipButton", Vector2(0.0, TOUCH_MIN))
		_quality_button.name = "QualityButton"
		_quality_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_quality_button.pressed.connect(func() -> void:
			quality.cycle_mode()
			_update_quality())
		_content.add_child(_quality_button)
		_update_quality()
	if audio != null:
		var row: HBoxContainer = HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 8)
		_music_button = make_button("", "SkipButton", Vector2(0.0, TOUCH_MIN))
		_music_button.name = "MusicButton"
		_music_button.pressed.connect(func() -> void:
			audio.cycle_music()
			_update_audio())
		row.add_child(_music_button)
		_sfx_button = make_button("", "SkipButton", Vector2(0.0, TOUCH_MIN))
		_sfx_button.name = "SfxButton"
		_sfx_button.pressed.connect(func() -> void:
			audio.cycle_sfx()
			_update_audio())
		row.add_child(_sfx_button)
		_content.add_child(row)
		_update_audio()
	var grp: Button = make_button("Groupe · Mes stations", "Button", Vector2(0.0, TOUCH_MIN))
	grp.name = "GroupButton"
	grp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grp.pressed.connect(func() -> void: group_requested.emit())
	_content.add_child(grp)
	var menu: Button = make_button("Menu principal", "Button", Vector2(0.0, TOUCH_MIN))
	menu.name = "MenuButton"
	menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	menu.pressed.connect(func() -> void: menu_requested.emit())
	_content.add_child(menu)
	_new_game_button = make_button("", "SkipButton", Vector2(0.0, TOUCH_MIN))
	_new_game_button.name = "NewGameButton"
	_new_game_button.add_theme_color_override("font_hover_color", AltitudeTheme.SLATE)
	_new_game_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_new_game_button.pressed.connect(_on_new_game)
	_content.add_child(_new_game_button)
	_update_new_game()


func _update_audio() -> void:
	if audio == null or _music_button == null or not is_instance_valid(_music_button):
		return
	_music_button.text = "Musique : %s" % GameAudio.percent_label(audio.music_volume)
	_sfx_button.text = "Effets : %s" % GameAudio.percent_label(audio.sfx_volume)


func _update_quality() -> void:
	if _quality_button == null or not is_instance_valid(_quality_button) or quality == null:
		return
	_quality_button.text = "Qualité d'image : %s" % QualitySettings.MODE_NAMES[int(quality.mode)]
	_quality_button.tooltip_text = quality.summary()


## Premier toucher : arme (texte rouge « Toucher encore… ») ; second dans les 4 s : confirme.
func _on_new_game() -> void:
	var now: int = Time.get_ticks_msec()
	if career:
		# Double confirmation : « Sûr ? » puis « Dernière confirmation », chacune valable 4 s.
		if now - _new_game_armed_ms > NEW_GAME_CONFIRM_MS:
			_reset_step = 0
		_reset_step += 1
		if _reset_step >= 3:
			_reset_step = 0
			_new_game_armed_ms = -100000
			close()
			reset_career_requested.emit()
			return
	elif now - _new_game_armed_ms <= NEW_GAME_CONFIRM_MS:
		_new_game_armed_ms = -100000
		close()
		new_game_requested.emit()
		return
	_new_game_armed_ms = now
	_update_new_game()
	if is_inside_tree():
		get_tree().create_timer(float(NEW_GAME_CONFIRM_MS) / 1000.0).timeout.connect(_update_new_game)


func _update_new_game() -> void:
	if _new_game_button == null or not is_instance_valid(_new_game_button):
		return
	var armed: bool = Time.get_ticks_msec() - _new_game_armed_ms <= NEW_GAME_CONFIRM_MS
	if career:
		if not armed:
			_reset_step = 0
		_new_game_button.text = ["Réinitialiser la carrière…", "Sûr ? Toute la carrière sera effacée",
				"Dernière confirmation : tout effacer"][_reset_step if armed else 0]
		_new_game_button.add_theme_color_override("font_color", NEGATIVE if armed else AltitudeTheme.SLATE_SOFT)
		return
	_new_game_button.text = "Toucher encore pour tout effacer" if armed else "Nouvelle partie…"
	_new_game_button.add_theme_color_override("font_color", NEGATIVE if armed else AltitudeTheme.SLATE_SOFT)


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
