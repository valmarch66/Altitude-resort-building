class_name PisteGrooming
extends RefCounted
## Qualité de neige par piste et damage du soir (étape 11, lot S). Simulation pure.
##
## - Chaque piste a une qualité de 0 à 100 (DEFAULT_QUALITY pour une piste neuve ou une ancienne partie).
## - Elle baisse avec le passage (`wear_run`, à chaque descente) et chaque nuit (vieillissement, plus
##   la neige ou le mauvais temps sur une piste non damée).
## - Au bilan du soir, le joueur choisit les pistes à damer (`plan`). Leur nombre est limité par les
##   dameuses (`groomers`) : 2 pistes par machine en damage léger, 1 en complet. Par défaut, le plan
##   reprend les pistes les plus abîmées (`auto_plan`).
## - Le matin (`night`), les pistes du plan remontent : +LIGHT_GAIN en léger, 100 en complet.
## - Coûts : dameuses (chauffeur, gasoil) chaque jour, plus le damage de la nuit par piste damée
##   (ResortStaff.GROOMING_COST), prélevés au bilan suivant.
## - La qualité pèse sur la satisfaction (`satisfaction_reasons`) et sur le choix des pistes (`appeal`).
##
## Sauvegarde : to_dict / load_dict, champs facultatifs (ADR-005).

const DEFAULT_QUALITY: float = 80.0
const MIN_QUALITY: float = 5.0
const WEAR_PER_RUN: float = 0.05          ## points perdus par descente (skieur pondéré)
const NIGHT_WEAR: float = 4.0             ## soleil, regel : la neige vieillit chaque nuit
const FRESH_SNOW_WEAR: float = 10.0       ## neige tombée sur une piste non damée : bosses et croûte
const BAD_WEATHER_WEAR: float = 16.0
const LIGHT_GAIN: float = 45.0
const PISTES_PER_GROOMER: Array[int] = [2, 1]   ## par ResortStaff.Grooming (léger, complet)
const DEFAULT_GROOMERS: int = 2
const MAX_GROOMERS: int = 8
const GROOMER_WAGE: int = 80              ## par dameuse et par jour (chauffeur, gasoil, entretien)
const POOR: float = 40.0                  ## en dessous : neige dégradée
const GOOD: float = 75.0

var quality: Dictionary = {}              ## piste_id (int) -> float 0..100
var plan: Array[int] = []                 ## pistes à damer cette nuit
var custom: bool = false                  ## le joueur a modifié le plan ce soir
var groomers: int = DEFAULT_GROOMERS
var last_cost: int = 0                    ## damage de la nuit dernière (€), prélevé au bilan
var last_groomed: Array[int] = []         ## pistes damées la nuit dernière
## Étape 13 : pistes damées à la main ce soir (dameuse pilotée) : piste_id -> qualité obtenue.
## La nuit ne les use pas en dessous de cette valeur ; vidé au matin.
var hand_groomed: Dictionary = {}


func quality_of(piste_id: int) -> float:
	return float(quality.get(piste_id, DEFAULT_QUALITY))


## Attrait d'une piste selon sa qualité : ×0,6 (glace, bosses) à ×1,1 (velours) ; 80 = neutre.
static func appeal(q: float) -> float:
	return 0.6 + 0.005 * clampf(q, 0.0, 100.0)


static func label(q: float) -> String:
	if q >= 90.0:
		return "Excellente"
	if q >= GOOD:
		return "Bonne"
	if q >= POOR:
		return "Moyenne"
	return "Dégradée"


func set_groomers(n: int) -> void:
	groomers = clampi(n, 0, MAX_GROOMERS)


## Pistes damables cette nuit pour un niveau de damage (ResortStaff.Grooming).
func capacity(mode: int) -> int:
	return groomers * PISTES_PER_GROOMER[clampi(mode, 0, PISTES_PER_GROOMER.size() - 1)]


func wages() -> int:
	return groomers * GROOMER_WAGE


## Plan par défaut : les pistes les plus abîmées d'abord (à égalité, la plus ancienne).
func auto_plan(ids: Array[int], mode: int) -> Array[int]:
	var sorted: Array[int] = ids.duplicate()
	sorted.sort_custom(func(a: int, b: int) -> bool:
		var qa: float = quality_of(a)
		var qb: float = quality_of(b)
		if not is_equal_approx(qa, qb):
			return qa < qb
		return a < b)
	return sorted.slice(0, mini(capacity(mode), sorted.size()))


## Remet le plan d'aplomb : automatique si le joueur n'y a pas touché, sinon filtré et borné.
func refresh_plan(ids: Array[int], mode: int) -> void:
	if not custom:
		plan = auto_plan(ids, mode)
		return
	var kept: Array[int] = []
	for id: int in plan:
		if ids.has(id) and kept.size() < capacity(mode):
			kept.append(id)
	plan = kept


## Ajoute ou retire une piste du plan (choix du joueur). Faux si les dameuses sont toutes prises.
func toggle(piste_id: int, ids: Array[int], mode: int) -> bool:
	if not ids.has(piste_id):
		return false
	custom = true
	if plan.has(piste_id):
		plan.erase(piste_id)
		return true
	if plan.size() >= capacity(mode):
		return false
	plan.append(piste_id)
	return true


func reset_auto(ids: Array[int], mode: int) -> void:
	custom = false
	refresh_plan(ids, mode)


func night_cost(mode: int) -> int:
	return plan.size() * ResortStaff.GROOMING_COST[clampi(mode, 0, 1)]


## Une descente sur la piste : la neige se marque.
func wear_run(piste_id: int, weight: float) -> void:
	quality[piste_id] = maxf(MIN_QUALITY, quality_of(piste_id) - WEAR_PER_RUN * weight)


## Nuit (au matin) : vieillissement et météo sur toutes les pistes, puis damage du plan.
## `weather` : ResortEvents.Weather du jour (ou ResortEvents.NONE).
func night(ids: Array[int], mode: int, weather: int) -> void:
	refresh_plan(ids, mode)
	var wear: float = NIGHT_WEAR
	if weather == ResortEvents.Weather.FRESH_SNOW:
		wear += FRESH_SNOW_WEAR
	elif weather == ResortEvents.Weather.BAD:
		wear += BAD_WEATHER_WEAR
	var next: Dictionary = {}
	for id: int in ids:
		var q: float = quality_of(id)
		if plan.has(id):
			q = 100.0 if mode >= ResortStaff.Grooming.FULL else minf(100.0, q - NIGHT_WEAR + LIGHT_GAIN)
		else:
			q -= wear
		if hand_groomed.has(id):
			q = maxf(q, float(hand_groomed[id]))
		next[id] = clampf(q, MIN_QUALITY, 100.0)
	# Les pistes fermées gardent leur valeur (pas de passage, pas de damage).
	for id: Variant in quality:
		if not next.has(int(id)):
			next[int(id)] = quality[id]
	quality = next
	last_groomed = plan.duplicate()
	last_cost = night_cost(mode)
	custom = false
	hand_groomed.clear()


## Damage à la main (dameuse pilotée, étape 13) : la qualité monte de `gain` points (plafond 100).
## Renvoie la nouvelle qualité.
func hand_groom(piste_id: int, gain: float) -> float:
	var q: float = clampf(quality_of(piste_id) + maxf(gain, 0.0), MIN_QUALITY, 100.0)
	quality[piste_id] = q
	hand_groomed[piste_id] = maxf(q, float(hand_groomed.get(piste_id, 0.0)))
	return q


## Qualité moyenne des pistes ouvertes données (DEFAULT_QUALITY sans piste).
func average(ids: Array[int]) -> float:
	if ids.is_empty():
		return DEFAULT_QUALITY
	var t: float = 0.0
	for id: int in ids:
		t += quality_of(id)
	return t / float(ids.size())


## Raisons de satisfaction (format de ResortSim.satisfaction_reasons). `names` : piste_id -> nom.
func satisfaction_reasons(ids: Array[int], names: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ids.is_empty():
		return out
	var avg: float = average(ids)
	if avg >= 88.0:
		out.append({"text": "Neige de grande qualité sur les pistes", "points": 4})
	elif avg < POOR:
		out.append({"text": "Neige dégradée sur les pistes (qualité %d/100)" % int(avg),
			"points": -mini(15, 3 + int((POOR - avg) / 3.0))})
	var worst: int = 0
	for id: int in ids:
		if quality_of(id) < 25.0 and worst < 2:
			out.append({"text": "Piste %s en mauvais état : à damer" % String(names.get(id, "?")), "points": -3})
			worst += 1
	return out


func to_dict() -> Dictionary:
	var qd: Dictionary = {}
	for id: Variant in quality:
		qd[str(id)] = snappedf(float(quality[id]), 0.01)
	return {"quality": qd, "plan": plan.duplicate(), "custom": custom, "groomers": groomers,
		"last_cost": last_cost, "last_groomed": last_groomed.duplicate(), "hand": _str_keys(hand_groomed)}


func load_dict(d: Dictionary) -> void:
	quality.clear()
	var qd: Variant = d.get("quality", {})
	if qd is Dictionary:
		for k: Variant in qd:
			quality[int(k)] = clampf(float(qd[k]), MIN_QUALITY, 100.0)
	plan = _ints(d.get("plan", []))
	last_groomed = _ints(d.get("last_groomed", []))
	custom = bool(d.get("custom", false))
	set_groomers(int(d.get("groomers", DEFAULT_GROOMERS)))
	last_cost = maxi(0, int(d.get("last_cost", 0)))
	hand_groomed.clear()
	var hd: Variant = d.get("hand", {})
	if hd is Dictionary:
		for k: Variant in hd:
			hand_groomed[int(k)] = clampf(float(hd[k]), MIN_QUALITY, 100.0)


static func _str_keys(src: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in src:
		out[str(k)] = snappedf(float(src[k]), 0.01)
	return out


static func _ints(v: Variant) -> Array[int]:
	var out: Array[int] = []
	if v is Array:
		for x: Variant in v:
			out.append(int(x))
	return out
