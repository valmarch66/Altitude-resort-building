class_name PagesPromo
extends RefCounted
## Fiches de la promotion immobilière du Hameau : composer un projet, suivre une vente sur plan, agir sur un immeuble
## entier. Les règles sont dans sim/promo.gd.


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Small", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _pull_color(t: float) -> Color:
	return Kit.GREEN if t > 0.1 else (Kit.SLATE if t > -0.3 else Kit.RED)


## « 1 local · 2 deux-pièces · 2 studios »
static func lots_line(lots: Array) -> String:
	var n: Dictionary = {}
	for v: Variant in lots:
		var k: String = Catalog.kind_name(String((v as Dictionary)["kind"])).to_lower()
		n[k] = int(n.get(k, 0)) + 1
	var out: PackedStringArray = PackedStringArray()
	for k2: Variant in n:
		var many: bool = int(n[k2]) > 1
		var name: String = String(k2)
		if many:
			name = "locaux commerciaux" if name == "local commercial" else (name if name.ends_with("s") else name + "s")
		out.append("%d %s" % [int(n[k2]), name])
	return " · ".join(out)


## Fiche « Votre projet » : le bâtiment choisi change sous les yeux du joueur, les chiffres suivent.
static func project(hud: Hud, g: Game, p: int, body: VBoxContainer) -> Dictionary:
	var bm: BuildMode = hud.guide.bm if hud.guide != null else null
	if bm == null or p < 0 or not g.city.is_empty(p):
		return {"title": "Votre projet"}
	var c: City = g.city
	var id: String = bm.item_pick
	var spec: Dictionary = bm.spec()
	var it: Dictionary = c.project(id, spec)
	var pre: Dictionary = Promo.preview(g, id, p, spec)
	var plan: Dictionary = c.finance(g, it)
	var district: String = City.district_at(City.center(p))
	var sale: bool = bool(spec["sale"])
	var pick: Callable = func(key: String, val: Variant) -> void:
		bm.set_spec(key, val)
		hud.rerender()
	# Destination.
	if Promo.SELLABLE.has(id):
		body.add_child(hud.pages._seg([[false, "Garder et louer"], [true, "Vendre sur plan"]], sale, func(v: Variant) -> void: pick.call("sale", v)))
	# Terrain : une parcelle, ou deux voisines réunies.
	var mate: Dictionary = c.partner(p) if Promo.WIDE.has(id) else {}
	if not mate.is_empty() and bool(mate["owned"]):
		body.add_child(hud.pages._seg([[false, "Une parcelle"], [true, "Deux parcelles"]], bool(spec["wide"]), func(v: Variant) -> void: pick.call("wide", v)))
	# Résultat attendu, en grand.
	var land: int = c.parcel_price(g, p) + (c.parcel_price(g, int(mate["q"])) if bool(spec["wide"]) else 0)
	if sale:
		var r: Dictionary = _all_sold(it, pre, spec, int(plan["down"]), land)
		body.add_child(Kit.stats_row([["Vous apportez", Kit.short_money(int(plan["down"]))], ["Ventes prévues", Kit.short_money(int(r["total"]))],
			["Bénéfice net", Kit.short_money(int(r["gain"]) - int(r["tax"])), Kit.GREEN if int(r["gain"]) > 0 else Kit.RED]]))
	else:
		var flow: int = int(pre["rent"]) - int(plan["monthly"])
		body.add_child(Kit.stats_row([["Vous apportez", Kit.short_money(int(plan["down"]))], ["Valeur livrée", Kit.short_money(int(pre["value"]))],
			["Par mois", ("+" if flow >= 0 else "") + Kit.short_money(flow), Kit.GREEN if flow >= 0 else Kit.RED]]))
	var err: String = c.can_build(g, id, p, spec)
	if err != "":
		body.add_child(_note(err, Kit.RED))
	if not mate.is_empty() and not bool(mate["owned"]):
		var q: int = int(mate["q"])
		var join: Button = Kit.button("Voir plus grand : la parcelle voisine · %s" % Kit.short_money(c.parcel_price(g, q)), "Ghost", func() -> void:
			var why: String = c.buy_parcel(g, q)
			if why != "":
				hud.pages._err(why)
				return
			pick.call("wide", true))
		join.set_meta("mate", q)
		body.add_child(join)
	# Standing et clientèle.
	body.add_child(Kit.section("Standing"))
	var grades: Array = []
	for st: int in range(4 if id == "chalet_luxe" else 2, 6):
		grades.append([st, ["", "", "Correct", "Confort", "Supérieur", "Prestige"][st]])
	body.add_child(hud.pages._seg(grades, int(spec["standing"]), func(v: Variant) -> void: pick.call("standing", v)))
	var kind0: String = String(((pre["lots"] as Array)[-1] as Dictionary)["kind"])
	var pull: float = Promo.pull(c, kind0, int(spec["standing"]), district)
	body.add_child(Kit.kv("Clientèle ici", Promo.pull_word(pull), _pull_color(pull)))
	# Hauteur.
	if Promo.min_floors(id) < int((Promo.MAX_FLOORS.get(id, [0, 0, 0, 0]) as Array)[3]):
		body.add_child(Kit.section("Niveaux"))
		var fl: Array = []
		var locked: Array = []
		for f: int in range(Promo.min_floors(id), int((Promo.MAX_FLOORS[id] as Array)[3]) + 1):
			fl.append([f, str(f)])
			if f > Promo.max_floors(c, id):
				locked.append(f)
		body.add_child(hud.pages._seg(fl, int(spec["floors"]), func(v: Variant) -> void: pick.call("floors", v), locked))
		if not locked.is_empty():
			body.add_child(Kit.label("La hauteur permise monte avec le rang de la ville.", "Caption", true))
	# Façade.
	body.add_child(Kit.section("Façade"))
	body.add_child(_swatches(float(int(spec["standing"])), int(spec["facade"]), func(v: int) -> void: pick.call("facade", v)))
	if sale:
		body.add_child(Kit.section("Prix de vente"))
		body.add_child(hud.pages._seg(_price_options(), float(spec["price"]), func(v: Variant) -> void: pick.call("price", v)))
	# Le détail.
	var card: PanelContainer = Kit.card()
	var v2: VBoxContainer = Kit.vbox(5)
	card.add_child(v2)
	v2.add_child(_note(lots_line(pre["lots"] as Array), Kit.INK))
	v2.add_child(Kit.kv("Coût du chantier", Catalog.money(int(it["cost"]))))
	if sale:
		var s: Dictionary = {"plan": pre["lots"], "spec": spec}
		v2.add_child(Kit.kv("Pour démarrer", "%d réservation%s sur %d" % [Promo.needed(s), "s" if Promo.needed(s) > 1 else "", (pre["lots"] as Array).size()]))
		v2.add_child(Kit.kv("Attente probable", "environ " + Catalog.days(Promo.launch_days(g, p, pre["lots"] as Array, spec))))
		v2.add_child(Kit.kv("Puis chantier", Catalog.days(int(it["days"]))))
		v2.add_child(_note("Les acquéreurs financent le chantier. Les lots invendus vous reviennent avec leur part du prêt."))
	else:
		v2.add_child(Kit.kv("Prêt sur 20 ans", "%s · %s / mois" % [Kit.short_money(int(plan["loan"])), Catalog.money(int(plan["monthly"]))]))
		v2.add_child(Kit.kv("Loyers attendus", Catalog.money(int(pre["rent"])) + " / mois", Kit.GREEN))
		v2.add_child(Kit.kv("Livraison", "dans " + Catalog.days(int(it["days"]))))
		if bool(plan["capped"]):
			v2.add_child(_note("Vos revenus limitent le prêt : l'apport augmente."))
	body.add_child(card)
	bm.set_launch(("Ouvrir le bureau de vente · %s" if sale else "Lancer le chantier · %s") % Kit.short_money(int(plan["down"])), err == "")
	return {"title": String(it["name"]), "sub": "Votre projet · " + String(Catalog.district(district)["name"])}


static func _price_options() -> Array:
	var out: Array = []
	for e: Array in Promo.PRICES:
		out.append([e[0], e[1]])
	return out


static func _all_sold(it: Dictionary, pre: Dictionary, spec: Dictionary, down: int, land: int) -> Dictionary:
	var s: Dictionary = {"plan": pre["lots"], "spec": spec, "sold": {}, "cost": int(it["cost"]), "down": down, "land": land}
	for i: int in (pre["lots"] as Array).size():
		(s["sold"] as Dictionary)[str(i)] = Promo.unit_price(s, i)
	return Promo.settle(s)


## Quatre pastilles de façade : enduit, bois, volets.
static func _swatches(standing: float, current: int, cb: Callable) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(8)
	var style: int = 0 if standing < 2.6 else (1 if standing < 4.0 else 2)
	for i: int in 4:
		var b: Button = Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for st: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, Kit.flat(Kit.PAPER, 12, Kit.CORAL if i == current else Kit.LINE, 3 if i == current else 1, 6.0))
		var sw: Swatch = Swatch.new()
		var pal: Dictionary = StreetView.palette(style, i)
		sw.cols = [(pal["plaster"] as Array)[2], (pal["siding"] as Array)[2], (pal["shutter"] as Array)[2]]
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(sw)
		sw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
		b.set_meta("facade", i)
		var n: int = i
		b.pressed.connect(func() -> void: cb.call(n))
		h.add_child(b)
	return h


## Petite façade dessinée : enduit en bas, bardage en haut, deux volets.
class Swatch extends Control:
	var cols: Array = []

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), cols[0] as Color)
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, size.y * 0.42)), cols[1] as Color)
		var w: float = size.x * 0.10
		for k: float in [0.3, 0.6]:
			draw_rect(Rect2(Vector2(size.x * k, size.y * 0.55), Vector2(w, size.y * 0.32)), cols[2] as Color)


# =============================================================================================
# Suivi d'une vente sur plan
# =============================================================================================

static func show_sale(hud: Hud, g: Game, bid: int) -> void:
	var s: Dictionary = g.city.site_of(bid)
	var b: Building = g.building(bid)
	if s.is_empty() or b == null:
		return
	var plan: Array = s["plan"] as Array
	var sold: Dictionary = s["sold"] as Dictionary
	var wait: bool = Promo.is_waiting(s)
	var v: VBoxContainer = Kit.vbox(8)
	PagesCity._title(v, "%s sur plan" % String(City.item(String(s["item"]))["name"]), "Bureau de vente ouvert" if wait else "En chantier")
	if wait:
		v.add_child(Kit.kv("Réservations", "%d / %d pour démarrer" % [sold.size(), Promo.needed(s)], Kit.GOLD))
		v.add_child(Kit.progress(float(sold.size()) / float(Promo.needed(s)), Kit.GOLD))
	else:
		v.add_child(Kit.kv("Livraison", "dans " + Catalog.days(maxi(0, b.days_left))))
		v.add_child(Kit.progress(b.progress(), Kit.GOLD))
	var list: VBoxContainer = Kit.vbox(4)
	for i: int in plan.size():
		var lot: Dictionary = plan[i] as Dictionary
		var done: bool = sold.has(str(i))
		var t: float = Promo.pull(g.city, String(lot["kind"]), int(lot["standing"]), b.district)
		list.add_child(Kit.kv("%s · %d m²" % [Catalog.kind_name(String(lot["kind"])), int(lot["surface"])],
			"vendu " + Kit.short_money(int(sold[str(i)])) if done else "%s · %s" % [Kit.short_money(Promo.unit_price(s, i)), Promo.pull_word(t)],
			Kit.GREEN if done else _pull_color(t)))
	v.add_child(list)
	if sold.size() < plan.size():
		v.add_child(Kit.section("Prix des lots restants"))
		v.add_child(hud.pages._seg(_price_options(), float((s["spec"] as Dictionary)["price"]), func(k: Variant) -> void:
			Promo.set_price(g, bid, float(k))
			show_sale(hud, g, bid)))
	v.add_child(Kit.rule())
	var r: Dictionary = Promo.settle(s)
	v.add_child(Kit.kv("Ventes signées", Catalog.money(int(r["total"]))))
	v.add_child(Kit.kv("À couvrir par les prochains lots" if int(r["loan"]) > 0 else "Pour vous à la livraison",
		Catalog.money(int(r["loan"]) if int(r["loan"]) > 0 else int(r["net"])), Kit.SLATE if int(r["loan"]) > 0 else Kit.GREEN, true))
	if wait:
		v.add_child(Kit.button("Abandonner (études perdues : %s)" % Kit.short_money(int(float(int(s["cost"])) * Promo.DROP_FEE)), "Ghost", func() -> void:
			hud.close_modal()
			hud.pages._err(Promo.drop(g, bid))))
	PagesCity._close(hud, v)
	hud.show_modal(v)


## Chantiers du Hameau dans la page « Chantiers ». Renvoie vrai s'il y en a.
static func sites(hud: Hud, g: Game, body: VBoxContainer) -> bool:
	if g.city == null:
		return false
	var any: bool = false
	for k: Variant in g.city.sites:
		var s: Dictionary = g.city.sites[k]
		if int(s["owner"]) != City.PLAYER:
			continue
		any = true
		var bid: int = int(String(k))
		var b: Building = g.building(bid)
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(4)
		c.add_child(v)
		v.add_child(Kit.label(String(City.item(String(s["item"]))["name"]) + (" · vente sur plan" if Promo.is_sale(s) else ""), "H2"))
		if Promo.is_sale(s):
			v.add_child(Kit.kv("Lots réservés", "%d / %d" % [Promo.sold_count(s), (s["plan"] as Array).size()]))
		if Promo.is_waiting(s):
			v.add_child(Kit.progress(float(Promo.sold_count(s)) / float(Promo.needed(s)), Kit.GOLD))
			v.add_child(Kit.label("Le chantier démarre à %d réservations." % Promo.needed(s) if Promo.needed(s) > 1 else "Le chantier démarre à la première réservation.", "Caption", true))
		else:
			v.add_child(Kit.progress(b.progress(), Kit.GOLD))
			v.add_child(Kit.kv("Livraison", "dans " + Catalog.days(maxi(0, b.days_left))))
		v.add_child(Kit.button("Voir", "Ghost", func() -> void: PagesCity.show_site(hud, g, bid)))
		body.add_child(c)
	for k2: Variant in g.city.raises:
		any = true
		var e: Dictionary = g.city.raises[k2]
		var c2: PanelContainer = Kit.card()
		var v2: VBoxContainer = Kit.vbox(4)
		c2.add_child(v2)
		v2.add_child(Kit.label("Surélévation · " + g.building(int(String(k2))).name, "H2"))
		v2.add_child(Kit.progress(1.0 - float(int(e["left"])) / float(maxi(1, int(e["days"]))), Kit.GOLD))
		v2.add_child(Kit.kv("Fin prévue", "dans " + Catalog.days(int(e["left"]))))
		body.add_child(c2)
	return any


# =============================================================================================
# Immeuble entier et marché
# =============================================================================================

static func whole_building(hud: Hud, g: Game, b: Building, body: VBoxContainer) -> void:
	if g.city == null or not Promo.owns_all(g, b):
		return
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.section("Tout l'immeuble est à vous"))
	if Promo.can_raise_kind(b):
		var err: String = Promo.raise_error(g, b)
		v.add_child(_note("Surélever : un niveau de plus et deux appartements neufs au sommet."))
		if err != "":
			v.add_child(_note(err, Kit.RED))
		var up: Button = Kit.button("Surélever · %s" % Kit.short_money(Promo.raise_cost(g, b)), "Accent", func() -> void: hud.pages._err(Promo.start_raise(g, b)))
		up.disabled = err != ""
		v.add_child(up)
	v.add_child(Kit.label("Pour libérer la parcelle : Construire, puis Démolir.", "Caption", true))
	body.add_child(c)


## Ce que cherchent les clients en ce moment, par standing.
static func demand(g: Game, body: VBoxContainer) -> void:
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(4)
	c.add_child(v)
	v.add_child(Kit.label("Ce que cherchent les clients", "H2"))
	for e: Array in [["Studios et logements simples", "studio", 2], ["Logements confortables", "t3", 3], ["Biens de standing", "t3", 4], ["Locaux commerciaux", "commerce", 3]]:
		var t: float = Promo.pull(g.city, String(e[1]), int(e[2]), "centre")
		v.add_child(Kit.kv(String(e[0]), Promo.pull_word(t), _pull_color(t)))
	body.add_child(c)
