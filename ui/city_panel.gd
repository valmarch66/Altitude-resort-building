class_name CityPanel
extends ProgressionSheet
## Panneau « Ville » (étape 12) : feuille du bas sobre, lecture seule.
## - palier de la commune (hameau → destination internationale), ce qu'il débloque, ce qu'il faut pour le suivant ;
## - population par profil ; emplois par métier (pourvus / créés) ; logement et loyers ;
## - besoins (couverture en %, ce qui manque et quoi construire) ; trafic ; quartiers.
## « Voir sur la carte » affiche le calque des quartiers et les points de bruit (signal map_toggled).
## Lit `sim.city_info()` (ResortSim), n'écrit rien.

signal map_toggled(on: bool)
signal transport_requested              ## étape 15 : panneau « Accès et transports »

var sim: ResortSim
var map_on: bool = false


func _ready() -> void:
	layer = 22
	super._ready()


func open_panel() -> void:
	_rebuild()
	open_sheet()


func close_sheet() -> void:
	if map_on:
		map_on = false
		map_toggled.emit(false)
	super.close_sheet()


func _build_content(_c: bool) -> void:
	_make_sheet()
	_rebuild()


func _rebuild() -> void:
	if _content == null or sim == null:
		return
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var w: float = sheet_inner_width()
	var ci: Dictionary = sim.city_info()
	var head: HBoxContainer = make_hbox(8)
	var hv: VBoxContainer = make_vbox(-2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(make_label("VILLE", "OverLabel"))
	if ci.is_empty():
		hv.add_child(make_label("Pas encore de village", "SheetTitle"))
	else:
		hv.add_child(make_wrapped("%s · %s habitants et touristes" % [ci["tier_name"], Hud.format_thousands(int(round(float(ci["population"]))))], "SheetTitle", w - 60.0))
	head.add_child(hv)
	var close: Button = make_close_button()
	close.pressed.connect(close_sheet)
	head.add_child(close)
	_content.add_child(head)
	if ci.is_empty():
		_place_sheet()
		return
	_tier_card(ci, w)
	_population(ci, w)
	_jobs(ci, w)
	_housing(ci, w)
	_needs(ci, w)
	_districts(ci, w)
	for c2: Node in _footer.get_children():
		_footer.remove_child(c2)
		c2.queue_free()
	var mb: Button = make_button("Masquer la carte" if map_on else "Voir sur la carte", "BrassButton" if map_on else "GhostButton")
	mb.name = "MapToggle"
	mb.pressed.connect(func() -> void:
		map_on = not map_on
		map_toggled.emit(map_on)
		_rebuild())
	_footer.add_child(mb)
	_footer.visible = true
	_place_sheet()


func _card(title: String) -> VBoxContainer:
	_content.add_child(make_label(title, "OverLabel"))
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	var v: VBoxContainer = make_vbox(3)
	card.add_child(v)
	_content.add_child(card)
	return v


func _kv(k: String, v: String, dot: Color = Color(0, 0, 0, 0), warn: bool = false) -> HBoxContainer:
	var h: HBoxContainer = make_hbox(8)
	if dot.a > 0.0:
		var d: Dot = Dot.new(dot)
		h.add_child(d)
	var l: Label = make_label(k, "SoftLabel")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var vl: Label = make_label(v, "StrongLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	if warn:
		vl.add_theme_color_override("font_color", NEGATIVE)
	h.add_child(vl)
	return h


func _tier_card(ci: Dictionary, w: float) -> void:
	var v: VBoxContainer = _card("PALIER")
	var tier: int = int(ci["tier"])
	var steps: HBoxContainer = make_hbox(4)
	for i: int in CitySim.TIERS.size():
		var b: Bar = Bar.new(1.0 if i <= tier else 0.0, AltitudeTheme.BRASS, 6.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		steps.add_child(b)
	v.add_child(steps)
	var unlock: String = str(CitySim.TIERS[tier]["unlock"])
	v.add_child(make_wrapped("Débloqué : %s." % unlock if unlock != "" else "Hameau de montagne : la commune grandira avec ses habitants.", "SoftLabel", w - 24.0))
	if str(ci["next_tier"]) != "":
		v.add_child(make_wrapped("Prochain palier, %s." % ci["next_tier"], "SoftLabel", w - 24.0))


func _population(ci: Dictionary, _w: float) -> void:
	var v: VBoxContainer = _card("POPULATION")
	var t: Dictionary = ci["tourists"]
	var vals: Dictionary = {"residents": ci["residents"], "seasonal": ci["seasonal"], "families": t["families"],
		"couples": t["couples"], "wealthy": t["wealthy"]}
	for p: String in CitySim.PROFILES:
		v.add_child(_kv(str(CitySim.PROFILE_NAMES[p]), Hud.format_thousands(int(round(float(vals[p])))), CitySim.PROFILE_COLORS[p]))
	v.add_child(_kv("Visiteurs à la journée", Hud.format_thousands(int(round(float(ci["visitors"]))))))


func _jobs(ci: Dictionary, w: float) -> void:
	var v: VBoxContainer = _card("EMPLOIS")
	var jobs: Dictionary = ci["jobs"]
	var workers: Dictionary = ci["workers"]
	for k: String in CityAttributes.JOB_KINDS:
		if int(jobs[k]) == 0:
			continue
		v.add_child(_kv(str(CityAttributes.JOB_NAMES[k]), "%d / %d" % [int(workers[k]), int(jobs[k])], CitySim.PROFILE_COLORS[k], int(workers[k]) < int(jobs[k])))
	var line: String = "%d emplois : %d tenus par des habitants, %d saisonniers logés, %d navetteurs de la vallée" % [
		int(ci["total_jobs"]), int(round(float(ci["local_workers"]))), int(round(float(ci["seasonal"]))), int(round(float(ci["commuters"])))]
	if float(ci["unfilled"]) >= 1.0:
		line += " ; %d postes vacants (services ralentis)" % int(round(float(ci["unfilled"])))
	v.add_child(make_wrapped(line + ".", "SoftLabel", w - 24.0))


func _housing(ci: Dictionary, w: float) -> void:
	var v: VBoxContainer = _card("LOGEMENT")
	v.add_child(_kv("Habitants / logements", "%d / %d" % [int(round(float(ci["residents"]))), int(round(float(ci["homes"])))]))
	v.add_child(_kv("Saisonniers logés / à loger", "%d / %d" % [int(round(float(ci["seasonal"]))), int(round(float(ci["seasonal_need"])))],
		Color(0, 0, 0, 0), float(ci["seasonal"]) + 1.0 < float(ci["seasonal_need"])))
	v.add_child(_kv("Lits touristiques", Hud.format_thousands(int(ci["beds"]))))
	v.add_child(_kv("Loyer moyen", "%d €/m² par mois" % int(ci["rent"]), Color(0, 0, 0, 0), int(ci["rent"]) > 18))
	if float(ci["seasonal"]) + 1.0 < float(ci["seasonal_need"]):
		v.add_child(make_wrapped("Construis des logements du personnel ou une gare routière : sinon des postes restent vacants.", "SoftLabel", w - 24.0))


func _needs(ci: Dictionary, w: float) -> void:
	var v: VBoxContainer = _card("BESOINS")
	var cover: Dictionary = ci["cover"]
	for n: String in CityAttributes.NEEDS:
		var c: float = float(cover[n])
		var h: HBoxContainer = make_hbox(8)
		var l: Label = make_label(str(CityAttributes.NEED_NAMES[n]), "SoftLabel")
		l.custom_minimum_size.x = 118.0
		h.add_child(l)
		var col: Color = POSITIVE if c >= 0.8 else (AltitudeTheme.BRASS_DARK if c >= 0.5 else NEGATIVE)
		var bar: Bar = Bar.new(c, col, 8.0)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(bar)
		var pl: Label = make_label("%d %%" % int(round(c * 100.0)), "StrongLabel", HORIZONTAL_ALIGNMENT_RIGHT)
		pl.custom_minimum_size.x = 44.0
		h.add_child(pl)
		v.add_child(h)
	var unmet: Array = ci["unmet"]
	if unmet.is_empty():
		v.add_child(make_wrapped("Tous les besoins sont couverts.", "SoftLabel", w - 24.0))
	for u: Variant in unmet:
		var ud: Dictionary = u
		v.add_child(make_wrapped("⚠ %s : %s." % [ud["name"], ud["hint"]], "SoftLabel", w - 24.0))
	v.add_child(make_wrapped("Trafic : %d voitures par jour pour %d sur la route%s." % [int(round(float(ci["cars"]))), int(round(float(ci["road_cap"]))),
		" (déneigée)" if bool(ci["snow_clearing"]) else ""], "SoftLabel", w - 24.0))
	var tb: Button = make_button("Accès et transports : gare, navettes, lignes", "GhostButton")
	tb.name = "OpenTransport"
	tb.pressed.connect(func() -> void:
		close_sheet()
		transport_requested.emit())
	v.add_child(tb)


func _districts(ci: Dictionary, w: float) -> void:
	var v: VBoxContainer = _card("QUARTIERS")
	var ds: Dictionary = ci["districts"]
	var counts: Dictionary = ds["counts"]
	for d: String in CityDistricts.ALL:
		if not counts.has(d):
			continue
		var sp: Dictionary = CityDistricts.SPECS[d]
		var fx: String = "foncier ×%s" % String.num(float(sp["land"]), 1).replace(".", ",")
		if int(sp["noise"]) >= 2:
			fx += ", bruyant"
		v.add_child(_kv("%s (%d)" % [sp["name"], int(counts[d])], fx, CityDistricts.color_of(d)))
	var amb: String = "Ambiance : %+d visiteurs par jour" % int(round(float(ci["attract"])))
	if int(ds["conflicts"]) > 0:
		amb += " · %d îlots gênés par le bruit" % int(ds["conflicts"])
	v.add_child(make_wrapped(amb + ".", "SoftLabel", w - 24.0))


## Pastille de couleur (toujours suivie d'un mot).
class Dot extends Control:
	var col: Color

	func _init(c: Color) -> void:
		col = c
		custom_minimum_size = Vector2(12, 12)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(size * 0.5, 5.5, col)
		draw_arc(size * 0.5, 5.5, 0.0, TAU, 16, Color(0, 0, 0, 0.25), 1.0, true)


## Jauge horizontale fine (0..1).
class Bar extends Control:
	var value: float
	var col: Color

	func _init(v: float, c: Color, h: float) -> void:
		value = clampf(v, 0.0, 1.0)
		col = c
		custom_minimum_size = Vector2(24, h)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r: float = size.y * 0.5
		draw_rect(Rect2(Vector2.ZERO, size), Color(AltitudeTheme.SLATE, 0.12))
		if value > 0.0:
			draw_rect(Rect2(Vector2.ZERO, Vector2(maxf(r, size.x * value), size.y)), col)
