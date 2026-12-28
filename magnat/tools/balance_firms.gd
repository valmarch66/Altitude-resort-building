extends SceneTree
## Rentabilité de chaque entreprise selon la taille du village : godot --headless --path . --script res://tools/balance_firms.gd

func _initialize() -> void:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	for t: Array in [[41, 20, 0, 34.0], [150, 120, 1, 45.0], [350, 350, 1, 55.0], [800, 900, 3, 70.0]]:
		g.city.pop = t[0]
		g.city.tourists = t[1]
		g.city.tier = t[2]
		g.attract = t[3]
		g.firms.list.clear()
		print("\n%d habitants, %d touristes" % [t[0], t[1]])
		for syn: bool in [false, true]:
			if syn:
				for it0: Dictionary in Firms.ITEMS:
					g.firms.list.append(g.firms.sample(g, String(it0["id"])))
			var line: String = "  toutes  " if syn else "  seule   "
			for it: Dictionary in Firms.ITEMS:
				var out: Array[String] = []
				for lv: int in [1, 2, 3]:
					var f: Dictionary = g.firms.sample(g, String(it["id"]))
					f["level"] = lv
					f["paid"] = int(float(int(it["cost"])) * [0.0, 1.0, 1.6, 2.35][lv])
					out.append("%d" % int(100.0 * float(g.firms.year_net(g, f)) / float(int(f["paid"]))))
				var w: int = g.firms.worth(g, g.firms.sample(g, String(it["id"])))
				line += "%s %s%% v%d | " % [String(it["short"]).left(5), "/".join(out), int(100.0 * float(w) / float(int(it["cost"])))]
			print(line)
	quit()
