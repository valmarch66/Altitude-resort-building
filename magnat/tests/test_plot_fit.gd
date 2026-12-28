extends RefCounted
## La rue et le bâti ne se mélangent jamais : emprises, voitures garées et voies de circulation.

var runner: SceneTree


func _town() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	return g


func test_buildings_stay_behind_sidewalks() -> void:
	var g: Game = _town()
	var c: City = g.city
	var net: Traffic = Traffic.from_city(c)
	var worst: float = 1.0
	var n: int = 0
	for kind: Array in [["chalet", 2, 12.0, 12.0], ["chalet_luxe", 3, 15.0, 15.0], ["ferme", 2, 14.0, 14.0], ["immeuble", 1, 15.0, 11.0], ["immeuble", 3, 18.0, 12.0], ["immeuble", 4, 18.0, 12.0],
			["residence", 4, 21.0, 14.0], ["hotel", 4, 21.0, 15.0], ["garages", 1, 20.0, 7.0], ["parking", 1, 20.0, 16.0]]:
		for p: int in City.parcel_count():
			if not c.road_access(p):
				continue
			var b: Building = Building.new()
			b.id = 900 + p
			b.kind = String(kind[0])
			b.floors = int(kind[1])
			b.w = float(kind[2])
			b.d = float(kind[3])
			b.x = City.center(p).x
			b.z = City.center(p).y
			b.rot = c.facing(p)
			b.style_seed = p
			var f: PlotFit.Fit = PlotFit.of(c, b)
			n += 1
			worst = minf(worst, minf(f.scale.x, f.scale.z))
			runner.call("check", f.plot.grow(0.02).encloses(f.foot), "%s parcelle %d déborde de son terrain" % [b.kind, p])
			var rot: float = deg_to_rad(f.rot)
			# Trottoirs : aucun coin du bâtiment ne passe dessus.
			for q: Vector2 in [f.foot.position, f.foot.end, Vector2(f.foot.position.x, f.foot.end.y), Vector2(f.foot.end.x, f.foot.position.y)]:
				var w: Vector2 = f.at + q.rotated(-rot)
				runner.call("check", not c.on_road(w, CityRoads.STREET_SIDE), "%s parcelle %d sur le trottoir" % [b.kind, p])
			if VillageLife.has_yard(b):
				var cars: Array[Transform3D] = []
				VillageLife.yard(MeshKit.new(), b, 0.0, f, cars)
				for car: Transform3D in cars:
					var l: Vector2 = (Vector2(car.origin.x, car.origin.z) - f.at).rotated(rot)
					var r: Rect2 = Rect2(l - Vector2(1.15, 2.7), Vector2(2.3, 5.4))
					runner.call("check", not r.intersects(f.foot), "voiture garée dans le mur, %s parcelle %d" % [b.kind, p])
					runner.call("check", f.plot.grow(0.05).encloses(r), "voiture garée hors du terrain, %s parcelle %d" % [b.kind, p])
	print("    emprises vérifiées : %d, échelle minimale %.2f" % [n, worst])
	# Circulation : chaque voie passe à plus d'une demi-largeur de bus de tout terrain bâti.
	var rects: Array[Rect2] = []
	for p2: int in City.parcel_count():
		if c.road_access(p2):
			rects.append(PlotFit.free_rect(c, [p2]))
	var near: float = 99.0
	for leg: Traffic.Leg in net.legs:
		var s: float = 0.0
		while s < leg.length:
			var at: Vector2 = Traffic.sample(leg, s)[0]
			for r2: Rect2 in rects:
				near = minf(near, at.distance_to(at.clamp(r2.position, r2.end)))
			s += 1.0
	print("    voie la plus proche d'un terrain : %.2f m" % near)
	runner.call("check", near > 1.7, "une voie passe à %.2f m d'un terrain bâti" % near)
