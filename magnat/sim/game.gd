class_name Game
extends RefCounted
## État complet d'une partie de « Pierre et Poudreuse » et toutes les règles : marché, achats à crédit,
## location, travaux, reventes, terrains et programmes neufs, rivaux, événements, rapport mensuel.
## Simulation pure : pas de Node, pas d'horloge réelle, hasard via SimRng. Une unité de temps = un jour.

signal news_added(text: String, kind: String)
signal month_closed(report: Dictionary)
signal objective_done(index: int)
signal changed

const SAVE_VERSION: int = 1
const TARGET_LISTINGS: int = 9

var rng: SimRng = SimRng.new(20261211)
var day: int = 0                     ## 0 = 1er novembre de l'an 1
var cash: int = Catalog.START_CASH
var rate: float = Catalog.START_RATE ## taux d'emprunt de référence à 20 ans (%)
var attract: float = 62.0            ## attractivité de la station (0-100)
var mairie: float = 50.0             ## relation avec la mairie (0-100)
var district_idx: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]
var district_boost: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var demand_boost: float = 1.0
var demand_boost_days: int = 0
var law_days: int = 0
var overdraft_months: int = 0
var buildings: Array[Building] = []
var lots: Array[Lot] = []
var rival_cash: Array[int] = []
var rivals: Rivals = Rivals.new()          ## concurrents (sim/rivals.gd)
var firms: Firms = Firms.new()             ## entreprises, structure et trésorerie du groupe (sim/firms.gd)
var team: Team = Team.new()                ## architecte, fiscaliste, courtier... (sim/team.gd), clé optionnelle « team »
var casino: Casino = Casino.new()          ## casino du village (sim/casino.gd), clé optionnelle « casino »
var life: Life = Life.new()                ## fêtes, courses, avis et demandes (sim/life.gd), clé optionnelle « life »
var quarters: Quarters = Quarters.new()    ## cote et embellissement des quartiers (sim/quarters.gd), clé optionnelle « quarters »
var prestige: Prestige = Prestige.new()    ## monuments (sim/prestige.gd), clé optionnelle « prestige »
var empire: Empire = Empire.new()          ## alliances, fusions, ventes de terrains (sim/empire.gd), clé optionnelle « empire »
var butler: Dictionary = Butler.fresh()   ## majordome : consignes et journal (sim/butler.gd)
var flags: Dictionary = {}
var objective: int = 0
var guide: int = 0                     ## Hameau : étape du parcours guidé (HAMEAU_GOALS), clé optionnelle « guide »
var news: Array[Dictionary] = []
var worth_history: Array[int] = []
var price_history: Array[Array] = []   ## par mois : prix au m² de chaque quartier
var acc: Dictionary = {}               ## cumuls du mois en cours
var last_report: Dictionary = {}
var events_done: Dictionary = {}
var stats: Dictionary = {"bought": 0, "sold": 0, "gains": 0, "works": 0, "programs": 0}
## Vente aux enchères en cours (vide sinon) : lot, start, bid, step, leader (-1 personne, 0 joueur, 1..3 rival),
## end_day, caps (plafonds secrets des rivaux), log (dernières enchères), down, years (financement du joueur).
var auction: Dictionary = {}
var next_auction_day: int = 24
var auction_log: Array[Dictionary] = []   ## ventes passées, la plus récente d'abord (sim/auctions.gd)
## Placements financiers (livret, obligations, bourse).
var markets: Markets = Markets.new()
## Apport des établissements du joueur à l'attractivité et aux prix par quartier (recalculés, non sauvegardés).
var attract_bonus: float = 0.0
var venue_boost: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
## Mode « Hameau » : la ville construite par le joueur (null pour Val Sorbier) et le coefficient du foncier
## qui suit la taille de la ville (1.0 à Val Sorbier).
var city: City = null
var price_factor: float = 1.0
## Groupe (sim/region.gd) : territoire de cette partie, villages où le joueur n'est pas, et ce que le groupe apporte ici.
var place: int = 0
var region: Region = null              ## seulement dans la partie affichée du Hameau
var branch: bool = false               ## vrai pour un village où le joueur n'est pas (non sauvegardé)
var group_charm: float = 0.0
var group_tour: float = 0.0


## Toute action qui modifie la partie (ville, domaine skiable...) peut franchir une étape du parcours du Hameau.
func _init() -> void:
	changed.connect(check_goals)


# =============================================================================================
# Création, temps
# =============================================================================================

func new_game(seed_value: int = 20261211) -> void:
	place = 0
	City.place = 0
	region = null
	butler = Butler.fresh()
	rivals = Rivals.new()
	firms = Firms.new()
	team = Team.new()
	casino = Casino.new()
	life = Life.new()
	quarters = Quarters.new()
	prestige = Prestige.new()
	empire = Empire.new()
	rng = SimRng.new(seed_value)
	day = 0
	cash = Catalog.START_CASH
	rate = Catalog.START_RATE
	attract = 62.0
	mairie = 50.0
	rival_cash.clear()
	for r: Dictionary in Catalog.RIVALS:
		rival_cash.append(int(r["cash"]))
	WorldGen.populate(self)
	WorldGen.extend(self)
	markets.reset(seed_value)
	Ventures.refresh_effects(self)
	_reset_acc()
	worth_history = [net_worth()]
	price_history = [district_prices()]
	push_news("Bienvenue à %s. Votre conseiller bancaire vous attend : premier objectif, un studio au centre." % WorldGen.STATION_NAME, "info")


## Nouvelle partie « Hameau » : quelques fermes, une chapelle, une route, un téléski ; tout reste à construire.
func new_hameau(seed_value: int = 20261212) -> void:
	new_village(0, seed_value, WorldGen.HAMEAU_CASH)
	region = Region.new()


## Nouveau village sur un territoire de la région (0 = Arcelles, le point de départ).
func new_village(p: int, seed_value: int, purse: int) -> void:
	place = p
	City.place = p
	region = null
	branch = false
	group_charm = 0.0
	group_tour = 0.0
	butler = Butler.fresh()
	rivals = Rivals.new()
	firms = Firms.new()
	team = Team.new()
	casino = Casino.new()
	life = Life.new()
	quarters = Quarters.new()
	prestige = Prestige.new()
	empire = Empire.new()
	rng = SimRng.new(seed_value)
	day = 0
	cash = purse
	rate = Catalog.START_RATE
	attract = 34.0
	mairie = 60.0
	price_factor = 0.45
	rival_cash.clear()
	for r: Dictionary in Catalog.RIVALS:
		rival_cash.append(int(r["cash"]) / 4)
	flags["content2"] = true  # pas de bâtiments de Val Sorbier ajoutés
	WorldGen.populate_hameau(self)
	markets.reset(seed_value)
	Ventures.refresh_effects(self)
	guide = 0 if p == 0 else HAMEAU_GOALS.size() - 3   # ailleurs, seuls les rangs restent à gagner
	_reset_acc()
	worth_history = [net_worth()]
	price_history = [district_prices()]
	push_news("Bienvenue à %s. La remontée et sa piste sont à vous : à vous d'en faire une station." % city_name(), "info")


func city_name() -> String:
	return Region.pname(place) if city != null else WorldGen.STATION_NAME


func month_index() -> int:
	return (10 + day / Catalog.DAYS_PER_MONTH) % 12


func year() -> int:
	return 1 + (10 + day / Catalog.DAYS_PER_MONTH) / 12


func day_of_month() -> int:
	return day % Catalog.DAYS_PER_MONTH + 1


func date_label() -> String:
	return "%d %s · an %d" % [day_of_month(), Catalog.MONTH_SHORT[month_index()], year()]


func season_label() -> String:
	var m: int = month_index()
	if m == 11 or m <= 2:
		return "Haute saison d'hiver"
	if m == 3:
		return "Fin de saison"
	if m == 6 or m == 7:
		return "Saison d'été"
	return "Intersaison"


func is_winter() -> bool:
	var m: int = month_index()
	return m == 11 or m <= 3 or m == 10


# =============================================================================================
# Accès
# =============================================================================================

func building_of(l: Lot) -> Building:
	return buildings[l.building]


func lot(id: int) -> Lot:
	return lots[id] if id >= 0 and id < lots.size() else null


func building(id: int) -> Building:
	return buildings[id] if id >= 0 and id < buildings.size() else null


func my_lots() -> Array[Lot]:
	var out: Array[Lot] = []
	for l: Lot in lots:
		if l.owner == 0:
			out.append(l)
	return out


func my_plots() -> Array[Building]:
	var out: Array[Building] = []
	for b: Building in buildings:
		if b.is_plot() and b.plot_owner == 0:
			out.append(b)
	return out


func listings() -> Array[Lot]:
	var out: Array[Lot] = []
	for l: Lot in lots:
		if l.listed and l.owner != 0:
			out.append(l)
	out.sort_custom(func(a: Lot, b: Lot) -> bool: return a.ask < b.ask)
	return out


func plot_listings() -> Array[Building]:
	var out: Array[Building] = []
	for b: Building in buildings:
		if b.kind == "plot" and b.plot_listed and b.plot_owner != 0:
			out.append(b)
	return out


func rank() -> int:
	return Catalog.rank_for(group_worth())


func rank_name() -> String:
	return String(Catalog.RANKS[rank()]["name"])


# =============================================================================================
# Valeurs
# =============================================================================================

## Attractivité effective : celle de la station plus l'apport des établissements du joueur.
func station_attract() -> float:
	return clampf(attract + attract_bonus + group_charm, 0.0, 100.0)


func station_factor() -> float:
	return 0.84 + station_attract() * 0.0026


func district_price(did: String) -> int:
	var i: int = Catalog.district_index(did)
	return int(float(Catalog.DISTRICTS[i]["price"]) * district_idx[i] * station_factor() * (1.0 + venue_boost[i]) * price_factor * float(Region.PLACES[place]["price"]))


func district_prices() -> Array[int]:
	var out: Array[int] = []
	for d: Dictionary in Catalog.DISTRICTS:
		out.append(district_price(String(d["id"])))
	return out


func value_of(l: Lot) -> int:
	var b: Building = building_of(l)
	var k: Dictionary = Catalog.LOT_KINDS[l.kind]
	var mult: float = float(k["mult"])
	if l.kind == "venue" and l.venture != "":
		mult = float(Catalog.venture(l.venture)["wall"])
	var v: float = float(l.surface) * float(district_price(b.district)) * mult
	v *= Catalog.STANDING_MULT[clampi(l.standing, 1, 5)]
	v *= 0.8 + 0.2 * clampf(l.condition, 0.0, 100.0) / 100.0
	v *= Catalog.DPE_MULT[clampi(l.dpe, 0, 6)]
	v *= l.quality
	if l.has_spa:
		v *= 1.07
	if l.is_new:
		v *= 1.04
	if l.venture != "":
		v += float(Ventures.goodwill(self, l))  # fonds de commerce
	return int(round(v / 1000.0)) * 1000


func plot_value(b: Building) -> int:
	return int(round(float(b.sdp_max) * float(district_price(b.district)) * 0.36 / 1000.0)) * 1000


## Loyer hebdomadaire de référence en haute saison (février).
func fair_week(l: Lot, mode: String = "saison") -> int:
	var f: float = float(value_of(l)) * 0.0041
	var b: Building = building_of(l)
	f *= 0.85 + 0.15 * float(Catalog.district(b.district)["ski"])
	if mode == "luxe":
		f *= 1.35
	elif mode == "hotel":
		f *= 1.2
	return int(round(f / 10.0)) * 10


## Frais d'exploitation selon le mode (part des recettes).
static func mode_fee(mode: String) -> float:
	if mode == "luxe":
		return Catalog.CONCIERGE_FEE
	if mode == "hotel":
		return HOTEL_COSTS
	return Catalog.SEASON_COSTS


## Exploitation hôtelière : personnel, restaurant, linge, commissions.
const HOTEL_COSTS: float = 0.55


## Nombre de chambres d'un hôtel (une chambre pour 32 m²).
static func hotel_rooms(l: Lot) -> int:
	return maxi(1, l.surface / 32)


## Loyer mensuel de référence à l'année (bail commercial pour les locaux et l'hôtel).
func fair_month(l: Lot) -> int:
	var y: float = 0.0033
	if l.kind in ["commerce", "hotel", "venue"]:
		y = 0.0052
	elif l.kind == "garage" or l.kind == "parking":
		y = 0.0047
	elif l.social:
		y = 0.0026  # loyer plafonné
	var f: float = float(value_of(l)) * y
	if city != null and l.can_season():
		f *= 1.0 + 0.06 * city.people.tier_tension(Population.tier_of(l.standing))   # pénurie ou vacance dans ce standing
	if l.venture != "":
		# Location-gérance : loyer des murs plus 40 % du résultat de l'affaire.
		var walls: float = float(value_of(l) - Ventures.goodwill(self, l))
		f = walls * 0.0042 + 0.4 * float(maxi(0, Ventures.est_month_profit(self, l)))
	return int(round(f / 10.0)) * 10


func rent_modes(l: Lot) -> Array[String]:
	if l.kind in ["commerce", "garage", "parking", "venue"] or l.social:
		return ["annee"]
	if l.kind == "hotel":
		return ["annee", "hotel"]
	var out: Array[String] = ["saison", "annee"]
	if l.standing >= 4:
		out.append("luxe")
	return out


## Frais de l'agence de gestion (part des loyers encaissés).
const AGENCY_FEE: float = 0.07


## L'agence remet le loyer au prix du marché et soigne la note : prix juste, jamais au-delà.
func _agency_adjust(l: Lot) -> void:
	var fair: int = fair_month(l) if l.rent_mode == "annee" else fair_week(l, l.rent_mode)
	if l.rent_mode == "annee" and l.tenant:
		return  # bail en cours : on ne touche pas au loyer
	l.rent_price = int(round(float(fair) * 0.98 / 10.0)) * 10


## Part des loyers prise par qui gère le bien : majordome, agence, ou personne.
func _manager_fee(l: Lot) -> float:
	if Butler.handles(self, l):
		return Butler.fee(self)
	return AGENCY_FEE if l.agency else 0.0


func set_agency(l: Lot, on: bool) -> void:
	l.agency = on
	if on and l.rent_mode != "":
		_agency_adjust(l)
	changed.emit()


## Clientèle attirée par un bien selon le mode de location, le standing, la taille et le quartier.
func clientele(l: Lot, mode: String = "") -> String:
	var m: String = mode if mode != "" else l.rent_mode
	if m == "hotel":
		return "Touristes, familles et séminaires"
	if l.venture != "":
		return "Exploitant en gérance" if m == "annee" else "Skieurs, familles et habitants"
	if l.kind == "garage" or l.kind == "parking":
		return "Résidents et propriétaires de chalets"
	if l.social:
		return "Saisonniers et jeunes actifs"
	if l.kind == "commerce" or l.kind == "hotel":
		return "Commerçants et exploitants"
	match m:
		"annee":
			return "Saisonniers et habitants"
		"luxe":
			return "Clientèle internationale fortunée"
	if l.standing >= 4 or l.has_spa:
		return "Clientèle aisée"
	if l.surface >= 45:
		return "Familles"
	if float(Catalog.district(building_of(l).district)["ski"]) >= 0.8:
		return "Groupes d'amis skieurs"
	return "Couples et petits budgets"


const REVIEWS_GOOD: Array[String] = ["Emplacement parfait, on reviendra l'hiver prochain.", "Impeccable, chaleureux, la vue est magique.",
	"Hôte réactif et logement très propre : rien à redire.", "Ski aux pieds ou presque, un vrai bonheur."]
const REVIEWS_MID: Array[String] = ["Bon séjour, mais la déco commence à dater.", "Correct pour le prix, literie à revoir.",
	"Agréable, un peu bruyant le soir.", "Bien situé, quelques petites réparations à faire."]
const REVIEWS_BAD: Array[String] = ["Trop cher pour ce que c'est.", "Logement fatigué : chauffage capricieux, moquette usée.",
	"Déçus : rien ne correspond aux photos.", "Propreté insuffisante, nous ne reviendrons pas."]


func _write_review(l: Lot) -> void:
	var pool: Array[String] = REVIEWS_GOOD if l.rating >= 4.0 else (REVIEWS_MID if l.rating >= 2.8 else REVIEWS_BAD)
	var p: float = float(l.rent_price) / maxf(1.0, float(fair_month(l) if l.rent_mode == "annee" else fair_week(l, l.rent_mode)))
	var text: String = pool[rng.range_int(0, pool.size() - 1)]
	if l.rating < 2.8 and p > 1.15:
		text = REVIEWS_BAD[0]
	elif l.rating < 4.0 and l.condition < 50.0:
		text = REVIEWS_BAD[1]
	l.review = text
	l.review_by = clientele(l)


static func mode_name(mode: String) -> String:
	match mode:
		"saison":
			return "Location saisonnière"
		"annee":
			return "Location à l'année"
		"luxe":
			return "Conciergerie de luxe"
		"hotel":
			return "Exploitation hôtelière"
		"exploit":
			return "Exploitation en direct"
	return "Libre"


## Estimation du loyer mensuel moyen sur l'année (pour la banque et les fiches).
func est_month_rent(l: Lot, mode: String = "", price: int = -1) -> int:
	var m: String = mode if mode != "" else l.rent_mode
	if m == "":
		m = rent_modes(l)[0]
	if m == "exploit":
		return Ventures.est_month_profit(self, l)
	if m == "annee":
		var p: int = price if price >= 0 else (l.rent_price if l.rent_mode == "annee" else fair_month(l))
		return int(float(p) * 0.92)
	var wk: int = price if price >= 0 else (l.rent_price if l.rent_mode == m else fair_week(l, m))
	var occ_year: float = 0.0
	for mi: int in 12:
		occ_year += _occupancy(l, m, wk, mi, 1.0)
	var gross: float = float(wk) / 7.0 * 30.0 * occ_year / 12.0
	return int(gross * (1.0 - mode_fee(m)))


func _occupancy(l: Lot, mode: String, week_price: int, mi: int, boost: float, bare: bool = false) -> float:
	var b: Building = building_of(l)
	var dist: Dictionary = Catalog.district(b.district)
	var demand: float = season_demand(mi) * boost * (0.7 + station_attract() / 200.0)
	if mode == "hotel":
		demand = maxf(demand, 0.38)  # séminaires et groupes remplissent l'intersaison
	var appeal: float = 0.72 + 0.22 * float(dist["ski"]) + 0.1 * float(dist["view"]) + 0.07 * float(l.standing - 3)
	if l.has_spa:
		appeal += 0.1
	if l.condition < 50.0:
		appeal -= (50.0 - l.condition) / 90.0
	var fair: float = maxf(1.0, float(fair_week(l, mode)))
	var p: float = float(week_price) / fair
	var pf: float = clampf(1.0 - 1.5 * (p - 1.0), 0.0, 1.35)
	var occ: float = demand * appeal * pf * (1.1 if mode == "luxe" else 1.0)
	return clampf(occ * (1.0 + (0.0 if bare else Butler.fill(self, l))), 0.0, 0.97)


## Demande touristique du mois : l'été compte davantage au bord d'un lac ou sur un balcon ensoleillé.
func season_demand(mi: int) -> float:
	var d: float = Catalog.SEASON_DEMAND[mi]
	if city != null and mi >= 5 and mi <= 8:
		d = lerpf(d, [0.62, 0.95, 1.0, 0.50][mi - 5], float(Region.PLACES[place]["summer"]))
	return d


## Patrimoine de tout le groupe : ce village et les autres.
func group_worth() -> int:
	return net_worth() + (region.others_worth(self) if region != null else 0)


func net_worth() -> int:
	var w: int = cash
	for l: Lot in lots:
		if l.owner == 0:
			w += value_of(l) - l.loan_left
	for b: Building in buildings:
		if b.is_plot() and b.plot_owner == 0:
			w += plot_value(b) + b.cost_paid
	if city != null:
		w += int(city.pending(self)["paid"])   # chantiers : comptés au prix de revient, moins le prêt à venir
		w += city.land_value(self) - city.credit_debt()
		w += firms.value(self) - firms.loan_debt() + firms.deposit + rivals.deals_value() + Sectors.worth(city)
		w += casino.worth(self) - casino.loan_left()
		w += prestige.worth(self) - empire.minor_debt()
	return w + markets.value()


func rival_worth(i: int) -> int:
	return rival_cash[i] + rivals.assets(self, i)


func rival_count(i: int) -> int:
	var n: int = 0
	for l: Lot in lots:
		if l.owner == i + 1:
			n += 1
	return n


# =============================================================================================
# Banque
# =============================================================================================

## Salaire du joueur : une seule fois, là où il se trouve.
func salary() -> int:
	return 0 if branch else Catalog.SALARY


func monthly_income() -> int:
	var inc: int = salary()
	for l: Lot in lots:
		if l.owner == 0 and l.rent_mode != "":
			inc += int(float(est_month_rent(l)) * 0.8)
	if city != null:
		for so: Dictionary in Sectors.active(city):
			inc += int(float(Sectors.year(self, so)) / 12.0 * 0.7)
		inc += int(float(maxi(0, Resort.year_net(city.domain, city))) / 12.0 * 0.7)   # le domaine skiable rassure la banque
		for f: Dictionary in firms.mine():
			inc += int(float(maxi(0, firms.year_net(self, f))) / 12.0 * float(f["share"]) * 0.5)
		if casino.is_open(self):
			inc += int(float(maxi(0, int(casino.year(self)["net"]))) / 12.0 * 0.5)
	return inc


func monthly_debt() -> int:
	var s: int = city.credit_monthly() if city != null else 0
	s += firms.loan_monthly() + casino.monthly
	for l: Lot in lots:
		if l.owner == 0:
			s += l.loan_monthly
	return s


## Mensualité que les revenus permettent encore d'ajouter, chantiers en cours compris (loyers attendus et prêts à venir).
func borrow_room() -> int:
	var income: int = monthly_income()
	var debt: int = monthly_debt()
	if city != null:
		var pend: Dictionary = city.pending(self)
		income += int(float(int(pend["rent"])) * 0.8)
		debt += int(pend["monthly"])
	return int(float(income) * Catalog.DEBT_RATIO) - debt + (region.backing(self) if region != null else 0)


## Capital restant dû, prêts des chantiers en cours compris.
func total_debt() -> int:
	var s: int = int(city.pending(self)["debt"]) + city.credit_debt() if city != null else 0
	s += firms.loan_debt() + casino.loan_left()
	for l: Lot in lots:
		if l.owner == 0:
			s += l.loan_left
	return s


func loan_rate(years: int) -> float:
	match years:
		15:
			return rate - 0.25
		25:
			return rate + 0.3
	return rate


## Devis d'achat : prix, frais, apport, prêt, mensualité, accord de la banque.
func quote(l: Lot, price: int, down_pct: float, years: int) -> Dictionary:
	var notary: int = int(float(price) * (Catalog.NOTARY_NEW if l.is_new else Catalog.NOTARY_OLD))
	var dp: float = clampf(down_pct, Catalog.DOWN_MIN, 1.0)
	var down: int = int(float(price) * dp)
	var loan: int = price - down
	var r: float = loan_rate(years)
	var monthly: int = Catalog.monthly_payment(loan, r, years)
	var income: int = monthly_income() + int(float(est_month_rent(l)) * 0.8)
	var max_pay: int = int(float(income) * Catalog.DEBT_RATIO)
	var need: int = down + notary
	var reason: String = ""
	if need > cash:
		reason = "Apport et frais de notaire : il manque %s." % Catalog.money(need - cash)
	elif monthly > 0 and monthly > borrow_room() + int(float(est_month_rent(l)) * 0.8 * Catalog.DEBT_RATIO):
		reason = "La banque refuse : mensualités au-delà de %s de vos revenus." % Catalog.pct(Catalog.DEBT_RATIO)
	return {"price": price, "notary": notary, "down": down, "loan": loan, "rate": r, "years": years, "monthly": monthly,
		"need": need, "max_pay": max_pay, "ok": reason == "", "reason": reason}


## Renégociation possible si le taux du marché est passé au moins 0,4 point sous celui du prêt.
func can_renegotiate(l: Lot) -> bool:
	return l.owner == 0 and l.loan_left > 0 and loan_rate(20) <= l.loan_rate - 0.4


func renegotiate_fee(l: Lot) -> int:
	return int(round(_bank_fee(l) * (1.0 - team.effect(self, "courtier", "fee")) / 100.0)) * 100


## Frais de renégociation demandés par la banque, sans courtier.
func _bank_fee(l: Lot) -> float:
	return float(int(round(float(l.loan_left) * 0.01 / 100.0)) * 100 + 1500)


## Nouveau taux du moment sur 20 ans, contre 1 % du capital restant + frais de dossier.
func renegotiate(l: Lot) -> String:
	if not can_renegotiate(l):
		return "Le taux actuel n'est pas assez bas pour renégocier."
	var fee: int = renegotiate_fee(l)
	if cash - fee < 0:
		return "Il faut %s de trésorerie pour les frais." % Catalog.money(fee)
	cash -= fee
	acc["purchases"] = int(acc["purchases"]) + fee
	team.book("courtier", int(_bank_fee(l)) - fee)
	var old: float = l.loan_rate
	l.loan_rate = loan_rate(20)
	l.loan_monthly = Catalog.monthly_payment(l.loan_left, l.loan_rate, 20)
	push_news("Prêt renégocié : %s passe de %s à %s." % [l.title(), Catalog.pct(old / 100.0, 2), Catalog.pct(l.loan_rate / 100.0, 2)], "good")
	changed.emit()
	return ""


## Remboursement anticipé (pénalité de 2 % du capital restant).
func repay_loan(l: Lot) -> String:
	if l.owner != 0 or l.loan_left <= 0:
		return "Aucun prêt sur ce bien."
	var due: int = l.loan_left + int(float(l.loan_left) * 0.02)
	if cash - due < 0:
		return "Il faut %s de trésorerie." % Catalog.money(due)
	cash -= due
	acc["purchases"] = int(acc["purchases"]) + due
	l.loan_left = 0
	l.loan_monthly = 0
	flags["loan_paid"] = true
	push_news("Prêt soldé par anticipation : %s n'a plus de dette." % l.title(), "good")
	_check_objectives()
	changed.emit()
	return ""


## Plus grosse mensualité encore acceptée par la banque.
func room_monthly() -> int:
	return maxi(0, borrow_room())


# =============================================================================================
# Achat
# =============================================================================================

## Offre au vendeur : "accepted", "counter" (contre-proposition dans "counter") ou "refused".
func make_offer(l: Lot, offer: int) -> Dictionary:
	if not l.listed or l.owner == 0:
		return {"result": "refused", "text": "Ce bien n'est plus à vendre."}
	if offer >= l.seller_min:
		return {"result": "accepted", "price": offer, "text": "Le vendeur accepte votre offre."}
	var gap: float = float(l.seller_min - offer) / float(l.ask)
	l.refusals += 1
	if gap < 0.07 and l.refusals <= 2:
		var counter: int = int(round(float(offer + l.ask) * 0.5 / 1000.0)) * 1000
		counter = maxi(counter, l.seller_min)
		l.ask = counter
		return {"result": "counter", "price": counter, "text": "Le vendeur fait une contre-proposition à %s." % Catalog.money(counter)}
	l.seller_min = mini(l.ask, int(float(l.seller_min) * 1.02))
	return {"result": "refused", "text": "Offre refusée : le vendeur la juge trop basse."}


## Signature chez le notaire. Renvoie "" si tout va bien, sinon la raison du refus.
func buy(l: Lot, price: int, down_pct: float, years: int) -> String:
	if l.owner == 0:
		return "Vous possédez déjà ce bien."
	if not l.listed:
		return "Ce bien n'est plus à vendre."
	var q: Dictionary = quote(l, price, down_pct, years)
	if not bool(q["ok"]):
		return String(q["reason"])
	cash -= int(q["need"])
	if l.owner > 0:
		rival_cash[l.owner - 1] += price
	l.owner = 0
	l.listed = false
	l.buy_price = price + int(q["notary"])
	l.buy_day = day
	l.invested = 0
	l.loan_left = int(q["loan"])
	l.loan_rate = float(q["rate"])
	l.loan_monthly = int(q["monthly"])
	l.rent_mode = ""
	l.tenant = false
	l.selling = false
	if l.venture != "":
		l.rent_mode = "exploit"  # on reprend l'affaire avec son personnel
		l.agency = false
		flags["venture"] = true
		Ventures.refresh_effects(self)
	acc["purchases"] = int(acc["purchases"]) + int(q["need"])
	stats["bought"] = int(stats["bought"]) + 1
	flags["bought"] = true
	push_news("Acte signé : %s, %s, pour %s." % [l.title(), building_of(l).name, Catalog.money(price)], "good")
	_check_objectives()
	changed.emit()
	return ""


func buy_plot(b: Building) -> String:
	if b.plot_owner == 0:
		return "Ce terrain est déjà à vous."
	if not b.plot_listed:
		return "Ce terrain n'est pas à vendre."
	var price: int = plot_value(b)
	var total: int = price + int(float(price) * Catalog.NOTARY_OLD)
	if total > cash:
		return "Paiement comptant exigé pour du foncier nu : il manque %s." % Catalog.money(total - cash)
	cash -= total
	b.plot_owner = 0
	b.plot_listed = false
	b.plot_price = total
	acc["purchases"] = int(acc["purchases"]) + total
	flags["plot"] = true
	push_news("Vous achetez le %s (%s m², %s m² constructibles)." % [b.name, Catalog.group(b.plot_area), Catalog.group(b.sdp_max)], "good")
	_check_objectives()
	changed.emit()
	return ""


# =============================================================================================
# Location
# =============================================================================================

func set_rent(l: Lot, mode: String, price: int) -> String:
	if l.owner != 0:
		return "Ce bien n'est pas à vous."
	if mode == "exploit":
		return Ventures.open_in(self, l, l.venture)
	if mode != "" and l.dpe >= 6:
		return "DPE G : la location est interdite. Faites des travaux d'isolation."
	if mode != "" and not rent_modes(l).has(mode):
		return "Ce mode de location n'est pas possible pour ce bien."
	if l.selling and mode != "":
		l.selling = false
	l.rent_mode = mode
	l.rent_price = maxi(0, price)
	l.tenant = false
	if mode != "":
		flags["rented"] = true
		_check_objectives()
	changed.emit()
	return ""


# =============================================================================================
# Travaux
# =============================================================================================

func works_for(l: Lot) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w: Dictionary in Catalog.WORKS:
		if w.has("only") and not (w["only"] as Array).has(l.kind):
			continue
		if String(w["id"]) == "spa" and l.has_spa:
			continue
		if String(w["id"]) == "luxe" and l.standing >= 5:
			continue
		if String(w["id"]) == "energy" and l.dpe <= 1:
			continue
		if String(w["id"]) == "split" and l.surface < 60:
			continue
		if String(w["id"]) == "extend" and l.extended:
			continue
		if String(w["id"]) == "convert" and l.venture != "":
			continue
		out.append(w)
	return out


func works_cost(l: Lot, w: Dictionary, artisan: int, with_team: bool = true) -> int:
	var base: float = float(l.surface) * float(w["cost"]) + float(w.get("flat", 0))
	if l.kind == "hotel":
		base *= 0.6
	return int(round(base * float(Catalog.ARTISANS[artisan]["cost"]) * firms.works_factor(self) * (team.reno_factor(self) if with_team else 1.0) / 100.0)) * 100


func works_days(w: Dictionary, artisan: int) -> int:
	return maxi(5, int(round(float(w["days"]) * float(Catalog.ARTISANS[artisan]["time"]) * team.speed(self))))


func start_works(l: Lot, wid: String, artisan: int) -> String:
	if l.owner != 0:
		return "Ce bien n'est pas à vous."
	if l.in_works():
		return "Un chantier est déjà en cours."
	var w: Dictionary = Catalog.work(wid)
	if wid == "extend" and mairie < 35.0:
		return "Permis refusé : la mairie vous boude (relation %d / 100, il faut 35)." % int(mairie)
	var cost: int = works_cost(l, w, artisan)
	var upfront: int = int(float(cost) * 0.4)
	if cash - upfront < Catalog.OVERDRAFT_LIMIT:
		return "Trésorerie insuffisante pour l'acompte de %s." % Catalog.money(upfront)
	cash -= upfront
	acc["works"] = int(acc["works"]) + upfront
	l.work_id = wid
	l.work_artisan = artisan
	l.work_cost = cost
	l.work_days_total = works_days(w, artisan)
	l.work_paid = upfront
	team.order_reno(cost)
	team.book("architecte", works_cost(l, w, artisan, false) - cost)
	var risk: float = float(Catalog.ARTISANS[artisan]["risk"])
	var roll: float = rng.next_float()
	if roll < risk:
		var late: float = rng.range_float(1.25, 1.6)
		var over: float = rng.range_float(1.12, 1.3)
		if roll < risk * (1.0 - team.effect(self, "travaux", "risk")):
			l.work_days_total = int(float(l.work_days_total) * late)
			l.work_cost = int(float(l.work_cost) * over)
		else:
			team.book("travaux", int(float(cost) * (over - 1.0)))   # dérapage évité par le conducteur de travaux
	l.work_days_left = l.work_days_total
	l.tenant = false
	l.selling = false
	flags["works"] = true
	stats["works"] = int(stats["works"]) + 1
	push_news("Chantier lancé : %s, %s (%d jours)." % [String(w["name"]).to_lower(), building_of(l).name, l.work_days_total], "info")
	_check_objectives()
	changed.emit()
	return ""


func _finish_works(l: Lot) -> void:
	var w: Dictionary = Catalog.work(l.work_id)
	# L'acompte vraiment versé (0 : partie d'avant cette donnée, recalculé), même si une remise a changé pendant les travaux.
	var paid: int = l.work_paid if l.work_paid > 0 else int(float(works_cost(l, w, l.work_artisan)) * 0.4)
	var rest: int = l.work_cost - paid
	cash -= rest
	acc["works"] = int(acc["works"]) + rest
	var c: int = int(w["cond"])
	l.condition = 100.0 if c >= 100 else minf(100.0, l.condition + float(c))
	l.standing = clampi(l.standing + int(w["standing"]), 1, 5)
	l.dpe = clampi(l.dpe + int(w["dpe"]), 0, 6)
	if String(w["id"]) == "spa":
		l.has_spa = true
	if l.kind == "ferme" and String(w["id"]) in ["full", "luxe"]:
		mairie = minf(100.0, mairie + 3.0)
	if String(w["id"]) == "extend":
		l.surface = int(round(float(l.surface) * 1.25))
		l.extended = true
		flags["extend_done"] = true
		mairie = maxf(0.0, mairie - 2.0)
	var twin: Lot = null
	if String(w["id"]) == "split":
		twin = _split_lot(l)
		flags["split_done"] = true
	if String(w["id"]) == "convert":
		l.kind = home_kind(l.surface)
		l.rent_mode = ""
		flags["converted"] = true
	l.invested += l.work_cost
	var extra: String = ""
	if float(l.work_cost) > float(paid) / 0.4 * 1.02 + 5.0:
		extra = " Mauvaise surprise sur le chantier : facture plus lourde que prévu."
	if twin != null:
		push_news("Division terminée : %s et %s, %s. Estimation totale %s.%s" % [l.title(), twin.title(), building_of(l).name,
			Catalog.money(value_of(l) + value_of(twin)), extra], "good")
	else:
		push_news("Travaux terminés : %s, %s. Nouvelle estimation %s.%s" % [String(w["name"]).to_lower(), building_of(l).name,
			Catalog.money(value_of(l)), extra], "good")
	l.work_id = ""
	l.work_days_left = 0
	l.work_paid = 0
	flags["works_done"] = true


# --- Copropriété : ravalement de l'immeuble ------------------------------------------------------

## Part des lots détenus par le joueur dans un immeuble (0 à 1).
func owner_share(b: Building) -> float:
	if b.lots.size() < 2:
		return 0.0
	var n: int = 0
	for id: int in b.lots:
		if lots[id].owner == 0:
			n += 1
	return float(n) / float(b.lots.size())


func restore_cost(b: Building) -> int:
	var s: int = 0
	for id: int in b.lots:
		s += lots[id].surface
	return int(round(float(s) * 160.0 / 1000.0)) * 1000


## Ravalement : majoritaire, le joueur fait voter les travaux et en paie la totalité (simplification).
func restore_building(b: Building) -> String:
	if b.restored:
		return "Le ravalement est déjà fait."
	if owner_share(b) < 0.5:
		return "Il faut détenir au moins la moitié des lots pour faire voter le ravalement."
	var cost: int = restore_cost(b)
	if cash - cost < Catalog.OVERDRAFT_LIMIT:
		return "Trésorerie insuffisante (%s)." % Catalog.money(cost)
	cash -= cost
	acc["works"] = int(acc["works"]) + cost
	for id: int in b.lots:
		var l: Lot = lots[id]
		l.condition = minf(100.0, l.condition + 20.0)
		l.quality *= 1.06
		if l.owner == 0:
			l.invested += int(float(cost) / float(b.lots.size()))
	b.restored = true
	mairie = minf(100.0, mairie + 2.0)
	flags["restored"] = true
	push_news("Ravalement voté et réalisé : %s a retrouvé sa superbe (+6 %% sur chaque lot)." % b.name, "good")
	_check_objectives()
	changed.emit()
	return ""


## Type de logement selon la surface.
static func home_kind(surface: int) -> String:
	return "studio" if surface < 30 else ("t2" if surface < 50 else ("t3" if surface < 76 else "duplex"))


## Estimation (totale) du bien une fois les travaux finis, pour aider à choisir.
func value_after(l: Lot, wid: String) -> int:
	var w: Dictionary = Catalog.work(wid)
	var c: Lot = Lot.from_dict(l.to_dict())
	var cd: int = int(w["cond"])
	c.condition = 100.0 if cd >= 100 else minf(100.0, c.condition + float(cd))
	c.standing = clampi(c.standing + int(w["standing"]), 1, 5)
	c.dpe = clampi(c.dpe + int(w["dpe"]), 0, 6)
	if wid == "spa":
		c.has_spa = true
	if wid == "extend":
		c.surface = int(round(float(c.surface) * 1.25))
	if wid == "convert":
		c.kind = home_kind(c.surface)
	if wid == "split":
		var half: int = c.surface / 2
		c.kind = "studio" if half < 30 else ("t2" if half < 50 else "t3")
		c.surface = half
		c.quality *= 1.08
		return value_of(c) * 2
	return value_of(c)


## Coupe un lot en deux logements (plan optimisé : +8 % de qualité). Le prêt reste sur le premier lot.
func _split_lot(l: Lot) -> Lot:
	var half: int = l.surface / 2
	var k: String = "studio" if half < 30 else ("t2" if half < 50 else "t3")
	var twin: Lot = Lot.from_dict(l.to_dict())
	twin.id = lots.size()
	twin.label = l.label + " bis"
	twin.loan_left = 0
	twin.loan_monthly = 0
	twin.rent_mode = ""
	twin.rent_price = 0
	twin.tenant = false
	twin.review = ""
	twin.work_id = ""
	twin.work_days_left = 0
	twin.has_spa = false
	for x: Lot in [l, twin]:
		x.kind = k
		x.surface = half
		x.quality *= 1.08
		x.buy_price = l.buy_price / 2
		# Le coût du chantier est ajouté ensuite au premier lot : on le répartit à parts égales.
		x.invested = (l.invested + l.work_cost) / 2 if x == twin else (l.invested - l.work_cost) / 2
	lots.append(twin)
	building_of(l).lots.append(twin.id)
	return twin


# =============================================================================================
# Revente
# =============================================================================================

func list_for_sale(l: Lot, price: int) -> String:
	if l.owner != 0:
		return "Ce bien n'est pas à vous."
	if l.in_works():
		return "Attendez la fin du chantier pour vendre."
	l.selling = true
	l.sell_ask = price
	l.rent_mode = ""
	l.tenant = false
	push_news("Mis en vente : %s, %s, à %s." % [l.title(), building_of(l).name, Catalog.money(price)], "info")
	changed.emit()
	return ""


func cancel_sale(l: Lot) -> void:
	l.selling = false
	changed.emit()


## Simulation de la vente : impôt sur la plus-value, remboursement du prêt, frais d'agence.
func sale_breakdown(l: Lot, price: int) -> Dictionary:
	var agency: int = int(float(price) * Catalog.AGENCY_SALE)
	var cost_basis: int = l.buy_price + l.invested
	var gain: int = price - agency - cost_basis
	if firms.structure >= 1:
		# Société : pas d'abattement pour durée, et les amortissements déduits reviennent dans le gain imposable.
		var raw: int = int(float(maxi(0, gain + int(firms.amort.get(str(l.id), 0)))) * Firms.FIRM_TAX)
		var due: int = team.after_tax(self, raw, false)
		var pen: int = int(float(l.loan_left) * 0.02)
		return {"price": price, "agency": agency, "gain": gain, "tax": due, "loan": l.loan_left, "penalty": pen,
			"net": price - agency - due - l.loan_left - pen, "abate": 0.0, "team_cut": raw - due}
	var years_held: float = float(day - l.buy_day) / 360.0
	var abate: float = clampf(years_held * Catalog.GAIN_ABATE_PER_YEAR, 0.0, 1.0)
	var gross_tax: int = int(float(maxi(0, gain)) * Catalog.GAIN_TAX * (1.0 - abate))
	var tax: int = team.after_tax(self, gross_tax, false)
	var penalty: int = int(float(l.loan_left) * 0.02)
	var net: int = price - agency - tax - l.loan_left - penalty
	return {"price": price, "agency": agency, "gain": gain, "tax": tax, "loan": l.loan_left, "penalty": penalty, "net": net, "abate": abate, "team_cut": gross_tax - tax}


func _complete_sale(l: Lot, price: int, express: bool) -> void:
	var s: Dictionary = sale_breakdown(l, price)
	cash += int(s["net"])
	acc["sales"] = int(acc["sales"]) + int(s["net"])
	team.book("fiscaliste", int(s["team_cut"]))
	stats["sold"] = int(stats["sold"]) + 1
	stats["gains"] = int(stats["gains"]) + int(s["gain"])
	if int(s["gain"]) > 0:
		flags["sold_gain"] = true
	var who: String = "un marchand de biens" if express else "un acquéreur"
	push_news("Vendu à %s : %s, %s, %s. Plus-value %s, net encaissé %s." % [who, l.title(), building_of(l).name,
		Catalog.money(price), Catalog.money(int(s["gain"])), Catalog.money(int(s["net"]))], "good" if int(s["gain"]) >= 0 else "bad")
	firms.amort.erase(str(l.id))
	l.owner = -1
	l.selling = false
	l.rent_mode = ""
	l.tenant = false
	l.loan_left = 0
	l.loan_monthly = 0
	l.invested = 0
	l.buy_price = 0
	l.listed = false
	_check_objectives()
	changed.emit()


func sell_express(l: Lot) -> String:
	if l.owner != 0 or l.in_works():
		return "Vente impossible pour l'instant."
	_complete_sale(l, int(float(value_of(l)) * 0.86 / 1000.0) * 1000, true)
	return ""


# =============================================================================================
# Terrains et programmes neufs
# =============================================================================================

func programs_for(b: Building) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in Catalog.PROGRAMS:
		if int(p["sdp"]) <= b.sdp_max:
			out.append(p)
	return out


## Standing réellement retenu pour un programme (plafonds et planchers du programme).
static func program_standing(p: Dictionary, standing: int) -> int:
	return clampi(standing, int(p.get("min_standing", 1)), int(p.get("max_standing", 5)))


## Coût restant à la charge du promoteur (aide de la mairie déduite).
func program_cost(p: Dictionary, standing: int, with_team: bool = true) -> int:
	var st: int = program_standing(p, standing)
	var c: float = float(p["sdp"]) * float(Catalog.BUILD_COST[st]) * 1.08 * float(p.get("cost_mult", 1.0)) * (1.0 - float(p.get("subsidy", 0.0)))
	if with_team:
		c *= 1.0 - team.effect(self, "architecte", "build")
	return int(round(c / 1000.0)) * 1000


func program_unit_value(b: Building, p: Dictionary, standing: int) -> int:
	var st: int = program_standing(p, standing)
	var unit_m2: float = float(p["sdp"]) / float(p["lots"]) * 0.88
	var k: Dictionary = Catalog.LOT_KINDS[String(p["kind"])]
	var mult: float = float(k["mult"])
	if p.has("venture"):
		mult = float(Catalog.venture(String(p["venture"]))["wall"])
	var v: float = unit_m2 * float(district_price(b.district)) * mult * Catalog.STANDING_MULT[st] * 1.04 * 1.05
	if p.has("pool"):
		v *= 1.07
	if p.has("social"):
		v *= 0.8
	if p.has("venture"):
		# Fonds de commerce : estimé sur un établissement neuf type, à la gamme du quartier.
		var probe: Lot = Lot.new()
		probe.kind = "venue"
		probe.venture = String(p["venture"])
		probe.surface = int(unit_m2)
		probe.building = b.id
		probe.v_gamme = Ventures.ideal_gamme(b.district)
		probe.condition = 100.0
		probe.rating = 4.0
		v += float(Ventures.goodwill(self, probe))
	return int(round(v / 1000.0)) * 1000


func permit_chance(b: Building, p: Dictionary) -> float:
	return clampf(0.45 + mairie / 220.0 + float(p["mairie"]) / 60.0 + 0.1 * float(b.permit_tries), 0.1, 0.97)


func start_program(b: Building, pid: String, standing: int) -> String:
	if b.plot_owner != 0 or b.kind != "plot":
		return "Il faut posséder un terrain libre."
	var p: Dictionary = Catalog.program(pid)
	if rank() < int(p["rank"]):
		return "Programme réservé au rang %s." % String(Catalog.RANKS[int(p["rank"])]["name"])
	if int(p["sdp"]) > b.sdp_max:
		return "Le plan d'urbanisme limite ce terrain à %s m²." % Catalog.group(b.sdp_max)
	var st: int = program_standing(p, standing)
	var fee: int = int(float(program_cost(p, st)) * 0.02)
	if cash - fee < Catalog.OVERDRAFT_LIMIT:
		return "Il faut %s pour l'architecte et le dossier de permis." % Catalog.money(fee)
	cash -= fee
	acc["build"] = int(acc["build"]) + fee
	b.program = pid
	b.prog_standing = st
	b.phase = "permit"
	b.days_total = 20
	b.days_left = 20
	b.cost_total = program_cost(p, st)
	b.cost_paid = fee
	b.presold = 0
	flags["permit_asked"] = true
	push_news("Permis de construire déposé : %s sur le %s. Réponse de la mairie dans 20 jours." % [String(p["name"]).to_lower(), b.name], "info")
	changed.emit()
	return ""


func presell(b: Building, count: int) -> String:
	if b.phase != "build":
		return "La vente sur plan s'ouvre une fois le permis obtenu."
	var p: Dictionary = Catalog.program(b.program)
	if p.has("venture"):
		return "Un établissement ne se vend pas sur plan."
	var n: int = mini(count, int(p["lots"]) - b.presold)
	if n <= 0:
		return "Tous les lots sont déjà vendus."
	var unit: int = int(float(program_unit_value(b, p, b.prog_standing)) * 0.92)
	b.presale_unit = unit
	b.presold += n
	var now: int = int(float(unit) * 0.35) * n
	cash += now
	acc["sales"] = int(acc["sales"]) + now
	push_news("Vente sur plan : %d lot(s) à %s chacun. Acompte de 35 %% encaissé (%s)." % [n, Catalog.money(unit), Catalog.money(now)], "good")
	changed.emit()
	return ""


func _step_program(b: Building) -> void:
	var p: Dictionary = Catalog.program(b.program)
	b.days_left -= 1
	if b.phase == "permit":
		if b.days_left > 0:
			return
		if rng.next_float() < permit_chance(b, p):
			b.phase = "build"
			b.kind = "site"
			b.days_total = maxi(1, int(round(float(int(p["days"])) * team.speed(self))))
			b.days_left = b.days_total
			team.order_build(b.cost_total)
			team.book("architecte", program_cost(p, b.prog_standing, false) - b.cost_total)
			mairie = clampf(mairie + float(p["mairie"]) * 0.5, 0.0, 100.0)
			flags["permit"] = true
			push_news("Permis accordé pour le %s ! Les grues arrivent. Vente sur plan ouverte." % b.name, "good")
			_check_objectives()
		else:
			b.phase = ""
			b.permit_tries += 1
			b.program = ""
			push_news("Permis refusé pour le %s. Retravaillez le dossier : la prochaine demande aura plus de chances." % b.name, "bad")
		return
	# Chantier : coût étalé jour après jour.
	var daily: int = int(float(b.cost_total) / float(maxi(1, b.days_total)))
	cash -= daily
	b.cost_paid += daily
	acc["build"] = int(acc["build"]) + daily
	if b.days_left <= 0:
		_deliver(b, p)


func _deliver(b: Building, p: Dictionary) -> void:
	var n: int = int(p["lots"])
	var kind: String = String(p["kind"])
	b.kind = "chalet_luxe" if kind == "chalet_luxe" else ("chalet" if kind == "chalet" else ("residence" if b.program in ["residence", "palace"] else "immeuble"))
	if p.has("venture"):
		b.kind = "venue_" + String(p["venture"])
	elif kind == "parking":
		b.kind = "parking"
	b.floors = int(p["floors"])
	if b.kind == "venue_patinoire":
		b.w = 34.0
		b.d = 22.0
	elif b.kind.begins_with("venue_") or b.kind == "parking":
		b.w = 24.0
		b.d = 16.0
	if b.kind == "immeuble" or b.kind == "residence":
		b.w = clampf(sqrt(float(p["sdp"]) / float(b.floors)) * 1.5, 16.0, 36.0)
		b.d = clampf(float(p["sdp"]) / float(b.floors) / b.w, 11.0, 18.0)
	b.phase = "done"
	var unit_surface: int = int(float(p["sdp"]) / float(n) * 0.88)
	var unit_value: int = program_unit_value(b, p, b.prog_standing)
	var presale_rest: int = 0
	for i: int in n:
		var l: Lot = Lot.new()
		l.id = lots.size()
		l.building = b.id
		l.kind = kind
		l.label = ("Chalet entier" if n == 1 else "Lot %d" % (i + 1))
		l.surface = unit_surface
		l.standing = b.prog_standing
		l.condition = 100.0
		l.dpe = 0
		l.quality = 1.0
		l.is_new = true
		if p.has("social"):
			l.social = true
			l.quality = 0.8
			l.label = "Logement conventionné %d" % (i + 1)
		if p.has("pool"):
			l.has_spa = true
		if p.has("venture"):
			l.venture = String(p["venture"])
			l.label = "Établissement neuf"
			l.v_gamme = Ventures.ideal_gamme(b.district)
			l.rating = 4.0
		if kind == "parking":
			l.label = "Place %d" % (i + 1)
		if i < b.presold:
			l.owner = -1
			presale_rest += int(float(b.presale_unit) * 0.65)
		else:
			l.owner = 0
			l.buy_price = int(float(b.plot_price + b.cost_paid) / float(n))
			l.buy_day = day
			if l.venture != "":
				l.rent_mode = "exploit"
		lots.append(l)
		b.lots.append(l.id)
	cash += presale_rest
	acc["sales"] = int(acc["sales"]) + presale_rest
	b.cost_paid = 0
	b.plot_owner = -1
	stats["programs"] = int(stats["programs"]) + 1
	flags["delivered"] = true
	flags["delivered_" + b.program] = true
	Ventures.refresh_effects(self)
	var msg: String = "Livraison du %s : %d lot(s) neufs" % [b.name, n]
	if presale_rest > 0:
		msg += ", solde des ventes sur plan encaissé (%s)" % Catalog.money(presale_rest)
	push_news(msg + ". Valeur estimée par lot : %s." % Catalog.money(unit_value), "good")
	b.name = _program_name(b, p)
	_check_objectives()


func _program_name(b: Building, p: Dictionary) -> String:
	var names: Array[String] = ["Les Hauts du Sorbier", "Le Clos des Mélèzes", "Les Terrasses du Lac Blanc", "Le Domaine de l'Ourson",
		"Les Balcons d'Argent", "La Résidence du Torrent"]
	if String(p["kind"]).begins_with("chalet"):
		return "Chalet " + ["l'Étoile", "le Refuge d'Or", "les Cimes", "le Grand Bois", "l'Arolle Blanc"][b.id % 5]
	match b.program:
		"patinoire":
			return "Patinoire des " + ["Mélèzes", "Cimes", "Sorbiers"][b.id % 3]
		"spa":
			return "Spa " + ["les Bains du Sorbier", "l'Eau Vive", "Cristal"][b.id % 3]
		"parking":
			return "Parking " + ["des Mélèzes", "de la Combe", "du Torrent"][b.id % 3]
		"palace":
			return ["Le Palais des Cimes", "Les Jardins d'Altaïr", "Le Grand Sorbier"][b.id % 3]
		"social":
			return ["Résidence les Saisonniers", "Le Foyer des Mélèzes", "Résidence du Moulin"][b.id % 3]
	return names[b.id % names.size()]


# =============================================================================================
# Pas de temps
# =============================================================================================

func step_day() -> void:
	City.place = place
	day += 1
	_step_market()
	_step_rentals()
	Ventures.step_day(self)
	if not branch:
		markets.step_day(self)
	for l: Lot in lots:
		if l.owner == 0 and l.in_works():
			l.work_days_left -= 1
			if l.work_days_left <= 0:
				_finish_works(l)
	for b: Building in buildings:
		if b.plot_owner == 0 and (b.phase == "permit" or b.phase == "build"):
			_step_program(b)
	_step_player_sales()
	_step_listings()
	Auctions.step_day(self)
	if demand_boost_days > 0:
		demand_boost_days -= 1
		if demand_boost_days == 0:
			demand_boost = 1.0
	if law_days > 0:
		law_days -= 1
	Butler.step_day(self)
	team.step_day(self)
	firms.step_day(self)
	if city != null:
		casino.step_day(self)
		prestige.step_day(self)
		city.step_day(self)
		life.step_day(self)
		quarters.step_day(self)
		empire.step_day(self)
		Sectors.step_day(self)
		_check_guide()
	if region != null:
		region.step_day(self)
	if day % Catalog.DAYS_PER_MONTH == 0:
		_close_month()
	changed.emit()


func _step_market() -> void:
	for i: int in district_idx.size():
		var trend: float = 0.034 + (station_attract() - 62.0) * 0.002 - (rate - Catalog.START_RATE) * 0.035 + district_boost[i] * 0.6
		if city != null:
			trend += (firms.conj() - 1.0) * 0.15   # l'immobilier suit la conjoncture
			if trend > 0.0:
				trend *= clampf(1.0 - (district_idx[i] - 1.1) / 0.5, 0.12, 1.0)   # un marché déjà cher monte de moins en moins vite
		var noise: float = (rng.next_float() - 0.5) * 0.003
		district_idx[i] = clampf(district_idx[i] * (1.0 + trend / 360.0 + noise), 0.6, 3.0)
		district_boost[i] *= 0.996


func _step_rentals() -> void:
	var mi: int = month_index()
	var wear: float = 1.0 - team.effect(self, "travaux", "wear")
	for l: Lot in lots:
		if l.owner != 0 or l.rent_mode == "" or l.rent_mode == "exploit" or l.in_works():
			continue
		var held: bool = Butler.handles(self, l)
		var income: float = 0.0
		var cost: float = 0.0
		if l.rent_mode == "annee":
			if not l.tenant:
				var p: float = float(l.rent_price) / maxf(1.0, float(fair_month(l)))
				var chance: float = 0.07 * clampf(1.0 - 2.5 * (p - 1.0), 0.0, 1.6)
				if city != null and l.can_season():
					chance *= clampf(1.0 + 0.8 * city.people.tier_tension(Population.tier_of(l.standing)), 0.25, 1.8)
				if rng.next_float() < chance:
					l.tenant = true
					push_news("Nouveau locataire à l'année : %s, %s, %s par mois." % [l.title(), building_of(l).name, Catalog.money(l.rent_price)], "info")
			else:
				income = float(l.rent_price) / 30.0
				cost = income * _manager_fee(l)
				if held:
					team.book_rental(self, 0, int(cost))
				l.month_nights += 1.0
				l.condition = maxf(0.0, l.condition - 0.012 * wear)
				if rng.next_float() < 0.0018:
					l.tenant = false
					push_news("Votre locataire quitte %s (%s). Le bien est à relouer." % [l.title(), building_of(l).name], "info")
		else:
			var occ: float = _occupancy(l, l.rent_mode, l.rent_price, mi, demand_boost)
			income = occ * float(l.rent_price) / 7.0
			var fee: float = mode_fee(l.rent_mode)
			if law_days > 0 and l.rent_mode != "hotel":
				fee += 0.06
			fee += _manager_fee(l) - firms.linen_cut(self)
			cost = income * fee
			if held:
				var alone: float = _occupancy(l, l.rent_mode, l.rent_price, mi, demand_boost, true)
				team.book_rental(self, int(income * (1.0 - alone / maxf(0.001, occ))), int(income * _manager_fee(l)))
			l.month_nights += occ
			l.condition = maxf(0.0, l.condition - (0.015 + 0.04 * occ) * wear)
		var p2: float = float(l.rent_price) / maxf(1.0, float(fair_week(l, l.rent_mode) if l.rent_mode != "annee" else fair_month(l)))
		l.rating = clampf(2.4 + float(l.standing) * 0.38 + (l.condition - 60.0) / 40.0 - maxf(0.0, p2 - 1.0) * 2.5 + (0.3 if l.has_spa else 0.0), 1.0, 5.0)
		l.month_income += int(income)
		acc["rent"] = int(acc["rent"]) + int(income)
		acc["rent_costs"] = int(acc["rent_costs"]) + int(cost)
		cash += int(income) - int(cost)


func _step_player_sales() -> void:
	var heat: float = (0.75 + 0.5 * Catalog.SEASON_DEMAND[month_index()]) * clampf(1.0 - (rate - Catalog.START_RATE) * 0.15, 0.5, 1.3)
	for l: Lot in lots:
		if l.owner != 0 or not l.selling:
			continue
		var ratio: float = float(l.sell_ask) / maxf(1.0, float(value_of(l)))
		var chance: float = 0.042 * heat * clampf(1.0 - 4.0 * (ratio - 1.0), 0.03, 2.0)
		if rng.next_float() < chance:
			_complete_sale(l, l.sell_ask, false)


func list_private(l: Lot, motive: String = "") -> void:
	var v: float = float(value_of(l))
	var ask_k: float
	var min_k: float
	match motive:
		"pressé":
			ask_k = rng.range_float(0.9, 0.97)
			min_k = rng.range_float(0.86, 0.92)
		"succession":
			ask_k = rng.range_float(0.78, 0.87)
			min_k = rng.range_float(0.92, 0.97)
		_:
			ask_k = rng.range_float(0.99, 1.12)
			min_k = rng.range_float(0.9, 0.96)
	l.ask = int(round(v * ask_k / 1000.0)) * 1000
	l.seller_min = int(round(float(l.ask) * min_k / 1000.0)) * 1000
	l.motive = motive
	l.listed = true
	l.listed_day = day
	l.refusals = 0


func _step_listings() -> void:
	var listed: Array[Lot] = listings()
	# Nouvelles annonces.
	if listed.size() < TARGET_LISTINGS and rng.next_float() < 0.22:
		var pool: Array[Lot] = []
		for l: Lot in lots:
			if l.owner != 0 and not l.listed and l.kind != "hotel":
				pool.append(l)
		if not pool.is_empty():
			var pick: Lot = pool[rng.range_int(0, pool.size() - 1)]
			var r: float = rng.next_float()
			var motive: String = "succession" if r < 0.08 else ("pressé" if r < 0.24 else "")
			list_private(pick, motive)
			if motive == "succession":
				push_news("Bonne affaire : %s, %s, mis en vente dans le cadre d'une succession (%s)." % [pick.title(),
					building_of(pick).name, Catalog.money(pick.ask)], "deal")
	# Annonces expirées et achats des rivaux.
	for l2: Lot in listed:
		var age: int = day - l2.listed_day
		if age > 80:
			l2.listed = false
			continue
		if age < 5:
			continue
		for ri: int in Rivals.total(self):
			if rivals.gone[ri]:
				continue
			if l2.owner == ri + 1:
				continue
			if rng.next_float() > 0.014:
				continue
			if _rival_wants(ri, l2):
				rival_cash[ri] -= l2.ask
				if l2.owner > 0:
					rival_cash[l2.owner - 1] += l2.ask
				l2.owner = ri + 1
				l2.listed = false
				push_news("%s rachète %s, %s, pour %s." % [String(Catalog.RIVALS[ri]["name"]), l2.title(), building_of(l2).name,
					Catalog.money(l2.ask)], "rival")
				break
	# Les rivaux revendent parfois.
	if rng.next_float() < 0.03:
		var ri2: int = rng.range_int(0, Rivals.total(self) - 1)
		for l3: Lot in lots:
			if l3.owner == ri2 + 1 and not l3.listed and l3.kind != "hotel" and rng.next_float() < 0.3:
				list_private(l3, "")
				break


func _rival_wants(ri: int, l: Lot) -> bool:
	var r: Dictionary = Catalog.RIVALS[ri]
	var v: float = float(value_of(l))
	if float(l.ask) > v * float(r["cap"]) or rival_cash[ri] < l.ask:
		return false
	match String(r["taste"]):
		"luxe":
			return l.standing >= 4 or l.kind in ["chalet_luxe", "penthouse", "chalet"]
		"deal":
			return float(l.ask) <= v * 0.93
		"land":
			return l.standing <= 3 and float(l.ask) <= v * 0.97
		"firm":
			return l.kind in ["commerce", "venue"]
		"local":
			return l.kind in ["ferme", "chalet", "duplex"]
		_:
			return l.kind in ["studio", "t2", "commerce", "t3", "garage", "parking"]



# =============================================================================================
# Ventes aux enchères : règles dans sim/auctions.gd
# =============================================================================================

func auction_lot() -> Lot:
	return Auctions.lot(self)


func auction_days_left() -> int:
	return maxi(0, int(auction.get("end_day", day)) - day) if not auction.is_empty() else 0


func start_auction(l: Lot) -> void:
	Auctions.open(self, l)


# =============================================================================================
# Fin de mois
# =============================================================================================

func _reset_acc() -> void:
	acc = {"rent": 0, "rent_costs": 0, "works": 0, "build": 0, "sales": 0, "purchases": 0, "ventures": 0, "invest": 0, "resort": 0}
	if city != null:
		acc["pop0"] = city.pop  # habitants en début de mois (bilan du Hameau)


## Charges mensuelles d'un bien (copropriété, chauffage, assurance).
static func lot_charges(l: Lot) -> int:
	return int(float(l.surface) * float(Catalog.CHARGES_M2_YEAR) / 12.0 * (0.5 if l.kind == "hotel" else (0.3 if l.kind == "venue" else 1.0)))


func _close_month() -> void:
	var start_cash: int = cash
	var charges: int = 0
	var interest: int = 0
	var principal: int = 0
	for l: Lot in lots:
		if l.owner != 0:
			l.month_income = 0
			l.month_nights = 0.0
			continue
		charges += lot_charges(l)
		if l.loan_left > 0:
			var it: int = int(float(l.loan_left) * l.loan_rate / 1200.0)
			var pr: int = mini(l.loan_left, l.loan_monthly - it)
			l.loan_left -= pr
			interest += it
			principal += pr
			if l.loan_left <= 0:
				l.loan_monthly = 0
				flags["loan_paid"] = true
				push_news("Prêt remboursé : %s, %s, vous appartient sans dette." % [l.title(), building_of(l).name], "good")
	charges = team.after_charges(self, charges, true)
	interest -= team.loan_rebate(self, true)
	var taxable: int = int(acc["rent"]) - int(acc["rent_costs"]) + int(acc.get("ventures", 0)) - charges - interest
	var livret_it: int = 0 if branch else markets.close_month(self)
	if city != null:
		Sectors.close_month(self)
	var tax: int = firms.property_tax(self, taxable, int(acc["works"]))
	firms.close_month(self)
	if city != null:
		casino.close_month(self)
		life.close_month(self)
		quarters.close_month(self)
		prestige.close_month(self)
		empire.close_month(self)
	rivals.close_month(self)
	var overdraft: int = 0
	if cash < 0:
		overdraft = int(float(-cash) * Catalog.OVERDRAFT_RATE / 12.0)
	var wage: int = Butler.month_wage(self)
	cash -= wage
	acc["rent_costs"] = int(acc["rent_costs"]) + wage
	if wage > 0:
		team.book_rental(self, 0, wage)
	var pays: int = team.pay(self)
	cash -= pays
	acc["team"] = int(acc.get("team", 0)) + pays
	cash += salary() - charges - interest - principal - tax - overdraft
	if cash < Catalog.OVERDRAFT_LIMIT:
		overdraft_months += 1
		if overdraft_months >= 3:
			_forced_sale()
		else:
			push_news("Votre banquier s'inquiète : découvert au-delà de %s. Vendez ou louez vite." % Catalog.money(-Catalog.OVERDRAFT_LIMIT), "bad")
	else:
		overdraft_months = 0
	firms.balance_cash(self)
	var events: Array[String] = _monthly_events()
	var team_saved: int = team.close_month(self)
	var worth: int = net_worth()
	var prev: int = worth_history[worth_history.size() - 1] if not worth_history.is_empty() else worth
	worth_history.append(worth)
	price_history.append(district_prices())
	var mi: int = (month_index() + 11) % 12
	last_report = {
		"title": "Bilan de %s" % Catalog.MONTH_NAMES[mi],
		"rent": int(acc["rent"]), "rent_costs": int(acc["rent_costs"]), "salary": salary(), "charges": charges,
		"interest": interest, "principal": principal, "tax": tax, "overdraft": overdraft, "works": int(acc["works"]),
		"build": int(acc["build"]), "sales": int(acc["sales"]), "purchases": int(acc["purchases"]),
		"cash": cash, "worth": worth, "worth_delta": worth - prev, "events": events, "rank": rank_name(),
		"cash_delta": cash - start_cash, "ventures": int(acc.get("ventures", 0)), "invest": int(acc.get("invest", 0)),
		"livret": livret_it, "domaines": int(acc.get("domaines", 0)), "markets": markets.value(),
		"team": int(acc.get("team", 0)), "team_saved": team_saved, "casino": int(acc.get("casino", 0)), "life": int(acc.get("life", 0)), "prestige": int(acc.get("prestige", 0)),
	}
	if city != null:
		# Bilan du Hameau en clair : habitants gagnés, budget de la commune, biens loués, chantiers en cours.
		var rented: int = 0
		for lr: Lot in lots:
			if lr.owner == 0 and lr.rent_mode != "":
				rented += 1
		var nsite: int = 0
		for sk: Variant in city.sites:
			if int((city.sites[sk] as Dictionary)["owner"]) == City.PLAYER:
				nsite += 1
		last_report["pop"] = city.pop
		last_report["pop_delta"] = city.pop - int(acc.get("pop0", city.pop))
		last_report["city_net"] = int(city.budget.get("net", 0))
		last_report["resort"] = int(acc.get("resort", 0))
		last_report["resort_riders"] = int(city.domain.last.get("riders", 0))
		last_report["rented"] = rented
		last_report["firms"] = int(acc.get("firms", 0)) - int(acc.get("group_costs", 0))
		last_report["partners"] = int(acc.get("partners", 0))
		last_report["firms_n"] = firms.mine().size()
		last_report["sites"] = nsite
		last_report["sectors"] = int(acc.get("sectors", 0))
		last_report["group"] = int(acc.get("group", 0))
	if int(acc["rent"]) > 0:
		flags["rent_month"] = true
	Ventures.close_month(self)
	for l2: Lot in lots:
		if l2.owner == 0 and l2.rent_mode != "" and l2.rent_mode != "exploit" and l2.month_nights >= 2.0:
			_write_review(l2)
		if l2.owner == 0 and l2.agency and l2.rent_mode != "" and not Butler.handles(self, l2):
			_agency_adjust(l2)
		l2.month_income = 0
		l2.month_nights = 0.0
	_reset_acc()
	_check_objectives()
	month_closed.emit(last_report)


func _forced_sale() -> void:
	var best: Lot = null
	for l: Lot in lots:
		if l.owner == 0 and not l.in_works() and (best == null or value_of(l) > value_of(best)):
			best = l
	overdraft_months = 0
	if best == null:
		return
	push_news("Vente forcée par la banque : %s, %s, cédé à 80 %% de sa valeur." % [best.title(), building_of(best).name], "bad")
	_complete_sale(best, int(float(value_of(best)) * 0.8), true)


const EVENTS: Array[Dictionary] = [
	{"id": "telecabine", "once": true, "text": "La télécabine du Sorbier est inaugurée : le Front de neige et le centre s'envolent."},
	{"id": "worldcup", "once": true, "text": "Val Sorbier décroche une étape de Coupe du monde : la demande explose ce mois-ci."},
	{"id": "badsnow", "once": false, "text": "Neige en retard : les réservations chutent pour quelques semaines."},
	{"id": "rateup", "once": false, "text": "La banque centrale relève ses taux : crédit plus cher, marché plus calme."},
	{"id": "ratedown", "once": false, "text": "Baisse des taux : les acheteurs reviennent, le crédit est moins cher."},
	{"id": "star", "once": true, "text": "Une star de cinéma s'offre un chalet à l'Adret : le quartier devient le plus prisé."},
	{"id": "law", "once": true, "text": "Nouvelle loi sur les meublés de tourisme : six mois de fiscalité plus lourde sur le saisonnier."},
	{"id": "train", "once": true, "text": "Nouvelle liaison ferroviaire directe depuis la ville : la station gagne en attractivité."},
	{"id": "water", "once": false, "text": "Dégât des eaux dans un de vos biens."},
	{"id": "plan", "once": true, "text": "La mairie révise son plan d'urbanisme : +20 % de constructibilité aux Bois."},
	{"id": "festival", "once": true, "text": "Un festival de musique s'installe l'été : la saison estivale s'étoffe."},
]


func _monthly_events() -> Array[String]:
	var out: Array[String] = []
	if day < 60 or rng.next_float() > 0.55:
		return out
	var pool: Array[Dictionary] = []
	for e: Dictionary in EVENTS:
		if bool(e["once"]) and events_done.has(e["id"]):
			continue
		pool.append(e)
	if pool.is_empty():
		return out
	var ev: Dictionary = pool[rng.range_int(0, pool.size() - 1)]
	var text: String = String(ev["text"])
	match String(ev["id"]):
		"telecabine":
			attract += 5.0
			district_boost[0] += 0.09
			district_boost[1] += 0.05
		"worldcup":
			attract += 3.0
			demand_boost = 1.35
			demand_boost_days = 30
		"badsnow":
			if not is_winter():
				return out
			demand_boost = 0.6
			demand_boost_days = 20
		"rateup":
			rate = minf(6.5, rate + 0.35)
			text += " Taux à 20 ans : %s." % Catalog.pct(rate / 100.0, 2)
		"ratedown":
			rate = maxf(1.5, rate - 0.3)
			text += " Taux à 20 ans : %s." % Catalog.pct(rate / 100.0, 2)
		"star":
			district_boost[2] += 0.1
			attract += 1.0
		"law":
			law_days = 180
		"train":
			attract += 4.0
		"water":
			var mine: Array[Lot] = my_lots()
			if mine.is_empty():
				return out
			var victim: Lot = mine[rng.range_int(0, mine.size() - 1)]
			var cost: int = rng.range_int(3, 14) * 1000
			var spared: int = int(float(cost) * team.effect(self, "travaux", "damage"))
			team.book("travaux", spared)
			cost -= spared
			cash -= cost
			victim.condition = maxf(0.0, victim.condition - 12.0)
			text = "Dégât des eaux : %s, %s. Réparations %s, état dégradé." % [victim.title(), building_of(victim).name, Catalog.money(cost)]
		"plan":
			for b: Building in buildings:
				if b.district == "bois" and b.kind == "plot":
					b.sdp_max = int(float(b.sdp_max) * 1.2)
		"festival":
			attract += 1.5
	attract = clampf(attract, 0.0, 100.0)
	markets.on_event(String(ev["id"]))
	events_done[ev["id"]] = true
	push_news(text, "event")
	out.append(text)
	return out


# =============================================================================================
# Objectifs
# =============================================================================================

const OBJECTIVES: Array[Dictionary] = [
	{"text": "Achetez votre premier bien", "hint": "Touchez Marché, puis le studio du centre-village.", "reward": 5000},
	{"text": "Mettez-le en location", "hint": "Mes biens → votre studio → Louer. La saison d'hiver approche.", "reward": 3000},
	{"text": "Encaissez un mois de loyers", "hint": "Laissez filer le temps : le bilan arrive en fin de mois.", "reward": 4000},
	{"text": "Lancez des travaux", "hint": "Un bien rénové se loue plus cher et se revend mieux.", "reward": 6000},
	{"text": "Revendez un bien avec une plus-value", "hint": "Achetez bien, rénovez, puis Vendre au bon prix.", "reward": 15000},
	{"text": "Devenez Investisseur (300 000 € de patrimoine)", "hint": "Empruntez, louez, rénovez : l'effet de levier fait le reste.", "reward": 20000},
	{"text": "Achetez un terrain", "hint": "Marché → Terrains. Paiement comptant.", "reward": 0},
	{"text": "Obtenez un permis de construire", "hint": "Sur votre terrain : Construire. La mairie décide en 20 jours.", "reward": 25000},
	{"text": "Livrez votre premier programme neuf", "hint": "Vendez sur plan pour financer le chantier.", "reward": 40000},
	{"text": "Devenez Marchand de biens (1 M€)", "hint": "Bonnes affaires, successions, montées en gamme.", "reward": 50000},
	{"text": "Possédez 12 lots", "hint": "Un immeuble entier, pourquoi pas ?", "reward": 80000},
	{"text": "Devenez Promoteur (3 M€)", "hint": "Les résidences de standing se débloquent.", "reward": 150000},
	{"text": "Devenez Magnat des cimes (10 M€)", "hint": "Val Sorbier est à vous.", "reward": 0},
]


## Parcours guidé du Hameau (cycle D) : une étape à la fois, avec une phrase courte, un conseil, une prime et le
## libellé du bouton qui mène directement à la bonne action (« go », interprété par ui/guide.gd). Les GUIDE_STEPS
## premières étapes forment le tutoriel ; les suivantes sont les rangs de la ville.
const HAMEAU_GOALS: Array[Dictionary] = [
	{"id": "studio", "text": "Achetez un studio", "go": "Voir le studio", "reward": 3000,
		"hint": "Le moins cher du hameau vous attend. Un crédit paie l'essentiel : vous n'avancez que l'apport."},
	{"id": "rent", "text": "Mettez votre studio en location", "go": "Louer", "reward": 2000,
		"hint": "Un bien loué rembourse son crédit tout seul. La saison d'hiver approche."},
	{"id": "month", "text": "Encaissez votre premier loyer", "go": "Accélérer", "reward": 4000,
		"hint": "Laissez filer le temps : le bilan arrive à la fin du mois, avec vos loyers."},
	{"id": "parcel", "text": "Achetez une parcelle à la commune", "go": "Choisir", "reward": 3000,
		"hint": "Un terrain le long d'une route, au centre : c'est là que vous bâtirez."},
	{"id": "chalet", "text": "Bâtissez un chalet sur votre parcelle", "go": "Bâtir", "reward": 10000,
		"hint": "Vous payez 15 % au lancement, la banque finance le reste à la livraison."},
	{"id": "zone", "text": "Zonez des parcelles en Résidentiel", "go": "Zoner", "reward": 5000,
		"hint": "Les promoteurs bâtissent sur les zones : nouvelles maisons, nouveaux habitants."},
	{"id": "mairie", "text": "Lancez la construction de la mairie", "go": "Bâtir", "reward": 15000,
		"hint": "Sans mairie, pas de rang Village ni de grands permis. La commune vous reversera des taxes."},
	{"id": "piste", "text": "Passez votre station au niveau 2", "go": "Voir", "reward": 20000,
		"hint": "Un téléski et une piste de plus : les biens près des remontées prennent de la valeur."},
	{"id": "village", "text": "Passez au rang Village", "go": "Voir", "reward": 30000,
		"hint": "Il faut 80 habitants et la mairie ouverte. Zonez et bâtissez des logements pour attirer du monde."},
	{"id": "commune", "text": "Passez au rang Commune", "go": "Voir", "reward": 80000,
		"hint": "220 habitants, une école et un centre médical."},
	{"id": "station", "text": "Devenez une Station", "go": "Voir", "reward": 200000,
		"hint": "400 habitants, un office de tourisme et une gare routière."},
]
const GUIDE_STEPS: int = 9


## Vrai si l'étape du parcours est remplie (indépendamment de l'ordre : une action faite en avance compte).
func goal_met(id: String) -> bool:
	if city == null:
		return false
	match id:
		"studio":
			return flags.has("bought")
		"rent":
			return flags.has("rented")
		"month":
			return flags.has("rent_month")
		"parcel":
			return flags.has("city_parcel")
		"chalet":
			return flags.has("city_house") or flags.has("delivered")
		"zone":
			return flags.has("city_zone")
		"mairie":
			return city.has_civic("mairie", false)
		"piste":
			return flags.has("ski_piste")
		"village":
			return city.tier >= 1
		"commune":
			return city.tier >= 2
		"station":
			return city.tier >= 3
	return false


## Étape en cours du parcours (vide quand tout est fait ou hors Hameau).
func guide_goal() -> Dictionary:
	if city == null or guide >= HAMEAU_GOALS.size():
		return {}
	return HAMEAU_GOALS[guide]


## Avancement chiffré de l'étape en cours (« 52 / 80 habitants »), vide si l'étape n'en a pas.
func guide_progress() -> String:
	var g: Dictionary = guide_goal()
	if g.is_empty():
		return ""
	var id: String = String(g["id"])
	if id == "village" or id == "commune" or id == "station":
		var ti: int = {"village": 1, "commune": 2, "station": 3}[id]
		var need: int = int(City.TIERS[ti]["pop"])
		var txt: String = "%d / %d habitants" % [mini(city.pop, need), need]
		for cid: Variant in (City.TIERS[ti]["need"] as Array):
			if not city.has_civic(String(cid)):
				txt += " · %s %s" % [String(City.item(String(cid))["name"]).to_lower(), "en chantier" if city.has_civic(String(cid), false) else "à bâtir"]
		return txt
	return ""


## Suggestions du parcours (lecture seule) : la parcelle à montrer au joueur pour une action donnée.
## kind : "buy" (parcelle de la commune à vendre, au plus près du centre et dans les moyens), "zone" (parcelle vide de
## la commune, sans zone, desservie), "build" (parcelle vide du joueur), ou l'id d'un équipement public.
func guide_parcel(kind: String) -> int:
	if city == null:
		return -1
	var best: int = -1
	var bd: float = INF
	for p: int in City.parcel_count():
		var ok: bool = false
		match kind:
			"buy":
				ok = city.can_buy(p) == "" and city.road_access(p) and city.parcel_price(self, p) <= cash
			"zone":
				ok = city.owner[p] == City.COMMUNE and city.is_empty(p) and city.buildable[p] and city.road_access(p) and city.zone[p] == City.Z_NONE
			"build":
				ok = city.owner[p] == City.PLAYER and city.is_empty(p) and city.road_access(p)
			_:
				ok = city.owner[p] == City.COMMUNE and city.can_build(self, kind, p) == ""
		if not ok:
			continue
		var d: float = City.center(p).distance_to(City.CENTER)
		if d < bd:
			bd = d
			best = p
	return best


## Piste suggérée par le parcours : [remontée, couleur] traçable (bleue d'abord), ou [] si aucune.
func guide_piste() -> Array[int]:
	if city == null:
		return []
	var dom: SkiDomain = city.domain
	for li: int in dom.lifts.size():
		if not dom.is_open(li):
			continue
		for c: int in [1, 0, 2, 3]:
			if dom.piste_error(self, city, li, c, dom.piste_path(li, c)) == "":
				return [li, c]
	return []


## Parcours du Hameau : valide les étapes remplies dans l'ordre, prime à chacune.
func _check_guide() -> void:
	while city != null and guide < HAMEAU_GOALS.size() and goal_met(String(HAMEAU_GOALS[guide]["id"])):
		var gd: Dictionary = HAMEAU_GOALS[guide]
		var reward: int = int(gd["reward"])
		cash += reward
		var txt: String = ("Étape %d réussie : %s." % [guide + 1, String(gd["text"]).to_lower()]) if guide < GUIDE_STEPS else ("Objectif atteint : %s." % String(gd["text"]).to_lower())
		if reward > 0:
			txt += " Prime de %s." % Catalog.money(reward)
		push_news(txt, "goal")
		guide += 1
		objective_done.emit(guide - 1)


## Les actions de la ville (sim/city.gd, sim/ski.gd) signalent un changement : on regarde si l'étape est franchie.
func check_goals() -> void:
	if city != null:
		_check_guide()


## Défis libres, en parallèle des objectifs : chacun rapporte une prime une seule fois.
const MISSIONS: Array[Dictionary] = [
	{"id": "auction", "text": "Remportez une vente aux enchères", "reward": 12000},
	{"id": "split", "text": "Divisez un grand appartement ou une ferme", "reward": 15000},
	{"id": "extend", "text": "Agrandissez un chalet", "reward": 20000},
	{"id": "spa", "text": "Offrez un spa à un chalet", "reward": 10000},
	{"id": "luxe", "text": "Confiez un bien à la conciergerie de luxe", "reward": 8000},
	{"id": "five", "text": "Obtenez 5 étoiles de vos locataires", "reward": 6000},
	{"id": "districts", "text": "Possédez un bien dans 4 quartiers", "reward": 25000},
	{"id": "debtfree", "text": "Remboursez entièrement un prêt", "reward": 10000},
	{"id": "mairie", "text": "Atteignez 80 de relation avec la mairie", "reward": 15000},
	{"id": "venture", "text": "Ouvrez ou reprenez un commerce (bar, restaurant...)", "reward": 15000},
	{"id": "venture_star", "text": "Faites noter un de vos établissements 4,5 étoiles", "reward": 12000},
	{"id": "garages", "text": "Possédez 3 garages ou places de parking", "reward": 8000},
	{"id": "invested", "text": "Faites un premier placement (domaine, livret ou bourse)", "reward": 3000},
	{"id": "market_gain", "text": "Revendez des actions avec une plus-value", "reward": 6000},
	{"id": "social", "text": "Livrez une résidence sociale", "reward": 30000},
	{"id": "palace", "text": "Livrez une résidence palace", "reward": 100000},
	{"id": "resort", "text": "Gagnez 50 000 € en un mois avec votre domaine skiable", "reward": 20000},
	{"id": "works", "text": "Équipez votre domaine (location, école, restaurant...)", "reward": 8000},
	{"id": "land", "text": "Revendez un terrain nu avec une plus-value", "reward": 8000},
	{"id": "level3", "text": "Portez votre station de ski au niveau 3", "reward": 40000},
	{"id": "level6", "text": "Portez votre station de ski au niveau 6", "reward": 120000},
	{"id": "level10", "text": "Atteignez le niveau 10 de la station de ski", "reward": 500000},
	{"id": "offers", "text": "Faites tourner trois offres de ski en même temps", "reward": 15000},
	{"id": "parkings", "text": "Ouvrez les trois parkings des pistes", "reward": 60000},
	{"id": "world", "text": "Détenez cinq indices mondiaux différents", "reward": 10000},
	{"id": "board", "text": "Entrez au conseil d'un concurrent (10 % de son capital)", "reward": 25000},
	{"id": "blocking", "text": "Prenez un tiers du capital d'un concurrent", "reward": 80000},
	{"id": "attract", "text": "Portez l'attractivité de la station à 80", "reward": 40000},
]


func mission_met(id: String) -> bool:
	match id:
		"level3", "level6", "level10":
			return city != null and city.domain.level >= int(id.substr(5))
		"offers":
			return city != null and city.domain.offers.size() >= Resort.MAX_OFFERS
		"parkings":
			return city != null and Resort.has(city.domain, "parking3")
		"world":
			var held: int = 0
			for a: Dictionary in Catalog.ASSETS:
				held += 1 if Markets.family(String(a["id"])) == "Indices" and markets.position_value(String(a["id"])) >= 500 else 0
			return held >= 5
		"board", "blocking":
			for i: int in Catalog.RIVALS.size():
				if markets.stake(i) >= (Markets.SEAT if id == "board" else Markets.BLOCK):
					return true
			return false
		"auction":
			return flags.has("auction_won")
		"split":
			return flags.has("split_done")
		"extend":
			return flags.has("extend_done")
		"debtfree":
			return flags.has("loan_paid")
		"resort":
			return flags.has("resort_50k")
		"works":
			return flags.has("resort_works")
		"land":
			return flags.has("land_profit")
		"mairie":
			return mairie >= 80.0
		"venture", "venture_star", "invested", "market_gain":
			return flags.has(id)
		"social", "palace":
			return flags.has("delivered_" + id)
		"attract":
			return station_attract() >= 80.0
		"garages":
			var ng: int = 0
			for lg: Lot in lots:
				if lg.owner == 0 and (lg.kind == "garage" or lg.kind == "parking"):
					ng += 1
			return ng >= 3
	var ds: Dictionary = {}
	for l: Lot in my_lots():
		match id:
			"spa":
				if l.has_spa:
					return true
			"luxe":
				if l.rent_mode == "luxe":
					return true
			"five":
				if l.rent_mode != "" and l.rating >= 4.75:
					return true
		ds[building_of(l).district] = true
	return id == "districts" and ds.size() >= 4


func mission_done(id: String) -> bool:
	return flags.has("m_" + id)


func _check_missions() -> void:
	for m: Dictionary in MISSIONS:
		var id: String = String(m["id"])
		if mission_done(id) or not mission_met(id):
			continue
		flags["m_" + id] = true
		cash += int(m["reward"])
		push_news("Défi réussi : %s. Prime de %s." % [String(m["text"]), Catalog.money(int(m["reward"]))], "goal")


func objective_met(i: int) -> bool:
	match i:
		0:
			return flags.has("bought")
		1:
			return flags.has("rented")
		2:
			return flags.has("rent_month")
		3:
			return flags.has("works")
		4:
			return flags.has("sold_gain")
		5:
			return rank() >= 1
		6:
			return flags.has("plot")
		7:
			return flags.has("permit")
		8:
			return flags.has("delivered")
		9:
			return rank() >= 2
		10:
			return my_lots().size() >= 12
		11:
			return rank() >= 3
		12:
			return rank() >= 4
	return false


func _check_objectives() -> void:
	_check_missions()
	if city != null:
		_check_guide()  # le Hameau suit son parcours guidé, pas les objectifs de Val Sorbier
		return
	while objective < OBJECTIVES.size() and objective_met(objective):
		var reward: int = int(OBJECTIVES[objective]["reward"])
		cash += reward
		var txt: String = "Objectif atteint : %s." % String(OBJECTIVES[objective]["text"])
		if reward > 0:
			txt += " Prime de %s." % Catalog.money(reward)
		push_news(txt, "goal")
		objective += 1
		objective_done.emit(objective - 1)


# =============================================================================================
# Journal
# =============================================================================================

func push_news(text: String, kind: String) -> void:
	news.push_front({"day": day, "text": text, "kind": kind})
	if news.size() > 60:
		news.resize(60)
	news_added.emit(text, kind)


# =============================================================================================
# Sauvegarde
# =============================================================================================

func to_dict() -> Dictionary:
	if region != null:
		region.flush(self)   # les villages lointains sont enregistrés à la même date
	var ls: Array = []
	for l: Lot in lots:
		ls.append(l.to_dict())
	var bs: Array = []
	for b: Building in buildings:
		bs.append(b.to_dict())
	var out: Dictionary = {
		"version": SAVE_VERSION, "rng": rng.state, "day": day, "cash": cash, "rate": rate, "attract": attract, "mairie": mairie,
		"district_idx": district_idx.duplicate(), "district_boost": district_boost.duplicate(), "demand_boost": demand_boost,
		"demand_boost_days": demand_boost_days, "law_days": law_days, "overdraft_months": overdraft_months,
		"rival_cash": rival_cash.duplicate(), "flags": flags.duplicate(), "objective": objective, "news": news.duplicate(true),
		"worth_history": worth_history.duplicate(), "price_history": price_history.duplicate(true), "acc": acc.duplicate(),
		"last_report": last_report.duplicate(true), "events_done": events_done.duplicate(), "stats": stats.duplicate(),
		"auction": auction.duplicate(true), "next_auction_day": next_auction_day, "auction_log": auction_log.duplicate(true), "markets": markets.to_dict(),
		"lots": ls, "buildings": bs, "price_factor": price_factor, "butler": butler.duplicate(true),
		"firms": firms.to_dict(), "rivals": rivals.to_dict(), "team": team.to_dict(),
	}
	if city != null:
		out["city"] = city.to_dict()
		(out["city"] as Dictionary)["ski"] = city.domain.to_dict()   # clé optionnelle (cycle C)
		out["casino"] = casino.to_dict()
		out["life"] = life.to_dict()
		out["quarters"] = quarters.to_dict()
		out["prestige"] = prestige.to_dict()
		out["empire"] = empire.to_dict()
		out["guide"] = guide   # clé optionnelle (cycle D)
		out["place"] = place   # clés optionnelles (phase 6)
		if region != null:
			out["region"] = region.to_dict()
	return out


## Étape du parcours à la reprise d'un Hameau. Sans la clé « guide » (partie d'avant le cycle D) : une partie déjà
## lancée (plus de 20 jours ou un premier bien) ne refait pas le tutoriel, elle reprend aux objectifs de rang ; sinon
## les étapes déjà remplies sont passées sans prime.
func _load_guide(d: Dictionary) -> void:
	if d.has("guide"):
		guide = clampi(int(d["guide"]), 0, HAMEAU_GOALS.size())
		return
	var advanced: bool = day > 20 or flags.has("bought") or flags.has("city_parcel") or flags.has("city_build")
	guide = GUIDE_STEPS if advanced else 0
	while guide < HAMEAU_GOALS.size() and goal_met(String(HAMEAU_GOALS[guide]["id"])):
		guide += 1


func from_dict(d: Dictionary) -> bool:
	if not d.has("lots") or not d.has("buildings"):
		return false
	region = Region.from_dict(d.get("region", {}) as Dictionary) if d.get("city", null) is Dictionary else null
	place = clampi(int(d.get("place", 0)), 0, Region.PLACES.size() - 1)
	City.place = place
	branch = false
	group_charm = 0.0
	group_tour = 0.0
	rng = SimRng.new(int(d.get("rng", 1)))
	day = int(d.get("day", 0))
	cash = int(d.get("cash", Catalog.START_CASH))
	butler = Butler.load_state(d.get("butler", {}) as Dictionary)
	team = Team.from_dict(d.get("team", {}) as Dictionary)
	casino = Casino.new()
	life = Life.new()
	quarters = Quarters.new()
	prestige = Prestige.new()
	empire = Empire.new()
	rate = float(d.get("rate", Catalog.START_RATE))
	attract = float(d.get("attract", 62.0))
	mairie = float(d.get("mairie", 50.0))
	district_idx.clear()
	for v: Variant in (d.get("district_idx", [1, 1, 1, 1, 1]) as Array):
		district_idx.append(float(v))
	district_boost.clear()
	for v2: Variant in (d.get("district_boost", [0, 0, 0, 0, 0]) as Array):
		district_boost.append(float(v2))
	while district_idx.size() < Catalog.DISTRICTS.size():
		district_idx.append(1.0)
	while district_boost.size() < Catalog.DISTRICTS.size():
		district_boost.append(0.0)
	demand_boost = float(d.get("demand_boost", 1.0))
	demand_boost_days = int(d.get("demand_boost_days", 0))
	law_days = int(d.get("law_days", 0))
	overdraft_months = int(d.get("overdraft_months", 0))
	rival_cash.clear()
	for v3: Variant in (d.get("rival_cash", []) as Array):
		rival_cash.append(int(v3))
	while rival_cash.size() < Catalog.RIVALS.size():
		rival_cash.append(int(Catalog.RIVALS[rival_cash.size()]["cash"]))
	flags = (d.get("flags", {}) as Dictionary).duplicate()
	objective = int(d.get("objective", 0))
	news.clear()
	for n: Variant in (d.get("news", []) as Array):
		news.append((n as Dictionary).duplicate())
	worth_history.clear()
	for w: Variant in (d.get("worth_history", []) as Array):
		worth_history.append(int(w))
	price_history.clear()
	for row: Variant in (d.get("price_history", []) as Array):
		var arr: Array[int] = []
		for x: Variant in (row as Array):
			arr.append(int(x))
		price_history.append(arr)
	acc = (d.get("acc", {}) as Dictionary).duplicate()
	for k: String in ["rent", "rent_costs", "works", "build", "sales", "purchases", "ventures", "invest"]:
		acc[k] = int(acc.get(k, 0))
	last_report = (d.get("last_report", {}) as Dictionary).duplicate(true)
	events_done = (d.get("events_done", {}) as Dictionary).duplicate()
	var st: Dictionary = d.get("stats", {}) as Dictionary
	for k2: String in stats.keys():
		stats[k2] = int(st.get(k2, 0))
	rivals = Rivals.from_dict(d.get("rivals", {}) as Dictionary)
	auction = (d.get("auction", {}) as Dictionary).duplicate(true)
	if auction.has("ins"):
		var seats: Array = []
		for v4: Variant in (auction["ins"] as Array):
			seats.append(int(v4))
		auction["ins"] = seats
	next_auction_day = int(d.get("next_auction_day", day + 24))
	auction_log.clear()
	for past: Variant in (d.get("auction_log", []) as Array):
		if past is Dictionary:
			auction_log.append(past as Dictionary)
	lots.clear()
	for ld: Variant in (d["lots"] as Array):
		lots.append(Lot.from_dict(ld as Dictionary))
	buildings.clear()
	for bd: Variant in (d["buildings"] as Array):
		buildings.append(Building.from_dict(bd as Dictionary))
	markets.from_dict(d.get("markets", {}) as Dictionary, int(d.get("rng", 1)))
	price_factor = float(d.get("price_factor", 1.0))
	city = City.from_dict(d["city"] as Dictionary) if d.get("city", null) is Dictionary else null
	if city != null:
		city.domain = SkiDomain.from_dict(((d["city"] as Dictionary).get("ski", {}) as Dictionary))
		city.domain.apply(city)
		WorldGen.hameau_upgrade(self)
		firms = Firms.from_dict(d.get("firms", {}) as Dictionary, city)
		casino = Casino.from_dict(d.get("casino", {}) as Dictionary, city)
		life = Life.from_dict(d.get("life", {}) as Dictionary)
		quarters = Quarters.from_dict(d.get("quarters", {}) as Dictionary)
		prestige = Prestige.from_dict(d.get("prestige", {}) as Dictionary, city)
		empire = Empire.from_dict(d.get("empire", {}) as Dictionary, day)
		empire.refresh(self)
		team.refresh(self)
		firms.refresh(self)
		city.compute(self)
		_load_guide(d)
	else:
		firms = Firms.new()
		WorldGen.extend(self)  # anciennes parties : ajoute les nouveaux bâtiments (garages, commerces...)
	if region != null:
		region.refresh(self)
	Ventures.refresh_effects(self)
	if worth_history.is_empty():
		worth_history.append(net_worth())
	return true
