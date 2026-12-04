class_name SkierView
extends Node3D
## Skieurs de la station (pistes, marche, files d'attente), lus dans ResortSim. Lecture seule.
##
## Trois MultiMesh partagent un seul matériau (3 appels de dessin au plus, sans ombre portée :
## une petite ombre bleutée est modelée sous les pieds) :
##   1. skieurs en descente ou en file (skis aux pieds, flexion, inclinaison dans les virages) ;
##   2. piétons (skis sur l'épaule, jambes animées dans le shader) ;
##   3. LOD lointain (silhouette simple). Au loin, tous grossissent avec la distance pour rester lisibles.
## Bible graphique : tête ≈ 1/5, sans visage, vestes dans une palette de 8 teintes, pantalon sombre,
## casque ou bonnet clair → sombre, affichés à ×1,4. Interpolation entre les pas fixes de la simulation.
##
## Utilisation : add_child(view) puis view.setup(sim). La caméra est celle du viewport (ou `camera`).

const SCALE: float = 1.4
const FAR_DISTANCE: float = 420.0      ## au-delà : silhouette simple
## Au-delà de GROW_DISTANCE, tous les skieurs grossissent avec la distance (jusqu'à ×MAX_GROW) :
## ils restent des silhouettes lisibles (~10 px) aux niveaux « station » et « ensemble » de la caméra.
const GROW_DISTANCE: float = 220.0
const MAX_GROW: float = 6.0
const STRIDE: int = 20                 ## 12 transform + 4 couleur + 4 custom
const TELEPORT: float = 40.0           ## saut entre deux pas : pas d'interpolation
const FOOT_LIFT: float = 0.18          ## au-dessus du ruban damé (surélevé de 0,12 m et lissé)

## 8 teintes de veste, franches mais pas criardes (rouge alpin, bleu, jaune, sarcelle, corail,
## violet, orange, vert sapin), cohérentes avec les skieurs des remontées.
const JACKETS: Array[Color] = [
	Color(0.78, 0.20, 0.24), Color(0.16, 0.38, 0.78), Color(0.98, 0.73, 0.16), Color(0.10, 0.60, 0.58),
	Color(0.96, 0.46, 0.36), Color(0.50, 0.28, 0.68), Color(0.98, 0.52, 0.10), Color(0.22, 0.50, 0.28),
]
const PANTS: Color = Color(0.17, 0.19, 0.25)
const SKIN: Color = Color(0.92, 0.74, 0.60)
const SKI_COL: Color = Color(0.20, 0.21, 0.26)
const SKI_TOP: Color = Color(0.86, 0.87, 0.90)
const POLE_COL: Color = Color(0.30, 0.32, 0.36)
const GOGGLES: Color = Color(0.12, 0.13, 0.17)
const SHADOW_COL: Color = Color(0.66, 0.72, 0.84)   ## ombre bleutée, jamais noire
const KIND_HELMET: float = 5.0
const KIND_TRAIL: float = 6.0
const TRAIL_COL: Color = Color(0.74, 0.79, 0.88)   ## sillon dans la neige damée (bleuté, discret)
const TAG_LEFT_LEG: float = 1.0
const TAG_RIGHT_LEG: float = 2.0

const SHADER: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;

// INSTANCE_CUSTOM.rgb = veste ; INSTANCE_CUSTOM.a = phase du pas (0..1), + 2 en descente (trace visible).
// Couleur d'instance : alpha = teinte du casque (0 clair … 1 sombre), rgb blanc.
// UV.y = genre du sommet (1 veste, 5 casque) ; UV.x = jambe gauche (1) / droite (2) pour la marche.
void vertex() {
	float helmet = COLOR.a;
	COLOR.a = 1.0;
	if (UV.y > 5.5) {
		// Trace dans la neige (genre 6) : seulement en descente (phase + 2), sinon repliée.
		if (INSTANCE_CUSTOM.a < 2.0) {
			VERTEX = vec3(0.0, -0.5, 0.0);
		}
	} else if (UV.y > 0.5 && UV.y < 1.5) {
		COLOR.rgb *= INSTANCE_CUSTOM.rgb;
	} else if (UV.y > 4.5) {
		COLOR.rgb *= mix(vec3(0.95, 0.95, 0.93), vec3(0.16, 0.17, 0.2), helmet);
	}
	if (UV.x > 0.5) {
		float side = UV.x < 1.5 ? 1.0 : -1.0;
		float a = sin(INSTANCE_CUSTOM.a * 6.2831853) * 0.5 * side;
		float hip = 0.86;
		vec3 v = VERTEX - vec3(0.0, hip, 0.0);
		float c = cos(a);
		float s = sin(a);
		VERTEX = vec3(v.x, v.y * c - v.z * s, v.y * s + v.z * c) + vec3(0.0, hip, 0.0);
		NORMAL = vec3(NORMAL.x, NORMAL.y * c - NORMAL.z * s, NORMAL.y * s + NORMAL.z * c);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.78;
	SPECULAR = 0.3;
}
"""

static var _material: ShaderMaterial
static var _meshes: Dictionary = {}
static var _mesh_tris: Dictionary = {}

var sim: ResortSim
var camera: Camera3D                   ## facultatif : sinon la caméra du viewport
var near_count: int = 0
var walk_count: int = 0
var far_count: int = 0

var _mmi: Array[MultiMeshInstance3D] = []
var _bufs: Array[PackedFloat32Array] = []
## État purement visuel par skieur (lissage) : position affichée, phase de pas, cap et inclinaison.
var _shown: PackedVector3Array = PackedVector3Array()
var _phase: PackedFloat32Array = PackedFloat32Array()
var _heading: PackedVector3Array = PackedVector3Array()
var _lean: PackedFloat32Array = PackedFloat32Array()
var _was_visible: PackedByteArray = PackedByteArray()


func setup(p_sim: ResortSim) -> void:
	sim = p_sim
	if _mmi.is_empty():
		for kind: String in ["ski", "walk", "far"]:
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = skier_mesh(kind)
			mm.instance_count = ResortSim.MAX_SKIERS
			mm.visible_instance_count = 0
			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.name = "Skiers_" + kind
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Boîte englobante fixe (toute la carte) : pas de recalcul à chaque image.
			mmi.custom_aabb = AABB(Vector3(-500.0, -500.0, -500.0), Vector3(4000.0, 4000.0, 4000.0))
			add_child(mmi)
			_mmi.append(mmi)
			var buf: PackedFloat32Array = PackedFloat32Array()
			buf.resize(ResortSim.MAX_SKIERS * STRIDE)
			_bufs.append(buf)
	_shown.resize(ResortSim.MAX_SKIERS)
	_phase.resize(ResortSim.MAX_SKIERS)
	_heading.resize(ResortSim.MAX_SKIERS)
	_lean.resize(ResortSim.MAX_SKIERS)
	_was_visible.resize(ResortSim.MAX_SKIERS)
	_was_visible.fill(0)


func _process(delta: float) -> void:
	refresh(delta)


## Recopie l'état de la simulation dans les MultiMesh (appelé à chaque image).
func refresh(delta: float = 0.0) -> void:
	if sim == null or _mmi.is_empty():
		return
	var cam: Camera3D = camera
	if cam == null and is_inside_tree():
		cam = get_viewport().get_camera_3d()
	var cam_pos: Vector3 = Vector3(0.0, 1.0e6, 0.0)
	if cam != null:
		cam_pos = cam.global_position if cam.is_inside_tree() else cam.position
	var alpha: float = sim.interp_alpha()
	var smooth: float = 1.0 - exp(-maxf(delta, 0.0) * 10.0)
	var counts: Array[int] = [0, 0, 0]
	for sk: ResortSkier in sim.skiers:
		var i: int = sk.slot
		if not sk.is_visible():
			_was_visible[i] = 0
			continue
		var p: Vector3 = sk.pos
		if sk.prev_pos.distance_squared_to(sk.pos) < TELEPORT * TELEPORT:
			p = sk.prev_pos.lerp(sk.pos, alpha)
		var flat: Vector3 = Vector3(sk.dir.x, 0.0, sk.dir.z)
		flat = flat.normalized() if flat.length_squared() > 1e-6 else Vector3.FORWARD
		if _was_visible[i] == 0:
			_shown[i] = p
			_heading[i] = flat
			_lean[i] = sk.lean
			_phase[i] = sk.anim
			_was_visible[i] = 1
		var moved: float = Vector2(p.x - _shown[i].x, p.z - _shown[i].z).length()
		_shown[i] = p
		_phase[i] = fmod(_phase[i] + moved / 1.7, 1.0)
		var h: Vector3 = _heading[i].lerp(flat, smooth)
		_heading[i] = h.normalized() if h.length_squared() > 1e-6 else flat
		_lean[i] = lerpf(_lean[i], sk.lean, smooth)
		var dist: float = cam_pos.distance_to(p)
		var mesh_i: int = 0
		var scale: float = SCALE * clampf(dist / GROW_DISTANCE, 1.0, MAX_GROW)
		if dist > FAR_DISTANCE:
			mesh_i = 2
		elif sk.state == ResortSkier.State.WALK:
			mesh_i = 1
		var fwd: Vector3 = _heading[i]
		var basis: Basis = Basis(fwd.cross(Vector3.UP), Vector3.UP, -fwd)
		if sk.state == ResortSkier.State.SKI and mesh_i == 0:
			var hl: float = Vector2(sk.dir.x, sk.dir.z).length()
			var pitch: float = atan(sk.dir.y / maxf(hl, 0.05)) * 0.85
			basis = basis * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, _lean[i] * 0.4)
			basis = basis.scaled_local(Vector3(1.0, 1.0 - 0.07 * absf(_lean[i]), 1.0))
		basis = basis.scaled_local(Vector3(scale, scale, scale))
		p.y += FOOT_LIFT
		var buf: PackedFloat32Array = _bufs[mesh_i]
		var o: int = counts[mesh_i] * STRIDE
		counts[mesh_i] += 1
		buf[o] = basis.x.x
		buf[o + 1] = basis.y.x
		buf[o + 2] = basis.z.x
		buf[o + 3] = p.x
		buf[o + 4] = basis.x.y
		buf[o + 5] = basis.y.y
		buf[o + 6] = basis.z.y
		buf[o + 7] = p.y
		buf[o + 8] = basis.x.z
		buf[o + 9] = basis.y.z
		buf[o + 10] = basis.z.z
		buf[o + 11] = p.z
		buf[o + 12] = 1.0
		buf[o + 13] = 1.0
		buf[o + 14] = 1.0
		buf[o + 15] = sk.helmet
		var jc: Color = JACKETS[sk.jacket % JACKETS.size()]
		buf[o + 16] = jc.r
		buf[o + 17] = jc.g
		buf[o + 18] = jc.b
		buf[o + 19] = _phase[i] + (2.0 if sk.state == ResortSkier.State.SKI and mesh_i != 1 else 0.0)
	for k: int in 3:
		var mm: MultiMesh = _mmi[k].multimesh
		mm.buffer = _bufs[k]
		mm.visible_instance_count = counts[k]
	near_count = counts[0]
	walk_count = counts[1]
	far_count = counts[2]


func visible_count() -> int:
	return near_count + walk_count + far_count


## Triangles dessinés à l'image courante.
func triangle_count() -> int:
	return near_count * int(_mesh_tris.get("ski", 0)) + walk_count * int(_mesh_tris.get("walk", 0)) \
			+ far_count * int(_mesh_tris.get("far", 0))


static func mesh_triangles(kind: String) -> int:
	skier_mesh(kind)
	return int(_mesh_tris[kind])


# ---------------------------------------------------------------------------------------------
# Maillages (origine aux pieds, -Z devant, taille réelle : le ×1,4 est dans la transformation)
# ---------------------------------------------------------------------------------------------

static func skier_mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		var k: MeshKit = MeshKit.new()
		match kind:
			"ski":
				_emit_skiing(k)
			"walk":
				_emit_walking(k)
			_:
				_emit_far(k)
		var m: ArrayMesh = k.commit()
		if _material == null:
			_material = ShaderMaterial.new()
			var sh: Shader = Shader.new()
			sh.code = SHADER
			_material.shader = sh
		m.surface_set_material(0, _material)
		_meshes[kind] = m
		_mesh_tris[kind] = k.tri_count
	return _meshes[kind]


## Boîte orientée (centre c, axes b, demi-tailles half) ; `tag` va dans UV.x (jambes animées).
static func _box(k: MeshKit, c: Vector3, b: Basis, half: Vector3, col: Color, kind: float = MeshKit.KIND_PLAIN, tag: float = 0.0) -> void:
	var xf: Transform3D = Transform3D(b, c)
	var p: Array[Vector3] = []
	for i: int in 8:
		p.append(xf * Vector3(half.x * (1.0 if i & 1 else -1.0), half.y * (1.0 if i & 2 else -1.0), half.z * (1.0 if i & 4 else -1.0)))
	var faces: Array = [
		[2, 3, 7, 6, b.y], [0, 2, 6, 4, -b.x], [1, 3, 7, 5, b.x], [0, 1, 3, 2, -b.z], [4, 5, 7, 6, b.z],
	]
	for f: Array in faces:
		var out: Vector3 = f[4]
		k.tri(p[f[0]], p[f[1]], p[f[2]], col, kind, out, tag, tag, tag)
		k.tri(p[f[0]], p[f[2]], p[f[3]], col, kind, out, tag, tag, tag)


## Poutre fine entre deux points (bâtons, bras).
static func _beam(k: MeshKit, a: Vector3, b: Vector3, hw: float, col: Color, kind: float = MeshKit.KIND_PLAIN) -> void:
	var d: Vector3 = b - a
	var y: Vector3 = d.normalized()
	var ref: Vector3 = Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x: Vector3 = ref.cross(y).normalized()
	var z: Vector3 = x.cross(y)
	_box(k, (a + b) * 0.5, Basis(x, y, z), Vector3(hw, d.length() * 0.5, hw), col, kind)


## Ombre bleutée sous les pieds (octogone aplati, posé juste au-dessus de la neige).
static func _shadow(k: MeshKit, rx: float, rz: float) -> void:
	var c: Vector3 = Vector3(0.0, 0.035, 0.0)
	for i: int in 8:
		var a0: float = TAU * float(i) / 8.0
		var a1: float = TAU * float(i + 1) / 8.0
		k.tri(c, c + Vector3(cos(a0) * rx, 0.0, sin(a0) * rz), c + Vector3(cos(a1) * rx, 0.0, sin(a1) * rz),
				SHADOW_COL, MeshKit.KIND_PLAIN, Vector3.UP)


static func _head(k: MeshKit, z: float, y: float) -> void:
	_box(k, Vector3(0.0, y, z), Basis.IDENTITY, Vector3(0.115, 0.115, 0.115), SKIN)
	_box(k, Vector3(0.0, y + 0.1, z + 0.01), Basis.IDENTITY, Vector3(0.14, 0.085, 0.145), Color.WHITE, KIND_HELMET)
	_box(k, Vector3(0.0, y + 0.02, z - 0.115), Basis.IDENTITY, Vector3(0.1, 0.035, 0.015), GOGGLES)


## Traces de skis derrière le skieur (genre 6 : masquées par le shader hors descente), effilées.
static func _trail(k: MeshKit, xs: Array[float], w: float, z0: float, z1: float) -> void:
	for x: float in xs:
		var a: Vector3 = Vector3(x - w, 0.03, z0)
		var b: Vector3 = Vector3(x + w, 0.03, z0)
		var c: Vector3 = Vector3(x + w * 0.25, 0.03, z1)
		var d: Vector3 = Vector3(x - w * 0.25, 0.03, z1)
		k.tri(a, b, c, TRAIL_COL, KIND_TRAIL, Vector3.UP)
		k.tri(a, c, d, TRAIL_COL, KIND_TRAIL, Vector3.UP)


## Skieur en descente : genoux fléchis, buste penché, bâtons tenus vers l'avant.
static func _emit_skiing(k: MeshKit) -> void:
	_shadow(k, 0.5, 0.95)
	_trail(k, [-0.12, 0.12] as Array[float], 0.05, 0.7, 5.5)
	for sx: float in [-1.0, 1.0]:
		_box(k, Vector3(sx * 0.12, 0.05, -0.1), Basis.IDENTITY, Vector3(0.045, 0.02, 0.85), SKI_COL)
		_box(k, Vector3(sx * 0.12, 0.072, -0.86), Basis.IDENTITY, Vector3(0.04, 0.006, 0.08), SKI_TOP)
		# Jambe (chaussure → hanche) penchée vers l'avant.
		_box(k, Vector3(sx * 0.12, 0.46, -0.04), Basis(Vector3.RIGHT, -0.22), Vector3(0.075, 0.4, 0.085), PANTS)
		# Bras : épaule → main, en veste.
		_beam(k, Vector3(sx * 0.25, 1.3, -0.02), Vector3(sx * 0.3, 0.98, -0.36), 0.055, Color.WHITE, MeshKit.KIND_TINT)
		# Bâton : main → neige, derrière la main.
		_beam(k, Vector3(sx * 0.31, 1.0, -0.38), Vector3(sx * 0.36, 0.06, 0.12), 0.016, POLE_COL)
		# Gant sombre : ferme la manche, la main se lit au bout du bras.
		_box(k, Vector3(sx * 0.305, 0.97, -0.39), Basis.IDENTITY, Vector3(0.06, 0.06, 0.06), GOGGLES)
	# Veste ample (masse de couleur dominante), col montant et bas de veste d'une nuance plus sombre.
	_box(k, Vector3(0.0, 1.1, -0.05), Basis(Vector3.RIGHT, -0.28), Vector3(0.235, 0.31, 0.155), Color.WHITE, MeshKit.KIND_TINT)
	_box(k, Vector3(0.0, 0.83, 0.03), Basis(Vector3.RIGHT, -0.28), Vector3(0.225, 0.05, 0.15), Color(0.62, 0.62, 0.62), MeshKit.KIND_TINT)
	_box(k, Vector3(0.0, 1.39, -0.13), Basis(Vector3.RIGHT, -0.28), Vector3(0.14, 0.05, 0.11), Color(0.7, 0.7, 0.7), MeshKit.KIND_TINT)
	_head(k, -0.16, 1.5)


## Piéton : skis sur l'épaule droite, jambes balancées par le shader (UV.x = 1 / 2).
static func _emit_walking(k: MeshKit) -> void:
	_shadow(k, 0.4, 0.4)
	_box(k, Vector3(-0.1, 0.45, 0.0), Basis.IDENTITY, Vector3(0.08, 0.43, 0.09), PANTS, MeshKit.KIND_PLAIN, TAG_LEFT_LEG)
	_box(k, Vector3(0.1, 0.45, 0.0), Basis.IDENTITY, Vector3(0.08, 0.43, 0.09), PANTS, MeshKit.KIND_PLAIN, TAG_RIGHT_LEG)
	_box(k, Vector3(0.0, 1.17, 0.0), Basis.IDENTITY, Vector3(0.21, 0.3, 0.14), Color.WHITE, MeshKit.KIND_TINT)
	_beam(k, Vector3(-0.25, 1.38, 0.0), Vector3(-0.29, 0.92, 0.04), 0.055, Color.WHITE, MeshKit.KIND_TINT)
	_beam(k, Vector3(0.25, 1.38, 0.0), Vector3(0.24, 1.22, -0.22), 0.055, Color.WHITE, MeshKit.KIND_TINT)
	# Skis : paire inclinée, posée sur l'épaule, spatules vers l'avant et le haut.
	_box(k, Vector3(0.27, 1.55, -0.05), Basis(Vector3.RIGHT, 0.55), Vector3(0.05, 0.035, 0.85), SKI_COL)
	_head(k, 0.0, 1.57)


## Silhouette lointaine : jambes, veste, casque (lisible en point coloré).
static func _emit_far(k: MeshKit) -> void:
	# Ombre, skis et trace : de loin, le skieur se lit comme une silhouette qui glisse, pas un point.
	_shadow(k, 0.45, 0.8)
	_trail(k, [0.0] as Array[float], 0.16, 0.75, 4.5)
	_box(k, Vector3(0.0, 0.05, -0.1), Basis.IDENTITY, Vector3(0.17, 0.03, 0.85), SKI_COL)
	_box(k, Vector3(0.0, 0.42, 0.0), Basis.IDENTITY, Vector3(0.17, 0.42, 0.12), PANTS)
	_box(k, Vector3(0.0, 1.12, 0.0), Basis.IDENTITY, Vector3(0.3, 0.35, 0.2), Color.WHITE, MeshKit.KIND_TINT)
	_box(k, Vector3(0.0, 1.58, 0.0), Basis.IDENTITY, Vector3(0.14, 0.14, 0.14), Color.WHITE, KIND_HELMET)
