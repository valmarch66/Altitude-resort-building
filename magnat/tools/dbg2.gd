extends SceneTree
func _initialize() -> void:
	var n: int = 0
	var lo: float = 9.0
	var hi: float = -9.0
	for i: int in 1000:
		var v: float = Terrain.noise(float(i) * 13.7, float(i) * 7.1, 140.0, 21)
		lo = minf(lo, v)
		hi = maxf(hi, v)
	print("noise range ", lo, " ", hi)
	print("h -400: ", Terrain.height(0, -400), " n ", Terrain.normal(0, -400))
	quit()
