class_name Economy
extends RefCounted
## Économie de la station (simulation pure) : argent, prix du forfait, recettes et dépenses du jour.
## Principe « lisible et gratifiant » : chiffres ronds, recettes encaissées au moment où elles se
## produisent (forfait à l'arrivée, repas au restaurant), dépenses fixes prélevées en fin de journée.
## Aucune faillite : l'argent peut passer sous zéro sans autre pénalité.

signal money_changed(amount: int)
## Gain ponctuel à afficher en « +12 » flottant au-dessus de `world_pos`.
## kind : "ticket" (forfait + location), "food", "lodging", "leisure" (patinoire, spa, boutiques…).
signal money_gained(amount: int, world_pos: Vector3, kind: String)

const DEFAULT_TICKET_PRICE: int = 30
const MIN_TICKET_PRICE: int = 5
const MAX_TICKET_PRICE: int = 150
const RENTAL_PRICE: int = 15          ## location de skis, par visiteur et par jour
const MEAL_PRICE: int = 15            ## repas au restaurant
const NIGHT_PRICE: int = 30           ## nuit d'hébergement, par lit occupé
## Entretien journalier (€/jour) : remontées selon le type, damage forfaitaire par piste.
const LIFT_UPKEEP: Dictionary = {Lift.Kind.TBAR: 200, Lift.Kind.CHAIR: 500, Lift.Kind.CARPET: 60,
	Lift.Kind.GONDOLA: 1200, Lift.Kind.CABLE_CAR: 1800}
const PISTE_GROOMING: int = 100
const INCOME_KEYS: Array[String] = ["tickets", "rental", "food", "lodging", "leisure", "events", "taxes", "transport"]   ## transport : part sur les billets de train (étape 15) ; events : sponsors et recettes d'un événement (ResortEvents) ; taxes : taxe de séjour et impôts locaux (CitySim, étape 12)
const EXPENSE_KEYS: Array[String] = ["lifts", "pistes", "village", "snow", "staff", "hotel", "marketing", "transport"]   ## transport : gare, navettes, télécabine, aéroport (étape 15) ; snow, staff : étape 6 ; hotel (services), marketing : étape 8

var money: int = 0
var ticket_price: int = DEFAULT_TICKET_PRICE:
	set(v):
		ticket_price = clampi(v, MIN_TICKET_PRICE, MAX_TICKET_PRICE)
var income: Dictionary = {}      ## recettes du jour en cours, par poste
var expenses: Dictionary = {}    ## dépenses du jour en cours (remplies à la clôture)
var last_report: Dictionary = {}
var history: Array[Dictionary] = []   ## derniers bilans (au plus HISTORY_MAX)
var prepaid: Dictionary = {}    ## dépenses déjà payées dans la journée (campagne de publicité…), ajoutées au bilan

const HISTORY_MAX: int = 14


func _init(start_money: int = 0) -> void:
	money = start_money
	reset_day()


func reset_day() -> void:
	income = {}
	for k: String in INCOME_KEYS:
		income[k] = 0
	expenses = {}
	for k: String in EXPENSE_KEYS:
		expenses[k] = 0
	prepaid = {}


## Dépense payée tout de suite mais comptée dans le bilan du jour (poste `kind` de EXPENSE_KEYS).
## Refusée si l'argent manque.
func charge(kind: String, amount: int) -> bool:
	if not spend(amount):
		return false
	prepaid[kind] = int(prepaid.get(kind, 0)) + amount
	return true


## Fixe l'argent (synchronisation avec l'outil de construction) ; n'émet que s'il change.
func set_money(amount: int) -> void:
	if amount == money:
		return
	money = amount
	money_changed.emit(money)


## Dépense ponctuelle (construction…) : refusée si l'argent manque.
func spend(amount: int) -> bool:
	if amount > money:
		return false
	money -= amount
	money_changed.emit(money)
	return true


## Encaisse une recette sur un poste (voir INCOME_KEYS). `pos` sert au « +N » flottant.
func earn(kind: String, amount: int, pos: Vector3, event_kind: String = "", emit_event: bool = true) -> void:
	if amount <= 0:
		return
	income[kind] = int(income.get(kind, 0)) + amount
	money += amount
	money_changed.emit(money)
	if emit_event:
		money_gained.emit(amount, pos, event_kind if event_kind != "" else kind)


func income_total() -> int:
	var t: int = 0
	for k: String in INCOME_KEYS:
		t += int(income.get(k, 0))
	return t


## Dépenses fixes d'une journée pour ce domaine et ce village.
static func daily_costs(area: SkiArea, village_upkeep: int) -> Dictionary:
	var lifts_cost: int = 0
	var pistes_cost: int = 0
	if area != null:
		for l: Lift in area.lifts:
			lifts_cost += int(round(float(LIFT_UPKEEP.get(l.kind, 200)) * l.upkeep_factor()))   # améliorations (étape 8)
		pistes_cost = area.pistes.size() * PISTE_GROOMING + area.zone_upkeep()   # zones spéciales comprises
	return {"lifts": lifts_cost, "pistes": pistes_cost, "village": maxi(0, village_upkeep)}


## Clôture la journée : prélève les dépenses, fige le bilan et le renvoie. Le jour suivant repart à zéro.
func close_day(day: int, costs: Dictionary, visitors: int, satisfaction: int,
		complaints: Array[String]) -> Dictionary:
	var spent: int = 0
	for k: String in EXPENSE_KEYS:
		expenses[k] = int(costs.get(k, 0)) + int(prepaid.get(k, 0))
		spent += int(costs.get(k, 0))
	money -= spent
	money_changed.emit(money)
	var report: Dictionary = current_report(day, visitors, satisfaction, complaints)
	last_report = report
	history.append(report)
	while history.size() > HISTORY_MAX:
		history.remove_at(0)
	reset_day()
	return report


## Bilan lisible (jour en cours, ou celui renvoyé par close_day). Clés :
## day, visitors, revenue {tickets, rental, food, lodging, leisure}, revenue_total,
## expenses {lifts, pistes, village}, expenses_total, profit, satisfaction, complaints, money, ticket_price.
## Les étoiles de la station (paliers d'objectifs) ne sont pas dans le bilan : voir Progression.tier().
func current_report(day: int, visitors: int, satisfaction: int, complaints: Array[String]) -> Dictionary:
	var spent: int = 0
	for k: String in EXPENSE_KEYS:
		spent += int(expenses.get(k, 0))
	var earned: int = income_total()
	return {
		"day": day, "visitors": visitors,
		"revenue": income.duplicate(), "revenue_total": earned,
		"expenses": expenses.duplicate(), "expenses_total": spent,
		"profit": earned - spent, "satisfaction": satisfaction,
		"complaints": complaints.duplicate(), "money": money, "ticket_price": ticket_price,
	}


func to_dict() -> Dictionary:
	return {"money": money, "ticket_price": ticket_price, "income": income.duplicate(),
		"expenses": expenses.duplicate(), "prepaid": prepaid.duplicate(), "last_report": last_report.duplicate(true),
		"history": history.duplicate(true)}


func load_dict(d: Dictionary) -> void:
	money = int(d.get("money", 0))
	ticket_price = int(d.get("ticket_price", DEFAULT_TICKET_PRICE))
	reset_day()
	var inc: Dictionary = d.get("income", {})
	for k: String in INCOME_KEYS:
		income[k] = int(inc.get(k, 0))
	var exp: Dictionary = d.get("expenses", {})
	for k: String in EXPENSE_KEYS:
		expenses[k] = int(exp.get(k, 0))
	var pre: Variant = d.get("prepaid", {})
	if pre is Dictionary:
		for k: String in EXPENSE_KEYS:
			if (pre as Dictionary).has(k):
				prepaid[k] = int((pre as Dictionary)[k])
	last_report = (d.get("last_report", {}) as Dictionary).duplicate(true)
	history = []
	for r: Variant in d.get("history", []):
		if r is Dictionary:
			history.append((r as Dictionary).duplicate(true))
	money_changed.emit(money)
