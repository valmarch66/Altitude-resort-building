extends RefCounted
## Étape 11, lot R (immersion) : caméra embarquée (remontées éligibles, repère de LiftView), piétons
## (fréquentation selon l'heure, itinéraires du village), feu d'artifice (soirs d'événement).
## Le rendu ne modifie jamais la simulation.

var runner: Object


func test_ride_kinds() -> void:
	runner.check(RideView.can_ride(Lift.Kind.CHAIR) and RideView.can_ride(Lift.Kind.GONDOLA) and RideView.can_ride(Lift.Kind.CABLE_CAR),
			"télésiège, télécabine et téléphérique : « Monter » proposé")
	runner.check(not RideView.can_ride(Lift.Kind.TBAR) and not RideView.can_ride(Lift.Kind.CARPET), "téléski et tapis : pas de montée embarquée")


func test_ride_frame_follows_up_line() -> void:
	var hf: Heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	var l: Lift = Lift.create(hf, Lift.Kind.CHAIR, hf.fall_line(20.0) + Vector2(40.0, 0.0), hf.fall_line(600.0) + Vector2(40.0, 0.0))
	runner.check(l.is_valid(), "télésiège de test valide : %s" % str(l.errors))
	var lv: LiftView = LiftView.new()
	lv.heightfield = hf
	lv.build(l)
	var span: Vector2 = lv.ride_span()
	runner.check(span.y - span.x > 400.0, "ligne montante de la longueur du câble (%.0f m)" % (span.y - span.x))
	var f0: Transform3D = lv.ride_frame(span.x + 10.0)
	var f1: Transform3D = lv.ride_frame(span.y - 10.0)
	runner.check(f1.origin.distance_to(l.top) < f0.origin.distance_to(l.top), "on monte vers la gare amont")
	runner.check((-f0.basis.z).dot((l.top - l.bottom) * Vector3(1, 0, 1)) > 0.0, "l'avant de l'agrès regarde vers l'amont")
	lv.free()


func test_crowd_follows_time() -> void:
	var morning: float = PedestrianView.crowd_factor(8.8 * 60.0, false)
	var late_morning: float = PedestrianView.crowd_factor(10.5 * 60.0, false)
	var apres: float = PedestrianView.crowd_factor(16.5 * 60.0, false)
	var night: float = PedestrianView.crowd_factor(2.0 * 60.0, true)
	runner.check(morning > late_morning and apres > late_morning, "départ du matin et après-ski : plus de monde")
	runner.check(night < 0.1, "pleine nuit : presque personne")


func test_village_routes() -> void:
	var hf: Heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	var net: RoadNetwork = RoadNetwork.new(hf)
	var main_pts: PackedVector2Array = PackedVector2Array()
	var square: Vector2 = Vector2.INF
	for r: Dictionary in net.roads:
		if str(r["kind"]) == RoadNetwork.KIND_MAIN:
			main_pts = r["points"]
		elif str(r["kind"]) == RoadNetwork.KIND_SQUARE:
			var sp: PackedVector2Array = r["points"]
			square = (sp[0] + sp[sp.size() - 1]) * 0.5
	runner.check(main_pts.size() >= 2 and square != Vector2.INF, "Grande Rue et place du Front de neige")
	var from: Vector2 = main_pts[main_pts.size() - 1] + Vector2(12.0, 0.0)
	var route: PackedVector2Array = net.route_between(from, square)
	runner.check(route.size() >= 2, "itinéraire piéton trouvé (%d points)" % route.size())
	if route.size() >= 2:
		runner.check(route[route.size() - 1].distance_to(square) < 30.0, "il arrive à la place")


func test_fireworks_evenings() -> void:
	runner.check(FireworksView.show_time(17.0 * 60.0, false, true, false), "jour d'événement, fin d'après-midi : feu d'artifice")
	runner.check(not FireworksView.show_time(11.0 * 60.0, false, true, false), "pas en pleine journée")
	runner.check(not FireworksView.show_time(17.0 * 60.0, false, false, false), "pas sans événement")
	runner.check(FireworksView.show_time(19.0 * 60.0, true, false, true), "soir de l'événement (bilan) : feu d'artifice")
	runner.check(not FireworksView.show_time(3.0 * 60.0, true, false, true), "pas au cœur de la nuit")
