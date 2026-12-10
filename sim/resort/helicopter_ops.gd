class_name HelicopterOps
extends RefCounted
## Hélicoptère de la station (étape 13, lot U) : simulation pure.
##
## Secours : pendant les heures d'ouverture, un skieur se blesse parfois sur une piste (au plus
## MAX_INCIDENTS par jour). Un repère s'affiche ; le joueur touche le repère pour envoyer l'hélicoptère,
## qui vole jusqu'au blessé, se pose, puis rentre. Plus la réponse est rapide (minutes de jeu entre la
## chute et la prise en charge), plus les clients sont rassurés (raison de satisfaction du jour).
## Sans réponse, les pisteurs l'évacuent par la piste au bout de EXPIRE_MIN : mauvaise impression.
##
## Héliski : avec un héliport (posé depuis le jeu, PAD_COST), une sortie payante emmène un groupe au
## sommet ; la recette tombe au retour. Une seule rotation à la fois, au plus HELISKI_PER_DAY par jour.
## Le vol avance en secondes de simulation (`advance`) : il s'arrête quand le jeu est en pause.

enum Flight { IDLE, OUTBOUND, HOVER, RETURN }
enum Mission { NONE, RESCUE, HELISKI }

const SPEED: float = 120.0              ## m/s de simulation
const CRUISE_ALT: float = 90.0          ## altitude de croisière au-dessus du départ et de l'arrivée
const HOVER_S: float = 6.0              ## posé : prise en charge du blessé ou dépose des skieurs
const SPAWN_PER_MIN: float = 1.0 / 150.0
const MAX_INCIDENTS: int = 2
const EXPIRE_MIN: float = 75.0
const FAST_MIN: float = 25.0
const OK_MIN: float = 50.0
const PAD_COST: int = 25000
const HELISKI_GROUP: int = 4
const HELISKI_PRICE: int = 260          ## par skieur
const HELISKI_FUEL: int = 220           ## kérosène et pilote, par rotation
const HELISKI_PER_DAY: int = 5

var rng: SimRng
var base: Vector3 = Vector3.ZERO        ## point de départ (héliport ou hôpital de la vallée)
var has_pad: bool = false
var pad: Vector3 = Vector3.ZERO
var incident: Dictionary = {}           ## {"pos": Vector3, "minute": float, "piste": String} ; vide = aucun
var flight: int = Flight.IDLE
var mission: int = Mission.NONE
var heli_pos: Vector3 = Vector3.ZERO
var target: Vector3 = Vector3.ZERO
var _hover: float = 0.0
var _response_min: float = 0.0
var incidents_today: int = 0
var heliski_today: int = 0
var reasons_today: Array[Dictionary] = []
var total_rescues: int = 0
var fast_rescues: int = 0
var total_heliski: int = 0
var last_event: Dictionary = {}         ## dernier fait marquant (lu puis vidé par l'interface)


func _init(seed_value: int = 13) -> void:
	rng = SimRng.new(seed_value)


func set_base(p: Vector3) -> void:
	base = p
	if flight == Flight.IDLE:
		heli_pos = home()


func home() -> Vector3:
	return pad if has_pad else base


func build_pad(at: Vector3, economy: Economy) -> bool:
	if has_pad or economy == null or not economy.spend(PAD_COST):
		return false
	has_pad = true
	pad = at
	if flight == Flight.IDLE:
		heli_pos = pad
	return true


func is_busy() -> bool:
	return flight != Flight.IDLE


## Nouveau jour : plus de blessé ni de raison d'hier ; l'hélicoptère est rentré.
func start_day() -> void:
	incident = {}
	incidents_today = 0
	heliski_today = 0
	reasons_today.clear()
	flight = Flight.IDLE
	mission = Mission.NONE
	heli_pos = home()


## Tirage d'un blessé (une fois par minute de jeu écoulée). `spot` : Callable() -> {"pos", "piste"} ou {}.
func roll_incident(minutes_elapsed: float, open: bool, spot: Callable) -> bool:
	if not open or not incident.is_empty() or incidents_today >= MAX_INCIDENTS or not spot.is_valid():
		return false
	if rng.next_float() >= SPAWN_PER_MIN * minutes_elapsed:
		return false
	var s: Variant = spot.call()
	if not (s is Dictionary) or (s as Dictionary).is_empty():
		return false
	return add_incident((s as Dictionary).get("pos", Vector3.ZERO), String((s as Dictionary).get("piste", "")), -1.0)


## Pose un blessé (tests, démo). minute < 0 : minute inconnue (prise depuis le prochain `update`).
func add_incident(pos: Vector3, piste: String, minute: float) -> bool:
	if not incident.is_empty():
		return false
	incident = {"pos": pos, "minute": minute, "piste": piste, "dispatched": false}
	incidents_today += 1
	last_event = {"kind": "incident", "piste": piste}
	return true


## Avance le temps de jeu : expiration d'un blessé oublié.
func update_minutes(now_min: float) -> void:
	if incident.is_empty():
		return
	if float(incident["minute"]) < 0.0:
		incident["minute"] = now_min
	if not bool(incident["dispatched"]) and now_min - float(incident["minute"]) > EXPIRE_MIN:
		reasons_today.append({"text": "Blessé évacué trop tard (pas d'hélicoptère)", "points": -6})
		last_event = {"kind": "expired", "piste": String(incident["piste"])}
		incident = {}


## Envoie l'hélicoptère au secours du blessé. Renvoie false si impossible (aucun blessé, déjà en vol).
func dispatch_rescue() -> bool:
	if incident.is_empty() or bool(incident["dispatched"]) or is_busy():
		return false
	incident["dispatched"] = true
	mission = Mission.RESCUE
	_take_off(incident["pos"] as Vector3)
	return true


func can_heliski() -> String:
	if not has_pad:
		return "Il faut un héliport."
	if is_busy():
		return "L'hélicoptère est en vol."
	if heliski_today >= HELISKI_PER_DAY:
		return "Plus de rotation aujourd'hui (%d par jour)." % HELISKI_PER_DAY
	return ""


static func heliski_income() -> int:
	return HELISKI_GROUP * HELISKI_PRICE - HELISKI_FUEL


## Lance une sortie héliski vers `summit`. Renvoie false si impossible.
func start_heliski(summit: Vector3) -> bool:
	if can_heliski() != "":
		return false
	heliski_today += 1
	mission = Mission.HELISKI
	_take_off(summit)
	return true


func _take_off(to: Vector3) -> void:
	heli_pos = home()
	target = to
	flight = Flight.OUTBOUND
	_hover = 0.0


## Avance le vol de dt secondes de simulation, à la minute de jeu `now_min`. economy : recette héliski.
func advance(dt: float, now_min: float, economy: Economy) -> void:
	update_minutes(now_min)
	match flight:
		Flight.OUTBOUND:
			if _fly(target, dt):
				flight = Flight.HOVER
				_hover = 0.0
				if mission == Mission.RESCUE and not incident.is_empty():
					_response_min = now_min - float(incident["minute"])
		Flight.HOVER:
			_hover += dt
			if _hover >= HOVER_S:
				flight = Flight.RETURN
				if mission == Mission.RESCUE:
					_rescued()
		Flight.RETURN:
			if _fly(home(), dt):
				flight = Flight.IDLE
				if mission == Mission.HELISKI:
					total_heliski += 1
					if economy != null:
						economy.earn("leisure", heliski_income(), home())
					last_event = {"kind": "heliski", "income": heliski_income()}
				mission = Mission.NONE


func _fly(to: Vector3, dt: float) -> bool:
	var d: Vector3 = to - heli_pos
	var step: float = SPEED * dt
	if d.length() <= step:
		heli_pos = to
		return true
	heli_pos += d.normalized() * step
	return false


func _rescued() -> void:
	total_rescues += 1
	var r: float = _response_min
	if r <= FAST_MIN:
		fast_rescues += 1
		reasons_today.append({"text": "Secours héliporté rapide", "points": 5})
	elif r <= OK_MIN:
		reasons_today.append({"text": "Blessé secouru par hélicoptère", "points": 2})
	else:
		reasons_today.append({"text": "Secours héliporté tardif", "points": -2})
	last_event = {"kind": "rescued", "minutes": int(round(r)), "piste": String(incident.get("piste", ""))}
	incident = {}


## Hauteur affichée de l'hélicoptère au-dessus du segment de vol (0..1 → croisière en milieu de vol).
func cruise_lift() -> float:
	if flight == Flight.IDLE or flight == Flight.HOVER:
		return 0.0
	var from: Vector3 = home() if flight == Flight.OUTBOUND else target
	var to: Vector3 = target if flight == Flight.OUTBOUND else home()
	var total: float = maxf(1.0, Vector2(to.x - from.x, to.z - from.z).length())
	var done: float = Vector2(heli_pos.x - from.x, heli_pos.z - from.z).length()
	return sin(clampf(done / total, 0.0, 1.0) * PI)


## Raisons de satisfaction du jour (cumulées, plafonnées).
func satisfaction_reasons() -> Array[Dictionary]:
	var merged: Dictionary = {}
	for r: Dictionary in reasons_today:
		var t: String = String(r["text"])
		merged[t] = int(merged.get(t, 0)) + int(r["points"])
	var out: Array[Dictionary] = []
	for t: Variant in merged:
		out.append({"text": String(t), "points": clampi(int(merged[t]), -12, 10)})
	return out


func to_dict() -> Dictionary:
	return {"pad": has_pad, "pad_pos": [pad.x, pad.y, pad.z], "rescues": total_rescues, "fast": fast_rescues,
		"heliski": total_heliski}


func load_dict(d: Dictionary) -> void:
	has_pad = bool(d.get("pad", false))
	var pp: Variant = d.get("pad_pos", [])
	if pp is Array and (pp as Array).size() == 3:
		pad = Vector3(float(pp[0]), float(pp[1]), float(pp[2]))
	total_rescues = maxi(0, int(d.get("rescues", 0)))
	fast_rescues = maxi(0, int(d.get("fast", 0)))
	total_heliski = maxi(0, int(d.get("heliski", 0)))
	heli_pos = home()
