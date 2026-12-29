class_name SkiMode
extends RefCounted
## Outil « Domaine » du mode Construire (Hameau) : construire une remontée (toucher la gare aval puis la gare
## amont) ou tracer une piste depuis la gare amont d'une remontée en choisissant sa couleur (tracé automatique
## selon la pente). Ne fait qu'appeler SkiDomain (sim/ski.gd) ; l'aperçu est dessiné par SkiView.

const MODES: Array[Array] = [["plan", "Niveaux"], ["teleski", "2 places"], ["telesiege", "4 places"], ["telecabine", "Cabine"], ["piste", "Piste"]]
const COLOR_UI: Array[Color] = [Color("2E9A4E"), Color("2C6FD6"), Color("D0302C"), Color("1B1C20")]

var bm: BuildMode
var mode: String = "plan"      ## « plan » : le niveau suivant de la station ; sinon tracé libre
var color: int = 1
var a: Vector2 = Vector2.ZERO
var b: Vector2 = Vector2.ZERO
var has_a: bool = false
var has_b: bool = false
var lift_sel: int = -1
var pts: PackedVector2Array = PackedVector2Array()
var err: String = ""


func _init(owner_mode: BuildMode) -> void:
	bm = owner_mode


func _dom() -> SkiDomain:
	return bm.game.city.domain


func hint() -> String:
	if mode == "plan":
		var d0: SkiDomain = _dom()
		if d0.level >= SkiPlan.MAX_LEVEL:
			return "Votre station a atteint le niveau 10."
		if d0.level_left > 0:
			return "Travaux du niveau %d : ouverture dans %s." % [d0.level + 1, Catalog.days(d0.level_left)]
		return "En orange, ce que le niveau %d ajoute à la montagne." % (d0.level + 1)
	if mode == "piste":
		return "Touchez la gare amont d'une remontée (en haut). La piste se trace seule selon la pente et la couleur."
	var d: Dictionary = SkiDomain.lift_def(mode)
	return "%s : %s Touchez la gare aval (en bas de la pente), puis la gare amont." % [String(d["name"]), String(d["blurb"])]


func clear() -> void:
	has_a = false
	has_b = false
	lift_sel = -1
	pts = PackedVector2Array()
	err = ""
	if bm.view != null and bm.view.ski != null:
		bm.view.ski.clear_preview()


func on_tap(g: Vector3) -> void:
	var p: Vector2 = Vector2(g.x, g.z)
	if mode == "plan":
		bm._say(hint())
		return
	if mode == "piste":
		lift_sel = _dom().lift_top_near(p, 70.0)
		if lift_sel < 0:
			bm._say("Touchez près de la gare amont d'une remontée (le haut du câble).", true)
			bm.view.ski.clear_preview()
		else:
			_trace()
		bm._rebuild_ctx()
		return
	if not has_a or has_b:
		a = p
		has_a = true
		has_b = false
		bm.view.ski.clear_preview()
		bm._say("Gare aval posée. Touchez maintenant la gare amont, plus haut dans la pente.")
	else:
		b = p
		# Gares touchées dans l'autre sens : on remet la gare aval en bas.
		if City.height(b.x, b.y) < City.height(a.x, a.y):
			var t: Vector2 = a
			a = b
			b = t
		has_b = true
		_check_lift()
	bm._rebuild_ctx()


func _check_lift() -> void:
	err = _dom().lift_error(bm.game, bm.game.city, mode, a, b)
	bm.view.ski.preview_lift(mode, a, b, err == "")
	var d: Dictionary = SkiDomain.lift_def(mode)
	var rise: int = int(City.height(b.x, b.y) - City.height(a.x, a.y))
	if err != "":
		bm._say(err, true)
	else:
		bm._say("%s de %d m, %d m de dénivelé · %s · ouverture en %s. Validez ou touchez un autre départ." % [String(d["name"]),
			int(a.distance_to(b)), rise, Catalog.money(int(d["cost"])), Catalog.days(int(d["days"]))])


func _trace() -> void:
	pts = _dom().piste_path(lift_sel, color)
	err = _dom().piste_error(bm.game, bm.game.city, lift_sel, color, pts)
	bm.view.ski.preview_piste(pts, color, SkiDomain.COLOR_WIDTH[color], err == "")
	if err != "":
		bm._say(err, true)
		return
	var sl: Vector2 = SkiDomain.slopes(pts)
	bm._say("Piste %s depuis le %s : %d m, pente moyenne %d %% (max %d %%) · %s · ouverte en %s." % [
		SkiDomain.COLOR_NAMES[color].to_lower(), String(_dom().lifts[lift_sel]["name"]), int(SkiDomain.path_length(pts)),
		roundi(sl.x * 100.0), roundi(sl.y * 100.0), Catalog.money(SkiDomain.piste_cost(pts, color)), Catalog.days(SkiDomain.PISTE_DAYS)])


func _validate() -> void:
	var e: String = ""
	var ok: String = ""
	if mode == "piste":
		e = _dom().build_piste(bm.game, bm.game.city, lift_sel, color)
		ok = "Piste lancée : les dameuses et le balisage arrivent, la forêt est ouverte."
	else:
		e = _dom().build_lift(bm.game, bm.game.city, mode, a, b)
		ok = "Chantier lancé : pylônes, gares et câble montent dans les semaines qui viennent. Tracez ensuite ses pistes."
	if e == "":
		clear()
	bm._after_action(e, ok)


## Bandeau de l'outil : type de remontée ou piste, couleur, bilan du domaine, Annuler / Construire.
func build_ctx(ctx: VBoxContainer) -> void:
	if mode == "plan":
		_plan_ctx(ctx)
		return
	var row: HBoxContainer = Kit.hbox(6)
	for m: Array in MODES:
		var key: String = String(m[0])
		var on: bool = key == mode
		var label: String = String(m[1])
		if key != "piste" and key != "plan":
			label += "\n" + Kit.short_money(int(SkiDomain.lift_def(key)["cost"]))
		var btn: Button = BuildMode._button(label, Kit.INK if on else Kit.PAPER, Kit.BRASS_LIGHT if on else Kit.INK,
			Kit.BRASS if on else Kit.LINE, 50.0)
		btn.add_theme_font_size_override("font_size", 13)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.set_meta("ski_mode", key)
		btn.pressed.connect(func() -> void:
			mode = key
			clear()
			bm._say(hint())
			bm._rebuild_ctx())
		row.add_child(btn)
	ctx.add_child(row)
	if mode == "piste":
		var cr: HBoxContainer = Kit.hbox(6)
		for c: int in 4:
			var on2: bool = c == color
			var cb: Button = BuildMode._button(SkiDomain.COLOR_NAMES[c], COLOR_UI[c] if on2 else Kit.PAPER, Color.WHITE if on2 else COLOR_UI[c],
				COLOR_UI[c], 44.0)
			cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cb.set_meta("ski_color", c)
			cb.pressed.connect(func() -> void:
				color = c
				if lift_sel >= 0:
					_trace()
				bm._rebuild_ctx())
			cr.add_child(cb)
		ctx.add_child(cr)
	var dom: SkiDomain = _dom()
	var info: Label = Kit.label("Domaine : %d remontée%s, %d piste%s · %d skieurs/jour sur vos remontées%s" % [dom.lifts.size(), "s" if dom.lifts.size() > 1 else "", dom.pistes.size(), "s" if dom.pistes.size() > 1 else "",
		int(dom.capacity(true)), ("" if dom.last.is_empty() else " · dernier mois %s" % Catalog.money(int(dom.last["net"])))], "Caption", true)
	ctx.add_child(info)
	if not (has_a or lift_sel >= 0):
		var manage: Button = BuildMode._button("Forfait, comptes et équipements", Kit.PAPER, Kit.INK, Kit.LINE, 44.0)
		manage.pressed.connect(func() -> void: bm.hud.guide._open_page("domain", -1))
		ctx.add_child(manage)
		if not dom.pistes.is_empty():
			var film: Button = BuildMode._button("Voir le film du domaine", Kit.PAPER, Kit.INK, Kit.LINE, 44.0)
			film.pressed.connect(func() -> void: bm.hud.film_asked.emit())
			ctx.add_child(film)
	var ready: bool = (mode == "piste" and lift_sel >= 0 and err == "") or (mode != "piste" and has_b and err == "")
	if has_a or lift_sel >= 0:
		var act: HBoxContainer = Kit.hbox(8)
		var cancel: Button = BuildMode._button("Annuler", Kit.PAPER, Kit.INK, Kit.LINE)
		cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cancel.pressed.connect(func() -> void:
			clear()
			bm._say(hint())
			bm._rebuild_ctx())
		act.add_child(cancel)
		var go: Button = BuildMode._button("Construire", Kit.INK if ready else Color(Kit.INK, 0.35), Kit.BRASS_LIGHT, Kit.BRASS)
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		go.disabled = not ready
		go.set_meta("ski_validate", true)
		go.pressed.connect(_validate)
		act.add_child(go)
		ctx.add_child(act)


## Niveau suivant de la station : ce qu'il ajoute, ce qu'il coûte, un seul bouton.
func _plan_ctx(ctx: VBoxContainer) -> void:
	var d: SkiDomain = _dom()
	var g: Game = bm.game
	if d.level < SkiPlan.MAX_LEVEL and d.level_left <= 0:
		var pv: Array[Array] = SkiPlan.preview(d)
		var ls: Array[Dictionary] = []
		ls.assign(pv[0])
		var ps: Array[Dictionary] = []
		ps.assign(pv[1])
		bm.view.ski.preview_plan(ls, ps)
	else:
		bm.view.ski.clear_preview()
	ctx.add_child(PagesResort.level_card(g, d, func() -> void:
		var e: String = SkiPlan.start(g, g.city, d)
		if e == "":
			bm.view.ski.clear_preview()
		bm._after_action(e, "Chantier lancé : les pylônes et les gares montent dans les semaines qui viennent.")))
	var row: HBoxContainer = Kit.hbox(8)
	var manage: Button = BuildMode._button("Commerces et offres", Kit.PAPER, Kit.INK, Kit.LINE, 44.0)
	manage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	manage.pressed.connect(func() -> void: bm.hud.guide._open_page("domain", -1))
	row.add_child(manage)
	var free: Button = BuildMode._button("Tracé libre", Kit.PAPER, Kit.INK, Kit.LINE, 44.0)
	free.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	free.set_meta("ski_mode", "libre")
	free.pressed.connect(func() -> void:
		mode = "telesiege"
		clear()
		bm._say(hint())
		bm._rebuild_ctx())
	row.add_child(free)
	ctx.add_child(row)


## Pictogramme de l'outil : sommet, câble et deux sièges.
static func draw_glyph(c: Control, o: Vector2, s: float, col: Color, w: float) -> void:
	var P: Callable = func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	c.draw_polyline(PackedVector2Array([P.call(0.02, 0.95), P.call(0.42, 0.35), P.call(0.58, 0.55), P.call(0.98, 0.95)]), col, w, true)
	c.draw_line(P.call(0.08, 0.5), P.call(0.92, 0.08), col, w * 0.8, true)
	for t: float in [0.3, 0.68]:
		var q: Vector2 = P.call(0.08 + 0.84 * t, 0.5 - 0.42 * t)
		c.draw_line(q, q + Vector2(0, s * 0.16), col, w * 0.7, true)
		c.draw_rect(Rect2(q + Vector2(-s * 0.07, s * 0.16), Vector2(s * 0.14, s * 0.08)), col)
