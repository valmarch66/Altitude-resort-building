class_name TrafficSim
extends RefCounted
## Trafic automobile du village (simulation pure, déterministe, pilotée par l'horloge de la station).
##
## Interface avec la station (ResortSim) : à chaque image, update(minutes, day, visitors, turned) avec
## - visitors : visiteurs du jour déjà arrivés (ResortSim.visitors_today()) ;
## - turned   : visiteurs refusés faute d'accès (ResortSim.turned_parking_today()).
## L'économie reste dans ResortSim : la capacité d'accès (parking × 2,5 + lits) y plafonne déjà les
## arrivées, et la saturation des parkings y réduit donc les visiteurs du jour. Ici on la rend visible :
## - voitures réelles arrivées = visiteurs venus en voiture / 2,5 (part en voiture = places × 2,5 /
##   (places × 2,5 + lits) : les vacanciers logés au village viennent à pied) ;
## - chaque parking se remplit (places réelles), remplissage dessiné sur ses ParkingLot.STALLS
##   emplacements : une voiture dessinée entre par la route d'accès, fait le rond-point et se gare ;
## - visiteurs refusés : voitures qui montent jusqu'au rond-point, font la file puis repartent
##   (bouchon visible quand les parkings sont pleins) ;
## - le soir (après 15 h), les voitures repartent au rythme des départs des skieurs ; la nuit, vide.
##
## Les voitures dessinées sont plafonnées (MAX_MOVING en mouvement, STALLS par parking).

const PERSONS_PER_CAR: float = 2.5
const SPEED: float = 11.0              ## m par seconde de simulation (vitesse « visuelle »)
const LOT_SPEED: float = 4.0           ## dans le parking
const GAP: float = 6.5                 ## distance mini à la voiture de devant
const MAX_MOVING: int = 48
const QUEUE_WAIT: float = 10.0         ## s de simulation en tête de file avant de faire demi-tour
const LEAVE_START: float = 900.0       ## 15 h : premiers départs
const LEAVE_END: float = 1045.0        ## 17 h 25 : parkings vides
const RESYNC_MINUTES: float = 25.0     ## saut d'horloge au-delà duquel on se recale sans animer

enum State { ARRIVE, PARKED, LEAVE, TURNED }


class Car extends RefCounted:
	var state: int = State.ARRIVE
	var path: PackedVector2Array = PackedVector2Array()
	var cum: PackedFloat32Array = PackedFloat32Array()
	var s: float = 0.0
	var lot_id: int = 0
	var stall: int = -1
	var color: int = 0
	var wait: float = 0.0
	var lot_from: int = 0              ## indice du chemin où commence l'intérieur du parking
	var pos: Vector2 = Vector2.ZERO
	var heading: float = 0.0           ## angle autour de y (0 = nez vers +z)


var village: Village
var roads: RoadNetwork
var cars: Array[Car] = []
## Places réelles occupées par parking (id du bâtiment → float).
var occupied: Dictionary = {}
var day: int = -1
var minutes: float = 0.0
var _cars_in: float = 0.0              ## voitures réelles arrivées aujourd'hui
var _turned_seen: float = 0.0          ## voitures refusées déjà traitées
var _turned_acc: float = 0.0
var _stalls: Dictionary = {}           ## id → PackedInt32Array (0 libre, 1 réservé, 2 occupé)
var _color_seq: int = 0
var _route_cache: Dictionary = {}      ## "x,z" de l'entrée du parking → itinéraire (axe)


func _init(v: Village) -> void:
	village = v
	roads = v.roads


## Lots de parking actuels (bâtiments du type Parking).
func lots() -> Array[Building]:
	var out: Array[Building] = []
	for b: Building in village.buildings:
		if b.type_id == BuildingCatalog.PARKING:
			out.append(b)
	return out


func capacity() -> int:
	var n: int = 0
	for b: Building in lots():
		n += ParkingLot.capacity(b)
	return n


## Places réelles occupées (tous parkings).
func occupied_total() -> int:
	var n: float = 0.0
	for id: Variant in occupied:
		n += float(occupied[id])
	return int(round(n * (1.0 - leave_fraction(minutes))))


## Places réelles occupées dans un parking (pour la fiche).
func occupied_in(id: int) -> int:
	return int(round(float(occupied.get(id, 0.0)) * (1.0 - leave_fraction(minutes))))


## Voitures arrêtées dans la file (refusées) en ce moment.
func queue_length() -> int:
	var n: int = 0
	for c: Car in cars:
		if c.state == State.TURNED and c.wait > 0.0:
			n += 1
	return n


func moving_count() -> int:
	var n: int = 0
	for c: Car in cars:
		if c.state != State.PARKED:
			n += 1
	return n


## Part des départs du soir déjà partie (0 le matin, 1 à LEAVE_END).
static func leave_fraction(m: float) -> float:
	return smoothstep(LEAVE_START, LEAVE_END, m)


## Part des visiteurs qui viennent en voiture.
func car_share() -> float:
	var t: Dictionary = village.totals()
	var p: float = float(t["parking"]) * PERSONS_PER_CAR
	var beds: float = float(t["beds"])
	if p <= 0.0:
		return 1.0
	return clampf(p / (p + beds), 0.25, 1.0)


## Avance le trafic jusqu'à l'heure `m` du jour `d`.
func update(m: float, d: int, visitors: float, turned: float) -> void:
	var dt_min: float = m - minutes
	if d != day or dt_min < 0.0 or dt_min > RESYNC_MINUTES:
		_resync(m, d, visitors, turned)
		return
	minutes = m
	_sync_lots()
	var dt: float = GameClock.sim_seconds(dt_min)
	if m < GameClock.DAY_START or m > LEAVE_END + 10.0:
		_clear_all()
		return
	_arrivals(visitors, turned)
	_departures()
	_move(dt)


## Recalage sans animation (chargement, avance rapide, nouveau jour) : voitures directement garées.
func _resync(m: float, d: int, visitors: float, turned: float) -> void:
	day = d
	minutes = m
	cars.clear()
	occupied.clear()
	_stalls.clear()
	_route_cache.clear()
	_cars_in = 0.0
	_turned_seen = turned / PERSONS_PER_CAR
	_turned_acc = 0.0
	_sync_lots()
	if m < GameClock.DAY_START or m > LEAVE_END + 10.0:
		return
	var want: float = visitors * car_share() / PERSONS_PER_CAR
	_cars_in = want
	_distribute(want)
	var lf: float = leave_fraction(m)
	for b: Building in lots():
		var n: int = _stall_target(b, lf)
		var st: PackedInt32Array = _stalls[b.id]
		for i: int in mini(n, ParkingLot.STALLS):
			var c: Car = _new_car(b, i)
			c.state = State.PARKED
			st[i] = 2
			_park_pose(c, b)
			cars.append(c)
		_stalls[b.id] = st


func _clear_all() -> void:
	cars.clear()
	for id: Variant in _stalls:
		var st: PackedInt32Array = _stalls[id]
		st.fill(0)
		_stalls[id] = st


## Ajoute / retire les parkings construits ou démolis.
func _sync_lots() -> void:
	var ids: Dictionary = {}
	for b: Building in lots():
		ids[b.id] = true
		if not _stalls.has(b.id):
			var st: PackedInt32Array = PackedInt32Array()
			st.resize(ParkingLot.STALLS)
			st.fill(0)
			_stalls[b.id] = st
			occupied[b.id] = float(occupied.get(b.id, 0.0))
	for id: Variant in _stalls.keys():
		if not ids.has(id):
			_stalls.erase(id)
			occupied.erase(id)
			_route_cache.clear()
			for c: Car in cars.duplicate():
				if c.lot_id == int(id):
					cars.erase(c)


## Répartit `n` voitures réelles dans les parkings (le plus proche de l'entrée d'abord). Renvoie le reste.
func _distribute(n: float) -> float:
	var rest: float = n
	var ordered: Array[Building] = lots()
	ordered.sort_custom(func(a: Building, b: Building) -> bool:
		return _route(a).size() < _route(b).size() or (_route(a).size() == _route(b).size() and a.id < b.id))
	for b: Building in ordered:
		if rest <= 0.0:
			break
		var free: float = float(ParkingLot.capacity(b)) - float(occupied.get(b.id, 0.0))
		var put: float = clampf(rest, 0.0, maxf(free, 0.0))
		occupied[b.id] = float(occupied.get(b.id, 0.0)) + put
		rest -= put
	return rest


func _stall_target(b: Building, lf: float) -> int:
	var cap: float = float(maxi(ParkingLot.capacity(b), 1))
	var occ: float = float(occupied.get(b.id, 0.0)) * (1.0 - lf)
	return clampi(int(ceil(occ / cap * float(ParkingLot.STALLS) - 0.25)), 0, ParkingLot.STALLS)


func _arrivals(visitors: float, turned: float) -> void:
	var want: float = visitors * car_share() / PERSONS_PER_CAR
	if want > _cars_in:
		var overflow: float = _distribute(want - _cars_in)
		_cars_in = want
		_turned_acc += overflow
	var t: float = turned / PERSONS_PER_CAR
	if t > _turned_seen:
		_turned_acc += t - _turned_seen
		_turned_seen = t
	# Voitures dessinées qui entrent se garer.
	var lf: float = leave_fraction(minutes)
	if lf <= 0.0:
		for b: Building in lots():
			var st: PackedInt32Array = _stalls[b.id]
			var have: int = 0
			for v: int in st:
				if v > 0:
					have += 1
			var target: int = _stall_target(b, lf)
			while have < target and moving_count() < MAX_MOVING:
				var i: int = st.find(0)
				if i < 0:
					break
				st[i] = 1
				var c: Car = _new_car(b, i)
				c.path = _arrive_path(b, i)
				c.lot_from = c.path.size() - 4
				c.cum = _cumulate(c.path)
				_spawn_on(c)
				have += 1
			_stalls[b.id] = st
	# Voitures refusées : une voiture dessinée pour autant de voitures réelles qu'un emplacement.
	# (deux fois plus de voitures dessinées que pour les places : la file se voit bien)
	var ratio: float = maxf(1.0, 0.5 * float(capacity()) / float(maxi(1, lots().size() * ParkingLot.STALLS)))
	while _turned_acc >= ratio and moving_count() < MAX_MOVING:
		_turned_acc -= ratio
		var c: Car = Car.new()
		c.state = State.TURNED
		c.color = _next_color()
		# Monte par la route d'accès et s'arrête avant l'anneau du rond-point.
		c.path = _trim_end(RoadNetwork.offset_right(roads.access_points(), RoadNetwork.LANE_OFFSET), 6.0)
		c.cum = _cumulate(c.path)
		_spawn_on(c)
	_turned_acc = minf(_turned_acc, ratio * 12.0)


## Place une nouvelle voiture au départ de son chemin.
func _spawn_on(c: Car) -> void:
	c.s = 0.0
	c.pos = c.path[0]
	if c.path.size() > 1:
		var d: Vector2 = c.path[1] - c.path[0]
		c.heading = atan2(d.x, d.y)
	cars.append(c)


func _departures() -> void:
	var lf: float = leave_fraction(minutes)
	if lf <= 0.0:
		return
	for b: Building in lots():
		var st: PackedInt32Array = _stalls[b.id]
		var parked: int = 0
		for v: int in st:
			if v == 2:
				parked += 1
		var target: int = _stall_target(b, lf)
		if parked <= target:
			continue
		for c: Car in cars:
			if parked <= target or moving_count() >= MAX_MOVING:
				break
			if c.lot_id == b.id and c.state == State.PARKED:
				c.state = State.LEAVE
				st[c.stall] = 0
				c.path = _leave_path(b, c.stall)
				c.lot_from = 0
				c.cum = _cumulate(c.path)
				c.s = 0.0
				parked -= 1
		_stalls[b.id] = st


func _move(dt: float) -> void:
	if dt <= 0.0:
		return
	var moving: Array[Car] = []
	for c: Car in cars:
		if c.state != State.PARKED:
			moving.append(c)
	for c: Car in moving.duplicate():
		var total: float = c.cum[c.cum.size() - 1] if not c.cum.is_empty() else 0.0
		if c.state == State.TURNED and c.wait > 0.0:
			c.wait -= dt
			if c.wait <= 0.0:
				# Demi-tour : retour vers la vallée par l'autre voie.
				c.path = RoadNetwork.offset_right(roads.route_to_exit(_unoffset(c.pos)), RoadNetwork.LANE_OFFSET)
				c.cum = _cumulate(c.path)
				c.s = 0.0
				c.state = State.LEAVE
				c.lot_id = 0
				c.wait = -1.0
			continue
		var inside: bool = c.lot_id != 0 and (c.state == State.ARRIVE and _seg_index(c) >= c.lot_from or c.state == State.LEAVE and _seg_index(c) < 3)
		var v: float = LOT_SPEED if inside else SPEED
		var step: float = v * dt
		if not inside:
			step = minf(step, _free_ahead(c, moving))
		c.s = minf(c.s + maxf(step, 0.0), total)
		_pose(c)
		if c.s >= total - 0.01:
			match c.state:
				State.ARRIVE:
					c.state = State.PARKED
					var st: PackedInt32Array = _stalls.get(c.lot_id, PackedInt32Array())
					if c.stall >= 0 and c.stall < st.size():
						st[c.stall] = 2
						_stalls[c.lot_id] = st
					var b: Building = village.get_building(c.lot_id)
					if b != null:
						_park_pose(c, b)
				State.TURNED:
					c.wait = QUEUE_WAIT
				State.LEAVE:
					cars.erase(c)


## Distance libre devant la voiture (même sens, même voie), bornée à 1 000 m.
func _free_ahead(c: Car, moving: Array[Car]) -> float:
	var fwd: Vector2 = Vector2(sin(c.heading), cos(c.heading))
	var best: float = 1000.0
	for o: Car in moving:
		if o == c:
			continue
		var d: Vector2 = o.pos - c.pos
		var along: float = d.dot(fwd)
		if along <= 0.0 or along > GAP * 3.0:
			continue
		if absf(d.cross(fwd)) > 1.4:
			continue
		var ofwd: Vector2 = Vector2(sin(o.heading), cos(o.heading))
		if ofwd.dot(fwd) < 0.3:
			continue
		best = minf(best, along - GAP)
	return best


func _seg_index(c: Car) -> int:
	for i: int in range(1, c.cum.size()):
		if c.s < c.cum[i]:
			return i - 1
	return maxi(0, c.cum.size() - 2)


func _pose(c: Car) -> void:
	var i: int = _seg_index(c)
	if c.path.size() < 2:
		return
	var a: Vector2 = c.path[i]
	var b: Vector2 = c.path[i + 1]
	var seg: float = c.cum[i + 1] - c.cum[i]
	var t: float = 0.0 if seg <= 0.0 else clampf((c.s - c.cum[i]) / seg, 0.0, 1.0)
	c.pos = a.lerp(b, t)
	if seg > 0.01:
		var target: float = atan2(b.x - a.x, b.y - a.y)
		c.heading = target


func _park_pose(c: Car, b: Building) -> void:
	var w: Vector3 = ParkingLot.stall_world(b, c.stall)
	c.pos = Vector2(w.x, w.y)
	c.heading = w.z


func _new_car(b: Building, stall: int) -> Car:
	var c: Car = Car.new()
	c.lot_id = b.id
	c.stall = stall
	c.color = SimRng.hash2(b.id * 31 + stall, day, 77) & 0xFF
	return c


func _next_color() -> int:
	_color_seq += 1
	return SimRng.hash2(_color_seq, day, 91) & 0xFF


## Itinéraire (axe) de l'entrée de la carte jusqu'au bord de route devant le parking (mis en cache).
func _route(b: Building) -> PackedVector2Array:
	var gate: Vector2 = ParkingLot.gate_world(b)
	var key: String = "%d,%d" % [int(gate.x * 10.0), int(gate.y * 10.0)]
	if not _route_cache.has(key):
		_route_cache[key] = roads.route_from_entry(gate)
	return _route_cache[key]


func _arrive_path(b: Building, stall: int) -> PackedVector2Array:
	var road: PackedVector2Array = RoadNetwork.offset_right(_route(b), RoadNetwork.LANE_OFFSET)
	var inner: PackedVector2Array = ParkingLot.inner_path(b, stall)
	var out: PackedVector2Array = road.duplicate()
	out.append_array(inner)
	return out


func _leave_path(b: Building, stall: int) -> PackedVector2Array:
	var inner: PackedVector2Array = ParkingLot.inner_path(b, stall)
	inner.reverse()
	var road: PackedVector2Array = RoadNetwork.offset_right(roads.route_to_exit(ParkingLot.gate_world(b)), RoadNetwork.LANE_OFFSET)
	inner.append_array(road)
	return inner


## Point sur l'axe le plus proche (annule le décalage de voie).
func _unoffset(p: Vector2) -> Vector2:
	return roads.nearest_on_road(p)[0]


static func _cumulate(pts: PackedVector2Array) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var acc: float = 0.0
	for i: int in pts.size():
		if i > 0:
			acc += pts[i - 1].distance_to(pts[i])
		out.append(acc)
	return out


## Raccourcit la polyligne de `d` m à son extrémité.
static func _trim_end(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out: PackedVector2Array = pts.duplicate()
	var left: float = d
	while out.size() >= 2 and left > 0.0:
		var n: int = out.size()
		var seg: float = out[n - 2].distance_to(out[n - 1])
		if seg > left:
			out[n - 1] = out[n - 1].move_toward(out[n - 2], left)
			left = 0.0
		else:
			out.remove_at(n - 1)
			left -= seg
	return out
