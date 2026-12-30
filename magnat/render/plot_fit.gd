class_name PlotFit
extends RefCounted
## Vraie limite entre la rue et le bâti : le terrain libre d'une parcelle commence derrière le trottoir (ou l'anneau
## d'un rond-point), et le bâtiment, toit compris, y est posé en entier. S'il est trop large, on l'oriente vers une autre
## rue, on prend un modèle plus étroit du kit, puis on le resserre. Rendu seulement : la simulation garde ses cotes.

const GAP: float = 0.45            ## entre le bord du trottoir et le muret
const YARD: float = 0.35           ## entre deux parcelles sans rue
const LANE: float = 3.3            ## place de stationnement à côté de la maison
const NARROWER: Dictionary = {"residence": "immeuble", "hotel": "immeuble", "chalet_luxe": "chalet", "ferme": "chalet", "immeuble3": "immeuble"}
## Modèle plus étroit de la même famille, ou "".
static func narrower(model: String) -> String:
	if VillageLook.MODELS.has(model):
		return model.get_slice("_", 0) + "_immeuble" if model.ends_with("_hotel") or model.ends_with("_immeuble3") else ""
	return String(NARROWER.get(model, ""))


const KEEP: float = 0.80           ## sous cette échelle, on préfère un modèle plus étroit

class Fit:
	var at: Vector2                 ## origine du bâtiment dans le monde
	var rot: float = 0.0
	var plot: Rect2                 ## terrain libre, repère du bâtiment (x, z), muret compris
	var foot: Rect2                 ## emprise du bâtiment, toit compris, même repère
	var roads: Array[bool] = [false, false, false, false]   ## arrière, avant, gauche, droite
	var parts: Array[Array] = []    ## pièces du kit : [modèle, repère local]
	var scale: Vector3 = Vector3.ONE   ## pour les maillages faits en code
	var lane: float = 0.0           ## côté du stationnement (-1, 1), 0 s'il n'y a pas la place

static var _boxes: Dictionary = {}


## Boîte au sol d'un modèle du kit (x, z), sans les toutes petites saillies.
static func box_of(model: String) -> Rect2:
	if not _boxes.has(model):
		var lo: Vector2 = Vector2(INF, INF)
		var hi: Vector2 = Vector2(-INF, -INF)
		for v: Vector3 in (KitMesh.raw(model + "_l")["p"] as PackedVector3Array):
			lo = lo.min(Vector2(v.x, v.z))
			hi = hi.max(Vector2(v.x, v.z))
		_boxes[model] = Rect2(lo, hi - lo)
	return _boxes[model] as Rect2


## Distances à laisser de chaque côté d'une parcelle : [-z, +z, -x, +x].
static func margins(c: City, p: int) -> Array[float]:
	var e: Array[int] = City.parcel_edges(p)
	var m: Array[float] = []
	for k: int in e:
		m.append((CityRoads.AVENUE_SIDE if c.is_avenue(k) else CityRoads.STREET_SIDE) + GAP if c.roads.has(k) else YARD)
	var i: int = City.p_i(p)
	var j: int = City.p_j(p)
	# Rond-point ou carrefour à un angle : le coin du terrain reste hors de l'anneau.
	for dx: int in 2:
		for dz: int in 2:
			var n: Vector2i = Vector2i(i + dx, j + dz)
			var r: float = 0.0
			if c.is_round(n):
				r = CityRoads.RING_SIDE + GAP
			elif not c.node_edges(n).is_empty():
				r = CityRoads.node_hw(c, n).y + 0.2
			var a: int = 2 + dx
			var b: int = dz
			if r > 0.0 and Vector2(m[a], m[b]).length() < r:
				if c.is_round(n) and m[a] > 1.0 and m[b] > 1.0:
					m[a] = maxf(m[a], r * 0.7072)
					m[b] = maxf(m[b], r * 0.7072)
				elif m[a] >= m[b]:
					m[a] = r
				else:
					m[b] = r
	return m


## Parcelles sous un bâtiment (deux pour un grand programme).
static func parcels(b: Building) -> Array[int]:
	if not Promo.is_wide(b):
		return [City.parcel_at(b.x, b.z)]
	var d: Vector2 = Vector2(cos(deg_to_rad(b.rot)), -sin(deg_to_rad(b.rot))) * City.CELL * 0.5
	return [City.parcel_at(b.x - d.x, b.z - d.y), City.parcel_at(b.x + d.x, b.z + d.y)]


## Terrain libre dans le monde.
static func free_rect(c: City, ps: Array[int]) -> Rect2:
	var out: Rect2 = Rect2()
	var h: float = City.CELL * 0.5
	for n: int in ps.size():
		var m: Array[float] = margins(c, ps[n])
		var ctr: Vector2 = City.center(ps[n])
		var lo: Vector2 = ctr + Vector2(-h + m[2], -h + m[0])
		var hi: Vector2 = ctr + Vector2(h - m[3], h - m[1])
		var r: Rect2 = Rect2(lo, hi - lo)
		out = r if n == 0 else out.merge(r)
	return out


static func _to_local(r: Rect2, o: Vector2, rot: float) -> Rect2:
	var a: Vector2 = (r.position - o).rotated(deg_to_rad(rot))
	var b: Vector2 = (r.end - o).rotated(deg_to_rad(rot))
	return Rect2(a.min(b), (a - b).abs())


static func _to_world(v: Vector2, rot: float) -> Vector2:
	return v.rotated(deg_to_rad(-rot))


## Rues qui bordent la parcelle, comme orientations possibles : [[rang du côté, rotation]].
static func _road_sides(c: City, ps: Array[int]) -> Array[float]:
	var out: Array[float] = []
	var e: Array[int] = City.parcel_edges(ps[0])
	for s: Array in [[1, 0.0], [3, 90.0], [2, -90.0], [0, 180.0]]:
		if c.roads.has(e[int(s[0])]):
			out.append(float(s[1]))
	return out


static func of(c: City, b: Building) -> Fit:
	var ps: Array[int] = parcels(b)
	if c == null or ps.has(-1):
		return plain(b)
	var free: Rect2 = free_rect(c, ps)
	var ctr: Vector2 = City.center(ps[0]) if ps.size() == 1 else (City.center(ps[0]) + City.center(ps[1])) * 0.5
	var rots: Array[float] = [b.rot]
	if ps.size() == 1:
		for r: float in _road_sides(c, ps):
			if absf(angle_difference(deg_to_rad(r), deg_to_rad(b.rot))) > 0.1:
				rots.append(r)
	# Boîte du bâtiment à sa taille d'origine, avec un modèle de secours plus étroit.
	var options: Array[Array] = []
	var base: Array[Array] = KitLook.parts(b)
	if base.is_empty():
		var hw: float = b.w * 0.5 + 0.4
		var hd: float = b.d * 0.5 + 0.4
		options.append([base, Rect2(-hw, -hd, hw * 2.0, hd * 2.0)])
	else:
		options.append([base, _parts_box(base)])
		var alt: String = String(base[0][0])
		while base.size() == 1 and narrower(alt) != "":
			alt = narrower(alt)
			var s: Vector3 = KitLook.scale_for(b, alt)
			var one: Array[Array] = [[alt, Transform3D(Basis.from_scale(s), Vector3.ZERO)]]
			options.append([one, _parts_box(one)])
	var best: Array = []
	var bv: float = -1.0
	for oi: int in options.size():
		for ri: int in rots.size():
			var box: Rect2 = options[oi][1]
			var lp: Rect2 = _to_local(free, ctr, rots[ri])
			var sx: float = minf(1.0, lp.size.x / box.size.x)
			var sz: float = minf(1.0, lp.size.y / box.size.y)
			var v: float = minf(minf(sx, sz), KEEP) + 0.12 * minf(sx, sz) - 0.06 * float(oi) - 0.02 * float(ri)
			if v > bv:
				bv = v
				best = [oi, ri, sx, sz, lp, box]
	var f: Fit = Fit.new()
	f.rot = rots[int(best[1])]
	var k: Vector3 = Vector3(float(best[2]), 1.0, float(best[3]))
	k.y = pow(k.x * k.z, 0.35)
	f.scale = k
	var plot: Rect2 = best[4]
	var bx: Rect2 = best[5]
	bx = Rect2(bx.position * Vector2(k.x, k.z), bx.size * Vector2(k.x, k.z))
	# Retrait côté rue, et place de stationnement d'un côté quand le terrain le permet.
	var slack: Vector2 = plot.size - bx.size
	var ox: float = plot.position.x + slack.x * 0.5
	if slack.x >= LANE:
		f.lane = 1.0 if VillageLife.coin(b, 1) < 0.5 else -1.0
		var free_side: float = (slack.x - LANE) * 0.5
		ox = plot.position.x + free_side + (LANE if f.lane < 0.0 else 0.0)
	var setback: float = minf(slack.y, 2.6 if b.kind in ["chalet", "chalet_luxe", "ferme"] else 1.2)
	var oz: float = plot.end.y - setback - bx.size.y
	var org: Vector2 = Vector2(ox, oz) - bx.position      # origine du bâtiment, repère de la parcelle
	f.at = ctr + _to_world(org, f.rot)
	f.plot = Rect2(plot.position - org, plot.size)
	f.foot = bx
	for part: Array in (options[int(best[0])][0] as Array[Array]):
		var x: Transform3D = part[1]
		f.parts.append([part[0], Transform3D(Basis.from_scale(k) * x.basis, Vector3(x.origin.x * k.x, x.origin.y, x.origin.z * k.z))])
	var e: Array[int] = City.parcel_edges(ps[0])
	var world: Array[Vector2] = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
	for i: int in 4:
		if c.roads.has(e[i]) or c.roads.has(City.parcel_edges(ps[ps.size() - 1])[i]):
			var l: Vector2 = world[i].rotated(deg_to_rad(f.rot))
			f.roads[(1 if l.y > 0.0 else 0) if absf(l.y) > 0.5 else (3 if l.x > 0.0 else 2)] = true
	return f


## Hors du quadrillage (Val Sorbier) : le bâtiment garde sa place et ses cotes.
static func plain(b: Building) -> Fit:
	var f: Fit = Fit.new()
	f.at = Vector2(b.x, b.z)
	f.rot = b.rot
	f.parts = KitLook.parts(b)
	f.foot = Rect2(-b.w * 0.5, -b.d * 0.5, b.w, b.d)
	f.plot = f.foot.grow(3.0)
	return f


static func _parts_box(parts: Array[Array]) -> Rect2:
	var out: Rect2 = Rect2()
	for i: int in parts.size():
		var x: Transform3D = parts[i][1]
		var q: Rect2 = box_of(String(parts[i][0]))
		var a: Vector2 = q.position * Vector2(x.basis.x.x, x.basis.z.z) + Vector2(x.origin.x, x.origin.z)
		var r: Rect2 = Rect2(a, q.size * Vector2(x.basis.x.x, x.basis.z.z))
		out = r if i == 0 else out.merge(r)
	return out


## Équipement public : son repère, resserré et décalé pour tenir derrière les trottoirs. `box` : son emprise.
static func civic(c: City, p: int, rot: float, box: Rect2) -> Transform3D:
	var ctr: Vector2 = City.center(p)
	var plot: Rect2 = _to_local(free_rect(c, [p]), ctr, rot)
	var sx: float = minf(1.0, plot.size.x / box.size.x)
	var sz: float = minf(1.0, plot.size.y / box.size.y)
	var s: Vector3 = Vector3(sx, pow(sx * sz, 0.35), sz)
	var half: Vector2 = box.size * Vector2(sx, sz) * 0.5
	var want: Vector2 = box.get_center() * Vector2(sx, sz)
	var mid: Vector2 = want.clamp(plot.position + half, (plot.end - half).max(plot.position + half))
	var at: Vector2 = ctr + _to_world(mid - want, rot)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(rot)) * Basis.from_scale(s), Vector3(at.x, 0.0, at.y))


## Val Sorbier : un bâtiment posé à cheval sur une rue est décalé du plus petit pas qui le dégage, sans toucher ses voisins.
static func clear_roads(b: Building, others: Array[Building], paths: Array[PackedVector2Array], keep: float) -> Vector2:
	var f: Fit = plain(b)
	var box: Rect2 = f.foot if f.parts.is_empty() else _parts_box(f.parts)
	var o: Vector2 = Vector2(b.x, b.z)
	if _road_gap(o, b.rot, box, paths) >= keep:
		return o
	for step: int in range(1, 28):
		for a: int in 16:
			var at: Vector2 = o + Vector2.from_angle(TAU * float(a) / 16.0) * float(step)
			var ok: bool = _road_gap(at, b.rot, box, paths) >= keep
			for q: Building in others:
				if ok and q != b and q.kind != "gone":
					ok = at.distance_to(Vector2(q.x, q.z)) > maxf(b.w, b.d) * 0.5 + maxf(q.w, q.d) * 0.5 + 1.0
			if ok:
				return at
	return o


static func _road_gap(at: Vector2, rot: float, box: Rect2, paths: Array[PackedVector2Array]) -> float:
	var best: float = INF
	for path: PackedVector2Array in paths:
		for i: int in path.size() - 1:
			if path[i].distance_to(at) > 60.0:
				continue
			for t: int in 4:
				var l: Vector2 = (path[i].lerp(path[i + 1], float(t) / 4.0) - at).rotated(deg_to_rad(rot))
				best = minf(best, l.distance_to(l.clamp(box.position, box.end)))
	return best
