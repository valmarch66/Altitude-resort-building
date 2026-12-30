class_name Markers
extends Control
## Étiquettes posées sur la carte au-dessus des bâtiments : « À vendre » (or), vos biens (bleu nuit et laiton),
## chantiers (grue et avancement). Dessinées en une passe ; servent aussi de cibles tactiles.

var game: Game
var view: StationView
var camera: Camera3D
var selected: int = -1
## Calque « prix au m² » : une étiquette par quartier à la place des pastilles de bâtiments.
var price_layer: bool = false   ## ancien nom, gardé : vrai si le calque des prix est affiché
var layer: String = "":          ## "", "price", "sat" (satisfaction, Hameau), "demand" (demande, Hameau)
	set(v):
		layer = v
		price_layer = v == "price"
## Parcours guidé : bâtiment mis en avant (halo pulsé, étiquette toujours affichée), -1 sinon.
var highlight: int = -1
var _rects: Array[Rect2] = []
var _ids: Array[int] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _status(b: Building) -> Dictionary:
	if b.is_plot():
		if b.plot_owner == 0:
			if b.phase == "build":
				return {"kind": "site", "text": "Chantier %d %%" % int(b.progress() * 100.0)}
			if b.phase == "permit":
				return {"kind": "site", "text": "Permis en cours"}
			return {"kind": "mine", "text": "Votre terrain"}
		if b.plot_listed:
			return {"kind": "sale", "text": "Terrain · " + Kit.short_money(game.plot_value(b))}
		return {}
	var mine: int = 0
	var listed: int = 0
	var min_ask: int = 0
	var works: int = 0
	for id: int in b.lots:
		var l: Lot = game.lots[id]
		if l.owner == 0:
			mine += 1
			if l.in_works():
				works += 1
		elif l.listed:
			listed += 1
			min_ask = l.ask if min_ask == 0 else mini(min_ask, l.ask)
	var al: Lot = game.auction_lot()
	if al != null and al.building == b.id:
		return {"kind": "auction", "text": ("Enchères J-%d · " % game.auction_days_left() if Auctions.stage(game) == "annonce" and game.auction_days_left() > 0 else "Enchères · ") + Kit.short_money(int(game.auction["bid"]))}
	if game.city != null and game.city.raises.has(str(b.id)):
		return {"kind": "works", "text": "Surélévation"}
	if works > 0:
		return {"kind": "works", "text": "Travaux"}
	if mine > 0 and listed == 0:
		return {"kind": "mine", "text": "À vous" if b.lots.size() == 1 else "%d lot%s à vous" % [mine, "s" if mine > 1 else ""]}
	if listed > 0:
		var t: String = "À vendre · " + Kit.short_money(min_ask)
		if listed > 1:
			t = "%d à vendre · dès %s" % [listed, Kit.short_money(min_ask)]
		return {"kind": "sale", "text": t, "mine": mine, "ask": min_ask}
	return {}


func _draw() -> void:
	_rects.clear()
	_ids.clear()
	if game == null or camera == null or not camera.is_inside_tree():
		return
	var font: Font = Kit.base_font()
	var fs: int = 12
	if price_layer:
		_draw_prices(font)
		return
	if layer == "sat" or layer == "demand":
		_draw_people(font, layer == "sat")
		return
	var cam_pos: Vector3 = camera.global_position
	var far: bool = false
	var items: Array[Array] = []
	for b: Building in game.buildings:
		var st: Dictionary = _status(b)
		var is_sel: bool = b.id == selected
		if st.is_empty() and not is_sel:
			continue
		# Hameau : on n'affiche pas les annonces hors de portée (apport et frais au-delà de la trésorerie).
		if game.city != null and not is_sel and b.id != highlight and String(st.get("kind", "")) == "sale" and float(st.get("ask", 0)) * 0.3 > float(game.cash):
			continue
		var top: Vector3 = view.top_of(b)
		if camera.is_position_behind(top):
			continue
		var p: Vector2 = camera.unproject_position(top)
		if p.x < -60.0 or p.x > size.x + 60.0 or p.y < -30.0 or p.y > size.y + 30.0:
			continue
		var dist: float = cam_pos.distance_to(top)
		far = dist > 900.0
		items.append([dist, b, st, p, is_sel])
	# Priorité : sélection, puis mes biens et chantiers, puis annonces ; à priorité égale, le plus proche.
	items.sort_custom(func(a: Array, c: Array) -> bool:
		var pa: int = _prio(a)
		var pc: int = _prio(c)
		return pa < pc if pa != pc else float(a[0]) < float(c[0]))
	# Placement sans chevauchement : décalage vers le haut, sinon simple point.
	var placed: Array[Rect2] = []
	var plan: Array[Array] = []
	for it: Array in items:
		var b0: Building = it[1]
		var st0: Dictionary = it[2]
		var txt0: String = b0.name if bool(it[4]) else String(st0.get("text", b0.name))
		var k0: String = String(st0.get("kind", "sel"))
		var w0: float = font.get_string_size(txt0, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16.0 + (14.0 if k0 in ["mine", "works", "site", "auction"] else 0.0)
		var p0: Vector2 = it[3]
		var r0: Rect2 = Rect2(p0 - Vector2(w0 * 0.5, 29.0), Vector2(w0, 22.0))
		var mode: int = 0
		if _hits(r0, placed):
			var r1: Rect2 = Rect2(r0.position - Vector2(0, 25.0), r0.size)
			if not _hits(r1, placed):
				r0 = r1
				mode = 1
			else:
				mode = 2
		if mode != 2:
			placed.append(r0)
		plan.append([it, mode, r0])
	plan.reverse()
	for pl: Array in plan:
		var it: Array = pl[0]
		var mode2: int = int(pl[1])
		var b2: Building = it[1]
		var st2: Dictionary = it[2]
		var p2: Vector2 = it[3]
		var is_sel2: bool = it[4]
		var kind: String = String(st2.get("kind", "sel"))
		var text: String = String(st2.get("text", b2.name))
		if is_sel2:
			text = b2.name
		var bg: Color = Kit.PAPER
		var fg: Color = Kit.INK
		var edge: Color = Kit.BRASS
		match kind:
			"sale":
				bg = Color.WHITE
				fg = Kit.INK
				edge = Color.WHITE
			"mine":
				bg = Color("12705A")
				fg = Color.WHITE
				edge = Color("12705A")
			"auction":
				bg = Color("7A1E25")
				fg = Kit.PAPER
				edge = Color("F2C46B")
			"works", "site":
				bg = Color("2B3A44")
				fg = Color("F2C46B")
				edge = Color("F2C46B")
		if is_sel2:
			bg = Kit.RED
			fg = Kit.PAPER
			edge = Kit.PAPER
		if b2.id == highlight and not is_sel2:
			var pulse: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.005)
			var hr: Rect2 = (pl[2] as Rect2).grow(3.0 + 3.0 * pulse)
			var hs: StyleBoxFlat = _pill(Color(0, 0, 0, 0), Color(Color("F2C46B"), 0.5 + 0.5 * pulse))
			hs.set_border_width_all(3)
			draw_style_box(hs, hr)
		if (far or mode2 == 2) and not is_sel2 and b2.id != highlight:
			draw_circle(p2, 6.5, edge)
			draw_circle(p2, 4.5, bg)
			_rects.append(Rect2(p2 - Vector2(16, 16), Vector2(32, 32)))
			_ids.append(b2.id)
			continue
		var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var icon_w: float = 14.0 if kind in ["mine", "works", "site", "auction"] else 0.0
		var h: float = 22.0
		var r: Rect2 = pl[2]
		if mode2 == 1:
			draw_line(p2, Vector2(p2.x, r.end.y), edge, 1.5, true)
		# Ombre, pilule, pointe.
		draw_style_box(_pill(Color(0, 0, 0, 0.18), Color(0, 0, 0, 0)), Rect2(r.position + Vector2(0, 2), r.size))
		draw_colored_polygon(PackedVector2Array([p2 + Vector2(-5, -8), p2 + Vector2(5, -8), p2]), edge)
		draw_style_box(_pill(bg, edge), r)
		var tx: float = r.position.x + 8.0
		if icon_w > 0.0:
			var c: Vector2 = Vector2(tx + 5.0, r.position.y + h * 0.5)
			if kind == "mine":
				draw_arc(c + Vector2(-1.5, 0), 3.2, 0.0, TAU, 12, fg, 1.6, true)
				draw_line(c + Vector2(1.7, 0), c + Vector2(6.5, 0), fg, 1.6, true)
				draw_line(c + Vector2(5.0, 0), c + Vector2(5.0, 2.6), fg, 1.6, true)
			elif kind == "auction":
				draw_line(c + Vector2(-4.0, -1.0), c + Vector2(1.0, -6.0), Color("F2C46B"), 4.4, true)
				draw_line(c + Vector2(-1.0, -3.0), c + Vector2(5.0, 3.5), Color("F2C46B"), 1.8, true)
				draw_line(c + Vector2(-5.0, 6.0), c + Vector2(2.0, 6.0), Color("F2C46B"), 2.0, true)
			else:
				draw_line(c + Vector2(-3, 6), c + Vector2(-3, -6), fg, 1.6, true)
				draw_line(c + Vector2(-5, -5), c + Vector2(6, -5), fg, 1.6, true)
				draw_line(c + Vector2(4, -5), c + Vector2(4, 0), fg, 1.2, true)
			tx += icon_w
		draw_string(font, Vector2(tx, r.position.y + h * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)
		_rects.append(r.grow(6.0))
		_ids.append(b2.id)


func _prio(it: Array) -> int:
	if bool(it[4]) or (it[1] as Building).id == highlight:
		return 0
	var k: String = String((it[2] as Dictionary).get("kind", ""))
	return 1 if k in ["mine", "works", "site", "auction"] else 2


func _hits(r: Rect2, placed: Array[Rect2]) -> bool:
	for q: Rect2 in placed:
		if q.grow(2.0).intersects(r):
			return true
	return false


func _pill(bg: Color, edge: Color) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(11)
	s.corner_detail = 5
	if edge.a > 0.0:
		s.border_color = edge
		s.set_border_width_all(1)
	return s


## Bâtiment sous un point écran (étiquette d'abord, puis le sol), ou -1.
func pick(pos: Vector2, ground: Variant) -> int:
	for i: int in range(_rects.size() - 1, -1, -1):
		if _rects[i].has_point(pos):
			return _ids[i]
	if ground == null:
		return -1
	var g: Vector3 = ground
	var best: int = -1
	var bd: float = INF
	for b: Building in game.buildings:
		if b.kind == "gone":
			continue
		var r: float = maxf(b.w, b.d) * 0.6 + 4.0
		if b.kind in ["chalet", "chalet_luxe", "ferme"]:
			r = 14.0
		var d: float = Vector2(b.x, b.z).distance_to(Vector2(g.x, g.z))
		if d < r and d < bd:
			bd = d
			best = b.id
	return best


func _draw_prices(font: Font) -> void:
	var hist: Array[Array] = game.price_history
	var ref: Array = hist[maxi(0, hist.size() - 13)] if not hist.is_empty() else []
	for i: int in Catalog.DISTRICTS.size():
		var did: String = String(Catalog.DISTRICTS[i]["id"])
		var c: Vector3 = Vector3.ZERO
		var n: int = 0
		for b: Building in game.buildings:
			if b.district == did and b.kind != "gone":
				c += view.top_of(b)
				n += 1
		if n == 0:
			continue
		c /= float(n)
		if camera.is_position_behind(c):
			continue
		var p: Vector2 = camera.unproject_position(c)
		var now: int = game.district_price(did)
		var l1: String = String(Catalog.DISTRICTS[i]["name"])
		var l2: String = Catalog.money(now) + "/m²"
		if not ref.is_empty():
			var ch: float = float(now - int(ref[i])) / maxf(1.0, float(ref[i]))
			l2 += "  " + ("+" if ch >= 0.0 else "") + Catalog.pct(ch, 1) + " /an"
		var w: float = maxf(font.get_string_size(l1, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, font.get_string_size(l2, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x) + 26.0
		var r: Rect2 = Rect2(p - Vector2(w * 0.5, 22.0), Vector2(w, 44.0))
		var col: Color = Kit.DISTRICT_COLORS[i]
		draw_style_box(_pill(Color(0, 0, 0, 0.2), Color(0, 0, 0, 0)), Rect2(r.position + Vector2(0, 3), r.size))
		var sb: StyleBoxFlat = _pill(Kit.PAPER, col)
		sb.border_width_left = 6
		draw_style_box(sb, r)
		draw_string(font, Vector2(r.position.x + 14.0, r.position.y + 17.0), l1, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Kit.SLATE)
		draw_string(font, Vector2(r.position.x + 14.0, r.position.y + 35.0), l2, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Kit.INK)


## Calques du Hameau par quartier : satisfaction des habitants (et ce qui manque) ou demande de logements.
func _draw_people(font: Font, sat_mode: bool) -> void:
	var c: City = game.city
	if c == null:
		return
	var pp: Population = c.people
	for i: int in Catalog.DISTRICTS.size():
		var did: String = String(Catalog.DISTRICTS[i]["id"])
		var ctr: Vector3 = Vector3.ZERO
		var n: int = 0
		for b: Building in game.buildings:
			if b.district == did and not b.lots.is_empty():
				ctr += view.top_of(b)
				n += 1
		if n == 0 or pp.d_people[i] < 0.5:
			continue
		ctr /= float(n)
		if camera.is_position_behind(ctr):
			continue
		var p: Vector2 = camera.unproject_position(ctr)
		var l1: String = String(Catalog.DISTRICTS[i]["name"])
		var l2: String = ""
		var col: Color = Kit.SLATE
		if sat_mode:
			var s: float = pp.d_sat[i]
			col = PagesCity.mood_color(s)
			l2 = "%d hab. · %s %d %%" % [int(round(pp.d_people[i])), Population.mood_word(s), int(s * 100.0)]
			if pp.d_missing[i] != "":
				l2 += " · manque " + Population.need_name(pp.d_missing[i]).to_lower()
		else:
			var t: float = pp.d_tension[i]
			col = Kit.RED if t > 0.4 else (Kit.GOLD if t > 0.1 else (Kit.SLATE_SOFT if t > -0.15 else Kit.SKY))
			l2 = "Demande " + ("très forte" if t > 0.4 else ("forte" if t > 0.1 else ("calme" if t > -0.15 else "faible, logements vides")))
			l2 += " · " + ("loyers ↑" if t > 0.1 else ("loyers ↓" if t < -0.15 else "loyers ="))
		var w: float = maxf(font.get_string_size(l1, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, font.get_string_size(l2, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x) + 30.0
		var r: Rect2 = Rect2(p - Vector2(w * 0.5, 22.0), Vector2(w, 44.0))
		# Gardée lisible : ni hors de l'écran, ni sous la barre du haut ou les boutons du bas.
		r.position.x = clampf(r.position.x, 8.0, maxf(8.0, size.x - w - 8.0))
		if r.position.y < size.y * 0.15 or r.position.y > size.y * 0.78:
			continue
		draw_style_box(_pill(Color(0, 0, 0, 0.2), Color(0, 0, 0, 0)), Rect2(r.position + Vector2(0, 3), r.size))
		var sb: StyleBoxFlat = _pill(Kit.PAPER, col)
		sb.border_width_left = 8
		draw_style_box(sb, r)
		draw_string(font, Vector2(r.position.x + 16.0, r.position.y + 17.0), l1, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Kit.SLATE)
		draw_string(font, Vector2(r.position.x + 16.0, r.position.y + 35.0), l2, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col.darkened(0.15))
	# Légende en haut de l'écran.
	var leg: String = "Satisfaction des habitants par quartier" if sat_mode else "Demande de logements par quartier"
	var lw: float = font.get_string_size(leg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 24.0
	var lr: Rect2 = Rect2(Vector2((size.x - lw) * 0.5, size.y * 0.24), Vector2(lw, 28.0))
	draw_style_box(_pill(Color(Kit.INK, 0.88), Color(0, 0, 0, 0)), lr)
	draw_string(font, Vector2(lr.position.x + 12.0, lr.position.y + 19.0), leg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Kit.CREAM)
