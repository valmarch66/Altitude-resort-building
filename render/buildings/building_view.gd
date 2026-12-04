class_name BuildingView
extends Node3D
## Vue d'un bâtiment du village (BuildingModels + matériau partagé).
## CONTRAT (même logique que PisteView / LiftView) :
## - build(hf: Heightfield, building: Building) -> void : (re)construit la vue (lecture seule de la simulation) :
##   position, orientation, hauteur du plancher au-dessus du point le plus haut de l'emprise, soubassement
##   jusqu'au point le plus bas ;
## - set_preview(valid: bool, good_zone: bool = true) -> void : aperçu fantôme vert (valide, bon quartier),
##   orange (valide hors de son quartier conseillé) ou rouge (refusé), sans ombre ;
## - commit() -> void : vue définitive (matériau normal, ombres) + animation de construction (~0,8 s) ;
## - set_level(n: int) -> void : reconstruit au niveau n + animation d'amélioration (~0,6 s) ;
## - set_window_glow(t: float) -> void : 0 = jour (vitres bleu sombre) … 1 = nuit (vitres chaudes) ;
##   compatible avec Atmosphere.window_glow_changed. Le matériau est partagé : un appel règle tout le village.
## Rendu : 1 maillage = 1 appel de dessin (+ ombres), < 3 000 triangles par bâtiment (bible) ;
## + 1 appel par animation (BuildingFx : patineurs, lugeurs, vapeur) pour les loisirs qui en ont.
## Regroupement : une fois posé et immobile, PlayerVillageView fusionne le maillage dans le lot du village
## (batched = vrai : le corps ne dessine plus rien, les animations BuildingFx restent) ; tout le village
## tient alors en 1 appel de dessin (+ 1 par passe d'ombre).

## Fin d'une animation de construction ou d'amélioration (le bâtiment peut rejoindre le lot du village).
signal settled

const BUILD_TIME: float = 0.8
const UPGRADE_TIME: float = 0.6
const DAY_GLOW: float = 0.0

const SHADER_CODE: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform float glow = 0.0;
varying float kind;
varying float lit_at;

void vertex() {
	kind = UV.y;
	lit_at = UV.x;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
	if (kind > 5.5) {
		// Ampoule, lanterne, étoile : couleur chaude le jour, vive le soir.
		EMISSION = COLOR.rgb * (0.2 + glow * 2.4);
	} else if (kind > 4.5) {
		// Enseigne : couleur pleine, légèrement éclairée le soir.
		EMISSION = COLOR.rgb * glow * 0.45;
	} else if (kind > 3.5) {
		METALLIC = 0.3;
		ROUGHNESS = 0.5;
	} else if (kind > 2.5) {
		// Verre : bleu sombre le jour, chaud et lumineux la nuit.
		// UV.x = seuil d'allumage propre à la vitre : allumage échelonné, ~1 vitre sur 6 reste éteinte.
		float on = smoothstep(lit_at * 0.75, lit_at * 0.75 + 0.18, glow) * (lit_at > 0.8 ? 0.12 : 1.0);
		ALBEDO = mix(vec3(0.12, 0.17, 0.26), COLOR.rgb * 0.55, clamp(glow * on, 0.0, 1.0));
		ROUGHNESS = 0.2;
		SPECULAR = 0.6;
		EMISSION = COLOR.rgb * (0.04 + glow * 2.6 * on);
	}
}
"""

## Aperçu fantôme : translucide, liseré plus dense sur les silhouettes, sans ombre.
const SHADER_GHOST: String = """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, blend_mix, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.35, 0.9, 0.45, 0.5);

void fragment() {
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	float lit = 0.8 + 0.2 * clamp(NORMAL.y, -1.0, 1.0);
	ALBEDO = tint.rgb * lit + vec3(rim * 0.3);
	ALPHA = clamp(tint.a + rim * 0.3, 0.0, 1.0);
}
"""

var building_id: int = 0
var type_id: String = ""
var level: int = 1
## Ancre du repère lointain (repère monde) et sorties de cheminée (repère monde, pour la fumée).
var pin_position: Vector3 = Vector3.ZERO
var smoke_points: PackedVector3Array = PackedVector3Array()
var triangles: int = 0

var _hf: Heightfield = null
var _building: Building = null
var _seed: int = 1
var _foundation: float = 0.5
var _mi: MeshInstance3D
var _mesh: ArrayMesh = null
## Vrai quand le maillage est dessiné par le lot du village (PlayerVillageView) : le corps est vide.
var batched: bool = false:
	set(v):
		batched = v
		_mi.mesh = null if v else _mesh
var _committed: bool = false
var _anim_t: float = -1.0
var _anim_len: float = BUILD_TIME
var _anim_kind: int = 0   ## 0 = construction, 1 = amélioration
var _fx_desc: Array = []
var _fx: BuildingFx = null

static var _material: ShaderMaterial
static var _ghosts: Dictionary = {}


func _init() -> void:
	_mi = MeshInstance3D.new()
	_mi.name = "Body"
	add_child(_mi)
	set_process(false)


func build(hf: Heightfield, building: Building) -> void:
	_hf = hf
	_building = building
	building_id = building.id
	type_id = building.type_id
	level = building.level
	_seed = SimRng.hash2(int(building.xz.x), int(building.xz.y), 919) & 0xFFFF
	var r: Rect2 = building.rect()
	var hi: float = -INF
	var lo: float = INF
	var steps: int = 4
	for iz: int in steps + 1:
		for ix: int in steps + 1:
			var x: float = r.position.x + r.size.x * float(ix) / steps
			var z: float = r.position.y + r.size.y * float(iz) / steps
			var gy: float = VillageView.ground_height(hf, x, z)
			hi = maxf(hi, gy)
			lo = minf(lo, gy)
	_foundation = hi - lo + 0.6
	transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(building.rotation))), Vector3(building.xz.x, hi + 0.15, building.xz.y))
	_rebuild_mesh()


func set_preview(valid: bool, good_zone: bool = true) -> void:
	_committed = false
	batched = false
	_mi.material_override = _ghost_material(valid, good_zone)
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clear_fx()
	_stop_anim()


func commit() -> void:
	_committed = true
	_mi.material_override = null
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_make_fx()
	_start_anim(0, BUILD_TIME)


func set_level(n: int) -> void:
	if n == level and _mesh != null:
		return
	level = n
	_rebuild_mesh()
	if _committed:
		_start_anim(1, UPGRADE_TIME)


func set_window_glow(t: float) -> void:
	shared_material().set_shader_parameter("glow", clampf(t, 0.0, 1.0))


## Vrai pendant une animation de construction ou d'amélioration.
func is_animating() -> bool:
	return _anim_t >= 0.0


## Termine immédiatement l'animation en cours (tests, chargement d'une sauvegarde).
func finish_animation() -> void:
	_stop_anim()


func triangle_count() -> int:
	return triangles


## Maillage à fusionner dans le lot du village (repère du bâtiment), null tant qu'il est en aperçu ou animé.
func batch_mesh() -> ArrayMesh:
	if not _committed or is_animating() or _mesh == null or _mesh.get_surface_count() == 0:
		return null
	return _mesh


func _rebuild_mesh() -> void:
	var info: Dictionary = BuildingModels.generate(type_id, level, _foundation, _seed)
	var mesh: ArrayMesh = info["mesh"]
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, shared_material())
	_mesh = mesh
	_mi.mesh = null if batched else mesh
	triangles = int(info["tris"])
	pin_position = transform * (info["pin"] as Vector3)
	smoke_points = PackedVector3Array()
	for p: Vector3 in info["smoke"] as PackedVector3Array:
		smoke_points.append(transform * p)
	_fx_desc = info.get("fx", [])
	if _committed:
		_make_fx()


## Animations (patineurs, lugeurs, vapeur), null si le bâtiment n'en a pas.
func fx() -> BuildingFx:
	return _fx


func _clear_fx() -> void:
	if _fx != null:
		_fx.queue_free()
		_fx = null


func _make_fx() -> void:
	_clear_fx()
	if _fx_desc.is_empty():
		return
	_fx = BuildingFx.new()
	_fx.name = "Fx"
	_mi.add_child(_fx)
	_fx.setup(_fx_desc, _seed)


func _start_anim(kind: int, duration: float) -> void:
	_anim_kind = kind
	_anim_len = duration
	_anim_t = 0.0
	_apply_anim(0.0)
	set_process(true)


func _stop_anim() -> void:
	var was: bool = _anim_t >= 0.0
	_anim_t = -1.0
	_mi.scale = Vector3.ONE
	_mi.position = Vector3.ZERO
	set_process(false)
	if was:
		settled.emit()


func _process(delta: float) -> void:
	if _anim_t < 0.0:
		set_process(false)
		return
	_anim_t += delta
	if _anim_t >= _anim_len:
		_stop_anim()
		return
	_apply_anim(_anim_t / _anim_len)


## Construction : le bâtiment sort du sol avec un léger rebond (échelle y 0 → 1,1 → 1) ;
## amélioration : petit écrasement puis rebond.
func _apply_anim(t: float) -> void:
	if _anim_kind == 0:
		var y: float = _ease_out_back(clampf(t * 1.1, 0.0, 1.0), 2.2)
		var xz: float = lerpf(0.86, 1.0, _ease_out_back(t, 1.4))
		_mi.scale = Vector3(xz, maxf(y, 0.02), xz)
	else:
		var s: float = sin(t * PI)
		var wob: float = sin(t * PI * 3.0) * (1.0 - t)
		_mi.scale = Vector3(1.0 + 0.05 * s, 1.0 - 0.08 * s + 0.06 * wob, 1.0 + 0.05 * s)


static func _ease_out_back(t: float, overshoot: float) -> float:
	var c3: float = overshoot + 1.0
	var u: float = t - 1.0
	return 1.0 + c3 * u * u * u + overshoot * u * u


static func shared_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		var sh: Shader = Shader.new()
		sh.code = SHADER_CODE
		_material.shader = sh
		_material.set_shader_parameter("glow", DAY_GLOW)
	return _material


static func _ghost_material(valid: bool, good_zone: bool = true) -> ShaderMaterial:
	var key: int = (2 if good_zone else 1) if valid else 0
	if not _ghosts.has(key):
		var m: ShaderMaterial = ShaderMaterial.new()
		var sh: Shader = Shader.new()
		sh.code = SHADER_GHOST
		m.shader = sh
		var tints: Array[Color] = [Color(1.0, 0.24, 0.2, 0.6), Color(1.0, 0.66, 0.18, 0.55), Color(0.35, 0.9, 0.45, 0.5)]
		m.set_shader_parameter("tint", tints[key])
		_ghosts[key] = m
	return _ghosts[key]
