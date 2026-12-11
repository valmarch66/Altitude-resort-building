class_name TransportPanel
extends ProgressionSheet
## Panneau « Accès et transports » (étape 15), en feuille du bas :
## - gare de vallée (halte → gare → Grande Ligne) : construire, agrandir ;
## - liaison gare → station : navettes (fréquence), télécabine, temps de trajet ;
## - part modale voiture / train / avion, trafic sur la route, voyageurs et recette d'hier ;
## - horaires du jour ; lignes du massif (relier deux stations du groupe) ; aéroport régional (lot Z).
## Agit sur `sim` (ResortSim.transport_action) et `group` (lignes, aéroport), paie sur la caisse de la station,
## puis émet `action` (la scène sauvegarde et recopie les liaisons du groupe dans la station).

signal action(kind: String)

var sim: ResortSim
var group: ResortGroup                 ## null hors carrière : pas de lignes ni d'aéroport
var site: String = ResortGroup.ORIGIN


func _ready() -> void:
	layer = 42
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


static func hm(m: float) -> String:
	var t: int = int(round(m))
	return "%d h %02d" % [t / 60, t % 60]


func _rebuild() -> void:
	if _content == null or sim == null:
		return
	var keep_scroll: int = _scroll.scroll_vertical if _scroll != null else 0
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var w: float = sheet_inner_width()
	var info: Dictionary = sim.access_info()
	var head: HBoxContainer = make_hbox(8)
	var hv: VBoxContainer = make_vbox(-2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(make_label("ACCÈS ET TRANSPORTS", "OverLabel"))
	var share: float = float(info["train_share"]) + float(info["air_share"])
	hv.add_child(make_wrapped("Tout en voiture" if share <= 0.0 else "%d %% des visiteurs sans voiture" % int(round(share * 100.0)), "SheetTitle", w - 60.0))
	head.add_child(hv)
	var close: Button = make_close_button()
	close.pressed.connect(close_sheet)
	head.add_child(close)
	_content.add_child(head)
	_station_card(info, w)
	if int(info["level"]) > 0:
		_link_card(info, w)
	_modal_card(info, w)
	if int(info["level"]) > 0:
		_schedule_card(info, w)
	_lifts_card(w)
	if group != null:
		_lines_card(w)
	_extra_cards(info, w)
	_place_sheet()
	if _scroll != null:
		_scroll.set_deferred("scroll_vertical", keep_scroll)


## Lot Z : aéroport régional du groupe (construire, agrandir, vols du jour, liaison de cette station).
func _extra_cards(_info: Dictionary, w: float) -> void:
	if group == null:
		return
	var gt: GroupTransport = group.transport
	var v: VBoxContainer = _card("AÉROPORT RÉGIONAL")
	v.add_child(make_label(GroupTransport.AIRPORT_NAMES[gt.airport], "StrongLabel"))
	if gt.airport == 0:
		v.add_child(make_wrapped("Un aéroport en fond de vallée, pour tout le groupe : clientèle aisée et internationale pour chaque station reliée.", "SoftLabel", w - 24.0))
	else:
		v.add_child(make_wrapped(GroupTransport.AIRPORT_TEXT[gt.airport] + " Entretien %s €/jour, partagé entre les stations reliées." % Hud.format_thousands(GroupTransport.AIRPORT_UPKEEP[gt.airport]), "SoftLabel", w - 24.0))
	if gt.airport < GroupTransport.AIRPORT_COST.size() - 1:
		var c: int = gt.airport_next_cost()
		var b: Button = make_button("%s %s · %s €" % ["Construire :" if gt.airport == 0 else "Agrandir :", GroupTransport.AIRPORT_NAMES[gt.airport + 1].to_lower(), Hud.format_thousands(c)],
			"PrimaryButton" if sim.economy.money >= c else "Button", Vector2(0.0, TOUCH_MIN))
		b.name = "BuildAirport"
		b.disabled = sim.economy.money < c
		b.pressed.connect(func() -> void:
			if gt.upgrade_airport(sim.economy):
				action.emit("airport")
			_rebuild())
		v.add_child(b)
	if gt.airport == 0:
		return
	var fl: Array[Dictionary] = gt.flights(sim.clock.day)
	var cities: PackedStringArray = PackedStringArray()
	for f: Dictionary in fl:
		if not cities.has(String(f["city"])):
			cities.append(String(f["city"]))
	v.add_child(make_wrapped("Aujourd'hui : %d vols · %s" % [fl.size(), ", ".join(cities)], "BodyLabel", w - 24.0))
	var cur: String = String(gt.air_links.get(site, ""))
	v.add_child(make_label("Liaison de %s : %s" % [group.display_name(site), "aucune" if cur == "" else String((GroupTransport.AIR_LINKS[cur] as Dictionary)["name"]).to_lower()], "StrongLabel"))
	for mode: String in GroupTransport.AIR_LINK_ORDER:
		var ld: Dictionary = GroupTransport.AIR_LINKS[mode]
		var reason: String = gt.air_link_block_reason(site, mode, sim.transport.level > 0, sim.economy.money)
		var mb: Button = make_button("%s · %d min · %s €" % [String(ld["name"]), int(ld["minutes"]), Hud.format_thousands(int(ld["cost"]))],
			"BrassButton" if cur == mode else "Button", Vector2(0.0, TOUCH_MIN))
		mb.name = "AirLink_" + mode
		mb.disabled = reason != ""
		mb.pressed.connect(func() -> void:
			if gt.set_air_link(site, mode, sim.transport.level > 0, sim.economy):
				action.emit("air_link")
			_rebuild())
		v.add_child(mb)
		if reason != "" and cur != mode:
			v.add_child(make_label(reason, "SoftLabel"))
	var air: Dictionary = gt.air_for(site, sim.clock.day)
	if not air.is_empty():
		v.add_child(make_wrapped("Transfert %d min : +%d %% de clientèle, jusqu'à %d voyageurs par jour en avion." % [int(air["minutes"]),
			int(round(float(air["demand"]) * 100.0)), int(air["seats"])], "SoftLabel", w - 24.0))


func _card(title: String) -> VBoxContainer:
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	_content.add_child(card)
	var v: VBoxContainer = make_vbox(6)
	card.add_child(v)
	v.add_child(make_label(title, "OverLabel"))
	return v


func _do(what: String) -> void:
	if sim.transport_action(what):
		action.emit(what)
	_rebuild()


func _station_card(info: Dictionary, w: float) -> void:
	var tr: StationTransport = sim.transport
	var v: VBoxContainer = _card("GARE DE VALLÉE")
	var lv: int = tr.level
	v.add_child(make_label(StationTransport.LEVEL_NAMES[lv], "StrongLabel"))
	if lv == 0:
		v.add_child(make_wrapped("Aujourd'hui tout le monde monte en voiture. Une gare au bas de la route soulage les bouchons, "
			+ "amène des citadins et des séjours, surtout quand la route est enneigée.", "SoftLabel", w - 24.0))
	else:
		v.add_child(make_wrapped("%s Jusqu'à %s voyageurs par jour. Entretien %s €/jour (liaison comprise)." % [StationTransport.LEVEL_TEXT[lv],
			Hud.format_thousands(int(info["seats"])), Hud.format_thousands(int(info["costs"]))], "SoftLabel", w - 24.0))
	if lv < StationTransport.BUILD_COST.size() - 1:
		var reason: String = tr.build_block_reason(sim.economy.money)
		var b: Button = make_button("%s %s · %s €" % ["Construire la" if lv == 0 else "Passer en", StationTransport.LEVEL_NAMES[lv + 1].to_lower() if lv == 0 else StationTransport.LEVEL_NAMES[lv + 1],
			Hud.format_thousands(tr.next_cost())], "PrimaryButton" if reason == "" else "Button", Vector2(0.0, TOUCH_MIN))
		b.name = "BuildStation"
		b.disabled = reason != ""
		b.pressed.connect(_do.bind("build"))
		v.add_child(b)
		v.add_child(make_wrapped(StationTransport.LEVEL_TEXT[lv + 1] + ("" if reason == "" else " (%s)" % reason), "SoftLabel", w - 24.0))


func _link_card(info: Dictionary, w: float) -> void:
	var tr: StationTransport = sim.transport
	var v: VBoxContainer = _card("DE LA GARE À LA STATION")
	var row: HBoxContainer = make_hbox(8)
	var l: Label = make_label(String(info["link"]), "StrongLabel")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var tl: Label = make_label("%d min" % int(info["travel_min"]), "ValueLabel")
	tl.name = "TravelTime"
	row.add_child(tl)
	v.add_child(row)
	if not tr.gondola:
		var sr: HBoxContainer = make_hbox(6)
		for i: int in StationTransport.SHUTTLE_PER_HOUR.size():
			var txt: String = "Aucune" if i == 0 else "%d/h" % StationTransport.SHUTTLE_PER_HOUR[i]
			var b: Button = make_button(txt, "BrassButton" if tr.shuttle == i else "GhostButton", Vector2(0.0, TOUCH_MIN))
			b.name = "Shuttle%d" % i
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = i > tr.shuttle and tr.shuttle_cost(i) > sim.economy.money
			b.pressed.connect(_do.bind("shuttle:%d" % i))
			sr.add_child(b)
		v.add_child(sr)
		var nxt: int = mini(tr.shuttle + 1, 3)
		v.add_child(make_wrapped("Navettes : %s €/jour. Plus fréquentes : %s € (attente plus courte)." % [StationTransport.SHUTTLE_UPKEEP[tr.shuttle],
			Hud.format_thousands(tr.shuttle_cost(nxt))] if tr.shuttle < 3 else "Navettes au plus fréquent : %d €/jour." % StationTransport.SHUTTLE_UPKEEP[3], "SoftLabel", w - 24.0))
		var g: Button = make_button("Télécabine gare → station · %s €" % Hud.format_thousands(StationTransport.GONDOLA_COST), "Button", Vector2(0.0, TOUCH_MIN))
		g.name = "BuyGondola"
		g.disabled = sim.economy.money < StationTransport.GONDOLA_COST
		g.pressed.connect(_do.bind("gondola"))
		v.add_child(g)
		v.add_child(make_wrapped("%d minutes de trajet, sans attente ; entretien %d €/jour." % [StationTransport.GONDOLA_MIN, StationTransport.GONDOLA_UPKEEP], "SoftLabel", w - 24.0))


func _modal_card(info: Dictionary, w: float) -> void:
	var v: VBoxContainer = _card("COMMENT ILS VIENNENT")
	var t: float = float(info["train_share"])
	var a: float = float(info["air_share"])
	var split: Split = Split.new(1.0 - t - a, t, a)
	split.name = "ModalSplit"
	split.custom_minimum_size = Vector2(0.0, 16.0)
	v.add_child(split)
	var parts: PackedStringArray = PackedStringArray(["■ voiture %d %%" % int(round((1.0 - t - a) * 100.0)), "● train %d %%" % int(round(t * 100.0))])
	if a > 0.0:
		parts.append("▲ avion %d %%" % int(round(a * 100.0)))
	v.add_child(make_label(" · ".join(parts), "BodyLabel"))
	v.add_child(make_wrapped("Route : %d voitures par jour pour %d%s." % [int(round(float(info["cars"]))), int(round(float(info["road_cap"]))),
		" · bouchons" if float(info["congestion"]) > 1.0 else ""], "SoftLabel", w - 24.0))
	if bool(info["snowy"]) and int(info["level"]) > 0:
		v.add_child(make_wrapped("Neige sur la route aujourd'hui : plus de monde prend le train.", "SoftLabel", w - 24.0))
	var last: Dictionary = info["last"]
	if not last.is_empty():
		v.add_child(make_wrapped("Hier : %s voyageurs en train%s · billets +%s € · transports −%s €." % [Hud.format_thousands(int(last.get("rail", 0))),
			(", %s en avion" % Hud.format_thousands(int(last.get("air", 0)))) if int(last.get("air", 0)) > 0 else "",
			Hud.format_thousands(int(last.get("revenue", 0))), Hud.format_thousands(int(last.get("costs", 0)))], "SoftLabel", w - 24.0))


func _schedule_card(info: Dictionary, w: float) -> void:
	var v: VBoxContainer = _card("HORAIRES DU JOUR")
	var now: float = sim.clock.minutes
	for t: Variant in info["schedule"]:
		var d: Dictionary = t
		var arr: bool = String(d["kind"]) == "arr"
		var row: HBoxContainer = make_hbox(8)
		var tl: Label = make_label(hm(float(d["minute"])), "StrongLabel")
		tl.custom_minimum_size.x = 64.0
		row.add_child(tl)
		var txt: String = ("Arrivée de %s" if arr else "Départ vers %s") % String(d["from"])
		if bool(d["grand"]):
			txt += " · Grande Ligne"
		var l: Label = make_label(txt, "SoftLabel" if float(d["minute"]) < now else "BodyLabel")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		v.add_child(row)
	if StationTransport.is_busy_day(sim.clock.day):
		v.add_child(make_wrapped("Week-end ou vacances : trains en plus et rames allongées.", "SoftLabel", w - 24.0))


## Accès aux remontées depuis le front de neige : skibus, routes + parkings, fréquentation de chaque remontée.
func _lifts_card(w: float) -> void:
	if sim.ski_area == null or sim.ski_area.lifts.is_empty():
		return
	var tr: StationTransport = sim.transport
	var v: VBoxContainer = _card("ACCÈS AUX REMONTÉES")
	v.add_child(make_wrapped("Plus une remontée est loin du front de neige, moins on la prend. Skibus, routes avec parking et pistes "
		+ "de liaison rapprochent les secteurs éloignés.", "SoftLabel", w - 24.0))
	var sr: HBoxContainer = make_hbox(6)
	for i: int in StationTransport.SKIBUS_PER_HOUR.size():
		var b: Button = make_button("Pas de skibus" if i == 0 else "%d/h" % StationTransport.SKIBUS_PER_HOUR[i], "BrassButton" if tr.skibus == i else "GhostButton", Vector2(0.0, TOUCH_MIN))
		b.name = "Skibus%d" % i
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = i > tr.skibus and tr.skibus_cost(i) > sim.economy.money
		b.pressed.connect(_do.bind("skibus:%d" % i))
		sr.add_child(b)
	v.add_child(sr)
	v.add_child(make_wrapped("Skibus : %s €/jour%s." % [StationTransport.SKIBUS_UPKEEP[tr.skibus], ("" if tr.skibus >= 3 else
		" · plus fréquent : %s €" % Hud.format_thousands(tr.skibus_cost(tr.skibus + 1)))], "SoftLabel", w - 24.0))
	for l: Lift in sim.ski_area.lifts:
		var a: Dictionary = sim.lift_access_info(l.id)
		if a.is_empty():
			continue
		var row: HBoxContainer = make_hbox(8)
		var tv: VBoxContainer = make_vbox(-2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(make_label("%s · %d %% des passages" % [l.name, int(round(float(a["share"]) * 100.0))], "BodyLabel"))
		tv.add_child(make_wrapped(String(a["text"]), "SoftLabel", w - 140.0 if bool(a["far"]) and not bool(a["road"]) else w - 24.0))
		row.add_child(tv)
		if bool(a["far"]) and not bool(a["road"]):
			var rb: Button = make_button("Route %s €" % Hud.format_thousands(int(a["road_cost"])), "Button", Vector2(0.0, TOUCH_MIN))
			rb.name = "Road_%d" % l.id
			rb.disabled = not bool(a["can_afford"])
			rb.pressed.connect(_do.bind("road:%d" % l.id))
			row.add_child(rb)
		v.add_child(row)


func _lines_card(w: float) -> void:
	var gt: GroupTransport = group.transport
	var v: VBoxContainer = _card("LIGNES DU MASSIF")
	var linked: Array[String] = gt.links_of(site)
	if linked.is_empty():
		v.add_child(make_wrapped("Relie tes stations par le train : les skieurs passent de l'une à l'autre, et tes enseignes présentes des deux côtés gagnent en notoriété.", "SoftLabel", w - 24.0))
	for o: String in linked:
		v.add_child(make_label("● %s · %d min de train" % [group.display_name(o), GroupTransport.link_minutes(site, o)], "BodyLabel"))
	if not linked.is_empty():
		var bonus: float = gt.chain_bonus(group.chains, site)
		v.add_child(make_wrapped("Notoriété des enseignes : +%d %% de clientèle ici." % int(round((bonus - 1.0) * 100.0)) if bonus > 1.0
			else "Ouvre une même enseigne des deux côtés d'une ligne pour un bonus de notoriété.", "SoftLabel", w - 24.0))
	for o2: String in ResortGroup.ORDER:
		if o2 == site or not group.is_open(o2) or gt.is_linked(site, o2):
			continue
		var reason: String = gt.link_block_reason(group, site, o2, sim.transport.level > 0, sim.economy.money)
		var b: Button = make_button("Relier à %s · %s €" % [group.display_name(o2), Hud.format_thousands(GroupTransport.link_cost(site, o2))], "Button", Vector2(0.0, TOUCH_MIN))
		b.name = "Link_" + o2
		b.disabled = reason != ""
		b.pressed.connect(func() -> void:
			if gt.add_link(group, site, o2, sim.transport.level > 0, sim.economy):
				action.emit("link")
			_rebuild())
		v.add_child(b)
		if reason != "":
			v.add_child(make_label(reason, "SoftLabel"))


## Barre empilée voiture / train / avion (couleur doublée du mot et du symbole dans la légende).
class Split extends Control:
	var parts: Array[float] = []

	func _init(car: float, train: float, air: float) -> void:
		parts = [maxf(0.0, car), maxf(0.0, train), maxf(0.0, air)]
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cols: Array[Color] = [AltitudeTheme.SLATE_SOFT, AltitudeTheme.ALPINE_RED, AltitudeTheme.BRASS]
		var x: float = 0.0
		for i: int in 3:
			var wd: float = size.x * parts[i]
			if wd > 0.5:
				draw_rect(Rect2(x, 0.0, wd, size.y), cols[i])
			x += wd
