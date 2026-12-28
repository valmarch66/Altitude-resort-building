class_name Guide
extends Control
## Parcours guidé du Hameau (cycle D) : accueil en trois cartes, bouton « Y aller » de chaque étape qui ouvre
## directement la bonne fiche ou le bon outil, halo pulsé sur le bouton à toucher (ou sur la parcelle à toucher),
## et conseiller « Que faire maintenant ? ». Ne dessine rien et ne bloque aucun toucher : simple calque.

var game: Game
var hud: Hud
var bm: BuildMode
var rig: CameraRig
## Point de la carte à toucher (zonage, parcelle) : anneau pulsé ; désactivé si has_point est faux.
var point: Vector3 = Vector3.ZERO
var has_point: bool = false
var _target: Control = null
var _last_target: Control = null
var _t: float = 0.0


func setup(g: Game, h: Hud, b: BuildMode, r: CameraRig) -> void:
	game = g
	hud = h
	bm = b
	rig = r
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.guide = self


func step_id() -> String:
	return String(game.guide_goal().get("id", "")) if game != null else ""


func in_tutorial() -> bool:
	return game != null and game.city != null and game.guide < Game.GUIDE_STEPS


# =============================================================================================
# « Y aller » : chaque étape mène directement à la bonne fiche ou au bon outil
# =============================================================================================

func go() -> void:
	has_point = false
	hud.close_modal()
	match step_id():
		"studio":
			var ls: Array[Lot] = game.listings()
			if ls.is_empty():
				hud.toast("Aucune annonce pour l'instant : revenez dans quelques jours.", "info")
				return
			_open_page("lot", ls[0].id)
		"rent":
			var l: Lot = _unrented()
			if l == null:
				hud.toast("Achetez d'abord un bien.", "info")
				return
			_open_page("lot", l.id)
			hud.open_page("rent", l.id, {})
		"month":
			bm.set_active(false)
			hud.close_sheet()
			hud.set_speed(2)
			hud.toast("Le temps file. Le bilan du mois s'ouvrira tout seul avec vos loyers.", "info")
		"parcel":
			_go_buy()
		"chalet":
			var p: int = game.guide_parcel("build")
			if p < 0:
				_go_buy()
				return
			_open_build("logement", "chalet", p)
		"zone":
			var z: int = game.guide_parcel("zone")
			bm.zone_pick = City.Z_RES
			_tool("zone")
			bm._say("Touchez les parcelles vides le long des routes (l'anneau doré en montre une). Les promoteurs y bâtiront.")
			if z >= 0:
				var c: Vector2 = City.center(z)
				point = Vector3(c.x, 0.0, c.y)
				has_point = true
				_focus(point)
		"mairie":
			var m: int = game.guide_parcel("mairie")
			if m < 0:
				hud.toast("La mairie vous coûte %s : laissez rentrer les loyers, puis revenez." % Catalog.money(int(game.city.funding(game, "mairie", int(City.item("mairie")["cost"]), false)["down"])), "info")
				return
			_open_build("public", "mairie", m)
		"piste":
			var pi: Array[int] = game.guide_piste()
			if pi.size() < 2:
				hud.toast("Aucune piste traçable pour l'instant (trésorerie ou relief).", "info")
				return
			_tool("ski")
			bm.ski_mode.mode = "piste"
			bm.ski_mode.color = pi[1]
			var top: Vector2 = game.city.domain.lifts[pi[0]]["b"]
			bm.ski_mode.on_tap(Vector3(top.x, 0.0, top.y))
			var pts: PackedVector2Array = bm.ski_mode.pts
			var mid: Vector2 = pts[pts.size() / 2] if pts.size() > 0 else top
			rig.focus_on(Vector3(mid.x, 0.0, mid.y) + _toward_cam() * 160.0, 520.0, 0.8)
		"village":
			_rank_go(1)
		"commune":
			_rank_go(2)
		"station":
			_rank_go(3)
		_:
			bm.set_active(false)
			PagesCity.show_city(hud, game)


## Étapes de rang : d'abord l'équipement exigé qui n'est pas lancé, puis des habitants (zonage), sinon la Commune.
func _rank_go(ti: int) -> void:
	var c: City = game.city
	var civ: String = _rank_civic(ti)
	if civ != "":
		var p: int = game.guide_parcel(civ)
		if p < 0:
			hud.toast("%s vous coûte %s : laissez rentrer les loyers, puis revenez." % [String(City.item(civ)["name"]), Catalog.money(int(game.city.funding(game, civ, int(City.item(civ)["cost"]), false)["down"]))], "info")
			return
		_open_build(String(City.item(civ)["cat"]), civ, p)
		return
	if c.pop < int(City.TIERS[ti]["pop"]):
		var z: int = game.guide_parcel("zone")
		bm.zone_pick = City.Z_RES
		_tool("zone")
		bm._say("Il faut des habitants : zonez du résidentiel le long des routes, les promoteurs y bâtiront des maisons.")
		if z >= 0:
			var zc: Vector2 = City.center(z)
			point = Vector3(zc.x, 0.0, zc.y)
			has_point = true
			_focus(point)
		return
	bm.set_active(false)
	PagesCity.show_city(hud, game)


## Premier équipement exigé pour le rang ti dont le chantier n'est pas encore lancé (vide sinon).
func _rank_civic(ti: int) -> String:
	for id: Variant in (City.TIERS[ti]["need"] as Array):
		if not game.city.has_civic(String(id), false):
			return String(id)
	return ""


## Libellé du bouton de l'étape (les étapes de rang changent selon ce qui manque).
func go_label() -> String:
	var g: Dictionary = game.guide_goal()
	if g.is_empty():
		return ""
	var ti: int = {"village": 1, "commune": 2, "station": 3}.get(String(g["id"]), 0)
	if ti > 0:
		if _rank_civic(ti) != "":
			return "Bâtir"
		return "Zoner" if game.city.pop < int(City.TIERS[ti]["pop"]) else "Voir"
	return String(g["go"])


func _go_buy() -> void:
	var p: int = game.guide_parcel("buy")
	_tool("buy")
	if p < 0:
		bm._say("Aucune parcelle desservie dans vos moyens : laissez rentrer les loyers.", true)
		return
	var c: Vector2 = City.center(p)
	bm.on_map_tap(Vector2.ZERO, Vector3(c.x, 0.0, c.y))
	_focus(Vector3(c.x, 0.0, c.y))


func _open_build(cat: String, item: String, p: int) -> void:
	_tool("build")
	bm.item_pick = item
	bm._pick_cat(cat)
	var c: Vector2 = City.center(p)
	bm.on_map_tap(Vector2.ZERO, Vector3(c.x, 0.0, c.y))
	_focus(Vector3(c.x, 0.0, c.y))


func _tool(key: String) -> void:
	hud.close_sheet()
	bm.set_active(true)
	bm.set_tool(key)


func _open_page(kind: String, id: int) -> void:
	bm.set_active(false)
	hud._stack.clear()
	hud.open_page(kind, id)


func _unrented() -> Lot:
	for l: Lot in game.my_lots():
		if l.rent_mode == "" and not l.in_works() and l.venture == "":
			return l
	return null


func _toward_cam() -> Vector3:
	var yaw: float = deg_to_rad(rig.yaw_deg)
	return Vector3(sin(yaw), 0.0, cos(yaw))


## Cadre un point au-dessus du panneau Construire (qui couvre le bas de l'écran).
func _focus(p: Vector3) -> void:
	if rig != null:
		rig.focus_on(p + _toward_cam() * 95.0, 250.0, 0.8)


# =============================================================================================
# Halo sur le bouton à toucher
# =============================================================================================

## Libellés (début du texte) ou métadonnées des boutons à toucher pour l'étape, du plus profond au plus général.
func _wanted() -> Array:
	match step_id():
		"studio":
			return ["Acheter au prix"]
		"rent":
			return ["Appliquer", "Louer ce bien", "Gérer la location"]
		"month":
			return [["guide_speed", 2]] if hud.speed < 2 else []
		"parcel":
			return ["Acheter ·"]
		"chalet":
			return ["Construire ·"] if bm.active and bm.tool == "build" and bm.item_pick == "chalet" else []
		"mairie":
			return ["Construire ·"] if bm.active and bm.tool == "build" and bm.item_pick == "mairie" else []
		"zone":
			return [["zone", City.Z_RES]] if bm.active and bm.tool == "zone" and bm.zone_pick != City.Z_RES else []
		"piste":
			return [["ski_validate", true]] if bm.active and bm.tool == "ski" else []
		"village", "commune", "station":
			return ["Construire ·"] if bm.active and bm.tool == "build" else []
	return []


func _find(n: Node, key: Variant) -> Control:
	if n is Button and (n as Button).is_visible_in_tree() and not (n as Button).disabled:
		var b: Button = n
		if key is String and b.text.begins_with(String(key)):
			return b
		if key is Array and b.has_meta(String(key[0])) and b.get_meta(String(key[0])) == key[1]:
			return b
	for c: Node in n.get_children():
		if c == self:
			continue
		var r: Control = _find(c, key)
		if r != null:
			return r
	return null


func _process(delta: float) -> void:
	_t += delta
	_target = null
	if game == null or game.city == null or hud == null or not hud.visible or hud.has_modal():
		queue_redraw()
		return
	if not bm.active or bm.tool != "zone":
		has_point = false
	# Étape « studio » : l'annonce la moins chère est mise en avant sur la carte.
	hud.markers.highlight = -1
	if step_id() == "studio":
		var ls: Array[Lot] = game.listings()
		if not ls.is_empty():
			hud.markers.highlight = ls[0].building
	for key: Variant in _wanted():
		_target = _find(hud, key)
		if _target != null:
			break
	if _target == null and in_tutorial() and not has_point and _idle() and not hud.is_sheet_expanded():
		_target = hud.guide_button()
	if _target != null and _target != _last_target and hud._scroll.is_ancestor_of(_target):
		hud._scroll.ensure_control_visible(_target)
	_last_target = _target
	queue_redraw()


## Rien d'utile n'est ouvert pour l'étape : le halo revient sur « Y aller ».
func _idle() -> bool:
	match step_id():
		"month":
			return false
		"chalet", "mairie", "parcel", "piste":
			return not bm.active
		"zone":
			return not (bm.active and bm.tool == "zone")
	return true


func _draw() -> void:
	var pulse: float = 0.5 + 0.5 * sin(_t * 5.0)
	if _target != null:
		var r: Rect2 = Rect2(_target.global_position - global_position, _target.size).grow(3.0 + 3.0 * pulse)
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0)
		sb.set_corner_radius_all(14)
		sb.set_border_width_all(3)
		sb.border_color = Color(Color("F2C46B"), 0.55 + 0.45 * pulse)
		sb.shadow_color = Color(Color("F2C46B"), 0.35 * pulse)
		sb.shadow_size = 10
		sb.anti_aliasing = true
		draw_style_box(sb, r)
	if has_point and rig != null and rig.camera != null and not rig.camera.is_position_behind(point):
		var sp: Vector2 = rig.camera.unproject_position(point) - global_position
		for k: int in 2:
			var ph: float = fmod(_t * 0.9 + 0.5 * float(k), 1.0)
			draw_arc(sp, 14.0 + 26.0 * ph, 0.0, TAU, 40, Color(Color("F2C46B"), 1.0 - ph), 3.0, true)
		draw_circle(sp, 6.0, Color("F2C46B"))
		draw_arc(sp, 6.0, 0.0, TAU, 20, Kit.INK, 1.5, true)


# =============================================================================================
# Accueil : trois cartes illustrées
# =============================================================================================

const CARDS: Array[Array] = [
	["buy", "Achetez et louez", "Achetez un studio à crédit et louez-le : les loyers remboursent le prêt. Un majordome peut tenir toutes vos locations à jour."],
	["build", "Bâtissez la ville", "Achetez des terrains tôt : une école, un parc ou une gare à côté, et ils prennent de la valeur. Bâtissez dessus, ou revendez."],
	["ski", "La station est à vous", "Une remontée, une piste : tout le reste est à construire. Vous fixez le prix du forfait et la caisse vous revient chaque mois."],
]


## Accueil d'une nouvelle partie du Hameau : 3 cartes, puis la première étape s'ouvre d'elle-même.
func welcome(page: int = 0) -> void:
	var v: VBoxContainer = Kit.vbox(10)
	var kick: Label = Kit.label("BIENVENUE AUX %s  ·  %d / 3" % [WorldGen.HAMEAU_NAME.to_upper(), page + 1], "Caption")
	kick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kick.add_theme_color_override("font_color", Kit.BRASS_DARK)
	v.add_child(kick)
	var art: WelcomeArt = WelcomeArt.new()
	art.scene = String(CARDS[page][0])
	art.custom_minimum_size = Vector2(0, 150)
	v.add_child(art)
	var t: Label = Kit.label(String(CARDS[page][1]), "Title")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var body: Label = Kit.label(String(CARDS[page][2]), "Body", true)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(body)
	if page == 0:
		var cash: Label = Kit.label("Vous démarrez avec %s." % Catalog.money(game.cash), "Small", true)
		cash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(cash)
	var dots: HBoxContainer = Kit.hbox(6)
	dots.alignment = BoxContainer.ALIGNMENT_CENTER
	for i: int in 3:
		var d: ColorRect = ColorRect.new()
		d.custom_minimum_size = Vector2(18 if i == page else 7, 7)
		d.color = Kit.BRASS if i == page else Kit.LINE
		dots.add_child(d)
	v.add_child(dots)
	if page < 2:
		v.add_child(Kit.button("Suivant", "Primary", func() -> void: welcome(page + 1)))
		var skip: Button = Kit.button("Passer", "Ghost", _start)
		v.add_child(skip)
	else:
		v.add_child(Kit.button("Première étape : acheter un studio", "Primary", _start))
	hud.show_modal(v)


func _start() -> void:
	hud.close_modal()
	hud.set_speed(1)
	go()


# =============================================================================================
# Conseiller « Que faire maintenant ? »
# =============================================================================================

## 1 à 3 actions concrètes selon la partie, chacune avec un bouton qui y mène.
func advice() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var g: Dictionary = game.guide_goal()
	if not g.is_empty():
		out.append({"text": String(g["text"]), "why": String(g["hint"]), "label": go_label(), "do": go})
	var free: Lot = _unrented()
	if free != null and step_id() != "rent":
		var fid: int = free.id
		out.append({"text": "Louez %s" % free.title().to_lower(), "why": "Un bien vide ne rapporte rien et coûte ses charges.",
			"label": "Louer", "do": func() -> void:
				hud.close_modal()
				_open_page("lot", fid)
				hud.open_page("rent", fid, {})})
	if game.cash < 0:
		out.append({"text": "Renflouez la trésorerie", "why": "Découvert : la banque prend des agios. Louez ou revendez un bien.",
			"label": "Mes biens", "do": func() -> void:
				hud.close_modal()
				_open_page("mine", -1)})
	elif game.city != null and out.size() < 3:
		var c: City = game.city
		var civ: String = _rank_civic(c.tier + 1) if c.tier + 1 < City.TIERS.size() else ""
		var dup: bool = step_id() == "mairie" or (step_id() in ["village", "commune", "station"] and go_label() == "Bâtir")
		if civ != "" and not dup:
			var cid: String = civ
			out.append({"text": "Construisez : %s" % String(City.item(civ)["name"]).to_lower(), "why": "Exigé pour le rang %s." % String(City.TIERS[c.tier + 1]["name"]),
				"label": "Bâtir", "do": func() -> void:
					hud.close_modal()
					var p: int = game.guide_parcel(cid)
					if p >= 0:
						_open_build(String(City.item(cid)["cat"]), cid, p)
					else:
						_tool("build")
						bm._pick_cat(String(City.item(cid)["cat"]))})
		elif c.demand_res > 0.5 and out.size() < 3 and step_id() != "zone" and go_label() != "Zoner":
			out.append({"text": "Zonez du résidentiel", "why": "Des familles veulent s'installer : les promoteurs bâtiront.",
				"label": "Zoner", "do": func() -> void:
					hud.close_modal()
					bm.zone_pick = City.Z_RES
					_tool("zone")})
	if hud.speed == 0 and out.size() < 3:
		out.append({"text": "Relancez le temps", "why": "Le jeu est en pause : loyers et chantiers attendent.",
			"label": "Reprendre", "do": func() -> void:
				hud.close_modal()
				hud.set_speed(1)})
	if out.size() > 3:
		out.resize(3)
	return out


func show_advice() -> void:
	var v: VBoxContainer = Kit.vbox(10)
	var t: Label = Kit.label("Que faire maintenant ?", "Title")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if in_tutorial():
		var st: Label = Kit.label("Parcours du Hameau · étape %d sur %d" % [game.guide + 1, Game.GUIDE_STEPS], "Caption")
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(st)
		v.add_child(Kit.progress(float(game.guide) / float(Game.GUIDE_STEPS), Kit.BRASS))
	var items: Array[Dictionary] = advice()
	if items.is_empty():
		v.add_child(Kit.label("Tout tourne. Laissez filer le temps, guettez les bonnes affaires au Marché.", "Body", true))
	for i: int in items.size():
		var it: Dictionary = items[i]
		var card: PanelContainer = Kit.card("Card")
		var cv: VBoxContainer = Kit.vbox(4)
		card.add_child(cv)
		cv.add_child(Kit.label(String(it["text"]), "Strong" if i == 0 else "Body", true))
		cv.add_child(Kit.label(String(it["why"]), "Small", true))
		if i == 0 and game.guide_progress() != "" and not game.guide_goal().is_empty():
			cv.add_child(Kit.label(game.guide_progress(), "Caption", true))
		var b: Button = Kit.button(String(it["label"]) + "  ›", "Primary" if i == 0 else "Seg", it["do"] as Callable)
		b.set_meta("advice", i)
		cv.add_child(b)
		v.add_child(card)
	v.add_child(Kit.button("Fermer", "Ghost", hud.close_modal))
	hud.show_modal(v)


## Illustrations des cartes d'accueil, dessinées au trait (même palette que les vignettes des fiches).
class WelcomeArt extends Control:
	var scene: String = "buy"

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var cx: float = w * 0.5
		var sky: StyleBoxFlat = StyleBoxFlat.new()
		sky.bg_color = Color("DCE8F2")
		sky.set_corner_radius_all(14)
		draw_style_box(sky, Rect2(Vector2.ZERO, size))
		# Montagnes douces et sol enneigé.
		draw_colored_polygon(PackedVector2Array([Vector2(0, h * 0.62), Vector2(w * 0.22, h * 0.22), Vector2(w * 0.4, h * 0.5),
			Vector2(w * 0.6, h * 0.14), Vector2(w, h * 0.6), Vector2(w, h * 0.8), Vector2(0, h * 0.8)]), Color("B9C6D6"))
		draw_colored_polygon(PackedVector2Array([Vector2(w * 0.52, h * 0.26), Vector2(w * 0.6, h * 0.14), Vector2(w * 0.68, h * 0.26),
			Vector2(w * 0.6, h * 0.23)]), Color("F7FAFC"))
		draw_colored_polygon(PackedVector2Array([Vector2(0, h * 0.72), Vector2(w * 0.5, h * 0.64), Vector2(w, h * 0.7), Vector2(w, h - 14),
			Vector2(w - 4, h - 1), Vector2(w - 14, h), Vector2(14, h), Vector2(4, h - 1), Vector2(0, h - 14)]), Color("F7FAFC"))
		match scene:
			"buy":
				_block(Vector2(cx - 34, h * 0.78), 68, 58, 3)
				_tag(Vector2(cx + 30, h * 0.3), "À vous")
				_key(Vector2(cx - 70, h * 0.34))
			"build":
				_chalet(Vector2(cx - 62, h * 0.82), 46)
				_chalet(Vector2(cx + 4, h * 0.84), 56)
				# Parcelle tracée et grue.
				var pr: Rect2 = Rect2(cx + 62, h * 0.66, 54, 26)
				draw_rect(pr, Color("E3B04B", 0.25))
				draw_rect(pr, Color("C8A15A"), false, 2.0)
				draw_line(Vector2(cx + 100, h * 0.66), Vector2(cx + 100, h * 0.2), Color("D98A35"), 4.0)
				draw_line(Vector2(cx + 70, h * 0.22), Vector2(cx + 132, h * 0.22), Color("D98A35"), 4.0)
				draw_line(Vector2(cx + 76, h * 0.22), Vector2(cx + 76, h * 0.42), Kit.INK, 1.5)
				draw_line(Vector2(0, h * 0.92), Vector2(w, h * 0.9), Color("9AA3A8"), 6.0)
			"ski":
				# Piste qui serpente, remontée et skieurs.
				var piste: PackedVector2Array = PackedVector2Array()
				for i: int in 13:
					var f: float = float(i) / 12.0
					piste.append(Vector2(w * 0.62 + sin(f * 5.0) * w * 0.08 - f * w * 0.2, h * 0.2 + f * h * 0.62))
				draw_polyline(piste, Color("FFFFFF"), 18.0, true)
				draw_polyline(piste, Color("3F78C8", 0.6), 2.0, true)
				draw_line(Vector2(w * 0.78, h * 0.78), Vector2(w * 0.7, h * 0.16), Kit.INK, 1.5, true)
				for k: int in 4:
					var q: Vector2 = Vector2(w * 0.78, h * 0.78).lerp(Vector2(w * 0.7, h * 0.16), 0.15 + 0.22 * float(k))
					draw_line(q, q + Vector2(0, 8), Kit.INK, 1.2)
					draw_rect(Rect2(q + Vector2(-4, 8), Vector2(8, 4)), Color("A8232C"))
				for k2: int in 3:
					var s: Vector2 = piste[3 + k2 * 3] + Vector2(4, -6)
					draw_circle(s, 3.0, [Color("A8232C"), Color("3D6E9E"), Color("2F6B4A")][k2])
					draw_line(s + Vector2(-6, 6), s + Vector2(6, 4), Kit.INK, 1.5)
				_chalet(Vector2(w * 0.2, h * 0.86), 40)
				_people(Vector2(w * 0.36, h * 0.9))
		# Sapins aux bords.
		for x: float in [w * 0.06, w * 0.12, w * 0.9, w * 0.95]:
			_fir(Vector2(x, h * 0.8), 26.0)

	func _fir(base: Vector2, hh: float) -> void:
		for k: int in 3:
			var y: float = base.y - hh * (0.25 + 0.3 * float(k))
			var half: float = hh * (0.38 - 0.1 * float(k))
			draw_colored_polygon(PackedVector2Array([Vector2(base.x - half, y + hh * 0.28), Vector2(base.x, y - hh * 0.18), Vector2(base.x + half, y + hh * 0.28)]), Color("2F6B45"))
		draw_rect(Rect2(base.x - 2, base.y - hh * 0.06, 4, hh * 0.1), Color("6B4A2F"))

	func _chalet(base: Vector2, s: float) -> void:
		draw_rect(Rect2(base.x, base.y - s * 0.55, s, s * 0.55), Color("A9744A"))
		draw_rect(Rect2(base.x, base.y - s * 0.2, s, s * 0.2), Color("8F959A"))
		draw_colored_polygon(PackedVector2Array([Vector2(base.x - s * 0.14, base.y - s * 0.5), Vector2(base.x + s * 0.5, base.y - s * 0.95),
			Vector2(base.x + s * 1.14, base.y - s * 0.5)]), Color("F7FAFC"))
		draw_polyline(PackedVector2Array([Vector2(base.x - s * 0.14, base.y - s * 0.5), Vector2(base.x + s * 0.5, base.y - s * 0.95),
			Vector2(base.x + s * 1.14, base.y - s * 0.5)]), Color("9FB0C2"), 1.5, true)
		for i: int in 2:
			draw_rect(Rect2(base.x + s * (0.18 + 0.42 * float(i)), base.y - s * 0.44, s * 0.2, s * 0.16), Color("F2C46B"))

	func _block(base: Vector2, bw: float, bh: float, floors: int) -> void:
		draw_rect(Rect2(base.x, base.y - bh, bw, bh), Color("E8DCC4"))
		draw_rect(Rect2(base.x, base.y - bh * 0.22, bw, bh * 0.22), Color("8F959A"))
		for f: int in floors:
			var y: float = base.y - bh * 0.3 - float(f) * bh * 0.24
			draw_rect(Rect2(base.x - 3, y + 2, bw + 6, 3), Color("8A5A34"))
			for i: int in 3:
				draw_rect(Rect2(base.x + 7 + float(i) * (bw - 14) / 3.0, y - 10, 9, 9), Color("F2C46B") if (i + f) % 2 == 0 else Color("6E8296"))
		draw_colored_polygon(PackedVector2Array([Vector2(base.x - 8, base.y - bh), Vector2(base.x + bw * 0.5, base.y - bh - 22),
			Vector2(base.x + bw + 8, base.y - bh)]), Color("F7FAFC"))

	func _tag(p: Vector2, text: String) -> void:
		var font: Font = Kit.base_font()
		var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var r: Rect2 = Rect2(p - Vector2(tw * 0.5 + 9, 13), Vector2(tw + 18, 24))
		var sb: StyleBoxFlat = Kit.flat(Kit.INK, 12, Kit.BRASS, 1)
		draw_style_box(sb, r)
		draw_string(font, Vector2(r.position.x + 9, r.position.y + 17), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Kit.BRASS_LIGHT)

	func _key(p: Vector2) -> void:
		draw_arc(p, 9.0, 0.0, TAU, 24, Kit.BRASS_DARK, 4.0, true)
		draw_line(p + Vector2(9, 0), p + Vector2(34, 0), Kit.BRASS_DARK, 4.0)
		draw_line(p + Vector2(28, 0), p + Vector2(28, 8), Kit.BRASS_DARK, 4.0)
		draw_line(p + Vector2(22, 0), p + Vector2(22, 6), Kit.BRASS_DARK, 4.0)

	func _people(p: Vector2) -> void:
		for i: int in 3:
			var q: Vector2 = p + Vector2(float(i) * 11.0, 0)
			draw_circle(q + Vector2(0, -16), 3.2, Color("E8C4A0"))
			draw_rect(Rect2(q + Vector2(-3.5, -12), Vector2(7, 11)), [Color("A8232C"), Color("3D6E9E"), Color("2F6B4A")][i])
