class_name ResortSim
extends RefCounted
## Façade de la vie de la station (simulation pure, pas fixe, aléatoire via SimRng) :
## horloge (GameClock), économie (Economy), visiteurs et skieurs (ResortSkier), satisfaction.
##
## Utilisation : `setup(ski_area, village_totals)` puis `step(dt)` à chaque image avec
## dt = delta réel × vitesse du jeu (0..3). Le rendu lit `skiers` et interpole avec `interp_alpha()`.
##
## Temps : voir GameClock (1 s de simulation = 85 s d'horloge ; journée de ski = 6 min réelles à ×1).
## Les skieurs se déplacent à des vitesses « visuelles » en secondes de simulation (marche 5 m/s,
## ski 9 à 19 m/s) ; la montée dure ride_seconds() × RIDE_TIME_FACTOR (le trajet réel d'un télésiège
## dépasserait la journée compressée). Pendant la montée, le skieur simulé est masqué : LiftView anime
## déjà des skieurs sur les agrès.
##
## Foule : au plus MAX_SKIERS skieurs simulés ; au-delà, chacun représente `weight` visiteurs
## (files, recettes et statistiques comptent les visiteurs réels).
##
## Fréquentation (visiteurs par jour, chiffres ronds) : 20 + 60 par piste verte/bleue reliée,
## 50 par rouge, 40 par noire, 30 par remontée utile, + attractivité du village ; × satisfaction
## (0,6 à 1,4) × prix (prix conseillé / prix, borné 0,4..1,3) ; plafonnée par la billetterie et
## l'accès (parking × 2,5 + lits).
##
## Tourisme (fin de journée) : nuitées = 40 % des visiteurs dans la limite des lits, payées au prix moyen
## des lits (Village.totals().lodging_revenue / beds) ; loisirs = 50 % des visiteurs dans la limite de
## leisure_capacity, payés au prix moyen des loisirs ; poste « leisure » du bilan. Les loisirs et le décor
## ajoutent aussi une raison de satisfaction (≤ +15) et leur attractivité attire des visiteurs.

signal money_changed(amount: int)
signal money_gained(amount: int, world_pos: Vector3, kind: String)
signal day_started(day: int)
signal lifts_opened(day: int)
signal lifts_closed(day: int)
## Bilan de la journée qui s'achève (clés : voir Economy.current_report).
signal day_ended(report: Dictionary)

const FIXED_DT: float = 0.1             ## pas fixe (s de simulation)
const FIXED_US: int = 100000            ## même pas en microsecondes : cumul entier, donc exact
const MAX_SKIERS: int = 150             ## plafond de skieurs simulés (mobile)
const CROWD_TARGET: float = 130.0       ## au-delà de ~130 visiteurs/jour, un skieur en représente plusieurs
const WALK_SPEED: float = 5.0
const WALK_SOFT_FROM: float = 150.0     ## étape 15 : au-delà, la marche depuis le front de neige pèse moins…
const WALK_SOFT: float = 0.6            ## … (×0,6) dans le choix de la remontée
const QUEUE_SHUFFLE_SPEED: float = 2.5
const SKI_SPEED: Array[float] = [9.0, 14.0, 19.0]          ## par niveau
const DIFF_SPEED: Array[float] = [0.85, 1.0, 1.12, 1.2]    ## par difficulté de piste
const RIDE_TIME_FACTOR: float = 0.12
const MIN_RIDE: float = 8.0
const LUNCH_MINUTES: float = 30.0
## Débit catalogue (personnes/heure) ÷ 360 = personnes par seconde de simulation : un téléski
## (900 p/h) embarque 2,5 personnes/s, un télésiège (1800 p/h) 5/s. Avec des tours de 1 à 3 min,
## un téléski sature vers 150 à 400 skieurs selon la longueur des pistes qu'il dessert.
const BOARD_RATE_DIVISOR: float = 360.0
const QUEUE_START: float = 2.0          ## tête de file : 2 m en amont de la poulie aval…
const QUEUE_SIDE: float = 2.4           ## … et 2,4 m à côté de la ligne montante (hors du quai)
const QUEUE_SPACING: float = 2.5          ## skis de 1,7 m affichés à ×1,4 : pas de chevauchement
const QUEUE_ROW_LEN: int = 7            ## rangées par couloir de file (serpentin), avant la piste d'arrivée
const QUEUE_LANE_GAP: float = 3.0
const ARRIVAL_END: float = 780.0        ## plus d'arrivées après 13 h
const ARRIVAL_PEAK: float = 560.0       ## pic des arrivées à 9 h 20
const DEMAND_BASE: float = 20.0
const PISTE_DEMAND: Array[float] = [60.0, 60.0, 50.0, 40.0]
const LIFT_DEMAND: float = 30.0
const BASE_SATISFACTION: int = 60
const WAIT_LIMIT_MIN: float = 10.0      ## au-delà de 10 min d'attente, les skieurs râlent
const ABANDON_MIN: float = 25.0         ## au-delà de 25 min en file, le client abandonne (étape 11)
const LEVEL_SHARE: Array[float] = [0.35, 0.45, 0.20]
const RENT_SHARE: Array[float] = [0.8, 0.35, 0.15]
const LUNCH_SHARE: float = 0.6
const LODGING_SHARE: float = 0.4        ## part des visiteurs qui dorment sur place
const LEISURE_SHARE: float = 0.5        ## part des visiteurs qui profitent des loisirs du village
const LEISURE_SAT_MAX: int = 15         ## bonus de satisfaction maximal des loisirs et du décor
## Totaux du village utilisés si le Callable est invalide ou si une clé manque.
const DEFAULT_TOTALS: Dictionary = {
	"beds": 0, "parking": 120, "ticket_capacity": 400, "food_capacity": 0, "rental_capacity": 0,
	"school_capacity": 0, "attractiveness": 0, "upkeep_per_day": 0,
	"leisure_capacity": 0, "leisure_revenue": 0, "lodging_revenue": 0, "leisure_satisfaction": 0,
	"shuttle": 0,   ## visiteurs à la journée amenés en navette (gare des navettes), sans voiture
}

var ski_area: SkiArea
var clock: GameClock
var economy: Economy
var rng: SimRng
var events: ResortEvents               ## événements et météo (étape 5)
var ops: LiftOps                       ## vent et exploitation des remontées (étape 11, lot Q)
var snow: SnowCover                    ## enneigement et canons à neige (étape 6)
var staff: ResortStaff                 ## personnel et damage de nuit (étape 6)
var season: SeasonCalendar             ## dates, vacances, bilan de saison (étape 6)
var hotel: Hospitality                 ## hébergements, prix des nuits, marketing (étape 8)
var groom: PisteGrooming = PisteGrooming.new()   ## qualité de neige et damage du soir (étape 11)
var city: CitySim = CitySim.new()      ## ville vivante : population, emplois, besoins, quartiers (étape 12)
var transport: StationTransport = StationTransport.new()   ## gare, navettes, part modale, aéroport (étape 15)
## Étape 13 : raisons de satisfaction des activités (secours en hélicoptère…) : Callable() -> Array.
var activity_reasons: Callable = Callable()
var _city_snap: Dictionary = {}
var _city_key: String = ""
## Village du joueur (facultatif) : branché, il active l'occupation par hébergement, le prix des repas
## selon les restaurants et la dépense selon la satisfaction. Sans village : modèle agrégé d'avant.
var village: Village = null
var _meal_price: float = float(Economy.MEAL_PRICE)
var _spend: float = 1.0                 ## multiplicateur de dépense aux restaurants et loisirs
## Secteurs du domaine (facultatif) : situe le bas de chaque piste pour l'enneigement (sinon Front de neige).
var domain: Domain
var _closed: Dictionary = {}            ## piste_id -> true : piste fermée faute de neige
var _piste_low: Dictionary = {}         ## piste_id -> Vector2(secteur, altitude affichée du point le plus bas)
var skiers: Array[ResortSkier] = []
## Embranchements : id de piste → Array[Piste] des pistes qui s'en détachent (graphe recalculé).
var _branches: Dictionary = {}
var queues: Dictionary = {}             ## lift_id (int) -> Array[int] des slots en file, tête en premier

var _village_totals: Callable = Callable()
var _totals: Dictionary = DEFAULT_TOTALS.duplicate()
var _acc_us: int = 0                    ## temps en attente d'un pas, en microsecondes
var _arrival_acc: float = 0.0
var _board_acc: Dictionary = {}         ## lift_id -> personnes « en avance » à l'embarquement
var _demand: float = 0.0
var _demand_timer: float = 0.0
var _today: Dictionary = {}
var _topo_dirty: bool = true
var _from_lift: Dictionary = {}         ## lift_id -> Array[Piste] partant de sa gare amont
var _piste_cum: Dictionary = {}         ## piste_id -> PackedFloat32Array (abscisse xz cumulée)
## Accès de chaque remontée depuis le front de neige (étape 15) : lift_id -> {t (s), via (id de la 1re remontée),
## mode ("walk", "bus", "piste"), dist (m)}. Recalculé avec la topologie.
var _access: Dictionary = {}
var _pick_mode: String = "walk"         ## mode d'accès du dernier choix (_pick_lift)


func _init() -> void:
	clock = GameClock.new()
	economy = Economy.new()
	rng = SimRng.new(1)
	events = ResortEvents.new(1)
	ops = LiftOps.new(1)
	snow = SnowCover.new()
	staff = ResortStaff.new(1)
	season = SeasonCalendar.new()
	hotel = Hospitality.new()
	clock.day_started.connect(_on_day_started)
	clock.lifts_opened.connect(_on_lifts_opened)
	clock.lifts_closed.connect(_on_lifts_closed)
	clock.day_ended.connect(_on_day_ended)
	# Méthodes et non lambdas : une lambda qui capture self créerait un cycle de références.
	economy.money_changed.connect(_on_money_changed)
	economy.money_gained.connect(_on_money_gained)
	_reset_today()


## Branche la simulation sur le domaine skiable et les totaux du village (Callable sans argument
## qui renvoie le Dictionary de VillageSim.totals()).
func setup(area: SkiArea, village_totals: Callable, seed_value: int = 1) -> void:
	ski_area = area
	_village_totals = village_totals
	rng = SimRng.new(seed_value)
	events = ResortEvents.new(seed_value)
	ops = LiftOps.new(seed_value)
	staff = ResortStaff.new(seed_value)
	for sig: Signal in [area.piste_added, area.piste_removed, area.lift_added, area.lift_removed]:
		sig.connect(_mark_topology_dirty.unbind(1))
	_topo_dirty = true
	_refresh_totals()


# ---------------------------------------------------------------------------------------------
# Pas de simulation
# ---------------------------------------------------------------------------------------------

## Avance la simulation de `dt` secondes de simulation (délai réel × vitesse du jeu), par pas fixes.
func step(dt: float) -> void:
	if ski_area == null or dt <= 0.0:
		return
	_acc_us += int(round(dt * 1000000.0))
	while _acc_us >= FIXED_US:
		_acc_us -= FIXED_US
		_tick(FIXED_DT)


## Fraction du pas en cours (0..1) pour interpoler entre prev_pos et pos.
func interp_alpha() -> float:
	return clampf(float(_acc_us) / float(FIXED_US), 0.0, 1.0)


func _tick(dt: float) -> void:
	if _topo_dirty:
		_refresh_topology()
	for sk: ResortSkier in skiers:
		sk.prev_pos = sk.pos
	clock.step(dt)
	if clock.is_night():
		return
	_demand_timer -= dt
	if _demand_timer <= 0.0:
		_demand_timer = 1.0
		_refresh_totals()
		_demand = _raw_demand()
		if village != null:
			_spend = spend_factor(satisfaction())
		if clock.is_open():
			_lift_ops_second()
	_spawn(dt)
	if clock.is_open():
		_board(dt)
	_update_queues(dt)
	for sk: ResortSkier in skiers:
		match sk.state:
			ResortSkier.State.WALK:
				_update_walk(sk, dt)
			ResortSkier.State.RIDE:
				_update_ride(sk, dt)
			ResortSkier.State.SKI:
				_update_ski(sk, dt)
			ResortSkier.State.LUNCH:
				sk.timer -= dt
				if sk.timer <= 0.0:
					_next_activity(sk)


# ---------------------------------------------------------------------------------------------
# Arrivées
# ---------------------------------------------------------------------------------------------

## Profil des arrivées (par minute d'horloge, intégrale 1 sur 8 h → 13 h, pic à 9 h 20).
static func arrival_profile(m: float) -> float:
	var h: float = 2.0 / (ARRIVAL_END - GameClock.DAY_START)
	if m < GameClock.DAY_START or m >= ARRIVAL_END:
		return 0.0
	if m < ARRIVAL_PEAK:
		return h * (m - GameClock.DAY_START) / (ARRIVAL_PEAK - GameClock.DAY_START)
	return h * (ARRIVAL_END - m) / (ARRIVAL_END - ARRIVAL_PEAK)


func _spawn(dt: float) -> void:
	if _demand <= 0.0:
		return
	_arrival_acc += _demand * arrival_profile(clock.minutes) * GameClock.clock_minutes(dt)
	var w: float = maxf(1.0, minf(_demand, _access_cap()) / CROWD_TARGET)
	while _arrival_acc >= w:
		_arrival_acc -= w
		var sold: float = float(_today["visitors"])
		if sold + w > float(_totals["ticket_capacity"]) + 0.01:
			_today["turned_ticket"] = float(_today["turned_ticket"]) + w
			continue
		if sold + w > _access_cap() + 0.01:
			_today["turned_parking"] = float(_today["turned_parking"]) + w
			continue
		_spawn_one(w)


func _access_cap() -> float:
	return float(_totals["parking"]) * 2.5 + float(_totals["beds"]) + float(_totals["shuttle"]) + transport.access_bonus(clock.day) \
			+ float(transport.roads.size() * StationTransport.PARKING_CARS) * 2.5


func _spawn_one(w: float) -> void:
	var sk: ResortSkier = _free_skier()
	var lv_roll: float = rng.next_float()
	var share_beg: float = LEVEL_SHARE[0] + (0.1 if float(_totals["school_capacity"]) > 0.0 else 0.0)
	var level: int = ResortSkier.Level.BEGINNER
	if lv_roll >= share_beg:
		level = ResortSkier.Level.INTERMEDIATE if lv_roll < share_beg + LEVEL_SHARE[1] else ResortSkier.Level.EXPERT
	var pos: Vector3 = _arrival_point()
	var lift: Lift = _pick_lift(pos, level)
	if lift == null:
		# Rien à skier à son niveau : il repart sans acheter de forfait (déception comptée).
		_today["turned_back"] = float(_today["turned_back"]) + w
		return
	if sk == null:
		# Foule au-delà du plafond mobile : visiteur agrégé (payé et compté, non dessiné).
		_pay_arrival(w, level, pos)
		return
	sk.state = ResortSkier.State.WALK
	sk.level = level
	sk.weight = w
	sk.jacket = rng.range_int(0, ResortSkier.JACKET_COUNT - 1)
	sk.helmet = rng.next_float()
	sk.pos = pos
	sk.prev_pos = pos
	sk.dir = Vector3.FORWARD
	sk.lean = 0.0
	sk.anim = rng.next_float()
	sk.runs = 0
	sk.ate = false
	sk.ride_down = false
	sk.leave_minute = rng.range_float(870.0, 990.0) if level == ResortSkier.Level.BEGINNER else rng.range_float(930.0, 1015.0)
	sk.wants_lunch = rng.next_float() < LUNCH_SHARE
	sk.lunch_minute = rng.range_float(690.0, 810.0)
	_pay_arrival(w, level, pos)
	_board_bus(sk, lift)
	_go_queue(sk, lift)


## Forfait (+ location éventuelle), encaissé à l'arrivée au front de neige.
func _pay_arrival(w: float, level: int, pos: Vector3) -> void:
	_today["visitors"] = float(_today["visitors"]) + w
	var total: int = int(round(float(economy.ticket_price) * w))
	economy.earn("tickets", total, pos, "", false)
	if rng.next_float() < RENT_SHARE[level]:
		_today["rental_wanted"] = float(_today["rental_wanted"]) + w
		if float(_today["rentals"]) + w <= float(_totals["rental_capacity"]) + 0.01:
			_today["rentals"] = float(_today["rentals"]) + w
			var r: int = int(round(float(Economy.RENTAL_PRICE) * w))
			economy.earn("rental", r, pos, "", false)
			total += r
		else:
			_today["rental_refused"] = float(_today["rental_refused"]) + w
	economy.money_gained.emit(total, pos, "ticket")


func _free_skier() -> ResortSkier:
	for sk: ResortSkier in skiers:
		if sk.state == ResortSkier.State.OFFSITE or sk.state == ResortSkier.State.GONE:
			return sk
	if skiers.size() < MAX_SKIERS:
		var sk: ResortSkier = ResortSkier.new()
		sk.slot = skiers.size()
		skiers.append(sk)
		return sk
	return null


## Point du front de neige (bord du village côté montagne), un peu au hasard.
func _front_point() -> Vector3:
	var r: Rect2 = ski_area.heightfield.village_rect()
	var x: float = r.get_center().x + rng.range_float(-0.35, 0.35) * r.size.x
	var z: float = r.position.y + rng.range_float(4.0, 22.0)
	return Vector3(x, ski_area.heightfield.height_at(x, z), z)


## Centre du front de neige (restaurants, hébergement, guichets) pour les « +N » groupés.
func village_point() -> Vector3:
	var r: Rect2 = ski_area.heightfield.village_rect()
	var c: Vector2 = Vector2(r.get_center().x, r.position.y + 12.0)
	return Vector3(c.x, ski_area.heightfield.height_at(c.x, c.y), c.y)


# ---------------------------------------------------------------------------------------------
# Choix et déplacements
# ---------------------------------------------------------------------------------------------

static func level_allows(level: int, difficulty: int) -> bool:
	return level != ResortSkier.Level.BEGINNER or difficulty <= Piste.Difficulty.BLUE


static func _piste_weight(level: int, difficulty: int) -> float:
	match level:
		ResortSkier.Level.BEGINNER:
			return [3.0, 1.0, 0.0, 0.0][difficulty]
		ResortSkier.Level.INTERMEDIATE:
			return [1.0, 3.0, 2.0, 0.3][difficulty]
	return [0.3, 1.0, 3.0, 3.0][difficulty]


## Poids de choix d'une piste : niveau du skieur × attrait de sa neige (étape 11).
func _piste_appeal(level: int, p: Piste) -> float:
	return _piste_weight(level, p.difficulty) * PisteGrooming.appeal(groom.quality_of(p.id))


## Pistes praticables à ce niveau au départ de la gare amont de `l`.
func pistes_for(l: Lift, level: int) -> Array[Piste]:
	var out: Array[Piste] = []
	for p: Piste in _from_lift.get(l.id, []):
		if level_allows(level, p.difficulty) and not _closed.has(p.id):
			out.append(p)
	return out


## Remontée la plus intéressante depuis `from` : marche + attente estimée + un peu de hasard.
func _pick_lift(from: Vector3, level: int, exclude_id: int = -1) -> Lift:
	if _topo_dirty:
		_refresh_topology()
	var best: Lift = null
	var best_score: float = INF
	var best_mode: String = "walk"
	var at_front: bool = _near_front(from)
	for l: Lift in ski_area.lifts:
		if pistes_for(l, level).is_empty() or l.id == exclude_id or ops.is_closed(l, clock.minutes):
			continue
		var d: float = Vector2(from.x - l.bottom.x, from.z - l.bottom.z).length()
		var t: float = d / WALK_SPEED
		var mode: String = "walk"
		var target: Lift = l
		if at_front and _access.has(l.id):
			# Étape 15 : depuis le front de neige, l'accès compte (skibus, piste depuis une autre remontée).
			var a: Dictionary = _access[l.id]
			if float(a["t"]) < t:
				t = float(a["t"])
				mode = String(a["mode"])
				target = ski_area.get_lift(int(a["via"]))
				if target == null or ops.is_closed(target, clock.minutes):
					target = l
		var score: float = t + _queue_wait_sim(l) + rng.range_float(0.0, 12.0)
		if score < best_score:
			best_score = score
			best = target
			best_mode = mode
	_pick_mode = best_mode
	return best


## Près du front de neige (arrivée, retour du repas) : l'accès précalculé s'applique.
func _near_front(p: Vector3) -> bool:
	var r: Rect2 = ski_area.heightfield.village_rect()
	return Vector2(p.x, p.z).distance_to(Vector2(r.get_center().x, r.position.y + 12.0)) < r.size.x * 0.5 + 40.0


## Point d'arrivée d'un visiteur : front de neige, ou parking d'une remontée reliée par la route.
func _arrival_point() -> Vector3:
	if transport.roads.is_empty():
		return _front_point()
	var lifts: Array[Lift] = []
	for id: int in transport.roads:
		var l: Lift = ski_area.get_lift(id)
		if l != null:
			lifts.append(l)
	var total: float = 1.0 + StationTransport.ROAD_ARRIVALS * float(lifts.size())
	var roll: float = rng.next_float() * total
	if roll < 1.0 or lifts.is_empty():
		return _front_point()
	var pick: Lift = lifts[mini(lifts.size() - 1, int((roll - 1.0) / StationTransport.ROAD_ARRIVALS))]
	return parking_point(pick)


## Parking au bout de la route d'accès d'une remontée (35 m en aval de la gare, vers le village).
func parking_point(l: Lift) -> Vector3:
	var to: Vector2 = Vector2(village_point().x - l.bottom.x, village_point().z - l.bottom.z)
	var p: Vector2 = Vector2(l.bottom.x, l.bottom.z) + (to.normalized() * 35.0 if to.length() > 1.0 else Vector2(0, 35))
	return Vector3(p.x, ski_area.heightfield.height_at(p.x, p.y), p.y)


## Skibus : le skieur monte au front de neige et descend à l'arrêt de sa remontée.
func _board_bus(sk: ResortSkier, l: Lift) -> void:
	if _pick_mode != "bus":
		return
	var stop: Vector3 = parking_point(l)
	sk.pos = stop
	sk.prev_pos = stop


## Accès depuis le front de neige : marche, skibus (remontées éloignées), ou une autre remontée dont une piste
## arrive en bas de celle-ci (traversées entre secteurs).
func _refresh_access() -> void:
	_access.clear()
	if ski_area == null:
		return
	var f: Vector3 = village_point()
	for l: Lift in ski_area.lifts:
		var d: float = Vector2(f.x - l.bottom.x, f.z - l.bottom.z).length()
		# Marche adoucie au-delà de 150 m : un secteur un peu plus loin mais sans file reste tentant.
		var tw: float = d / WALK_SPEED if d <= WALK_SOFT_FROM else (WALK_SOFT_FROM + (d - WALK_SOFT_FROM) * WALK_SOFT) / WALK_SPEED
		var a: Dictionary = {"t": tw, "via": l.id, "mode": "walk", "dist": d}
		if transport.skibus > 0 and d >= StationTransport.SKIBUS_MIN_M:
			var tb: float = StationTransport.SKIBUS_WAIT_S[transport.skibus] + d / StationTransport.SKIBUS_SPEED
			if tb < float(a["t"]):
				a["t"] = tb
				a["mode"] = "bus"
		if transport.roads.has(l.id) and String(a["mode"]) == "walk":
			a["mode"] = "road"
		_access[l.id] = a
	# Pistes qui finissent en bas d'une autre remontée : l'accès passe par la première (3 relaxations).
	for pass_i: int in 3:
		for l2: Lift in ski_area.lifts:
			for p: Piste in _from_lift.get(l2.id, []):
				var e: Vector3 = p.finish()
				for l3: Lift in ski_area.lifts:
					if l3.id == l2.id or Vector2(e.x - l3.bottom.x, e.z - l3.bottom.z).length() > 80.0:
						continue
					var a2: Dictionary = _access[l2.id]
					var t2: float = float(a2["t"]) + ride_time(l2) + p.length / SKI_SPEED[1] + 30.0
					if t2 < float((_access[l3.id] as Dictionary)["t"]):
						_access[l3.id] = {"t": t2, "via": int(a2["via"]) if String(a2["mode"]) != "bus" else l2.id,
							"mode": "piste" if String(a2["mode"]) != "bus" else "bus", "dist": float((_access[l3.id] as Dictionary)["dist"]),
							"from": l2.name}


## Accès d'une remontée (fiche, panneau) : mode, minutes affichées, distance, route, passages du jour.
func lift_access_info(lift_id: int) -> Dictionary:
	if _topo_dirty:
		_refresh_topology()
	var l: Lift = ski_area.get_lift(lift_id) if ski_area != null else null
	if l == null or not _access.has(lift_id):
		return {}
	var a: Dictionary = _access[lift_id]
	var rides: Dictionary = _today.get("rides", {})
	var total: float = 0.0
	for k: Variant in rides:
		total += float(rides[k])
	var mine: float = float(rides.get(str(lift_id), 0.0))
	var dist: float = float(a["dist"])
	var mode: String = String(a["mode"])
	var minutes: int = int(round(dist / 70.0))   # à pied, ~4 km/h
	var text: String = "À pied depuis le front de neige : %d min" % maxi(1, minutes)
	match mode:
		"bus":
			minutes = int(round(30.0 / float(StationTransport.SKIBUS_PER_HOUR[transport.skibus]) + dist / 350.0))
			text = "Skibus depuis le front de neige : %d min" % maxi(1, minutes)
		"piste":
			text = "Par les pistes depuis %s" % String(a.get("from", "une autre remontée"))
		"road":
			text = "À pied : %d min, ou en voiture jusqu'au parking" % maxi(1, minutes)
	if transport.has_road(lift_id) and mode != "road":
		text += " · parking au pied"
	var road_len: float = road_length(l)
	return {"mode": mode, "text": text, "dist": dist, "road": transport.has_road(lift_id),
		"road_cost": StationTransport.road_cost(road_len), "road_len": road_len,
		"can_afford": economy.money >= StationTransport.road_cost(road_len),
		"rides": int(round(mine)), "share": mine / maxf(1.0, total), "far": dist >= StationTransport.SKIBUS_MIN_M}


## Longueur de la route à construire depuis le réseau du village jusqu'au parking d'une remontée.
func road_length(l: Lift) -> float:
	var p: Vector3 = parking_point(l)
	var best: float = Vector2(p.x - village_point().x, p.z - village_point().z).length()
	if village != null and village.roads != null:
		best = minf(best, village.roads.distance_to_road(Vector2(p.x, p.z)))
	return best


func _go_queue(sk: ResortSkier, l: Lift) -> void:
	sk.lift_id = l.id
	sk.goal = ResortSkier.Goal.QUEUE
	sk.target = queue_slot(l, (queues.get(l.id, []) as Array).size())
	sk.state = ResortSkier.State.WALK


func _go_village(sk: ResortSkier, goal: int) -> void:
	sk.goal = goal
	sk.target = _front_point()
	sk.state = ResortSkier.State.WALK


## Après une descente ou un repas : repas, départ ou nouvelle remontée.
func _next_activity(sk: ResortSkier) -> void:
	if clock.phase == GameClock.Phase.CLOSING or clock.minutes >= sk.leave_minute:
		_go_village(sk, ResortSkier.Goal.LEAVE)
		return
	if sk.wants_lunch and not sk.ate and clock.minutes >= sk.lunch_minute and sk.state != ResortSkier.State.LUNCH:
		_go_village(sk, ResortSkier.Goal.LUNCH)
		return
	var l: Lift = _pick_lift(sk.pos, sk.level)
	if l == null:
		_go_village(sk, ResortSkier.Goal.LEAVE)
		return
	_board_bus(sk, l)
	_go_queue(sk, l)


func _update_walk(sk: ResortSkier, dt: float) -> void:
	var to: Vector2 = Vector2(sk.target.x - sk.pos.x, sk.target.z - sk.pos.z)
	var dist: float = to.length()
	var stride: float = WALK_SPEED * dt
	if dist > 0.01:
		sk.dir = Vector3(to.x / dist, 0.0, to.y / dist)
	sk.anim = fmod(sk.anim + minf(stride, dist) / 1.6, 1.0)
	sk.lean = 0.0
	if dist > stride:
		var nxz: Vector2 = Vector2(sk.pos.x, sk.pos.z) + to / dist * stride
		sk.pos = Vector3(nxz.x, ski_area.heightfield.height_at(nxz.x, nxz.y), nxz.y)
		return
	sk.pos = sk.target
	match sk.goal:
		ResortSkier.Goal.QUEUE:
			var l: Lift = ski_area.get_lift(sk.lift_id)
			if l == null or clock.phase == GameClock.Phase.CLOSING:
				_go_village(sk, ResortSkier.Goal.LEAVE)
				return
			if not queues.has(l.id):
				queues[l.id] = [] as Array[int]
			(queues[l.id] as Array).append(sk.slot)
			sk.state = ResortSkier.State.QUEUE
			sk.queue_since = maxf(clock.minutes, GameClock.OPEN)
		ResortSkier.Goal.LUNCH:
			sk.ate = true
			sk.state = ResortSkier.State.LUNCH
			sk.timer = GameClock.sim_seconds(LUNCH_MINUTES)
			_today["lunch_wanted"] = float(_today["lunch_wanted"]) + sk.weight
			if float(_today["meals"]) + sk.weight <= float(_totals["food_capacity"]) + 0.01:
				_today["meals"] = float(_today["meals"]) + sk.weight
				economy.earn("food", int(round(_meal_price * _spend * sk.weight)), sk.pos)
			else:
				_today["meals_refused"] = float(_today["meals_refused"]) + sk.weight
				sk.timer = 0.0
		_:
			sk.state = ResortSkier.State.GONE


## Position du rang `index` dans la file de `l`. Tête de file juste à côté du point d'embarquement
## (côté ligne montante, même convention que LiftView), puis la file s'étire perpendiculairement à la
## ligne, deux de front, en serpentin vers l'amont (couloirs de QUEUE_ROW_LEN rangs).
func queue_slot(l: Lift, index: int) -> Vector3:
	var d: Vector2 = Vector2(l.top.x - l.bottom.x, l.top.z - l.bottom.z).normalized()
	var side: Vector2 = Vector2(-d.y, d.x)
	var row: int = index / 2
	var col: int = index % 2
	var lane_i: int = row / QUEUE_ROW_LEN
	var rr: int = row % QUEUE_ROW_LEN
	if lane_i % 2 == 1:
		rr = QUEUE_ROW_LEN - 1 - rr
	# Écart de la voie montante (rayon de poulie, comme LiftView.offset_of) ; gares couvertes : file à côté.
	var lane: Dictionary = {Lift.Kind.CHAIR: 3.0, Lift.Kind.CARPET: 1.2, Lift.Kind.GONDOLA: 5.6, Lift.Kind.CABLE_CAR: 7.4}
	var base_side: float = float(lane.get(l.kind, 2.0)) + QUEUE_SIDE
	var xz: Vector2 = Vector2(l.bottom.x, l.bottom.z) \
			+ side * (base_side + float(rr) * QUEUE_SPACING) \
			+ d * (QUEUE_START + float(lane_i) * QUEUE_LANE_GAP + (float(col) - 0.5) * 1.2)
	return Vector3(xz.x, ski_area.heightfield.height_at(xz.x, xz.y), xz.y)


## Direction du regard au rang `index` : vers la tête de file.
func queue_facing(l: Lift, index: int) -> Vector3:
	var d: Vector2 = Vector2(l.top.x - l.bottom.x, l.top.z - l.bottom.z).normalized()
	var side: Vector3 = Vector3(-d.y, 0.0, d.x)
	if index < 2:
		return Vector3(d.x, 0.0, d.y)
	var lane_i: int = (index / 2) / QUEUE_ROW_LEN
	return -side if lane_i % 2 == 0 else side


func _update_queues(dt: float) -> void:
	for lid: int in queues:
		var l: Lift = ski_area.get_lift(lid)
		if l == null:
			continue
		var q: Array = queues[lid]
		for i: int in q.size():
			var sk: ResortSkier = skiers[int(q[i])]
			var slot_pos: Vector3 = queue_slot(l, i)
			var to: Vector3 = slot_pos - sk.pos
			var step_len: float = QUEUE_SHUFFLE_SPEED * dt
			if to.length() > step_len:
				sk.pos += to.normalized() * step_len
				sk.anim = fmod(sk.anim + step_len / 1.6, 1.0)
			else:
				sk.pos = slot_pos
			sk.dir = queue_facing(l, i)
			sk.lean = 0.0


func _board(dt: float) -> void:
	for l: Lift in ski_area.lifts:
		var q: Array = queues.get(l.id, [])
		var acc: float = float(_board_acc.get(l.id, 0.0)) + l.capacity() * ops.throughput_factor(l, clock.minutes) / BOARD_RATE_DIVISOR * dt
		while not q.is_empty() and acc >= skiers[int(q[0])].weight:
			var sk: ResortSkier = skiers[int(q.pop_front())]
			acc -= sk.weight
			var key: String = str(l.id)
			var waits: Dictionary = _today["wait_sum"]
			var counts: Dictionary = _today["wait_n"]
			waits[key] = float(waits.get(key, 0.0)) + maxf(0.0, clock.minutes - sk.queue_since) * sk.weight
			counts[key] = float(counts.get(key, 0.0)) + sk.weight
			var rides: Dictionary = _today["rides"]
			rides[key] = float(rides.get(key, 0.0)) + sk.weight
			sk.state = ResortSkier.State.RIDE
			sk.ride_down = false
			sk.timer = ride_time(l)
			sk.pos = l.bottom
		if q.is_empty():
			acc = minf(acc, 1.0)   # pas de « crédit » d'embarquement accumulé quand la file est vide
		_board_acc[l.id] = acc


## Durée de la montée en secondes de simulation.
static func ride_time(l: Lift) -> float:
	return maxf(MIN_RIDE, l.ride_seconds() * RIDE_TIME_FACTOR)


func _update_ride(sk: ResortSkier, dt: float) -> void:
	sk.timer -= dt
	if sk.timer > 0.0:
		return
	var l: Lift = ski_area.get_lift(sk.lift_id)
	if l == null:
		_go_village(sk, ResortSkier.Goal.LEAVE)
		return
	if sk.ride_down:
		# Redescendu par la remontée, déçu : il rentre.
		sk.pos = _beside(l.bottom, l)
		sk.prev_pos = sk.pos
		_go_village(sk, ResortSkier.Goal.LEAVE)
		return
	var choices: Array[Piste] = pistes_for(l, sk.level)
	if choices.is_empty():
		var key: String = str(l.id)
		var stranded: Dictionary = _today["stranded"]
		stranded[key] = float(stranded.get(key, 0.0)) + sk.weight
		sk.ride_down = true
		sk.timer = ride_time(l)
		return
	var total: float = 0.0
	for p: Piste in choices:
		total += _piste_appeal(sk.level, p)
	var pick: float = rng.next_float() * total
	var chosen: Piste = choices[choices.size() - 1]
	for p: Piste in choices:
		pick -= _piste_appeal(sk.level, p)
		if pick < 0.0:
			chosen = p
			break
	_start_run(sk, chosen)


func _beside(station: Vector3, l: Lift) -> Vector3:
	var d: Vector2 = Vector2(l.top.x - l.bottom.x, l.top.z - l.bottom.z).normalized()
	var xz: Vector2 = Vector2(station.x, station.z) + Vector2(-d.y, d.x) * 8.0
	return Vector3(xz.x, ski_area.heightfield.height_at(xz.x, xz.y), xz.y)


func _start_run(sk: ResortSkier, p: Piste) -> void:
	sk.state = ResortSkier.State.SKI
	sk.piste_id = p.id
	sk.s = 0.0
	groom.wear_run(p.id, sk.weight)
	var f: float = DIFF_SPEED[p.difficulty]
	if sk.level == ResortSkier.Level.BEGINNER and p.difficulty == Piste.Difficulty.BLUE:
		f *= 0.8
	sk.speed = SKI_SPEED[sk.level] * f * rng.range_float(0.88, 1.12)
	sk.swing_amp = [2.5, 4.0, 3.5][sk.level] * rng.range_float(0.8, 1.2)
	sk.swing_len = [30.0, 24.0, 18.0][sk.level] * rng.range_float(0.85, 1.15)
	sk.swing_phase = rng.next_float()
	var max_lane: float = Piste.WIDTH * 0.5 - 2.5 - sk.swing_amp
	sk.lane = rng.range_float(-max_lane, max_lane)
	sk.pos = _piste_pose(sk, p)
	sk.prev_pos = sk.pos


func _update_ski(sk: ResortSkier, dt: float) -> void:
	var p: Piste = ski_area.get_piste(sk.piste_id)
	if p == null:
		_go_village(sk, ResortSkier.Goal.LEAVE)
		return
	var cum: PackedFloat32Array = _cum(p)
	var total: float = cum[cum.size() - 1]
	var k: int = clampi(cum.bsearch(sk.s), 1, cum.size() - 1)
	var seg: Vector3 = p.path[k] - p.path[k - 1]
	var run: float = maxf(Vector2(seg.x, seg.z).length(), 0.01)
	var slope: float = clampf(-seg.y / run, 0.0, 1.0)
	var s_before: float = sk.s
	sk.s += sk.speed * clampf(0.75 + slope * 0.8, 0.75, 1.3) * dt
	if _take_branch(sk, p, cum, s_before):
		return
	if sk.s >= total:
		sk.s = total
		sk.pos = p.finish()
		sk.runs += 1
		sk.state = ResortSkier.State.WALK   # état transitoire : _next_activity choisit la suite
		_next_activity(sk)
		return
	sk.pos = _piste_pose(sk, p)


## Embranchements (étape 8) : en passant le point de départ d'une piste qui se détache de `p`, le skieur
## la prend selon ses goûts (même tirage que le choix au sommet). Vrai s'il a changé de piste.
func _take_branch(sk: ResortSkier, p: Piste, cum: PackedFloat32Array, s_before: float) -> bool:
	if _topo_dirty:
		_refresh_topology()
	for b: Piste in _branches.get(p.id, []):
		if b.branch_at >= cum.size():
			continue
		var at: float = cum[b.branch_at]
		if at <= s_before or at > sk.s:
			continue
		if not level_allows(sk.level, b.difficulty) or _closed.has(b.id):
			continue
		var wb: float = _piste_appeal(sk.level, b)
		var ws: float = _piste_appeal(sk.level, p)
		if wb <= 0.0 or rng.next_float() * (wb + maxf(ws, 0.3)) >= wb:
			continue
		var lane: float = sk.lane
		_start_run(sk, b)
		sk.lane = clampf(lane, -Piste.WIDTH * 0.3, Piste.WIDTH * 0.3)
		return true
	return false


## Pose le skieur à l'abscisse sk.s : axe de la piste + couloir personnel + virages (sinusoïde),
## couloir ramené vers l'axe aux deux extrémités. Met à jour dir, lean et anim.
func _piste_pose(sk: ResortSkier, p: Piste) -> Vector3:
	var cum: PackedFloat32Array = _cum(p)
	var total: float = cum[cum.size() - 1]
	var k: int = clampi(cum.bsearch(sk.s), 1, cum.size() - 1)
	var s0: float = cum[k - 1]
	var seg_len: float = maxf(cum[k] - s0, 0.001)
	var f: float = clampf((sk.s - s0) / seg_len, 0.0, 1.0)
	var a: Vector3 = p.path[k - 1]
	var b: Vector3 = p.path[k]
	var c: Vector3 = a.lerp(b, f)
	var t: Vector2 = Vector2(b.x - a.x, b.z - a.z) / seg_len
	var right: Vector2 = Vector2(-t.y, t.x)
	var taper: float = clampf(minf(sk.s, total - sk.s) / 30.0, 0.25, 1.0)
	var ph: float = TAU * (sk.s / sk.swing_len + sk.swing_phase)
	var lateral: float = (sk.lane + sk.swing_amp * sin(ph)) * taper
	var dlat: float = sk.swing_amp * cos(ph) * TAU / sk.swing_len * taper
	var xz: Vector2 = Vector2(c.x, c.z) + right * lateral
	var h: Vector2 = t + right * dlat
	var dy: float = (b.y - a.y) / seg_len
	sk.dir = Vector3(h.x, dy, h.y).normalized()
	sk.lean = clampf(-sin(ph) * sk.swing_amp / 3.0, -1.0, 1.0)
	sk.anim = fmod(ph / TAU, 1.0)
	return Vector3(xz.x, ski_area.heightfield.height_at(xz.x, xz.y), xz.y)


func _cum(p: Piste) -> PackedFloat32Array:
	if not _piste_cum.has(p.id):
		var cum: PackedFloat32Array = PackedFloat32Array()
		cum.resize(p.path.size())
		var acc: float = 0.0
		cum[0] = 0.0
		for i: int in range(1, p.path.size()):
			acc += Vector2(p.path[i].x - p.path[i - 1].x, p.path[i].z - p.path[i - 1].z).length()
			cum[i] = acc
		_piste_cum[p.id] = cum
	return _piste_cum[p.id]


# ---------------------------------------------------------------------------------------------
# Événements de la journée
# ---------------------------------------------------------------------------------------------

func _on_money_changed(m: int) -> void:
	money_changed.emit(m)


func _on_money_gained(a: int, p: Vector3, k: String) -> void:
	money_gained.emit(a, p, k)


func _on_lifts_opened(d: int) -> void:
	lifts_opened.emit(d)


func _on_day_started(d: int) -> void:
	_reset_today()
	queues.clear()
	_board_acc.clear()
	_arrival_acc = 0.0
	events.start_day()
	ops.start_day(events.weather_today)
	_demand_timer = 0.0
	for sk: ResortSkier in skiers:
		sk.state = ResortSkier.State.OFFSITE
	if SeasonCalendar.index_in_season(d) == 0 and d > 1:
		snow.reset_season()   # nouvelle saison : neige de début de saison
	_refresh_topology()
	staff.roll_accident(patrollers_needed(), _steep_open_names())
	groom.night(groom_ids(), staff.grooming, events.weather_today)
	day_started.emit(d)


## 17 h : plus d'embarquement, les files se dispersent vers le village.
func _on_lifts_closed(d: int) -> void:
	for lid: int in queues:
		for slot: int in queues[lid]:
			_go_village(skiers[slot], ResortSkier.Goal.LEAVE)
	queues.clear()
	lifts_closed.emit(d)


## 17 h 30 : derniers départs, hébergement, dépenses du jour, bilan.
func _on_day_ended(d: int) -> void:
	for sk: ResortSkier in skiers:
		if sk.state != ResortSkier.State.OFFSITE:
			sk.state = ResortSkier.State.GONE
	queues.clear()
	var visitors: int = visitors_today()
	var guests: int = guests_for(visitors)
	var night: Dictionary = {}
	if village != null:
		night = hotel.simulate(lodgings(), visitors, d, true)
		guests = int(night["occupied"])
		if int(night["revenue"]) > 0:
			economy.earn("lodging", int(night["revenue"]), village_point())
	elif guests > 0:
		economy.earn("lodging", lodging_income(guests), village_point())
	var clients: int = leisure_clients_for(visitors)
	if clients > 0:
		var fun_spend: float = _spend if village != null else 1.0
		economy.earn("leisure", int(round(float(leisure_income(clients)) * fun_spend)), village_point())
	var ev_income: int = events.event_income(visitors)
	if ev_income > 0:
		economy.earn("events", ev_income, village_point())
	var cs: Dictionary = city_info()
	if int(cs.get("tax", 0)) > 0:
		economy.earn("taxes", int(cs["tax"]), village_point())   # taxe de séjour et impôts locaux (étape 12)
	var costs: Dictionary = Economy.daily_costs(ski_area, int(_totals["upkeep_per_day"]))
	# Étape 11 : le damage n'est plus un forfait par piste ; on paie les dameuses et les pistes damées
	# la nuit dernière (zones spéciales toujours comprises).
	costs["pistes"] = int(costs["pistes"]) - ski_area.pistes.size() * Economy.PISTE_GROOMING \
			+ groom.wages() + groom.last_cost
	groom.refresh_plan(groom_ids(), staff.grooming)
	costs["snow"] = snow.upkeep()
	costs["staff"] = staff.wages()
	if not night.is_empty():
		costs["hotel"] = int(night["costs"])
	costs["transport"] = transport.daily_costs() + int(transport.air.get("costs", 0))
	var access: Dictionary = _close_access(d, visitors, cs, costs)   # recette des billets encaissée avant clôture
	var sat: int = satisfaction()
	var report: Dictionary = economy.close_day(d, costs, visitors, sat, top_complaints(5))
	report["guests"] = guests
	report["leisure_clients"] = clients
	if not night.is_empty():
		report["lodging"] = night
	report["basket"] = basket(report)
	if not cs.is_empty():
		report["city"] = city.end_day(cs, float(visitors), float(guests))
		_city_key = ""
	if not access.is_empty():
		report["access"] = access
	var mk: Dictionary = hotel.marketing_info()
	report["marketing"] = {"demand_pct": mk["demand_pct"], "lodging_pct": mk["lodging_pct"]}
	hotel.end_day()
	if staff.accident != "":
		report["accident"] = staff.accident
	_add_event_report(report, events.end_day(d, visitors, ev_income, event_context()))
	# Neige de demain matin : fonte de la journée, chute annoncée pour la nuit.
	snow.advance_day(events.weather_today, events.weather_next, SeasonCalendar.month_index(d + 1))
	if SeasonCalendar.is_last_day(d):
		snow.reset_season()
		hotel.reset_stays()
	_refresh_topology()
	_add_season_report(report, d, season.record_day(d, visitors, int(report["profit"]), sat))
	day_ended.emit(report)


## Nuitées d'une journée de `visitors` visiteurs : une part dort sur place, dans la limite des lits.
func guests_for(visitors: int) -> int:
	return mini(int(_totals["beds"]), int(round(float(visitors) * LODGING_SHARE)))


## Recette de l'hébergement pour `guests` nuitées : prix moyen des lits du village (hôtels chers,
## chalets bon marché), ou Economy.NIGHT_PRICE si le village ne le fournit pas.
func lodging_income(guests: int) -> int:
	var beds: float = float(_totals["beds"])
	var full: float = float(_totals["lodging_revenue"])
	if guests <= 0:
		return 0
	if beds <= 0.0 or full <= 0.0:
		return guests * Economy.NIGHT_PRICE
	return int(round(full * float(guests) / beds))


## Clients des loisirs (patinoire, spa, boutiques…) : une part des visiteurs, dans la limite des capacités.
func leisure_clients_for(visitors: int) -> int:
	return mini(int(_totals["leisure_capacity"]), int(round(float(visitors) * LEISURE_SHARE)))


## Recette des loisirs : prix moyen pondéré par les capacités (recette pleine × taux de remplissage).
func leisure_income(clients: int) -> int:
	var cap: float = float(_totals["leisure_capacity"])
	if clients <= 0 or cap <= 0.0:
		return 0
	return int(round(float(_totals["leisure_revenue"]) * float(clients) / cap))


func _reset_today() -> void:
	_today = {
		"visitors": 0.0, "turned_ticket": 0.0, "turned_parking": 0.0, "turned_back": 0.0,
		"rental_wanted": 0.0, "rentals": 0.0, "rental_refused": 0.0,
		"lunch_wanted": 0.0, "meals": 0.0, "meals_refused": 0.0,
		"wait_sum": {}, "wait_n": {}, "stranded": {}, "abandons": {}, "rides": {},
	}


# ---------------------------------------------------------------------------------------------
# Domaine et village
# ---------------------------------------------------------------------------------------------

func _mark_topology_dirty() -> void:
	_topo_dirty = true


## Recalcule le graphe gare amont → pistes et remet sur pied les skieurs dont la piste ou la
## remontée a disparu.
func _refresh_topology() -> void:
	_topo_dirty = false
	_from_lift.clear()
	_branches.clear()
	_piste_cum.clear()
	_refresh_snow()
	for p: Piste in ski_area.pistes:
		if p.branch_of != 0 and not _branches.has(p.branch_of):
			_branches[p.branch_of] = ski_area.branches_of(p.branch_of)
		for l: Lift in ski_area.lifts_at_top(p):   # embranchements : pris en cours de descente (_take_branch)
			if not _from_lift.has(l.id):
				_from_lift[l.id] = [] as Array[Piste]
			(_from_lift[l.id] as Array[Piste]).append(p)
	var ids: Array[int] = []
	for l: Lift in ski_area.lifts:
		ids.append(l.id)
	transport.prune_roads(ids)
	_refresh_access()
	for lid: int in queues.keys():
		if ski_area.get_lift(lid) == null:
			for slot: int in queues[lid]:
				_go_village(skiers[slot], ResortSkier.Goal.LEAVE)
			queues.erase(lid)
	for sk: ResortSkier in skiers:
		if sk.state == ResortSkier.State.SKI and ski_area.get_piste(sk.piste_id) == null:
			_go_village(sk, ResortSkier.Goal.LEAVE)
		elif sk.state == ResortSkier.State.RIDE and ski_area.get_lift(sk.lift_id) == null:
			_go_village(sk, ResortSkier.Goal.LEAVE)


## Totaux du village (valeurs par défaut si le Callable est invalide ou incomplet).
func village_totals() -> Dictionary:
	return _totals.duplicate()


func _refresh_totals() -> void:
	var got: Dictionary = {}
	if _village_totals.is_valid():
		var v: Variant = _village_totals.call()
		if v is Dictionary:
			got = v
	for k: String in DEFAULT_TOTALS:
		var val: Variant = got.get(k, DEFAULT_TOTALS[k])
		_totals[k] = float(val) if (val is float or val is int) else float(DEFAULT_TOTALS[k])
	# Étape 12 : sans personnel (saisonniers mal logés), restaurants, location, école et loisirs tournent au ralenti.
	var cf: float = float(city_info().get("capacity_factor", 1.0))
	if cf < 1.0:
		for k2: String in ["food_capacity", "rental_capacity", "school_capacity", "leisure_capacity", "leisure_revenue"]:
			_totals[k2] = floorf(float(_totals[k2]) * cf)
	_refresh_meal_price()


## Pistes desservies par au moins une remontée.
func linked_pistes() -> Array[Piste]:
	if _topo_dirty:
		_refresh_topology()
	var out: Array[Piste] = []
	for p: Piste in ski_area.pistes:
		var hit: bool = false
		for lid: int in _from_lift:
			if (_from_lift[lid] as Array).has(p):
				hit = true
				break
		if hit or (p.branch_of != 0 and not ski_area.lifts_serving(p).is_empty()):
			out.append(p)
	return out


## Prix du forfait conseillé : 20 € + 5 € par piste reliée + 5 € par remontée (20..80, multiple de 5).
func suggested_ticket_price() -> int:
	if ski_area == null:
		return 20
	var raw: int = 20 + 5 * linked_pistes().size() + 5 * ski_area.lifts.size()
	return clampi(raw, 20, 80)


func _raw_demand() -> float:
	if ski_area.lifts.is_empty():
		return 0.0
	var d: float = DEMAND_BASE
	var linked: Array[Piste] = linked_pistes()
	for p: Piste in linked:
		if not _closed.has(p.id):
			d += PISTE_DEMAND[p.difficulty]
	for l: Lift in ski_area.lifts:
		if _from_lift.has(l.id):
			d += LIFT_DEMAND
	d += maxf(0.0, float(_totals["attractiveness"]))
	var cs: Dictionary = city_info()
	d += float(cs.get("attract", 0.0))   # ambiance des quartiers (étape 12)
	d += ski_area.zone_demand()   # zones spéciales (snowpark, stade)
	d += events.reputation_demand()   # renommée gagnée par les événements
	d += ResortStaff.INSTRUCTOR_DEMAND * float(staff.useful_instructors(has_school()))   # cours de ski
	d *= 0.6 + 0.8 * float(satisfaction()) / 100.0
	d *= clampf(float(suggested_ticket_price()) / float(economy.ticket_price), 0.4, 1.3)
	d *= events.demand_factor()   # météo et événement du jour
	d *= hotel.demand_factor()    # publicité et offres (étape 8)
	d *= SeasonCalendar.demand_factor(clock.day)   # vacances scolaires
	d *= float(cs.get("demand_factor", 1.0))       # palier de la ville, bouchons (étape 12)
	d *= transport.demand_factor()                 # gare, lignes du massif, aéroport (étape 15)
	return d


## Visiteurs attendus sur une journée complète aux conditions actuelles (après plafonds).
func expected_visitors() -> int:
	if ski_area == null:
		return 0
	return int(round(minf(_raw_demand(), minf(float(_totals["ticket_capacity"]), _access_cap()))))


# ---------------------------------------------------------------------------------------------
# Satisfaction
# ---------------------------------------------------------------------------------------------

## Raisons de la satisfaction, chacune explicable : {"text": String, "points": int} (négatif = plainte).
func satisfaction_reasons() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ski_area == null:
		return out
	if _topo_dirty:
		_refresh_topology()
	var visitors: float = maxf(1.0, float(_today["visitors"]))
	if ski_area.lifts.is_empty():
		out.append({"text": "Aucune remontée mécanique", "points": -40})
	else:
		var linked: Array[Piste] = linked_pistes()
		if linked.is_empty():
			out.append({"text": "Aucune piste reliée à une remontée", "points": -40})
		else:
			var colors: Dictionary = {}
			for p: Piste in linked:
				if not _closed.has(p.id):
					colors[p.difficulty] = true
			out.append({"text": "Domaine varié", "points": 5 * colors.size()})
			if not colors.has(Piste.Difficulty.GREEN) and not colors.has(Piste.Difficulty.BLUE):
				out.append({"text": "Aucune piste facile pour les débutants", "points": -15})
			elif not colors.has(Piste.Difficulty.GREEN):
				out.append({"text": "Aucune piste verte pour les débutants", "points": -8})
		for p: Piste in ski_area.pistes:
			if not linked.has(p):
				out.append({"text": "La piste %s n'est desservie par aucune remontée" % p.name, "points": -3})
		for l: Lift in ski_area.lifts:
			if not _from_lift.has(l.id) and not linked.is_empty():
				out.append({"text": "Aucune piste ne part du sommet du %s" % l.name, "points": -5})
			var wait: float = queue_wait_minutes(l.id)
			if wait > WAIT_LIMIT_MIN:
				out.append({"text": "Files d'attente trop longues au %s (%d min)" % [l.name, int(wait)],
					"points": -mini(20, 3 + int(wait - WAIT_LIMIT_MIN))})
			var gave_up: float = float((_today["abandons"] as Dictionary).get(str(l.id), 0.0))
			if gave_up / visitors > 0.02:
				out.append({"text": "Des clients abandonnent la file du %s" % l.name,
					"points": -mini(12, 2 + int(gave_up / visitors * 60.0))})
			var stuck: float = float((_today["stranded"] as Dictionary).get(str(l.id), 0.0))
			if stuck / visitors > 0.03:
				out.append({"text": "Débutants coincés au sommet du %s (pistes trop difficiles)" % l.name, "points": -6})
	if float(_totals["food_capacity"]) <= 0.0:
		out.append({"text": "Pas de restaurant", "points": -8})
	elif float(_today["meals_refused"]) > 0.15 * maxf(1.0, float(_today["lunch_wanted"])):
		out.append({"text": "Restaurants saturés", "points": -5})
	if float(_totals["rental_capacity"]) <= 0.0:
		out.append({"text": "Pas de magasin de location de skis", "points": -5})
	elif float(_today["rental_refused"]) > 0.15 * maxf(1.0, float(_today["rental_wanted"])):
		out.append({"text": "Plus de skis à louer", "points": -3})
	for zi: Dictionary in ski_area.special_zones():
		out.append({"text": "%s sur la piste %s" % [zi["name"], zi["piste_name"]], "points": int(SpecialZone.SPECS[int(zi["kind"])]["satisfaction"])})
	if float(_totals["school_capacity"]) > 0.0:
		out.append({"text": "École de ski", "points": 5})
	out.append_array(events.satisfaction_reasons())
	if ski_area != null:
		out.append_array(ops.satisfaction_reasons(ski_area.lifts))
	out.append_array(_snow_reasons())
	var fresh: bool = events.weather_today == ResortEvents.Weather.FRESH_SNOW or events.weather_today == ResortEvents.Weather.BAD
	out.append_array(staff.satisfaction_reasons(patrollers_needed(), has_school(), fresh))
	var gids: Array[int] = []
	var gnames: Dictionary = {}
	for p: Piste in linked_pistes():
		if not _closed.has(p.id):
			gids.append(p.id)
			gnames[p.id] = p.name
	out.append_array(groom.satisfaction_reasons(gids, gnames))
	var fun: int = mini(LEISURE_SAT_MAX, int(_totals["leisure_satisfaction"]))
	if fun > 0:
		out.append({"text": "Loisirs et animations au village", "points": fun})
	out.append_array(_hotel_reasons())
	var attr: float = float(_totals["attractiveness"])
	if attr >= 20.0:
		out.append({"text": "Village attrayant", "points": mini(10, int(attr / 20.0))})
	var fair: int = suggested_ticket_price()
	if float(economy.ticket_price) > float(fair) * 1.2:
		out.append({"text": "Forfait trop cher (prix conseillé : %d €)" % fair,
			"points": -mini(20, 3 + int((float(economy.ticket_price) / float(fair) - 1.2) * 40.0))})
	if float(_today["turned_parking"]) > 0.0:
		out.append({"text": "Parking plein : des visiteurs ont fait demi-tour", "points": -3})
	if float(_today["turned_ticket"]) > 0.0:
		out.append({"text": "Billetterie saturée : des visiteurs ont fait demi-tour", "points": -3})
	if activity_reasons.is_valid():
		for r: Variant in activity_reasons.call():
			out.append(r as Dictionary)
	for r: Variant in city_info().get("reasons", []):   # ville : besoins, logement, bruit, trafic (étape 12)
		out.append(r as Dictionary)
	return out


## Satisfaction 0..100 : 60 + somme des raisons. Ce n'est PAS la note de la station (les étoiles sont
## les paliers d'objectifs, Progression.tier()) : sans visiteur, elle est neutre et ne s'affiche pas.
func satisfaction() -> int:
	var total: int = BASE_SATISFACTION
	for r: Dictionary in satisfaction_reasons():
		total += int(r["points"])
	return clampi(total, 0, 100)


## Plaintes les plus pénalisantes, en phrases courtes.
func top_complaints(count: int = 3) -> Array[String]:
	var neg: Array[Dictionary] = []
	for r: Dictionary in satisfaction_reasons():
		if int(r["points"]) < 0:
			neg.append(r)
	neg.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["points"]) < int(b["points"]))
	var out: Array[String] = []
	for i: int in mini(count, neg.size()):
		out.append(String(neg[i]["text"]))
	return out


# ---------------------------------------------------------------------------------------------
# Statistiques
# ---------------------------------------------------------------------------------------------

## Visiteurs présents sur le domaine (réels, agrégés compris pour les skieurs simulés).
func present() -> int:
	var n: float = 0.0
	for sk: ResortSkier in skiers:
		if sk.is_on_site():
			n += sk.weight
	return int(round(n))


func visitors_today() -> int:
	return int(round(float(_today["visitors"])))


## Visiteurs du jour refusés faute d'accès (parkings et lits pleins) : lu par TrafficSim (file visible).
func turned_parking_today() -> float:
	return float(_today.get("turned_parking", 0.0))


## Personnes en file à la remontée (réelles).
func queue_people(lift_id: int) -> int:
	var n: float = 0.0
	for slot: int in queues.get(lift_id, []):
		n += skiers[slot].weight
	return int(round(n))


func _queue_wait_sim(l: Lift) -> float:
	var people: float = 0.0
	for slot: int in queues.get(l.id, []):
		people += skiers[slot].weight
	# Vent : débit réduit (marche lente) ; à l'arrêt, l'estimation compte un débit d'un quart.
	var f: float = maxf(0.25, ops.throughput_factor(l, clock.minutes))
	return people / (l.capacity() * f / BOARD_RATE_DIVISOR)


## Attente en minutes d'horloge : le pire entre l'attente moyenne du jour et l'attente actuelle.
func queue_wait_minutes(lift_id: int) -> float:
	var l: Lift = ski_area.get_lift(lift_id) if ski_area != null else null
	if l == null:
		return 0.0
	var now: float = GameClock.clock_minutes(_queue_wait_sim(l))
	var key: String = str(lift_id)
	var n: float = float((_today["wait_n"] as Dictionary).get(key, 0.0))
	var avg: float = float((_today["wait_sum"] as Dictionary).get(key, 0.0)) / n if n > 0.0 else 0.0
	return maxf(now, avg)


## Instantané pour l'interface. Clés : day, minutes, time, phase, present, visitors_today,
## expected_visitors, money, ticket_price, suggested_price, satisfaction, complaints,
## queues {lift_id: {name, people, wait_min}}, simulated (skieurs simulés actifs).
func stats() -> Dictionary:
	var qs: Dictionary = {}
	var active: int = 0
	for sk: ResortSkier in skiers:
		if sk.is_on_site():
			active += 1
	if ski_area != null:
		for l: Lift in ski_area.lifts:
			qs[l.id] = {"name": l.name, "people": queue_people(l.id), "wait_min": int(round(queue_wait_minutes(l.id))),
				"abandons": int(round(abandons_today(l.id)))}
	return {
		"day": clock.day, "minutes": clock.minute_of_day(), "time": clock.label(), "phase": clock.phase,
		"present": present(), "visitors_today": visitors_today(), "expected_visitors": expected_visitors(),
		"money": economy.money, "ticket_price": economy.ticket_price, "suggested_price": suggested_ticket_price(),
		"satisfaction": satisfaction(), "complaints": top_complaints(3),
		"queues": qs, "simulated": active,
	}


## Bilan de la dernière journée terminée ({} avant la première fin de journée).
func daily_report() -> Dictionary:
	return economy.last_report.duplicate(true)


## Bilan provisoire de la journée en cours.
func current_report() -> Dictionary:
	return economy.current_report(clock.day, visitors_today(), satisfaction(), top_complaints(5))


## Réglage du prix du forfait (borné 5..150 €).
func set_ticket_price(price: int) -> void:
	economy.ticket_price = price
	_demand_timer = 0.0


# ---------------------------------------------------------------------------------------------
# Vent, abandons et confort (étape 11, lot Q)
# ---------------------------------------------------------------------------------------------

## Une fois par seconde de simulation pendant l'ouverture : arrêts dus au vent, files fermées, abandons.
func _lift_ops_second() -> void:
	ops.tick(ski_area.lifts, clock.minutes, GameClock.clock_minutes(1.0))
	for lid: int in queues.keys():
		var l: Lift = ski_area.get_lift(lid)
		if l == null:
			continue
		var closed: bool = ops.is_closed(l, clock.minutes)
		var q: Array = queues[lid]
		var keep: Array[int] = []
		for slot: int in q:
			var sk: ResortSkier = skiers[slot]
			if closed or clock.minutes - sk.queue_since > ABANDON_MIN:
				if not closed:
					var ab: Dictionary = _today["abandons"]
					ab[str(lid)] = float(ab.get(str(lid), 0.0)) + sk.weight
				var other: Lift = _pick_lift(sk.pos, sk.level, lid)
				if other != null:
					_go_queue(sk, other)
				else:
					_go_village(sk, ResortSkier.Goal.LEAVE)
			else:
				keep.append(slot)
		queues[lid] = keep


## Clients (réels) qui ont abandonné la file de la remontée aujourd'hui.
func abandons_today(lift_id: int) -> float:
	return float((_today.get("abandons", {}) as Dictionary).get(str(lift_id), 0.0))


## Consigne de vent d'une remontée : vrai = « Lent ».
func set_wind_slow(lift_id: int, slow: bool) -> void:
	var l: Lift = ski_area.get_lift(lift_id) if ski_area != null else null
	if l != null:
		l.wind_slow = slow


## État d'exploitation d'une remontée pour la fiche et la pastille : file, vent, confort.
## Clés : people, wait_min, abandons, wind_kmh, status (LiftOps.Status), status_text, slow (consigne),
## slow_from / close_from (seuils km/h), comfort (LiftOps.comfort, vide sans village).
func lift_ops_info(lift_id: int) -> Dictionary:
	var l: Lift = ski_area.get_lift(lift_id) if ski_area != null else null
	if l == null:
		return {}
	var st: int = ops.status(l, clock.minutes)
	var lim: Dictionary = LiftOps.limits(l.kind)
	return {"people": queue_people(lift_id), "wait_min": queue_wait_minutes(lift_id), "abandons": int(round(abandons_today(lift_id))),
		"wind_kmh": ops.wind_at(clock.minutes), "status": st, "status_text": LiftOps.status_text(st), "slow": l.wind_slow,
		"slow_from": float(lim["slow"]), "close_from": float(lim["close"]),
		"comfort": LiftOps.comfort(l, village.buildings) if village != null else {}, "access": lift_access_info(lift_id)}


# ---------------------------------------------------------------------------------------------
# Sauvegarde
# ---------------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var sks: Array[Dictionary] = []
	for sk: ResortSkier in skiers:
		sks.append(sk.to_dict())
	var qd: Dictionary = {}
	for lid: int in queues:
		qd[str(lid)] = (queues[lid] as Array).duplicate()
	var bd: Dictionary = {}
	for lid: int in _board_acc:
		bd[str(lid)] = _board_acc[lid]
	return {
		"version": 1, "clock": clock.to_dict(), "economy": economy.to_dict(), "rng": rng.state,
		"skiers": sks, "queues": qd, "board_acc": bd, "acc_us": _acc_us, "arrival_acc": _arrival_acc,
		"demand": _demand, "demand_timer": _demand_timer, "today": _today.duplicate(true),
		"events": events.to_dict(),
		"snow": snow.to_dict(), "staff": staff.to_dict(), "season": season.to_dict(),
		"hotel": hotel.to_dict(), "groom": groom.to_dict(), "lift_ops": ops.to_dict(),
		"city": city.to_dict(),
	}.merged({} if transport.is_empty() else {"transport": transport.to_dict()})


## Recharge un état (à appeler après setup, le domaine étant déjà rechargé).
func load_dict(d: Dictionary) -> void:
	clock.load_dict(d.get("clock", {}))
	economy.load_dict(d.get("economy", {}))
	rng.state = int(d.get("rng", rng.state))
	skiers.clear()
	for sd: Variant in d.get("skiers", []):
		var sk: ResortSkier = ResortSkier.new()
		sk.slot = skiers.size()
		sk.load_dict(sd as Dictionary)
		skiers.append(sk)
	queues.clear()
	var qd: Dictionary = d.get("queues", {})
	for key: Variant in qd:
		var arr: Array[int] = []
		for v: Variant in qd[key]:
			arr.append(int(v))
		queues[int(key)] = arr
	_board_acc.clear()
	var bd: Dictionary = d.get("board_acc", {})
	for key: Variant in bd:
		_board_acc[int(key)] = float(bd[key])
	_acc_us = int(d.get("acc_us", 0))
	_arrival_acc = float(d.get("arrival_acc", 0.0))
	_demand = float(d.get("demand", 0.0))
	_demand_timer = float(d.get("demand_timer", 0.0))
	events.load_dict(d.get("events", {}) as Dictionary if d.get("events", {}) is Dictionary else {})   # facultatif (ADR-005)
	# Étape 6, facultatifs : neige de début de saison, pisteurs au nombre conseillé, saison du jour.
	snow.load_dict(d.get("snow", {}) as Dictionary if d.get("snow", {}) is Dictionary else {})
	var sd: Variant = d.get("staff", null)
	if sd is Dictionary:
		staff.load_dict(sd as Dictionary)
	elif ski_area != null:
		staff.set_patrollers(patrollers_needed())
	season.load_dict(d.get("season", {}) as Dictionary if d.get("season", {}) is Dictionary else {}, clock.day)
	hotel.load_dict(d.get("hotel", {}) as Dictionary if d.get("hotel", {}) is Dictionary else {})   # facultatif (étape 8)
	groom.load_dict(d.get("groom", {}) as Dictionary if d.get("groom", {}) is Dictionary else {})   # facultatif (étape 11)
	ops.load_dict(d.get("lift_ops", {}) as Dictionary if d.get("lift_ops", {}) is Dictionary else {})   # facultatif (étape 11)
	city.load_dict(d.get("city", {}) as Dictionary if d.get("city", {}) is Dictionary else {})   # facultatif (étape 12)
	transport.load_dict(d.get("transport", {}) as Dictionary if d.get("transport", {}) is Dictionary else {})   # facultatif (étape 15)
	_city_key = ""
	_reset_today()
	var td: Dictionary = d.get("today", {})
	for k: String in _today:
		if not td.has(k):
			continue
		if _today[k] is Dictionary:
			var inner: Dictionary = {}
			for ik: Variant in td[k]:
				inner[str(ik)] = float(td[k][ik])
			_today[k] = inner
		else:
			_today[k] = float(td[k])
	_topo_dirty = true
	_refresh_totals()


# ---------------------------------------------------------------------------------------------
# Événements et météo (étape 5, voir ResortEvents)
# ---------------------------------------------------------------------------------------------

## Conditions des événements : stade de géant, snowpark, restaurant.
func event_context() -> Dictionary:
	var ctx: Dictionary = {"stadium": false, "snowpark": false, "restaurant": float(_totals["food_capacity"]) > 0.0}
	if ski_area != null:
		for zi: Dictionary in ski_area.special_zones():
			if int(zi["kind"]) == SpecialZone.Kind.GS_STADIUM:
				ctx["stadium"] = true
			elif int(zi["kind"]) == SpecialZone.Kind.SNOWPARK:
				ctx["snowpark"] = true
	return ctx


## Ajoute au bilan : résultat de l'événement du jour, météo de demain, proposition pour demain.
func _add_event_report(report: Dictionary, result: Dictionary) -> void:
	if not result.is_empty():
		report["event_result"] = result
	if events.weather_next != ResortEvents.NONE:
		report["weather_next"] = events.weather_next
	var info: Dictionary = events.offer_info()
	if not info.is_empty():
		report["event_offer"] = info


## Le joueur organise l'événement proposé : coût payé tout de suite. Faux si rien à accepter ou
## si l'argent manque (la proposition reste alors en attente).
func accept_event() -> bool:
	if events.offer == ResortEvents.NONE:
		return false
	var cost: int = int(ResortEvents.spec(events.offer)["cost"])
	if not economy.spend(cost):
		return false
	events.accept()
	return true


func decline_event() -> void:
	events.decline()


## Zone où se tient l'événement du jour (centre, pour le rendu) : la zone spéciale qu'il demande,
## sinon le front de neige. Vector3.INF sans événement.
func event_site() -> Vector3:
	if events.active == ResortEvents.NONE or ski_area == null:
		return Vector3.INF
	var req: String = String(ResortEvents.spec(events.active)["requires"])
	var want: int = SpecialZone.Kind.GS_STADIUM if req == "stadium" else (SpecialZone.Kind.SNOWPARK if req == "snowpark" else -1)
	if want >= 0:
		for zi: Dictionary in ski_area.special_zones():
			if int(zi["kind"]) == want:
				return zi["center"] as Vector3
	return village_point()


# ---------------------------------------------------------------------------------------------
# Enneigement, personnel, saison (étape 6, voir SnowCover, ResortStaff, SeasonCalendar)
# ---------------------------------------------------------------------------------------------

## Recalcule le point le plus bas de chaque piste et les pistes fermées faute de neige.
func _refresh_snow() -> void:
	_closed.clear()
	_piste_low.clear()
	var ids: Array[int] = []
	for p: Piste in ski_area.pistes:
		ids.append(p.id)
		if not _piste_low.has(p.id):
			_piste_low[p.id] = _low_point(p)
		if not SnowCover.is_enough(piste_snow_cm(p)):
			_closed[p.id] = true
	snow.prune(ids)


func _low_point(p: Piste) -> Vector2:
	if p.path.is_empty():
		return Vector2(0.0, SnowCover.HIGH_ALT)
	var low: Vector3 = p.path[0]
	for q: Vector3 in p.path:
		if q.y < low.y:
			low = q
	var sector: int = domain.sector_at(Vector2(low.x, low.z)) if domain != null else 0
	return Vector2(float(sector), float(Domain.display_altitude(ski_area.heightfield, low.y)))


## Hauteur de neige (cm) au point le plus bas de la piste, canons compris.
func piste_snow_cm(p: Piste) -> float:
	var lp: Vector2 = _piste_low[p.id] if _piste_low.has(p.id) else _low_point(p)
	return snow.piste_depth(p.id, int(lp.x), lp.y)


## Vrai si la piste est fermée faute de neige (grisée, aucun skieur).
func is_piste_closed(piste_id: int) -> bool:
	if _topo_dirty and ski_area != null:
		_refresh_topology()
	return _closed.has(piste_id)


## Raison de fermeture lisible, ou "" si la piste est ouverte.
func piste_closed_reason(piste_id: int) -> String:
	var p: Piste = ski_area.get_piste(piste_id) if ski_area != null else null
	if p == null or not is_piste_closed(piste_id):
		return ""
	return "Fermée : %d cm de neige en bas (il en faut %d)" % [int(piste_snow_cm(p)), int(SnowCover.CLOSE_CM)]


## Pose des canons à neige sur une piste : payé tout de suite. Faux si déjà équipée ou trop cher.
func install_cannons(piste_id: int) -> bool:
	var p: Piste = ski_area.get_piste(piste_id) if ski_area != null else null
	if p == null or snow.has_cannons(piste_id) or not economy.spend(SnowCover.cannon_cost(p)):
		return false
	snow.install(piste_id)
	_topo_dirty = true
	_demand_timer = 0.0
	return true


## Étape 14 : retire les canons d'une piste (Annuler dans les 10 s ; l'appelant rembourse). Faux si aucun.
func remove_cannons(piste_id: int) -> bool:
	if not snow.has_cannons(piste_id):
		return false
	snow.cannons.erase(piste_id)
	_topo_dirty = true
	_demand_timer = 0.0
	return true


func has_school() -> bool:
	return float(_totals["school_capacity"]) > 0.0


func patrollers_needed() -> int:
	return ResortStaff.patrollers_needed(ski_area.pistes) if ski_area != null else 0


func _steep_open_names() -> Array[String]:
	var out: Array[String] = []
	for p: Piste in ski_area.pistes:
		if p.difficulty >= Piste.Difficulty.RED and not _closed.has(p.id):
			out.append(p.name)
	return out


func _snow_reasons() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var total: int = 0
	for p: Piste in ski_area.pistes:
		if _closed.has(p.id):
			var pts: int = maxi(-4, -12 - total)
			if pts < 0:
				out.append({"text": "Piste %s fermée : pas assez de neige" % p.name, "points": pts})
				total += pts
	return out


## Résumé de la neige pour le bilan et l'interface : haut / bas du Front de neige (cm), pistes fermées,
## pistes équipées de canons.
func snow_info() -> Dictionary:
	if _topo_dirty and ski_area != null:
		_refresh_topology()
	var closed: Array[String] = []
	if ski_area != null:
		for p: Piste in ski_area.pistes:
			if _closed.has(p.id):
				closed.append(p.name)
	return {"high": int(round(snow.high[0])), "low": int(round(snow.low[0])), "closed": closed,
		"cannons": snow.cannons.size()}


## Personnel pour le bilan : effectifs, conseil, réglage du damage, coût de demain.
func staff_info() -> Dictionary:
	var n: int = ski_area.pistes.size() if ski_area != null else 0
	var ids: Array[int] = groom_ids()
	groom.refresh_plan(ids, staff.grooming)
	var rows: Array[Dictionary] = []
	for id: int in ids:
		var p: Piste = ski_area.get_piste(id)
		rows.append({"id": id, "name": p.name, "difficulty": p.difficulty, "quality": int(round(groom.quality_of(id))),
			"planned": groom.plan.has(id)})
	return {"patrollers": staff.patrollers, "patrollers_needed": patrollers_needed(),
		"instructors": staff.instructors, "has_school": has_school(), "grooming": staff.grooming,
		"wages": staff.wages(), "grooming_cost": groom.night_cost(staff.grooming) + groom.wages(), "pistes": n,
		"groomers": groom.groomers, "groom_capacity": groom.capacity(staff.grooming),
		"groom_custom": groom.custom, "groom_pistes": rows}


## Pistes ouvertes et tracées, candidates au damage (ordre du domaine).
func groom_ids() -> Array[int]:
	var out: Array[int] = []
	if ski_area == null:
		return out
	for p: Piste in ski_area.pistes:
		if p.path.size() >= 2 and not is_piste_closed(p.id):
			out.append(p.id)
	return out


## Qualité de neige d'une piste (0..100).
func piste_quality(piste_id: int) -> float:
	return groom.quality_of(piste_id)


## Réglages du bilan : "patrollers", "instructors" (effectif), "grooming" (ResortStaff.Grooming),
## "groomers" (dameuses), "groom_piste" (piste_id ajoutée ou retirée du damage), "groom_auto" (plan par défaut).
func set_staff(what: String, value: int) -> void:
	match what:
		"patrollers":
			staff.set_patrollers(value)
		"instructors":
			staff.set_instructors(value)
		"grooming":
			staff.set_grooming(value)
			groom.refresh_plan(groom_ids(), staff.grooming)
		"groomers":
			groom.set_groomers(value)
			groom.refresh_plan(groom_ids(), staff.grooming)
		"groom_piste":
			groom.toggle(value, groom_ids(), staff.grooming)
		"groom_auto":
			groom.reset_auto(groom_ids(), staff.grooming)
	_demand_timer = 0.0


func _add_season_report(report: Dictionary, d: int, season_result: Dictionary) -> void:
	report["date"] = SeasonCalendar.date_label(d)
	report["snow"] = snow_info()
	report["staff"] = staff_info()
	var notice: String = SeasonCalendar.holiday_notice(d)
	if notice != "":
		report["holiday"] = notice
	if not season_result.is_empty():
		report["season_report"] = season_result


# ---------------------------------------------------------------------------------------------
# Hôtellerie, marketing et dépenses (étape 8, lot G ; voir Hospitality)
# ---------------------------------------------------------------------------------------------

## Branche le village du joueur : occupation par hébergement, prix des repas, dépense selon satisfaction.
func set_village(v: Village) -> void:
	village = v
	_refresh_totals()
	_spend = spend_factor(satisfaction()) if ski_area != null else 1.0


## Hébergements du village (bâtiments à lits), dans l'ordre de construction.
func lodgings() -> Array[Building]:
	var out: Array[Building] = []
	if village == null:
		return out
	for b: Building in village.buildings:
		if Hospitality.is_lodging(b):
			out.append(b)
	return out


## Multiplicateur de dépense aux restaurants et loisirs : 0,7 (satisfaction 0) à 1,2 (100), 1 à 60 %,
## plus l'offre Famille.
func spend_factor(sat: int) -> float:
	return 0.7 + 0.5 * float(sat) / 100.0 + hotel.spend_bonus()


## Prix moyen d'un repas : prix des restaurants (revenue_per_visitor) pondéré par leurs couverts.
func _refresh_meal_price() -> void:
	_meal_price = float(Economy.MEAL_PRICE)
	if village == null:
		return
	var cap: float = 0.0
	var acc: float = 0.0
	for b: Building in village.buildings:
		var e: Dictionary = b.effects()
		var fc: float = float(e.get("food_capacity", 0))
		if fc > 0.0:
			cap += fc
			acc += fc * float(e.get("revenue_per_visitor", Economy.MEAL_PRICE))
	if cap > 0.0:
		_meal_price = acc / cap


func meal_price() -> int:
	return int(round(_meal_price * _spend))


## Panier moyen par visiteur (€ par poste) d'un bilan : forfait, location, repas, hébergement, loisirs.
static func basket(report: Dictionary) -> Dictionary:
	var v: float = float(report.get("visitors", 0))
	var rev: Dictionary = report.get("revenue", {})
	var out: Dictionary = {}
	var total: float = 0.0
	for k: String in ["tickets", "rental", "food", "lodging", "leisure"]:
		var x: float = float(rev.get(k, 0)) / v if v > 0.0 else 0.0
		out[k] = int(round(x))
		total += x
	out["total"] = int(round(total))
	return out


## Occupation de chaque hébergement : résultat du dernier soir, ou prévision (visiteurs attendus) pour un
## établissement qui n'a pas encore passé de nuit. {rows, beds, occupied, rate, revenue, forecast: bool}.
func lodging_overview() -> Dictionary:
	var list: Array[Building] = lodgings()
	var visitors: int = maxi(visitors_today(), expected_visitors()) if clock.phase != GameClock.Phase.NIGHT else visitors_today()
	var fc: Dictionary = hotel.simulate(list, visitors, clock.day, false)
	var rows: Array[Dictionary] = []
	var beds: int = 0
	var occ: int = 0
	var rev: int = 0
	var forecast: bool = false
	for r: Dictionary in fc["rows"]:
		var k: String = str(int(r["id"]))
		var row: Dictionary = r
		if hotel.last.has(k):
			var lr: Dictionary = hotel.last[k]
			row = r.duplicate()
			# Dernier soir connu ; prix et services actuels (le joueur vient peut-être de les régler).
			row["occupied"] = mini(int(lr.get("occupied", 0)), int(r["beds"]))
			row["rate"] = int(round(100.0 * float(row["occupied"]) / maxf(1.0, float(r["beds"]))))
			row["revenue"] = int(lr.get("revenue", 0))
			row["known"] = true
		else:
			forecast = true
		row["forecast_rate"] = int(r["rate"])
		rows.append(row)
		beds += int(row["beds"])
		occ += int(row["occupied"])
		rev += int(row["revenue"])
	return {"rows": rows, "beds": beds, "occupied": occ, "rate": int(round(100.0 * float(occ) / float(beds))) if beds > 0 else 0,
		"revenue": rev, "forecast": forecast, "stay": fc["stay"], "high_season": fc["high_season"],
		"forecast_rate": fc["rate"]}


func set_lodging_price(id: int, pct: int) -> int:
	return hotel.set_price_pct(id, pct)


func set_lodging_service(id: int, service: String, on: bool) -> void:
	hotel.set_service(id, service, on)


## Lance une campagne de publicité : payée tout de suite, comptée au bilan (poste « marketing »).
func launch_campaign(key: String) -> bool:
	if not Hospitality.CAMPAIGNS.has(key) or hotel.campaign_active(key):
		return false
	if not economy.charge("marketing", int(Hospitality.CAMPAIGNS[key]["cost"])):
		return false
	return hotel.start_campaign(key)


func set_offer(key: String, on: bool) -> void:
	hotel.set_offer(key, on)


func _hotel_reasons() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if village == null:
		return out
	var list: Array[Building] = lodgings()
	if list.is_empty():
		return out
	var sv: int = hotel.service_satisfaction(list)
	if sv > 0:
		out.append({"text": "Services des hôtels (petit-déjeuner, navette)", "points": sv})
	var ratio: float = hotel.price_ratio(list, clock.day)
	if ratio > 1.25:
		out.append({"text": "Nuits d'hôtel trop chères", "points": -mini(10, 2 + int((ratio - 1.25) * 20.0))})
	return out


# ---------------------------------------------------------------------------------------------
# Ville (étape 12, voir CitySim)
# ---------------------------------------------------------------------------------------------

## Instantané de la ville (CitySim.compute), recalculé seulement quand quelque chose change.
## Vide sans village ni domaine.
func city_info() -> Dictionary:
	if village == null or ski_area == null:
		return {}
	var parts: PackedStringArray = PackedStringArray()
	for b: Building in village.buildings:
		parts.append("%d%s%d" % [b.id, b.type_id, b.level])
	var visitors: float = city.last_visitors if city.last_visitors >= 0.0 else (_demand if _demand > 0.0 else 50.0 * float(ski_area.lifts.size()))
	var key: String = "%s|%d|%d|%d|%d|%d|%d|%d|%d|%s" % [",".join(parts), ski_area.lifts.size(), ski_area.pistes.size(),
		staff.instructors, staff.patrollers, events.weather_today, int(visitors), int(city.last_guests),
		int(round(float(city.pop.get("residents", -1.0)) * 10.0 + float(city.pop.get("seasonal", -1.0)))),
		"%d.%d.%s.%d.%s" % [transport.level, transport.shuttle, transport.gondola, transport.rail_links, transport.air.get("share", 0.0)]]
	if key == _city_key:
		return _city_snap
	_city_key = key
	var t: Dictionary = village.totals()
	var p: float = float(t["parking"]) * 2.5
	var beds: float = float(t["beds"])
	var car: float = 1.0 if p <= 0.0 else clampf(p / (p + beds + float(t["shuttle"])), 0.25, 1.0)
	var guests: float = city.last_guests if city.last_guests >= 0.0 else float(mini(int(beds), int(round(visitors * LODGING_SHARE))))
	var snowy: bool = _snowy_road()
	# Étape 15 : les voyageurs du train (et de l'avion) ne prennent pas la route.
	car *= 1.0 - transport.train_share(snowy) - float(transport.air.get("share", 0.0))
	_city_snap = city.compute({
		"hf": ski_area.heightfield, "buildings": village.buildings, "lifts": ski_area.lifts.size(),
		"pistes": ski_area.pistes.size(), "instructors": staff.instructors, "patrollers": staff.patrollers,
		"visitors": visitors, "guests": guests, "car_share": car,
		"snowy": snowy,
	})
	return _city_snap


func _snowy_road() -> bool:
	return events.weather_today == ResortEvents.Weather.FRESH_SNOW or events.weather_today == ResortEvents.Weather.BAD


# ---------------------------------------------------------------------------------------------
# Accès et transports (étape 15, voir StationTransport)
# ---------------------------------------------------------------------------------------------

## Bilan de l'accès du jour : part modale, voyageurs du train et de l'avion, recette des billets (encaissée ici ;
## les coûts sont déjà dans `costs`).
func _close_access(d: int, visitors: int, cs: Dictionary, costs: Dictionary) -> Dictionary:
	if transport.level <= 0 and transport.air.is_empty():
		return {}
	var acc: Dictionary = transport.close_day(d, visitors, _snowy_road(), float(cs.get("congestion", 0.0)))
	acc["costs"] = int(costs.get("transport", 0))
	if int(acc["revenue"]) > 0:
		economy.earn("transport", int(acc["revenue"]), village_point(), "", false)
		acc["revenue_booked"] = true
	_city_key = ""
	return acc


## Vue d'ensemble pour le panneau « Accès et transports ».
func access_info() -> Dictionary:
	var cs: Dictionary = city_info()
	var snowy: bool = _snowy_road()
	return {"level": transport.level, "name": StationTransport.LEVEL_NAMES[transport.level],
		"train_share": transport.train_share(snowy, float(cs.get("congestion", 0.0))), "snowy": snowy,
		"air_share": float(transport.air.get("share", 0.0)),
		"travel_min": transport.travel_minutes(), "link": transport.link_label(), "costs": transport.daily_costs(),
		"schedule": transport.schedule(clock.day), "seats": transport.seats(clock.day) if transport.level > 0 else 0,
		"cars": float(cs.get("cars", 0.0)), "road_cap": float(cs.get("road_cap", 0.0)),
		"congestion": float(cs.get("congestion", 0.0)), "last": transport.last, "rail_links": transport.rail_links,
		"air": transport.air}


## Change la gare ou sa liaison (« build », « shuttle:N », « gondola »). Vrai si fait (et payé).
func transport_action(what: String) -> bool:
	var ok: bool = false
	if what == "build":
		ok = transport.upgrade(economy)
	elif what == "gondola":
		ok = transport.buy_gondola(economy)
	elif what.begins_with("shuttle:"):
		ok = transport.set_shuttle(int(what.get_slice(":", 1)), economy)
	elif what.begins_with("skibus:"):
		ok = transport.set_skibus(int(what.get_slice(":", 1)), economy)
	elif what.begins_with("road:"):
		var l: Lift = ski_area.get_lift(int(what.get_slice(":", 1)))
		ok = l != null and transport.add_road(l.id, road_length(l), economy)
	if ok:
		_city_key = ""
		_topo_dirty = true
	return ok
