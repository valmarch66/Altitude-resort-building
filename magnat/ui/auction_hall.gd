class_name AuctionHall
extends Control
## La salle des ventes, plein écran : commissaire-priseur, concurrents en portraits, prix, décisions, résultat et financement.
## Le temps du jeu est arrêté tant qu'elle est ouverte ; la vente n'avance qu'aux décisions du joueur (sim/auctions.gd).

signal closed

const HEAD: float = 0.80      ## hauteur de l'image / largeur

var hud: Hud
var g: Game
var _pic: TextureRect
var _bubble: PanelContainer
var _words: Label
var _box: VBoxContainer
var _busy: bool = false
var _down: float = -1.0
var _years: int = 20
var _seen: int = -2           ## meneur affiché, pour animer le changement


func _init(h: Hud) -> void:
	hud = h
	g = h.game


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back: ColorRect = ColorRect.new()
	back.color = Color("121A28")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var wide: float = minf(size.x, 560.0)
	var ph: float = minf(wide * HEAD, size.y * 0.42)
	_pic = TextureRect.new()
	_pic.texture = load("res://assets/auction/salle.webp") as Texture2D
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_pic.position = Vector2((size.x - wide) * 0.5, 0.0)
	_pic.size = Vector2(wide, ph + hud.safe_top)
	add_child(_pic)
	var fade: TextureRect = TextureRect.new()
	var gt: GradientTexture2D = GradientTexture2D.new()
	var gr: Gradient = Gradient.new()
	gr.colors = PackedColorArray([Color(0.07, 0.10, 0.16, 0.0), Color("121A28")])
	gr.offsets = PackedFloat32Array([0.0, 1.0])
	gt.gradient = gr
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	fade.texture = gt
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.position = Vector2(_pic.position.x, _pic.size.y - 84.0)
	fade.size = Vector2(wide, 86.0)
	add_child(fade)
	_bubble = PanelContainer.new()
	var st: StyleBoxFlat = Kit.flat(Color(Kit.PAPER, 0.97), 16, Color(0, 0, 0, 0), 0, 12.0)
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 10
	_bubble.add_theme_stylebox_override("panel", st)
	_words = Kit.label("", "H2", true)
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.add_child(_words)
	add_child(_bubble)
	_bubble.position = Vector2(_pic.position.x + 20.0, _pic.size.y - 66.0)
	_bubble.size = Vector2(wide - 40.0, 50.0)
	var sc: ScrollContainer = ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.position = Vector2(_pic.position.x + 14.0, _pic.size.y + 2.0)
	sc.size = Vector2(wide - 28.0, size.y - _pic.size.y - 8.0 - hud.safe_bottom)
	add_child(sc)
	_box = Kit.vbox(9)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_box)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.3)
	Auctions.enter(g)
	_refresh()


func _say(text: String) -> void:
	_words.text = text
	_bubble.pivot_offset = _bubble.size * 0.5
	_bubble.scale = Vector2(0.96, 0.96)
	create_tween().tween_property(_bubble, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _refresh() -> void:
	for c: Node in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	if g.auction.is_empty():
		_leave()
		return
	_pic.texture = load("res://assets/auction/salle%s.webp" % ("_adjuge" if Auctions.stage(g) == "adjuge" else "")) as Texture2D
	_say(String((g.auction["say"] as Dictionary).get("m", _words.text if _words.text != "" else "Qui dit mieux ?")))
	if Auctions.stage(g) == "vente":
		_sale()
	else:
		_result()


# ---- La séance ----------------------------------------------------------------------------------------

func _light(text: String, style: String = "Light") -> Label:
	return Kit.label(text, style)


func _sale() -> void:
	var a: Dictionary = g.auction
	var l: Lot = Auctions.lot(g)
	var leader: int = int(a["leader"])
	var head: HBoxContainer = Kit.hbox(8)
	var lv: VBoxContainer = Kit.vbox(0)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nm: Label = _light("%s, %s" % [l.title(), g.building_of(l).name])
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lv.add_child(nm)
	var price: Label = Kit.label(Catalog.money(int(a["bid"])), "Big")
	price.add_theme_color_override("font_color", Kit.CREAM)
	price.add_theme_font_size_override("font_size", 34)
	lv.add_child(price)
	head.add_child(lv)
	var chip: PanelContainer = Kit.chip("Mise à prix" if leader < 0 else ("Vous menez" if leader == 0 else String(Catalog.RIVALS[leader - 1]["name"])), Kit.BRASS_DARK if leader < 0 else (Kit.GREEN if leader == 0 else Kit.RED))
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(chip)
	_box.add_child(head)
	_box.add_child(_gauge())
	_box.add_child(_seats())
	if leader == 0:
		return
	var nxt: int = Auctions.next_bid(g)
	var big: int = Auctions.next_bid(g, 3)
	var ok: bool = Auctions.can_pay(g, nxt) >= 0.0
	var b1: Button = Kit.button("Enchérir à %s" % Catalog.money(nxt), "Accent", func() -> void: _act("bid"))
	b1.custom_minimum_size = Vector2(0, 54)
	b1.disabled = not ok
	_box.add_child(b1)
	var row: HBoxContainer = Kit.hbox(8)
	var b2: Button = Kit.button("Frapper fort · %s" % Kit.short_money(big), "", func() -> void: _act("raise"))
	b2.disabled = Auctions.can_pay(g, big) < 0.0
	var b3: Button = Kit.button("Intimider", "", func() -> void: _act("bluff"))
	b3.disabled = not ok or bool(a["bluffed"]) or (a["ins"] as Array).is_empty()
	for b: Button in [b2, b3]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	_box.add_child(row)
	var row2: HBoxContainer = Kit.hbox(8)
	var b4: Button = Kit.button("Laisser courir", "", func() -> void: _act("pass"))
	var b5: Button = Kit.button("Se retirer", "", func() -> void: _act("leave"))
	for bb: Button in [b4, b5]:
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(bb)
	_box.add_child(row2)
	var tip: Label = _light("Prenez votre temps, rien ne bouge sans vous. " + ("Frapper fort peut écœurer les hésitants. Intimider ne marche qu'une fois, et vexe." if ok else "Vous êtes au bout de vos moyens."), "Caption")
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_color_override("font_color", Color("AEB9CB"))
	_box.add_child(tip)


## Règle graduée : estimation en bande claire, votre plafond, le prix du moment.
func _gauge() -> Control:
	var a: Dictionary = g.auction
	var l: Lot = Auctions.lot(g)
	var known: bool = bool(a["visited"])
	var v: int = g.value_of(l)
	var lo: float = float(v) * 0.985 if known else float(a["low"])
	var hi: float = float(v) * 1.015 if known else float(a["high"])
	var cap: float = float(Auctions.limit(g)) if int(a["leader"]) != 0 else 0.0
	var from: float = float(a["start"]) * 0.94
	var to: float = maxf(hi * 1.10, float(a["bid"]) * 1.06)
	var bid: float = float(a["bid"])
	var c: Control = Control.new()
	c.custom_minimum_size = Vector2(0, 58)
	c.draw.connect(func() -> void:
		var w: float = c.size.x
		var at: Callable = func(x: float) -> float: return clampf((x - from) / (to - from), 0.0, 1.0) * w
		c.draw_style_box(Kit.flat(Color(1, 1, 1, 0.10), 6, Color(0, 0, 0, 0), 0, 0.0), Rect2(0, 24, w, 12))
		var x0: float = at.call(lo)
		var x1: float = maxf(x0 + 6.0, float(at.call(hi)))
		c.draw_style_box(Kit.flat(Color(Kit.BRASS_LIGHT, 0.55), 5, Color(0, 0, 0, 0), 0, 0.0), Rect2(x0, 24, x1 - x0, 12))
		c.draw_style_box(Kit.flat(Color("8FD6A8") if bid < lo else (Kit.BRASS if bid <= hi else Color("F0846B")), 6, Color(0, 0, 0, 0), 0, 0.0), Rect2(0, 24, at.call(bid), 12))
		c.draw_circle(Vector2(at.call(bid), 30), 9.0, Color.WHITE, true, -1.0, true)
		var f: Font = Kit.base_font()
		var t: String = "Valeur vérifiée %s" % Kit.short_money(v) if known else "Estimation %s à %s" % [Kit.short_money(int(lo)), Kit.short_money(int(hi))]
		var tw: float = f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		c.draw_string(f, Vector2(clampf((x0 + x1 - tw) * 0.5, 0.0, w - tw), 16), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Kit.BRASS_LIGHT)
		if cap > 0.0 and cap < to:
			var xc: float = at.call(cap)
			c.draw_line(Vector2(xc, 19), Vector2(xc, 41), Color("F0A36B"), 2.0)
		if cap > 0.0:
			c.draw_string(f, Vector2(0, 54), "Vous pouvez suivre jusqu'à %s" % (Kit.short_money(int(cap)) if cap < to * 1.5 else "bien plus haut"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("F0A36B")))
	return c


func _seats() -> HBoxContainer:
	var a: Dictionary = g.auction
	var leader: int = int(a["leader"])
	var say: Dictionary = a["say"] as Dictionary
	var row: HBoxContainer = Kit.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var all: Array = (a["caps"] as Dictionary).keys()
	if all.is_empty():
		row.add_child(_light("Personne d'autre ne s'est déplacé."))
		return row
	for k: Variant in all:
		var i: int = int(String(k))
		var inn: bool = (a["ins"] as Array).has(i)
		var v: VBoxContainer = Kit.vbox(3)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ring: PanelContainer = PanelContainer.new()
		ring.add_theme_stylebox_override("panel", Kit.flat(Color(0, 0, 0, 0), 20, Kit.BRASS if leader == i + 1 else Color(1, 1, 1, 0.12), 3 if leader == i + 1 else 1, 4.0))
		ring.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ring.add_child(PagesButler.portrait(String(Catalog.RIVALS[i]["id"]), 62.0))
		ring.modulate = Color.WHITE if inn else Color(0.55, 0.6, 0.7, 0.55)
		v.add_child(ring)
		var n: Label = _light(String(Catalog.RIVALS[i]["lead"]).get_slice(" ", 1), "Small")
		n.add_theme_color_override("font_color", Kit.CREAM if inn else Color("7F8CA3"))
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.clip_text = true
		v.add_child(n)
		var w: Label = Kit.label(String(say.get(str(i), "" if inn else "Sorti")), "Caption", true)
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w.custom_minimum_size = Vector2(0, 34)
		w.add_theme_color_override("font_color", Kit.BRASS_LIGHT if leader == i + 1 else Color("AEB9CB"))
		v.add_child(w)
		row.add_child(v)
		if leader == i + 1 and _seen != leader:
			ring.pivot_offset = Vector2(35, 35)
			ring.scale = Vector2(0.8, 0.8)
			create_tween().tween_property(ring, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_seen = leader
	return row


func _act(what: String) -> void:
	if _busy:
		return
	var err: String = Auctions.act(g, what)
	if err != "":
		hud.toast(err, "bad")
		return
	_busy = true
	hud.sound.play("tap")
	for b: Node in _box.find_children("*", "Button", true, false):
		(b as Button).disabled = true
	if what in ["bid", "raise", "bluff"]:
		_say("%s dans la salle !" % Catalog.money(_last_mine()) if what != "bluff" else "Un silence parcourt la salle...")
		await get_tree().create_timer(0.55).timeout
	if Auctions.stage(g) == "adjuge" and int(g.auction["leader"]) >= 0:
		for w: String in ["Une fois...", "Deux fois..."]:
			_say(w)
			await get_tree().create_timer(0.6).timeout
		hud.sound.play("purchase")
	_busy = false
	if is_inside_tree():
		_refresh()


func _last_mine() -> int:
	for e: Variant in (g.auction["log"] as Array):
		if int((e as Dictionary)["who"]) == 0:
			return int((e as Dictionary)["amount"])
	return int(g.auction["bid"])


# ---- Le résultat ----------------------------------------------------------------------------------------

func _result() -> void:
	var a: Dictionary = g.auction
	var l: Lot = Auctions.lot(g)
	var leader: int = int(a["leader"])
	var price: int = int(a["bid"])
	var v: int = int(a["value"])
	var c: PanelContainer = Kit.card()
	var cv: VBoxContainer = Kit.vbox(6)
	c.add_child(cv)
	cv.add_child(Kit.label("%s, %s" % [l.title(), g.building_of(l).name], "H2", true))
	if leader >= 0:
		cv.add_child(Kit.kv("Adjugé" + (" à vous" if leader == 0 else " à " + String(Catalog.RIVALS[leader - 1]["name"])), Catalog.money(price), Kit.INK, true))
		cv.add_child(Kit.kv("Valeur réelle", Catalog.money(v)))
		var gap: int = v - price
		cv.add_child(Kit.kv("Sous la valeur" if gap >= 0 else "Au-dessus de la valeur", Catalog.money(absi(gap)), Kit.GREEN if (gap >= 0) == (leader == 0) else Kit.SLATE))
	var sec: Array = Auctions.secret(String(a["secret"]))
	cv.add_child(Kit.label(String(sec[1]), "Small", true))
	_box.add_child(c)
	if leader != 0:
		_box.add_child(Kit.button("Quitter la salle", "Accent", func() -> void:
			Auctions.close(g)
			_leave()))
		return
	if _down < 0.0:
		_down = maxf(0.2, Auctions.can_pay(g, price))
	var c2: PanelContainer = Kit.card()
	var v2: VBoxContainer = Kit.vbox(7)
	c2.add_child(v2)
	v2.add_child(Kit.label("COMMENT PAYEZ-VOUS ?", "Brass"))
	v2.add_child(hud.pages._seg([[0.2, "20 %"], [0.35, "35 %"], [0.5, "50 %"], [1.0, "Comptant"]], _down, func(k: Variant) -> void:
		_down = float(k)
		_refresh()))
	if _down < 1.0:
		v2.add_child(hud.pages._seg([[15, "15 ans"], [20, "20 ans"], [25, "25 ans"]], _years, func(k2: Variant) -> void:
			_years = int(k2)
			_refresh()))
	var q: Dictionary = g.quote(l, price, _down, _years)
	v2.add_child(Kit.kv("Vous versez, frais compris", Catalog.money(int(q["need"])), Kit.INK, true))
	if int(q["loan"]) > 0:
		v2.add_child(Kit.kv("Mensualité", "%s / mois" % Catalog.money(int(q["monthly"]))))
	v2.add_child(Kit.kv("Il vous restera", Catalog.money(g.cash - int(q["need"])), Kit.SLATE if g.cash >= int(q["need"]) else Kit.RED))
	if not bool(q["ok"]):
		var w: Label = Kit.label(String(q["reason"]), "Caption", true)
		w.add_theme_color_override("font_color", Kit.RED)
		v2.add_child(w)
	_box.add_child(c2)
	var b: Button = Kit.button("Payer et signer", "Accent", func() -> void:
		var err: String = Auctions.pay(g, _down, _years)
		if err != "":
			hud.toast(err, "bad")
			return
		var id: int = l.id
		_leave()
		hud.open_page("lot", id))
	b.disabled = not bool(q["ok"])
	_box.add_child(b)
	_box.add_child(Kit.button("Décider plus tard, sous %s" % Catalog.days(g.auction_days_left()), "", _leave))


func _leave() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()
