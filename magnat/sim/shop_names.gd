class_name ShopNames
extends RefCounted
## Le nom de chaque commerce, tiré une fois pour toutes de son numéro : l'enseigne ne change que si l'activité change.
## Simulation pure : la façade (render/signs.gd) et les fiches lisent le même nom.

const FAMILY: Array[String] = ["Perrin", "Blanchet", "Mugnier", "Falcoz", "Tissot", "Vittoz", "Rochat", "Berthod", "Claret", "Gaillard", "Jacquier", "Maillet", "Novel", "Payot", "Simond", "Tournier"]
## Vos activités, exploitées ou en gérance.
const VENTURE: Dictionary = {
	"boulangerie": ["Boulangerie %s", "Au Pain des Cimes", "Le Fournil %s", "Aux Trois Épis"],
	"bar": ["Le Vin Chaud", "Bar de la Marmotte", "Le Refuge", "La Dernière Benne"],
	"skishop": ["%s Sports", "Glisse et Cimes", "Skis %s", "Le Schuss"],
	"resto": ["La Table %s", "Le Chaudron", "L'Alpage", "Chez %s"],
	"spa": ["Spa des Neiges", "Les Bains du Glacier"],
	"patinoire": ["Patinoire des Cimes"],
}
## Commerces des autres : nom et couleur d'enseigne (indice de Signs.BOARDS).
const TRADES: Array[Array] = [["Pharmacie %s", 1], ["Librairie des Cimes", 2], ["Fleurs de Montagne", 1], ["Boucherie %s", 0], ["Café de la Place", 3], ["Optique %s", 2], ["Le Coffre à Jouets", 4],
	["Chocolaterie %s", 3], ["Coiffure Edelweiss", 4], ["Cordonnerie %s", 3], ["La Cave %s", 0], ["Presse et Tabac", 0], ["Crêperie du Lac", 2], ["Horlogerie %s", 5], ["Laines et Bonnets", 4],
	["Épices et Thés", 1], ["Agence des Neiges", 2], ["Souvenirs du Massif", 3], ["Droguerie %s", 5], ["Pâtisserie %s", 4], ["Photo Alpine", 5], ["Bijouterie %s", 5]]
const VENTURE_BOARD: Dictionary = {"boulangerie": 3, "bar": 0, "skishop": 2, "resto": 1, "spa": 5, "patinoire": 2}


static func has_shop(l: Lot) -> bool:
	return l.kind == "commerce" or l.kind == "venue"


## [nom, couleur d'enseigne] ; couleur 6 : local vide.
static func of(l: Lot) -> Array:
	var h: int = SimRng.hash2(l.id, l.building, 733)
	var fam: String = FAMILY[int(h / 97.0) % FAMILY.size()]
	if l.venture != "" and VENTURE.has(l.venture):
		var pool: Array = VENTURE[l.venture] as Array
		var n: String = String(pool[h % pool.size()])
		return [n % fam if n.contains("%s") else n, int(VENTURE_BOARD[l.venture])]
	if l.owner == 0 and l.rent_mode == "":
		return ["À vendre" if l.selling else "Local à louer", 6]
	var t: Array = TRADES[h % TRADES.size()]
	return [String(t[0]) % fam if String(t[0]).contains("%s") else String(t[0]), int(t[1])]


static func name_of(l: Lot) -> String:
	return String(of(l)[0])
