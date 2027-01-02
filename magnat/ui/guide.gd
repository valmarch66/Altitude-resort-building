class_name Guide
extends Control
## Parcours guidé du Hameau, mené par Victoire : accueil illustré, bulle de conseil à chaque nouvelle étape, projecteur sur
## le bouton à toucher (ou repère sur la parcelle), médaille à chaque réussite, conseiller « Que faire maintenant ? ».
## Après les neuf étapes, le même calque ouvre les scènes et les missions de l'histoire (sim/story.gd).
## Ne bloque aucun toucher : simple calque.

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
var _dim: float = 0.0             ## force du projecteur
var _bubble: PanelContainer       ## conseil de Victoire sous le bandeau
var _bubble_left: float = 0.0
var _said: String = ""            ## étape déjà commentée
var _medal: Control               ## médaille « étape réussie »
var _speed0: int = 1
var _hands_off: bool = false      ## le joueur fait défiler la fiche : on ne le contrarie pas


func setup(g: Game, h: Hud, b: BuildMode, r: CameraRig) -> void:
	game = g
	hud = h
	bm = b
	rig = r
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.guide = self
	game.objective_done.connect(_on_step_done)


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
	_hide_bubble()
	if not in_tutorial():
		story_next()
		return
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
			bm.ski_mode.mode = "plan"
			_tool("ski")
			var top: Vector2 = game.city.domain.lifts[0]["b"]
			var mid: Vector2 = (top + (game.city.domain.lifts[0]["a"] as Vector2)) * 0.5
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
	if not in_tutorial() and story() != null:
		return "Écouter" if story().waiting() else "Y aller" if story().phase == Story.PLAY else "Ouvrir"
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
			return [["ski_level", 2], ["ski_validate", true]] if bm.active and bm.tool == "ski" else []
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
	_step_bubble(delta)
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
	_reveal()
	_last_target = _target
	queue_redraw()


## Garde le bouton à toucher entièrement visible au-dessus de la barre du bas. La fiche se reconstruit chaque jour et se
## met en place en plusieurs images : on insiste tant que le joueur ne fait pas défiler lui-même.
func _reveal() -> void:
	if _target == null or not hud._scroll.is_ancestor_of(_target):
		_hands_off = false
		return
	if hud.is_dragging():
		_hands_off = true
	var gap: float = _target.get_global_rect().grow(8.0).end.y - hud._scroll.get_global_rect().end.y
	if not _hands_off and gap > 0.5:
		hud._scroll.scroll_vertical += ceili(gap)


## Partie visible du bouton : rien n'est entouré par-dessus la barre du bas ou l'en-tête.
func _target_rect() -> Rect2:
	var r: Rect2 = _target.get_global_rect()
	if hud._scroll.is_ancestor_of(_target):
		r = r.intersection(hud._scroll.get_global_rect())
	r.position -= global_position
	return r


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
	var pulse: float = 0.5 + 0.5 * sin(_t * 4.0)
	var lit: bool = _target != null and in_tutorial() and _target != hud.guide_button()
	_dim = move_toward(_dim, 1.0 if lit else 0.0, 0.08)
	var seen: Rect2 = _target_rect() if _target != null else Rect2()
	if seen.size.y > 20.0:
		var r: Rect2 = seen.grow(4.0)
		if _dim > 0.01:
			# Projecteur : tout s'assombrit doucement sauf le bouton à toucher.
			var far: float = maxf(size.x, size.y) + 40.0
			var mask: StyleBoxFlat = StyleBoxFlat.new()
			mask.draw_center = false
			mask.set_border_width_all(int(far))
			mask.border_color = Color(Kit.NIGHT, 0.34 * _dim)
			mask.set_corner_radius_all(int(far) + 16)
			mask.corner_detail = 12
			draw_style_box(mask, r.grow(float(int(far))))
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_corner_radius_all(17)
		sb.set_border_width_all(2)
		sb.border_color = Color("FFE2A6")
		draw_style_box(sb, r)
		var out: StyleBoxFlat = sb.duplicate() as StyleBoxFlat
		out.set_corner_radius_all(int(20.0 + 6.0 * pulse))
		out.border_color = Color(Kit.BRASS, 0.75 * (1.0 - pulse))
		draw_style_box(out, r.grow(3.0 + 7.0 * pulse))
		if not lit:   # le projecteur suffit : pas de repère posé sur les chiffres de la fiche
			var up: bool = r.position.y > 150.0
			_pin(Vector2(clampf(r.get_center().x, 24.0, size.x - 24.0), r.position.y - 8.0 if up else r.end.y + 8.0), up)
	if has_point and rig != null and rig.camera != null and not rig.camera.is_position_behind(point):
		var sp: Vector2 = rig.camera.unproject_position(point) - global_position
		for k: int in 2:
			var ph: float = fmod(_t * 0.7 + 0.5 * float(k), 1.0)
			draw_set_transform(sp, 0.0, Vector2(1.0, 0.55))
			draw_arc(Vector2.ZERO, 10.0 + 30.0 * ph, 0.0, TAU, 40, Color(Kit.BRASS, 1.0 - ph), 3.0, true)
			draw_set_transform(Vector2.ZERO)
		_pin(sp, true)


## Repère en laiton, une goutte qui rebondit et pointe vers la cible.
func _pin(tip: Vector2, down: bool) -> void:
	var d: float = 1.0 if down else -1.0
	var q: Vector2 = tip - Vector2(0.0, d * (3.0 + 7.0 * absf(sin(_t * 3.2))))
	var c: Vector2 = q - Vector2(0.0, d * 23.0)
	var pts: PackedVector2Array = PackedVector2Array([q])
	for i: int in 19:
		var a: float = deg_to_rad(-30.0 - 240.0 * float(i) / 18.0) * -1.0 if down else deg_to_rad(-30.0 - 240.0 * float(i) / 18.0)
		pts.append(c + Vector2(cos(a), sin(a) * -1.0) * 12.0)
	var shade: PackedVector2Array = pts.duplicate()
	for i2: int in shade.size():
		shade[i2] += Vector2(0, 2)
	draw_colored_polygon(shade, Color(0, 0, 0, 0.28))
	draw_colored_polygon(pts, Kit.BRASS)
	pts.append(q)
	draw_polyline(pts, Color("FFE2A6"), 1.6, true)
	draw_circle(c, 5.0, Kit.NIGHT)
	draw_circle(c, 2.4, Color("FFE2A6"))


# =============================================================================================
# Bulle de Victoire et médaille d'étape
# =============================================================================================

## Une phrase de Victoire sous le bandeau, au début de chaque étape du parcours. Elle s'efface seule.
func _step_bubble(delta: float) -> void:
	if _bubble != null:
		_bubble_left -= delta
		var hide: bool = _bubble_left <= 0.0 or hud.has_modal() or bm.active or not hud.visible
		_bubble.modulate.a = move_toward(_bubble.modulate.a, 0.0 if hide else 1.0, delta * 4.0)
		if hide and _bubble.modulate.a <= 0.01:
			_bubble.queue_free()
			_bubble = null
	if game == null or not in_tutorial() or not hud.visible or hud.has_modal() or bm.active or hud._sheet.visible or _medal != null:
		return
	if _said != step_id():
		_said = step_id()
		say(String(game.guide_goal()["hint"]))


func say(text: String, mood: String = "") -> void:
	if _bubble != null:
		_bubble.queue_free()
	_bubble = PanelContainer.new()
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st: StyleBoxFlat = Kit.flat(Kit.PAPER, 18, Kit.BRASS, 0, 10.0)
	st.border_width_left = 0
	st.shadow_color = Color(0.02, 0.05, 0.10, 0.28)
	st.shadow_size = 12
	st.shadow_offset = Vector2(0, 3)
	_bubble.add_theme_stylebox_override("panel", st)
	var h: HBoxContainer = Kit.hbox(10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.add_child(h)
	var md: Panel = StoryView.medal("victoire", 52.0)
	(md.get_meta("tex") as TextureRect).texture = StoryView.face("victoire", mood)
	h.add_child(md)
	var v: VBoxContainer = Kit.vbox(0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var n: Label = Kit.label("Victoire", "Brass")
	n.add_theme_font_override("font", Kit.display_font())
	n.add_theme_font_size_override("font_size", 15)
	v.add_child(n)
	var body: Label = Kit.label(text, "Small", true)
	body.custom_minimum_size.x = size.x - 36.0 - 82.0
	v.add_child(body)
	add_child(_bubble)
	var o: Rect2 = Rect2(hud._objective.position, hud._objective.size)
	_bubble.position = Vector2(18.0, o.end.y + 8.0)
	_bubble.size = Vector2(size.x - 36.0, 0.0)
	_bubble.reset_size.call_deferred()
	_bubble.modulate.a = 0.0
	_bubble_left = 6.0 + float(text.length()) * 0.045


func _hide_bubble() -> void:
	_bubble_left = 0.0


## Étape franchie : une médaille se pose au centre, avec la prime, puis disparaît toute seule.
func _on_step_done(i: int) -> void:
	if game.city == null or i >= Game.GUIDE_STEPS or not hud.visible or i < 0:
		return
	if _medal != null:
		_medal.queue_free()
	var g: Dictionary = Game.HAMEAU_GOALS[i]
	_medal = StepMedal.new()
	(_medal as StepMedal).setup(i + 1, Game.GUIDE_STEPS, "+ " + Catalog.money(int(g["reward"])))
	add_child(_medal)
	_medal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mine: Control = _medal
	(_medal as StepMedal).ended.connect(func() -> void:
		mine.queue_free()
		if _medal == mine:
			_medal = null)


# =============================================================================================
# Accueil et scènes de l'histoire
# =============================================================================================

## Le premier geste du jeu, après le prologue ; les autres s'apprennent en jouant, étape par étape.
const GESTURES: Array[Array] = [
	["victoire", "joie", "On commence petit : un studio, un crédit, un loyer. Le premier trade de votre nouvelle vie.", "achat"],
]


func story() -> Story:
	return game.region.story if game != null and game.region != null else null


## Accueil d'une nouvelle partie du Hameau : le prologue, un premier geste, puis la première étape s'ouvre d'elle-même.
func welcome(_page: int = 0) -> void:
	var d: Dictionary = story().prologue_scene(game)
	(d["lines"] as Array).append_array(GESTURES)
	_play(d, "Choisir mon studio", true, func(_p: String) -> void:
		story().prologue = true
		if story().phase == Story.INTRO:
			story().advance(game)
		hud.set_speed(1)
		go())


func _play(d: Dictionary, label: String, can_skip: bool, done: Callable) -> void:
	var sv: StoryView = StoryView.new()
	sv.setup(d)
	sv.last_label = label
	sv.skippable = can_skip
	sv.safe_top = hud.safe_top
	sv.safe_bottom = hud.safe_bottom
	_speed0 = hud.speed
	hud.set_speed(0)
	hud.show_scene(sv)
	sv.finished.connect(func(p: String) -> void:
		hud.close_modal()
		done.call(p))


## La suite de l'histoire : la scène qui attend, ou la mission en cours.
func story_next() -> void:
	var s: Story = story()
	if s == null:
		return
	if s.waiting():
		story_go()
		return
	var m: Dictionary = s.next_mission()
	if m.is_empty():
		hud.open_page("story", -1, {})
	else:
		mission_go(m)


## Joue la scène qui attend (précédée du prologue pour une partie commencée avant l'histoire).
func story_go() -> void:
	var s: Story = story()
	if s == null or not s.waiting():
		return
	hud.close_sheet()
	bm.set_active(false)
	if not s.prologue:
		_play(s.prologue_scene(game), "Continuer", true, func(_p: String) -> void:
			s.prologue = true
			hud.set_speed(_speed0)
			story_go())
		return
	var d: Dictionary = s.scene(game)
	var outro: bool = s.phase == Story.OUTRO
	_play(d, "Tourner la page" if outro else "Voir les missions", (d["choice"] as Dictionary).is_empty(), func(pick: String) -> void:
		var ended: String = String(s.current()["title"])
		var keep: String = String(s.current()["keep"])
		var paid: int = s.advance(game, pick)
		hud.set_speed(_speed0)
		if outro:
			_chapter_done(ended, keep, paid)
		else:
			hud.open_page("story", -1, {}))


## Fin de chapitre : récompense et souvenir, puis le chapitre suivant.
func _chapter_done(title: String, keep: String, paid: int) -> void:
	var v: VBoxContainer = Kit.vbox(10)
	var top: CenterContainer = CenterContainer.new()
	var md: Panel = StoryView.medal("victoire", 92.0)
	(md.get_meta("tex") as TextureRect).texture = StoryView.face("victoire", "joie")
	top.add_child(md)
	v.add_child(top)
	for row: Array in [["CHAPITRE TERMINÉ", "Brass"], [title, "Title"]]:
		var l: Label = Kit.label(String(row[0]), String(row[1]), String(row[1]) == "Title")
		if String(row[1]) == "Title":
			l.add_theme_font_override("font", Kit.display_font())
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	v.add_child(Kit.rule())
	v.add_child(Kit.kv("Prime", "+" + Catalog.money(paid), Kit.GREEN, true))
	v.add_child(Kit.kv("Trophée", keep, Kit.INK, true))
	var more: bool = story().waiting()
	v.add_child(Kit.button("Chapitre suivant" if more else "Continuer à bâtir", "Primary", func() -> void:
		hud.close_modal()
		if more:
			story_go()))
	if more:
		v.add_child(Kit.button("Plus tard", "Ghost", hud.close_modal))
	hud.show_modal(v)


## Mène au bon endroit pour une mission de l'histoire.
func mission_go(m: Dictionary) -> void:
	hud.close_modal()
	bm.set_active(false)
	match String(m["go"]):
		"city":
			var ti: int = game.city.tier + 1
			if ti < City.TIERS.size() and String(m["id"]).begins_with("tier"):
				_rank_go(ti)
			else:
				hud.close_sheet()
				PagesCity.show_city(hud, game)
		"map":
			hud.close_sheet()
			hud.open_map()
		var page:
			hud._stack.clear()
			hud.open_page(page, -1, {})


# =============================================================================================
# Conseiller « Que faire maintenant ? »
# =============================================================================================

## 1 à 3 actions concrètes selon la partie, chacune avec un bouton qui y mène.
func advice() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var g: Dictionary = game.guide_goal()
	if in_tutorial():
		out.append({"text": String(g["text"]), "why": String(g["hint"]), "label": go_label(), "do": go})
	elif story() != null and story().phase != Story.END:
		var nm: Dictionary = story().next_mission()
		out.append({"text": "Victoire vous attend" if story().waiting() else String(nm["text"]), "why": "La suite de l'histoire est prête." if story().waiting() else story().goal_text(game), "label": go_label(), "do": go})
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
	_hide_bubble()
	var v: VBoxContainer = Kit.vbox(10)
	var top: HBoxContainer = Kit.hbox(14)
	top.add_child(StoryView.medal("victoire", 78.0))
	var tv: VBoxContainer = Kit.vbox(0)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tv)
	tv.add_child(Kit.label("LE CONSEIL DE VICTOIRE", "Brass"))
	var t: Label = Kit.label("Que faire maintenant ?", "Title", true)
	t.add_theme_font_override("font", Kit.display_font())
	tv.add_child(t)
	v.add_child(top)
	if in_tutorial():
		var tr: Trail = Trail.new()
		tr.done = game.guide
		tr.total = Game.GUIDE_STEPS
		tr.custom_minimum_size = Vector2(0, 30)
		v.add_child(tr)
	var items: Array[Dictionary] = advice()
	if items.is_empty():
		v.add_child(Kit.label("Tout tourne. Laissez filer le temps, guettez les bonnes affaires au Marché.", "Body", true))
	for i: int in items.size():
		var it: Dictionary = items[i]
		var card: PanelContainer = Kit.card("Card")
		if i == 0:
			var cs: StyleBoxFlat = Kit.flat(Kit.BRASS_LIGHT, 16, Kit.BRASS, 1, 12.0)
			card.add_theme_stylebox_override("panel", cs)
		var cv: VBoxContainer = Kit.vbox(4)
		card.add_child(cv)
		cv.add_child(Kit.label(String(it["text"]), "H2", true))
		cv.add_child(Kit.label(String(it["why"]), "Small", true))
		if i == 0 and in_tutorial() and game.guide_progress() != "":
			cv.add_child(Kit.label(game.guide_progress(), "Caption", true))
		var b: Button = Kit.button(String(it["label"]) + "  ›", "Primary" if i == 0 else "Seg", it["do"] as Callable)
		b.custom_minimum_size = Vector2(0, 46)
		b.set_meta("advice", i)
		cv.add_child(b)
		v.add_child(card)
	v.add_child(Kit.button("Fermer", "Ghost", hud.close_modal))
	hud.show_modal(v)


## Sentier des neuf étapes : un losange de laiton par étape faite, un drapeau au bout.
class Trail extends Control:
	var done: int = 0
	var total: int = 9

	func _draw() -> void:
		var w: float = size.x - 24.0
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in total:
			pts.append(Vector2(12.0 + w * float(i) / float(total - 1), 17.0 + 5.0 * sin(float(i) * 1.25)))
		draw_polyline(pts, Kit.LINE, 2.0, true)
		if done > 0:
			draw_polyline(pts.slice(0, mini(done + 1, total)), Kit.BRASS, 3.0, true)
		for i2: int in total:
			var now: bool = i2 == done
			var r: float = 8.0 if now else 5.5
			var p: Vector2 = pts[i2]
			var q: PackedVector2Array = PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
			draw_colored_polygon(q, Kit.BRASS if i2 < done else (Kit.INK if now else Kit.PAPER))
			q.append(q[0])
			draw_polyline(q, Kit.BRASS_DARK if i2 <= done else Kit.LINE, 1.5, true)


## Médaille d'étape : elle se pose, brille, puis s'envole vers la caisse.
class StepMedal extends Control:
	signal ended
	var _t: float = 0.0
	var _num: int = 1
	var _total: int = 9
	var _gain: String = ""

	func setup(n: int, total: int, gain: String) -> void:
		_num = n
		_total = total
		_gain = gain
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += minf(delta, 0.05)
		if _t > 2.5:
			ended.emit()
			set_process(false)
			return
		queue_redraw()

	func _draw() -> void:
		var inn: float = clampf(_t / 0.35, 0.0, 1.0)
		var pop: float = 1.0 + 0.6 * pow(1.0 - inn, 2.0) - 0.08 * sin(clampf((_t - 0.35) / 0.25, 0.0, 1.0) * PI)
		var out: float = clampf((_t - 2.05) / 0.45, 0.0, 1.0)
		var a: float = inn * (1.0 - out)
		var c: Vector2 = Vector2(size.x * 0.5, size.y * 0.40).lerp(Vector2(70.0, 70.0), out * out)
		var k: float = pop * (1.0 - 0.6 * out)
		draw_set_transform(c, 0.0, Vector2(k, k))
		for i: int in 14:
			var an: float = TAU * float(i) / 14.0 + _t * 0.35
			var dir: Vector2 = Vector2(cos(an), sin(an))
			var side: Vector2 = dir.orthogonal() * 9.0
			draw_colored_polygon(PackedVector2Array([dir * 48.0 - side * 0.3, dir * (88.0 + 10.0 * sin(_t * 5.0 + float(i))), dir * 48.0 + side * 0.3]), Color(Kit.BRASS, 0.34 * a))
		draw_circle(Vector2(0, 4), 56.0, Color(0, 0, 0, 0.25 * a), true, -1.0, true)
		draw_circle(Vector2.ZERO, 55.0, Color(Kit.BRASS, a), true, -1.0, true)
		draw_circle(Vector2.ZERO, 48.0, Color(Kit.NIGHT, a), true, -1.0, true)
		draw_arc(Vector2.ZERO, 51.5, 0.0, TAU, 64, Color(Color("FFE2A6"), a), 1.5, true)
		var f: Font = Kit.display_font()
		var tx: String = str(_num)
		var tw: float = f.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
		draw_string(f, Vector2(-tw * 0.5, 9.0), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(Kit.BRASS_LIGHT, a))
		var sm: String = "sur %d" % _total
		var sf: Font = Kit.bold_font()
		var sw: float = sf.get_string_size(sm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(sf, Vector2(-sw * 0.5, 28.0), sm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Kit.BRASS, a))
		# Ruban : la prime.
		var gw: float = sf.get_string_size(_gain, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 44.0
		var r: Rect2 = Rect2(-gw * 0.5, 44.0, gw, 34.0)
		for s: float in [-1.0, 1.0]:
			var x: float = gw * 0.5 * s
			draw_colored_polygon(PackedVector2Array([Vector2(x - 12.0 * s, 52.0), Vector2(x + 20.0 * s, 52.0), Vector2(x + 11.0 * s, 69.0), Vector2(x + 20.0 * s, 86.0), Vector2(x - 12.0 * s, 86.0)]), Color(Color("8E2A20"), a))
		draw_rect(r, Color(Color("C23B2C"), a))
		draw_string(sf, Vector2(-gw * 0.5 + 22.0, 67.0), _gain, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, a))
		draw_set_transform(Vector2.ZERO)
