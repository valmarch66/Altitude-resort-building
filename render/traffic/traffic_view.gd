class_name TrafficView
extends Node3D
## Voitures du village (TrafficSim) : un seul MultiMesh (1 appel de dessin, sans ombre portée) pour les
## voitures garées, en mouvement et en file. Couleur de carrosserie par instance (INSTANCE_CUSTOM),
## phares et feux allumés le soir (même lueur que les fenêtres).
##
## Utilisation : tv.setup(heightfield, village, resort_sim) ; le trafic avance à chaque image d'après
## l'horloge de la station (aucun état propre : tout est dans TrafficSim).

const PAINTS: Array[Color] = [
	Color(0.78, 0.16, 0.18), Color(0.94, 0.94, 0.95), Color(0.12, 0.13, 0.16), Color(0.20, 0.36, 0.62),
	Color(0.55, 0.58, 0.62), Color(0.90, 0.62, 0.16), Color(0.25, 0.45, 0.33), Color(0.62, 0.64, 0.68),
	Color(0.36, 0.20, 0.42), Color(0.96, 0.96, 0.97),
]

const SHADER_CODE: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley, shadows_disabled;
uniform float glow = 0.0;
varying float kind;
varying vec3 paint;

void vertex() {
	kind = UV.y;
	paint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.7;
	SPECULAR = 0.4;
	if (kind > 0.5 && kind < 1.5) {
		ALBEDO = paint;
		ROUGHNESS = 0.35;
		SPECULAR = 0.6;
	}
	if (kind > 2.5) {
		EMISSION = COLOR.rgb * glow * 2.5;
	}
}
"""

var traffic: TrafficSim
var sim: ResortSim
var _hf: Heightfield
var _mmi: MultiMeshInstance3D
var _mat: ShaderMaterial
var _lot_y: Dictionary = {}    ## "id:x:z:rot" → hauteur du dessus de la dalle


func setup(hf: Heightfield, village: Village, resort: ResortSim) -> void:
	_hf = hf
	sim = resort
	traffic = TrafficSim.new(village)
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "Cars"
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true          # requis en Compatibility (sinon COLOR arrive à zéro)
	mm.use_custom_data = true
	mm.mesh = car_mesh()
	mm.instance_count = 64
	mm.visible_instance_count = 0
	_mmi.multimesh = mm
	_mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = SHADER_CODE
	_mat.shader = sh
	_mmi.material_override = _mat
	add_child(_mmi)
	refresh()


func set_window_glow(t: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("glow", clampf(t, 0.0, 1.0))


func car_count() -> int:
	return _mmi.multimesh.visible_instance_count if _mmi != null else 0


func _process(_delta: float) -> void:
	refresh()


## Avance le trafic à l'heure de la station et met à jour les instances.
func refresh() -> void:
	if traffic == null or sim == null:
		return
	traffic.update(sim.clock.minutes, sim.clock.day, float(sim.visitors_today()), sim.turned_parking_today())
	var n: int = traffic.cars.size()
	var mm: MultiMesh = _mmi.multimesh
	if n > mm.instance_count:
		mm.visible_instance_count = 0
		mm.instance_count = n + 32
	for i: int in n:
		var c: TrafficSim.Car = traffic.cars[i]
		var y: float = _y_for(c)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, c.heading), Vector3(c.pos.x, y, c.pos.y)))
		var p: Color = PAINTS[c.color % PAINTS.size()]
		mm.set_instance_custom_data(i, p)
		mm.set_instance_color(i, Color.WHITE)
	mm.visible_instance_count = n


func _y_for(c: TrafficSim.Car) -> float:
	var g: float = VillageView.ground_height(_hf, c.pos.x, c.pos.y) + 0.16
	if c.lot_id == 0:
		return g
	var b: Building = traffic.village.get_building(c.lot_id)
	if b == null or not b.rect().grow(0.5).has_point(c.pos):
		return g
	var key: String = "%d:%d:%d:%d" % [b.id, int(b.xz.x), int(b.xz.y), b.rotation]
	if not _lot_y.has(key):
		# Même calcul que BuildingView : dessus de la dalle = point haut du terrain + 0,15.
		var r: Rect2 = b.rect()
		var hi: float = -INF
		for iz: int in 5:
			for ix: int in 5:
				hi = maxf(hi, VillageView.ground_height(_hf, r.position.x + r.size.x * ix / 4.0, r.position.y + r.size.y * iz / 4.0))
		_lot_y[key] = hi + 0.15
	return maxf(g, float(_lot_y[key]) + 0.02)


## Maillage d'une voiture (≈ 4,2 × 1,8 m, nez vers +z) : caisse teintée par instance, vitres,
## neige sur le toit, roues, phares (lueur) et feux arrière.
static func car_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var glass: Color = Color(0.14, 0.18, 0.24)
	k.box(Vector3(0, 0.55, 0), Vector3(0.9, 0.32, 2.1), Color.WHITE, MeshKit.KIND_TINT)
	k.box(Vector3(0, 1.08, -0.2), Vector3(0.82, 0.24, 1.15), glass)
	k.box(Vector3(0, 1.36, -0.2), Vector3(0.8, 0.06, 1.1), Color(0.97, 0.97, 0.99), MeshKit.KIND_SNOW)
	for p: Vector2 in [Vector2(-0.84, 1.3), Vector2(0.84, 1.3), Vector2(-0.84, -1.35), Vector2(0.84, -1.35)]:
		k.box(Vector3(p.x, 0.3, p.y), Vector3(0.1, 0.3, 0.34), Color(0.08, 0.08, 0.09))
	for sx: float in [-0.6, 0.6]:
		k.box(Vector3(sx, 0.62, 2.11), Vector3(0.2, 0.09, 0.02), Color(1.0, 0.93, 0.75), MeshKit.KIND_GLOW)
		k.box(Vector3(sx, 0.66, -2.11), Vector3(0.2, 0.08, 0.02), Color(0.85, 0.08, 0.06), MeshKit.KIND_GLOW)
	return k.commit()
