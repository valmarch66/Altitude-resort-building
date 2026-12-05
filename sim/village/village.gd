class_name Village
extends RefCounted
## Village construit par le joueur : ensemble des bâtiments (billetterie, parking, hôtels…). Simulation pure.
## Modèle de SkiArea : le rendu (PlayerVillageView) écoute les signaux pour créer, retirer ou
## mettre à jour les vues ; l'argent est géré par l'appelant (BuildController) avec les coûts renvoyés ici.
##
## Règles d'emprise (check_building) :
## - zone constructible = village_rect du relief agrandi (buildable_rect) ;
## - terrain assez plat sous toute l'emprise (dénivelé et pente maximum) ;
## - pas de chevauchement avec un autre bâtiment (un couloir de GAP m est exigé entre deux bâtiments) ;
## - pas sur un obstacle fourni par set_blockers (pistes, gares, lignes de remontée…) ;
## - pas sur une route du réseau fixe (RoadNetwork : route d'accès, rond-point, rues, place).
## Quartiers (VillageZones) : simple conseil, jamais un refus (voir zone_ok / zone_advice).

signal building_added(b: Building)
signal building_removed(id: int)
signal building_upgraded(b: Building)

const MAX_RELIEF: float = 3.0      ## dénivelé maximum sous l'emprise (m) : rattrapé par le soubassement
const MAX_SLOPE: float = 12.0      ## pente maximum en un point de l'emprise (degrés)
const GAP: float = 0.0             ## écart minimum entre deux emprises (m) ; 0 = mitoyen permis
## Agrandissement de village_rect pour la zone constructible : gauche, haut (amont), droite, bas (aval).
const GROW_LEFT: float = 66.0
const GROW_TOP: float = 33.0
const GROW_RIGHT: float = 66.0
const GROW_BOTTOM: float = 75.0   ## jusqu'à l'allée des parkings et l'entrée du village

var heightfield: Heightfield
## Réseau routier fixe (dérivé du relief, non sauvegardé).
var roads: RoadNetwork
## Bâtiments d'une sauvegarde déplacés au chargement parce qu'ils chevauchaient une route.
var relocated_on_load: int = 0
var buildings: Array[Building] = []
## Dernier message d'erreur de upgrade() / remove() (français), "" si aucun.
var last_error: String = ""
var _next_id: int = 1
var _blockers: Callable = Callable()
var _summit_sites: Callable = Callable()   ## func() -> Array (Vector2 : gares d'arrivée des remontées)

const SUMMIT_RADIUS: float = 110.0   ## distance max (m) centre du bâtiment → gare d'arrivée (site « summit »)
const SUMMIT_MIN: float = 22.0       ## distance min : laisse la place de la gare et des départs
const SUMMIT_RELIEF: float = 8.0     ## en montagne : soubassement plus haut permis
const SUMMIT_SLOPE: float = 28.0
const FOOT_RADIUS: float = 240.0     ## site « foot » : au plus à cette distance (m) du bord de la zone du village


func _init(hf: Heightfield) -> void:
	heightfield = hf
	roads = RoadNetwork.new(hf)


## Obstacles interdits à la construction. `provider` est appelé à chaque vérification et renvoie un
## Array de Dictionary : {"points": PackedVector2Array (polyligne xz, 1 point = obstacle ponctuel),
## "width": float (largeur totale interdite, m), "label": String (ex. « la piste Verte 1 »)}.
func set_blockers(provider: Callable) -> void:
	_blockers = provider


## Zone constructible (plan xz).
## Gares d'arrivée où l'on peut poser un bâtiment de montagne (restaurant d'altitude).
func set_summit_sites(provider: Callable) -> void:
	_summit_sites = provider


func summit_sites() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if _summit_sites.is_valid():
		for v: Variant in _summit_sites.call():
			if v is Vector2:
				out.append(v)
	return out


func buildable_rect() -> Rect2:
	var v: Rect2 = heightfield.village_rect()
	var r: Rect2 = v.grow_individual(GROW_LEFT, GROW_TOP, GROW_RIGHT, GROW_BOTTOM)
	var s: float = heightfield.world_size()
	return r.intersection(Rect2(0.0, 0.0, s, s))


## Position aimantée pour un bâtiment du type donné (centre de l'emprise). Sans type : nœud de grille.
func snap(xz: Vector2, type_id: String = "", rotation: int = 0) -> Vector2:
	if type_id == "":
		var g: float = BuildingCatalog.GRID
		return Vector2(round(xz.x / g) * g, round(xz.y / g) * g)
	var b: Building = Building.create(type_id, xz, rotation)
	return b.xz


## Toucher dans la zone du village mais emprise qui déborde du bord : point décalé vers l'intérieur
## (multiple de la grille) pour que tout le bâtiment tienne. Ailleurs (ou au sommet) : inchangé.
func fit_inside(type_id: String, xz: Vector2, rotation: int = 0) -> Vector2:
	var br: Rect2 = buildable_rect()
	if not BuildingCatalog.has_type(type_id) or not br.has_point(xz) \
			or BuildingCatalog.site_of(type_id) != "":
		return xz
	var g: float = BuildingCatalog.GRID
	var p: Vector2 = xz
	for i: int in 3:
		var r: Rect2 = Building.create(type_id, p, rotation).rect()
		if br.encloses(r):
			return p
		var d: Vector2 = Vector2(maxf(0.0, br.position.x - r.position.x) - maxf(0.0, r.end.x - br.end.x),
			maxf(0.0, br.position.y - r.position.y) - maxf(0.0, r.end.y - br.end.y))
		p += Vector2(ceilf(absf(d.x) / g) * g * signf(d.x), ceilf(absf(d.y) / g) * g * signf(d.y))
	return p


## Vérifie les règles d'emprise ; remplit b.errors (vidé d'abord). Renvoie vrai si constructible.
func check_building(b: Building) -> bool:
	b.errors.clear()
	if not BuildingCatalog.has_type(b.type_id):
		b.errors.append("Type de bâtiment inconnu.")
		return false
	var r: Rect2 = b.rect()
	var summit: bool = BuildingCatalog.site_of(b.type_id) != ""
	if BuildingCatalog.site_of(b.type_id) == BuildingCatalog.SITE_FOOT:
		if not _check_foot(b, r):
			return false
	elif summit:
		if not _check_summit(b, r):
			return false
	elif not buildable_rect().encloses(r):
		b.errors.append("Hors de la zone du village : rapproche-toi des autres bâtiments.")
		return false
	var relief: Vector2 = _relief(r)
	if relief.x > (SUMMIT_RELIEF if summit else MAX_RELIEF) or relief.y > (SUMMIT_SLOPE if summit else MAX_SLOPE):
		b.errors.append("Terrain trop pentu ici (%d°) : choisis un endroit plus plat." % int(round(relief.y)))
	for o: Building in buildings:
		if o == b or o.id == b.id and b.id != 0:
			continue
		if o.rect().grow(GAP * 0.5).intersects(r.grow(GAP * 0.5)):
			b.errors.append("La place est déjà prise par : %s." % o.display_name())
			break
	if _blockers.is_valid():
		var list: Array = _blockers.call()
		for item: Variant in list:
			if not (item is Dictionary):
				continue
			var d: Dictionary = item
			var pts: PackedVector2Array = d.get("points", PackedVector2Array())
			var w: float = float(d.get("width", 0.0))
			if rect_hits_polyline(r, pts, w * 0.5):
				var label: String = str(d.get("label", "un obstacle"))
				b.errors.append("Trop près de %s : décale le bâtiment." % label)
				break
	if b.errors.is_empty():
		for item: Variant in roads.blockers():
			var rd: Dictionary = item
			if rect_hits_polyline(r, rd["points"], float(rd["width"]) * 0.5):
				b.errors.append("Sur %s : décale le bâtiment au bord de la rue." % str(rd["label"]))
				break
	return b.errors.is_empty()


## Règles d'un bâtiment de montagne : hors du village, sur la carte, près d'une gare d'arrivée.
func _check_summit(b: Building, r: Rect2) -> bool:
	var s: float = heightfield.world_size()
	if r.position.x < 0.0 or r.position.y < 0.0 or r.end.x > s or r.end.y > s:
		b.errors.append("Hors de la carte.")
		return false
	if buildable_rect().intersects(r):
		b.errors.append("%s se pose en montagne, près d'une gare d'arrivée, pas au village." % b.display_name())
		return false
	var best: float = INF
	for t: Vector2 in summit_sites():
		best = minf(best, t.distance_to(b.xz))
	if best > SUMMIT_RADIUS:
		b.errors.append("Pose-le près d'une gare d'arrivée de remontée (à moins de %d m)." % int(SUMMIT_RADIUS))
		return false
	if best < SUMMIT_MIN:
		b.errors.append("Trop près de la gare : écarte-le un peu.")
		return false
	return true


## Règles du site « foot » (base motoneige) : sur la carte, hors du village mais à moins de FOOT_RADIUS
## de son bord (au pied du domaine, accessible depuis la station).
func _check_foot(b: Building, r: Rect2) -> bool:
	var s: float = heightfield.world_size()
	if r.position.x < 0.0 or r.position.y < 0.0 or r.end.x > s or r.end.y > s:
		b.errors.append("Hors de la carte.")
		return false
	var br: Rect2 = buildable_rect()
	if br.intersects(r):
		b.errors.append("%s se pose hors du village, au pied des pistes." % b.display_name())
		return false
	var c: Vector2 = r.get_center()
	var near: Vector2 = Vector2(clampf(c.x, br.position.x, br.end.x), clampf(c.y, br.position.y, br.end.y))
	if c.distance_to(near) > FOOT_RADIUS:
		b.errors.append("Trop loin de la station : rapproche-la du village (moins de %d m)." % int(FOOT_RADIUS))
		return false
	return true


## Ajoute un bâtiment valide ; renvoie son id (0 si refusé, raisons dans b.errors).
func add_building(b: Building) -> int:
	if not check_building(b):
		return 0
	b.id = _next_id
	_next_id += 1
	buildings.append(b)
	building_added.emit(b)
	return b.id


## Coût du prochain niveau, -1 si impossible (bâtiment inconnu ou niveau maximum).
func upgrade_cost(id: int) -> int:
	var b: Building = get_building(id)
	return -1 if b == null else b.upgrade_cost()


## Passe le bâtiment au niveau suivant. Renvoie le coût à débiter, ou -1 (raison dans last_error).
## L'argent est vérifié et débité par l'appelant AVANT l'appel (upgrade_cost pour connaître le prix).
func upgrade(id: int) -> int:
	last_error = ""
	var b: Building = get_building(id)
	if b == null:
		last_error = "Bâtiment introuvable."
		return -1
	if not b.can_upgrade():
		last_error = "%s est déjà au niveau maximum." % b.display_name()
		return -1
	var cost: int = b.upgrade_cost()
	b.level += 1
	building_upgraded.emit(b)
	return cost


## Démolit un bâtiment. La dernière billetterie ne peut pas être démolie (la station en a besoin).
func remove(id: int) -> bool:
	last_error = ""
	for i: int in buildings.size():
		var b: Building = buildings[i]
		if b.id != id:
			continue
		if b.type_id == BuildingCatalog.TICKETS and count_type(BuildingCatalog.TICKETS) <= 1:
			last_error = "La station a besoin d'au moins une billetterie."
			return false
		buildings.remove_at(i)
		building_removed.emit(id)
		return true
	last_error = "Bâtiment introuvable."
	return false


func get_building(id: int) -> Building:
	for b: Building in buildings:
		if b.id == id:
			return b
	return null


## Bâtiment dont l'emprise contient le point xz (marge de tolérance au toucher en m), sinon null.
func building_at(xz: Vector2, margin: float = 0.0) -> Building:
	for b: Building in buildings:
		if b.rect().grow(margin).has_point(xz):
			return b
	return null


func count_type(type_id: String) -> int:
	var n: int = 0
	for b: Building in buildings:
		if b.type_id == type_id:
			n += 1
	return n


## Effets cumulés du village. Clés garanties : beds, parking, ticket_capacity, food_capacity,
## rental_capacity, school_capacity, attractiveness, satisfaction, upkeep_per_day, buildings, et pour le
## tourisme :
## - leisure_capacity : clients des loisirs servis par jour (patinoire, spa, boutiques, luge, place) ;
## - leisure_revenue : recette d'une journée où tous les loisirs sont pleins (Σ capacité × prix) ;
## - lodging_revenue : recette d'une nuit où tous les lits sont occupés (Σ lits × prix de la nuit) ;
## - leisure_satisfaction : satisfaction apportée par les loisirs et le décor.
func totals() -> Dictionary:
	var t: Dictionary = {
		"beds": 0, "parking": 0, "ticket_capacity": 0, "food_capacity": 0, "rental_capacity": 0,
		"school_capacity": 0, "attractiveness": 0, "satisfaction": 0, "upkeep_per_day": 0,
		"buildings": buildings.size(), "leisure_capacity": 0, "leisure_revenue": 0, "lodging_revenue": 0,
		"leisure_satisfaction": 0, "shuttle": 0,
	}
	for b: Building in buildings:
		var e: Dictionary = b.effects()
		for k: String in ["beds", "parking", "ticket_capacity", "food_capacity", "rental_capacity",
				"school_capacity", "attractiveness", "satisfaction", "leisure_capacity", "shuttle"]:
			t[k] = int(t[k]) + int(e.get(k, 0))
		t["upkeep_per_day"] = int(t["upkeep_per_day"]) + b.upkeep()
		t["lodging_revenue"] = int(t["lodging_revenue"]) + int(e["beds"]) * int(e["night_price"])
		var cat: String = BuildingCatalog.category_of(b.type_id)
		if cat == BuildingCatalog.CAT_LEISURE or cat == BuildingCatalog.CAT_DECOR:
			t["leisure_revenue"] = int(t["leisure_revenue"]) + int(e["leisure_capacity"]) * int(e["revenue_per_visitor"])
			t["leisure_satisfaction"] = int(t["leisure_satisfaction"]) + int(e["satisfaction"])
	return t


## Emprises de tous les bâtiments (pour que pistes et remontées puissent les éviter).
func footprints() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for b: Building in buildings:
		out.append(b.rect())
	return out


func to_dict() -> Dictionary:
	var bs: Array[Dictionary] = []
	for b: Building in buildings:
		bs.append(b.to_dict())
	return {"next_id": _next_id, "buildings": bs}


## Remplace le contenu par la sauvegarde (sans revérifier les règles : la sauvegarde fait foi).
func load_dict(d: Dictionary) -> void:
	for b: Building in buildings.duplicate():
		buildings.erase(b)
		building_removed.emit(b.id)
	var seen: Dictionary = {}
	var max_id: int = 0
	for bd: Variant in d.get("buildings", []):
		if not (bd is Dictionary):
			continue
		var b: Building = Building.from_dict(bd)
		if not BuildingCatalog.has_type(b.type_id):
			continue
		if b.id <= 0 or seen.has(b.id):
			b.id = 0  # id absent ou en double (sauvegarde modifiée) : réattribué plus bas
		else:
			seen[b.id] = true
			max_id = maxi(max_id, b.id)
		buildings.append(b)
	_next_id = maxi(int(d.get("next_id", 1)), max_id + 1)
	# Parties d'avant le réseau routier : un bâtiment posé là où passe désormais une route est
	# déplacé au plus près (niveau, id et type conservés).
	relocated_on_load = relocate_off_roads()
	for b: Building in buildings:
		if b.id == 0:
			b.id = _next_id
			_next_id += 1
		building_added.emit(b)


## Village de départ (1 billetterie, 1 parking, 1 hôtel, 2 chalets), chacun dans son quartier et en
## façade sur une rue : billetterie au pied des pistes (haut de la Grande Rue), parking le long de
## l'allée des parkings, hôtel et chalets de part et d'autre de l'Avenue des Chalets.
## Positions valides garanties sur le relief donné. Renvoie des bâtiments sans id, à passer à
## add_building (ou add_starter_layout).
static func starter_layout(hf: Heightfield) -> Array[Building]:
	var tmp: Village = Village.new(hf)
	var k: float = hf.scale()
	var c: Vector2 = Heightfield.VILLAGE_CENTER * k
	var wanted: Array[Array] = [
		[BuildingCatalog.TICKETS, Vector2(18.0, -78.0), 0],
		[BuildingCatalog.PARKING, Vector2(-42.0, 120.0), 0],
		[BuildingCatalog.HOTEL, Vector2(-30.0, 24.0), 0],
		[BuildingCatalog.CHALET, Vector2(-18.0, 54.0), 180],
		[BuildingCatalog.CHALET, Vector2(-36.0, 54.0), 180],
	]
	var out: Array[Building] = []
	for w: Array in wanted:
		var b: Building = tmp.find_spot(str(w[0]), c + (w[1] as Vector2) * k, int(w[2]))
		if b != null:
			tmp.add_building(b)
			var copy: Building = Building.create(b.type_id, b.xz, b.rotation, b.level)
			out.append(copy)
	return out


## Ajoute le village de départ ; renvoie le nombre de bâtiments posés.
func add_starter_layout() -> int:
	var n: int = 0
	for b: Building in starter_layout(heightfield):
		if add_building(b) != 0:
			n += 1
	return n


## Emplacement valide le plus proche de `target` (spirale sur la grille, ≤ 120 m), null si aucun.
## Suit les rues : parmi les places valides d'un même anneau et des deux suivants, préfère celles
## qui sont dans le quartier conseillé puis en façade sur une rue (sans s'éloigner de plus de 12 m).
## Sert au village de départ, au déplacement des bâtiments d'une sauvegarde, et au joueur.
func find_spot(type_id: String, target: Vector2, rotation: int) -> Building:
	var g: float = BuildingCatalog.GRID
	var best: Building = null
	var best_score: float = INF
	var first_ring: int = -1
	for ring: int in 21:
		if first_ring >= 0 and ring > first_ring + 2:
			break
		for dz: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var b: Building = Building.create(type_id, target + Vector2(dx, dz) * g, rotation)
				if not check_building(b):
					continue
				if first_ring < 0:
					first_ring = ring
				var score: float = b.xz.distance_to(target)
				if not VillageZones.is_good(heightfield, b):
					score += 40.0
				if not roads.fronts_street(b.rect()):
					score += 12.0
				if score < best_score:
					best_score = score
					best = b
	return best


## Vrai si le bâtiment est dans son quartier conseillé (le décor : partout).
func zone_ok(b: Building) -> bool:
	return VillageZones.is_good(heightfield, b)


## Remet sur une place libre les bâtiments d'une sauvegarde qui chevauchent une route (jamais supprimés :
## sans place libre, le bâtiment reste où il est). Renvoie le nombre de bâtiments déplacés.
func relocate_off_roads() -> int:
	var moved: int = 0
	for b: Building in buildings.duplicate():
		if not roads.rect_hits_road(b.rect()):
			continue
		var i: int = buildings.find(b)
		buildings.remove_at(i)
		var spot: Building = find_spot(b.type_id, b.xz, b.rotation)
		if spot == null:
			spot = find_spot(b.type_id, b.xz, (b.rotation + 90) % 360)
		if spot != null:
			b.xz = spot.xz
			b.rotation = spot.rotation
			moved += 1
		buildings.insert(i, b)
	return moved


## (dénivelé max-min, pente max en degrés) sous l'emprise, échantillonnée tous les ~3 m.
func _relief(r: Rect2) -> Vector2:
	var nx: int = maxi(2, int(ceil(r.size.x / 3.0)))
	var nz: int = maxi(2, int(ceil(r.size.y / 3.0)))
	var lo: float = INF
	var hi: float = -INF
	var slope: float = 0.0
	for iz: int in nz + 1:
		for ix: int in nx + 1:
			var x: float = r.position.x + r.size.x * float(ix) / nx
			var z: float = r.position.y + r.size.y * float(iz) / nz
			var h: float = heightfield.height_at(x, z)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	for p: Vector2 in [r.get_center(), r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
		slope = maxf(slope, heightfield.slope_deg(p.x, p.y))
	return Vector2(hi - lo, slope)


## Vrai si la polyligne `pts` passe à moins de `half_w` du rectangle (aligné sur les axes).
static func rect_hits_polyline(r: Rect2, pts: PackedVector2Array, half_w: float) -> bool:
	if pts.is_empty():
		return false
	var g: Rect2 = r.grow(maxf(half_w, 0.0))
	if pts.size() == 1:
		return _rect_point_distance(r, pts[0]) < half_w or r.has_point(pts[0])
	for i: int in pts.size() - 1:
		if _segment_hits_rect(pts[i], pts[i + 1], r, half_w, g):
			return true
	return false


static func _rect_point_distance(r: Rect2, p: Vector2) -> float:
	var q: Vector2 = Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	return q.distance_to(p)


static func _segment_hits_rect(a: Vector2, b: Vector2, r: Rect2, half_w: float, grown: Rect2) -> bool:
	if not grown.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(0.01)):
		return false
	if r.has_point(a) or r.has_point(b):
		return true
	var c: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i: int in 4:
		var e0: Vector2 = c[i]
		var e1: Vector2 = c[(i + 1) % 4]
		if SkiArea.segment_distance(a, b, e0, e1) < half_w:
			return true
		if Geometry2D.segment_intersects_segment(a, b, e0, e1) != null:
			return true
	return false
