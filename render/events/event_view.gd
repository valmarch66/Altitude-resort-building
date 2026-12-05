class_name EventView
extends Node3D
## Rendu léger du jour d'événement (étape 5) et de la météo : lit ResortSim.events, n'écrit jamais la sim.
##   - arche d'arrivée aux couleurs de l'événement + mâts à banderoles autour du site
##     (stade de géant, snowpark, ou front de neige pour le week-end famille et la nocturne) ;
##   - chute de neige plus ou moins forte selon la météo du jour (Atmosphere.set_snowfall).
## La foule plus dense vient de la simulation elle-même (demande × facteur de l'événement).
## Mis à jour seulement quand l'état change (événement, météo, site).

const ARCH_WIDTH: float = 26.0
const ARCH_HEIGHT: float = 10.0
const FLAG_COUNT: int = 8
const FLAG_RADIUS: float = 22.0
## Couleur de l'événement (bandeau de l'arche, drapeaux en alternance avec le laiton).
const EVENT_COLORS: Dictionary = {
	ResortEvents.Kind.GS_CUP: Color("C2362F"),
	ResortEvents.Kind.FREESTYLE: Color("2F7FC2"),
	ResortEvents.Kind.FAMILY: Color("2E9E6A"),
	ResortEvents.Kind.NIGHT: Color("7A4FC2"),
}
## Météo affichée par type de temps : (chute de neige, ciel couvert), 0..1. Grand beau : ciel dégagé ;
## neige fraîche : vraie chute de neige sous un ciel bas ; mauvais temps : tempête ; sans météo
## (premier jour, ancienne partie) : temps couvert à neige légère.
const WEATHER_LOOK: Dictionary = {
	ResortEvents.Weather.SUNNY: Vector2(0.0, 0.0),
	ResortEvents.Weather.FRESH_SNOW: Vector2(0.85, 0.75),
	ResortEvents.Weather.BAD: Vector2(1.0, 1.0),
}
const DEFAULT_LOOK: Vector2 = Vector2(0.3, 0.4)

var sim: ResortSim
var atmosphere: Atmosphere
var _key: String = "?"
var _decor: Node3D


func setup(p_sim: ResortSim, p_atmosphere: Atmosphere) -> void:
	sim = p_sim
	atmosphere = p_atmosphere
	refresh()


func _process(_delta: float) -> void:
	refresh()


## Reconstruit le décor et règle la neige si l'état a changé.
func refresh() -> void:
	if sim == null:
		return
	var site: Vector3 = sim.event_site()
	var key: String = "%d|%d|%s" % [sim.events.active, sim.events.weather_today, str(site.snapped(Vector3.ONE))]
	if key == _key:
		return
	_key = key
	if atmosphere != null:
		var look: Vector2 = weather_look(sim.events.weather_today)
		atmosphere.set_weather(look.x, look.y)
	if _decor != null:
		_decor.queue_free()
		_decor = null
	if sim.events.active == ResortEvents.NONE or not site.is_finite():
		return
	_decor = _build_decor(site, _site_dir(site), EVENT_COLORS.get(sim.events.active, AltitudeTheme.BRASS) as Color)
	add_child(_decor)


## Direction de la pente au site (le long de la piste de la zone), sinon vers le bas de la carte (+z).
func _site_dir(site: Vector3) -> Vector3:
	for zi: Dictionary in sim.ski_area.special_zones():
		if (zi["center"] as Vector3).distance_to(site) < 0.5:
			var p: Piste = sim.ski_area.get_piste(int(zi["piste_id"]))
			if p == null or p.path.size() < 3:
				break
			var best: int = 1
			for i: int in range(1, p.path.size() - 1):
				if p.path[i].distance_to(site) < p.path[best].distance_to(site):
					best = i
			var d: Vector3 = p.path[best + 1] - p.path[best - 1]
			d.y = 0.0
			if d.length() > 0.01:
				return d.normalized()
	return Vector3.BACK


func _build_decor(site: Vector3, dir: Vector3, col: Color) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "EventDecor"
	var hf: Heightfield = sim.ski_area.heightfield
	var side: Vector3 = dir.cross(Vector3.UP).normalized()
	var post_mat: StandardMaterial3D = _mat(Color("E9E6DF"))
	var band_mat: StandardMaterial3D = _mat(col)
	var brass_mat: StandardMaterial3D = _mat(AltitudeTheme.BRASS)
	# Arche : deux poteaux, une traverse et un bandeau coloré, en travers de la pente.
	for s: float in [-0.5, 0.5]:
		var base: Vector3 = site + side * ARCH_WIDTH * s
		base.y = hf.height_at(base.x, base.z)
		root.add_child(_box(Vector3(1.0, ARCH_HEIGHT, 1.0), base + Vector3.UP * ARCH_HEIGHT * 0.5, dir, post_mat))
	var top: Vector3 = site
	top.y = hf.height_at(site.x, site.z) + ARCH_HEIGHT
	root.add_child(_box(Vector3(ARCH_WIDTH + 1.0, 2.6, 0.6), top - Vector3.UP * 0.8, dir, band_mat))
	root.add_child(_box(Vector3(ARCH_WIDTH + 1.4, 0.35, 0.8), top + Vector3.UP * 0.6, dir, brass_mat))
	# Mâts à banderoles autour du site.
	for i: int in FLAG_COUNT:
		var a: float = TAU * (float(i) + 0.5) / float(FLAG_COUNT)
		var p: Vector3 = site + (side * cos(a) + dir * sin(a)) * FLAG_RADIUS
		p.y = hf.height_at(p.x, p.z)
		root.add_child(_box(Vector3(0.3, 7.0, 0.3), p + Vector3.UP * 3.5, dir, post_mat))
		root.add_child(_box(Vector3(0.15, 3.2, 1.8), p + Vector3(0.0, 5.2, 0.0) + dir * 0.9, dir,
				band_mat if i % 2 == 0 else brass_mat))
	return root


func _box(size: Vector3, center: Vector3, dir: Vector3, mat: Material) -> MeshInstance3D:
	var m: BoxMesh = BoxMesh.new()
	m.size = size
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Axe local z = direction de la pente : la largeur (x) est en travers.
	mi.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), center)
	return mi


static func weather_look(weather: int) -> Vector2:
	return WEATHER_LOOK.get(weather, DEFAULT_LOOK) as Vector2


func _mat(c: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m
