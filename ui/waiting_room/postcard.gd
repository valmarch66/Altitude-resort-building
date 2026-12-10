class_name Postcard
extends RefCounted
## « Carte postale du jour » (étape 13, direction artistique d'affiche) : illustrations SVG générées par
## tools/gen_postcard.py (matin doré, grand beau, heure dorée, nuit étoilée, jour de neige), choisies selon
## l'heure et la météo. Titre en capitales posé par-dessus (le moteur SVG n'affiche pas le texte).
## Utilisée par la salle d'attente (accueil, chargement) et l'en-tête du bilan du soir.

const MORNING: String = "morning"
const DAY: String = "day"
const EVENING: String = "evening"
const NIGHT: String = "night"
const SNOW: String = "snow"
const PATH: String = "res://ui/waiting_room/postcard_%s.svg"
## Repère des SVG (carré).
const VIEW: Rect2 = Rect2(0, 0, 600, 600)
## Bande paysage (sommet, chalet, sapins) pour les en-têtes larges.
const BAND: Rect2 = Rect2(0, 96, 600, 330)
const CAPTIONS: Dictionary = {
	MORNING: "MATIN DORÉ",
	DAY: "GRAND BEAU",
	EVENING: "HEURE DORÉE",
	NIGHT: "NUIT ÉTOILÉE",
	SNOW: "JOUR DE NEIGE",
}
## Encre et papier des cartes (crème des affiches, bleu nuit du titre).
const PAPER: Color = Color("f4ecda")
const INK: Color = Color("1d2f4f")

static var _cache: Dictionary = {}


## Moment d'après l'heure décimale (0..24) et la neige qui tombe (0..1).
static func moment_for(hour: float, snowfall: float = 0.0) -> String:
	if hour >= 18.3 or hour < 6.5:
		return NIGHT
	if snowfall >= 0.3:
		return SNOW
	if hour < 10.0:
		return MORNING
	if hour < 15.8:
		return DAY
	return EVENING


## Carte du jour pour l'accueil : heure de l'appareil ; météo tirée de la date (une journée sur quatre
## environ sous la neige), stable toute la journée : c'est bien « la carte du jour ».
static func today() -> String:
	var t: Dictionary = Time.get_datetime_dict_from_system()
	var hour: float = float(t["hour"]) + float(t["minute"]) / 60.0
	var day_key: int = int(t["year"]) * 400 + int(t["month"]) * 32 + int(t["day"])
	var snowy: bool = (hash(day_key) % 4) == 0
	return moment_for(hour, 1.0 if snowy else 0.0)


static func caption(moment: String) -> String:
	return String(CAPTIONS.get(moment, CAPTIONS[DAY]))


## Texture de la carte (cadrage `view` en unités SVG, `px` pixels), mise en cache par taille.
static func texture(moment: String, view: Rect2 = VIEW, px: Vector2i = Vector2i(600, 600)) -> Texture2D:
	var m: String = moment if CAPTIONS.has(moment) else DAY
	var key: String = "%s|%s|%s" % [m, view, px]
	if _cache.has(key):
		return _cache[key]
	var vb: String = "%s %s %s %s" % [view.position.x, view.position.y, view.size.x, view.size.y]
	var tex: Texture2D = WaitingRoomView._svg_texture(PATH % m, vb, px)
	if _cache.size() > 8:
		_cache.clear()
	_cache[key] = tex
	return tex
