class_name ModePanel
extends ProgressionSheet
## Feuille du mode Scénario / Bac à sable (lot J), à la place de la feuille « Objectifs » de la carrière :
## - open_info() : objectifs du scénario et date limite (ou « aucun objectif » au bac à sable), réglages,
##   Terminer maintenant (objectif rempli), Recommencer (deux touchers), Menu principal ;
## - show_end() : écran de fin (réussi / raté, médailles, record), Rejouer, Autres scénarios, Continuer.

signal finish_requested
signal restart_requested
signal menu_requested(page: String)

var quality: QualitySettings
var audio: GameAudio
var run: ScenarioRun            ## null : bac à sable
var facts_provider: Callable = Callable()   ## () -> Dictionary (voir ScenarioRun)
var _ending: bool = false
var _new_record: bool = false
var _restart_armed_ms: int = -100000


func _ready() -> void:
	layer = 21
	super._ready()


func _build_content(_c: bool) -> void:
	_make_sheet()


func _facts() -> Dictionary:
	return facts_provider.call() as Dictionary if facts_provider.is_valid() else {}


func toggle() -> void:
	if is_open():
		close_sheet()
	else:
		open_info()


func open_info() -> void:
	_ending = false
	close_on_outside = true
	_rebuild()
	open_sheet()


func show_end(new_record: bool) -> void:
	_ending = true
	_new_record = new_record
	close_on_outside = false
	_rebuild()
	open_sheet()


func _rebuild() -> void:
	if _content == null:
		return
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var w: float = sheet_inner_width()
	if _ending and run != null:
		_build_end(w)
		return
	var head: HBoxContainer = make_hbox(8)
	var t: Label = make_label(run.title() if run != null else "Bac à sable", "SheetTitle")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x: Button = make_close_button()
	x.pressed.connect(close_sheet)
	head.add_child(x)
	_content.add_child(head)
	if run == null:
		_content.add_child(make_wrapped("Argent illimité, tout est débloqué et tout le domaine est ouvert. Aucun objectif : construisez librement.", "BodyLabel", w))
	else:
		var f: Dictionary = _facts()
		var left: int = run.days_left(int(f.get("day", 0)))
		var when: String = "Date limite : %s · %s" % [run.deadline_label(),
			("dernier jour" if left == 0 else ("%d jours restants" % left if left > 1 else "1 jour restant"))]
		if run.is_over():
			when = "Scénario terminé : %s" % ("réussi" if run.status == "won" else "raté")
		_content.add_child(make_label(when, "SoftLabel"))
		for line: Dictionary in run.lines(f):
			var card: PanelContainer = PanelContainer.new()
			card.theme_type_variation = "CardPanel"
			var h: HBoxContainer = make_hbox(8)
			card.add_child(h)
			var mark: Label = make_label("✓" if bool(line["done"]) else "○", "PositiveLabel" if bool(line["done"]) else "SoftLabel")
			h.add_child(mark)
			var lt: Label = make_wrapped(String(line["text"]), "BodyLabel", w - 130.0)
			lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(lt)
			h.add_child(make_label(String(line["value"]), "StrongLabel", HORIZONTAL_ALIGNMENT_RIGHT))
			_content.add_child(card)
		var mh: HBoxContainer = make_hbox(6)
		for i: int in 3:
			mh.add_child(MedalIcon.new(i < run.medals_for(run.score), 18.0))
		mh.add_child(make_wrapped("Médailles : " + run.medal_text(), "SoftLabel", w - 90.0))
		_content.add_child(mh)
		if run.can_finish_now():
			var fin: Button = make_button("Terminer maintenant", "PrimaryButton", Vector2(0.0, 48.0))
			fin.name = "FinishNowButton"
			fin.pressed.connect(func() -> void: finish_requested.emit())
			_content.add_child(fin)
	_add_settings()
	var again: Button = make_button("Recommencer…", "SkipButton", Vector2(0.0, TOUCH_MIN))
	again.name = "RestartButton"
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(func() -> void:
		var now: int = Time.get_ticks_msec()
		if now - _restart_armed_ms < 4000:
			restart_requested.emit()
		else:
			_restart_armed_ms = now
			again.text = "Toucher encore pour recommencer")
	_content.add_child(again)
	var menu: Button = make_button("Menu principal", "Button", Vector2(0.0, TOUCH_MIN))
	menu.name = "MenuButton"
	menu.pressed.connect(func() -> void: menu_requested.emit("home"))
	_content.add_child(menu)


func _add_settings() -> void:
	var row: HBoxContainer = make_hbox(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	if audio != null:
		var m: Button = make_button("Musique : %s" % GameAudio.percent_label(audio.music_volume), "SkipButton")
		m.pressed.connect(func() -> void:
			audio.cycle_music()
			m.text = "Musique : %s" % GameAudio.percent_label(audio.music_volume))
		row.add_child(m)
		var e: Button = make_button("Effets : %s" % GameAudio.percent_label(audio.sfx_volume), "SkipButton")
		e.pressed.connect(func() -> void:
			audio.cycle_sfx()
			e.text = "Effets : %s" % GameAudio.percent_label(audio.sfx_volume))
		row.add_child(e)
	_content.add_child(row)
	if quality != null:
		var q: Button = make_button("Qualité d'image : %s" % QualitySettings.MODE_NAMES[int(quality.mode)], "SkipButton")
		q.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		q.pressed.connect(func() -> void:
			quality.cycle_mode()
			q.text = "Qualité d'image : %s" % QualitySettings.MODE_NAMES[int(quality.mode)])
		_content.add_child(q)


func _build_end(w: float) -> void:
	var won: bool = run.status == "won"
	var t: Label = make_label("Scénario réussi !" if won else "Scénario raté", "SheetTitle", HORIZONTAL_ALIGNMENT_CENTER)
	t.add_theme_font_size_override("font_size", 26)
	_content.add_child(t)
	_content.add_child(make_label(run.title(), "SoftLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var mh: HBoxContainer = make_hbox(14)
	mh.alignment = BoxContainer.ALIGNMENT_CENTER
	for i: int in 3:
		mh.add_child(MedalIcon.new(i < run.medals, 40.0))
	_content.add_child(mh)
	if _new_record and won:
		_content.add_child(make_label("Nouveau record !", "PositiveLabel", HORIZONTAL_ALIGNMENT_CENTER))
	for line: Dictionary in run.lines(_facts()):
		_content.add_child(make_wrapped(("✓  " if bool(line["done"]) else "✗  ") + String(line["text"]) + " : " + String(line["value"]),
			"BodyLabel", w, HORIZONTAL_ALIGNMENT_CENTER))
	_content.add_child(make_wrapped("Médailles : " + run.medal_text(), "SoftLabel", w, HORIZONTAL_ALIGNMENT_CENTER))
	var again: Button = make_button("Rejouer", "PrimaryButton", Vector2(0.0, 52.0))
	again.name = "ReplayButton"
	again.pressed.connect(func() -> void: restart_requested.emit())
	_content.add_child(again)
	var other: Button = make_button("Autres scénarios", "Button", Vector2(0.0, TOUCH_MIN))
	other.name = "OtherScenariosButton"
	other.pressed.connect(func() -> void: menu_requested.emit("scenarios"))
	_content.add_child(other)
	var keep: Button = make_button("Continuer à jouer", "SkipButton", Vector2(0.0, TOUCH_MIN))
	keep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	keep.pressed.connect(close_sheet)
	_content.add_child(keep)
