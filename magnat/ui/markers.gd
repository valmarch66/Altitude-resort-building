class_name Markers
extends Control
## Étiquettes posées sur la carte au-dessus des bâtiments : « À vendre » (or), vos biens (bleu nuit et laiton),
## chantiers (grue et avancement). Dessinées en une passe ; servent aussi de cibles tactiles.

var game: Game
var view: StationView
var camera: Camera3D
var selected: int = -1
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
	if works > 0:
		return {"kind": "works", "text": "Travaux"}
	if mine > 0 and listed == 0:
		return {"kind": "mine", "text": "À vous" if b.lots.size() == 1 else "%d lot%s à vous" % [mine, "s" if mine > 1 else ""]}
	if listed > 0:
		var t: String = "À vendre · " + Kit.short_money(min_ask)
		if listed > 1:
			t = "%d à vendre · dès %s" % [listed, Kit.short_money(min_ask)]
		return {"kind": "sale", "text": t, "mine": mine}
	return {}


func _draw() -> void:
	_rects.clear()
	_ids.clear()
	if game == null or camera == null or not camera.is_inside_tree():
		return
	var font: Font = Kit.base_font()
	var fs: int = 12
	var cam_pos: Vector3 = camera.global_position
	var far: bool = false
	var items: Array[Array] = []
	for b: Building in game.buildings:
		var st: Dictionary = _status(b)
		var is_sel: bool = b.id == selected
		if st.is_empty() and not is_sel:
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
	items.sort_custom(func(a: Array, c: Array) -> bool: return float(a[0]) > float(c[0]))
	for it: Array in items:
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
				bg = Color("F3E3B8")
				fg = Color("5A3F12")
				edge = Kit.GOLD
			"mine":
				bg = Kit.INK
				fg = Kit.BRASS_LIGHT
				edge = Kit.BRASS
			"works", "site":
				bg = Color("2B3A44")
				fg = Color("F2C46B")
				edge = Color("F2C46B")
		if is_sel2:
			bg = Kit.RED
			fg = Kit.PAPER
			edge = Kit.PAPER
		if far and not is_sel2:
			draw_circle(p2, 6.5, edge)
			draw_circle(p2, 4.5, bg)
			_rects.append(Rect2(p2 - Vector2(16, 16), Vector2(32, 32)))
			_ids.append(b2.id)
			continue
		var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var icon_w: float = 14.0 if kind in ["mine", "works", "site"] else 0.0
		var w: float = tw + 16.0 + icon_w
		var h: float = 22.0
		var r: Rect2 = Rect2(p2 - Vector2(w * 0.5, h + 7.0), Vector2(w, h))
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
			else:
				draw_line(c + Vector2(-3, 6), c + Vector2(-3, -6), fg, 1.6, true)
				draw_line(c + Vector2(-5, -5), c + Vector2(6, -5), fg, 1.6, true)
				draw_line(c + Vector2(4, -5), c + Vector2(4, 0), fg, 1.2, true)
			tx += icon_w
		draw_string(font, Vector2(tx, r.position.y + h * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)
		_rects.append(r.grow(6.0))
		_ids.append(b2.id)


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
		var r: float = maxf(b.w, b.d) * 0.6 + 4.0
		if b.kind in ["chalet", "chalet_luxe", "ferme"]:
			r = 14.0
		var d: float = Vector2(b.x, b.z).distance_to(Vector2(g.x, g.z))
		if d < r and d < bd:
			bd = d
			best = b.id
	return best
