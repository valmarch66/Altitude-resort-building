class_name VillageZones
extends RefCounted
## Quartiers du village façon SimCity (données pures) : Commerces (au pied des pistes), Habitation (à
## l'ouest de la Grande Rue), Activités (à l'est), Parkings (au sud, le long de l'allée et de l'entrée).
## Chaque type de bâtiment a son quartier conseillé ; le décor va partout.
## Choix : CONSEIL, pas d'interdiction ni de malus chiffré. Le fantôme est vert dans le bon quartier,
## orange ailleurs (construction permise, message qui nomme le bon quartier). La disposition de départ
## et Village.find_spot visent le bon quartier : la ville se structure sans bloquer le joueur ni
## invalider une partie existante.

const ANY: String = ""
const SHOPS: String = "shops"
const HOUSING: String = "housing"
const ACTIVITIES: String = "activities"
const PARKING: String = "parking"
const ALL: Array[String] = [SHOPS, HOUSING, ACTIVITIES, PARKING]

## Rectangles en mètres de conception, décalages depuis Heightfield.VILLAGE_CENTER : x0, z0, x1, z1.
const RECTS: Dictionary = {
	SHOPS: [-276.0, -143.0, 276.0, -24.0],
	HOUSING: [-276.0, -24.0, -4.0, 108.0],
	ACTIVITIES: [4.0, -24.0, 276.0, 108.0],
	PARKING: [-276.0, 108.0, 276.0, 185.0],
}
const NAMES: Dictionary = {SHOPS: "Commerces", HOUSING: "Habitation", ACTIVITIES: "Activités", PARKING: "Parkings"}
## Couleurs douces (calque du mode construction, pastilles du sélecteur).
const COLORS: Dictionary = {
	SHOPS: Color(0.96, 0.74, 0.34), HOUSING: Color(0.70, 0.58, 0.88),
	ACTIVITIES: Color(0.42, 0.80, 0.62), PARKING: Color(0.48, 0.66, 0.94),
}
const COLOR_WORDS: Dictionary = {SHOPS: "jaune", HOUSING: "violet", ACTIVITIES: "vert", PARKING: "bleu"}
const TYPE_ZONE: Dictionary = {
	BuildingCatalog.TICKETS: SHOPS, BuildingCatalog.RENTAL: SHOPS, BuildingCatalog.RESTAURANT: SHOPS,
	BuildingCatalog.SCHOOL: SHOPS, BuildingCatalog.SHOPS: SHOPS,
	BuildingCatalog.HOTEL: HOUSING, BuildingCatalog.CHALET: HOUSING,
	BuildingCatalog.SKATING: ACTIVITIES, BuildingCatalog.SPA: ACTIVITIES, BuildingCatalog.SLEDGE: ACTIVITIES,
	BuildingCatalog.PLAZA: ACTIVITIES,
	BuildingCatalog.PARKING: PARKING,
	BuildingCatalog.SPORT_SHOP: SHOPS, BuildingCatalog.APRES_SKI: SHOPS, BuildingCatalog.FIRST_AID: SHOPS,
	BuildingCatalog.RESIDENCE: HOUSING, BuildingCatalog.LUXURY_HOTEL: HOUSING,
	BuildingCatalog.AQUATIC: ACTIVITIES,
	BuildingCatalog.SHUTTLE: PARKING,
}
## Rôle en une ligne (fiche du bâtiment).
const ROLES: Dictionary = {
	BuildingCatalog.TICKETS: "accueille les skieurs au pied des pistes",
	BuildingCatalog.RENTAL: "équipe les skieurs avant la première descente",
	BuildingCatalog.RESTAURANT: "nourrit les skieurs à midi, près des pistes",
	BuildingCatalog.SCHOOL: "forme les débutants au pied des pistes",
	BuildingCatalog.SHOPS: "fait dépenser les visiteurs dans la rue",
	BuildingCatalog.HOTEL: "loge les vacanciers à la semaine",
	BuildingCatalog.CHALET: "loge les familles au calme",
	BuildingCatalog.SKATING: "occupe les familles après le ski",
	BuildingCatalog.SPA: "détend les skieurs le soir",
	BuildingCatalog.SLEDGE: "amuse les enfants",
	BuildingCatalog.PLAZA: "rassemble le village",
	BuildingCatalog.PARKING: "gare les voitures des visiteurs à la journée",
	BuildingCatalog.SPORT_SHOP: "équipe et habille les skieurs",
	BuildingCatalog.APRES_SKI: "réchauffe les skieurs en fin de journée",
	BuildingCatalog.FIRST_AID: "veille sur les skieurs au pied des pistes",
	BuildingCatalog.RESIDENCE: "loge les familles à la semaine",
	BuildingCatalog.LUXURY_HOTEL: "accueille une clientèle de prestige",
	BuildingCatalog.AQUATIC: "occupe les familles les jours de tempête",
	BuildingCatalog.SHUTTLE: "amène les skieurs de la vallée en car",
	BuildingCatalog.ALTITUDE_RESTAURANT: "régale les skieurs au sommet",
	BuildingCatalog.SNOWMOBILE: "balades en motoneige, le soir surtout",
}


static func zone_for_type(type_id: String) -> String:
	return str(TYPE_ZONE.get(type_id, BuildingCatalog.zone_hint(type_id)))   # étape 12 : quartier du catalogue


static func zone_name(zone: String) -> String:
	return str(NAMES.get(zone, "Partout"))


static func zone_color(zone: String) -> Color:
	return COLORS.get(zone, Color(0.8, 0.8, 0.8))


## Rectangle monde d'un quartier.
static func rect_of(hf: Heightfield, zone: String) -> Rect2:
	var a: Array = RECTS.get(zone, [0.0, 0.0, 0.0, 0.0])
	var k: float = hf.scale()
	var o: Vector2 = Heightfield.VILLAGE_CENTER * k
	return Rect2(o + Vector2(float(a[0]), float(a[1])) * k, Vector2(float(a[2]) - float(a[0]), float(a[3]) - float(a[1])) * k)


## Quartier du point xz ("" hors quartier).
static func zone_at(hf: Heightfield, xz: Vector2) -> String:
	for z: String in ALL:
		if rect_of(hf, z).has_point(xz):
			return z
	return ANY


## Vrai si le bâtiment (son centre) est dans son quartier conseillé (le décor : toujours).
static func is_good(hf: Heightfield, b: Building) -> bool:
	var want: String = zone_for_type(b.type_id)
	return want == ANY or zone_at(hf, b.xz) == want


## Centre du quartier conseillé (cible par défaut de find_spot), ou `fallback`.
static func target_for(hf: Heightfield, type_id: String, fallback: Vector2) -> Vector2:
	var want: String = zone_for_type(type_id)
	return fallback if want == ANY else rect_of(hf, want).get_center()


## « Quartier Habitation : loge les vacanciers à la semaine. »
static func role_line(type_id: String) -> String:
	var z: String = zone_for_type(type_id)
	var role: String = str(ROLES.get(type_id, BuildingCatalog.role_hint(type_id)))
	if BuildingCatalog.site_of(type_id) == BuildingCatalog.SITE_FOOT:
		return "Hors du village, au pied des pistes : %s." % role
	if z == ANY:
		return "Décor, partout : %s." % role
	return "Quartier %s : %s." % [zone_name(z), role]


## Conseil affiché pendant la pose : [bon quartier ?, texte].
static func advice(hf: Heightfield, b: Building) -> Array:
	var want: String = zone_for_type(b.type_id)
	if BuildingCatalog.site_of(b.type_id) == BuildingCatalog.SITE_FOOT:
		return [true, "Hors du village, au pied des pistes, sur du plat."]
	if want == ANY:
		return [true, "Décor : se pose dans tous les quartiers."]
	if zone_at(hf, b.xz) == want:
		return [true, "Bon quartier : %s." % zone_name(want)]
	return [false, "Conseil : %s va dans le quartier %s (en %s)." % [
			_cap(BuildingCatalog.with_article(b.type_id)),
			zone_name(want), str(COLOR_WORDS.get(want, ""))]]


static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)
