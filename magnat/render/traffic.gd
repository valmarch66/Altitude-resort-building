class_name Traffic
extends RefCounted
## Circulation : un réseau de voies à sens unique (conduite à droite), des carrefours où l'on cède le passage et des
## ronds-points que l'on prend dans le sens inverse des aiguilles d'une montre. Chaque véhicule suit celui qui le précède
## et ne s'engage que si la sortie est libre : deux véhicules ne se chevauchent jamais (tests/test_traffic.gd).
## Purement décoratif : lit des tracés, n'écrit jamais dans la partie.

class Leg:
	var pts: PackedVector2Array
	var cum: PackedFloat32Array
	var length: float
	var node: int = -1            ## carrefour au bout de la voie (ou traversé, pour une liaison)
	var from: int = -1
	var twin: int = -1            ## voie du sens opposé
	var stops: Dictionary = {}    ## nœud de la ville -> abscisse
	var crossings: Array[Vector2] = []      ## passages à niveau : (abscisse, z du passage)
	var cars: Array[int] = []     ## véhicules présents, le plus avancé d'abord
	var ring_in: float = -1.0     ## liaison de rond-point : abscisses d'entrée et de sortie de l'anneau
	var ring_out: float = -1.0

class Junction:
	var pos: Vector2
	var ring: float = 0.0         ## rayon de l'anneau, 0 = carrefour simple
	var ins: Array[int] = []
	var outs: Array[int] = []
	var lock: int = -1
	var inside: Array[int] = []

class Car:
	var lane: int = 0
	var link: int = -1            ## liaison en cours (>= 0) ou prévue
	var next: int = -1            ## voie visée après le carrefour
	var on_link: bool = false
	var s: float = 0.0
	var v: float = 0.0
	var half: float = 2.4
	var top: float = 8.0
	var model: int = 0
	var paint: int = 0
	var goals: Array[int] = []    ## bus : arrêts desservis (nœuds de la ville), en boucle
	var goal: int = 0
	var wait: float = 0.0
	var stuck: float = 0.0
	var pos: Vector2
	var dir: Vector2 = Vector2.RIGHT
	var ready: bool = false
	var past: int = -1            ## liaison que l'on vient de quitter

const GAP: float = 1.6
const ACC: float = 2.2
const BRAKE: float = 3.4
const DWELL: float = 4.0
const HOLD: float = 3.6               ## distance gardée de part et d'autre de la voie ferrée

var legs: Array[Leg] = []            ## voies puis liaisons
var lane_count: int = 0
var nodes: Array[Junction] = []
var links: Dictionary = {}           ## Vector2i(voie entrante, voie sortante) -> liaison
var cars: Array[Car] = []
var closed: Dictionary = {}          ## z d'un passage à niveau -> fermé (tenu par RailView)
var rail: Vector2 = Vector2.INF      ## voie ferrée : x, z du terminus (elle part vers le sud)
var rng: SimRng = SimRng.new(515)


# ------------------------------------------------------------------------------------------------ réseau

func add_node(p: Vector2, ring: float = 0.0) -> int:
	var j: Junction = Junction.new()
	j.pos = p
	j.ring = ring
	nodes.append(j)
	return nodes.size() - 1


## Rue à double sens entre deux carrefours ; `marks` : nœud de la ville -> point (arrêts possibles).
func add_road(a: int, b: int, centre: PackedVector2Array, off: float, marks: Dictionary = {}) -> void:
	var fwd: int = _add_lane(a, b, centre, off, marks)
	var back: PackedVector2Array = centre.duplicate()
	back.reverse()
	var rev: int = _add_lane(b, a, back, off, marks)
	legs[fwd].twin = rev
	legs[rev].twin = fwd


static func _measure(l: Leg) -> void:
	l.cum = PackedFloat32Array([0.0])
	for i: int in range(1, l.pts.size()):
		l.cum.append(l.cum[i - 1] + l.pts[i].distance_to(l.pts[i - 1]))
	l.length = l.cum[l.cum.size() - 1]


func _reach(n: int, degree: int) -> float:
	if nodes[n].ring > 0.0:
		return nodes[n].ring + 5.0
	return 6.0 if degree <= 1 else 8.5


var _want: Array[Array] = []


func _add_lane(a: int, b: int, centre: PackedVector2Array, off: float, marks: Dictionary) -> int:
	var l: Leg = Leg.new()
	l.from = a
	l.node = b
	legs.append(l)
	var id: int = legs.size() - 1
	nodes[a].outs.append(id)
	nodes[b].ins.append(id)
	_want.append([centre, off, marks])
	return id


## À appeler une fois toutes les rues ajoutées : décale, raccourcit aux carrefours, crée les liaisons.
func finish() -> void:
	lane_count = legs.size()
	for i: int in lane_count:
		var l: Leg = legs[i]
		var centre: PackedVector2Array = _round(_want[i][0] as PackedVector2Array)
		var off: float = float(_want[i][1])
		var c0: float = _reach(l.from, nodes[l.from].outs.size())
		var c1: float = _reach(l.node, nodes[l.node].outs.size())
		var tmp: Leg = Leg.new()
		tmp.pts = centre
		_measure(tmp)
		var room: float = tmp.length - 6.0
		if c0 + c1 > room:
			var k: float = maxf(room, 1.0) / (c0 + c1)
			c0 *= k
			c1 *= k
		var n: int = maxi(2, int((tmp.length - c0 - c1) / 2.0) + 1)
		for q: int in n:
			var s: float = lerpf(c0, tmp.length - c1, float(q) / float(n - 1))
			var at: Array[Vector2] = sample(tmp, s)
			l.pts.append(at[0] + Vector2(-at[1].y, at[1].x) * off)
		_measure(l)
		for q3: int in range(1, l.pts.size()):
			var pa: Vector2 = l.pts[q3 - 1]
			var pb: Vector2 = l.pts[q3]
			if (pa.x - rail.x) * (pb.x - rail.x) <= 0.0 and pa.x != pb.x and pa.y > rail.y:
				l.crossings.append(Vector2(l.cum[q3 - 1] + absf(rail.x - pa.x), City.Z0 + roundf((pa.y - City.Z0) / City.CELL) * City.CELL))
		var marks: Dictionary = _want[i][2]
		for m: Variant in marks:
			var best: float = INF
			for q2: int in l.pts.size():
				var dd: float = l.pts[q2].distance_to(marks[m] as Vector2)
				if dd < best:
					best = dd
					l.stops[int(m)] = clampf(l.cum[q2], 1.0, maxf(1.0, l.length - 7.0))
	_want.clear()
	for ni: int in nodes.size():
		for a: int in nodes[ni].ins:
			for b: int in nodes[ni].outs:
				if legs[a].twin != b or nodes[ni].outs.size() == 1:
					_add_link(ni, a, b)


## Coins arrondis (arc de 7 m de part et d'autre du coin), extrémités fixes.
static func _round(p: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([p[0]])
	for i: int in range(1, p.size() - 1):
		var din: Vector2 = p[i] - p[i - 1]
		var dout: Vector2 = p[i + 1] - p[i]
		if absf(din.angle_to(dout)) < 0.5:
			out.append(p[i])
			continue
		var cut: float = minf(7.0, minf(din.length(), dout.length()) * 0.5)
		var a: Vector2 = p[i] - din.normalized() * cut
		var b: Vector2 = p[i] + dout.normalized() * cut
		for q: int in 7:
			var t: float = float(q) / 6.0
			out.append(a.lerp(p[i], t).lerp(p[i].lerp(b, t), t))
	out.append(p[p.size() - 1])
	return out


static func _bezier(l: Leg, p0: Vector2, d0: Vector2, p1: Vector2, d1: Vector2, h: float, n: int = 10) -> void:
	for i: int in n + 1:
		if i == 0 and not l.pts.is_empty():
			continue
		l.pts.append(p0.bezier_interpolate(p0 + d0 * h, p1 - d1 * h, p1, float(i) / float(n)))


func _add_link(ni: int, a: int, b: int) -> void:
	var j: Junction = nodes[ni]
	var l: Leg = Leg.new()
	l.node = ni
	l.from = a
	var ea: Array[Vector2] = sample(legs[a], legs[a].length)
	var sb: Array[Vector2] = sample(legs[b], 0.0)
	if j.ring > 0.0:
		# Entrée tangente, arc dans le sens des angles décroissants (x vers l'est, z vers le sud), sortie tangente.
		var t0: float = (ea[0] - j.pos).angle() - 0.55
		var t1: float = (sb[0] - j.pos).angle() + 0.55
		var turn: float = fposmod(t0 - t1, TAU)
		var tan_at: Callable = func(t: float) -> Vector2: return Vector2(sin(t), -cos(t))
		var p0: Vector2 = j.pos + Vector2.from_angle(t0) * j.ring
		_bezier(l, ea[0], ea[1], p0, tan_at.call(t0) as Vector2, ea[0].distance_to(p0) * 0.36, 6)
		var i0: int = l.pts.size() - 1
		var n: int = maxi(1, int(turn / 0.2))
		for q: int in range(1, n + 1):
			l.pts.append(j.pos + Vector2.from_angle(t0 - turn * float(q) / float(n)) * j.ring)
		var i1: int = l.pts.size() - 1
		var p1: Vector2 = l.pts[i1]
		_bezier(l, p1, tan_at.call(t1) as Vector2, sb[0], sb[1], sb[0].distance_to(p1) * 0.36, 6)
		_measure(l)
		l.ring_in = l.cum[i0]
		l.ring_out = l.cum[i1]
	else:
		var u: bool = legs[a].twin == b
		_bezier(l, ea[0], ea[1], sb[0], sb[1], 8.0 if u else ea[0].distance_to(sb[0]) * 0.42)
		_measure(l)
	legs.append(l)
	links[Vector2i(a, b)] = legs.size() - 1


static func sample(l: Leg, s: float) -> Array[Vector2]:
	var n: int = l.pts.size()
	if n < 2:
		return [l.pts[0] if n == 1 else Vector2.ZERO, Vector2.RIGHT]
	var i: int = clampi(l.cum.bsearch(s) - 1, 0, n - 2)
	while i < n - 2 and l.cum[i + 1] - l.cum[i] < 0.001:
		i += 1
	var d: Vector2 = l.pts[i + 1] - l.pts[i]
	return [l.pts[i] + d * ((s - l.cum[i]) / maxf(d.length(), 0.001)), d.normalized()]


# ------------------------------------------------------------------------------------------------ véhicules

## Place un véhicule sur une voie où il y a la place ; faux si le réseau est plein.
func spawn(c: Car, lane: int = -1) -> bool:
	for t: int in 40:
		var i: int = lane if lane >= 0 and t < 6 else rng.range_int(0, lane_count - 1)
		var l: Leg = legs[i]
		if l.length < c.half * 2.0 + 6.0:
			continue
		var s: float = rng.range_float(c.half + 1.0, l.length - c.half - 1.0)
		var ok: bool = true
		for o: int in l.cars:
			if absf(cars[o].s - s) < cars[o].half + c.half + 3.0:
				ok = false
		for o2: Car in cars:
			if o2.on_link and o2.next == i and s < c.half + 10.0:
				ok = false
		if not ok:
			continue
		var id: int = cars.find(c)
		if id < 0:
			cars.append(c)
			id = cars.size() - 1
		c.lane = i
		c.s = s
		c.v = 0.0
		c.on_link = false
		c.next = -1
		c.link = -1
		c.ready = false
		c.past = -1
		l.cars.append(id)
		_sort(l)
		_pose(c)
		return true
	return false


func _sort(l: Leg) -> void:
	l.cars.sort_custom(func(a: int, b: int) -> bool: return cars[a].s > cars[b].s)


## Voie suivante : au hasard sans demi-tour, ou vers le prochain arrêt pour un bus.
func _choose(c: Car) -> int:
	var j: Junction = nodes[legs[c.lane].node]
	var opts: Array[int] = []
	for b: int in j.outs:
		if links.has(Vector2i(c.lane, b)):
			opts.append(b)
	if opts.is_empty():
		return -1
	if c.goals.is_empty():
		return opts[rng.range_int(0, opts.size() - 1)]
	# Parcours en largeur jusqu'à une voie qui dessert l'arrêt visé.
	var target: int = c.goals[c.goal]
	var first: Dictionary = {}
	var queue: Array[int] = []
	for b2: int in opts:
		first[b2] = b2
		queue.append(b2)
	var head: int = 0
	while head < queue.size():
		var q: int = queue[head]
		head += 1
		if legs[q].stops.has(target):
			return int(first[q])
		for b3: int in nodes[legs[q].node].outs:
			if not first.has(b3) and links.has(Vector2i(q, b3)):
				first[b3] = first[q]
				queue.append(b3)
	return opts[rng.range_int(0, opts.size() - 1)]


func _ring_angle(c: Car, j: Junction) -> float:
	return (c.pos - j.pos).angle()


## Le véhicule de tête demande le passage. Vrai : il est (ou reste) autorisé à s'engager.
func _may_enter(id: int, c: Car) -> bool:
	if c.ready:
		return true
	var j: Junction = nodes[legs[c.lane].node]
	if c.next < 0:
		c.next = _choose(c)
		if c.next < 0:
			return false
		c.link = int(links[Vector2i(c.lane, c.next)])
	# La sortie doit pouvoir l'accueillir, en comptant ceux qui s'y dirigent déjà.
	var out: Leg = legs[c.next]
	var need: float = c.half * 2.0 + GAP * 2.0
	for o: int in j.inside:
		if cars[o].next == c.next:
			need += cars[o].half * 2.0 + GAP
	if not out.cars.is_empty():
		var last: Car = cars[out.cars[out.cars.size() - 1]]
		if last.s - last.half < need:
			return false
	elif out.length < c.half * 2.0:
		return false
	if j.ring > 0.0:
		var t: float = (sample(legs[c.link], legs[c.link].ring_in)[0] - j.pos).angle()
		var reach: float = (c.half * 2.0 + 5.0) / j.ring
		for o2: int in j.inside:
			var up: float = fposmod(_ring_angle(cars[o2], j) - t + 0.7, TAU)
			if up < reach + 0.7 + (cars[o2].half + 1.0) / j.ring:
				return false
		if j.inside.size() >= 3:
			return false
	else:
		if j.lock >= 0 and j.lock != id:
			return false
		j.lock = id
	j.inside.append(id)
	c.ready = true
	return true


func step(delta: float) -> void:
	var left: float = minf(delta, 0.25)
	while left > 0.0:
		var h: float = minf(left, 0.05)
		left -= h
		_tick(h)


func _tick(h: float) -> void:
	for id: int in cars.size():
		var c: Car = cars[id]
		var leg: Leg = legs[c.link] if c.on_link else legs[c.lane]
		var free: float = INF               # distance libre devant le pare-chocs
		var lead_v: float = 0.0
		var limit: float = c.top
		var k: int = leg.cars.find(id)
		if k > 0:
			var o: Car = cars[leg.cars[k - 1]]
			free = o.s - o.half - c.s - c.half - GAP
			lead_v = o.v
		if not c.on_link:
			var rest: float = leg.length - c.s
			if k == 0:
				if rest < 12.0 + c.half + c.v * c.v / (2.0 * BRAKE):
					if not _on_track_hold(c, leg) and _may_enter(id, c):
						var f: Array[float] = _ahead(c, id, rest)
						free = f[0]
						lead_v = f[1]
					else:
						free = maxf(rest - c.half + 1.2, 0.0)
						lead_v = 0.0
					# Celui qui vient de s'engager dépasse encore sur la voie.
					for q: int in nodes[leg.node].inside:
						var oq: Car = cars[q]
						if q != id and oq.on_link and oq.lane == c.lane:
							free = minf(free, maxf(rest + oq.s - oq.half - c.half - GAP, 0.0))
			if rest < 16.0:
				limit = minf(limit, 4.6)
			for x: Vector2 in leg.crossings:
				# On attend devant la voie si elle est fermée ou si l'on ne pourrait pas la dégager.
				var dx: float = x.x - HOLD - c.s - c.half
				if dx < -1.0 or dx > 30.0:
					continue
				var beyond: float = x.x + HOLD + c.half * 2.0 + 0.5
				var stop: bool = bool(closed.get(x.y, false))
				if k > 0:
					var ld: Car = cars[leg.cars[k - 1]]
					stop = stop or (ld.s + ld.half > x.x - HOLD and ld.s - ld.half - GAP < beyond)
				elif not c.ready and beyond > leg.length + 1.2:
					if dx < 12.0 and not stop:
						stop = not _may_enter(id, c)
					else:
						stop = true
				if stop and dx < free:
					free = maxf(dx, 0.0)
					lead_v = 0.0
			if not c.goals.is_empty():
				var st: Variant = leg.stops.get(c.goals[c.goal], null)
				if st != null:
					var ds: float = float(st) - c.s
					if ds > -4.0 and ds < 0.7:
						c.wait += h
						free = 0.0
						if c.wait > DWELL:
							c.wait = 0.0
							c.goal = (c.goal + 1) % c.goals.size()
					elif ds > 0.0 and ds < free:
						free = ds
						lead_v = 0.0
		else:
			limit = minf(limit, 4.4)
			var j: Junction = nodes[leg.node]
			var f2: Array[float] = _ahead(c, id, 0.0)
			if f2[0] < free:
				free = f2[0]
				lead_v = f2[1]
			if j.ring > 0.0 and c.s < leg.ring_out:
				var mine: float = _ring_angle(c, j)
				var span: float = (leg.ring_out - maxf(c.s, leg.ring_in)) / j.ring
				for o3: int in j.inside:
					var oc: Car = cars[o3]
					if o3 == id or oc.link == c.link and oc.s <= c.s and oc.on_link:
						continue
					var ahead: float = fposmod(mine - _ring_angle(oc, j), TAU)
					if ahead < span + (c.half + oc.half) / j.ring + 0.15 and ahead < PI * 1.2:
						var g: float = ahead * j.ring - oc.half - c.half - GAP
						if g < free:
							free = g
							lead_v = oc.v
		# Conducteur prudent (modèle de poursuite), puis garde-fou exact.
		var want: float = 0.4 + c.v * 1.1 + c.v * (c.v - lead_v) / (2.0 * sqrt(ACC * BRAKE))
		var a: float = ACC * (1.0 - pow(c.v / limit, 4.0))
		if free < 60.0:
			a -= ACC * pow(maxf(want, 0.0) / maxf(free + 0.4, 0.15), 2.0)
		c.v = clampf(c.v + clampf(a, -9.0, ACC) * h, 0.0, c.top)
		var move: float = minf(c.v * h, maxf(free, 0.0))
		if move < c.v * h * 0.5:
			c.v = move / h
		c.s += move
		c.stuck = c.stuck + h if c.v < 0.05 and c.wait <= 0.0 else 0.0
		_advance(id, c)
		_pose(c)
		if c.stuck > 45.0 and c.goals.is_empty():
			_leave(id, c)
			c.stuck = 0.0
			if not spawn(c):
				legs[c.lane].cars.append(id)
				_sort(legs[c.lane])


## Caisse posée sur ses deux essieux : un bus prend son virage sans balayer la voie d'en face.
func _pose(c: Car) -> void:
	var a: Vector2 = _at(c, c.s + c.half * 0.62)
	var b: Vector2 = _at(c, c.s - c.half * 0.62)
	c.pos = (a + b) * 0.5
	if a.distance_squared_to(b) > 0.01:
		c.dir = (a - b).normalized()


## Point du trajet à l'abscisse s de la voie courante, en débordant sur la liaison d'avant ou d'après.
func _at(c: Car, s: float) -> Vector2:
	var leg: Leg = legs[c.link] if c.on_link else legs[c.lane]
	var other: int = -1
	var t: float = s
	if s > leg.length:
		other = c.next if c.on_link else c.link
		t = s - leg.length
	elif s < 0.0:
		other = c.lane if c.on_link else c.past
		t = legs[other].length + s if other >= 0 else s
	if other >= 0:
		return sample(legs[other], clampf(t, 0.0, legs[other].length))[0]
	var e: Array[Vector2] = sample(leg, clampf(s, 0.0, leg.length))
	return e[0] + e[1] * (s - clampf(s, 0.0, leg.length))


## Vrai si un passage à niveau encore à franchir touche le carrefour : c'est lui qui décide de l'engagement.
func _on_track_hold(c: Car, leg: Leg) -> bool:
	for x: Vector2 in leg.crossings:
		if x.x - HOLD - c.s - c.half > -1.0 and x.x + HOLD + c.half * 2.0 + 0.5 > leg.length + 1.2:
			return not c.ready
	return false


## Espace libre au-delà de la voie : sur la liaison choisie puis au début de la voie suivante.
func _ahead(c: Car, id: int, rest: float) -> Array[float]:
	var link: Leg = legs[c.link]
	var base: float = rest if not c.on_link else -c.s
	var best: float = INF
	var v: float = 0.0
	if not c.on_link:
		for o: int in link.cars:
			var g: float = base + cars[o].s - cars[o].half - c.half - GAP
			if o != id and g < best:
				best = g
				v = cars[o].v
	var out: Leg = legs[c.next]
	if not out.cars.is_empty():
		var last: Car = cars[out.cars[out.cars.size() - 1]]
		var g2: float = base + link.length + last.s - last.half - c.half - GAP
		if g2 < best:
			best = g2
			v = last.v
	return [best, v]


func _advance(id: int, c: Car) -> void:
	if not c.on_link:
		if c.ready and c.s >= legs[c.lane].length:
			var over: float = c.s - legs[c.lane].length
			legs[c.lane].cars.erase(id)
			c.on_link = true
			c.s = over
			legs[c.link].cars.append(id)
			_sort(legs[c.link])
		elif not c.ready:
			c.s = minf(c.s, legs[c.lane].length)
		# Libère le carrefour quand l'arrière en est sorti.
		return
	var l: Leg = legs[c.link]
	if c.s >= l.length:
		c.s -= l.length
		l.cars.erase(id)
		var j: Junction = nodes[l.node]
		j.inside.erase(id)
		if j.lock == id:
			j.lock = -1
		c.lane = c.next
		c.past = c.link
		c.on_link = false
		c.ready = false
		c.next = -1
		c.link = -1
		legs[c.lane].cars.append(id)
		_sort(legs[c.lane])


func _leave(id: int, c: Car) -> void:
	for l: Leg in legs:
		l.cars.erase(id)
	for j: Junction in nodes:
		j.inside.erase(id)
		if j.lock == id:
			j.lock = -1


# ------------------------------------------------------------------------------------------------ rues du Hameau

## Nœud de la ville en un seul entier.
static func key(n: Vector2i) -> int:
	return n.y * (City.NX + 1) + n.x


static func from_city(c: City) -> Traffic:
	var t: Traffic = Traffic.new()
	var ids: Dictionary = {}
	var seen: Dictionary = {}
	var all: Dictionary = {}
	for k: Variant in c.roads:
		for n: Vector2i in City.edge_ends(int(k)):
			all[n] = true
	var make: Callable = func(n: Vector2i) -> int:
		if not ids.has(n):
			ids[n] = t.add_node(City.node_pos(n.x, n.y), CityRoads.RING if c.is_round(n) else 0.0)
		return int(ids[n])
	if not c.rail.is_empty():
		var gare: Vector2 = City.center(c.station_parcel())
		t.rail = Vector2(gare.x, gare.y)
	# Chaînes entre carrefours, puis boucles fermées restantes.
	for pass_i: int in 2:
		for n2: Vector2i in all:
			var arms: Array[Vector2i] = []
			for d: Vector2i in CityRoads.DIRS:
				if CityRoads.edge_dir(c, n2, d) >= 0:
					arms.append(d)
			if arms.size() == 2 and pass_i == 0:
				continue
			for d2: Vector2i in arms:
				var e: int = CityRoads.edge_dir(c, n2, d2)
				if seen.has(e):
					continue
				var line: PackedVector2Array = PackedVector2Array([City.node_pos(n2.x, n2.y)])
				var marks: Dictionary = {key(n2): line[0]}
				var cur: Vector2i = n2
				var dir: Vector2i = d2
				var wide: bool = true
				while true:
					var ek: int = CityRoads.edge_dir(c, cur, dir)
					seen[ek] = true
					wide = wide and c.is_avenue(ek)
					cur += dir
					var cp: Vector2 = City.node_pos(cur.x, cur.y)
					line.append(cp)
					marks[key(cur)] = cp
					var on: Array[Vector2i] = []
					for d3: Vector2i in CityRoads.DIRS:
						if d3 != -dir and CityRoads.edge_dir(c, cur, d3) >= 0:
							on.append(d3)
					if on.size() != 1 or cur == n2:
						break
					dir = on[0]
				t.add_road(int(make.call(n2)), int(make.call(cur)), line, 2.4 if wide else 1.75, marks)
	t.finish()
	return t


# ------------------------------------------------------------------------------------------------ tracés libres (Val Sorbier)

## Réseau à partir de tracés : les extrémités qui touchent un autre tracé deviennent des carrefours.
static func from_paths(paths: Array[PackedVector2Array], rounds: Array[Vector2], ring: float, off: float) -> Traffic:
	var t: Traffic = Traffic.new()
	var pts: Array[Vector2] = []
	for p: PackedVector2Array in paths:
		for e: Vector2 in [p[0], p[p.size() - 1]]:
			var known: bool = false
			for q: Vector2 in pts:
				known = known or q.distance_to(e) < 8.0
			if not known:
				pts.append(e)
	for q2: Vector2 in pts:
		var r: float = 0.0
		for c: Vector2 in rounds:
			if c.distance_to(q2) < 8.0:
				r = ring
		t.add_node(q2, r)
	for p2: PackedVector2Array in paths:
		var cuts: Array[Vector2i] = []       # (indice du point, nœud)
		for ni: int in pts.size():
			var best: int = -1
			var bd: float = 8.0
			for i: int in p2.size():
				var dd: float = p2[i].distance_to(pts[ni])
				if dd < bd:
					bd = dd
					best = i
			if best >= 0:
				cuts.append(Vector2i(best, ni))
				if p2[0].distance_to(p2[p2.size() - 1]) < 1.0 and (best == 0 or best == p2.size() - 1):
					cuts.append(Vector2i(p2.size() - 1 if best == 0 else 0, ni))
		cuts.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
		for i2: int in range(1, cuts.size()):
			var seg: PackedVector2Array = p2.slice(cuts[i2 - 1].x, cuts[i2].x + 1)
			if seg.size() < 2:
				continue
			seg[0] = pts[cuts[i2 - 1].y]
			seg[seg.size() - 1] = pts[cuts[i2].y]
			t.add_road(cuts[i2 - 1].y, cuts[i2].y, seg, off)
	t.finish()
	return t
