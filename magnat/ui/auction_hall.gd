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
var _more: bool = false       ## « Autres gestes » déplié
var _auto: bool = false       ## le jeu enchérit pour le joueur jusqu'à son maximum
var _fade: TextureRect
var _scroll: ScrollContainer
var _banner: PanelContainer
var _banner_who: Label
var _banner_price: Label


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
	_fade = fade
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
	_scroll = sc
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
		_auto = false
		_result()
	_fit.call_deferred()


## L'image prend la place que laissent les boutons : tout tient sans défiler, même avec de grands textes.
func _fit() -> void:
	if not is_inside_tree():
		return
	var need: float = _box.get_combined_minimum_size().y + 14.0 + hud.safe_bottom
	var ph: float = clampf(size.y - need, 120.0 + hud.safe_top, minf(_pic.size.x * HEAD, size.y * 0.42) + hud.safe_top)
	_pic.size.y = ph
	_fade.position.y = ph - 84.0
	_bubble.reset_size()
	_bubble.size.x = _pic.size.x - 40.0
	_bubble.position.y = ph - _bubble.size.y - 12.0
	_scroll.position.y = ph + 2.0
	_scroll.size.y = size.y - ph - 8.0 - hud.safe_bottom


# ---- La séance ----------------------------------------------------------------------------------------

func _light(text: String, style: String = "Light") -> Label:
	return Kit.label(text, style)


func _who(leader: int) -> String:
	return "Mise à prix" if leader < 0 else ("Vous menez" if leader == 0 else "%s mène" % String(Catalog.RIVALS[leader - 1]["lead"]))


## Bandeau : qui mène, à quel prix. Se lit d'un coup d'œil (vert : vous, rouge : un autre).
func _set_banner(leader: int, amount: int) -> void:
	_banner.add_theme_stylebox_override("panel", Kit.flat(Color("2C3A50") if leader < 0 else (Kit.GREEN if leader == 0 else Color("8E2A2E")), 16, Color(1, 1, 1, 0.18), 1, 9.0))
	_banner_who.text = _who(leader)
	_banner_price.text = Catalog.money(amount)


func _sale() -> void:
	var a: Dictionary = g.auction
	var leader: int = int(a["leader"])
	_banner = PanelContainer.new()
	var bv: VBoxContainer = Kit.vbox(0)
	_banner.add_child(bv)
	_banner_who = Kit.label("", "LightValue")
	_banner_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_who.clip_text = true
	bv.add_child(_banner_who)
	_banner_price = Kit.label("", "Big")
	_banner_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_price.add_theme_color_override("font_color", Color.WHITE)
	_banner_price.add_theme_font_size_override("font_size", 33)
	bv.add_child(_banner_price)
	_set_banner(leader, int(a["bid"]))
	_box.add_child(_banner)
	_box.add_child(_seats())
	if not _more:   # la règle laisse la place aux gestes avancés
		_box.add_child(_gauge())
	var nxt: int = Auctions.next_bid(g)
	var ok: bool = Auctions.can_pay(g, nxt) >= 0.0
	var mine: int = Auctions.my_max(g)
	if _auto:
		_box.add_child(Kit.button("Arrêter, je reprends la main", "", func() -> void:
			_auto = false
			_refresh()))
		_box.add_child(_help("Le jeu enchérit pour vous jusqu'à %s." % Catalog.money(mine)))
		return
	var b1: Button = Kit.button("Enchérir à %s" % Catalog.money(nxt), "Accent" if nxt <= mine else "", func() -> void: _act("bid"))
	b1.custom_minimum_size = Vector2(0, 58)
	b1.add_theme_font_size_override("font_size", 18)
	b1.disabled = not ok
	_box.add_child(b1)
	var row: HBoxContainer = Kit.hbox(8)
	for spec: Array in [["Laisser passer", "pass"], ["Me retirer", "leave"]]:
		var what: String = String(spec[1])
		var b: Button = Kit.button(String(spec[0]), "", func() -> void: _act(what))
		b.custom_minimum_size.y = 46.0
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	_box.add_child(row)
	if Auctions.can_auto(g):
		var b2: Button = Kit.button("Enchérir pour moi jusqu'à %s" % Kit.short_money(mine), "", _run_auto)
		b2.custom_minimum_size.y = 46.0
		_box.add_child(b2)
	if not _more:
		_box.add_child(_help(_advice(leader, nxt, mine, ok)))
	if _more:
		var big: int = Auctions.next_bid(g, 3)
		var row2: HBoxContainer = Kit.hbox(8)
		var r1: Button = Kit.button("Frapper fort · %s" % Kit.short_money(big), "", func() -> void: _act("raise"))
		r1.disabled = Auctions.can_pay(g, big) < 0.0
		var r2: Button = Kit.button("Intimider", "", func() -> void: _act("bluff"))
		r2.disabled = not ok or bool(a["bluffed"]) or (a["ins"] as Array).is_empty()
		for bb: Button in [r1, r2]:
			bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bb.custom_minimum_size.y = 46.0
			row2.add_child(bb)
		_box.add_child(row2)
		_box.add_child(_help("Frapper fort saute trois crans : les hésitants abandonnent. Intimider enchérit d'un cran et peut faire fuir, une seule fois par vente, mais cela vexe."))
	var more: Button = Kit.button("Moins de gestes" if _more else "Autres gestes  ›", "Ghost", func() -> void:
		_more = not _more
		_refresh())
	more.custom_minimum_size.y = 44.0
	for fc: String in ["font_color", "font_hover_color"]:
		more.add_theme_color_override(fc, Kit.BRASS_LIGHT)
	_box.add_child(more)


func _help(text: String) -> Label:
	var t: Label = Kit.label(text, "Small", true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", Color("C6D0DE"))
	return t


## La phrase utile à cet instant.
func _advice(leader: int, nxt: int, mine: int, ok: bool) -> String:
	var falls: String = "Laisser passer : si personne ne suit, %s l'emporte." % String(Catalog.RIVALS[leader - 1]["name"]) if leader > 0 else ""
	if not ok:
		return "%s dépasse vos moyens. Retirez-vous, cela ne coûte rien." % Catalog.money(nxt)
	if nxt > mine:
		return "Stop conseillé : le prochain prix dépasse votre maximum. Vous retirer ne coûte rien."
	if leader < 0:
		return "Personne n'a encore enchéri. Lancez-vous, vous êtes loin de votre maximum."
	if nxt + int(g.auction["step"]) * 2 > mine:
		return "Vous approchez de votre maximum. " + falls
	return "Vous pouvez encore monter. " + falls


## Enchérit cran par cran à la place du joueur, puis lui rend la main une fois son maximum atteint.
func _run_auto() -> void:
	if _busy:
		return
	_auto = true
	_refresh()
	while _auto and is_inside_tree() and Auctions.can_auto(g):
		await _act("bid")
		if _auto and Auctions.can_auto(g):
			await get_tree().create_timer(0.35).timeout
	if _auto and is_inside_tree():
		_auto = false
		if Auctions.stage(g) == "vente":
			_refresh()


## Règle graduée : prix du moment, mon maximum, valeur estimée.
func _gauge() -> Control:
	var a: Dictionary = g.auction
	var known: bool = bool(a["visited"])
	var v: float = float(Auctions.worth_guess(g))
	var cap: float = float(Auctions.my_max(g))
	var bid: float = float(a["bid"])
	var from: float = float(a["start"]) * 0.94
	var to: float = maxf(maxf(v, cap) * 1.10, bid * 1.06)
	var c: Control = Control.new()
	c.custom_minimum_size = Vector2(0, 58)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var w: float = c.size.x
		var at: Callable = func(x: float) -> float: return clampf((x - from) / (to - from), 0.0, 1.0) * w
		c.draw_style_box(Kit.flat(Color(1, 1, 1, 0.14), 6, Color(0, 0, 0, 0), 0, 0.0), Rect2(0, 24, w, 11))
		c.draw_style_box(Kit.flat(Color("8FD6A8") if bid <= cap else Color("F0846B"), 6, Color(0, 0, 0, 0), 0, 0.0), Rect2(0, 24, maxf(12.0, at.call(bid)), 11))
		c.draw_circle(Vector2(at.call(bid), 29.5), 8.0, Color.WHITE, true, -1.0, true)
		var f: Font = Kit.base_font()
		# Mon maximum au-dessus, la valeur en dessous : jamais l'un sur l'autre.
		for m: Array in [["Mon maximum %s" % Kit.short_money(int(cap)), cap, 14.0, 19.0, 29.0, Kit.BRASS], ["%s %s" % ["Valeur" if known else "Valeur estimée", Kit.short_money(int(v))], v, 54.0, 30.0, 41.0, Color("C6D0DE")]]:
			var x: float = at.call(float(m[1]))
			var tw: float = f.get_string_size(String(m[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			c.draw_line(Vector2(x, float(m[3])), Vector2(x, float(m[4])), m[5] as Color, 3.0)
			c.draw_string(f, Vector2(clampf(x - tw * 0.5, 0.0, w - tw), float(m[2])), String(m[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, m[5] as Color))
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
		ring.add_child(PagesButler.portrait(String(Catalog.RIVALS[i]["id"]), 64.0))
		ring.modulate = Color.WHITE if inn else Color(0.55, 0.6, 0.7, 0.55)
		v.add_child(ring)
		var n: Label = _light(String(Catalog.RIVALS[i]["lead"]).get_slice(" ", 1), "Small")
		n.add_theme_color_override("font_color", Kit.CREAM if inn else Color("7F8CA3"))
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.clip_text = true
		v.add_child(n)
		var w: Label = Kit.label(String(say.get(str(i), "" if inn else "Abandonne")), "Caption", true)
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
		(b as Button).disabled = not (_auto and (b as Button).text.begins_with("Arrêter"))
	if what in ["bid", "raise", "bluff"]:
		_set_banner(0, _last_mine())
		_say("%s dans la salle !" % Catalog.money(_last_mine()) if what != "bluff" else "Un silence parcourt la salle...")
		await get_tree().create_timer(0.8).timeout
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
	var gap0: int = v - price
	var head: Label = Kit.label("Gagné !" if leader == 0 else ("Perdu, cette fois" if leader > 0 else "Pas d'acheteur"), "Big")
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_color_override("font_color", Color("8FD6A8") if leader == 0 else Kit.CREAM)
	_box.add_child(head)
	var verdict: String = "Vous payez %s de moins que la valeur." % Kit.short_money(gap0)
	if leader < 0:
		verdict = "Personne n'a enchéri, le propriétaire garde son bien."
	elif leader > 0:
		verdict = "Vous n'avez rien à payer. " + ("Un prix plus haut que la valeur : vous avez bien fait." if gap0 < 0 else "D'autres ventes viendront.")
	elif gap0 < 0:
		verdict = "Vous payez %s de plus que la valeur." % Kit.short_money(-gap0)
	_box.add_child(_help(verdict))
	var c: PanelContainer = Kit.card()
	var cv: VBoxContainer = Kit.vbox(6)
	c.add_child(cv)
	cv.add_child(Kit.label("%s, %s" % [l.title(), g.building_of(l).name], "H2", true))
	if leader >= 0:
		cv.add_child(Kit.kv("Prix payé" + ("" if leader == 0 else " par " + String(Catalog.RIVALS[leader - 1]["name"])), Catalog.money(price), Kit.INK, true))
		cv.add_child(Kit.kv("Valeur réelle", Catalog.money(v)))
	var sec: Array = Auctions.secret(String(a["secret"]))
	if leader == 0 and String(a["secret"]) != "rien":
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
	v2.add_child(Kit.label("VOTRE APPORT, LE RESTE EN PRÊT", "Brass"))
	v2.add_child(hud.pages._seg([[0.2, "20 %"], [0.35, "35 %"], [0.5, "50 %"], [1.0, "Comptant"]] if size.x >= 372.0 else [[0.2, "20 %"], [0.35, "35 %"], [0.5, "50 %"], [1.0, "Tout"]], _down, func(k: Variant) -> void:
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
