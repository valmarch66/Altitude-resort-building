extends RefCounted
## Étape 5, lot A : zones spéciales (Snowpark, Stade de slalom géant) : règles, économie, sauvegarde, outil.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d) + Vector2(side, 0.0)


## Piste de la couleur voulue tracée automatiquement depuis un télésiège central.
func _area_with(color: int) -> Dictionary:
	var area: SkiArea = SkiArea.new(_h())
	var top_d: float = Heightfield.difficulty_band(Piste.Difficulty.RED, Heightfield.Lane.CENTER).y - 130.0
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, (_up(20, -150.0) if color == 0 else _up(20, 60.0)),
			(_up(400, -150.0) if color == 0 else _up(top_d, 60.0)))
	area.add_lift(l)
	for s: Vector2 in area.start_points(l):
		for f: Vector2 in area.finish_points(l):
			var r: Dictionary = area.route_piste(s, f, color)
			if r.has("points"):
				var p: Piste = Piste.create(_h(), r["points"] as PackedVector2Array)
				if area.add_piste(p) > 0:
					return {"area": area, "piste": p}
	return {"area": area, "piste": null}


func test_zone_rules_and_economy() -> void:
	var g: Dictionary = _area_with(Piste.Difficulty.GREEN)
	var area: SkiArea = g["area"]
	var p: Piste = g["piste"]
	runner.check(p != null, "verte tracée")
	if p == null:
		return
	var mid: Vector2 = Vector2(p.path[p.path.size() / 2].x, p.path[p.path.size() / 2].z)
	var stadium: SpecialZone = SpecialZone.create(SpecialZone.Kind.GS_STADIUM, p, mid)
	runner.check(not stadium.is_valid() and stadium.errors[0].contains("rouge"), "stade refusé sur une verte : %s" % str(stadium.errors))
	var park: SpecialZone = SpecialZone.create(SpecialZone.Kind.SNOWPARK, p, mid)
	var upkeep0: int = int(Economy.daily_costs(area, 0)["pistes"])
	runner.check(area.add_zone(park) > 0, "snowpark posé sur la verte : %s" % str(park.errors))
	runner.check(park.to_i - park.from_i == 16 and park.from_i >= 2 and park.to_i < p.path.size() - 2, "160 m dans la piste")
	var twin: SpecialZone = SpecialZone.create(SpecialZone.Kind.SNOWPARK, p, mid)
	runner.check(area.add_zone(twin) == 0, "pas deux zones au même endroit")
	runner.check(area.zone_demand() > 0.0, "le snowpark attire des visiteurs")
	runner.check(int(Economy.daily_costs(area, 0)["pistes"]) == upkeep0 + 150, "entretien du snowpark compté")
	var hook: Array[Dictionary] = area.special_zones()
	runner.check(hook.size() == 1 and String(hook[0]["name"]) == "Snowpark" and int(hook[0]["piste_id"]) == p.id, "crochet special_zones() lisible")
	# Sauvegarde : aller-retour, puis ancienne sauvegarde sans clé « zones ».
	var d: Dictionary = JSON.parse_string(JSON.stringify(area.to_dict()))
	var b: SkiArea = SkiArea.new(_h())
	b.load_dict(d)
	runner.check(b.zones.size() == 1 and b.zones[0].kind == SpecialZone.Kind.SNOWPARK, "zone rechargée")
	d.erase("zones")
	var old: SkiArea = SkiArea.new(_h())
	old.load_dict(d)
	runner.check(old.zones.is_empty() and old.pistes.size() == 1 and old.lifts.size() == 1, "ancienne sauvegarde sans zones : rien de perdu")
	runner.check(area.remove(p.id) and area.zones.is_empty(), "la zone disparaît avec sa piste")


func test_stadium_on_red() -> void:
	var r: Dictionary = _area_with(Piste.Difficulty.RED)
	var p: Piste = r["piste"]
	runner.check(p != null, "rouge tracée")
	if p == null:
		return
	var z: SpecialZone = SpecialZone.create(SpecialZone.Kind.GS_STADIUM, p, Vector2(p.path[10].x, p.path[10].z))
	runner.check((r["area"] as SkiArea).add_zone(z) > 0, "stade posé sur la rouge : %s" % str(z.errors))
	var zv: ZoneView = ZoneView.new()
	zv.build(_h(), p, z)
	runner.check((zv.get_child(0) as MeshInstance3D).mesh != null, "portes et arches construites")
	zv.free()


## Outil Pistes : choix « Park » (valeur 4) puis toucher la piste, Construire.
func test_controller_zone_tool() -> void:
	var g: Dictionary = _area_with(Piste.Difficulty.GREEN)
	var p: Piste = g["piste"]
	if p == null:
		runner.check(false, "verte tracée")
		return
	var world: Node3D = Node3D.new()
	(runner as SceneTree).root.add_child(world)
	var bc: BuildController = BuildController.new()
	world.add_child(bc)
	bc.setup(_h(), g["area"] as SkiArea, null, world)
	bc.money = 50000
	bc.select_tool("pistes")
	bc.set_piste_color(BuildController.ZONE_CHOICE + SpecialZone.Kind.SNOWPARK)
	runner.check(String(bc.status()["title"]).begins_with("Snowpark"), "consigne du snowpark : %s" % bc.status()["title"])
	bc.tap_ground(Vector2(p.path[p.path.size() / 2].x, p.path[p.path.size() / 2].z))
	runner.check(bc.can_build(), "snowpark constructible : %s" % bc.status()["error"])
	var id: int = bc.confirm()
	runner.check(id > 0 and bc.money == 50000 - 18000 and bc.view_for(id) is ZoneView, "snowpark construit, payé, affiché")
	# Mise en avant d'une chaîne au toucher sans outil.
	bc.select_tool("")
	bc.tap_ground(Vector2(p.path[3].x, p.path[3].z))
	runner.check(not bc.focus_chain.is_empty() and (bc.focus_chain["pistes"] as Array).has(p.id), "toucher une piste met sa chaîne en avant")
	bc.tap_ground(Vector2(p.path[3].x, p.path[3].z))
	runner.check(bc.focus_chain.is_empty(), "retoucher la rend normale")
	world.queue_free()
