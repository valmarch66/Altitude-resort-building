class_name SimRng
extends RefCounted
## Générateur pseudo-aléatoire déterministe (xorshift32).
## N'utilise que des opérations entières : résultat identique sur toutes les plateformes.

const MASK32: int = 0xFFFFFFFF

var state: int


func _init(seed_value: int = 1) -> void:
	state = seed_value & MASK32
	if state == 0:
		state = 0x9E3779B9


func next_u32() -> int:
	var x: int = state
	x ^= (x << 13) & MASK32
	x ^= x >> 17
	x ^= (x << 5) & MASK32
	state = x & MASK32
	return state


## Flottant uniforme dans [0, 1).
func next_float() -> float:
	return float(next_u32()) / 4294967296.0


func range_float(lo: float, hi: float) -> float:
	return lo + (hi - lo) * next_float()


func range_int(lo: int, hi_inclusive: int) -> int:
	if hi_inclusive <= lo:
		return lo  # intervalle vide ou réduit à un point : pas de modulo par zéro
	return lo + next_u32() % (hi_inclusive - lo + 1)


static func hash2(x: int, y: int, seed_value: int) -> int:
	var h: int = (x * 374761393 + y * 668265263 + seed_value * 2246822519) & MASK32
	h = ((h ^ (h >> 13)) * 1274126177) & MASK32
	return (h ^ (h >> 16)) & MASK32
