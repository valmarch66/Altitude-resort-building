class_name DayReport
extends ProgressionSheet
## Bilan de fin de journée, en feuille du bas (portrait d'abord) :
##   BILAN DU JOUR 3 · Belle journée !                         ★★★☆☆
##   [ Bénéfice +4 250 (pièce) | Visiteurs 312 ]
##   Recettes (forfaits, location, restauration, hébergement) / Dépenses (remontées, pistes, village)
##   Satisfaction ▬▬▬▬▬▭▭ 68 %
##   Conseils : 2-3 plaintes principales, chacune avec une action concrète
##   Prix du forfait  [–] (pièce) 30 [+]   (conseillé (pièce) 35)        (facultatif)
##   [ Journée suivante ]
## Le toucher hors de la feuille ne la ferme pas (le bilan attend « Journée suivante »).
##
## Les étoiles affichées sont celles de la station (paliers d'objectifs terminés, options.stars), jamais
## la satisfaction ; la satisfaction a sa propre jauge en %, neutre (« – ») sans visiteur.
## En bas, discret : « Nouvelle partie… » (deux touchers : le second confirme) → new_game_requested.
##
## Branchement : resort.day_ended(report) → pause, day_report.show_report(report, {suggested_price, price_enabled, stars}) ;
## next_day_pressed → reprendre ; ticket_price_requested(p) → resort.set_ticket_price(p).

signal next_day_pressed
signal ticket_price_requested(price: int)
## Le joueur a confirmé « Nouvelle partie » (tout effacer).
signal new_game_requested
## Événement proposé pour demain : « Organiser » / « Non merci » (un geste). Main répond par set_event_choice.
signal event_accept_requested
signal event_decline_requested
## Étape 6 : réglage du personnel ou du damage depuis le bilan ("patrollers", "instructors", "grooming").
signal staff_change_requested(what: String, value: int)
## Étape 8 : ouvrir le panneau Hébergement ("lodging") ou Marketing ("marketing").
signal hotel_panel_requested(tab: String)
## Étape 13 : « Prendre le volant » d'une dameuse sur une piste (GameplayHub).
signal drive_requested(piste_id: int)
signal chains_requested                 ## étape 14 : panneau « Enseignes »
signal transport_requested              ## étape 15 : panneau « Accès et transports »

const PRICE_STEP: int = 5
const NEW_GAME_CONFIRM_MS: int = 4000
const REVENUE_ROWS: Array[Array] = [["tickets", "Forfaits"], ["rental", "Location"], ["food", "Restauration"], ["lodging", "Hébergement"], ["leisure", "Loisirs et boutiques"], ["events", "Événement"], ["taxes", "Taxes locales"], ["transport", "Billets de train"]]
const EXPENSE_ROWS: Array[Array] = [["lifts", "Remontées"], ["pistes", "Damage"], ["village", "Village"], ["snow", "Neige de culture"], ["staff", "Personnel"], ["hotel", "Services hôteliers"], ["marketing", "Publicité"], ["transport", "Transports"]]

var report: Dictionary = {}
var options: Dictionary = {}
var price: int = Economy.DEFAULT_TICKET_PRICE
var _price_label: Label
var _price_minus: Button
var _price_plus: Button
var _new_game_button: Button
var _new_game_armed_ms: int = -100000


func _ready() -> void:
	layer = 20
	close_on_outside = false
	super._ready()


## report : dictionnaire de ResortSim.daily_report() / day_ended. options (facultatives) :
##   suggested_price: int (prix conseillé, ResortSim.suggested_ticket_price()),
##   price_enabled: bool (réglage du prix visible ; ex. progression.is_unlocked("ticket_price")), défaut true,
##   stars: int (étoiles de la station = Progression.tier()), new_game: bool (lien « Nouvelle partie », défaut true).
func show_report(p_report: Dictionary, p_options: Dictionary = {}) -> void:
	report = p_report.duplicate(true)
	options = p_options.duplicate()
	_event_choice = ""
	price = int(report.get("ticket_price", Economy.DEFAULT_TICKET_PRICE))
	_rebuild()
	open_sheet()


func hide_report() -> void:
	close_sheet()


func _build_content(_c: bool) -> void:
	_make_sheet()
	_rebuild()


func _rebuild() -> void:
	if _content == null:
		return
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_price_label = null
	var w: float = sheet_inner_width()
	var profit: int = int(report.get("profit", 0))
	var stars: int = int(options.get("stars", report.get("stars", 0)))

	# Étape 13 : carte postale du soir en tête du bilan (papier crème, titre en capitales).
	_content.add_child(_postcard_header(w))

	# En-tête.
	var head: HBoxContainer = make_hbox(8)
	var hv: VBoxContainer = make_vbox(-2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title: String = ("BILAN DU %s" % String(report["date"]).to_upper()) if report.has("date") else "BILAN DU JOUR %d" % int(report.get("day", 1))
	hv.add_child(make_label(title, "OverLabel"))
	hv.add_child(make_label(headline(report), "SheetTitle"))
	head.add_child(hv)
	var st: HBoxContainer = make_stars(stars, 18.0)
	st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(st)
	_content.add_child(head)

	# Bénéfice et visiteurs.
	var hero: PanelContainer = PanelContainer.new()
	hero.theme_type_variation = "CardPanel"
	var hh: HBoxContainer = make_hbox(10)
	hero.add_child(hh)
	var pv: VBoxContainer = make_vbox(-2)
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.add_child(make_label("Bénéfice" if profit >= 0 else "Perte", "SoftLabel"))
	var ph: HBoxContainer = make_hbox(6)
	var arrow: TrendArrow = TrendArrow.new(profit >= 0)
	ph.add_child(arrow)
	var pl: Label = make_label(signed_money(profit), "ProfitLabel")
	pl.name = "ProfitValue"
	if profit < 0:
		pl.add_theme_color_override("font_color", NEGATIVE)
		pl.add_theme_color_override("font_outline_color", NEGATIVE)
	ph.add_child(pl)
	pv.add_child(ph)
	hh.add_child(pv)
	var sep: ColorRect = ColorRect.new()
	sep.color = Color(AltitudeTheme.BRASS, 0.45)
	sep.custom_minimum_size = Vector2(1.0, 40.0)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(sep)
	var vv: VBoxContainer = make_vbox(-2)
	vv.add_child(make_label("Visiteurs", "SoftLabel", HORIZONTAL_ALIGNMENT_RIGHT))
	var vh: HBoxContainer = make_hbox(6, BoxContainer.ALIGNMENT_END)
	var vi: HudIcon = HudIcon.new(HudIcon.Kind.VISITOR, 22.0)
	vi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vh.add_child(vi)
	vh.add_child(make_label(Hud.format_thousands(int(report.get("visitors", 0))), "ValueLabel"))
	vv.add_child(vh)
	hh.add_child(vv)
	_content.add_child(hero)

	# Recettes et dépenses, côte à côte.
	var money_row: HBoxContainer = make_hbox(16)
	var rev: VBoxContainer = _money_block("Recettes", REVENUE_ROWS, report.get("revenue", {}),
			int(report.get("revenue_total", 0)), true)
	var exp_box: VBoxContainer = _money_block("Dépenses", EXPENSE_ROWS, report.get("expenses", {}),
			int(report.get("expenses_total", 0)), false)
	rev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rev.size_flags_stretch_ratio = 1.0
	exp_box.size_flags_stretch_ratio = 1.0
	money_row.add_child(rev)
	money_row.add_child(exp_box)
	_content.add_child(money_row)

	# Satisfaction.
	# Sans visiteur, la satisfaction n'a pas de sens : jauge vide et « – », jamais un faux succès.
	var sat: int = int(report.get("satisfaction", 0))
	var nobody: bool = int(report.get("visitors", 0)) <= 0
	var sh: HBoxContainer = make_hbox(10)
	sh.add_child(make_label("Satisfaction", "StrongLabel"))
	var bar: ProgressBarPt = ProgressBarPt.new(8.0)
	bar.name = "SatisfactionBar"
	bar.ratio = 0.0 if nobody else float(sat) / 100.0
	bar.fill = POSITIVE if sat >= 60 else (AltitudeTheme.BRASS if sat >= 40 else NEGATIVE)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(bar)
	var sl: Label = make_label("–" if nobody else "%d %%" % sat, "StrongLabel")
	sl.name = "SatisfactionValue"
	sh.add_child(sl)
	_content.add_child(sh)

	# Événements et météo (étape 5) : résultat du jour, météo et proposition pour demain.
	var ev_box: VBoxContainer = _event_block(w)
	if ev_box != null:
		_content.add_child(ev_box)

	# Étape 6 : fin de saison, neige, vacances, personnel et damage de nuit.
	_add_station_blocks(w)
	_add_hotel_block(w)
	_add_chains_block(w)
	_add_access_block(w)

	# Conseils.
	var tips: Array[Dictionary] = advice_list(report.get("complaints", []), 3)
	var tv: VBoxContainer = make_vbox(6)
	tv.add_child(make_label("POUR DEMAIN", "OverLabel"))
	if tips.is_empty():
		tv.add_child(make_wrapped("Rien à signaler. Les skieurs sont satisfaits.", "BodyLabel", w))
	for tip: Dictionary in tips:
		var row: HBoxContainer = make_hbox(10)
		var dot: Bullet = Bullet.new()
		row.add_child(dot)
		var rv: VBoxContainer = make_vbox(0)
		rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rv.add_child(make_wrapped(String(tip["problem"]), "StrongLabel", w - 22.0))
		rv.add_child(make_wrapped(String(tip["advice"]), "SoftLabel", w - 22.0))
		row.add_child(rv)
		tv.add_child(row)
	_content.add_child(tv)

	# Prix du forfait.
	if bool(options.get("price_enabled", true)):
		var pp: PanelContainer = PanelContainer.new()
		pp.theme_type_variation = "SoftPanel"
		var prow: HBoxContainer = make_hbox(8)
		pp.add_child(prow)
		var pvb: VBoxContainer = make_vbox(-2)
		pvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pvb.add_child(make_label("Prix du forfait", "StrongLabel"))
		if options.has("suggested_price"):
			# Monnaie du jeu : l'icône de pièce, jamais « € ».
			var sug: HBoxContainer = make_hbox(4)
			sug.add_child(make_label("Conseillé :", "SoftLabel"))
			sug.add_child(HudIcon.new(HudIcon.Kind.COIN, 14.0))
			sug.add_child(make_label("%d" % int(options["suggested_price"]), "SoftLabel"))
			pvb.add_child(sug)
		prow.add_child(pvb)
		_price_minus = make_button("–", "RoundButton")
		_price_minus.tooltip_text = "Baisser le prix"
		_price_minus.pressed.connect(_change_price.bind(-PRICE_STEP))
		prow.add_child(_price_minus)
		var pcoin: HudIcon = HudIcon.new(HudIcon.Kind.COIN, 20.0)
		pcoin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prow.add_child(pcoin)
		_price_label = make_label("", "BigLabel", HORIZONTAL_ALIGNMENT_CENTER)
		_price_label.custom_minimum_size.x = 44.0
		prow.add_child(_price_label)
		_price_plus = make_button("+", "RoundButton")
		_price_plus.tooltip_text = "Augmenter le prix"
		_price_plus.pressed.connect(_change_price.bind(PRICE_STEP))
		prow.add_child(_price_plus)
		_content.add_child(pp)
		_update_price()

	# Nouvelle partie : discret, en bas du bilan, confirmé par un second toucher.
	_new_game_button = null
	if bool(options.get("new_game", true)):
		_new_game_button = make_button("", "SkipButton", Vector2(0.0, TOUCH_MIN))
		_new_game_button.name = "NewGameButton"
		_new_game_button.add_theme_color_override("font_color", AltitudeTheme.SLATE_SOFT)
		_new_game_button.add_theme_color_override("font_hover_color", AltitudeTheme.SLATE)
		_new_game_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_new_game_button.pressed.connect(_on_new_game)
		_content.add_child(_new_game_button)
		_new_game_armed_ms = -100000
		_update_new_game()

	# Pied toujours visible : le bouton ne défile jamais hors de l'écran.
	for c: Node in _footer.get_children():
		_footer.remove_child(c)
		c.queue_free()
	var next: Button = make_button("Journée suivante", "PrimaryButton", Vector2(0.0, 52.0))
	next.name = "NextButton"
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next.pressed.connect(_on_next)
	_footer.add_child(next)
	_footer.visible = true
	_place_sheet()


func _money_block(title: String, rows: Array[Array], values: Variant, total: int, income: bool) -> VBoxContainer:
	var v: VBoxContainer = make_vbox(2)
	var vals: Dictionary = values if values is Dictionary else {}
	var head: HBoxContainer = make_hbox(8)
	var t: Label = make_label(title, "StrongLabel")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var tot: Label = make_label(signed_money(total if income else -total), "PositiveLabel" if income else "NegativeLabel")
	head.add_child(tot)
	v.add_child(head)
	var line: ColorRect = ColorRect.new()
	line.color = Color(AltitudeTheme.BRASS, 0.35)
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(line)
	for r: Array in rows:
		var amount: int = int(vals.get(String(r[0]), 0))
		if amount == 0 and (not income or String(r[0]) == "events" or String(r[0]) == "transport"):
			continue
		var h: HBoxContainer = make_hbox(8)
		var l: Label = make_label(String(r[1]), "SoftLabel")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(make_label(Hud.format_thousands(amount) if amount == 0 else signed_money(amount if income else -amount), "SoftLabel"))
		v.add_child(h)
	return v


func _change_price(delta: int) -> void:
	var np: int = clampi(price + delta, Economy.MIN_TICKET_PRICE, Economy.MAX_TICKET_PRICE)
	if np == price:
		return
	price = np
	_update_price()
	if _price_label != null and is_inside_tree():
		_price_label.pivot_offset = _price_label.size * 0.5
		var tw: Tween = _price_label.create_tween()
		tw.tween_property(_price_label, "scale", Vector2(1.12, 1.12), 0.07)
		tw.tween_property(_price_label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK)
	ticket_price_requested.emit(price)


func _on_new_game() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _new_game_armed_ms <= NEW_GAME_CONFIRM_MS:
		_new_game_armed_ms = -100000
		new_game_requested.emit()
		close_sheet()
		return
	_new_game_armed_ms = now
	_update_new_game()
	if is_inside_tree():
		get_tree().create_timer(float(NEW_GAME_CONFIRM_MS) / 1000.0).timeout.connect(_update_new_game)


func _update_new_game() -> void:
	if _new_game_button == null or not is_instance_valid(_new_game_button):
		return
	var armed: bool = Time.get_ticks_msec() - _new_game_armed_ms <= NEW_GAME_CONFIRM_MS
	_new_game_button.text = "Toucher encore pour tout effacer" if armed else "Nouvelle partie…"
	_new_game_button.add_theme_color_override("font_color", NEGATIVE if armed else AltitudeTheme.SLATE_SOFT)


func _update_price() -> void:
	if _price_label == null:
		return
	_price_label.text = "%d" % price
	_price_minus.disabled = price <= Economy.MIN_TICKET_PRICE
	_price_plus.disabled = price >= Economy.MAX_TICKET_PRICE


func _on_next() -> void:
	next_day_pressed.emit()
	close_sheet()


## Titre court selon la journée.
## Carte postale (Postcard) cadrée en bandeau, bord de papier crème, légende en capitales.
## options["postcard"] choisit le moment (défaut : heure dorée ; nuit étoilée si la journée finit tard).
func _postcard_header(w: float) -> Control:
	var moment: String = String(options.get("postcard", Postcard.EVENING))
	var band: Rect2 = Rect2(0.0, 220.0, 600.0, 270.0)
	var h: float = roundf((w - 12.0) * band.size.y / band.size.x)
	var paper: PanelContainer = PanelContainer.new()
	paper.add_theme_stylebox_override("panel", AltitudeTheme._flat(Postcard.PAPER, Color(Postcard.INK, 0.25), 1, 6))
	paper.custom_minimum_size = Vector2(w, h + 12.0)
	var m: MarginContainer = MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 6)
	paper.add_child(m)
	var pic: TextureRect = TextureRect.new()
	var dpi: float = 2.0 if get_viewport() == null else maxf(1.0, get_viewport().get_visible_rect().size.x / 390.0 * 2.0)
	pic.texture = Postcard.texture(moment, band, Vector2i(int((w - 12.0) * dpi), int(h * dpi)))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.custom_minimum_size = Vector2(w - 12.0, h)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(pic)
	var cap: Label = Label.new()
	cap.text = "%s · CARTE DU SOIR" % Postcard.caption(moment)
	var fv: FontVariation = FontVariation.new()
	fv.base_font = AltitudeTheme.display_font()
	fv.spacing_glyph = 3
	cap.add_theme_font_override("font", fv)
	cap.add_theme_font_size_override("font_size", 13)
	cap.add_theme_color_override("font_color", Postcard.PAPER)
	cap.add_theme_color_override("font_outline_color", Color(Postcard.INK, 0.9))
	cap.add_theme_constant_override("outline_size", 6)
	cap.position = Vector2(10.0, 8.0)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.add_child(cap)
	return paper


static func headline(r: Dictionary) -> String:
	var profit: int = int(r.get("profit", 0))
	var sat: int = int(r.get("satisfaction", 0))
	if int(r.get("visitors", 0)) == 0:
		return "Station encore vide"
	if profit >= 0 and sat >= 60:
		return "Belle journée"
	if profit >= 0:
		return "Journée rentable"
	if sat >= 60:
		return "Skieurs contents, caisse vide"
	return "Journée difficile"


## Transforme les plaintes de ResortSim.top_complaints en {problem, advice} : une action concrète.
static func advice_list(complaints: Variant, count: int = 3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not complaints is Array:
		return out
	for c: Variant in complaints:
		if out.size() >= count:
			break
		# La simulation parle en « € » ; l'interface montre la pièce du jeu : on retire le symbole.
		var text: String = String(c).replace(" €", "").replace("€", "")
		out.append({"problem": text, "advice": advice_for(text)})
	return out


static func advice_for(complaint: String) -> String:
	var c: String = complaint.to_lower()
	var rules: Array[Array] = [
		["aucune remontée", "Touche Remontées et trace un téléski depuis le village."],
		["aucune piste reliée", "Trace une piste qui part du sommet d'une remontée."],
		["aucune piste facile", "Trace une piste en pente douce : elle sera verte ou bleue."],
		["aucune piste verte", "Ajoute une piste verte, en pente douce, pour les débutants."],
		["desservie par aucune", "Fais partir cette piste près du sommet d'une remontée."],
		["ne part du sommet", "Trace une piste qui démarre au sommet de cette remontée."],
		["files d'attente", "Ajoute une remontée à côté, ou un télésiège qui transporte plus."],
		["coincés", "Ajoute une piste facile qui part de ce sommet."],
		["pas de restaurant", "Ouvre Village et construis un restaurant."],
		["restaurants saturés", "Améliore ton restaurant ou construis-en un deuxième."],
		["pas de magasin de location", "Construis une location de skis au village."],
		["plus de skis", "Améliore la location de skis pour louer plus de paires."],
		["forfait trop cher", "Baisse le prix du forfait vers le prix conseillé."],
		["parking plein", "Agrandis le parking ou construis-en un autre."],
		["billetterie saturée", "Améliore la billetterie pour vendre plus de forfaits."],
		["pas assez de neige", "Pose des canons à neige sur cette piste (outil Pistes, bouton Canons)."],
		["pisteurs", "Embauche des pisteurs-secouristes : bloc Personnel, plus bas dans ce bilan."],
		["accident", "Embauche des pisteurs-secouristes : bloc Personnel, plus bas dans ce bilan."],
		["bosselées", "Passe le damage de nuit en « Complet » dans ce bilan."],
		["mauvais état", "Choisis cette piste dans « Pistes à damer », plus bas dans ce bilan."],
		["neige dégradée", "Ajoute des dameuses et dame d'abord les pistes les plus abîmées."],
	]
	for r: Array in rules:
		if c.contains(String(r[0])):
			return String(r[1])
	return "Regarde ce point en priorité demain."


## Flèche de tendance (haut = bénéfice, bas = perte) : la forme double la couleur.
class TrendArrow extends Control:
	var up: bool = true

	func _init(p_up: bool = true) -> void:
		up = p_up
		custom_minimum_size = Vector2(18.0, 18.0)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var s: float = minf(size.x, size.y) * 0.5
		var col: Color = ProgressionSheet.POSITIVE if up else ProgressionSheet.NEGATIVE
		var d: float = -1.0 if up else 1.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, d * s), c + Vector2(s * 0.9, 0),
				c + Vector2(-s * 0.9, 0)]), col)
		var y0: float = c.y if up else c.y - s
		draw_rect(Rect2(c.x - s * 0.28, y0, s * 0.56, s), col)


## Puce laiton (losange) devant un conseil.
class Bullet extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(12.0, 18.0)
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = Vector2(size.x * 0.5, 10.0)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, 0), c + Vector2(0, 5), c + Vector2(-5, 0)]), AltitudeTheme.BRASS)


# --- Événements et météo (étape 5, ResortEvents) ----------------------------------------------------

var _event_choice: String = ""      ## "" (en attente), "accepted", "declined", "no_money"


## Réponse de Main après « Organiser » / « Non merci » : "accepted", "declined" ou "no_money".
func set_event_choice(choice: String) -> void:
	_event_choice = choice
	_rebuild()


func _event_block(w: float) -> VBoxContainer:
	var res: Dictionary = report.get("event_result", {})
	var offer: Dictionary = report.get("event_offer", {})
	var wn: int = int(report.get("weather_next", ResortEvents.NONE))
	if res.is_empty() and offer.is_empty() and wn == ResortEvents.NONE:
		return null
	var v: VBoxContainer = make_vbox(6)
	v.name = "EventBlock"
	if not res.is_empty():
		v.add_child(make_label(String(res.get("name", "")).to_upper(), "OverLabel"))
		var line: String = "%s visiteurs (+%s grâce à l'événement) · bilan %s · renommée +%d" % [
			Hud.format_thousands(int(res.get("visitors", 0))), Hud.format_thousands(int(res.get("extra_visitors", 0))),
			signed_money(int(res.get("profit", 0))), int(res.get("reputation", 0))]
		if bool(res.get("bad_weather", false)):
			line += " · gâché par le mauvais temps"
		v.add_child(make_wrapped(line, "BodyLabel", w))
	if wn != ResortEvents.NONE:
		var ws: Dictionary = ResortEvents.weather_spec(wn)
		var pct: int = int(round((float(ws["demand"]) - 1.0) * 100.0))
		var wh: HBoxContainer = make_hbox(8)
		wh.add_child(WeatherIcon.new(wn))
		var wv: VBoxContainer = make_vbox(-2)
		wv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wv.add_child(make_wrapped("Météo demain : %s" % String(ws["name"]), "StrongLabel", w - 30.0))
		wv.add_child(make_label("%+d %% de visiteurs" % pct, "PositiveLabel" if pct >= 0 else "NegativeLabel"))
		wh.add_child(wv)
		v.add_child(wh)
	if not offer.is_empty():
		var card: PanelContainer = PanelContainer.new()
		card.name = "EventOffer"
		card.theme_type_variation = "CardPanel"
		var cv: VBoxContainer = make_vbox(6)
		card.add_child(cv)
		cv.add_child(make_label("DEMAIN", "OverLabel"))
		cv.add_child(make_wrapped(String(offer.get("name", "")), "SheetTitle", w - 24.0))
		cv.add_child(make_wrapped(String(offer.get("text", "")), "SoftLabel", w - 24.0))
		if _event_choice == "accepted":
			cv.add_child(make_label("Programmé pour demain", "PositiveLabel"))
		elif _event_choice == "declined":
			cv.add_child(make_label("Proposition refusée", "SoftLabel"))
		else:
			if _event_choice == "no_money":
				cv.add_child(make_label("Pas assez d'argent pour l'organiser", "NegativeLabel"))
			var bh: HBoxContainer = make_hbox(10)
			var yes: Button = make_button("Organiser · %s" % Hud.format_thousands(int(offer.get("cost", 0))), "BrassButton", Vector2(0.0, TOUCH_MIN))
			yes.name = "EventAccept"
			yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			yes.pressed.connect(func() -> void: event_accept_requested.emit())
			bh.add_child(yes)
			var no: Button = make_button("Non merci", "GhostButton", Vector2(0.0, TOUCH_MIN))
			no.name = "EventDecline"
			no.pressed.connect(func() -> void: event_decline_requested.emit())
			bh.add_child(no)
			cv.add_child(bh)
		v.add_child(card)
	return v


## Pictogramme météo dessiné (soleil, flocon, nuage) : la forme double le texte.
class WeatherIcon extends Control:
	var kind: int = 0

	func _init(p_kind: int = 0) -> void:
		kind = p_kind
		custom_minimum_size = Vector2(22.0, 22.0)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		match kind:
			ResortEvents.Weather.SUNNY:
				var sun: Color = Color("E0A526")
				draw_circle(c, 5.5, sun)
				for i: int in 8:
					var a: float = TAU * float(i) / 8.0
					draw_line(c + Vector2.from_angle(a) * 7.5, c + Vector2.from_angle(a) * 10.0, sun, 2.0, true)
			ResortEvents.Weather.FRESH_SNOW:
				var ice: Color = Color("4F86B8")
				for i: int in 3:
					var a: float = PI * float(i) / 3.0
					draw_line(c - Vector2.from_angle(a) * 9.0, c + Vector2.from_angle(a) * 9.0, ice, 2.0, true)
			_:
				var grey: Color = Color("6B7884")
				draw_circle(c + Vector2(-4.0, 1.0), 5.0, grey)
				draw_circle(c + Vector2(3.0, -2.0), 6.5, grey)
				draw_rect(Rect2(c.x - 9.0, c.y + 1.0, 17.0, 5.0), grey)


# --- Neige, saison, personnel (étape 6 : SnowCover, SeasonCalendar, ResortStaff) ---------------------

## Réponse de Main après un réglage : effectifs et coûts à jour (ResortSim.staff_info()).
func set_staff_info(info: Dictionary) -> void:
	report["staff"] = info.duplicate()
	_rebuild()


func _add_station_blocks(w: float) -> void:
	var sr: Dictionary = report.get("season_report", {})
	if not sr.is_empty():
		var card: PanelContainer = PanelContainer.new()
		card.name = "SeasonReport"
		card.theme_type_variation = "CardPanel"
		var cv: VBoxContainer = make_vbox(6)
		card.add_child(cv)
		cv.add_child(make_label("FIN DE LA SAISON %d" % int(sr.get("season", 1)), "OverLabel"))
		var sh: HBoxContainer = make_hbox(8)
		var st: Label = make_label("Note de la saison", "SheetTitle")
		st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sh.add_child(st)
		sh.add_child(make_stars(int(sr.get("stars", 1)), 18.0))
		cv.add_child(sh)
		cv.add_child(make_wrapped("%s visiteurs en %d jours · bilan %s · satisfaction moyenne %d %%" % [
			Hud.format_thousands(int(sr.get("visitors", 0))), int(sr.get("days", 0)),
			signed_money(int(sr.get("profit", 0))), int(sr.get("satisfaction", 0))], "BodyLabel", w - 24.0))
		cv.add_child(make_wrapped("Meilleur jour : %s (%s visiteurs)" % [String(sr.get("best_date", "")),
			Hud.format_thousands(int(sr.get("best_visitors", 0)))], "SoftLabel", w - 24.0))
		cv.add_child(make_wrapped("Réouverture le 15 décembre. La station et la trésorerie sont conservées ; la neige est revenue.", "SoftLabel", w - 24.0))
		_content.add_child(card)

	var v: VBoxContainer = make_vbox(6)
	v.name = "StationBlock"
	var snow: Dictionary = report.get("snow", {})
	if not snow.is_empty():
		v.add_child(make_label("NEIGE", "OverLabel"))
		v.add_child(make_wrapped("Demain matin : %d cm en haut, %d cm en bas" % [int(snow.get("high", 0)), int(snow.get("low", 0))], "StrongLabel", w))
		var closed: Array = snow.get("closed", [])
		if not closed.is_empty():
			var names: PackedStringArray = PackedStringArray()
			for n: Variant in closed:
				names.append(String(n))
			v.add_child(make_wrapped("Fermée%s faute de neige : %s. Pose des canons à neige (outil Pistes, bouton Canons)." % [
				"s" if names.size() > 1 else "", ", ".join(names)], "NegativeLabel", w))
		elif int(snow.get("cannons", 0)) > 0:
			v.add_child(make_wrapped("%d piste%s équipée%s de canons à neige" % [int(snow["cannons"]),
				"s" if int(snow["cannons"]) > 1 else "", "s" if int(snow["cannons"]) > 1 else ""], "SoftLabel", w))
	if report.has("holiday"):
		v.add_child(make_wrapped(String(report["holiday"]), "PositiveLabel", w))
	if report.has("accident"):
		v.add_child(make_wrapped("Accident sur la piste %s : pas assez de pisteurs." % String(report["accident"]), "NegativeLabel", w))
	var staff: Dictionary = report.get("staff", {})
	if not staff.is_empty():
		var card2: PanelContainer = PanelContainer.new()
		card2.name = "StaffCard"
		card2.theme_type_variation = "SoftPanel"
		var sv: VBoxContainer = make_vbox(4)
		card2.add_child(sv)
		sv.add_child(make_label("PERSONNEL ET DAMAGE", "OverLabel"))
		var need: int = int(staff.get("patrollers_needed", 0))
		var pat: int = int(staff.get("patrollers", 0))
		sv.add_child(_staff_row("Pisteurs-secouristes", "Conseillés : %d" % need, "patrollers", pat, pat < need))
		var school: bool = bool(staff.get("has_school", false))
		sv.add_child(_staff_row("Moniteurs de ski", "Cours aux débutants" if school else "Utiles avec une école de ski",
			"instructors", int(staff.get("instructors", 0)), false))
		var gh: HBoxContainer = make_hbox(6)
		var gl: Label = make_label("Damage de nuit", "StrongLabel")
		gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gh.add_child(gl)
		var g: int = int(staff.get("grooming", 0))
		for i: int in ResortStaff.GROOMING_NAMES.size():
			var b: Button = make_button(ResortStaff.GROOMING_NAMES[i], "BrassButton" if i == g else "GhostButton")
			b.name = "Grooming%d" % i
			b.pressed.connect(func() -> void: staff_change_requested.emit("grooming", i))
			gh.add_child(b)
		sv.add_child(gh)
		var full_note: String = "complet : pistes parfaites" if g == ResortStaff.Grooming.FULL else "léger : bosses après la neige"
		sv.add_child(make_wrapped("Prochain bilan : salaires %s · damage %s (%s)" % [Hud.format_thousands(int(staff.get("wages", 0))),
			Hud.format_thousands(int(staff.get("grooming_cost", 0))), full_note], "SoftLabel", w - 24.0))
		if staff.has("groom_pistes"):
			_add_groom_block(sv, staff, w - 24.0)
		v.add_child(card2)
	if v.get_child_count() > 0:
		_content.add_child(v)
	else:
		v.queue_free()


## Étape 11 : dameuses et choix des pistes à damer cette nuit (les plus abîmées sont proposées d'abord).
func _add_groom_block(sv: VBoxContainer, staff: Dictionary, w: float) -> void:
	var cap: int = int(staff.get("groom_capacity", 0))
	var per: int = PisteGrooming.PISTES_PER_GROOMER[clampi(int(staff.get("grooming", 0)), 0, 1)]
	sv.add_child(_staff_row("Dameuses", "%d piste%s par machine et par nuit" % [per, "s" if per > 1 else ""],
		"groomers", int(staff.get("groomers", 0)), cap == 0))
	var rows: Array = staff.get("groom_pistes", [])
	var planned: int = 0
	for r: Variant in rows:
		if bool((r as Dictionary).get("planned", false)):
			planned += 1
	var head: HBoxContainer = make_hbox(6)
	var hl: Label = make_label("Pistes à damer cette nuit · %d sur %d" % [planned, cap], "StrongLabel")
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hl)
	if bool(staff.get("groom_custom", false)):
		var auto: Button = make_button("Choix auto", "GhostButton")
		auto.name = "GroomAuto"
		auto.pressed.connect(func() -> void: staff_change_requested.emit("groom_auto", 0))
		head.add_child(auto)
	sv.add_child(head)
	for r: Variant in rows:
		var d: Dictionary = r
		var id: int = int(d.get("id", 0))
		var q: int = int(d.get("quality", 0))
		var on: bool = bool(d.get("planned", false))
		var row: HBoxContainer = make_hbox(6)
		row.name = "GroomRow%d" % id
		var tv: VBoxContainer = make_vbox(-2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(make_label("%s · %s" % [String(d.get("name", "")), Piste.difficulty_name(int(d.get("difficulty", 0)))], "BodyLabel"))
		tv.add_child(make_label("Neige %d/100 · %s" % [q, PisteGrooming.label(float(q))],
			"NegativeLabel" if float(q) < PisteGrooming.POOR else "SoftLabel"))
		row.add_child(tv)
		var b: Button = make_button("Damée" if on else "Damer", "BrassButton" if on else "GhostButton")
		b.name = "GroomPiste%d" % id
		b.disabled = not on and planned >= cap
		b.pressed.connect(func() -> void: staff_change_requested.emit("groom_piste", id))
		row.add_child(b)
		var drive: Button = make_button("Volant", "GhostButton")   # étape 13 : damer soi-même
		drive.name = "DrivePiste%d" % id
		drive.tooltip_text = "Prendre le volant de la dameuse"
		drive.pressed.connect(func() -> void: drive_requested.emit(id))
		row.add_child(drive)
		sv.add_child(row)
	if rows.is_empty():
		sv.add_child(make_wrapped("Aucune piste ouverte à damer.", "SoftLabel", w))


func _staff_row(title: String, sub: String, what: String, value: int, warn: bool) -> HBoxContainer:
	var row: HBoxContainer = make_hbox(6)
	var tv: VBoxContainer = make_vbox(-2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(make_label(title, "StrongLabel"))
	tv.add_child(make_label(sub, "NegativeLabel" if warn else "SoftLabel"))
	row.add_child(tv)
	var minus: Button = make_button("–", "RoundButton")
	minus.name = "%sMinus" % what
	minus.disabled = value <= 0
	minus.pressed.connect(func() -> void: staff_change_requested.emit(what, value - 1))
	row.add_child(minus)
	var l: Label = make_label("%d" % value, "BigLabel", HORIZONTAL_ALIGNMENT_CENTER)
	l.name = "%sValue" % what
	l.custom_minimum_size.x = 32.0
	row.add_child(l)
	var plus: Button = make_button("+", "RoundButton")
	plus.name = "%sPlus" % what
	plus.disabled = value >= (PisteGrooming.MAX_GROOMERS if what == "groomers" else ResortStaff.MAX_STAFF)
	plus.pressed.connect(func() -> void: staff_change_requested.emit(what, value + 1))
	row.add_child(plus)
	return row


## Étape 8 (lot hôtel) : panier moyen par visiteur, remplissage des hébergements, accès Hébergement et Marketing.
func _add_hotel_block(w: float) -> void:
	var card: PanelContainer = PanelContainer.new()
	card.name = "HotelBlock"
	card.theme_type_variation = "SoftPanel"
	var v: VBoxContainer = make_vbox(4)
	card.add_child(v)
	var basket: Dictionary = report.get("basket", {})
	if int(basket.get("total", 0)) > 0:
		var bh: HBoxContainer = make_hbox(8)
		var bl: Label = make_label("Panier moyen par visiteur", "StrongLabel")
		bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bh.add_child(bl)
		bh.add_child(HudIcon.new(HudIcon.Kind.COIN, 16.0))
		bh.add_child(make_label("%d" % int(basket["total"]), "BigLabel"))
		v.add_child(bh)
		var parts: PackedStringArray = PackedStringArray()
		for pair: Array in [["tickets", "forfait"], ["food", "repas"], ["rental", "location"], ["lodging", "nuits"], ["leisure", "loisirs et boutiques"]]:
			if int(basket.get(pair[0], 0)) > 0:
				parts.append("%s %d" % [pair[1], int(basket[pair[0]])])
		v.add_child(make_wrapped(" · ".join(parts), "SoftLabel", w - 24.0))
	var lodging: Dictionary = report.get("lodging", {})
	if int(lodging.get("beds", 0)) > 0:
		v.add_child(make_wrapped("Hébergements remplis à %d %% : %s nuits sur %s lits" % [int(lodging["rate"]),
			Hud.format_thousands(int(lodging["occupied"])), Hud.format_thousands(int(lodging["beds"]))], "StrongLabel", w - 24.0))
	var mk: Dictionary = report.get("marketing", {})
	if int(mk.get("demand_pct", 0)) > 0:
		v.add_child(make_wrapped("Publicité et offres : +%d %% de visiteurs" % int(mk["demand_pct"]), "PositiveLabel", w - 24.0))
	var row: HBoxContainer = make_hbox(8)
	for t: Array in [["lodging", "Hébergement"], ["marketing", "Marketing"]]:
		var b: Button = make_button(String(t[1]), "GhostButton")
		b.name = "Open_%s" % t[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: hotel_panel_requested.emit(String(t[0])))
		row.add_child(b)
	v.add_child(row)
	_content.add_child(card)


## Étape 14 (lot W) : ligne « Enseignes » (bénéfice du jour de toutes les enseignes du groupe, versé en caisse).
## options["chains"] = {net, revenue, costs, customers, by_site: {nom de station: €}} ; absent = rien.
func _add_chains_block(w: float) -> void:
	var c: Dictionary = options.get("chains", {})
	if c.is_empty():
		return
	var card: PanelContainer = PanelContainer.new()
	card.name = "ChainsBlock"
	card.theme_type_variation = "SoftPanel"
	var v: VBoxContainer = make_vbox(4)
	card.add_child(v)
	var row: HBoxContainer = make_hbox(8)
	var l: Label = make_label("Enseignes", "StrongLabel")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var net: int = int(c.get("net", 0))
	var nl: Label = make_label(signed_money(net), "PositiveLabel" if net >= 0 else "NegativeLabel")
	nl.name = "ChainsNet"
	row.add_child(nl)
	v.add_child(row)
	var parts: PackedStringArray = PackedStringArray()
	var by: Dictionary = c.get("by_site", {})
	for k: Variant in by:
		parts.append("%s %s" % [String(k), signed_money(int(by[k]))])
	v.add_child(make_wrapped("%s clients servis · recettes %s €, loyers et personnel %s €" % [Hud.format_thousands(int(c.get("customers", 0))),
		Hud.format_thousands(int(c.get("revenue", 0))), Hud.format_thousands(int(c.get("costs", 0)))], "SoftLabel", w - 24.0))
	if not parts.is_empty():
		v.add_child(make_wrapped(" · ".join(parts), "SoftLabel", w - 24.0))
	var b: Button = make_button("Enseignes", "GhostButton")
	b.name = "OpenChains"
	b.pressed.connect(func() -> void: chains_requested.emit())
	v.add_child(b)
	_content.add_child(card)


## Étape 15 : ligne « Accès » (voiture / train / avion, voyageurs, recette et coûts des transports).
func _add_access_block(w: float) -> void:
	var a: Dictionary = report.get("access", {})
	if a.is_empty():
		return
	var card: PanelContainer = PanelContainer.new()
	card.name = "AccessBlock"
	card.theme_type_variation = "SoftPanel"
	var v: VBoxContainer = make_vbox(4)
	card.add_child(v)
	var row: HBoxContainer = make_hbox(8)
	var l: Label = make_label("Accès", "StrongLabel")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var net: int = int(a.get("revenue", 0)) - int(a.get("costs", 0))
	row.add_child(make_label(signed_money(net), "PositiveLabel" if net >= 0 else "NegativeLabel"))
	v.add_child(row)
	var parts: PackedStringArray = PackedStringArray(["■ voiture %d %%" % int(round(float(a.get("car_share", 1.0)) * 100.0))])
	if int(a.get("rail", 0)) > 0 or int(a.get("level", 0)) > 0:
		parts.append("● %s en train" % Hud.format_thousands(int(a.get("rail", 0))))
	if int(a.get("air", 0)) > 0:
		parts.append("▲ %s en avion (%d vols)" % [Hud.format_thousands(int(a.get("air", 0))), int(a.get("flights", 0))])
	var al: Label = make_wrapped(" · ".join(parts), "BodyLabel", w - 24.0)
	al.name = "AccessLine"
	v.add_child(al)
	var sub: String = "%s · %d min de la gare à la station" % [String(a.get("link", "")), int(a.get("travel_min", 0))] if int(a.get("level", 0)) > 0 else ""
	if bool(a.get("snowy", false)) and int(a.get("level", 0)) > 0:
		sub += " · route enneigée : le train a fait le plein"
	if sub != "":
		v.add_child(make_wrapped(sub, "SoftLabel", w - 24.0))
	var b: Button = make_button("Accès et transports", "GhostButton")
	b.name = "OpenTransport"
	b.pressed.connect(func() -> void: transport_requested.emit())
	v.add_child(b)
	_content.add_child(card)
