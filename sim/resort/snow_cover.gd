class_name SnowCover
extends RefCounted
## Enneigement de la station (simulation pure, étape 6).
##
## Chaque secteur du domaine (Domain.Sector) a deux hauteurs de neige : en bas (fond de vallée,
## LOW_ALT) et en haut (sommet, HIGH_ALT) ; entre les deux, la hauteur varie en ligne droite avec
## l'altitude. Chaque soir, `advance_day` fait évoluer la neige : le soleil du jour fait fondre (beaucoup
## plus en bas qu'en haut, et plus au printemps), la neige annoncée pour demain tombe dans la nuit.
## Une piste dont le point le plus bas a moins de CLOSE_CM de neige est fermée. Des canons à neige posés
## sur une piste y garantissent CANNON_MIN_CM, quelle que soit la météo.
##
## Sauvegarde : to_dict / load_dict, champs facultatifs ; une partie d'avant l'enneigement repart avec
## la neige de début de saison (assez pour qu'aucune piste ne ferme).

const LOW_ALT: float = 1450.0        ## altitude du bas (fond de vallée, m)
const HIGH_ALT: float = 2850.0       ## altitude du haut (sommet, m)
const START_LOW: float = 70.0        ## neige de début de saison en bas (cm)
const START_HIGH: float = 140.0      ## … et en haut
const MAX_CM: float = 300.0
const CLOSE_CM: float = 20.0         ## en dessous, la piste ferme
const GOOD_CM: float = 60.0          ## au-dessus, enneigement « confortable »
const CANNON_MIN_CM: float = 50.0    ## neige garantie par les canons sur la piste
const CANNON_BASE_COST: int = 2000
const CANNON_COST_PER_M: int = 5     ## un canon tous les ~50 m le long de la piste
const CANNON_UPKEEP: int = 150       ## eau et électricité, par piste équipée et par jour
## Évolution par jour (cm, [bas, haut]) selon la météo : fonte le jour, chute la nuit.
const MELT: Dictionary = {ResortEvents.Weather.SUNNY: Vector2(8.0, 3.0), ResortEvents.Weather.FRESH_SNOW: Vector2(2.0, 0.0),
	ResortEvents.Weather.BAD: Vector2(1.0, 0.0)}
const MELT_NEUTRAL: Vector2 = Vector2(3.0, 1.0)
const FALL: Dictionary = {ResortEvents.Weather.FRESH_SNOW: Vector2(15.0, 30.0), ResortEvents.Weather.BAD: Vector2(6.0, 15.0)}
## Fonte selon le mois de la saison (déc., janv., févr., mars, avr.) et chutes plus faibles en avril.
const MONTH_MELT: Array[float] = [1.0, 1.0, 1.2, 1.6, 2.2]
const MONTH_FALL: Array[float] = [1.0, 1.0, 1.0, 0.8, 0.5]
## Fonte par secteur : Front de neige, Soleil (versant exposé), Combe (ombre), Crêtes (haute altitude).
const SECTOR_MELT: Array[float] = [1.0, 1.4, 0.8, 0.6]
const SETTLE: float = 0.03           ## tassement quotidien au-dessus de 150 cm

var low: Array[float] = []           ## par secteur
var high: Array[float] = []
var cannons: Dictionary = {}         ## piste_id (int) -> true
## Scénarios (lot J) : multiplicateurs des chutes et de la fonte (1 = climat normal). Sauvegardés seulement
## s'ils diffèrent de 1 (une partie Carrière garde exactement le même format).
var fall_factor: float = 1.0
var melt_factor: float = 1.0
## Étape 10 : climat du site (SiteCatalog "snow"), non sauvegardé (dérivé du site). Origine : constantes.
var low_alt: float = LOW_ALT
var high_alt: float = HIGH_ALT
var start_low: float = START_LOW
var start_high: float = START_HIGH
var site_fall: float = 1.0
var site_melt: float = 1.0


func _init() -> void:
	reset_season()


## Début de saison : neige de départ partout (les canons restent posés).
func reset_season() -> void:
	low = []
	high = []
	for i: int in SECTOR_MELT.size():
		low.append(start_low)
		high.append(start_high)


## Climat d'un site du catalogue : altitudes de référence, neige de départ, chutes et fonte ;
## repart d'un début de saison (à appeler avant le chargement d'une sauvegarde).
func apply_site(id: String) -> void:
	var site: Dictionary = SiteCatalog.get_site(id)
	var c: Dictionary = site["snow"] as Dictionary
	low_alt = float(c.get("low_alt", site["village_alt"]))
	high_alt = float(c.get("high_alt", site["top_alt"]))
	start_low = float(c["start_low"])
	start_high = float(c["start_high"])
	site_fall = float(c["fall"])
	site_melt = float(c["melt"])
	reset_season()


## Hauteur de neige naturelle (cm) dans le secteur `sector` à l'altitude affichée `alt` (m).
func depth_at(sector: int, alt: float) -> float:
	var s: int = clampi(sector, 0, low.size() - 1)
	var t: float = clampf((alt - low_alt) / (high_alt - low_alt), 0.0, 1.0)
	return lerpf(low[s], high[s], t)


## Hauteur de neige sur une piste dont le point le plus bas est (sector, alt) ; canons compris.
func piste_depth(piste_id: int, sector: int, alt: float) -> float:
	var d: float = depth_at(sector, alt)
	if cannons.has(piste_id):
		d = maxf(d, CANNON_MIN_CM)
	return d


static func is_enough(depth_cm: float) -> bool:
	return depth_cm >= CLOSE_CM


## Soir : fonte de la journée écoulée (météo `today`), chute de la nuit (météo annoncée `tomorrow`),
## `month` : mois de la saison de demain (0 = décembre … 4 = avril). ResortEvents.NONE : temps neutre.
func advance_day(today: int, tomorrow: int, month: int) -> void:
	var m: int = clampi(month, 0, MONTH_MELT.size() - 1)
	var melt: Vector2 = MELT.get(today, MELT_NEUTRAL) as Vector2
	var fall: Vector2 = FALL.get(tomorrow, Vector2.ZERO) as Vector2
	for s: int in low.size():
		var k: float = MONTH_MELT[m] * SECTOR_MELT[s] * melt_factor * site_melt
		var f: float = MONTH_FALL[m] * fall_factor * site_fall
		low[s] = _evolve(low[s], melt.x * k, fall.x * f)
		high[s] = _evolve(high[s], melt.y * k, fall.y * f)


static func _evolve(cm: float, melt: float, fall: float) -> float:
	var v: float = cm - melt + fall
	if v > 150.0:
		v -= (v - 150.0) * SETTLE
	return clampf(v, 0.0, MAX_CM)


# --- Canons à neige ------------------------------------------------------------------------------------

static func cannon_cost(p: Piste) -> int:
	return CANNON_BASE_COST + int(round(p.length * float(CANNON_COST_PER_M) / 100.0)) * 100


func has_cannons(piste_id: int) -> bool:
	return cannons.has(piste_id)


func install(piste_id: int) -> void:
	cannons[piste_id] = true


## Oublie les canons des pistes disparues (démolition).
func prune(existing_ids: Array[int]) -> void:
	for id: int in cannons.keys():
		if not existing_ids.has(int(id)):
			cannons.erase(id)


func upkeep() -> int:
	return cannons.size() * CANNON_UPKEEP


func to_dict() -> Dictionary:
	var ids: Array[int] = []
	for id: int in cannons:
		ids.append(id)
	var out: Dictionary = {"low": low.duplicate(), "high": high.duplicate(), "cannons": ids}
	if fall_factor != 1.0:
		out["fall_factor"] = fall_factor
	if melt_factor != 1.0:
		out["melt_factor"] = melt_factor
	return out


## Recharge ; toute clé absente garde la neige de début de saison (ADR-005).
func load_dict(d: Dictionary) -> void:
	reset_season()
	fall_factor = clampf(float(d.get("fall_factor", 1.0)), 0.0, 4.0)
	melt_factor = clampf(float(d.get("melt_factor", 1.0)), 0.0, 4.0)
	for pair: Array in [["low", low], ["high", high]]:
		var src: Variant = d.get(String(pair[0]), [])
		var dst: Array[float] = pair[1]
		if src is Array:
			for i: int in mini((src as Array).size(), dst.size()):
				var v: Variant = (src as Array)[i]
				if v is float or v is int:
					dst[i] = clampf(float(v), 0.0, MAX_CM)
	cannons = {}
	var cs: Variant = d.get("cannons", [])
	if cs is Array:
		for v: Variant in cs:
			if v is float or v is int:
				cannons[int(v)] = true
