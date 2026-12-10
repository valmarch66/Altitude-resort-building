class_name RacePanel
extends ProgressionSheet
## Course au stade (étape 13, lot U) : bandeau du coureur en piste (dossard, nom, club, chrono qui
## défile) puis feuille du classement avec la recette de l'événement. GameplayHub l'alimente.

var _live: PanelContainer
var _live_name: Label
var _live_time: Label
var _live_bib: Label
var _live_list: Label


func _ready() -> void:
	layer = 42
	super._ready()


func _build_content(_c: bool) -> void:
	_live = PanelContainer.new()
	_live.theme_type_variation = "CardPanel"
	_live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live.visible = false
	root.add_child(_live)
	var v: VBoxContainer = make_vbox(2)
	_live.add_child(v)
	var row: HBoxContainer = make_hbox(10)
	_live_bib = make_label("1", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_live_bib.custom_minimum_size = Vector2(34, 30)
	row.add_child(_live_bib)
	_live_name = make_label("", "BodyLabel")
	_live_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_live_name)
	_live_time = make_label("0,00", "SheetTitle")
	_live_time.add_theme_font_override("font", AltitudeTheme.display_font())
	row.add_child(_live_time)
	v.add_child(row)
	_live_list = make_label("", "SoftLabel")
	v.add_child(_live_list)
	_make_sheet()


func _place() -> void:
	super._place()
	if _live == null:
		return
	var sr: Rect2 = safe_rect()
	var w: float = minf(sr.size.x - 24.0, 380.0)
	_live.size = Vector2(w, 0.0)
	_live.position = Vector2(sr.position.x + (sr.size.x - w) * 0.5, sr.position.y + sr.size.y * 0.16)


## Bandeau du coureur en piste. elapsed : temps affiché (s) ; finished : coureur arrivé (temps final).
func show_live(title: String, racer: Dictionary, elapsed: float, done_count: int, total: int, leader: String) -> void:
	if _live == null:
		return
	_live.visible = true
	_live_bib.text = str(int(racer.get("bib", 1)))
	var col: Color = Color.html(String(racer.get("color", "c8323c")))
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(6)
	_live_bib.add_theme_stylebox_override("normal", sb)
	_live_bib.add_theme_color_override("font_color", AltitudeTheme.CREAM)
	_live_name.text = "%s · %s" % [String(racer.get("name", "")), String(racer.get("club", ""))]
	_live_time.text = Competition.time_text(elapsed)
	_live_list.text = "%s · coureur %d/%d%s" % [title, mini(done_count + 1, total), total, ("  ·  en tête : " + leader) if leader != "" else ""]


func hide_live() -> void:
	if _live != null:
		_live.visible = false


## Classement final et recette.
func show_ranking(race: Dictionary) -> void:
	hide_live()
	if _content == null:
		return
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var w: float = sheet_inner_width()
	var head: HBoxContainer = make_hbox(8)
	var hv: VBoxContainer = make_vbox(-2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(make_label("CLASSEMENT", "OverLabel"))
	hv.add_child(make_wrapped(String(race.get("title", "Course")), "SheetTitle", w - 60.0))
	head.add_child(hv)
	var close: Button = make_close_button()
	close.pressed.connect(close_sheet)
	head.add_child(close)
	_content.add_child(head)
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	_content.add_child(card)
	var v: VBoxContainer = make_vbox(4)
	card.add_child(v)
	var racers: Array = race.get("racers", [])
	var rank: Array = race.get("ranking", [])
	var best: float = float((racers[int(rank[0])] as Dictionary)["time"]) if not rank.is_empty() else 0.0
	for pos: int in rank.size():
		var r: Dictionary = racers[int(rank[pos])]
		var row: HBoxContainer = make_hbox(8)
		var place: Label = make_label("%d" % (pos + 1), "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
		place.custom_minimum_size.x = 26.0
		if pos < 3:
			place.add_theme_color_override("font_color", [AltitudeTheme.BRASS_DARK, AltitudeTheme.SLATE_SOFT, Color("9C5A2C")][pos])
		row.add_child(place)
		var nv: VBoxContainer = make_vbox(-3)
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.add_child(make_label(String(r["name"]), "BodyLabel" if pos > 0 else "StrongLabel"))
		nv.add_child(make_label("Dossard %d · %s" % [int(r["bib"]), String(r["club"])], "SoftLabel"))
		row.add_child(nv)
		var t: float = float(r["time"])
		row.add_child(make_label(Competition.time_text(t) if pos == 0 else "+" + ("%.2f" % (t - best)).replace(".", ","), "StrongLabel" if pos == 0 else "SoftLabel"))
		v.add_child(row)
	var inc: HBoxContainer = make_hbox(8)
	var il: Label = make_label("Recette de l'événement", "BodyLabel")
	il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inc.add_child(il)
	inc.add_child(make_reward(int(race.get("income", 0))))
	_content.add_child(inc)
	if bool(race.get("record", false)):
		_content.add_child(make_label("Nouveau record du stade : %s" % Competition.time_text(best), "RewardLabel"))
	if bool(race.get("cup", false)):
		_content.add_child(make_wrapped("La coupe fait parler de la station : renommée +%d." % Competition.CUP_REPUTATION, "SoftLabel", w))
	_place_sheet()
	open_sheet()
