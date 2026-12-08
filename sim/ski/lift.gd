class_name Lift
extends RefCounted
## Remontée mécanique en ligne droite, de la gare aval (bas) à la gare amont (haut). Simulation pure.
## Calcule la position des pylônes et le profil du câble au-dessus du relief ; le rendu ne fait que lire.

## Ordre figé (sauvegardes) : ajouter les nouveaux types à la FIN seulement.
enum Kind { TBAR, CHAIR, CARPET, GONDOLA, CABLE_CAR }

## Caractéristiques par type. Débit en skieurs/heure, vitesse en m/s, longueurs en m, pente en %.
const SPECS: Dictionary = {
	Kind.TBAR: {
		"name": "Téléski", "min_len": 100.0, "max_len": 900.0, "max_slope_pct": 45.0,
		"speed": 3.0, "capacity": 900, "spacing": 12.0, "pylon_span": 90.0,
		"clearance": 4.0, "cable_h": 7.0, "station_h": 3.9, "cost_base": 6000, "cost_per_m": 9,
	},
	Kind.CHAIR: {
		"name": "Télésiège", "min_len": 200.0, "max_len": 1600.0, "max_slope_pct": 100.0,
		"speed": 2.3, "capacity": 1800, "spacing": 18.0, "pylon_span": 140.0,
		"clearance": 6.0, "cable_h": 11.0, "station_h": 3.6, "cost_base": 15000, "cost_per_m": 22,
	},
	# Tapis débutant : court, lent, posé au sol (aucun pylône), presque gratuit ; pistes vertes seulement.
	Kind.CARPET: {
		"name": "Tapis débutant", "short": "Tapis", "min_len": 30.0, "max_len": 180.0, "max_slope_pct": 22.0, "min_rise": 3.0,
		"speed": 0.9, "capacity": 700, "spacing": 2.4, "pylon_span": 100000.0,
		"clearance": -1000.0, "cable_h": 0.45, "station_h": 0.45, "cost_base": 1500, "cost_per_m": 6,
		"green_only": true, "ground": true,
	},
	# Télécabine : cabines 8 places débrayables, rapide, gros débit, chère.
	Kind.GONDOLA: {
		"name": "Télécabine", "short": "Cabine", "min_len": 400.0, "max_len": 2600.0, "max_slope_pct": 110.0,
		"speed": 5.0, "capacity": 2400, "spacing": 38.0, "pylon_span": 210.0,
		"clearance": 8.0, "cable_h": 15.0, "station_h": 4.6, "cost_base": 60000, "cost_per_m": 45,
	},
	# Téléphérique : deux grandes cabines en va-et-vient, très longues portées, jusqu'au sommet.
	Kind.CABLE_CAR: {
		"name": "Téléphérique", "short": "Téléph.", "min_len": 600.0, "max_len": 3200.0, "max_slope_pct": 150.0,
		"speed": 8.0, "capacity": 1000, "spacing": 100000.0, "pylon_span": 950.0,
		"clearance": 14.0, "cable_h": 26.0, "station_h": 6.5, "cost_base": 120000, "cost_per_m": 60,
	},
}
const PROFILE_STEP: float = 10.0
const PYLON_MIN_K: float = 0.7    ## pylône le plus bas : 70 % de la hauteur de référence
const PYLON_MAX_K: float = 1.9    ## pylône le plus haut (franchit une combe sans pylône de plus)
const CLEAR_TARGET: float = 1.5   ## garde au sol visée : 1,5 × la garde minimale
const STATION_ZONE: float = 20.0   ## longueur (m) de la descente du câble vers chaque poulie de gare

var id: int = 0
var name: String = ""
var kind: int = Kind.TBAR
var bottom: Vector3 = Vector3.ZERO     ## gare aval (posée sur le relief)
var top: Vector3 = Vector3.ZERO        ## gare amont
var length: float = 0.0                ## longueur horizontale (m)
var rise: float = 0.0                  ## dénivelé (m)
var pylons: PackedVector3Array = PackedVector3Array()  ## pieds des pylônes (sur le relief)
var pylon_heights: PackedFloat32Array = PackedFloat32Array()  ## hauteur (m) de chaque pylône (accroche du câble)
var cable: PackedVector3Array = PackedVector3Array()   ## points d'accroche du câble : gare aval, pylônes, gare amont
var errors: PackedStringArray = PackedStringArray()
## Améliorations (étape 8) : 0 = d'origine, jusqu'à MAX_UPGRADE. Sauvegarde : clés facultatives
## "speed_lv" et "cap_lv" (absentes d'une ancienne partie = 0).
var speed_level: int = 0
var capacity_level: int = 0
## Consigne de vent (étape 11) : vrai = « Lent » (débit ÷ 2 par vent fort), faux = « Normal » (risque d'arrêt).
## Sauvegarde : clé facultative "wind_slow" (absente = « Normal »).
var wind_slow: bool = false

const MAX_UPGRADE: int = 2
## Vitesse du câble par niveau (× la vitesse nominale) : montée plus courte.
const SPEED_FACTOR: Array[float] = [1.0, 1.25, 1.5]
## Débit par niveau de capacité, par type : perches biplaces, sièges 2 → 4 → 6 places (débrayable),
## tapis élargi, cabines 8 → 10 → 12 places, grandes cabines.
const CAPACITY_FACTOR: Dictionary = {
	Kind.TBAR: [1.0, 1.4, 1.8], Kind.CHAIR: [1.0, 1.8, 2.6], Kind.CARPET: [1.0, 1.5, 2.0],
	Kind.GONDOLA: [1.0, 1.25, 1.5], Kind.CABLE_CAR: [1.0, 1.3, 1.6],
}
## Places par agrès selon le niveau de capacité (rendu et fiche).
const SEATS: Dictionary = {
	Kind.TBAR: [2, 2, 2], Kind.CHAIR: [2, 4, 6], Kind.CARPET: [1, 1, 1],
	Kind.GONDOLA: [8, 10, 12], Kind.CABLE_CAR: [60, 80, 100],
}
## Coût d'un niveau : part du prix de construction de la remontée.
const UPGRADE_COST_SHARE: Array[float] = [0.35, 0.55]


## Clé courte du type (progression, statistiques) : tbar, chair, carpet, gondola, cable_car.
static func kind_key(k: int) -> String:
	match k:
		Kind.CHAIR:
			return "chair"
		Kind.CARPET:
			return "carpet"
		Kind.GONDOLA:
			return "gondola"
		Kind.CABLE_CAR:
			return "cable_car"
	return "tbar"


## Vrai si seules les pistes vertes peuvent partir de ce type (tapis débutant).
func green_only() -> bool:
	return bool(spec().get("green_only", false))


static func create(hf: Heightfield, p_kind: int, from_xz: Vector2, to_xz: Vector2) -> Lift:
	var l: Lift = Lift.new()
	l.kind = p_kind
	l.bottom = Vector3(from_xz.x, hf.height_at(from_xz.x, from_xz.y), from_xz.y)
	l.top = Vector3(to_xz.x, hf.height_at(to_xz.x, to_xz.y), to_xz.y)
	l.rebuild(hf)
	return l


func spec() -> Dictionary:
	return SPECS[kind]


func is_valid() -> bool:
	return errors.is_empty()


func cost() -> int:
	var sp: Dictionary = spec()
	return int(sp["cost_base"]) + int(round(cable_length() * float(sp["cost_per_m"])))


## Longueur réelle du câble aller (m), utilisée pour le coût et le temps de trajet.
func cable_length() -> float:
	var total: float = 0.0
	for i: int in range(1, cable.size()):
		total += cable[i].distance_to(cable[i - 1])
	return total


## Durée du trajet (s) à la vitesse du câble (améliorations comprises).
func ride_seconds() -> float:
	return cable_length() / speed()


## Vitesse du câble (m/s), améliorations comprises.
func speed() -> float:
	return float(spec()["speed"]) * SPEED_FACTOR[clampi(speed_level, 0, MAX_UPGRADE)]


## Débit (skieurs/heure), améliorations comprises.
func capacity() -> float:
	var f: Array = CAPACITY_FACTOR.get(kind, [1.0, 1.0, 1.0])
	return float(spec()["capacity"]) * float(f[clampi(capacity_level, 0, MAX_UPGRADE)])


## Places par agrès (siège, cabine) au niveau de capacité actuel.
func seats() -> int:
	return int((SEATS.get(kind, [1, 1, 1]) as Array)[clampi(capacity_level, 0, MAX_UPGRADE)])


## Niveau d'une piste d'amélioration : track = "speed" ou "capacity".
func upgrade_level(track: String) -> int:
	return speed_level if track == "speed" else capacity_level


## Prix du prochain niveau (-1 = niveau maximum atteint).
func upgrade_cost(track: String) -> int:
	var lv: int = upgrade_level(track)
	if lv >= MAX_UPGRADE:
		return -1
	return int(round(float(cost()) * UPGRADE_COST_SHARE[lv] / 100.0)) * 100


## Argent déjà investi en améliorations (remboursement à la démolition).
func upgrades_spent() -> int:
	var total: int = 0
	for lv: int in speed_level:
		total += int(round(float(cost()) * UPGRADE_COST_SHARE[lv] / 100.0)) * 100
	for lv: int in capacity_level:
		total += int(round(float(cost()) * UPGRADE_COST_SHARE[lv] / 100.0)) * 100
	return total


## Monte d'un niveau (sans payer : l'appelant débite). Faux si déjà au maximum.
func apply_upgrade(track: String) -> bool:
	if upgrade_level(track) >= MAX_UPGRADE:
		return false
	if track == "speed":
		speed_level += 1
	else:
		capacity_level += 1
	return true


## Multiplicateur de l'entretien quotidien (moteur plus puissant, plus de sièges).
func upkeep_factor() -> float:
	return 1.0 + 0.2 * float(speed_level) + 0.25 * float(capacity_level)


## Nom du prochain niveau, pour la fiche (« Sièges 4 places », « Moteur renforcé »…).
func upgrade_title(track: String, level: int) -> String:
	if track == "speed":
		return ["D'origine", "Moteur renforcé (+25 %)", "Moteur haute vitesse (+50 %)"][clampi(level, 0, MAX_UPGRADE)]
	match kind:
		Kind.CHAIR:
			return ["Sièges 2 places", "Sièges 4 places", "Débrayable 6 places"][clampi(level, 0, MAX_UPGRADE)]
		Kind.TBAR:
			return ["Perches simples", "Perches biplaces", "Perches biplaces rapprochées"][clampi(level, 0, MAX_UPGRADE)]
		Kind.CARPET:
			return ["Tapis simple", "Tapis élargi", "Double tapis"][clampi(level, 0, MAX_UPGRADE)]
	return "Cabines %d places" % int((SEATS.get(kind, [1, 1, 1]) as Array)[clampi(level, 0, MAX_UPGRADE)])


## Paramètres de rendu lus par LiftView (ajout isolé de l'étape 8) : places par agrès, largeur des
## sièges et taille des gares selon les améliorations.
func look() -> Dictionary:
	var n: int = seats()
	var base: int = int((SEATS.get(kind, [1, 1, 1]) as Array)[0])
	return {"seats": n, "seat_scale": float(n) / float(maxi(base, 1)) if kind == Kind.CHAIR else 1.0 + 0.12 * float(capacity_level),
		"station_scale": 1.0 + 0.1 * float(speed_level + capacity_level), "detachable": kind == Kind.CHAIR and capacity_level >= 2,
		"level": speed_level + capacity_level}


## Nombre d'agrès (perches ou sièges) sur la boucle aller + retour.
func carrier_count() -> int:
	if kind == Kind.CABLE_CAR:
		return 2  # deux cabines en va-et-vient
	return maxi(2, int(floor(cable_length() * 2.0 / float(spec()["spacing"]))))


## Point sur la ligne de montée pour t ∈ [0, 1] (0 = gare aval), en suivant le câble.
func point_on_cable(t: float) -> Vector3:
	if cable.size() < 2:
		return bottom
	var target: float = clampf(t, 0.0, 1.0) * cable_length()
	for i: int in range(1, cable.size()):
		var seg: float = cable[i].distance_to(cable[i - 1])
		if target <= seg or i == cable.size() - 1:
			return cable[i - 1].lerp(cable[i], clampf(target / maxf(seg, 0.001), 0.0, 1.0))
		target -= seg
	return top


func rebuild(hf: Heightfield) -> void:
	errors = PackedStringArray()
	var sp: Dictionary = spec()
	var a: Vector2 = Vector2(bottom.x, bottom.z)
	var b: Vector2 = Vector2(top.x, top.z)
	length = a.distance_to(b)
	rise = top.y - bottom.y
	_place_pylons(hf)
	var s: float = hf.world_size()
	for p: Vector2 in [a, b]:
		if p.x < 0.0 or p.y < 0.0 or p.x > s or p.y > s:
			errors.append("La remontée sort de la carte.")
			break
	if rise < float(sp.get("min_rise", 15.0)):
		errors.append("La gare d'arrivée doit être plus haute que le départ.")
	if length < float(sp["min_len"]):
		errors.append("%s trop court (%d m, minimum %d m)." % [sp["name"], int(length), int(sp["min_len"])])
	if length > float(sp["max_len"]):
		errors.append("%s trop long (%d m, maximum %d m)." % [sp["name"], int(length), int(sp["max_len"])])
	if length > 1.0 and rise / length * 100.0 > float(sp["max_slope_pct"]):
		errors.append("Trop raide pour un %s (%d %%)." % [String(sp["name"]).to_lower(), int(rise / length * 100.0)])
	if (kind == Kind.TBAR or kind == Kind.CARPET) and _max_ground_slope_pct(hf) > float(sp["max_slope_pct"]) + 15.0:
		errors.append("Le terrain est trop raide par endroits pour une trace de %s." % String(sp["name"]).to_lower())
	if _max_climb_back(hf) > (1.5 if kind == Kind.CARPET else 3.0) and (kind == Kind.TBAR or kind == Kind.CARPET):
		errors.append("Le %s doit monter tout du long : le terrain redescend en chemin." % String(sp["name"]).to_lower())


## Pylônes : espacement régulier, un pylône ajouté là où le relief viendrait toucher le câble, puis
## (remontées aériennes) hauteur de chaque pylône ajustée au relief : plus haut sur une bosse, plus
## bas dans un creux, pour une garde au sol à peu près constante (CLEAR_TARGET × garde minimale).
func _place_pylons(hf: Heightfield) -> void:
	var sp: Dictionary = spec()
	var h: float = float(sp["cable_h"])
	var min_gap: float = float(sp["clearance"])  ## marge minimale câble → sol entre deux pylônes
	var stations: Array[float] = [0.0, 1.0]
	var n_regular: int = int(floor(length / float(sp["pylon_span"])))
	for i: int in range(1, n_regular + 1):
		stations.append(float(i) / float(n_regular + 1))
	stations.sort()
	var hs: Dictionary = {}   # t → hauteur du pylône (absente = h)
	# Ajoute des pylônes tant qu'un point du profil passe trop près du câble (au plus 40 itérations).
	for iter: int in 40:
		var worst: Vector2 = _worst_gap(hf, stations, hs, h, 0, stations.size() - 1)
		if worst.y >= min_gap or worst.x < 0.0:
			break
		stations.append(worst.x)
		stations.sort()
	if variable_pylons():
		var lo: float = h * PYLON_MIN_K
		var hi: float = h * PYLON_MAX_K
		var want: float = min_gap * CLEAR_TARGET
		for it: int in 4:
			for i: int in range(1, stations.size() - 1):
				var t: float = stations[i]
				var cur: float = float(hs.get(t, h))
				var g: float = minf(_worst_gap(hf, stations, hs, h, i - 1, i).y, _worst_gap(hf, stations, hs, h, i, i + 1).y)
				if g == INF:
					continue
				# Montée : toute la différence ; descente : seulement si la garde reste au-dessus de la consigne.
				var nh: float = clampf(cur + (want - g) * (1.0 if g < want else 0.7), lo, hi)
				hs[t] = nh
				var g2: float = minf(_worst_gap(hf, stations, hs, h, i - 1, i).y, _worst_gap(hf, stations, hs, h, i, i + 1).y)
				if g2 < min_gap and nh < cur:
					hs[t] = cur   # trop bas : on garde l'ancienne hauteur
	pylons = PackedVector3Array()
	pylon_heights = PackedFloat32Array()
	cable = PackedVector3Array()
	for t: float in stations:
		var g: Vector2 = Vector2(bottom.x, bottom.z).lerp(Vector2(top.x, top.z), t)
		var foot: Vector3 = Vector3(g.x, hf.height_at(g.x, g.y), g.y)
		var ah: float = _attach_h(t, float(hs.get(t, h)))
		if t > 0.0 and t < 1.0:
			pylons.append(foot)
			pylon_heights.append(ah)
		cable.append(foot + Vector3(0.0, ah, 0.0))


## Pylônes de hauteur variable (remontées aériennes ; le téléski garde sa voie à hauteur fixe).
func variable_pylons() -> bool:
	return kind == Kind.CHAIR or kind == Kind.GONDOLA or kind == Kind.CABLE_CAR


## Plus petite garde câble → sol entre les appuis ia et ib : Vector2(t, garde), t = -1 si aucune mesure.
func _worst_gap(hf: Heightfield, stations: Array[float], hs: Dictionary, h: float, ia: int, ib: int) -> Vector2:
	var worst: Vector2 = Vector2(-1.0, INF)
	var steps: int = maxi(2, int(length / PROFILE_STEP))
	var t_a: float = stations[ia]
	var t_b: float = stations[ib]
	for k: int in range(1, steps):
		var t: float = float(k) / float(steps)
		if t <= t_a or t >= t_b:
			continue
		# Près des gares, le câble descend vers la poulie : zone d'embarquement, pas de garde exigée.
		if t * length < STATION_ZONE or (1.0 - t) * length < STATION_ZONE:
			continue
		var gap: float = _cable_y_at(hf, stations, hs, t, h) - _ground_at_t(hf, t)
		if gap < worst.y:
			worst = Vector2(t, gap)
	return worst


## Hauteur du câble (tendu en ligne droite entre accroches) à la fraction t de la ligne.
func _cable_y_at(hf: Heightfield, stations: Array[float], hs: Dictionary, t: float, h: float) -> float:
	for i: int in range(1, stations.size()):
		if t <= stations[i]:
			var t0: float = stations[i - 1]
			var t1: float = stations[i]
			var y0: float = _ground_at_t(hf, t0) + _attach_h(t0, float(hs.get(t0, h)))
			var y1: float = _ground_at_t(hf, t1) + _attach_h(t1, float(hs.get(t1, h)))
			return lerpf(y0, y1, (t - t0) / maxf(t1 - t0, 0.0001))
	return _ground_at_t(hf, 1.0) + _attach_h(1.0, h)


## Hauteur d'accroche du câble : poulie de gare aux extrémités, sommet de pylône ailleurs.
func _attach_h(t: float, h: float) -> float:
	return float(spec()["station_h"]) if t <= 0.0 or t >= 1.0 else h


func _ground_at_t(hf: Heightfield, t: float) -> float:
	var g: Vector2 = Vector2(bottom.x, bottom.z).lerp(Vector2(top.x, top.z), t)
	return hf.height_at(g.x, g.y)


func _max_ground_slope_pct(hf: Heightfield) -> float:
	var steps: int = maxi(2, int(length / 30.0))
	var worst: float = 0.0
	for k: int in range(1, steps + 1):
		var d: float = _ground_at_t(hf, float(k) / steps) - _ground_at_t(hf, float(k - 1) / steps)
		worst = maxf(worst, d / (length / steps) * 100.0)
	return worst


## Plus forte descente du terrain le long de la trace (m), en partant du bas.
func _max_climb_back(hf: Heightfield) -> float:
	var steps: int = maxi(2, int(length / PROFILE_STEP))
	var highest: float = -INF
	var worst: float = 0.0
	for k: int in range(0, steps + 1):
		var y: float = _ground_at_t(hf, float(k) / steps)
		highest = maxf(highest, y)
		worst = maxf(worst, highest - y)
	return worst


func to_dict() -> Dictionary:
	var d: Dictionary = {"id": id, "name": name, "kind": kind,
		"from": [bottom.x, bottom.z], "to": [top.x, top.z]}
	if speed_level > 0:
		d["speed_lv"] = speed_level
	if capacity_level > 0:
		d["cap_lv"] = capacity_level
	if wind_slow:
		d["wind_slow"] = true
	return d


static func from_dict(hf: Heightfield, d: Dictionary) -> Lift:
	var f: Array = d.get("from", [0.0, 0.0])
	var t: Array = d.get("to", [0.0, 0.0])
	var k: int = int(d.get("kind", Kind.TBAR))
	if not SPECS.has(k):
		k = Kind.TBAR  # type inconnu (sauvegarde d'une version future) : téléski
	var l: Lift = Lift.create(hf, k, Vector2(float(f[0]), float(f[1])),
			Vector2(float(t[0]), float(t[1])))
	l.id = int(d.get("id", 0))
	l.name = String(d.get("name", ""))
	l.speed_level = clampi(int(d.get("speed_lv", 0)), 0, MAX_UPGRADE)
	l.capacity_level = clampi(int(d.get("cap_lv", 0)), 0, MAX_UPGRADE)
	l.wind_slow = bool(d.get("wind_slow", false))
	return l
