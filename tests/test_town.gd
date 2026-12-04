extends RefCounted
## Étape 5, ville : réseau routier (accès depuis la vallée, rond-point, rues), quartiers, parkings à
## places définies, trafic (arrivées le matin, file quand c'est plein, départs le soir), rendus.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func test_road_network() -> void:
	var v: Village = Village.new(_h())
	var net: RoadNetwork = v.roads
	var s: float = _h().world_size()
	runner.check(net.entry_point.y >= s - 2.0, "la route arrive du bord avant de la carte (z = %.0f)" % net.entry_point.y)
	var z: Rect2 = v.buildable_rect()
	runner.check(z.has_point(net.ring_center), "rond-point dans le village")
	var kinds: Dictionary = {}
	for r: Dictionary in net.roads:
		kinds[str(r["kind"])] = true
	for k: String in [RoadNetwork.KIND_ACCESS, RoadNetwork.KIND_RING, RoadNetwork.KIND_MAIN, RoadNetwork.KIND_STREET, RoadNetwork.KIND_SQUARE]:
		runner.check(kinds.has(k), "route de type %s" % k)
	runner.check(net.lamps.size() >= 8, "lampadaires le long de l'accès et de la Grande Rue (%d)" % net.lamps.size())
	runner.check(not net.clear_rects().is_empty(), "couloir sans forêt le long des routes")
	# Itinéraires : de l'entrée à un point de la Grande Rue, et retour, par le rond-point.
	var top: Vector2 = Heightfield.VILLAGE_CENTER + Vector2(0.0, -80.0)
	var go: PackedVector2Array = net.route_from_entry(top)
	runner.check(go.size() >= 3 and go[0] == net.entry_point, "itinéraire depuis l'entrée")
	runner.check(go[go.size() - 1].distance_to(top) < 8.0, "jusqu'à la Grande Rue")
	var back: PackedVector2Array = net.route_to_exit(top)
	runner.check(back[back.size() - 1] == net.entry_point, "retour vers la vallée")
	var through_ring: bool = false
	for p: Vector2 in go:
		if absf(p.distance_to(net.ring_center) - net.ring_radius) < 0.5:
			through_ring = true
	runner.check(through_ring, "passe par le rond-point")
	# Les bâtiments ne se posent pas sur la chaussée.
	var on_road: Building = Building.create(BuildingCatalog.TICKETS, Heightfield.VILLAGE_CENTER)
	runner.check(not v.check_building(on_road) and on_road.errors[0].contains("route"), "refus sur la Grande Rue : %s" % str(on_road.errors))


func test_zones_and_starter_layout() -> void:
	var v: Village = Village.new(_h())
	runner.check(v.add_starter_layout() == 5, "village de départ complet")
	for b: Building in v.buildings:
		runner.check(v.zone_ok(b), "%s dans son quartier (%s)" % [b.type_id, VillageZones.zone_at(_h(), b.xz)])
		runner.check(v.roads.fronts_street(b.rect()), "%s en façade sur une rue" % b.type_id)
		runner.check(not v.roads.rect_hits_road(b.rect()), "%s hors de la chaussée" % b.type_id)
	for t: String in BuildingCatalog.ORDER:
		var zone: String = VillageZones.zone_for_type(t)
		if BuildingCatalog.site_of(t) == BuildingCatalog.SITE_SUMMIT:
			runner.check(zone == VillageZones.ANY, "%s : en montagne, hors quartier" % t)
		elif BuildingCatalog.category_of(t) == BuildingCatalog.CAT_DECOR:
			runner.check(zone == VillageZones.ANY, "%s : décor, partout" % t)
		else:
			runner.check(zone in VillageZones.ALL, "%s a un quartier" % t)
		runner.check(VillageZones.role_line(t).length() > 10, "%s : rôle en une ligne" % t)
	# Les quartiers sont dans la zone constructible et ne se chevauchent pas.
	for i: int in VillageZones.ALL.size():
		var r: Rect2 = VillageZones.rect_of(_h(), VillageZones.ALL[i])
		runner.check(v.buildable_rect().grow(1.0).encloses(r), "%s dans la zone constructible" % VillageZones.ALL[i])
		for j: int in range(i + 1, VillageZones.ALL.size()):
			runner.check(not r.intersects(VillageZones.rect_of(_h(), VillageZones.ALL[j]).grow(-0.5)), "quartiers distincts")
	# find_spot vise le bon quartier : un hôtel demandé au milieu des Activités atterrit pas loin, valide.
	var tgt: Vector2 = VillageZones.target_for(_h(), BuildingCatalog.HOTEL, Vector2.ZERO)
	var h: Building = v.find_spot(BuildingCatalog.HOTEL, tgt, 0)
	runner.check(h != null and v.zone_ok(h), "find_spot : hôtel dans le quartier Habitation")
	var adv: Array = VillageZones.advice(_h(), Building.create(BuildingCatalog.HOTEL, VillageZones.rect_of(_h(), VillageZones.ACTIVITIES).get_center()))
	runner.check(not bool(adv[0]) and str(adv[1]).contains("Habitation"), "conseil hors quartier : %s" % str(adv[1]))


func test_parking_stalls() -> void:
	for rot: int in [0, 90, 180, 270]:
		var b: Building = Building.create(BuildingCatalog.PARKING, Vector2(600.0, 600.0), rot)
		var r: Rect2 = b.rect()
		var seen: Dictionary = {}
		var inside: bool = true
		for i: int in ParkingLot.STALLS:
			var w: Vector3 = ParkingLot.stall_world(b, i)
			inside = inside and r.grow(-0.5).has_point(Vector2(w.x, w.y))
			seen["%d,%d" % [int(w.x * 4.0), int(w.y * 4.0)]] = true
		runner.check(inside, "rotation %d : places dans l'emprise" % rot)
		runner.check(seen.size() == ParkingLot.STALLS, "rotation %d : places distinctes" % rot)
		var gate: Vector2 = ParkingLot.gate_world(b)
		runner.check(absf(r.grow(0.1).get_center().distance_to(gate) - Vector2(ParkingLot.LANE_X, 12.0).length()) < 0.1, "entrée au bord")
		runner.check(b.facing().dot((gate - b.xz).normalized()) > 0.6, "entrée du côté de la façade")
	runner.check(ParkingLot.capacity(Building.create(BuildingCatalog.PARKING, Vector2.ZERO, 0, 2)) == 140, "capacité = places du catalogue")


## Journée de trafic simulée : visiteurs qui montent le matin, refusés quand c'est plein, départs le soir.
func test_traffic_day() -> void:
	var v: Village = Village.new(_h())
	v.add_starter_layout()
	var tr: TrafficSim = TrafficSim.new(v)
	var lot: Building = tr.lots()[0]
	var cap: int = tr.capacity()
	runner.check(cap == 60, "un parking de départ de 60 places")
	tr.update(470.0, 1, 0.0, 0.0)
	runner.check(tr.cars.is_empty(), "la nuit : aucune voiture")
	var m: float = 480.0
	var max_moving: int = 0
	var saw_turned: bool = false
	var max_queue: int = 0
	var visitors: float = 0.0
	var turned: float = 0.0
	while m < 1060.0:
		m += 0.5
		if m < 700.0:
			visitors = minf(visitors + 0.9, 400.0)
		if m > 640.0 and m < 700.0:
			turned += 0.6
		tr.update(m, 1, visitors, turned)
		max_moving = maxi(max_moving, tr.moving_count())
		max_queue = maxi(max_queue, tr.queue_length())
		for c: TrafficSim.Car in tr.cars:
			if c.state == TrafficSim.State.TURNED:
				saw_turned = true
		if absf(m - 720.0) < 0.25:
			runner.check(tr.occupied_total() <= cap and tr.occupied_total() >= cap - 1, "à midi le parking est plein (%d / %d)" % [tr.occupied_total(), cap])
			var parked: int = 0
			for c: TrafficSim.Car in tr.cars:
				if c.state == TrafficSim.State.PARKED:
					parked += 1
					runner.check(lot.rect().has_point(c.pos), "voiture garée dans le parking")
			runner.check(parked >= ParkingLot.STALLS - 1 and parked <= ParkingLot.STALLS, "places dessinées remplies (%d)" % parked)
	runner.check(max_moving > 0 and max_moving <= TrafficSim.MAX_MOVING, "voitures en mouvement (max %d)" % max_moving)
	runner.check(saw_turned and max_queue >= 1, "parking plein : voitures refusées en file (file max %d)" % max_queue)
	runner.check(tr.cars.is_empty() and tr.occupied_total() == 0, "le soir, tout le monde est reparti")
	# Recalage (chargement, avance rapide) : voitures garées directement, sans animation.
	var tr2: TrafficSim = TrafficSim.new(v)
	tr2.update(660.0, 2, 100.0, 0.0)
	runner.check(tr2.moving_count() == 0 and tr2.cars.size() > 0, "recalage : voitures déjà garées (%d)" % tr2.cars.size())


func test_town_views() -> void:
	var v: Village = Village.new(_h())
	v.add_starter_layout()
	var pv: PlayerVillageView = PlayerVillageView.new()
	pv.setup(_h(), v)
	runner.check(pv.roads_view != null and pv.roads_view.triangle_count > 500, "routes dessinées (%d triangles)" % pv.roads_view.triangle_count)
	runner.check(pv.roads_view.triangle_count < 30000, "budget de triangles des routes")
	runner.check(pv.zones_view != null and not pv.zones_view.visible, "quartiers cachés hors construction")
	pv.show_zones(true, VillageZones.HOUSING)
	runner.check(pv.zones_view.visible, "quartiers visibles en mode Village")
	var ghost: BuildingView = pv.show_preview(Building.create(BuildingCatalog.HOTEL, Vector2(1500, 2650)), true, false)
	runner.check(ghost != null, "fantôme orange hors quartier")
	runner.check(TrafficView.car_mesh().get_faces().size() / 3 < 200, "voiture low-poly")
	pv.free()
