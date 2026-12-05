class_name PisteRouteJob
extends RefCounted
## Recherche de tracé de piste découpée en petits pas (lot H, fluidité sur téléphone). Simulation pure.
##
## Même résultat, au tracé près, que la recherche d'un seul tenant (SkiArea.route_piste / auto_piste,
## qui exécutent d'ailleurs ce même travail jusqu'au bout) ; mais step(n) n'évalue que n tracés candidats
## (une évaluation = une piste créée, son emprise et l'anti-tresse vérifiés). L'interface appelle step()
## à chaque image tant qu'il lui reste du temps : plus de gel de plusieurs secondes quand une gare porte
## déjà dix pistes (l'export web est mono-thread : pas de fil d'exécution séparé possible).

var area: SkiArea
var difficulty: int = 0
var parent_id: int = 0
## Fini : result() est prêt.
var done: bool = false
## Tracés candidats évalués jusqu'ici (mesure).
var evals: int = 0
## Plafond d'évaluations (0 = aucun) : au-delà, la recherche s'arrête sur la meilleure réponse trouvée.
var max_total: int = 0

## Tâches (départ, arrivée, jonction obligatoire) dans l'ordre d'essai.
var _tasks: Array[Dictionary] = []
var _auto: bool = false
var _ti: int = -1
var _first: Dictionary = {}
var _result: Dictionary = {}
var _router: PisteRouter = null

# État de la recherche (départ, arrivée) en cours (voir SkiArea.route_piste pour les règles).
var _from: Vector2
var _to: Vector2
var _perp: Vector2
var _shapes: Array[Vector2] = []
var _si: int = 0
var _side: int = 0
var _best: Dictionary = {}
var _lo: int = 99
var _hi: int = -1
var _right_color: int = 0
var _blocked_by: String = ""
var _phase: int = 0          ## 0 formes directes, 1 jonctions, 2 fini
var _joins: Array[Dictionary] = []
var _jshapes: Array[Vector2] = []
var _ji: int = 0
var _jsi: int = 0
var _jbest: Dictionary = {}
var _jfound: bool = false


## Recherche d'un tracé de `from` à `to` (SkiArea.route_piste).
static func route(a: SkiArea, from: Vector2, to: Vector2, d: int, parent: int = 0) -> PisteRouteJob:
	var j: PisteRouteJob = PisteRouteJob.new()
	j.area = a
	j.difficulty = clampi(d, 0, 3)
	j.parent_id = parent
	j._tasks.append({"from": from, "to": to, "need_join": false})
	return j


## Tracé automatique depuis un départ (SkiArea.auto_piste) : au plus SkiArea.AUTO_TRIES couples
## (point de l'aire, arrivée) essayés, les plus proches du toucher d'abord.
static func auto(a: SkiArea, start: Dictionary, d: int) -> PisteRouteJob:
	var j: PisteRouteJob = PisteRouteJob.new()
	j.area = a
	j.difficulty = clampi(d, 0, 3)
	j._auto = true
	var froms: Array[Vector2] = [start["xz"] as Vector2]
	var l: Lift = start.get("lift") as Lift
	if l != null:
		var t: Vector2 = Vector2(l.top.x, l.top.z)
		var alt: Array[Vector2] = []
		for r: float in [30.0, 46.0]:
			for k: int in 12:
				alt.append(t + Vector2.from_angle(TAU * float(k) / 12.0 + (0.0 if r < 40.0 else PI / 12.0)) * r)
		var s0: Vector2 = froms[0]
		alt.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.distance_squared_to(s0) < q.distance_squared_to(s0))
		for p: Vector2 in alt:
			if froms.size() >= SkiArea.AUTO_FROMS:
				break
			if a.heightfield.height_at(p.x, p.y) < l.top.y - 2.0:
				froms.append(p)
	j.parent_id = (start.get("parent") as Piste).id if start.get("parent") is Piste else 0
	for f: Vector2 in froms:
		if j._tasks.size() >= SkiArea.AUTO_TRIES:
			break
		var ends: Array[Vector2] = a.finish_targets(f, 2)
		var need_join: bool = ends.is_empty()
		if need_join:
			# Aucun pied de remontée en aval : seule une jonction avec une piste existante convient.
			ends.append(f + a._downhill(f) * 400.0)
		for e: Vector2 in ends:
			if j._tasks.size() >= SkiArea.AUTO_TRIES:
				break
			j._tasks.append({"from": f, "to": e, "need_join": need_join})
		if j.parent_id != 0:
			break
	return j


## Calcule tout d'un coup (tests, outils).
func run() -> Dictionary:
	while not done:
		step(1000000)
	return _result


## Évalue au plus `max_evals` tracés candidats. Renvoie true quand la recherche est finie.
func step(max_evals: int) -> bool:
	var budget: int = max_evals
	while not done and budget > 0:
		if _ti < 0 or _phase == 2:
			if _ti >= 0:
				_task_done(_task_result())
				if done:
					break
			_ti += 1
			if _ti >= _tasks.size() or (max_total > 0 and evals >= max_total):
				_finish()
				break
			_begin(_tasks[_ti]["from"] as Vector2, _tasks[_ti]["to"] as Vector2)
			continue
		if _phase == 0:
			_step_shape()
		else:
			_step_join()
		budget -= 1
	return done


## Résultat ({"points", "join_id", "from"?} ou {"error", "suggest"?}) ; {} tant que ce n'est pas fini.
func result() -> Dictionary:
	return _result


func _finish() -> void:
	if _auto:
		_result = _first if not _first.is_empty() else {"error":
			"Aucun pied de remontée ni piste à rejoindre en aval d'ici : pose une remontée plus bas, ou pars d'une autre gare."}
	done = true


## Règles d'arrêt du tracé automatique après chaque couple (départ, arrivée).
func _task_done(r: Dictionary) -> void:
	if not _auto:
		_result = r
		done = true
		return
	var need_join: bool = bool(_tasks[_ti]["need_join"])
	if r.has("points") and (not need_join or int(r.get("join_id", 0)) != 0):
		r["from"] = _tasks[_ti]["from"]
		_result = r
		done = true
		return
	if _first.is_empty() and r.has("error") and not need_join:
		_first = r
	if r.has("suggest"):
		_result = r   # la pente interdit cette couleur ici : inutile d'essayer les points voisins
		done = true


func _begin(from: Vector2, to: Vector2) -> void:
	_from = from
	_to = to
	_best = {}
	_lo = 99
	_hi = -1
	_right_color = 0
	_blocked_by = ""
	_si = 0
	_side = 0
	_phase = 0
	var span: Vector2 = to - from
	if span.length() < Piste.MIN_LENGTH * 0.5:
		_best = {}
		_phase = 2
		_hi = -2   # marque « trop court » (voir _task_result)
		return
	if _router == null:
		_router = PisteRouter.new(area)
		_router.branch_parent = parent_id
	_perp = Vector2(-span.y, span.x).normalized()
	if _shapes.is_empty():
		_shapes = SkiArea._route_shapes(SkiArea.ROUTE_LEGS, SkiArea.ROUTE_SWING)


## Un tracé en lacets direct (une forme, un côté).
func _step_shape() -> void:
	var sh: Vector2 = _shapes[_si]
	var side: float = 1.0 if _side == 0 else -1.0
	evals += 1
	var pts: PackedVector2Array = area._zigzag(_from, _to, _perp * side, int(sh.x), sh.y)
	var p: Piste = Piste.create(area.heightfield, pts)
	if p.is_valid():
		_lo = mini(_lo, p.difficulty)
		_hi = maxi(_hi, p.difficulty)
		if p.difficulty == difficulty:
			area.check_piste(p)   # emprise (gares, bâtiments) : seulement pour la bonne couleur
			if p.is_valid():
				_right_color += 1
				var a: Dictionary = _router.analyze(p.path)
				if String(a["error"]) != "":
					if _blocked_by == "":
						_blocked_by = String(a["error"])
				else:
					var score: float = area._route_score(p, a, sh.y)
					if _best.is_empty() or score < float(_best["score"]):
						_best = {"points": pts, "join_id": int(a["join_id"]), "score": score, "near": int(a["near"])}
	# Côté suivant, ou forme suivante.
	if sh.y != 0.0 and _side == 0:
		_side = 1
		return
	_side = 0
	_si += 1
	# Le premier tracé propre sans voisinage parallèle suffit : les formes suivantes sont plus longues.
	var enough: bool = not _best.is_empty() and int(_best["near"]) == 0 and int(_best["join_id"]) == 0 and sh.x >= 2.0
	if enough or _si >= _shapes.size():
		# Jonction : aucun tracé propre, ou le meilleur double une piste sur plus de 80 m.
		if _router.piste_count() > 0 and (_best.is_empty() or int(_best["near"]) >= 8):
			_joins = _router.join_candidates(area.heightfield, _from, _to)
			_jshapes = SkiArea._route_shapes([2, 3, 4], [30.0, 50.0, 75.0])
			_ji = 0
			_jsi = 0
			_jbest = {}
			_jfound = false
			_phase = 1 if not _joins.is_empty() else 2
		else:
			_phase = 2


## Une forme de jonction (les deux côtés) vers une piste existante (SkiArea._route_join).
func _step_join() -> void:
	var jc: Dictionary = _joins[_ji]
	var jxz: Vector2 = jc["xz"]
	var span: Vector2 = jxz - _from
	var perp: Vector2 = Vector2(-span.y, span.x).normalized()
	var sh: Vector2 = _jshapes[_jsi]
	var found: bool = false
	for side: float in ([1.0] if sh.y == 0.0 else [1.0, -1.0]):
		evals += 1
		var own: PackedVector2Array = area._zigzag(_from, jxz, perp * side, int(sh.x), sh.y)
		var pts: PackedVector2Array = own.duplicate()
		pts.append_array(jc["tail"] as PackedVector2Array)
		var p: Piste = Piste.create(area.heightfield, pts)
		if not p.is_valid() or p.difficulty != difficulty:
			continue
		area.check_piste(p)
		if not p.is_valid():
			continue
		var a: Dictionary = _router.analyze(p.path)
		if String(a["error"]) != "" or int(a["join_id"]) == 0:
			continue
		var shared: int = int(a["shared_from"])
		var score: float = float(shared) * Piste.SAMPLE_STEP + float(p.path.size() - shared) * 2.0 \
				+ sh.y * 1.5 + float(area.under_lift_samples(p)) * 30.0 + float(a["crossings"]) * 300.0 + float(a["near"]) * 25.0
		if _jbest.is_empty() or score < float(_jbest["score"]):
			_jbest = {"points": pts, "join_id": int(a["join_id"]), "score": score, "near": 0}
		found = true
	_jsi += 1
	if found or _jsi >= _jshapes.size():
		# Forme la plus simple qui marche pour cette jonction : jonction suivante.
		_ji += 1
		_jsi = 0
	if _ji >= _joins.size():
		if not _jbest.is_empty() and (_best.is_empty() or float(_jbest["score"]) < float(_best["score"]) + 400.0):
			_best = _jbest
		_phase = 2


## Résultat de la recherche (départ, arrivée) qui vient de finir (messages de SkiArea.route_piste).
func _task_result() -> Dictionary:
	if _hi == -2:
		return {"error": "Arrivée trop proche du départ : finis la piste plus bas."}
	if not _best.is_empty():
		return {"points": _best["points"], "join_id": int(_best["join_id"])}
	var d: int = difficulty
	var name: String = Piste.difficulty_name(d).to_lower()
	if _right_color > 0:
		var why: String = _blocked_by.substr(0, 1).to_lower() + _blocked_by.substr(1)
		return {"error": "Pas de tracé %s d'ici sans gêner une autre piste (%s). Choisis un autre départ, une autre couleur, ou démolis la piste qui gêne." % [name, why.trim_suffix(".")]}
	if _hi < 0:
		return {"error": "Aucun tracé possible d'ici : choisis un autre départ ou finis plus bas."}
	# Message au joueur : pourquoi (seuil de pente) et quelle couleur est possible d'ici (« suggest »).
	if _lo > d:
		return {"suggest": _lo, "error": "Pas de %s possible ici : la pente dépasse %d %%, même en lacets. Essaie une %s, ou pars d'une remontée plus basse." % [
				name, int(Piste.LIMITS_PCT[d]), Piste.difficulty_name(_lo).to_lower()]}
	return {"suggest": _hi, "error": "Pas de %s possible ici : la pente reste sous %d %%. Essaie une %s, ou pose une remontée plus haut, dans la partie raide." % [
			name, int(Piste.LIMITS_PCT[d - 1]), Piste.difficulty_name(_hi).to_lower()]}
