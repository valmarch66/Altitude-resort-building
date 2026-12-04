extends RefCounted
## Étape 5, lot A : anti-tresse du tracé des pistes, départ unique, jonctions, chaîne mise en avant.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d) + Vector2(side, 0.0)


func _line(a: Vector2, b: Vector2, n: int = 6) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in n:
		pts.append(a.lerp(b, float(i) / float(n - 1)))
	return pts


## Une piste parallèle collée à une piste existante est refusée ; une traversée franche est acceptée ;
## deux traversées sont refusées.
func test_router_rules() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var a: Piste = Piste.create(_h(), _line(_up(600, 0.0), _up(150, 0.0)))
	runner.check(area.add_piste(a) > 0, "piste de référence posée : %s" % str(a.errors))
	var twin: Piste = Piste.create(_h(), _line(_up(600, 18.0), _up(150, 18.0)))
	area.check_new_piste(twin)
	runner.check(not twin.is_valid() and ", ".join(twin.errors).contains("longe"), "piste collée refusée : %s" % str(twin.errors))
	var far: Piste = Piste.create(_h(), _line(_up(600, 140.0), _up(150, 140.0)))
	area.check_new_piste(far)
	runner.check(far.is_valid(), "piste écartée acceptée : %s" % str(far.errors))
	# Traversée franche : diagonale qui coupe la piste de référence.
	var r: PisteRouter = PisteRouter.new(area)
	var cross: Piste = Piste.create(_h(), _line(_up(520, -170.0), _up(300, 170.0)))
	var an: Dictionary = r.analyze(cross.path)
	runner.check(String(an["error"]) == "" and int(an["crossings"]) == 1, "une traversée franche acceptée : %s" % str(an))
	runner.check(area.add_piste(Piste.create(_h(), _line(_up(600, 300.0), _up(150, 300.0)))) > 0, "deuxième piste posée")
	var r2: PisteRouter = PisteRouter.new(area)
	var two: Piste = Piste.create(_h(), _line(_up(560, -150.0), _up(260, 420.0)))
	var an2: Dictionary = r2.analyze(two.path)
	runner.check(String(an2["error"]).contains("croise"), "deux traversées refusées : %s" % str(an2["error"]))


## Étape 8 : plus de départ réservé ; la même piste posée deux fois reste refusée par l'anti-tresse.
func test_one_piste_per_start() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var l: Lift = Lift.create(_h(), Lift.Kind.TBAR, _up(20, -150.0), _up(380, -150.0))
	runner.check(area.add_lift(l) > 0, "téléski posé")
	var s: Vector2 = area.start_points(l)[1]
	var f: Vector2 = area.finish_points(l)[0]
	var r: Dictionary = area.route_piste(s, f, Piste.Difficulty.GREEN)
	runner.check(r.has("points"), "verte tracée : %s" % str(r.get("error", "")))
	if not r.has("points"):
		return
	runner.check(area.add_piste(Piste.create(_h(), r["points"] as PackedVector2Array)) > 0, "verte construite")
	var again: Piste = Piste.create(_h(), r["points"] as PackedVector2Array)
	area.check_new_piste(again)
	runner.check(not again.is_valid() and ", ".join(again.errors).contains("longe"), "même piste en double refusée (anti-tresse) : %s" % str(again.errors))


## Tracés automatiques successifs depuis plusieurs gares hautes (cas du joueur : 10+ pistes) : aucun ne
## longe une autre piste, aucun ne se recoupe, chacun croise au plus une piste ; une jonction finit bien
## sur l'arrivée de la piste rejointe.
func test_auto_routes_do_not_braid() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var top_d: float = Heightfield.difficulty_band(Piste.Difficulty.RED, Heightfield.Lane.CENTER).y - 130.0
	var lifts: Array[Lift] = [
		Lift.create(_h(), Lift.Kind.CHAIR, _up(20, 60.0), _up(top_d, 60.0)),
		Lift.create(_h(), Lift.Kind.CHAIR, _up(20, -260.0), _up(700, -260.0)),
		Lift.create(_h(), Lift.Kind.TBAR, _up(20, -150.0), _up(380, -150.0)),
	]
	for l: Lift in lifts:
		runner.check(area.add_lift(l) > 0, "remontée posée : %s" % str(l.errors))
	var built: int = 0
	var joins: int = 0
	var t0: int = Time.get_ticks_msec()
	var colors: Array[int] = [Piste.Difficulty.GREEN, Piste.Difficulty.BLUE, Piste.Difficulty.RED, Piste.Difficulty.BLACK]
	for l: Lift in area.lifts:
		var sp: PackedVector2Array = area.start_points(l)
		for i: int in sp.size():
			var why: String = ""
			for c: int in [colors[i % 4], colors[(i + 1) % 4], colors[(i + 2) % 4], colors[(i + 3) % 4]]:
				var r: Dictionary = area.route_piste(sp[i], area.finish_points(l)[i % 2], c)
				if not r.has("points"):
					why = String(r["error"])
					continue
				why = ""
				var p: Piste = Piste.create(_h(), r["points"] as PackedVector2Array)
				area.check_new_piste(p)
				runner.check(p.is_valid(), "tracé auto conforme aux règles : %s" % str(p.errors))
				if p.is_valid() and area.add_piste(p) > 0:
					built += 1
					if p.join_id != 0:
						joins += 1
						var j: Piste = area.get_piste(p.join_id)
						runner.check(p.finish().distance_to(j.finish()) < 3.0 and p.shared_from > 0, "jonction : finit avec la piste rejointe")
				break
			if why != "":
				print("    %s départ %d : %s" % [l.name, i + 1, why])
	print("    %d pistes tracées (%d jonctions) en %d ms" % [built, joins, Time.get_ticks_msec() - t0])
	runner.check(built >= 7, "au moins 7 pistes tracées sans tresse (%d)" % built)
	# Vérification croisée : chaque piste, comparée à toutes les autres, respecte la règle.
	var bad: int = 0
	for p: Piste in area.pistes:
		var a: Dictionary = PisteRouter.new(area, p.id).analyze(p.path)
		if String(a["error"]) != "" and not String(a["error"]).contains("croise"):
			bad += 1
			print("    ", p.name, " : ", a["error"])
	runner.check(bad == 0, "aucune piste n'en longe une autre (%d)" % bad)


func test_chain_of() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var l: Lift = Lift.create(_h(), Lift.Kind.TBAR, _up(20, -150.0), _up(380, -150.0))
	area.add_lift(l)
	var r: Dictionary = area.route_piste(area.start_points(l)[0], area.finish_points(l)[0], Piste.Difficulty.GREEN)
	if not r.has("points"):
		runner.check(false, "verte tracée : %s" % str(r.get("error", "")))
		return
	var pid: int = area.add_piste(Piste.create(_h(), r["points"] as PackedVector2Array))
	var ch: Dictionary = area.chain_of("lift", l.id)
	runner.check((ch["lifts"] as Array).has(l.id) and (ch["pistes"] as Array).has(pid), "chaîne de la remontée : sa piste")
	var cp: Dictionary = area.chain_of("piste", pid)
	runner.check((cp["lifts"] as Array).has(l.id), "chaîne de la piste : sa remontée")
	runner.check((area.chain_of("lift", 999)["lifts"] as Array).is_empty(), "id inconnu : chaîne vide")


## Lisibilité : étiquettes « TS n » (avec altitude si fournie), lignes de remontée, mise en avant.
func test_overlay_labels_and_focus() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20, 60.0), _up(700, 60.0))
	area.add_lift(l)
	var ov: SkiOverlay = SkiOverlay.new()
	ov.setup(area, _h())
	ov.altitude_of = func(p: Vector3) -> int: return 1450 + int(p.y)
	ov.rebuild()
	runner.check(SkiOverlay.short_name(l) == "TS 1", "nom court : %s" % SkiOverlay.short_name(l))
	runner.check(ov.top_label(l).begins_with("TS 1 · ") and ov.top_label(l).ends_with(" m"), "gare du haut avec altitude : %s" % ov.top_label(l))
	runner.check(ov.get_node("LiftLines").get("mesh") != null, "ligne de remontée construite")
	runner.check(ov.label_count() == 2, "deux étiquettes (gare du bas, gare du haut)")
	ov.set_focus(area.chain_of("lift", l.id))
	ov.rebuild()
	runner.check(not ov.focus().is_empty(), "chaîne mise en avant")
	ov.free()
