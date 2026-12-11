class_name ActivitiesPanel
extends ProgressionSheet
## Feuille « Activités » (étape 13, lot U) : missions du jour, succès, hélicoptère (héliport, héliski),
## courses au stade et dameuse pilotée. Ne lit pas la simulation : GameplayHub fournit `data` et
## applique les demandes (signaux).
##
## data = {"missions": [{"title", "reward", "progress", "done"}], "achievements": [{"title", "text", "reward", "done"}],
##   "heli": {"has_pad", "pad_cost", "heliski_block", "heliski_income", "rescues", "busy"},
##   "race": {"block", "cup", "cost", "best"}, "groom": {"evening", "pistes": [{"id", "name", "quality", "difficulty"}]}}

signal build_pad_requested
signal heliski_requested
signal race_requested
signal drive_requested(piste_id: int)
signal chains_requested                 ## étape 14 : panneau « Enseignes »

var data: Dictionary = {}
var data_source: Callable = Callable()


func _ready() -> void:
	layer = 41
	super._ready()


func open_panel() -> void:
	_rebuild()
	open_sheet()


func refresh() -> void:
	if is_open():
		_rebuild()


func _build_content(_c: bool) -> void:
	_make_sheet()
	_rebuild()


func _rebuild() -> void:
	if _content == null:
		return
	if data_source.is_valid():
		data = data_source.call()
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var w: float = sheet_inner_width()
	var head: HBoxContainer = make_hbox(8)
	var hv: VBoxContainer = make_vbox(-2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(make_label("ACTIVITÉS", "OverLabel"))
	hv.add_child(make_label("Missions et sorties", "SheetTitle"))
	head.add_child(hv)
	var close: Button = make_close_button()
	close.pressed.connect(close_sheet)
	head.add_child(close)
	_content.add_child(head)
	_missions(w)
	_chains(w)
	_groom(w)
	_heli(w)
	_race(w)
	_achievements(w)
	_place_sheet()


func _section(text: String) -> Label:
	var l: Label = make_label(text.to_upper(), "OverLabel")
	return l


func _card() -> VBoxContainer:
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	_content.add_child(card)
	var v: VBoxContainer = make_vbox(6)
	card.add_child(v)
	return v


func _missions(w: float) -> void:
	_content.add_child(_section("Missions du jour"))
	var v: VBoxContainer = _card()
	var list: Array = data.get("missions", [])
	if list.is_empty():
		v.add_child(make_wrapped("Les missions arrivent au début de la journée.", "SoftLabel", w - 24.0))
	for m: Variant in list:
		var md: Dictionary = m
		var row: HBoxContainer = make_hbox(8)
		row.add_child(Mark.new(bool(md["done"]), false))
		var tv: VBoxContainer = make_vbox(2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(make_wrapped(String(md["title"]), "BodyLabel", w - 200.0))
		var bar: ProgressBar = ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 6.0)
		bar.max_value = 1.0
		bar.value = float(md["progress"])
		tv.add_child(bar)
		row.add_child(tv)
		row.add_child(make_reward(int(md["reward"]), "RewardLabel" if not bool(md["done"]) else "SoftLabel", 16.0))
		v.add_child(row)


## Étape 14 : accès aux enseignes (salons de thé, restaurants) du groupe.
func _chains(w: float) -> void:
	if not data.has("chains") or (data["chains"] as Dictionary).is_empty():
		return
	var c: Dictionary = data["chains"]
	_content.add_child(_section("Enseignes"))
	var v: VBoxContainer = _card()
	var row: HBoxContainer = make_hbox(8)
	var tv: VBoxContainer = make_vbox(-2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nb: int = int(c.get("brands", 0))
	tv.add_child(make_label("Salons de thé et restaurants" if nb == 0 else "%d enseigne%s · %d établissement%s" % [nb, "s" if nb > 1 else "",
		int(c.get("outlets", 0)), "s" if int(c.get("outlets", 0)) > 1 else ""], "BodyLabel"))
	tv.add_child(make_wrapped("Crée ta chaîne d'après-ski et ouvre-la dans toutes tes stations." if nb == 0
		else "Hier : %s €" % Hud.format_thousands(int(c.get("net", 0))), "SoftLabel", w - 190.0))
	row.add_child(tv)
	var b: Button = make_button("Gérer", "BrassButton")
	b.name = "Chains"
	b.pressed.connect(func() -> void:
		close_sheet()
		chains_requested.emit())
	row.add_child(b)
	v.add_child(row)


func _groom(w: float) -> void:
	var g: Dictionary = data.get("groom", {})
	_content.add_child(_section("Dameuse"))
	var v: VBoxContainer = _card()
	if not bool(g.get("evening", false)):
		v.add_child(make_wrapped("Le soir, après la fermeture des pistes, prends le volant d'une dameuse : 90 secondes pour damer une piste à la main.", "SoftLabel", w - 24.0))
		return
	var pistes: Array = g.get("pistes", [])
	if pistes.is_empty():
		v.add_child(make_wrapped("Aucune piste ouverte à damer.", "SoftLabel", w - 24.0))
	v.add_child(make_wrapped("Choisis une piste et prends le volant.", "SoftLabel", w - 24.0))
	for p: Variant in pistes:
		var pd: Dictionary = p
		var row: HBoxContainer = make_hbox(8)
		var tv: VBoxContainer = make_vbox(-2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.custom_minimum_size.x = w - 230.0
		tv.add_child(make_label(String(pd["name"]), "BodyLabel"))
		var q: float = float(pd["quality"])
		tv.add_child(make_label("Neige %d/100 · %s" % [int(q), PisteGrooming.label(q)], "NegativeLabel" if q < PisteGrooming.POOR else "SoftLabel"))
		row.add_child(tv)
		var b: Button = make_button("Au volant", "BrassButton")
		b.name = "Drive%d" % int(pd["id"])
		var id: int = int(pd["id"])
		b.pressed.connect(func() -> void:
			close_sheet()
			drive_requested.emit(id))
		row.add_child(b)
		v.add_child(row)


func _heli(w: float) -> void:
	var h: Dictionary = data.get("heli", {})
	_content.add_child(_section("Hélicoptère"))
	var v: VBoxContainer = _card()
	v.add_child(make_wrapped("Secours : quand un skieur se blesse, touche le bouton SOS au-dessus de la croix rouge. Plus il arrive vite, plus les clients sont rassurés. %d secours réussis." % int(h.get("rescues", 0)), "SoftLabel", w - 24.0))
	if not bool(h.get("has_pad", false)):
		var row: VBoxContainer = make_vbox(6)
		row.add_child(make_wrapped("Héliport près du village : ouvre l'héliski, une sortie payante en poudreuse.", "BodyLabel", w - 40.0))
		var b: Button = make_button("Construire · %s €" % Hud.format_thousands(int(h.get("pad_cost", 0))), "BrassButton")
		b.name = "BuildPad"
		b.pressed.connect(func() -> void: build_pad_requested.emit())
		row.add_child(b)
		v.add_child(row)
		return
	var row2: HBoxContainer = make_hbox(8)
	var tv: VBoxContainer = make_vbox(-2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(make_label("Héliski · groupe de %d" % HelicopterOps.HELISKI_GROUP, "BodyLabel"))
	var block: String = String(h.get("heliski_block", ""))
	tv.add_child(make_wrapped(block if block != "" else "Recette +%s € au retour" % Hud.format_thousands(int(h.get("heliski_income", 0))),
		"SoftLabel", w - 190.0))
	row2.add_child(tv)
	var b2: Button = make_button("Décoller", "BrassButton")
	b2.name = "Heliski"
	b2.disabled = block != ""
	b2.pressed.connect(func() -> void:
		close_sheet()
		heliski_requested.emit())
	row2.add_child(b2)
	v.add_child(row2)


func _race(w: float) -> void:
	var r: Dictionary = data.get("race", {})
	_content.add_child(_section("Stade"))
	var v: VBoxContainer = _card()
	var block: String = String(r.get("block", ""))
	var cup: bool = bool(r.get("cup", false))
	var row: HBoxContainer = make_hbox(8)
	var tv: VBoxContainer = make_vbox(-2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(make_label("Coupe régionale de géant" if cup else "Course du club", "BodyLabel"))
	var sub: String = block
	if sub == "":
		sub = "Aujourd'hui, coupe de l'événement : course offerte." if cup else "Frais %s € · inscriptions et spectateurs" % Hud.format_thousands(int(r.get("cost", 0)))
	if float(r.get("best", 0.0)) > 0.0:
		sub += " · record %s" % Competition.time_text(float(r["best"]))
	tv.add_child(make_wrapped(sub, "SoftLabel", w - 170.0))
	row.add_child(tv)
	var b: Button = make_button("Lancer", "BrassButton")
	b.name = "Race"
	b.disabled = block != ""
	b.pressed.connect(func() -> void:
		close_sheet()
		race_requested.emit())
	row.add_child(b)
	v.add_child(row)


func _achievements(w: float) -> void:
	var list: Array = data.get("achievements", [])
	var done: int = 0
	for a: Variant in list:
		if bool((a as Dictionary)["done"]):
			done += 1
	_content.add_child(_section("Succès · %d/%d" % [done, list.size()]))
	var v: VBoxContainer = _card()
	for a: Variant in list:
		var ad: Dictionary = a
		var row: HBoxContainer = make_hbox(8)
		row.add_child(Mark.new(bool(ad["done"]), true))
		var tv: VBoxContainer = make_vbox(-2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(make_label(String(ad["title"]), "BodyLabel" if bool(ad["done"]) else "SoftLabel"))
		tv.add_child(make_wrapped(String(ad["text"]), "SoftLabel", w - 200.0))
		row.add_child(tv)
		row.add_child(make_reward(int(ad["reward"]), "RewardLabel" if not bool(ad["done"]) else "SoftLabel", 16.0))
		v.add_child(row)


## Pastille dessinée : rond (mission) ou étoile (succès), pleine si faite, contour sinon (la forme double la couleur).
class Mark extends Control:
	var done: bool = false
	var star: bool = false

	func _init(p_done: bool = false, p_star: bool = false) -> void:
		done = p_done
		star = p_star
		custom_minimum_size = Vector2(22, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var col: Color = AltitudeTheme.BRASS_DARK if done else AltitudeTheme.SLATE_SOFT
		if star:
			var pts: PackedVector2Array = PackedVector2Array()
			for i: int in 10:
				var a: float = -PI * 0.5 + float(i) * PI / 5.0
				pts.append(c + Vector2(cos(a), sin(a)) * (9.5 if i % 2 == 0 else 4.2))
			if done:
				draw_colored_polygon(pts, col)
			pts.append(pts[0])
			draw_polyline(pts, col, 1.5, true)
		else:
			if done:
				draw_circle(c, 9.0, AltitudeTheme.ALPINE_RED)
				draw_polyline(PackedVector2Array([c + Vector2(-4.5, 0.5), c + Vector2(-1.2, 3.8), c + Vector2(4.8, -3.6)]),
					AltitudeTheme.CREAM, 2.2, true)
			else:
				draw_arc(c, 8.5, 0.0, TAU, 24, col, 1.6, true)
