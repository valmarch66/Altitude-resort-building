extends RefCounted
## Étape 3 : village construit par le joueur — catalogue, règles de pose (pente, chevauchement, zone,
## obstacles), amélioration et coûts, totaux, sauvegarde, village de départ, vues (BuildingView,
## PlayerVillageView) sans erreur et dans le budget de triangles.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


## Milieu d'un îlot libre (quartier Habitation, entre la Rue du Front et l'Avenue des Chalets) : le
## centre exact du village est sur la Grande Rue depuis le réseau routier.
func _center() -> Vector2:
	return _h().village_rect().get_center() + Vector2(-144.0, -20.0)


func test_catalog_is_complete() -> void:
	runner.check(BuildingCatalog.ORDER.size() >= 6, "au moins 6 types")
	for t: String in BuildingCatalog.ORDER:
		var sp: Dictionary = BuildingCatalog.spec(t)
		runner.check(str(sp.get("name", "")) != "", "%s : nom" % t)
		var sz: Vector2 = BuildingCatalog.size_of(t)
		runner.check(fmod(sz.x, BuildingCatalog.GRID) == 0.0 and fmod(sz.y, BuildingCatalog.GRID) == 0.0, "%s : emprise sur la grille de 6 m" % t)
		# 3 niveaux, 5 pour les bâtiments clés (étape 6) ; coûts, entretiens, effets et textes alignés.
		var nl: int = (sp["cost"] as Array).size()
		var key: bool = t in [BuildingCatalog.TICKETS, BuildingCatalog.RENTAL, BuildingCatalog.RESTAURANT, BuildingCatalog.HOTEL, BuildingCatalog.CHALET]
		runner.check(nl == (5 if key else 3) and (sp["upkeep"] as Array).size() == nl and (sp["effects"] as Array).size() == nl
				and (sp["levels"] as Array).size() == nl, "%s : %d niveaux" % [t, 5 if key else 3])
		runner.check(BuildingCatalog.explain(t).length() > 20, "%s : explication" % t)
		runner.check(BuildingGlyphs.index_of(BuildingCatalog.glyph_of(t)) >= 0, "%s : pictogramme connu" % t)
		runner.check(BuildingGlyphs.triangles(BuildingCatalog.glyph_of(t)).size() >= 3, "%s : pictogramme triangulable" % t)
		# Chaque niveau apporte plus que le précédent (effet visible et chiffré).
		var e1: Dictionary = BuildingCatalog.effects(t, 1)
		var e3: Dictionary = BuildingCatalog.effects(t, 3)
		var better: bool = false
		for k: String in BuildingCatalog.EFFECT_KEYS:
			runner.check(int(e3[k]) >= int(e1[k]), "%s : %s ne baisse pas avec le niveau" % [t, k])
			if int(e3[k]) > int(e1[k]):
				better = true
		runner.check(better, "%s : le niveau 3 améliore au moins un effet" % t)
	for id: String in ["tickets", "rental", "restaurant", "hotel", "parking", "school"]:
		runner.check(BuildingCatalog.has_type(id), "type présent : " + id)


func test_snap_to_grid() -> void:
	var v: Village = Village.new(_h())
	for t: String in BuildingCatalog.ORDER:
		for rot: int in [0, 90, 180, 270]:
			var b: Building = Building.create(t, Vector2(951.3, 1702.9), rot)
			var r: Rect2 = b.rect()
			runner.check(is_zero_approx(fmod(r.position.x, 6.0)) and is_zero_approx(fmod(r.position.y, 6.0)), "%s %d° : coin sur la grille" % [t, rot])
			runner.check(b.xz.distance_to(Vector2(951.3, 1702.9)) <= 6.0, "aimantation proche du point touché")
			runner.check(v.snap(Vector2(951.3, 1702.9), t, rot) == b.xz, "Village.snap = Building.create")
	var long: Building = Building.create(BuildingCatalog.HOTEL, Vector2.ZERO, 90)
	runner.check(long.size() == Vector2(12.0, 24.0), "rotation de 90° : emprise tournée")
	runner.check(Building.normalize_rotation(-90) == 270 and Building.normalize_rotation(450) == 90, "rotation normalisée")
	runner.check(v.snap(Vector2(10.0, 14.0)) == Vector2(12.0, 12.0), "snap sans type : nœud de grille")


func test_valid_overlap_and_zone() -> void:
	var v: Village = Village.new(_h())
	var c: Vector2 = _center()
	var a: Building = Building.create(BuildingCatalog.TICKETS, c)
	runner.check(v.add_building(a) > 0, "billetterie au centre acceptée : %s" % str(a.errors))
	var over: Building = Building.create(BuildingCatalog.HOTEL, c + Vector2(6.0, 0.0))
	runner.check(v.add_building(over) == 0, "chevauchement refusé")
	runner.check(over.errors.size() > 0 and over.errors[0].contains("déjà prise"), "message clair : %s" % str(over.errors))
	var side: Building = Building.create(BuildingCatalog.RENTAL, a.xz + Vector2(12.0, 0.0))
	runner.check(v.add_building(side) > 0, "bâtiment mitoyen accepté : %s" % str(side.errors))
	var far: Building = Building.create(BuildingCatalog.PARKING, Vector2(300.0, 300.0))
	runner.check(not v.check_building(far), "hors zone refusé")
	runner.check(far.errors[0].contains("zone"), "message hors zone : %s" % str(far.errors))
	var edge: Rect2 = v.buildable_rect()
	runner.check(edge.encloses(_h().village_rect()), "la zone constructible englobe village_rect")
	var bad: Building = Building.create("casino", c + Vector2(60.0, 60.0))
	runner.check(not v.check_building(bad), "type inconnu refusé")
	runner.check(v.building_at(a.xz + Vector2(2.0, 2.0)) == a, "building_at trouve le bâtiment touché")
	runner.check(v.building_at(a.xz + Vector2(7.0, 0.0)) == null or v.building_at(a.xz + Vector2(7.0, 0.0)) == side, "building_at hors emprise")
	runner.check(v.building_at(c + Vector2(100.0, 100.0)) == null, "building_at sur une case vide")


func test_slope_refused() -> void:
	# Relief modifié : une rampe raide au milieu du village.
	var hf: Heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	var c: Vector2 = hf.village_rect().get_center()
	for z: int in hf.size:
		for x: int in hf.size:
			var wx: float = x * hf.cell
			var wz: float = z * hf.cell
			if absf(wx - c.x) < 40.0 and absf(wz - c.y) < 40.0:
				hf.heights[hf.idx(x, z)] += (wx - (c.x - 40.0)) * 0.5
	var v: Village = Village.new(hf)
	var b: Building = Building.create(BuildingCatalog.HOTEL, c)
	runner.check(not v.check_building(b), "pente refusée")
	runner.check(b.errors.size() > 0 and b.errors[0].contains("pentu"), "message de pente : %s" % str(b.errors))
	var ok: Building = Building.create(BuildingCatalog.HOTEL, c + Vector2(-60.0, 66.0))
	runner.check(v.check_building(ok), "terrain plat à côté accepté : %s" % str(ok.errors))


func test_blockers() -> void:
	var v: Village = Village.new(_h())
	var c: Vector2 = _center()
	var piste: PackedVector2Array = PackedVector2Array([c + Vector2(-100.0, -3.0), c + Vector2(100.0, -3.0)])
	var station: PackedVector2Array = PackedVector2Array([c + Vector2(0.0, 60.0)])
	v.set_blockers(func() -> Array:
		return [{"points": piste, "width": 30.0, "label": "la piste Verte 1"},
				{"points": station, "width": 20.0, "label": "la gare du Téléski 1"}])
	var on_piste: Building = Building.create(BuildingCatalog.TICKETS, c + Vector2(30.0, 12.0))
	runner.check(not v.check_building(on_piste), "trop près de la piste (bord à 9 m de l'axe, demi-largeur 15 m)")
	runner.check(on_piste.errors[0].contains("Verte 1"), "message nomme l'obstacle : %s" % str(on_piste.errors))
	var clear: Building = Building.create(BuildingCatalog.TICKETS, c + Vector2(30.0, 30.0))
	runner.check(v.check_building(clear), "assez loin de la piste : %s" % str(clear.errors))
	var on_station: Building = Building.create(BuildingCatalog.TICKETS, c + Vector2(6.0, 60.0))
	runner.check(not v.check_building(on_station), "gare ponctuelle bloquante")
	runner.check(on_station.errors[0].contains("gare"), "message gare : %s" % str(on_station.errors))
	# Segment qui traverse l'emprise sans extrémité dedans.
	var r: Rect2 = Rect2(0, 0, 12, 12)
	runner.check(Village.rect_hits_polyline(r, PackedVector2Array([Vector2(-20, 6), Vector2(40, 6)]), 0.0), "traversée détectée")
	runner.check(not Village.rect_hits_polyline(r, PackedVector2Array([Vector2(-20, 20), Vector2(40, 20)]), 4.0), "segment à 8 m, demi-largeur 4 m : libre")
	runner.check(Village.rect_hits_polyline(r, PackedVector2Array([Vector2(-20, 20), Vector2(40, 20)]), 9.0), "segment à 8 m, demi-largeur 9 m : bloqué")


func test_upgrade_cost_and_totals() -> void:
	var v: Village = Village.new(_h())
	var b: Building = Building.create(BuildingCatalog.HOTEL, _center())
	var id: int = v.add_building(b)
	var upgraded: Array[int] = []
	v.building_upgraded.connect(func(x: Building) -> void: upgraded.append(x.level))
	var costs: Array = BuildingCatalog.spec(BuildingCatalog.HOTEL)["cost"]
	runner.check(BuildingCatalog.build_cost(BuildingCatalog.HOTEL) == int(costs[0]), "coût de construction")
	runner.check(v.upgrade_cost(id) == int(costs[1]), "coût du niveau 2 annoncé")
	var t1: Dictionary = v.totals()
	runner.check(v.upgrade(id) == int(costs[1]), "amélioration niveau 2 : coût renvoyé")
	runner.check(v.upgrade(id) == int(costs[2]), "amélioration niveau 3 : coût renvoyé")
	# Niveaux 4 et 5 (étape 6) : l'Hôtel monte jusqu'au niveau 5.
	runner.check(BuildingCatalog.max_level(BuildingCatalog.HOTEL) == 5, "hôtel : 5 niveaux")
	runner.check(v.upgrade(id) == int(costs[3]), "amélioration niveau 4 : coût renvoyé")
	runner.check(v.upgrade(id) == int(costs[4]), "amélioration niveau 5 : coût renvoyé")
	runner.check(v.upgrade(id) == -1 and v.last_error.contains("maximum"), "niveau maximum : refus clair")
	runner.check(v.upgrade(999) == -1, "id inconnu refusé")
	runner.check(upgraded == [2, 3, 4, 5], "signal building_upgraded émis à chaque niveau")
	var t3: Dictionary = v.totals()
	runner.check(int(t3["beds"]) > int(t1["beds"]), "plus de lits au niveau 5")
	runner.check(int(t3["upkeep_per_day"]) == BuildingCatalog.upkeep(BuildingCatalog.HOTEL, 5), "entretien du niveau 5")
	var inv: int = 0
	for c: Variant in costs:
		inv += int(c)
	runner.check(b.invested() == inv, "somme investie")


func test_totals_keys_and_sums() -> void:
	var v: Village = Village.new(_h())
	var c: Vector2 = _center()
	v.add_building(Building.create(BuildingCatalog.TICKETS, c + Vector2(-60.0, 0.0)))
	v.add_building(Building.create(BuildingCatalog.PARKING, c + Vector2(0.0, 30.0)))
	v.add_building(Building.create(BuildingCatalog.RESTAURANT, c + Vector2(60.0, 0.0), 0, 2))
	v.add_building(Building.create(BuildingCatalog.SCHOOL, c + Vector2(-60.0, 40.0)))
	v.add_building(Building.create(BuildingCatalog.RENTAL, c + Vector2(60.0, 40.0)))
	v.add_building(Building.create(BuildingCatalog.HOTEL, c + Vector2(0.0, -30.0)))
	runner.check(v.buildings.size() == 6, "6 bâtiments posés")
	var t: Dictionary = v.totals()
	for k: String in ["beds", "parking", "ticket_capacity", "food_capacity", "rental_capacity", "school_capacity", "attractiveness", "upkeep_per_day"]:
		runner.check(t.has(k), "clé de totals : " + k)
		runner.check(int(t[k]) > 0, "total non nul : " + k)
	runner.check(int(t["food_capacity"]) == int(BuildingCatalog.effects(BuildingCatalog.RESTAURANT, 2)["food_capacity"]), "restaurant compté à son niveau")
	var upkeep: int = 0
	for b: Building in v.buildings:
		upkeep += b.upkeep()
	runner.check(int(t["upkeep_per_day"]) == upkeep, "entretien cumulé")
	runner.check(Village.new(_h()).totals()["beds"] == 0, "village vide : totaux à zéro")


func test_remove_and_last_ticket_office() -> void:
	var v: Village = Village.new(_h())
	var c: Vector2 = _center()
	var t1: int = v.add_building(Building.create(BuildingCatalog.TICKETS, c))
	var h: int = v.add_building(Building.create(BuildingCatalog.HOTEL, c + Vector2(0.0, 30.0)))
	var removed: Array[int] = []
	v.building_removed.connect(func(id: int) -> void: removed.append(id))
	runner.check(v.remove(h), "démolition")
	runner.check(not v.remove(t1) and v.last_error.contains("billetterie"), "dernière billetterie protégée")
	var t2: int = v.add_building(Building.create(BuildingCatalog.TICKETS, c + Vector2(30.0, 0.0)))
	runner.check(v.remove(t1), "une billetterie de reste : démolition permise")
	runner.check(removed == [h, t1], "signal building_removed")
	runner.check(v.get_building(t2) != null and v.buildings.size() == 1, "état final cohérent")


func test_save_and_reload() -> void:
	var v: Village = Village.new(_h())
	v.add_starter_layout()
	var c: Vector2 = _center()
	var sid: int = v.add_building(Building.create(BuildingCatalog.SCHOOL, c + Vector2(-90.0, -40.0), 90, 2))
	runner.check(sid > 0, "école posée (tournée)")
	var d: Dictionary = JSON.parse_string(JSON.stringify(v.to_dict()))
	var w: Village = Village.new(_h())
	var added: Array[int] = []
	w.building_added.connect(func(b: Building) -> void: added.append(b.id))
	w.load_dict(d)
	runner.check(w.buildings.size() == v.buildings.size(), "même nombre de bâtiments")
	runner.check(added.size() == v.buildings.size(), "un signal building_added par bâtiment rechargé")
	for b: Building in v.buildings:
		var o: Building = w.get_building(b.id)
		runner.check(o != null and o.type_id == b.type_id and o.level == b.level and o.xz == b.xz and o.rotation == b.rotation, "bâtiment %d identique" % b.id)
	var nid: int = w.add_building(Building.create(BuildingCatalog.RENTAL, c + Vector2(90.0, 30.0)))
	runner.check(nid > sid, "pas de collision d'id après rechargement (%d > %d)" % [nid, sid])
	# Sauvegarde trafiquée : next_id trop petit et id en double.
	var bad: Dictionary = {"next_id": 1, "buildings": [
		{"id": 5, "type": "hotel", "level": 2, "x": c.x, "z": c.y, "rot": 0},
		{"id": 5, "type": "parking", "level": 1, "x": c.x + 60.0, "z": c.y, "rot": 0},
		{"id": 7, "type": "inconnu", "level": 1, "x": 0.0, "z": 0.0, "rot": 0}]}
	var u: Village = Village.new(_h())
	u.load_dict(bad)
	runner.check(u.buildings.size() == 2, "type inconnu ignoré")
	runner.check(u.buildings[0].id != u.buildings[1].id, "ids en double corrigés")
	var fresh: int = u.add_building(Building.create(BuildingCatalog.RENTAL, c + Vector2(0.0, 40.0)))
	runner.check(fresh > 6, "id suivant au-delà des ids chargés (%d)" % fresh)
	# Recharger par-dessus un village existant le vide d'abord.
	var gone: Array[int] = []
	w.building_removed.connect(func(id: int) -> void: gone.append(id))
	w.load_dict({"buildings": []})
	runner.check(w.buildings.is_empty() and gone.size() == v.buildings.size() + 1, "load_dict remplace le contenu")


func test_starter_layout() -> void:
	var list: Array[Building] = Village.starter_layout(_h())
	runner.check(list.size() == 5, "5 bâtiments de départ")
	var counts: Dictionary = {}
	for b: Building in list:
		counts[b.type_id] = int(counts.get(b.type_id, 0)) + 1
	runner.check(counts.get(BuildingCatalog.TICKETS, 0) == 1 and counts.get(BuildingCatalog.PARKING, 0) == 1 and counts.get(BuildingCatalog.HOTEL, 0) == 1 and counts.get(BuildingCatalog.CHALET, 0) == 2, "1 billetterie, 1 parking, 1 hôtel, 2 chalets")
	var v: Village = Village.new(_h())
	runner.check(v.add_starter_layout() == 5, "tous valides sur le relief")
	var t: Dictionary = v.totals()
	runner.check(int(t["ticket_capacity"]) > 0 and int(t["beds"]) > 0 and int(t["parking"]) > 0, "le jeu démarre avec forfaits, lits et parking")
	var again: Array[Building] = Village.starter_layout(_h())
	for i: int in list.size():
		runner.check(again[i].xz == list[i].xz, "village de départ reproductible")


func test_building_views_budget() -> void:
	var v: Village = Village.new(_h())
	var c: Vector2 = _center()
	for t: String in BuildingCatalog.ORDER:
		for lv: int in [1, 2, 3]:
			var b: Building = Building.create(t, c, 0, lv)
			b.id = 100 + lv
			var view: BuildingView = BuildingView.new()
			view.build(_h(), b)
			runner.check(view.building_id == b.id and view.level == lv, "%s niv %d : identifiants repris" % [t, lv])
			var tris: int = view.triangle_count()
			if t == BuildingCatalog.SNOWMOBILE:
				# Base motoneige : le hangar est dessiné par SnowmobileView (render/life), pas par BuildingView.
				tris += (SnowmobileView.base_mesh(lv).get_faces().size() / 3)
			runner.check(tris > 100 and tris < 3000, "%s niv %d : %d triangles (< 3 000, bible)" % [t, lv, tris])
			var mi: MeshInstance3D = view.get_node("Body")
			view.set_preview(false)
			runner.check(mi.material_override != null and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "aperçu fantôme sans ombre")
			view.set_preview(true)
			view.commit()
			runner.check(mi.material_override == null and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "vue définitive")
			runner.check(view.is_animating(), "animation de construction lancée")
			view.finish_animation()
			runner.check(not view.is_animating() and mi.scale == Vector3.ONE, "animation terminée proprement")
			runner.check(view.pin_position.y > view.position.y + 3.0, "repère au-dessus du bâtiment")
			view.free()
	# Amélioration : plus de triangles (étage, terrasse…), animation, lueur des fenêtres.
	var hb: Building = Building.create(BuildingCatalog.HOTEL, c)
	var hv: BuildingView = BuildingView.new()
	hv.build(_h(), hb)
	hv.commit()
	hv.finish_animation()
	var before: int = hv.triangle_count()
	hv.set_level(3)
	runner.check(hv.triangle_count() > before and hv.is_animating(), "set_level(3) : bâtiment enrichi et animé")
	hv.set_window_glow(1.0)
	hv.set_window_glow(0.0)
	hv.free()
	runner.check(v.buildings.is_empty(), "les vues ne modifient pas la simulation")


func test_player_village_view_follows_signals() -> void:
	var v: Village = Village.new(_h())
	v.add_starter_layout()
	var pv: PlayerVillageView = PlayerVillageView.new()
	pv.setup(_h(), v)
	runner.check(pv.view_count() == 5, "une vue par bâtiment existant")
	var pins: MultiMeshInstance3D = pv.get_node("Pins")
	runner.check(pins.multimesh.instance_count == 5, "un repère lointain par bâtiment")
	var id: int = v.add_building(Building.create(BuildingCatalog.RESTAURANT, _center() + Vector2(-60.0, -30.0)))
	runner.check(id > 0 and pv.view_count() == 6 and pv.view_for(id) != null, "ajout suivi")
	runner.check(pv.view_for(id).is_animating(), "nouveau bâtiment : animation de construction")
	v.upgrade(id)
	runner.check(pv.view_for(id).level == 2, "amélioration suivie")
	runner.check(v.remove(id) and pv.view_for(id) == null and pv.view_count() == 5, "démolition suivie")
	runner.check(pins.multimesh.instance_count == 5, "repères mis à jour")
	var ghost: BuildingView = pv.show_preview(Building.create(BuildingCatalog.HOTEL, _center()), false)
	runner.check(ghost != null and (ghost.get_node("Body") as MeshInstance3D).material_override != null, "aperçu fantôme")
	pv.clear_preview()
	pv.set_window_glow(0.8)
	runner.check(pv.triangle_count() > 0 and pv.triangle_count() < 5 * 3000, "budget du village de départ (%d triangles)" % pv.triangle_count())
	pv.free()


func test_decor_village_leaves_zone_free() -> void:
	var v: Village = Village.new(_h())
	var dv: VillageView = VillageView.new()
	dv.reserved_rect = v.buildable_rect()
	var n: int = dv.build(_h(), _h().village_rect(), 97)
	runner.check(n == 0 and dv.chalets.is_empty(), "plus de chalets fixes dans la zone du joueur")
	for child: Node in dv.get_children():
		if child is MultiMeshInstance3D:
			var mm: MultiMesh = (child as MultiMeshInstance3D).multimesh
			for i: int in mm.instance_count:
				var o: Vector3 = mm.get_instance_transform(i).origin
				runner.check(not v.buildable_rect().has_point(Vector2(o.x, o.z)), "sapin hors de la zone constructible")
	dv.free()
	var legacy: VillageView = VillageView.new()
	runner.check(legacy.build(_h(), _h().village_rect(), 97) >= 6, "sans zone réservée : hameau d'origine inchangé")
	legacy.free()


# --- Tourisme : hébergement distinct, loisirs, décor ---------------------------------------------

func test_tourism_catalog() -> void:
	for id: String in ["hotel", "chalet", "skating", "spa", "shops", "sledge", "plaza", "decor_trees", "decor_lamps", "decor_arch"]:
		runner.check(BuildingCatalog.has_type(id) and BuildingCatalog.ORDER.has(id), "type touristique présent : " + id)
	# Chaque catégorie du sélecteur a des cartes ; chaque type est dans une catégorie connue.
	var seen: int = 0
	for c: Array in BuildingCatalog.CATEGORIES:
		var list: Array[String] = BuildingCatalog.types_in(str(c[0]))
		runner.check(not list.is_empty(), "catégorie %s non vide" % c[1])
		seen += list.size()
	runner.check(seen == BuildingCatalog.ORDER.size(), "chaque type dans une catégorie")
	runner.check(BuildingCatalog.types_in(BuildingCatalog.CAT_LEISURE).size() >= 4, "au moins 4 loisirs")
	runner.check(BuildingCatalog.types_in(BuildingCatalog.CAT_DECOR).size() >= 2, "une catégorie Décor")
	# Hôtel = grand et cher, beaucoup de lits ; Chalet = petit, pas cher, peu de lits.
	var h: Dictionary = BuildingCatalog.effects(BuildingCatalog.HOTEL, 1)
	var ch: Dictionary = BuildingCatalog.effects(BuildingCatalog.CHALET, 1)
	runner.check(int(h["beds"]) >= 4 * int(ch["beds"]), "l'hôtel a bien plus de lits que le chalet")
	runner.check(int(h["night_price"]) > int(ch["night_price"]), "nuit plus chère à l'hôtel")
	runner.check(BuildingCatalog.build_cost(BuildingCatalog.CHALET) * 3 < BuildingCatalog.build_cost(BuildingCatalog.HOTEL), "le chalet est bon marché")
	runner.check(BuildingCatalog.size_of(BuildingCatalog.CHALET) == Vector2(12.0, 12.0), "chalet sur une parcelle de 12 m (hameau)")
	runner.check(BuildingCatalog.size_of(BuildingCatalog.HOTEL) == Vector2(24.0, 12.0), "hôtel : même emprise que l'ancien Chalet-hôtel")
	for t: String in BuildingCatalog.types_in(BuildingCatalog.CAT_LEISURE):
		var e3: Dictionary = BuildingCatalog.effects(t, 3)
		runner.check(int(e3["attractiveness"]) >= 10 and int(e3["leisure_capacity"]) > 0 and int(e3["revenue_per_visitor"]) > 0, "%s : attire et rapporte" % t)
		runner.check(BuildingCatalog.card_text(t).length() <= 50, "%s : phrase de carte courte" % t)
	for t: String in BuildingCatalog.types_in(BuildingCatalog.CAT_DECOR):
		runner.check(BuildingCatalog.build_cost(t) <= 1000 and int(BuildingCatalog.effects(t, 1)["attractiveness"]) > 0, "%s : décor bon marché qui attire" % t)
		runner.check(not BuildingCatalog.has_pin(t), "%s : pas de repère lointain" % t)
	runner.check(BuildingCatalog.with_article(BuildingCatalog.SKATING) == "la Patinoire" and BuildingCatalog.with_article(BuildingCatalog.HOTEL) == "l'Hôtel", "articles")
	runner.check(BuildingCatalog.lock_feature(BuildingCatalog.SCHOOL) == "building_school" and BuildingCatalog.lock_feature(BuildingCatalog.SPA) == "building_level_2", "verrous de progression")


func test_tourism_placement_and_totals() -> void:
	var v: Village = Village.new(_h())
	var c: Vector2 = _center()
	# Hameau : trois chalets mitoyens.
	var n: int = 0
	for i: int in 3:
		var b: Building = v.find_spot(BuildingCatalog.CHALET, c + Vector2(-60.0 + 12.0 * i, 40.0), 0)
		if b != null and v.add_building(b) > 0:
			n += 1
	runner.check(n == 3, "trois chalets posés en grappe")
	var placed: Dictionary = {}
	for t: String in [BuildingCatalog.SKATING, BuildingCatalog.SPA, BuildingCatalog.SHOPS, BuildingCatalog.SLEDGE, BuildingCatalog.PLAZA, BuildingCatalog.DECOR_TREES]:
		var b2: Building = v.find_spot(t, c + Vector2(40.0, -20.0), 0)
		runner.check(b2 != null and v.add_building(b2) > 0, "%s posé" % t)
		placed[t] = b2
	var t0: Dictionary = v.totals()
	for k: String in ["leisure_capacity", "leisure_revenue", "lodging_revenue", "leisure_satisfaction"]:
		runner.check(t0.has(k), "totals() : clé " + k)
	runner.check(int(t0["beds"]) == 3 * 10, "lits des chalets")
	runner.check(int(t0["lodging_revenue"]) == 3 * 10 * 30, "recette pleine des nuits = lits × prix")
	var cap: int = 0
	var rev: int = 0
	for t: String in placed:
		var e: Dictionary = BuildingCatalog.effects(t, 1)
		cap += int(e["leisure_capacity"])
		rev += int(e["leisure_capacity"]) * int(e["revenue_per_visitor"])
	runner.check(int(t0["leisure_capacity"]) == cap and int(t0["leisure_revenue"]) == rev, "capacité et recette des loisirs cumulées")
	var attr0: int = int(t0["attractiveness"])
	var sk: Building = placed[BuildingCatalog.SKATING]
	var cost: int = v.upgrade(sk.id)
	runner.check(cost == BuildingCatalog.upgrade_cost(BuildingCatalog.SKATING, 1), "coût d'amélioration de la patinoire")
	runner.check(int(v.totals()["attractiveness"]) > attr0, "améliorer un loisir augmente l'attractivité")


func test_tourism_save_and_legacy_hotel() -> void:
	var v: Village = Village.new(_h())
	var c: Vector2 = _center()
	for t: String in [BuildingCatalog.HOTEL, BuildingCatalog.CHALET, BuildingCatalog.SPA, BuildingCatalog.PLAZA, BuildingCatalog.DECOR_ARCH]:
		var b: Building = v.find_spot(t, c + Vector2(0.0, 30.0), 0)
		v.add_building(b)
		v.upgrade(b.id)
	var data: Dictionary = JSON.parse_string(JSON.stringify(v.to_dict()))
	var w: Village = Village.new(_h())
	w.load_dict(data)
	runner.check(w.buildings.size() == 5, "rechargement : tous les types touristiques")
	for b: Building in v.buildings:
		var o: Building = w.get_building(b.id)
		runner.check(o != null and o.type_id == b.type_id and o.level == 2 and o.xz == b.xz, "%s rechargé à l'identique" % b.type_id)
	runner.check(JSON.stringify(w.totals()) == JSON.stringify(v.totals()), "mêmes totaux après rechargement")
	# Ancienne sauvegarde (avant le tourisme) : « hotel » = Chalet-hôtel 24 × 12 → devient l'Hôtel.
	var legacy: Dictionary = {"next_id": 3, "buildings": [
		{"id": 1, "type": "tickets", "level": 1, "x": c.x, "z": c.y - 30.0, "rot": 0},
		{"id": 2, "type": "hotel", "level": 2, "x": c.x + 30.0, "z": c.y - 18.0, "rot": 0},
	]}
	var old: Village = Village.new(_h())
	old.load_dict(legacy)
	var hb: Building = old.get_building(2)
	runner.check(hb != null and hb.type_id == BuildingCatalog.HOTEL and hb.level == 2, "ancien « hotel » chargé comme Hôtel, niveau gardé")
	runner.check(hb.display_name() == "Hôtel" and hb.size() == Vector2(24.0, 12.0), "même emprise qu'avant")
	runner.check(int(old.totals()["beds"]) == 150, "lits de l'Hôtel niveau 2")
	runner.check(old.add_building(Building.create(BuildingCatalog.CHALET, c + Vector2(-60.0, 40.0))) == 3, "les nouveaux ids suivent l'ancienne sauvegarde")


func test_tourism_fx_views() -> void:
	var c: Vector2 = _center()
	for t: String in [BuildingCatalog.SKATING, BuildingCatalog.SLEDGE, BuildingCatalog.SPA]:
		var b: Building = Building.create(t, c, 0, 3)
		b.id = 7
		var view: BuildingView = BuildingView.new()
		view.build(_h(), b)
		runner.check(view.fx() == null, "%s : pas d'animation sur l'aperçu" % t)
		view.commit()
		view.finish_animation()
		var fx: BuildingFx = view.fx()
		runner.check(fx != null, "%s : animations créées" % t)
		if t == BuildingCatalog.SPA:
			runner.check(fx.steam_count() >= 1, "spa : vapeur")
		else:
			runner.check(fx.mover_count() >= 4, "%s : personnages animés (%d)" % [t, fx.mover_count()])
		view.set_level(1)
		runner.check(view.fx() != null, "%s : animations reconstruites au changement de niveau" % t)
		view.free()


## Toucher dans la zone, au ras du bord (QA web : parking posé contre le bord bas refusé « hors de la
## zone ») : l'emprise est ramenée à l'intérieur ; hors de la zone, rien ne bouge.
func test_edge_tap_fits_inside_zone() -> void:
	var hf: Heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	var v: Village = Village.new(hf)
	var br: Rect2 = v.buildable_rect()
	var tap: Vector2 = Vector2(br.position.x + 2.0, br.end.y - 2.0)
	var p: Vector2 = v.fit_inside("parking", tap, 0)
	runner.check(br.encloses(Building.create("parking", p, 0).rect()), "emprise entière dans la zone (%s → %s)" % [tap, p])
	runner.check(p.distance_to(tap) < 40.0, "décalage court (%.0f m)" % p.distance_to(tap))
	var out: Vector2 = br.end + Vector2(50.0, 50.0)
	runner.check(v.fit_inside("parking", out, 0) == out, "hors zone : inchangé")
