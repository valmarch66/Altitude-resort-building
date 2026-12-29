class_name Building
extends RefCounted
## Un bâtiment ou un terrain posé sur la carte de la station. Porte une liste de lots.
## kind : "chalet", "chalet_luxe", "ferme", "immeuble", "residence", "hotel", "plot" (terrain nu), "site" (chantier).

const FIELDS: Array[String] = ["id", "name", "district", "x", "z", "rot", "kind", "floors", "w", "d", "style_seed", "plot_area",
	"sdp_max", "plot_price", "plot_owner", "plot_listed", "program", "prog_standing", "phase", "days_left", "days_total",
	"cost_total", "cost_paid", "permit_tries", "facade", "presold", "presale_unit", "restored"]

var id: int = 0
var name: String = ""
var district: String = "centre"
var x: float = 0.0
var z: float = 0.0
var rot: float = 0.0
var kind: String = "immeuble"
var floors: int = 3
var w: float = 16.0
var d: float = 12.0
var style_seed: int = 1
var lots: Array[int] = []
# Terrain
var plot_area: int = 0
var sdp_max: int = 0
var plot_price: int = 0
var plot_owner: int = -1
var plot_listed: bool = false
# Programme en cours : phase "" | "permit" | "build" | "done"
var program: String = ""
var prog_standing: int = 3
var phase: String = ""
var days_left: int = 0
var days_total: int = 0
var cost_total: int = 0
var cost_paid: int = 0
var permit_tries: int = 0
var facade: int = 0   ## variante de façade (rendu)
var restored: bool = false  ## ravalement voté par la copropriété (une fois)
var presold: int = 0       ## lots vendus sur plan
var presale_unit: int = 0  ## prix unitaire de la vente sur plan


func is_plot() -> bool:
	return kind == "plot" or kind == "site"


func progress() -> float:
	if days_total <= 0:
		return 0.0
	return clampf(1.0 - float(days_left) / float(days_total), 0.0, 1.0)


func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for f: String in FIELDS:
		out[f] = get(f)
	out["lots"] = lots.duplicate()
	return out


static func from_dict(src: Dictionary) -> Building:
	var b: Building = Building.new()
	for f: String in FIELDS:
		if src.has(f):
			var cur: Variant = b.get(f)
			var v: Variant = src[f]
			if typeof(cur) == TYPE_INT:
				b.set(f, int(v))
			elif typeof(cur) == TYPE_FLOAT:
				b.set(f, float(v))
			elif typeof(cur) == TYPE_BOOL:
				b.set(f, bool(v))
			else:
				b.set(f, str(v))
	b.lots.clear()
	for v2: Variant in (src.get("lots", []) as Array):
		b.lots.append(int(v2))
	return b
