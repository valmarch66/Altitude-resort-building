class_name SkiArea
extends RefCounted
## Domaine skiable : ensemble des pistes et remontées construites. Simulation pure.
## Le rendu écoute les signaux pour créer ou retirer les vues correspondantes.

signal piste_added(p: Piste)
signal piste_removed(id: int)
signal lift_added(l: Lift)
signal lift_removed(id: int)

const LINK_RADIUS: float = 45.0   ## distance max (m) pour relier une piste à une gare

var heightfield: Heightfield
var pistes: Array[Piste] = []
var lifts: Array[Lift] = []
var _next_id: int = 1


func _init(hf: Heightfield) -> void:
	heightfield = hf


## Ajoute une piste valide ; renvoie son id (0 si refusée).
func add_piste(p: Piste) -> int:
	if not p.is_valid():
		return 0
	p.id = _next_id
	_next_id += 1
	if p.name == "":
		p.name = "%s %d" % [Piste.difficulty_name(p.difficulty), _count_difficulty(p.difficulty) + 1]
	pistes.append(p)
	piste_added.emit(p)
	return p.id


func add_lift(l: Lift) -> int:
	if not l.is_valid():
		return 0
	l.id = _next_id
	_next_id += 1
	if l.name == "":
		l.name = "%s %d" % [l.spec()["name"], _count_kind(l.kind) + 1]
	lifts.append(l)
	lift_added.emit(l)
	return l.id


func remove(id: int) -> bool:
	for i: int in pistes.size():
		if pistes[i].id == id:
			pistes.remove_at(i)
			piste_removed.emit(id)
			return true
	for i: int in lifts.size():
		if lifts[i].id == id:
			lifts.remove_at(i)
			lift_removed.emit(id)
			return true
	return false


func get_piste(id: int) -> Piste:
	for p: Piste in pistes:
		if p.id == id:
			return p
	return null


func get_lift(id: int) -> Lift:
	for l: Lift in lifts:
		if l.id == id:
			return l
	return null


## Remontées dont la gare amont dessert le départ de la piste (le skieur peut y accéder).
func lifts_serving(p: Piste) -> Array[Lift]:
	var out: Array[Lift] = []
	for l: Lift in lifts:
		if Vector2(l.top.x, l.top.z).distance_to(Vector2(p.start().x, p.start().z)) <= LINK_RADIUS:
			out.append(l)
	return out


## Pistes qui ramènent à la gare aval de la remontée.
func pistes_returning_to(l: Lift) -> Array[Piste]:
	var out: Array[Piste] = []
	for p: Piste in pistes:
		if Vector2(p.finish().x, p.finish().z).distance_to(Vector2(l.bottom.x, l.bottom.z)) <= LINK_RADIUS:
			out.append(p)
	return out


## Point d'accroche le plus proche (gare aval ou amont) à moins de LINK_RADIUS, sinon null.
## Sert à l'outil de tracé pour aimanter un départ de piste sur une gare.
func snap_point(xz: Vector2) -> Variant:
	var best: Variant = null
	var best_d: float = LINK_RADIUS
	for l: Lift in lifts:
		for s: Vector3 in [l.bottom, l.top]:
			var d: float = Vector2(s.x, s.z).distance_to(xz)
			if d < best_d:
				best_d = d
				best = Vector2(s.x, s.z)
	return best


func to_dict() -> Dictionary:
	var ps: Array[Dictionary] = []
	for p: Piste in pistes:
		ps.append(p.to_dict())
	var ls: Array[Dictionary] = []
	for l: Lift in lifts:
		ls.append(l.to_dict())
	return {"next_id": _next_id, "pistes": ps, "lifts": ls}


func load_dict(d: Dictionary) -> void:
	for p: Piste in pistes.duplicate():
		remove(p.id)
	for l: Lift in lifts.duplicate():
		remove(l.id)
	for pd: Dictionary in d.get("pistes", []):
		var p: Piste = Piste.from_dict(heightfield, pd)
		pistes.append(p)
		piste_added.emit(p)
	for ld: Dictionary in d.get("lifts", []):
		var l: Lift = Lift.from_dict(heightfield, ld)
		lifts.append(l)
		lift_added.emit(l)
	_next_id = int(d.get("next_id", 1))


func _count_difficulty(d: int) -> int:
	var n: int = 0
	for p: Piste in pistes:
		if p.difficulty == d:
			n += 1
	return n


func _count_kind(k: int) -> int:
	var n: int = 0
	for l: Lift in lifts:
		if l.kind == k:
			n += 1
	return n
