extends SceneTree
## Équilibrage des territoires : 3 ans de joueur attentif dans chacun, avec 1 M€, en vendant sur plan ou en louant.
## godot --headless --path . --script res://tools/balance_region.gd

func _initialize() -> void:
	City.relief = Terrain.height
	var tool: Object = (load("res://tools/balance.gd") as GDScript).new()
	for p: int in Region.PLACES.size():
		var line: String = ""
		for sale: bool in [true, false]:
			var ends: Array[String] = []
			for sd: int in [11, 12]:
				var g: Game = Game.new()
				g.new_village(p, sd, 1000000)
				for d: int in 360 * 3:
					if d % 10 == 0:
						tool.call("_promo_turn", g, sale)
					g.step_day()
				ends.append("%s (%s, %d hab.)" % [Catalog.money(g.net_worth()), g.city.tier_name(), g.city.pop])
			line += "  %s : %s" % ["vendre" if sale else "louer", ", ".join(PackedStringArray(ends))]
		var h: Game = Game.new()
		h.new_village(p, 11, 1000000)
		h.city.tier = 1
		var sec: String = ""
		for s: Dictionary in Sectors.LIST:
			for o: Variant in (s["options"] as Array):
				var od: Dictionary = o as Dictionary
				sec += " %s %.1f%%" % [String(od["id"]), 100.0 * float(Sectors.year(h, od)) / float(Sectors.land_cost(h, String(s["id"])) + Sectors.work_cost(h, od))]
		print("%s%s\n    secteurs, rendement par an :%s" % [Region.pname(p), line, sec])
	(tool as SceneTree).free()
	quit()
