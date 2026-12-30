extends SceneTree
## Mesure ce que gagne un débutant qui suit le conseil de prix maximum (avec ou sans visite), en enchère automatique.


func _initialize() -> void:
	City.relief = Terrain.height
	for lv: int in 3:
		for seen: bool in [false, true]:
			for k: float in ([1.0] if seen else [0.95]):
				var wins: int = 0
				var over: int = 0
				var sum: float = 0.0
				for sd: int in 60:
					var g: Game = Game.new()
					g.new_hameau(300 + sd)
					g.rivals.level = lv
					g.cash = 5000000
					Auctions.open(g, Auctions._choose(g))
					if seen:
						Auctions.visit(g)
					var v: int = g.value_of(Auctions.lot(g))
					Auctions.set_max(g, int(float(Auctions.worth_guess(g)) * k))
					Auctions.enter(g)
					while Auctions.can_auto(g):
						Auctions.act(g, "bid")
					if Auctions.stage(g) == "vente":
						Auctions.act(g, "leave")
					if Auctions.won(g):
						wins += 1
						sum += float(int(g.auction["bid"])) / float(v)
						if int(g.auction["bid"]) > v:
							over += 1
				print("niveau %d, visite %s, conseil à %.2f : %d/60 gagnées, prix/valeur %.2f, trop payé %d" % [lv, "oui" if seen else "non", k, wins, sum / maxf(1.0, float(wins)), over])
	quit()
