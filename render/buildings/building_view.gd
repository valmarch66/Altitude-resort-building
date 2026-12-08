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

## Matériaux procéduraux légers (étape 9, « moins plastique ») : genre du sommet (UV.y) + position monde.
## 7 = bois (veinage horizontal, planches inégales, bois vieilli gris-argent par plaques), 8 = pierre
## (grain, lichens, coulures), 9 = crépi (grain fin, salissures en pied), 10 = lauze/tavaillon (rangs),
## 2 = neige (douce, bleutée dans les replis). Les autres genres reçoivent une variation de teinte douce.
const SHADER_CODE: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform float glow = 0.0;
varying float kind;
varying float lit_at;
varying vec3 w_pos;
varying vec3 w_nrm;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	kind = UV.y;
	lit_at = UV.x;
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 col = COLOR.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
	int k = int(kind + 0.5);
	vec3 n = normalize(w_nrm);
	// Coordonnées de façade : u le long du mur (horizontal), v vertical ; sur un toit : plan xz.
	vec3 t = normalize(vec3(-n.z, 0.0, n.x) + vec3(1e-4, 0.0, 0.0));
	vec2 fc = abs(n.y) < 0.7 ? vec2(dot(w_pos, t), w_pos.y) : w_pos.xz;
	float fade = 1.0 - smoothstep(140.0, 420.0, length(w_pos - CAMERA_POSITION_WORLD));
	if (k == 7) {
		// Bois : veines étirées le long des madriers, planches plus ou moins foncées, plaques grisées.
		float grain = vnoise(vec2(fc.x * 0.55, fc.y * 18.0)) * 0.6 + vnoise(vec2(fc.x * 2.1, fc.y * 41.0)) * 0.4;
		float board = hash12(vec2(floor(fc.x / 2.7), floor(fc.y / 0.5)));
		float aged = smoothstep(0.45, 0.85, vnoise(fc * vec2(0.18, 0.35) + 3.7));
		col *= mix(1.0, 0.82 + grain * 0.32, fade) * (0.92 + board * 0.14);
		float l = dot(col, vec3(0.33));
		// Mélèze patiné : moins orangé (désaturé, plus brun), plaques gris-argent au soleil.
		col = mix(col, vec3(l) * vec3(1.08, 0.96, 0.84), 0.28);
		col = mix(col, vec3(l) * vec3(1.02, 0.99, 0.95) + 0.04, aged * 0.4);
		ROUGHNESS = 0.82;
	} else if (k == 8) {
		// Pierre appareillée : grain, lichens ocre, coulures sombres sous les corniches.
		float g = vnoise(fc * 3.3) * 0.5 + vnoise(fc * 9.0) * 0.5;
		float lichen = smoothstep(0.62, 0.82, vnoise(fc * 0.9 + 11.0));
		float streak = smoothstep(0.55, 0.9, vnoise(vec2(fc.x * 1.6, fc.y * 0.25)));
		col *= mix(1.0, 0.84 + g * 0.3, fade);
		col = mix(col, col * vec3(1.12, 1.05, 0.78), lichen * 0.35 * fade);
		col *= 1.0 - streak * 0.12;
		ROUGHNESS = 0.95;
	} else if (k == 9) {
		// Crépi : grain fin et salissure douce en bas des murs.
		float g = vnoise(fc * 6.0) * 0.5 + vnoise(fc * 1.3) * 0.5;
		col *= mix(1.0, 0.95 + g * 0.08, fade);
		ROUGHNESS = 0.97;
	} else if (k == 10) {
		// Lauze / tavaillon : rangs décalés, teinte irrégulière d'une pièce à l'autre.
		vec2 c = fc / vec2(0.55, 0.32);
		float row = floor(c.y);
		float piece = hash12(vec2(floor(c.x + row * 0.5), row));
		col *= 0.82 + piece * 0.3;
		col *= 0.9 + 0.1 * smoothstep(0.0, 0.25, fract(c.y));
		ROUGHNESS = 0.9;
	} else if (k == 2) {
		// Neige douce : grain léger, bleutée sur les flancs, un peu satinée.
		float g = vnoise(w_pos.xz * 1.7) * 0.5 + vnoise(w_pos.xz * 0.4) * 0.5;
		col *= 0.97 + g * 0.05;
		col = mix(col, col * vec3(0.9, 0.95, 1.05), clamp(1.0 - n.y, 0.0, 1.0) * 0.5);
		ROUGHNESS = 0.7;
		SPECULAR = 0.35;
	} else if (k == 0) {
		col *= 1.0 + (vnoise(fc * 1.1) - 0.5) * 0.08 * fade;
	}
	ALBEDO = col;
	if (kind > 5.5 && kind < 6.5) {
		// Ampoule, lanterne, étoile : couleur chaude le jour, vive le soir.
		EMISSION = COLOR.rgb * (0.2 + glow * 2.4);
	} else if (kind > 4.5 && kind < 5.5) {
		// Enseigne : couleur pleine, légèrement éclairée le soir.
		EMISSION = COLOR.rgb * glow * 0.45;
	} else if (kind > 3.5 && kind < 4.5) {
		METALLIC = 0.3;
		ROUGHNESS = 0.5;
	} else if (kind > 2.5 && kind < 3.5) {
		// Verre : bleu sombre le jour (reflet du ciel en haut de vitre), chaud et lumineux la nuit.
		// UV.x = seuil d'allumage propre à la vitre : allumage échelonné, ~1 vitre sur 6 reste éteinte.
		float on = smoothstep(lit_at * 0.75, lit_at * 0.75 + 0.18, glow) * (lit_at > 0.8 ? 0.12 : 1.0);
		float sky = fract(w_pos.y * 0.37 + dot(w_pos.xz, vec2(0.11, 0.07)));
		ALBEDO = mix(vec3(0.12, 0.17, 0.26) + vec3(0.05, 0.07, 0.09) * sky, COLOR.rgb * 0.55, clamp(glow * on, 0.0, 1.0));
		ROUGHNESS = 0.15;
		SPECULAR = 0.7;
		EMISSION = COLOR.rgb * (0.04 + glow * 2.6 * on);
		if (lit_at < 0.02) {
			// Vitrine : intérieur chaud visible en plein jour (étalages éclairés).
			ALBEDO = mix(ALBEDO, COLOR.rgb * vec3(0.75, 0.6, 0.45), 0.55);
			EMISSION += COLOR.rgb * 0.35;
		}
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
var _custom_hash: int = 0   ## empreinte de la personnalisation affichée (étape 12)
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
	if n == level and _mesh != null and _custom_hash == _current_custom().hash():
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


## Personnalisation du bâtiment (Building.custom), sans la somme payée (invisible).
func _current_custom() -> Dictionary:
	if _building == null:
		return {}
	var c: Dictionary = _building.custom.duplicate()
	c.erase(BuildingStyle.PAID)
	return c


func _rebuild_mesh() -> void:
	var cust: Dictionary = _current_custom()
	_custom_hash = cust.hash()
	var info: Dictionary = BuildingModels.generate(type_id, level, _foundation, _seed, cust)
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
