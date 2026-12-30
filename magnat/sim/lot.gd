class_name Lot
extends RefCounted
## Un bien vendable : appartement, local, chalet entier, ferme, hôtel. Appartient à un bâtiment (Building).
## owner : -1 = particulier, 0 = joueur, 1..3 = rival.

const FIELDS: Array[String] = ["id", "building", "kind", "label", "surface", "standing", "condition", "dpe", "quality",
	"owner", "listed", "ask", "seller_min", "motive", "listed_day", "refusals", "sell_ask", "selling", "buy_price", "buy_day",
	"invested", "loan_left", "loan_rate", "loan_monthly", "rent_mode", "rent_price", "tenant", "rating", "work_id",
	"work_days_left", "work_days_total", "work_cost", "work_artisan", "has_spa", "is_new", "month_income", "month_nights",
	"presold", "presale_price", "review", "review_by", "extended", "agency", "social", "venture", "v_gamme", "v_staff", "v_level",
	"v_profit", "v_revenue", "butler_off", "work_paid"]

var id: int = 0
var building: int = 0
var kind: String = "studio"
var label: String = ""
var surface: int = 25
var standing: int = 3
var condition: float = 70.0
var dpe: int = 3
var quality: float = 1.0
var owner: int = -1
# Mise en vente par un particulier ou un rival
var listed: bool = false
var ask: int = 0
var seller_min: int = 0
var motive: String = ""
var listed_day: int = 0
var refusals: int = 0
# Mise en vente par le joueur
var sell_ask: int = 0
var selling: bool = false
# Patrimoine du joueur
var buy_price: int = 0
var buy_day: int = 0
var invested: int = 0
var loan_left: int = 0
var loan_rate: float = 0.0
var loan_monthly: int = 0
# Location : "" (libre), "saison", "annee", "luxe"
var rent_mode: String = ""
# Dernier avis laissé par des locataires (texte, et type de clientèle)
var review: String = ""
var review_by: String = ""
var agency: bool = false    ## gestion confiée à une agence : prix ajusté chaque mois, frais en plus
var butler_off: bool = false   ## bien que le joueur gère lui-même malgré le majordome
var extended: bool = false   ## extension déjà réalisée (une seule fois)
var rent_price: int = 0
var tenant: bool = false
var rating: float = 4.0
# Travaux en cours
var work_id: String = ""
var work_days_left: int = 0
var work_days_total: int = 0
var work_cost: int = 0
var work_artisan: int = 1
var work_paid: int = 0        ## acompte déjà versé pour le chantier en cours
var has_spa: bool = false
var is_new: bool = false
var month_income: int = 0
var month_nights: float = 0.0
var social: bool = false     ## logement conventionné : loyer plafonné, location à l'année seulement
# Activité commerciale (restaurant, bar...) : type, gamme 1-3, effectif 1-3, améliorations 0-3,
# résultat et chiffre d'affaires du dernier mois. Exploitée en direct quand rent_mode == "exploit".
var venture: String = ""
var v_gamme: int = 2
var v_staff: int = 2
var v_level: int = 0
var v_profit: int = 0
var v_revenue: int = 0
# Vente sur plan (programme neuf)
var presold: bool = false
var presale_price: int = 0


func kind_name() -> String:
	if venture != "":
		return String(Catalog.venture(venture)["name"])
	return Catalog.kind_name(kind)


func is_open() -> bool:
	return venture != "" and rent_mode == "exploit"


func in_works() -> bool:
	return work_id != ""


func can_season() -> bool:
	return not (kind in ["commerce", "hotel", "garage", "parking", "venue"]) and not social


func dpe_letter() -> String:
	return Catalog.DPE_LETTERS[clampi(dpe, 0, 6)]


func title() -> String:
	return kind_name() + " · " + str(surface) + " m²"


func to_dict() -> Dictionary:
	var d: Dictionary = {}
	for f: String in FIELDS:
		d[f] = get(f)
	return d


static func from_dict(d: Dictionary) -> Lot:
	var l: Lot = Lot.new()
	for f: String in FIELDS:
		if d.has(f):
			var cur: Variant = l.get(f)
			var v: Variant = d[f]
			if typeof(cur) == TYPE_INT:
				l.set(f, int(v))
			elif typeof(cur) == TYPE_FLOAT:
				l.set(f, float(v))
			elif typeof(cur) == TYPE_BOOL:
				l.set(f, bool(v))
			else:
				l.set(f, str(v))
	return l
