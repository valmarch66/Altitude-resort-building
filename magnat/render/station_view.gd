class_name StationView
extends Node3D
## Carte 3D de Val Sorbier, esprit carte postale : relief enneigé à facettes, forêts en strates, pistes
## damées, télécabine rouge animée, routes, chapelle, et les bâtiments du jeu (un maillage par bâtiment,
## reconstruit quand son état change). Lit la simulation, ne l'écrit jamais.

const BUILDING_SHADER: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform float glow = 0.5;
uniform float summer = 0.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.58, 0.26);
varying float kind;
varying vec3 wpos;
varying vec3 wnrm;
float hsh(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hsh(i), hsh(i + vec2(1.0, 0.0)), f.x), mix(hsh(i + vec2(0.0, 1.0)), hsh(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	kind = UV.y;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 c = COLOR.rgb;
	// La neige des toits et des bas-côtés ne fond qu'en vraie saison d'été, comme celle du relief.
	float melt = smoothstep(0.6, 1.0, summer);
	// Matières procédurales (sans texture) : le détail s'efface avec la distance pour ne pas scintiller.
	float fw = length(fwidth(wpos));
	float fine = 1.0 - smoothstep(0.04, 0.16, fw);
	vec2 wall = abs(wnrm.x) > abs(wnrm.z) ? wpos.zy : wpos.xy;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float sat = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
	bool vertical = abs(wnrm.y) < 0.5;
	if (kind < 0.5 || (kind > 0.5 && kind < 1.5)) {
		// Variation douce de teinte à grande échelle (pas deux pans de mur identiques).
		c *= 0.955 + 0.09 * vnoise(wpos.xz / 6.0 + wpos.y / 9.0);
		if (c.g > c.r * 1.25 && c.g >= c.b && lum < 0.32) {
			// Feuillage des sapins : touffes d'aiguilles et dessus éclairé par le ciel (plus d'aplat).
			float tuft = vnoise(vec2(wpos.x + wpos.z, wpos.y * 1.6) * 1.8) * 0.6 + vnoise(wpos.xz * 0.9 + wpos.y) * 0.4;
			c *= mix(1.0, 0.80 + 0.36 * tuft, 0.35 + 0.65 * fine);
			c *= 0.88 + 0.22 * clamp(wnrm.y + 0.3, 0.0, 1.0);
			c = mix(c, c * vec3(0.92, 1.02, 1.08), 0.5);
		} else if (vertical && c.r > c.b + 0.06 && lum < 0.42) {
			// Bois : planches horizontales et veinage.
			float plank = smoothstep(0.0, 0.08, fract(wpos.y * 4.0)) * smoothstep(1.0, 0.9, fract(wpos.y * 4.0));
			float grain = vnoise(vec2(wall.x * 0.9, wpos.y * 22.0));
			c *= mix(1.0, (0.80 + 0.20 * plank) * (0.93 + 0.12 * grain), fine);
		} else if (sat < 0.10 && lum > 0.22 && lum < 0.62) {
			// Pierre : moellons irréguliers, joints plus sombres.
			vec2 q = wall * vec2(2.2, 3.4);
			q.x += floor(q.y) * 0.5;
			float st = hsh(floor(q));
			vec2 fq = fract(q);
			float joint = smoothstep(0.0, 0.10, fq.x) * smoothstep(1.0, 0.90, fq.x) * smoothstep(0.0, 0.12, fq.y) * smoothstep(1.0, 0.88, fq.y);
			c *= mix(1.0, (0.86 + 0.20 * st) * (0.78 + 0.22 * joint), fine * (vertical ? 1.0 : 0.35));
		} else if (lum >= 0.55 && vertical) {
			// Crépi : grain fin et légères coulures.
			c *= mix(1.0, 0.965 + 0.05 * vnoise(wall * 7.0) - 0.03 * vnoise(vec2(wall.x * 3.0, wpos.y * 0.6)), fine);
		}
	}
	if (kind > 1.5 && kind < 2.15) {
		c = mix(c, vec3(0.38, 0.30, 0.24), melt * 0.85);
		// Neige des toits : bord bleuté côté ombre, ondulations légères.
		c *= 0.97 + 0.05 * vnoise(wpos.xz * 0.7);
		c = mix(c, c * vec3(0.88, 0.93, 1.0), clamp(1.0 - wnrm.y, 0.0, 1.0) * 0.6);
		EMISSION = c * 0.08 * (1.0 - melt);
	} else if (kind >= 2.15 && kind < 2.5) {
		// Neige au sol (pistes, bas-côtés) : devient prairie l'été, un peu plus claire que l'herbe.
		c *= 0.975 + 0.04 * vnoise(wpos.xz / 5.0);
		c = mix(c, vec3(0.52, 0.60, 0.36), melt * 0.95);
	}
	ALBEDO = c;
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
	if (kind > 2.5) {
		ALBEDO = c * 0.5;
		ROUGHNESS = 0.2;
		EMISSION = mix(glow_color, c, 0.3) * glow * 1.9;
	}
}
"""

const TERRAIN_SHADER: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform float snowline = -9999.0;
uniform vec3 snow_col : source_color = vec3(0.94, 0.945, 0.955);
uniform vec3 snow_shade : source_color = vec3(0.80, 0.86, 0.97);
uniform vec3 rock_col : source_color = vec3(0.47, 0.45, 0.44);
uniform vec3 grass_col : source_color = vec3(0.47, 0.56, 0.33);
varying vec3 wpos;
varying vec3 wn;
float hsh(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hsh(i), hsh(i + vec2(1.0, 0.0)), f.x), mix(hsh(i + vec2(0.0, 1.0)), hsh(i + vec2(1.0, 1.0)), f.x), f.y);
}
// Relief de détail (congères, bosses) : hauteur fictive dont on tire une normale, sans géométrie.
float bumps(vec2 p) {
	return vnoise(p / 9.0) * 0.18 + vnoise(p / 23.0 + vec2(3.1, 7.7)) * 0.7 + vnoise(p / 61.0) * 1.6;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float dist = length(wpos - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	float near = 1.0 - smoothstep(250.0, 900.0, dist);
	vec2 p = wpos.xz;
	float e = 1.2;
	float b0 = bumps(p);
	float bx = bumps(p + vec2(e, 0.0)) - b0;
	float bz = bumps(p + vec2(0.0, e)) - b0;
	vec3 n = normalize(wn + vec3(-bx, 0.0, -bz) * (1.1 * near + 0.35));
	float slope = 1.0 - wn.y;
	float nz = vnoise(p / 14.0) * 0.6 + vnoise(p / 55.0) * 0.4;
	float rock = smoothstep(0.38, 0.50, slope + (nz - 0.5) * 0.10);
	float snow = smoothstep(snowline - 25.0, snowline + 25.0, wpos.y + (nz - 0.5) * 30.0);
	// Neige : légèrement bleutée dans les creux et sur les pentes, quelques plaques plus mates.
	float hollow = clamp((1.0 - COLOR.r) * 5.0, 0.0, 1.0);
	vec3 snowy = mix(snow_col, snow_shade, clamp(slope * 1.4 + hollow * 0.5 + (0.5 - b0 / 3.25) * 0.25, 0.0, 0.7));
	snowy *= 0.975 + nz * 0.04;
	vec3 grass = grass_col * (0.86 + nz * 0.22) * mix(vec3(1.0), vec3(1.06, 1.02, 0.86), vnoise(p / 31.0));
	vec3 ground = mix(grass, snowy, snow);
	// Rochers : strates légères, à moitié enfarinés en hiver.
	float strata = 0.9 + 0.1 * sin(wpos.y * 0.45 + nz * 6.0);
	vec3 rk = rock_col * (0.80 + nz * 0.30) * strata;
	rk = mix(rk, snowy * 0.92, snow * 0.45 * smoothstep(0.3, 0.8, vnoise(p / 9.0)));
	vec3 c = mix(ground, rk, rock * (1.0 - 0.30 * snow));
	c *= mix(1.0, COLOR.r, 0.8);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(0.78, 0.95, rock);
	SPECULAR = mix(0.35, 0.15, rock) * snow + 0.15 * (1.0 - snow);
}
"""

## Distance (m) au-delà de laquelle les sapins passent en version simplifiée.
const TREE_LOD_DIST: float = 600.0
## Neige posée au sol (pistes, bas-côtés des routes) : prairie l'été.
const KIND_GROUND_SNOW: float = 2.25

const PISTES: Array[Dictionary] = [
	{"col": Color(0.25, 0.62, 0.30), "w": 30.0, "pts": [Vector2(-60, -960), Vector2(110, -830), Vector2(215, -650), Vector2(175, -460), Vector2(90, -310), Vector2(38, -228)]},
	{"col": Color(0.20, 0.42, 0.78), "w": 34.0, "pts": [Vector2(-82, -955), Vector2(-40, -770), Vector2(-118, -570), Vector2(-62, -390), Vector2(-28, -232)]},
	{"col": Color(0.80, 0.18, 0.18), "w": 30.0, "pts": [Vector2(-120, -940), Vector2(-262, -770), Vector2(-226, -545), Vector2(-160, -365), Vector2(-112, -238)]},
	{"col": Color(0.10, 0.10, 0.12), "w": 26.0, "pts": [Vector2(-30, -985), Vector2(30, -760), Vector2(64, -540), Vector2(70, -380), Vector2(66, -236)]},
]

const ROADS: Array[Array] = [
	[Vector2(60, 1150), Vector2(30, 700), Vector2(6, 360), Vector2(0, 150), Vector2(0, 30)],
	[Vector2(-150, -128), Vector2(150, -128), Vector2(150, 30), Vector2(-150, 30), Vector2(-150, -128)],
	[Vector2(150, -40), Vector2(232, -88), Vector2(282, -6), Vector2(270, 96)],
	[Vector2(-150, 30), Vector2(-218, 96), Vector2(-246, 170), Vector2(-228, 262)],
	[Vector2(0, 100), Vector2(120, 140), Vector2(200, 200), Vector2(272, 132)],
	[Vector2(0, -128), Vector2(0, -212)],
	[Vector2(0, 30), Vector2(0, -128)],
]

const GONDOLA_BOTTOM: Vector2 = Vector2(-8.0, -236.0)
const GONDOLA_TOP: Vector2 = Vector2(-70.0, -965.0)
const PLAZA: Vector2 = Vector2(0.0, -48.0)

var game: Game
var building_mat: ShaderMaterial
var terrain_mat: ShaderMaterial
var _nodes: Dictionary = {}        ## id bâtiment -> MeshInstance3D
var _sig: Dictionary = {}          ## id bâtiment -> signature de l'état affiché
var _ring: MeshInstance3D
var _ring_t: float = 0.0
var _cabins: Array[Node3D] = []
var _cable: PackedVector3Array = PackedVector3Array()
var _cable_len: float = 0.0
var _gondola_t: float = 0.0
var _skiers: MultiMeshInstance3D
var _cars: MultiMeshInstance3D
var _car_paths: Array[PackedVector3Array] = []
var _car_lengths: Array[float] = []
var _car_state: PackedFloat32Array = PackedFloat32Array()
var _skier_paths: Array[PackedVector3Array] = []
var _skier_state: PackedFloat32Array = PackedFloat32Array()
var selected: int = -1
var _decor: PackedVector2Array = PackedVector2Array()
var summer: float = 0.0
var sun: DirectionalLight3D
var env: Environment
## Mode « Hameau » : pistes réellement dessinées (celles de Val Sorbier, ou la piste du téléski), routes de la
## ville, éléments posés (chapelle, places), calque des parcelles, fantôme du bâtiment à construire.
var _pistes: Array[Dictionary] = PISTES
var _road_paths: Array[PackedVector2Array] = []
var _city_roads: MeshInstance3D
var _city_feats: MeshInstance3D
var _overlay: MeshInstance3D
var _ghost: MeshInstance3D
var _preview: MeshInstance3D
var _road_ver: int = -1
var _line_ver: int = -1
var _bus_road_ver: int = -1
var _buses: MultiMeshInstance3D
var _bus_paths: Array[PackedVector3Array] = []
var _bus_stops: Array[PackedFloat32Array] = []   ## distances des arrêts le long de chaque parcours
var _bus_t: PackedFloat32Array = PackedFloat32Array()
var _bus_wait: PackedFloat32Array = PackedFloat32Array()
var _city_ver: int = -1
var overlay_on: bool = false
var _grid_trees: Array[Transform3D] = []   ## sapins candidats dans la vallée constructible
var _grid_forest: MultiMeshInstance3D
const CHUNK: float = 144.0
var _bmesh: Dictionary = {}        ## id bâtiment -> maillage (Hameau, bâtiments fusionnés)
var _chunks: Dictionary = {}       ## carré de 144 m -> MeshInstance3D fusionné
var _dirty_chunks: Dictionary = {}


func setup(g: Game) -> void:
	game = g
	building_mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = BUILDING_SHADER
	building_mat.shader = sh
	_build_environment()
	_build_terrain()
	if g.city != null:
		_pistes = [{"col": Color(0.25, 0.62, 0.30), "w": 26.0, "pts": [City.LIFT_TOP + Vector2(-30, 6), City.LIFT_TOP.lerp(City.LIFT_BOTTOM, 0.5) + Vector2(-38, 0), City.LIFT_BOTTOM + Vector2(-26, -14)]}]
		_road_paths = _city_runs()
		_build_pistes()
		_build_forest()
		_build_city_static()
		_build_skiers()
	else:
		for r: Array in ROADS:
			_road_paths.append(catmull(r, 6.0) if r.size() > 2 else _densify(PackedVector2Array([r[0], r[1]]), 6.0))
		_build_roads()
		_build_pistes()
		_build_decor_chalets()
		_build_forest()
		_build_gondola()
		_build_plaza()
		_build_skiers()
	_build_cars()
	_ring = MeshInstance3D.new()
	_ring.mesh = _ring_mesh()
	var rm: StandardMaterial3D = StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.95, 0.76, 0.36, 0.9)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.no_depth_test = false
	_ring.material_override = rm
	_ring.visible = false
	add_child(_ring)
	refresh()


func ground(x: float, z: float) -> float:
	return Terrain.height(x, z)


# =============================================================================================
# Lumière et ciel
# =============================================================================================

func _build_environment() -> void:
	var we: WorldEnvironment = WorldEnvironment.new()
	env = Environment.new()
	var sky: Sky = Sky.new()
	var psm: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	# Ciel d'altitude : bleu profond au zénith, horizon doré pâle, voile laiteux près des crêtes.
	psm.sky_top_color = Color(0.20, 0.40, 0.72)
	psm.sky_horizon_color = Color(0.86, 0.87, 0.88)
	psm.sky_curve = 0.09
	psm.ground_horizon_color = Color(0.86, 0.87, 0.89)
	psm.ground_bottom_color = Color(0.58, 0.64, 0.74)
	psm.sun_angle_max = 18.0
	psm.sun_curve = 0.08
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Ombre portée et faces à contre-jour : bleu ciel (neige crédible), soleil chaud de fin de matinée.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.66, 0.92)
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.86
	env.tonemap_white = 1.25
	# Brume atmosphérique : légère et bleutée au loin, pour la profondeur sans délaver le village.
	env.fog_enabled = true
	env.fog_light_color = Color(0.74, 0.80, 0.90)
	env.fog_density = 0.0002
	env.fog_sky_affect = 0.35
	env.fog_aerial_perspective = 0.45
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.88, 0.72)
	sun.light_energy = 0.58
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	sun.directional_shadow_max_distance = 700.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.18
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_blur = 1.6
	sun.shadow_opacity = 0.82
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(0.82, -0.36, -0.44), Vector3.UP)


## Portée des ombres ajustée à la hauteur de la caméra : de près, toute la résolution sert au village
## (bords nets, pas de crénelage) ; de loin, elles couvrent la vue.
func _fit_shadows() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or sun == null:
		return
	var cp: Vector3 = cam.global_position
	var above: float = cp.y - Terrain.height(cp.x, cp.z)
	var want: float = clampf(above * 3.4, 200.0, 820.0)
	if absf(want - sun.directional_shadow_max_distance) > 12.0:
		sun.directional_shadow_max_distance = want


func set_summer(v: float) -> void:
	summer = clampf(v, 0.0, 1.0)
	building_mat.set_shader_parameter("summer", summer)
	terrain_mat.set_shader_parameter("snowline", lerpf(-9999.0, 260.0, summer))
	if _skiers != null:
		_skiers.visible = summer < 0.5


# =============================================================================================
# Relief
# =============================================================================================

func _build_terrain() -> void:
	var x0: float = -1500.0
	var z0: float = -1600.0
	var x1: float = 1500.0
	var z1: float = 1300.0
	# Maille fine au village, plus large au loin ; maillage indexé à normales lissées (plus de facettes) :
	# le détail fin vient du shader (bosses de neige), pas de la géométrie.
	var xs: PackedFloat32Array = _axis(x0, x1, 420.0, 10.0, 34.0)
	var zs: PackedFloat32Array = _axis(z0, z1, 420.0, 10.0, 34.0, -60.0)
	var nx: int = xs.size()
	var nz: int = zs.size()
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	cols.resize(nx * nz)
	for zi: int in nz:
		for xi: int in nx:
			var x: float = xs[xi]
			var z: float = zs[zi]
			var h: float = Terrain.height(x, z)
			verts[zi * nx + xi] = Vector3(x, h, z)
			# Normale analytique lissée : écart proportionnel à la maille pour gommer le bruit des facettes.
			var e: float = clampf(_cell(xs, xi) * 0.75, 3.0, 18.0)
			var hx: float = Terrain.height(x + e, z) - Terrain.height(x - e, z)
			var hz: float = Terrain.height(x, z + e) - Terrain.height(x, z - e)
			norms[zi * nx + xi] = Vector3(-hx, 2.0 * e, -hz).normalized()
			# Creux plus sombres, crêtes plus claires (occlusion douce peinte dans les sommets).
			var r: float = 26.0
			var lap: float = (Terrain.height(x + r, z) + Terrain.height(x - r, z) + Terrain.height(x, z + r) + Terrain.height(x, z - r)) * 0.25 - h
			var cav: float = clampf(1.0 - lap * 0.010, 0.86, 1.0)
			cols[zi * nx + xi] = Color(cav, cav, cav)
	var idx: PackedInt32Array = PackedInt32Array()
	idx.resize((nx - 1) * (nz - 1) * 6)
	var w: int = 0
	for zi: int in nz - 1:
		for xi: int in nx - 1:
			var a: int = zi * nx + xi
			var b: int = a + 1
			var c: int = a + nx + 1
			var d: int = a + nx
			# Diagonale choisie selon le relief (la plus courte en hauteur) : arêtes moins visibles.
			if absf(verts[a].y - verts[c].y) <= absf(verts[b].y - verts[d].y):
				idx[w] = a; idx[w + 1] = b; idx[w + 2] = c
				idx[w + 3] = a; idx[w + 4] = c; idx[w + 5] = d
			else:
				idx[w] = a; idx[w + 1] = b; idx[w + 2] = d
				idx[w + 3] = b; idx[w + 4] = c; idx[w + 5] = d
			w += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	terrain_mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = TERRAIN_SHADER
	terrain_mat.shader = sh
	mesh.surface_set_material(0, terrain_mat)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


static func _cell(xs: PackedFloat32Array, i: int) -> float:
	return xs[mini(i + 1, xs.size() - 1)] - xs[maxi(i - 1, 0)]


func _axis(a: float, b: float, near: float, fine: float, coarse: float, centre: float = 0.0) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var v: float = a
	while v < b:
		out.append(v)
		var dd: float = absf(v - centre)
		v += fine if dd < near else lerpf(fine, coarse, clampf((dd - near) / 500.0, 0.0, 1.0))
	out.append(b)
	return out


# =============================================================================================
# Routes, pistes, place
# =============================================================================================

static func catmull(pts: Array, step: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var n: int = pts.size()
	for i: int in n - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, n - 1)]
		var seg: int = maxi(1, int(p1.distance_to(p2) / step))
		for s: int in seg:
			var t: float = float(s) / float(seg)
			var t2: float = t * t
			var t3: float = t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[n - 1])
	return out


func _ribbon(k: MeshKit, path: PackedVector2Array, width: float, lift: float, col: Color, kind: float, edge: Color = Color(0, 0, 0, 0)) -> void:
	var prev_l: Vector3
	var prev_r: Vector3
	for i: int in path.size():
		var p: Vector2 = path[i]
		var dir: Vector2 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var nrm: Vector2 = Vector2(-dir.y, dir.x)
		var lp: Vector2 = p + nrm * width * 0.5
		var rp: Vector2 = p - nrm * width * 0.5
		var l: Vector3 = Vector3(lp.x, Terrain.height(lp.x, lp.y) + lift, lp.y)
		var r: Vector3 = Vector3(rp.x, Terrain.height(rp.x, rp.y) + lift, rp.y)
		if i > 0:
			k.quad(prev_l, l, r, prev_r, col, kind, Vector3.UP)
			if edge.a > 0.0:
				var el0: Vector3 = prev_l.lerp(prev_r, 0.04)
				var el1: Vector3 = l.lerp(r, 0.04)
				k.quad(prev_l + Vector3.UP * 0.05, l + Vector3.UP * 0.05, el1 + Vector3.UP * 0.05, el0 + Vector3.UP * 0.05, edge, MeshKit.KIND_PLAIN, Vector3.UP)
				var er0: Vector3 = prev_r.lerp(prev_l, 0.04)
				var er1: Vector3 = r.lerp(l, 0.04)
				k.quad(er0 + Vector3.UP * 0.05, er1 + Vector3.UP * 0.05, r + Vector3.UP * 0.05, prev_r + Vector3.UP * 0.05, edge, MeshKit.KIND_PLAIN, Vector3.UP)
		prev_l = l
		prev_r = r


func _add_mesh(k: MeshKit, shadows: bool) -> MeshInstance3D:
	var mesh: ArrayMesh = k.commit()
	mesh.surface_set_material(0, building_mat)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _build_roads() -> void:
	var k: MeshKit = MeshKit.new()
	for r: Array in ROADS:
		var path: PackedVector2Array = catmull(r, 6.0) if r.size() > 2 else PackedVector2Array([r[0], r[1]])
		if r.size() == 2:
			path = _densify(path, 6.0)
		_ribbon(k, path, 11.0, 0.35, Color(0.90, 0.89, 0.87), KIND_GROUND_SNOW)
		_ribbon(k, path, 7.0, 0.45, Color(0.72, 0.68, 0.64), MeshKit.KIND_PLAIN)
		# Lampadaires.
		var acc: float = 0.0
		for i: int in range(1, path.size()):
			acc += path[i].distance_to(path[i - 1])
			if acc > 46.0:
				acc = 0.0
				var dir: Vector2 = (path[i] - path[i - 1]).normalized()
				var p: Vector2 = path[i] + Vector2(-dir.y, dir.x) * 5.6
				var y: float = Terrain.height(p.x, p.y)
				k.box(Vector3(p.x, y + 2.2, p.y), Vector3(0.09, 2.2, 0.09), Color(0.2, 0.22, 0.24))
				k.box(Vector3(p.x, y + 4.5, p.y), Vector3(0.22, 0.25, 0.22), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
				k.box(Vector3(p.x, y + 4.82, p.y), Vector3(0.3, 0.07, 0.3), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	_add_mesh(k, false)


func _densify(path: PackedVector2Array, step: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in path.size() - 1:
		var n: int = maxi(1, int(path[i].distance_to(path[i + 1]) / step))
		for s: int in n:
			out.append(path[i].lerp(path[i + 1], float(s) / float(n)))
	out.append(path[path.size() - 1])
	return out


func _build_pistes() -> void:
	var k: MeshKit = MeshKit.new()
	for p: Dictionary in _pistes:
		var path: PackedVector2Array = catmull(p["pts"] as Array, 9.0)
		_ribbon(k, path, float(p["w"]), 0.5, Color(0.93, 0.925, 0.915), KIND_GROUND_SNOW, p["col"] as Color)
	_add_mesh(k, false)


func _build_plaza() -> void:
	var k: MeshKit = MeshKit.new()
	var y: float = Terrain.height(PLAZA.x, PLAZA.y)
	# Place pavée enneigée.
	var n: int = 24
	for i: int in n:
		var a0: float = TAU * float(i) / float(n)
		var a1: float = TAU * float(i + 1) / float(n)
		var c: Vector3 = Vector3(PLAZA.x, y + 0.4, PLAZA.y)
		k.tri(c, c + Vector3(cos(a0), 0.0, sin(a0)) * 24.0, c + Vector3(cos(a1), 0.0, sin(a1)) * 24.0, Color(0.80, 0.77, 0.73), MeshKit.KIND_PLAIN, Vector3.UP)
	# Chapelle : nef crépie sur soubassement de pierre, toit épais enneigé, baies cintrées éclairées, clocher à bulbe.
	var base: Vector3 = Vector3(PLAZA.x - 6.0, y, PLAZA.y - 6.0)
	var wall_c: Color = Color(0.93, 0.90, 0.84)
	k.box(base + Vector3(0.0, 2.0, 0.0), Vector3(4.5, 5.0, 8.0), wall_c)
	k.box(base + Vector3(0.0, 0.1, 0.0), Vector3(4.62, 1.2, 8.12), BuildingMesh.STONE)
	k.tri(base + Vector3(-4.5, 7.0, 8.0), base + Vector3(4.5, 7.0, 8.0), base + Vector3(0.0, 10.5, 8.0), wall_c, MeshKit.KIND_PLAIN, Vector3.BACK)
	k.tri(base + Vector3(-4.5, 7.0, -8.0), base + Vector3(4.5, 7.0, -8.0), base + Vector3(0.0, 10.5, -8.0), wall_c, MeshKit.KIND_PLAIN, Vector3.FORWARD)
	var saved: Transform3D = k.xform
	k.xform = Transform3D(Basis.IDENTITY, base)
	Chalet.snow_roof(k, 5.3, 8.7, 10.5, 3.5 / 4.5, 0.25, 0.7, BuildingMesh.ROOF, 51, BuildingMesh.WOOD_DARK)
	for sx: float in [-1.0, 1.0]:
		for wz: float in [-4.5, 0.0, 4.5]:
			var wp: Vector3 = Vector3(sx * 4.55, 3.4, wz)
			k.box(wp, Vector3(0.05, 1.1, 0.55), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
			k.tri(wp + Vector3(sx * 0.0, 1.1, -0.55), wp + Vector3(0.0, 1.1, 0.55), wp + Vector3(0.0, 1.65, 0.0), BuildingMesh.GLASS, MeshKit.KIND_GLOW, Vector3(sx, 0, 0))
			k.box(wp + Vector3(sx * 0.03, -1.2, 0.0), Vector3(0.08, 0.08, 0.7), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	k.xform = saved
	var tower: Vector3 = base + Vector3(0.0, 0.0, 10.5)
	k.box(tower + Vector3(0.0, 7.0, 0.0), Vector3(2.4, 7.0, 2.4), wall_c)
	k.box(tower + Vector3(0.0, 0.6, 0.0), Vector3(2.52, 1.6, 2.52), BuildingMesh.STONE)
	k.box(tower + Vector3(0.0, 1.5, 2.45), Vector3(0.8, 1.5, 0.05), Color(0.36, 0.22, 0.14))
	k.box(tower + Vector3(0.0, 3.2, 2.47), Vector3(0.9, 0.12, 0.08), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	# Cadran éclairé et abat-sons.
	k.box(tower + Vector3(0.0, 10.4, 2.42), Vector3(0.95, 0.95, 0.04), Color(0.95, 0.85, 0.6), MeshKit.KIND_GLOW)
	k.box(tower + Vector3(0.0, 10.4, 2.46), Vector3(0.06, 0.6, 0.02), Color(0.15, 0.13, 0.12))
	for f: Vector3 in [Vector3(0, 0, 2.43), Vector3(0, 0, -2.43), Vector3(2.43, 0, 0), Vector3(-2.43, 0, 0)]:
		var sz: Vector3 = Vector3(0.6, 0.9, 0.04) if f.x == 0.0 else Vector3(0.04, 0.9, 0.6)
		k.box(tower + Vector3(0.0, 12.6, 0.0) + f, sz, Color(0.22, 0.19, 0.17))
	k.box(tower + Vector3(0.0, 14.1, 0.0), Vector3(2.75, 0.15, 2.75), BuildingMesh.STONE_DARK)
	k.box(tower + Vector3(0.0, 14.6, 0.0), Vector3(2.7, 0.4, 2.7), Color(0.30, 0.38, 0.32))
	k.box(tower + Vector3(0.0, 15.05, 0.0), Vector3(2.75, 0.1, 2.75), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	k.box(tower + Vector3(0.0, 16.0, 0.0), Vector3(1.4, 0.9, 1.4), Color(0.32, 0.42, 0.36))
	k.box(tower + Vector3(0.0, 16.6, 0.0), Vector3(1.75, 0.5, 1.75), Color(0.32, 0.42, 0.36))
	k.box(tower + Vector3(0.0, 17.15, 0.0), Vector3(1.8, 0.1, 1.8), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	k.box(tower + Vector3(0.0, 17.8, 0.0), Vector3(1.1, 0.6, 1.1), Color(0.32, 0.42, 0.36))
	k.box(tower + Vector3(0.0, 18.8, 0.0), Vector3(0.45, 0.5, 0.45), Color(0.32, 0.42, 0.36))
	k.box(tower + Vector3(0.0, 19.4, 0.0), Vector3(0.22, 0.22, 0.22), BuildingMesh.BRASS)
	k.box(tower + Vector3(0.0, 20.4, 0.0), Vector3(0.06, 0.9, 0.06), BuildingMesh.BRASS)
	k.box(tower + Vector3(0.0, 20.6, 0.0), Vector3(0.4, 0.05, 0.05), BuildingMesh.BRASS)
	k.box(base + Vector3(0.0, 1.6, 8.05), Vector3(1.0, 1.6, 0.05), Color(0.36, 0.22, 0.14))
	# Grand sapin de Noël décoré.
	var tree: Vector3 = Vector3(PLAZA.x + 9.0, y + 0.4, PLAZA.y + 6.0)
	_small_tree(k, tree, 3.0, true)
	for j: int in 14:
		var a: float = float(j) * 2.4
		var hh: float = 1.8 + float(j) * 0.42
		var rr: float = 3.2 * (1.0 - (hh - 1.5) / 8.5)
		k.box(tree + Vector3(cos(a) * rr, hh, sin(a) * rr), Vector3(0.16, 0.16, 0.16), Color(1.0, 0.5, 0.3) if j % 3 == 0 else BuildingMesh.GLASS, MeshKit.KIND_GLOW)
	_plaza_market(k, y)
	_add_mesh(k, true)


## Place du village façon marché de Noël : mâts à lanternes reliés par des guirlandes, chalets d'échoppes,
## bancs, tas de bois.
func _plaza_market(k: MeshKit, y: float) -> void:
	var c: Vector3 = Vector3(PLAZA.x, y + 0.4, PLAZA.y)
	var posts: Array[Vector3] = []
	for i: int in 12:
		var a: float = TAU * (float(i) + 0.5) / 12.0
		var p: Vector3 = c + Vector3(cos(a), 0.0, sin(a)) * 22.5
		if absf(p.x - PLAZA.x) < 6.0:
			continue   # passage de la route
		if p.x < PLAZA.x - 1.0 and p.z < PLAZA.y + 2.0 and p.z > PLAZA.y - 20.0:
			continue   # chapelle
		posts.append(p)
		k.box(p + Vector3(0.0, 2.2, 0.0), Vector3(0.1, 2.4, 0.1), Color(0.18, 0.20, 0.22))
		k.box(p + Vector3(0.0, 4.7, 0.0), Vector3(0.2, 0.26, 0.2), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
		k.box(p + Vector3(0.0, 5.02, 0.0), Vector3(0.28, 0.07, 0.28), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	var tree_top: Vector3 = Vector3(PLAZA.x + 9.0, y + 8.0, PLAZA.y + 6.0)
	for i2: int in posts.size():
		var a0: Vector3 = posts[i2] + Vector3(0.0, 4.3, 0.0)
		var nxt: Vector3 = posts[(i2 + 1) % posts.size()] + Vector3(0.0, 4.3, 0.0)
		if a0.distance_to(nxt) < 14.0:
			_festoon(k, a0, nxt, 0.9)
		if posts[i2].x > PLAZA.x and i2 % 2 == 0:
			_festoon(k, a0, tree_top, 0.6)
	# Échoppes du marché (petits chalets de bois au comptoir éclairé).
	for st: Vector3 in [Vector3(17.0, 0.0, -2.0), Vector3(15.5, 0.0, -13.0), Vector3(-15.0, 0.0, 12.0), Vector3(8.0, 0.0, 17.0)]:
		var p2: Vector3 = c + st
		var rot: float = atan2(-st.x, -st.z)
		var saved: Transform3D = k.xform
		k.xform = Transform3D(Basis(Vector3.UP, rot), p2)
		k.box(Vector3(0.0, 1.2, 0.0), Vector3(1.6, 1.2, 1.1), Color(0.50, 0.33, 0.20))
		k.box(Vector3(0.0, 1.15, 1.12), Vector3(1.3, 0.45, 0.04), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
		k.box(Vector3(0.0, 0.72, 1.3), Vector3(1.4, 0.06, 0.25), BuildingMesh.WOOD_DARK)
		k.quad(Vector3(-1.9, 2.4, -1.4), Vector3(1.9, 2.4, -1.4), Vector3(1.9, 3.2, 0.0), Vector3(-1.9, 3.2, 0.0), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(0, 1, -1))
		k.quad(Vector3(-1.9, 2.4, 1.5), Vector3(1.9, 2.4, 1.5), Vector3(1.9, 3.2, 0.0), Vector3(-1.9, 3.2, 0.0), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(0, 1, 1))
		k.tri(Vector3(-1.6, 2.4, -1.1), Vector3(-1.6, 2.4, 1.1), Vector3(-1.6, 3.1, 0.0), Color(0.50, 0.33, 0.20), MeshKit.KIND_PLAIN, Vector3.LEFT)
		k.tri(Vector3(1.6, 2.4, -1.1), Vector3(1.6, 2.4, 1.1), Vector3(1.6, 3.1, 0.0), Color(0.50, 0.33, 0.20), MeshKit.KIND_PLAIN, Vector3.RIGHT)
		BuildingMesh._garland(k, Vector3(-1.8, 2.3, 1.55), Vector3(1.8, 2.3, 1.55), 0.2, Vector3.BACK)
		k.xform = saved
	# Bancs autour du sapin.
	var tree: Vector3 = Vector3(PLAZA.x + 9.0, y + 0.4, PLAZA.y + 6.0)
	for bi: int in 3:
		var a2: float = PI * 0.25 + TAU * float(bi) / 3.0
		var bp: Vector3 = tree + Vector3(cos(a2), 0.0, sin(a2)) * 5.2
		var saved2: Transform3D = k.xform
		k.xform = Transform3D(Basis(Vector3.UP, -a2 + PI * 0.5), bp)
		k.box(Vector3(0.0, 0.45, 0.0), Vector3(0.9, 0.05, 0.22), BuildingMesh.WOOD)
		k.box(Vector3(0.0, 0.8, -0.22), Vector3(0.9, 0.18, 0.03), BuildingMesh.WOOD)
		k.box(Vector3(0.0, 0.52, 0.0), Vector3(0.85, 0.03, 0.2), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
		for lx: float in [-0.75, 0.75]:
			k.box(Vector3(lx, 0.22, 0.0), Vector3(0.05, 0.22, 0.2), Color(0.18, 0.20, 0.22))
		k.xform = saved2


## Guirlande d'ampoules entre deux points (feston), ampoules en petits cubes visibles de partout.
static func _festoon(k: MeshKit, a: Vector3, b: Vector3, sag: float) -> void:
	var n: int = maxi(3, int(a.distance_to(b) / 0.9))
	for i: int in n + 1:
		var t: float = float(i) / float(n)
		var p: Vector3 = a.lerp(b, t) - Vector3(0.0, sin(t * PI) * sag, 0.0)
		k.box(p, Vector3(0.08, 0.08, 0.08), BuildingMesh.GLASS, MeshKit.KIND_GLOW)


# =============================================================================================
# Chalets d'ambiance (non achetables) qui remplissent le village
# =============================================================================================

func _build_decor_chalets() -> void:
	var rng: SimRng = SimRng.new(9090)
	var k: MeshKit = MeshKit.new()
	var road_paths: Array[PackedVector2Array] = []
	for r: Array in ROADS:
		road_paths.append(_densify(catmull(r, 12.0) if r.size() > 2 else PackedVector2Array([r[0], r[1]]), 8.0))
	var tries: int = 0
	while _decor.size() < 62 and tries < 5000:
		tries += 1
		var p: Vector2 = Vector2(rng.range_float(-340.0, 330.0), rng.range_float(-200.0, 300.0))
		if p.x > 100.0 and p.y > 110.0 and p.x < 300.0:
			continue  # clairières constructibles des Bois
		if _near_roads(p, road_paths, 13.0) or p.distance_to(PLAZA) < 36.0:
			continue
		var bad: bool = false
		for b: Building in game.buildings:
			var r2: float = maxf(b.w, b.d) * 0.6 + 16.0
			if b.kind in ["chalet", "chalet_luxe", "ferme"]:
				r2 = 26.0
			if Vector2(b.x, b.z).distance_to(p) < r2:
				bad = true
				break
		for q: Vector2 in _decor:
			if q.distance_to(p) < 26.0:
				bad = true
				break
		if bad:
			continue
		# Proche d'une route : les chalets se serrent le long des rues.
		if not _near_roads(p, road_paths, 48.0):
			continue
		_decor.append(p)
		var c: Chalet = Chalet.random(rng, rng.range_int(0, 1))
		c.foundation = 3.0
		var y: float = Terrain.height(p.x, p.y)
		for o: Vector2 in [Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
			y = minf(y, Terrain.height(p.x + o.x, p.y + o.y))
		var face: float = _face_road(p, road_paths)
		var at: Transform3D = Transform3D(Basis(Vector3.UP, face), Vector3(p.x, y + 0.3, p.y))
		c.emit(k, at)
		_yard(k, c, at, _decor.size())
	_add_mesh(k, true)


## Abords d'un chalet : clôture de bois devant (avec portillon ouvert), petit sapin décoré, banc.
func _yard(k: MeshKit, c: Chalet, at: Transform3D, key: int) -> void:
	var h: float = float(SimRng.hash2(key, 17, 4040)) / 4294967295.0
	var saved: Transform3D = k.xform
	k.xform = at
	var hx: float = c.width * 0.5 + 2.5
	var zf: float = c.depth * 0.5 + 4.6
	var post: Color = Color(0.40, 0.27, 0.18)
	var rail: Color = Color(0.52, 0.36, 0.23)
	if h < 0.6:
		# Clôture : piquets tous les 2 m, deux lisses, coiffes de neige ; ouverture devant la porte.
		var x: float = -hx
		while x <= hx + 0.01:
			if absf(x) > 1.4:
				k.box(Vector3(x, 0.1, zf), Vector3(0.09, 1.0, 0.09), post)
				k.box(Vector3(x, 1.14, zf), Vector3(0.12, 0.05, 0.12), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
			x += 2.0
		for sx: float in [-1.0, 1.0]:
			var mid: float = sx * (hx + 1.4) * 0.5
			var half: float = (hx - 1.4) * 0.5
			for ry: float in [0.45, 0.88]:
				k.box(Vector3(mid, ry, zf), Vector3(half, 0.05, 0.035), rail)
			k.box(Vector3(mid, 0.96, zf), Vector3(half, 0.03, 0.07), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	if h > 0.35:
		# Petit sapin décoré d'ampoules, sur le côté.
		var tp: Vector3 = Vector3((hx - 0.8) * (1.0 if h > 0.67 else -1.0), 0.0, zf - 2.2)
		_small_tree(k, tp, 1.0 + h * 0.6, true)
	k.xform = saved


## Petit sapin conique (2 étages), décoré ou non d'ampoules.
static func _small_tree(k: MeshKit, at: Vector3, sc: float, lights: bool) -> void:
	var green: Color = Color(0.11, 0.27, 0.19)
	k.box(at + Vector3(0.0, 0.3 * sc, 0.0), Vector3(0.12, 0.3 * sc, 0.12) , Color(0.32, 0.22, 0.15))
	for t: int in 2:
		var y0: float = at.y + (0.5 + float(t) * 1.1) * sc
		var r: float = (1.1 - float(t) * 0.35) * sc
		var top: Vector3 = Vector3(at.x, y0 + 1.6 * sc, at.z)
		for s: int in 6:
			var a0: float = TAU * float(s) / 6.0
			var a1: float = TAU * float(s + 1) / 6.0
			var p0: Vector3 = Vector3(at.x + cos(a0) * r, y0, at.z + sin(a0) * r)
			var p1: Vector3 = Vector3(at.x + cos(a1) * r, y0, at.z + sin(a1) * r)
			var m0: Vector3 = p0.lerp(top, 0.5)
			var m1: Vector3 = p1.lerp(top, 0.5)
			var out: Vector3 = Vector3(cos((a0 + a1) * 0.5), 0.4, sin((a0 + a1) * 0.5))
			var gc: Color = green * (0.9 + 0.2 * float(s % 2))
			gc.a = 1.0
			k.quad(p0, p1, m1, m0, gc, MeshKit.KIND_PLAIN, out)
			k.tri(m0, m1, top, BuildingMesh.SNOW, MeshKit.KIND_SNOW, out + Vector3.UP)
			if lights:
				var b: Vector3 = p0.lerp(m0, 0.35 + 0.3 * float(s % 2)) + out.normalized() * 0.08
				k.box(b, Vector3(0.07, 0.07, 0.07), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
	if lights:
		k.box(Vector3(at.x, at.y + 3.3 * sc, at.z), Vector3(0.14, 0.14, 0.14), BuildingMesh.BRASS, MeshKit.KIND_GLOW)


func _face_road(p: Vector2, paths: Array[PackedVector2Array]) -> float:
	var best: Vector2 = p + Vector2(0, 1)
	var bd: float = INF
	for path: PackedVector2Array in paths:
		for j: int in path.size() - 1:
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, path[j], path[j + 1])
			var dd: float = q.distance_to(p)
			if dd < bd:
				bd = dd
				best = q
	var dir: Vector2 = best - p
	return atan2(dir.x, dir.y)


# =============================================================================================
# Forêt
# =============================================================================================

func _build_forest() -> void:
	var rng: SimRng = SimRng.new(4242)
	var xf: Array[Transform3D] = []
	var piste_paths: Array[PackedVector2Array] = []
	var piste_w: Array[float] = []
	for p: Dictionary in _pistes:
		piste_paths.append(catmull(p["pts"] as Array, 20.0))
		piste_w.append(float(p["w"]))
	var road_paths: Array[PackedVector2Array] = []
	for r: Array in ROADS:
		road_paths.append(_densify(catmull(r, 12.0) if r.size() > 2 else PackedVector2Array([r[0], r[1]]), 12.0))
	var spacing: float = 15.0
	var z: float = -1250.0
	while z < 1000.0:
		var x: float = -1250.0
		while x < 1250.0:
			var px: float = x + rng.range_float(-6.0, 6.0)
			var pz: float = z + rng.range_float(-6.0, 6.0)
			x += spacing
			var dens: float = 0.5 + Terrain.noise(px, pz, 140.0, 21) * 0.6 + Terrain.noise(px, pz, 45.0, 22) * 0.25
			var in_village: bool = px > -350.0 and px < 345.0 and pz > -222.0 and pz < 290.0
			if in_village:
				var bois: bool = px > 90.0 and pz > 105.0
				var lisiere: bool = px < -300.0 or px > 320.0 or pz > 270.0
				var core: bool = absf(px) < 175.0 and pz < 70.0
				if core:
					dens -= 0.42
				if not bois and not lisiere:
					dens -= 0.28
			if dens < 0.42:
				continue
			var h: float = Terrain.height(px, pz)
			if h > 470.0 + Terrain.noise(px, pz, 80.0, 23) * 60.0:
				continue
			var n: Vector3 = Terrain.normal(px, pz)
			if n.y < 0.64:
				continue
			var p2: Vector2 = Vector2(px, pz)
			if _near_paths(p2, piste_paths, piste_w, 7.0):
				continue
			if _near_roads(p2, road_paths, 9.0):
				continue
			if _near_buildings(p2):
				continue
			var in_grid: bool = false
			if game.city != null:
				if Geometry2D.get_closest_point_to_segment(p2, City.LIFT_BOTTOM, City.LIFT_TOP).distance_to(p2) < 14.0:
					continue
				in_grid = City.parcel_at(p2.x, p2.y) >= 0
			elif p2.distance_to(PLAZA) < 34.0 or _near_gondola(p2):
				continue
			var s: float = rng.range_float(1.5, 2.4) * (1.1 if h > 200.0 else 1.0)
			var basis: Basis = Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3(s, s * rng.range_float(0.95, 1.2), s))
			if in_grid:
				_grid_trees.append(Transform3D(basis, Vector3(px, h - 0.3, pz)))
			else:
				xf.append(Transform3D(basis, Vector3(px, h - 0.3, pz)))
		z += spacing
	# Forêt découpée en carrés de 320 m : culling par carré, sapin détaillé de près, simplifié au loin.
	var near_mesh: ArrayMesh = Props.fir(true)
	var far_mesh: ArrayMesh = Props.fir(false)
	near_mesh.surface_set_material(0, building_mat)
	far_mesh.surface_set_material(0, building_mat)
	var chunks: Dictionary = {}
	for x: Transform3D in xf:
		var key: Vector2i = Vector2i(floori(x.origin.x / 320.0), floori(x.origin.z / 320.0))
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append(x)
	for key2: Vector2i in chunks:
		var arr: Array = chunks[key2]
		for far: bool in [false, true]:
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = far_mesh if far else near_mesh
			mm.instance_count = arr.size()
			for i: int in arr.size():
				mm.set_instance_transform(i, arr[i] as Transform3D)
			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if far:
				mmi.visibility_range_begin = TREE_LOD_DIST
				mmi.visibility_range_begin_margin = 40.0
			else:
				mmi.visibility_range_end = TREE_LOD_DIST
				mmi.visibility_range_end_margin = 40.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			add_child(mmi)


func _near_paths(p: Vector2, paths: Array[PackedVector2Array], widths: Array[float], margin: float) -> bool:
	for i: int in paths.size():
		var path: PackedVector2Array = paths[i]
		var lim: float = widths[i] * 0.5 + margin
		for j: int in path.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, path[j], path[j + 1]).distance_to(p) < lim:
				return true
	return false


func _near_roads(p: Vector2, paths: Array[PackedVector2Array], lim: float) -> bool:
	for path: PackedVector2Array in paths:
		for j: int in path.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, path[j], path[j + 1]).distance_to(p) < lim:
				return true
	return false


func _near_buildings(p: Vector2) -> bool:
	for dc: Vector2 in _decor:
		if dc.distance_to(p) < 16.0:
			return true
	for b: Building in game.buildings:
		var r: float = maxf(b.w, b.d) * 0.5 + 12.0
		if b.kind in ["chalet", "chalet_luxe", "ferme"]:
			r = 22.0
		if Vector2(b.x, b.z).distance_to(p) < r:
			return true
	return false


func _near_gondola(p: Vector2) -> bool:
	return Geometry2D.get_closest_point_to_segment(p, GONDOLA_BOTTOM, GONDOLA_TOP).distance_to(p) < 14.0


# =============================================================================================
# Télécabine
# =============================================================================================

func _build_gondola() -> void:
	var k: MeshKit = MeshKit.new()
	var a: Vector3 = Vector3(GONDOLA_BOTTOM.x, Terrain.height(GONDOLA_BOTTOM.x, GONDOLA_BOTTOM.y), GONDOLA_BOTTOM.y)
	var b: Vector3 = Vector3(GONDOLA_TOP.x, Terrain.height(GONDOLA_TOP.x, GONDOLA_TOP.y), GONDOLA_TOP.y)
	_lift_station(k, a, 0.0)
	_lift_station(k, b, PI)
	var dir: Vector2 = (GONDOLA_TOP - GONDOLA_BOTTOM).normalized()
	var side: Vector2 = Vector2(-dir.y, dir.x) * 3.2
	var length: float = GONDOLA_BOTTOM.distance_to(GONDOLA_TOP)
	var n: int = int(length / 105.0)
	var tops_up: PackedVector3Array = PackedVector3Array()
	var tops_down: PackedVector3Array = PackedVector3Array()
	tops_up.append(a + Vector3(side.x, 9.0, side.y))
	tops_down.append(a + Vector3(-side.x, 9.0, -side.y))
	for i: int in range(1, n):
		var p: Vector2 = GONDOLA_BOTTOM.lerp(GONDOLA_TOP, float(i) / float(n))
		var y: float = Terrain.height(p.x, p.y)
		var hgt: float = 16.0
		k.box(Vector3(p.x, y + hgt * 0.5, p.y), Vector3(0.45, hgt * 0.5, 0.45), Color(0.55, 0.57, 0.6))
		k.box(Vector3(p.x, y + hgt, p.y), Vector3(absf(side.x) + 0.6, 0.25, absf(side.y) + 0.6), Color(0.45, 0.47, 0.5))
		tops_up.append(Vector3(p.x + side.x, y + hgt - 0.3, p.y + side.y))
		tops_down.append(Vector3(p.x - side.x, y + hgt - 0.3, p.y - side.y))
	tops_up.append(b + Vector3(side.x, 9.0, side.y))
	tops_down.append(b + Vector3(-side.x, 9.0, -side.y))
	for path: PackedVector3Array in [tops_up, tops_down]:
		for i2: int in path.size() - 1:
			var m: Vector3 = (path[i2] + path[i2 + 1]) * 0.5
			var seg: Vector3 = path[i2 + 1] - path[i2]
			var mi: Basis = Basis.looking_at(seg.normalized(), Vector3.UP)
			var saved: Transform3D = k.xform
			k.xform = Transform3D(mi, m)
			k.box(Vector3.ZERO, Vector3(0.06, 0.06, seg.length() * 0.5), Color(0.18, 0.18, 0.2))
			k.xform = saved
	_add_mesh(k, true)
	# Trajet des cabines : montée puis descente.
	_cable = PackedVector3Array()
	for p3: Vector3 in tops_up:
		_cable.append(p3)
	for i3: int in range(tops_down.size() - 1, -1, -1):
		_cable.append(tops_down[i3])
	_cable_len = 0.0
	for i4: int in _cable.size() - 1:
		_cable_len += _cable[i4].distance_to(_cable[i4 + 1])
	var ck: MeshKit = MeshKit.new()
	ck.box(Vector3(0.0, -2.6, 0.0), Vector3(1.1, 1.0, 1.4), Color(0.70, 0.13, 0.15))
	ck.box(Vector3(0.0, -2.35, 0.0), Vector3(1.12, 0.38, 1.0), Color(0.85, 0.88, 0.9), MeshKit.KIND_PLAIN)
	ck.box(Vector3(0.0, -1.5, 0.0), Vector3(1.0, 0.1, 1.3), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	ck.box(Vector3(0.0, -0.8, 0.0), Vector3(0.06, 0.8, 0.06), Color(0.2, 0.2, 0.22))
	var cm: ArrayMesh = ck.commit()
	cm.surface_set_material(0, building_mat)
	for c: int in 18:
		var mi2: MeshInstance3D = MeshInstance3D.new()
		mi2.mesh = cm
		add_child(mi2)
		_cabins.append(mi2)


func _lift_station(k: MeshKit, at: Vector3, rot: float) -> void:
	var saved: Transform3D = k.xform
	k.xform = Transform3D(Basis(Vector3.UP, rot), at)
	k.box(Vector3(0.0, 3.0, 0.0), Vector3(7.0, 4.5, 9.0), Color(0.88, 0.84, 0.76))
	k.box(Vector3(0.0, 0.0, 0.0), Vector3(7.4, 1.5, 9.4), BuildingMesh.STONE)
	k.quad(Vector3(-8.0, 7.5, -10.0), Vector3(8.0, 7.5, -10.0), Vector3(8.0, 10.0, 0.0), Vector3(-8.0, 10.0, 0.0), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(0, 1, -1))
	k.quad(Vector3(-8.0, 7.5, 10.0), Vector3(8.0, 7.5, 10.0), Vector3(8.0, 10.0, 0.0), Vector3(-8.0, 10.0, 0.0), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(0, 1, 1))
	k.box(Vector3(0.0, 3.6, 9.05), Vector3(5.0, 1.6, 0.05), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
	k.box(Vector3(0.0, 6.4, 9.1), Vector3(3.2, 0.5, 0.05), BuildingMesh.RED)
	k.xform = saved


# =============================================================================================
# Skieurs (petites silhouettes qui descendent les pistes)
# =============================================================================================

func _build_skiers() -> void:
	for p: Dictionary in _pistes:
		var path2: PackedVector2Array = catmull(p["pts"] as Array, 6.0)
		var path3: PackedVector3Array = PackedVector3Array()
		for q: Vector2 in path2:
			path3.append(Vector3(q.x, Terrain.height(q.x, q.y) + 1.2, q.y))
		_skier_paths.append(path3)
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0.0, 0.0, 0.0), Vector3(0.45, 0.85, 0.35), Color.WHITE, MeshKit.KIND_TINT)
	k.box(Vector3(0.0, 1.05, 0.0), Vector3(0.26, 0.26, 0.26), Color(0.95, 0.80, 0.66))
	var mesh: ArrayMesh = k.commit()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mesh.surface_set_material(0, mat)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var count: int = 90 if game.city == null else 24
	mm.instance_count = count
	var palette: Array[Color] = [Color(0.66, 0.14, 0.17), Color(0.15, 0.25, 0.42), Color(0.85, 0.62, 0.2), Color(0.2, 0.45, 0.35),
		Color(0.9, 0.9, 0.88), Color(0.35, 0.3, 0.5), Color(0.2, 0.55, 0.75), Color(0.12, 0.12, 0.14)]
	_skier_state.resize(count * 3)
	var rng: SimRng = SimRng.new(77)
	for i: int in count:
		_skier_state[i * 3] = float(rng.range_int(0, _skier_paths.size() - 1))
		_skier_state[i * 3 + 1] = rng.next_float()
		_skier_state[i * 3 + 2] = rng.range_float(-0.4, 0.4)
		mm.set_instance_color(i, palette[i % palette.size()])
	_skiers = MultiMeshInstance3D.new()
	_skiers.multimesh = mm
	_skiers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_skiers)


## Voitures : petites berlines qui circulent sur les routes du village, dans les deux sens.
func _build_cars() -> void:
	_set_car_paths()
	if game.city == null:
		Props.add_lamps(self, _car_paths, building_mat, Rect2(-350.0, -222.0, 695.0, 512.0))
	var mesh: ArrayMesh = Props.car()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	mesh.surface_set_material(0, mat)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var count: int = 18
	mm.instance_count = count
	var palette: Array[Color] = [Color(0.62, 0.12, 0.14), Color(0.12, 0.18, 0.3), Color(0.85, 0.85, 0.83), Color(0.1, 0.1, 0.11),
		Color(0.45, 0.47, 0.5), Color(0.2, 0.36, 0.3)]
	var rng: SimRng = SimRng.new(515)
	_car_state.resize(count * 3)
	for i: int in count:
		var ri: int = i % maxi(1, _car_paths.size())
		_car_state[i * 3] = float(ri)
		_car_state[i * 3 + 1] = rng.next_float()
		_car_state[i * 3 + 2] = 1.0 if rng.next_float() < 0.5 else -1.0
		mm.set_instance_color(i, palette[rng.range_int(0, palette.size() - 1)])
	_cars = MultiMeshInstance3D.new()
	_cars.multimesh = mm
	_cars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cars)


## Trajets des voitures : routes de Val Sorbier, ou rues de la ville (aller puis retour sur chaque rue droite).
func _set_car_paths() -> void:
	_car_paths.clear()
	_car_lengths.clear()
	for src: PackedVector2Array in _road_paths:
		var path2: PackedVector2Array = src
		if game.city != null:
			if src.size() < 9:
				continue
			path2 = src.duplicate()
			var back: PackedVector2Array = src.duplicate()
			back.reverse()
			path2.append_array(back)
		var path3: PackedVector3Array = PackedVector3Array()
		var length: float = 0.0
		for j: int in path2.size():
			var q: Vector2 = path2[j]
			path3.append(Vector3(q.x, Terrain.height(q.x, q.y), q.y))
			if j > 0:
				length += q.distance_to(path2[j - 1])
		_car_paths.append(path3)
		_car_lengths.append(length)


func _step_cars(delta: float) -> void:
	var mm: MultiMesh = _cars.multimesh
	if _car_paths.is_empty():
		_cars.visible = false
		return
	_cars.visible = true
	for i: int in mm.instance_count:
		var ri: int = int(_car_state[i * 3]) % _car_paths.size()
		var dirn: float = _car_state[i * 3 + 2]
		var t: float = _car_state[i * 3 + 1] + dirn * delta * 9.0 / maxf(1.0, _car_lengths[ri])
		if t > 1.0:
			t -= 1.0
		elif t < 0.0:
			t += 1.0
		_car_state[i * 3 + 1] = t
		var path: PackedVector3Array = _car_paths[ri]
		var p: Vector3 = _sample_path(path, t)
		var ahead: Vector3 = _sample_path(path, clampf(t + 0.002 * dirn, 0.0, 0.9999))
		var dir: Vector3 = ahead - p
		dir.y = 0.0
		if dir.length() < 0.001:
			continue
		dir = dir.normalized()
		# On roule à droite.
		var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
		var pos: Vector3 = p - side * 1.7
		pos.y = Terrain.height(pos.x, pos.z) + 0.45
		mm.set_instance_transform(i, Transform3D(Basis.looking_at(dir, Vector3.UP).scaled(Vector3(1.5, 1.5, 1.5)), pos))


func _sample_path(path: PackedVector3Array, t: float) -> Vector3:
	var f: float = clampf(t, 0.0, 0.9999) * float(path.size() - 1)
	var i: int = int(f)
	return path[i].lerp(path[mini(i + 1, path.size() - 1)], f - float(i))


func _process(delta: float) -> void:
	_fit_shadows()
	# Cabines.
	_gondola_t = fmod(_gondola_t + delta * 5.0, maxf(_cable_len, 1.0))
	if _cable_len > 0.0:
		for c: int in _cabins.size():
			var d: float = fmod(_gondola_t + _cable_len * float(c) / float(_cabins.size()), _cable_len)
			var p: Vector3 = _cable_at(d)
			_cabins[c].position = p
	# Skieurs : godilles le long des pistes.
	if _skiers != null and _skiers.visible:
		var mm: MultiMesh = _skiers.multimesh
		for i: int in mm.instance_count:
			var pi: int = int(_skier_state[i * 3])
			var path: PackedVector3Array = _skier_paths[pi]
			var t: float = _skier_state[i * 3 + 1] + delta * 0.012 * (0.7 + 0.6 * absf(_skier_state[i * 3 + 2]))
			if t > 1.0:
				t = 0.0
			_skier_state[i * 3 + 1] = t
			var p2: Vector3 = _sample_path(path, t)
			var ahead: Vector3 = _sample_path(path, t + 0.004)
			var dir: Vector3 = (ahead - p2)
			dir.y = 0.0
			dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
			var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
			var lat: float = _skier_state[i * 3 + 2] * 22.0 * float(_pistes[pi]["w"]) / 30.0 + sin(t * 180.0 + float(i)) * 3.0
			var pos: Vector3 = p2 + side * lat
			pos.y = Terrain.height(pos.x, pos.z) + 1.1
			mm.set_instance_transform(i, Transform3D(Basis.looking_at(dir, Vector3.UP).scaled(Vector3(1.4, 1.4, 1.4)), pos))
	if _cars != null:
		_step_cars(delta)
	if _buses != null and _buses.visible:
		_step_buses(delta)
	if _ghost != null and _ghost.visible:
		var a: float = 0.68 + 0.14 * sin(Time.get_ticks_msec() * 0.006)
		var gm: StandardMaterial3D = _ghost.material_override as StandardMaterial3D
		gm.albedo_color.a = a
	# Anneau de sélection.
	if _ring.visible:
		_ring_t += delta
		var s: float = 1.0 + 0.04 * sin(_ring_t * 4.0)
		_ring.scale = Vector3(s, 1.0, s) * _ring.get_meta("r", 10.0)


func _cable_at(d: float) -> Vector3:
	var acc: float = 0.0
	for i: int in _cable.size() - 1:
		var l: float = _cable[i].distance_to(_cable[i + 1])
		if acc + l >= d:
			var p: Vector3 = _cable[i].lerp(_cable[i + 1], (d - acc) / maxf(l, 0.001))
			# Légère flèche du câble entre deux pylônes.
			var t: float = (d - acc) / maxf(l, 0.001)
			p.y -= sin(t * PI) * l * 0.025
			return p
		acc += l
	return _cable[_cable.size() - 1]


# =============================================================================================
# Bâtiments du jeu
# =============================================================================================

func _signature(b: Building) -> String:
	var s: String = "%s|%d|%s|%d" % [b.kind, b.floors, b.phase, int(b.progress() * 6.0)]
	for id: int in b.lots:
		var l: Lot = game.lots[id]
		s += "|%d,%d,%d" % [l.standing, int(l.condition / 20.0), 1 if l.in_works() else 0]
	return s


## Met à jour les maillages des bâtiments dont l'état visible a changé.
func refresh() -> void:
	if game.city != null:
		_refresh_city()
	for b: Building in game.buildings:
		var sig: String = _signature(b)
		if _sig.get(b.id, "") == sig:
			continue
		_sig[b.id] = sig
		var st: float = 0.0
		var cond: float = 0.0
		var works: bool = false
		for id: int in b.lots:
			var l: Lot = game.lots[id]
			st += float(l.standing)
			cond += l.condition
			works = works or l.in_works()
		var n: float = maxf(1.0, float(b.lots.size()))
		var mesh: ArrayMesh = BuildingMesh.build(b, st / n if not b.lots.is_empty() else 3.0, cond / n if not b.lots.is_empty() else 80.0, works)
		mesh.surface_set_material(0, building_mat)
		if game.city != null and b.kind != "site":
			# Ville du Hameau : les bâtiments terminés sont fusionnés par quartier (peu d'appels de dessin).
			_bmesh[b.id] = mesh
			var old: MeshInstance3D = _nodes.get(b.id, null) as MeshInstance3D
			if old != null:
				old.queue_free()
				_nodes.erase(b.id)
			_dirty_chunks[_chunk_key(b)] = true
			continue
		var mi: MeshInstance3D = _nodes.get(b.id, null) as MeshInstance3D
		if mi == null:
			mi = MeshInstance3D.new()
			add_child(mi)
			_nodes[b.id] = mi
		mi.mesh = mesh
		mi.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(b.rot)), Vector3(b.x, _pad_height(b), b.z))
	if not _dirty_chunks.is_empty():
		_rebuild_chunks()
	_place_ring()


func _chunk_key(b: Building) -> Vector2i:
	return Vector2i(floori(b.x / CHUNK), floori(b.z / CHUNK))


func _rebuild_chunks() -> void:
	var members: Dictionary = {}
	for b: Building in game.buildings:
		if _bmesh.has(b.id):
			var key: Vector2i = _chunk_key(b)
			if _dirty_chunks.has(key):
				if not members.has(key):
					members[key] = []
				(members[key] as Array).append(b)
	for key2: Vector2i in _dirty_chunks:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for b2: Building in (members.get(key2, []) as Array):
			var xf: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(b2.rot)), Vector3(b2.x, _pad_height(b2), b2.z))
			st.append_from(_bmesh[b2.id] as ArrayMesh, 0, xf)
		var mi: MeshInstance3D = _chunks.get(key2, null) as MeshInstance3D
		if mi == null:
			mi = MeshInstance3D.new()
			add_child(mi)
			_chunks[key2] = mi
		var mesh: ArrayMesh = st.commit()
		if mesh.get_surface_count() > 0:
			mesh.surface_set_material(0, building_mat)
		mi.mesh = mesh
	_dirty_chunks.clear()


func _pad_height(b: Building) -> float:
	var r: float = maxf(b.w, b.d) * 0.4
	if b.kind in ["chalet", "chalet_luxe", "ferme"]:
		r = 6.0
	var lo: float = Terrain.height(b.x, b.z)
	for o: Vector2 in [Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
		lo = minf(lo, Terrain.height(b.x + o.x, b.z + o.y))
	return lo + 0.3


## Point haut d'un bâtiment (pour poser les étiquettes à l'écran).
func top_of(b: Building) -> Vector3:
	var h: float = 12.0
	match b.kind:
		"plot":
			h = 4.0
		"site":
			h = 30.0
		"chalet", "ferme":
			h = 13.0
		"chalet_luxe":
			h = 16.0
		_:
			h = 3.8 + 3.0 * float(b.floors) + 6.0
	return Vector3(b.x, _pad_height(b) + h, b.z)


func select(id: int) -> void:
	selected = id
	_place_ring()


func _place_ring() -> void:
	if selected < 0 or selected >= game.buildings.size():
		_ring.visible = false
		return
	var b: Building = game.buildings[selected]
	var r: float = maxf(b.w, b.d) * 0.62 + 4.0
	if b.kind in ["chalet", "chalet_luxe", "ferme"]:
		r = 15.0
	_ring.set_meta("r", r)
	_ring.position = Vector3(b.x, Terrain.height(b.x, b.z) + 0.9, b.z)
	_ring.visible = true


func _ring_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 48
	for i: int in n:
		var a0: float = TAU * float(i) / float(n)
		var a1: float = TAU * float(i + 1) / float(n)
		var i0: Vector3 = Vector3(cos(a0), 0.0, sin(a0)) * 0.9
		var o0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var i1: Vector3 = Vector3(cos(a1), 0.0, sin(a1)) * 0.9
		var o1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
		for v: Vector3 in [i0, o1, o0, i0, i1, o1]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()


# =============================================================================================
# Mode « Hameau » : routes de la ville, chapelle, places, téléski, calque des parcelles, fantôme
# =============================================================================================

## Rues droites de la ville (suites de tronçons alignés), en points tous les 6 m.
func _city_runs() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var c: City = game.city
	for dir: int in 2:
		var outer: int = (City.NZ + 1) if dir == 0 else (City.NX + 1)
		var inner: int = City.NX if dir == 0 else City.NZ
		for a: int in outer:
			var start: int = -1
			for b: int in inner + 1:
				var on: bool = false
				if b < inner:
					on = c.roads.has(City.edge_key(b, a, 0) if dir == 0 else City.edge_key(a, b, 1))
				if on and start < 0:
					start = b
				elif not on and start >= 0:
					var p0: Vector2 = City.node_pos(start, a) if dir == 0 else City.node_pos(a, start)
					var p1: Vector2 = City.node_pos(b, a) if dir == 0 else City.node_pos(a, b)
					out.append(_densify(PackedVector2Array([p0, p1]), 6.0))
					start = -1
	return out


## Un sapin de la vallée reste debout tant que sa parcelle est communale, vide, non zonée (ou en zone nature)
## et qu'il n'est pas au bord d'une route.
func _tree_allowed(p: Vector2) -> bool:
	var c: City = game.city
	var q: int = City.parcel_at(p.x, p.y)
	if q < 0:
		return true
	if not c.is_empty(q) or (c.owner[q] != City.COMMUNE and c.zone[q] != City.Z_NATURE):
		return false
	if c.zone[q] != City.Z_NONE and c.zone[q] != City.Z_NATURE:
		return false
	var ctr: Vector2 = City.center(q)
	var e: Array[int] = City.parcel_edges(q)
	var h: float = City.CELL * 0.5 - 8.0
	if c.roads.has(e[0]) and p.y < ctr.y - h:
		return false
	if c.roads.has(e[1]) and p.y > ctr.y + h:
		return false
	if c.roads.has(e[2]) and p.x < ctr.x - h:
		return false
	if c.roads.has(e[3]) and p.x > ctr.x + h:
		return false
	# Coins : routes des parcelles voisines.
	var n: Vector2i = City.node_at(p.x, p.y)
	var np: Vector2 = City.node_pos(n.x, n.y)
	if np.distance_to(p) < 8.0:
		for d: int in 2:
			for o: int in [-1, 0]:
				var k: int = City.edge_key(n.x + (o if d == 0 else 0), n.y + (o if d == 1 else 0), d)
				if k >= 0 and c.roads.has(k):
					return false
	return true


func _rebuild_grid_trees() -> void:
	var keep: Array[Transform3D] = []
	for t: Transform3D in _grid_trees:
		if _tree_allowed(Vector2(t.origin.x, t.origin.z)):
			keep.append(t)
	if _grid_forest == null:
		_grid_forest = MultiMeshInstance3D.new()
		_grid_forest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_grid_forest)
		var mesh: ArrayMesh = Props.fir(true)
		mesh.surface_set_material(0, building_mat)
		var mm0: MultiMesh = MultiMesh.new()
		mm0.transform_format = MultiMesh.TRANSFORM_3D
		mm0.mesh = mesh
		_grid_forest.multimesh = mm0
	var mm: MultiMesh = _grid_forest.multimesh
	mm.instance_count = keep.size()
	for i: int in keep.size():
		mm.set_instance_transform(i, keep[i])


func _flat_material(alpha: bool) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## Téléski du hameau : gares, pylônes, câble.
func _build_city_static() -> void:
	var k: MeshKit = MeshKit.new()
	var a: Vector2 = City.LIFT_BOTTOM
	var b: Vector2 = City.LIFT_TOP
	var dir: Vector2 = (b - a).normalized()
	var rot: float = atan2(dir.x, dir.y)
	var ya: float = Terrain.height(a.x, a.y)
	var yb: float = Terrain.height(b.x, b.y)
	k.xform = Transform3D(Basis(Vector3.UP, rot), Vector3(a.x, ya, a.y))
	k.box(Vector3(0.0, 2.0, 0.0), Vector3(3.2, 2.0, 3.6), Color(0.55, 0.38, 0.24))
	k.quad(Vector3(-4.2, 4.0, -4.6), Vector3(4.2, 4.0, -4.6), Vector3(0.0, 6.2, -4.6), Vector3(0.0, 6.2, -4.6), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(0, 0, -1))
	k.quad(Vector3(-4.2, 4.0, -4.6), Vector3(0.0, 6.2, -4.6), Vector3(0.0, 6.2, 4.6), Vector3(-4.2, 4.0, 4.6), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(-1, 1, 0))
	k.quad(Vector3(4.2, 4.0, 4.6), Vector3(0.0, 6.2, 4.6), Vector3(0.0, 6.2, -4.6), Vector3(4.2, 4.0, -4.6), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(1, 1, 0))
	k.box(Vector3(0.0, 2.2, 3.62), Vector3(1.4, 0.8, 0.04), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
	k.box(Vector3(0.0, 4.4, 1.6), Vector3(1.6, 0.4, 0.2), BuildingMesh.RED)
	k.xform = Transform3D()
	var length: float = a.distance_to(b)
	var n: int = int(length / 42.0)
	var prev: Vector3 = Vector3(a.x, ya + 5.0, a.y)
	for i: int in range(1, n + 1):
		var t: float = float(i) / float(n)
		var q: Vector2 = a.lerp(b, t)
		var y: float = Terrain.height(q.x, q.y)
		var top: Vector3 = Vector3(q.x, y + 7.5, q.y)
		k.box(Vector3(q.x, y + 3.75, q.y), Vector3(0.25, 3.75, 0.25), Color(0.62, 0.64, 0.66))
		k.box(top, Vector3(1.6, 0.12, 0.2), Color(0.3, 0.32, 0.34))
		for side: float in [-1.4, 1.4]:
			var off: Vector3 = Vector3(dir.y, 0.0, -dir.x) * side
			k.quad(prev + off, top + off, top + off + Vector3.UP * 0.08, prev + off + Vector3.UP * 0.08, Color(0.15, 0.15, 0.16))
		prev = top
	var yt: float = Terrain.height(b.x, b.y)
	k.box(Vector3(b.x, yt + 1.8, b.y), Vector3(2.4, 1.8, 2.4), Color(0.55, 0.38, 0.24))
	k.box(Vector3(b.x, yt + 3.7, b.y), Vector3(2.9, 0.2, 2.9), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	_add_mesh(k, true)


func _refresh_city() -> void:
	var c: City = game.city
	if c.road_version != _road_ver:
		_road_ver = c.road_version
		_road_paths = _city_runs()
		if _city_roads != null:
			_city_roads.queue_free()
		var k: MeshKit = MeshKit.new()
		CityRoads.build(k, c)
		_city_roads = _add_mesh(k, false)
		if _cars != null:
			_set_car_paths()
	if c.line_version != _line_ver or c.road_version != _bus_road_ver:
		_line_ver = c.line_version
		_bus_road_ver = c.road_version
		_set_bus_paths()
	if c.version != _city_ver:
		_city_ver = c.version
		_rebuild_feats()
		_rebuild_grid_trees()
		if overlay_on:
			_rebuild_overlay()


## Chapelle et places publiques.
func _rebuild_feats() -> void:
	if _city_feats != null:
		_city_feats.queue_free()
	var k: MeshKit = MeshKit.new()
	var c: City = game.city
	for p: int in City.parcel_count():
		var f: int = c.feature[p]
		if f == City.F_CHAPEL:
			_chapel(k, City.center(p), c.facing(p))
		elif f == City.F_PLACE:
			_place(k, City.center(p), p)
		elif f == City.F_CIVIC:
			var e: Dictionary = c.civic_at(p)
			if not e.is_empty():
				var ctr: Vector2 = City.center(p)
				CivicMesh.emit(k, String(e["id"]), Vector3(ctr.x, Terrain.height(ctr.x, ctr.y), ctr.y), float(e["rot"]), c.civic_progress(p), p)
	# Abris des arrêts de navette, posés à l'angle du carrefour le plus dégagé.
	for n: Vector2i in c.all_stops():
		var sp: Vector3 = CityRoads.stop_spot(c, n)
		CivicMesh.shelter(k, Vector3(sp.x, Terrain.height(sp.x, sp.z), sp.z), sp.y)
	_city_feats = _add_mesh(k, true)


func _chapel(k: MeshKit, at: Vector2, rot_deg: float) -> void:
	var y: float = Terrain.height(at.x, at.y)
	k.xform = Transform3D(Basis(Vector3.UP, deg_to_rad(rot_deg)), Vector3(at.x, y, at.y))
	var wall: Color = Color(0.93, 0.89, 0.80)
	k.box(Vector3(0.0, 0.6, 0.0), Vector3(4.6, 1.2, 8.0), BuildingMesh.STONE)
	k.box(Vector3(0.0, 3.6, 0.0), Vector3(4.2, 2.6, 7.6), wall)
	# Toit à deux pans enneigé.
	k.quad(Vector3(-5.0, 6.0, -8.2), Vector3(0.0, 9.0, -8.2), Vector3(0.0, 9.0, 8.2), Vector3(-5.0, 6.0, 8.2), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(-1, 1, 0))
	k.quad(Vector3(5.0, 6.0, 8.2), Vector3(0.0, 9.0, 8.2), Vector3(0.0, 9.0, -8.2), Vector3(5.0, 6.0, -8.2), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(1, 1, 0))
	k.tri(Vector3(-4.2, 6.2, 7.6), Vector3(4.2, 6.2, 7.6), Vector3(0.0, 8.8, 7.6), wall, MeshKit.KIND_PLAIN, Vector3(0, 0, 1))
	k.tri(Vector3(4.2, 6.2, -7.6), Vector3(-4.2, 6.2, -7.6), Vector3(0.0, 8.8, -7.6), wall, MeshKit.KIND_PLAIN, Vector3(0, 0, -1))
	# Porche et rosace.
	k.box(Vector3(0.0, 1.8, 7.65), Vector3(1.0, 1.6, 0.06), Color(0.36, 0.22, 0.14))
	k.box(Vector3(0.0, 5.2, 7.66), Vector3(0.6, 0.6, 0.04), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
	# Clocher à bulbe simplifié.
	k.box(Vector3(0.0, 7.0, -5.6), Vector3(1.8, 7.0, 1.8), wall)
	k.box(Vector3(0.0, 12.2, -5.6), Vector3(1.9, 0.8, 1.9), Color(0.36, 0.22, 0.14))
	var tip: Vector3 = Vector3(0.0, 17.5, -5.6)
	var ring: Array[Vector3] = [Vector3(-2.0, 13.0, -7.6), Vector3(2.0, 13.0, -7.6), Vector3(2.0, 13.0, -3.6), Vector3(-2.0, 13.0, -3.6)]
	for i: int in 4:
		var a2: Vector3 = ring[i]
		var b2: Vector3 = ring[(i + 1) % 4]
		var mid: Vector3 = (a2 + b2) * 0.5
		var out: Vector3 = Vector3(mid.x, 0.4, mid.z + 5.6).normalized()
		k.tri(a2, b2, tip, Color(0.30, 0.34, 0.38), MeshKit.KIND_PLAIN, out)
	k.box(Vector3(0.0, 18.2, -5.6), Vector3(0.08, 0.7, 0.08), BuildingMesh.BRASS)
	k.xform = Transform3D()


func _place(k: MeshKit, at: Vector2, key: int) -> void:
	var y: float = Terrain.height(at.x, at.y)
	k.xform = Transform3D(Basis(), Vector3(at.x, y, at.y))
	# Dallage en pierre claire, bordure, fontaine, bancs, sapin décoré.
	k.box(Vector3(0.0, 0.25, 0.0), Vector3(9.5, 0.25, 9.5), Color(0.80, 0.77, 0.72))
	k.box(Vector3(0.0, 0.3, 0.0), Vector3(9.8, 0.2, 0.3), Color(0.62, 0.60, 0.56))
	k.box(Vector3(0.0, 0.9, 0.0), Vector3(2.4, 0.5, 2.4), BuildingMesh.STONE)
	k.box(Vector3(0.0, 1.25, 0.0), Vector3(2.0, 0.08, 2.0), Color(0.45, 0.62, 0.72), MeshKit.KIND_GLOW)
	k.box(Vector3(0.0, 2.0, 0.0), Vector3(0.3, 1.0, 0.3), BuildingMesh.STONE)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(6.0 * s, 0.75, 4.5), Vector3(1.4, 0.12, 0.4), Color(0.52, 0.36, 0.23))
		k.box(Vector3(6.0 * s, 0.4, 4.5), Vector3(1.2, 0.35, 0.1), Color(0.3, 0.3, 0.32))
	k.xform = Transform3D()
	_small_tree(k, Vector3(at.x + 6.0, y + 0.5, at.y - 5.0), 1.4, true)
	if key % 2 == 0:
		_small_tree(k, Vector3(at.x - 6.5, y + 0.5, at.y - 6.0), 1.1, true)


## Calque des parcelles (mode Construire) : couleur de zone, parcelles à vous cerclées de laiton.
func set_overlay(on: bool) -> void:
	overlay_on = on
	if on:
		_rebuild_overlay()
	elif _overlay != null:
		_overlay.visible = false


const ZONE_COLORS: Array[Color] = [Color(1, 1, 1, 0.10), Color(0.33, 0.70, 0.36, 0.42), Color(0.25, 0.48, 0.85, 0.42),
	Color(0.90, 0.55, 0.20, 0.45), Color(0.62, 0.50, 0.38, 0.45), Color(0.16, 0.42, 0.24, 0.45)]


func _rebuild_overlay() -> void:
	if _overlay == null:
		_overlay = MeshInstance3D.new()
		_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_overlay.material_override = _flat_material(true)
		add_child(_overlay)
	_overlay.visible = true
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c: City = game.city
	var any: bool = false
	for p: int in City.parcel_count():
		if not c.buildable[p] and c.zone[p] == City.Z_NONE:
			continue
		var col: Color = ZONE_COLORS[c.zone[p]]
		if c.owner[p] == City.PRIVATE or c.owner[p] > 0:
			col = Color(0.55, 0.55, 0.58, 0.18) if c.zone[p] == City.Z_NONE else Color(col, 0.22)
		elif c.zone[p] == City.Z_NONE and c.owner[p] == City.COMMUNE and not c.road_access(p):
			col = Color(1, 1, 1, 0.05)
		var ctr: Vector2 = City.center(p)
		_ov_rect(st, ctr, 9.6, col, 0.9)
		if c.owner[p] == City.PLAYER:
			_ov_frame(st, ctr, 10.6, 1.0, Color(0.95, 0.78, 0.36, 0.95))
		any = true
	if any:
		_overlay.mesh = st.commit()


func _ov_rect(st: SurfaceTool, ctr: Vector2, h: float, col: Color, lift: float) -> void:
	var pts: Array[Vector2] = [ctr + Vector2(-h, -h), ctr + Vector2(h, -h), ctr + Vector2(h, h), ctr + Vector2(-h, h)]
	var v: Array[Vector3] = []
	for q: Vector2 in pts:
		v.append(Vector3(q.x, Terrain.height(q.x, q.y) + lift, q.y))
	var mid: Vector3 = Vector3(ctr.x, Terrain.height(ctr.x, ctr.y) + lift, ctr.y)
	for i: int in 4:
		for w: Vector3 in [v[i], v[(i + 1) % 4], mid]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.add_vertex(w)


func _ov_frame(st: SurfaceTool, ctr: Vector2, h: float, t: float, col: Color) -> void:
	for side: Array in [[Vector2(-h, -h), Vector2(h, -h + t)], [Vector2(-h, h - t), Vector2(h, h)], [Vector2(-h, -h), Vector2(-h + t, h)], [Vector2(h - t, -h), Vector2(h, h)]]:
		var a: Vector2 = ctr + (side[0] as Vector2)
		var b: Vector2 = ctr + (side[1] as Vector2)
		var corners: Array[Vector2] = [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]
		var v: Array[Vector3] = []
		for q: Vector2 in corners:
			v.append(Vector3(q.x, Terrain.height(q.x, q.y) + 1.0, q.y))
		for w: Vector3 in [v[0], v[1], v[2], v[0], v[2], v[3]]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.add_vertex(w)


## Fantôme translucide du bâtiment à construire (vert si possible, rouge sinon). id vide : on l'efface.
func set_ghost(item_id: String, p: int, rot_deg: float, ok: bool) -> void:
	if item_id == "" or p < 0:
		if _ghost != null:
			_ghost.visible = false
		return
	if _ghost == null:
		_ghost = MeshInstance3D.new()
		_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost.material_override = m
		add_child(_ghost)
	var it: Dictionary = City.item(item_id)
	var ctr: Vector2 = City.center(p)
	var key: String = "%s|%d" % [item_id, p]
	if String(_ghost.get_meta("key", "")) != key:
		_ghost.set_meta("key", key)
		if String(it["kind"]) == "civic":
			var kc: MeshKit = MeshKit.new()
			CivicMesh.emit(kc, item_id, Vector3.ZERO, 0.0, 1.0, p)
			CityRoads.radius_ring(kc, float(it["radius"]))
			_ghost.mesh = kc.commit()
			_ghost.position = Vector3(ctr.x, Terrain.height(ctr.x, ctr.y), ctr.y)
		elif String(it["kind"]) == "place":
			var k: MeshKit = MeshKit.new()
			_place(k, Vector2.ZERO, 0)
			_ghost.mesh = k.commit()
			_ghost.position = Vector3(ctr.x, Terrain.height(ctr.x, ctr.y) - Terrain.height(0.0, 0.0), ctr.y)
		else:
			var b: Building = Building.new()
			b.kind = String(it["kind"])
			b.floors = int(it["floors"])
			b.w = float(it["w"])
			b.d = float(it["d"])
			b.x = ctr.x
			b.z = ctr.y
			b.style_seed = 4242
			_ghost.mesh = BuildingMesh.build(b, 3.0, 100.0, false)
			_ghost.position = Vector3(ctr.x, _pad_height(b), ctr.y)
	_ghost.rotation = Vector3(0.0, deg_to_rad(rot_deg), 0.0)
	(_ghost.material_override as StandardMaterial3D).albedo_color = Color(0.55, 0.95, 0.62, 0.7) if ok else Color(1.0, 0.38, 0.32, 0.7)
	_ghost.visible = true


## Aperçu d'une route à tracer (tronçons) et des parcelles touchées. Liste vide : on l'efface.
func set_preview(edges: Array[int], parcels: Array[int], ok: bool, node: Vector2i = Vector2i(-1, -1)) -> void:
	if _preview == null:
		_preview = MeshInstance3D.new()
		_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_preview.material_override = _flat_material(true)
		add_child(_preview)
	if edges.is_empty() and parcels.is_empty() and node.x < 0:
		_preview.visible = false
		return
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col: Color = Color(0.98, 0.82, 0.40, 0.85) if ok else Color(0.95, 0.35, 0.3, 0.85)
	for e: int in edges:
		var ends: Array[Vector2i] = City.edge_ends(e)
		var a: Vector2 = City.node_pos(ends[0].x, ends[0].y)
		var b: Vector2 = City.node_pos(ends[1].x, ends[1].y)
		var m: Vector2 = (a + b) * 0.5
		var half: Vector2 = Vector2(absf(b.x - a.x) * 0.5 + 3.5, absf(b.y - a.y) * 0.5 + 3.5)
		var pts: Array[Vector2] = [m + Vector2(-half.x, -half.y), m + Vector2(half.x, -half.y), m + Vector2(half.x, half.y), m + Vector2(-half.x, half.y)]
		var v: Array[Vector3] = []
		for q: Vector2 in pts:
			v.append(Vector3(q.x, Terrain.height(q.x, q.y) + 1.1, q.y))
		for w: Vector3 in [v[0], v[1], v[2], v[0], v[2], v[3]]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.add_vertex(w)
	for p: int in parcels:
		_ov_frame(st, City.center(p), 11.4, 1.6, col)
	if node.x >= 0:
		var np: Vector2 = City.node_pos(node.x, node.y)
		_ov_rect(st, np, 4.5, Color(0.98, 0.82, 0.40, 0.95), 1.3)
	_preview.mesh = st.commit()
	_preview.visible = true


# =============================================================================================
# Navettes : bus qui suivent chaque ligne (aller-retour) et marquent l'arrêt
# =============================================================================================

const BUS_SPEED: float = 11.0
const BUS_DWELL: float = 2.6


func _set_bus_paths() -> void:
	var c: City = game.city
	_bus_paths.clear()
	_bus_stops.clear()
	for l: Array in c.lines:
		var route: Array[Vector2i] = c.line_route(l)
		if route.size() < 2:
			continue
		var nodes: Array[Vector2i] = route.duplicate()
		var back: Array[Vector2i] = route.duplicate()
		back.reverse()
		back.pop_front()
		nodes.append_array(back)
		var pts: PackedVector2Array = PackedVector2Array()
		for n: Vector2i in nodes:
			pts.append(City.node_pos(n.x, n.y))
		pts = _densify(pts, 4.0)
		var path: PackedVector3Array = PackedVector3Array()
		var stops: PackedFloat32Array = PackedFloat32Array()
		var acc: float = 0.0
		for i: int in pts.size():
			if i > 0:
				acc += pts[i].distance_to(pts[i - 1])
			path.append(Vector3(pts[i].x, Terrain.height(pts[i].x, pts[i].y), pts[i].y))
			for sn: Variant in l:
				var sv: Vector2i = sn as Vector2i
				if City.node_pos(sv.x, sv.y).distance_to(pts[i]) < 0.5:
					stops.append(acc)
		_bus_paths.append(path)
		_bus_stops.append(stops)
	var count: int = 0
	for p2: PackedVector3Array in _bus_paths:
		count += 2 if p2.size() > 40 else 1
	if _buses == null:
		_buses = MultiMeshInstance3D.new()
		_buses.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh: ArrayMesh = CivicMesh.bus()
		mesh.surface_set_material(0, building_mat)
		var mm0: MultiMesh = MultiMesh.new()
		mm0.transform_format = MultiMesh.TRANSFORM_3D
		mm0.mesh = mesh
		_buses.multimesh = mm0
		add_child(_buses)
	_buses.multimesh.instance_count = count
	_buses.visible = count > 0
	_bus_t.resize(count)
	_bus_wait.resize(count)
	var bi: int = 0
	for li: int in _bus_paths.size():
		var n2: int = 2 if _bus_paths[li].size() > 40 else 1
		for j: int in n2:
			_bus_t[bi] = _path_len(_bus_paths[li]) * float(j) / float(n2)
			_bus_wait[bi] = 0.0
			bi += 1
	if count > 0:
		_step_buses(0.0)


func _path_len(path: PackedVector3Array) -> float:
	var l: float = 0.0
	for i: int in range(1, path.size()):
		l += Vector2(path[i].x, path[i].z).distance_to(Vector2(path[i - 1].x, path[i - 1].z))
	return l


## Point du parcours à la distance d (et direction).
func _path_at(path: PackedVector3Array, d: float) -> Array[Vector3]:
	var acc: float = 0.0
	for i: int in range(1, path.size()):
		var l: float = Vector2(path[i].x, path[i].z).distance_to(Vector2(path[i - 1].x, path[i - 1].z))
		if acc + l >= d or i == path.size() - 1:
			var t: float = clampf((d - acc) / maxf(l, 0.001), 0.0, 1.0)
			return [path[i - 1].lerp(path[i], t), path[i] - path[i - 1]]
		acc += l
	return [path[0], Vector3.FORWARD]


func _step_buses(delta: float) -> void:
	var mm: MultiMesh = _buses.multimesh
	var bi: int = 0
	for li: int in _bus_paths.size():
		var path: PackedVector3Array = _bus_paths[li]
		var total: float = _path_len(path)
		var n2: int = 2 if path.size() > 40 else 1
		for j: int in n2:
			var t: float = _bus_t[bi]
			if _bus_wait[bi] > 0.0:
				_bus_wait[bi] -= delta
			else:
				var nt: float = t + delta * BUS_SPEED
				# Arrêt marqué : le bus s'immobilise quelques secondes à chaque arrêt franchi.
				for sd: float in _bus_stops[li]:
					if t < sd and nt >= sd:
						nt = sd + 0.01
						_bus_wait[bi] = BUS_DWELL
						break
				t = fposmod(nt, maxf(total, 1.0))
				_bus_t[bi] = t
			var pa: Array[Vector3] = _path_at(path, t)
			var dir: Vector3 = pa[1]
			dir.y = 0.0
			if dir.length() < 0.001:
				dir = Vector3.FORWARD
			dir = dir.normalized()
			var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
			var pos: Vector3 = pa[0] - side * 1.9
			pos.y = Terrain.height(pos.x, pos.z) + 0.45
			mm.set_instance_transform(bi, Transform3D(Basis.looking_at(dir, Vector3.UP), pos))
			bi += 1
