class_name LiftView
extends Node3D
## Vue d'une remontée (téléski, télésiège, tapis débutant, télécabine, téléphérique) : gares, pylônes,
## câble, agrès animés. Tapis : bande posée au sol, lattes et skieurs debout, sans câble ni pylône.
## Télécabine : cabines 8 places, grandes gares couvertes. Téléphérique : deux grandes cabines en
## va-et-vient (pause en gare), pylônes en treillis très hauts, gares-bâtiments.
## CONTRAT (fixé par l'orchestrateur, ne pas changer les signatures) :
## - build(lift: Lift) -> void : (re)construit toute la vue à partir de la simulation (lecture seule).
## - set_preview(valid: bool) -> void : aperçu fantôme pendant le tracé (vert/bleuté si valide, rouge sinon),
##   sans animation ; set_preview n'est appelé qu'après build.
## - commit() -> void : passe de l'aperçu à la vue définitive (matériaux normaux, animation).
## - time_scale: float : vitesse du jeu (0 = pause, 1..3).
## - lift_id: int : id de la remontée affichée.
##
## Ajouts facultatifs (hors contrat, sans effet si on ne s'en sert pas) :
## - heightfield : relief ; s'il est fourni AVANT build(), les skieurs du téléski et la trace au sol
##   suivent exactement le maillage du terrain (sinon : profil interpolé entre les pieds de pylônes).
## - set_window_glow(t) : lueur des fenêtres des cabanes de gare (compatible Atmosphere.window_glow_changed).
##
## Organisation du rendu (5 appels de dessin hors ombres, quelle que soit la longueur) :
##   1. gares + pylônes fusionnés en un maillage (pièces pré-calculées, transformées en tableaux natifs) ;
##   2. câble (tube triangulaire lissé, léger fléchissement entre appuis) + trace du téléski au sol ;
##   3. MultiMesh des 2 grandes poulies (rotation animée) ;
##   4. MultiMesh des agrès (perches ou sièges 4 places), le long d'une boucle fermée
##      montée → demi-tour poulie amont → descente → demi-tour poulie aval ;
##   5. MultiMesh des petits skieurs (couleur de veste par instance, déterministe).
## Les agrès et skieurs ne projettent pas d'ombre ; gares, pylônes et poulies oui.

const KIND_METAL: float = 4.0
const KIND_HELMET: float = 5.0

const STEEL: Color = Color(0.43, 0.50, 0.58)
const STEEL_DARK: Color = Color(0.25, 0.29, 0.34)
const RUBBER: Color = Color(0.11, 0.11, 0.12)
const CABLE_COL: Color = Color(0.13, 0.135, 0.15)
const CONCRETE: Color = Color(0.64, 0.63, 0.60)
const SNOW: Color = Color(0.96, 0.955, 0.94)
const TRACE_COL: Color = Color(0.80, 0.83, 0.88)
const SEAT_COL: Color = Color(0.66, 0.15, 0.14)
const TBAR_COL: Color = Color(0.97, 0.68, 0.14)
const ACCENT: Color = Color(0.70, 0.17, 0.15)
const PANTS: Color = Color(0.17, 0.19, 0.25)
const SKIN: Color = Color(0.92, 0.74, 0.60)
const SKI_COL: Color = Color(0.20, 0.21, 0.26)
## Vestes : teintes franches mais pas criardes, lisibles sur la neige.
const JACKETS: Array[Color] = [
	Color(0.86, 0.20, 0.17), Color(0.16, 0.38, 0.78), Color(0.98, 0.73, 0.16), Color(0.10, 0.60, 0.58),
	Color(0.96, 0.46, 0.36), Color(0.50, 0.28, 0.68), Color(0.94, 0.94, 0.92), Color(0.98, 0.52, 0.10),
	Color(0.22, 0.50, 0.28), Color(0.16, 0.20, 0.32),
]

const PROFILE_STEP: float = 4.0    ## pas du profil de sol sous la ligne montante (m)
const SAG_RATIO: float = 0.011     ## flèche du câble = 1,1 % de la portée horizontale
const SAG_SUBDIV: int = 6          ## points intermédiaires par portée
const ARC_SEGS: int = 12           ## segments par demi-tour de poulie
const CABLE_R: float = 0.11        ## rayon visuel du câble (exagéré pour rester lisible de loin)
const STRIDE: int = 20             ## floats par instance MultiMesh : 12 transform + 4 couleur + 4 custom
const TBAR_BASE: float = 1.6       ## longueur de perche « repliée » sous le câble (m)
const TBAR_HIP: float = 0.9        ## hauteur de la barre en T au-dessus du sol (m)
const SEAT_DROP: float = 2.75      ## distance câble → assise du siège (m)
const SEAT_PITCH: float = 0.62     ## largeur d'une place (m)
const GONDOLA_DROP: float = 1.3    ## longueur de la suspente de télécabine (m)
const TRAM_DROP: float = 2.2       ## suspente du téléphérique (m)
const TRAM_DWELL: float = 26.0     ## arrêt en gare du téléphérique (m de câble « équivalents »)
const BELT_COL: Color = Color(0.17, 0.19, 0.22)
const GONDOLA_COL: Color = Color(0.80, 0.16, 0.15)
const GLASS_COL: Color = Color(0.55, 0.70, 0.80)

const SHADER_SOLID: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform float glow = 0.3;
varying float kind;

void vertex() {
	kind = UV.y;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
	if (kind > 3.5) {
		METALLIC = 0.35;
		ROUGHNESS = 0.5;
	} else if (kind > 2.5) {
		ALBEDO = COLOR.rgb * 0.55;
		ROUGHNESS = 0.25;
		EMISSION = vec3(1.0, 0.62, 0.30) * glow * 2.2;
	}
}
"""

## Agrès : les sommets marqués UV.x = 1 (bas de perche, barre en T) descendent de INSTANCE_CUSTOM.r
## et partent en arrière de INSTANCE_CUSTOM.g (perche tendue par le skieur).
const SHADER_CARRIER: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;
varying float kind;

void vertex() {
	kind = UV.y;
	VERTEX.y -= UV.x * INSTANCE_CUSTOM.r;
	VERTEX.z += UV.x * INSTANCE_CUSTOM.g;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.7;
	SPECULAR = 0.35;
	if (kind > 3.5) {
		METALLIC = 0.35;
		ROUGHNESS = 0.5;
	}
}
"""

## Skieurs : veste (genre 1) teintée par INSTANCE_CUSTOM.rgb, casque (genre 5) clair → sombre selon .a.
const SHADER_SKIER: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;

void vertex() {
	if (UV.y > 0.5 && UV.y < 1.5) {
		COLOR.rgb *= INSTANCE_CUSTOM.rgb;
	} else if (UV.y > 4.5) {
		COLOR.rgb *= mix(vec3(0.95, 0.95, 0.93), vec3(0.16, 0.17, 0.2), INSTANCE_CUSTOM.a);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
}
"""

## Aperçu fantôme : translucide, liseré plus dense sur les silhouettes, sans ombre.
const SHADER_GHOST: String = """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, blend_mix, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.45, 0.8, 1.0, 0.5);
uniform float inflate = 0.0;

void vertex() {
	// Câble et couloir au sol épaissis pour rester lisibles de loin pendant le tracé.
	VERTEX += NORMAL * inflate;
}

void fragment() {
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	float lit = 0.82 + 0.18 * clamp(NORMAL.y, -1.0, 1.0);
	ALBEDO = tint.rgb * lit + vec3(rim * 0.35);
	ALPHA = clamp(tint.a + rim * 0.35, 0.0, 1.0);
}
"""

var lift_id: int = 0
var time_scale: float = 1.0
## Relief (facultatif) : voir l'en-tête.
var heightfield: Heightfield = null
## Statistiques de la dernière construction (tests, mesures).
var carrier_count: int = 0
var static_triangles: int = 0
var cable_triangles: int = 0
var carrier_triangles: int = 0     ## par agrès
var skier_triangles: int = 0       ## par skieur
var riders_visible: int = 0
## Taux de remplissage des agrès sur la ligne montante (0..1), fourni par la scène d'après la simulation
## (skieurs réellement en montée ÷ up_line_places()). -1 = remplissage décoratif par défaut (≈ 60 %).
var occupancy: float = -1.0

var _kind: int = Lift.Kind.TBAR
var _focus: int = 0
var _committed: bool = false
var _preview_valid: bool = true
var _built: bool = false
var _cable_has_corridor: bool = false

var _static_mi: MeshInstance3D
var _cable_mi: MeshInstance3D
var _wheel_mmi: MultiMeshInstance3D
var _carrier_mmi: MultiMeshInstance3D
var _skier_mmi: MultiMeshInstance3D

var _offset: float = 2.0
var _wheel_h: float = 3.9
var _speed: float = 3.0
var _spacing: float = 12.0
var _seats: int = 2
## Améliorations de la remontée (Lift.look(), étape 8) : largeur des sièges et emprise des gares.
var _seat_w: float = 1.0
var _station_k: float = 1.0
var _phase: float = 0.0
var _dir: Vector3 = Vector3.FORWARD     ## horizontal, aval → amont
var _right: Vector3 = Vector3.RIGHT     ## côté de la ligne montante
var _wheel_centers: PackedVector3Array = PackedVector3Array()
var _station_raise: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])  ## hauteur du socle de chaque gare (m)
var _loop: PackedVector3Array = PackedVector3Array()
var _tangent: PackedVector3Array = PackedVector3Array()   ## direction horizontale du segment [i-1, i]
var _cum: PackedFloat32Array = PackedFloat32Array()
var _loop_len: float = 0.0
var _s_up0: float = 0.0     ## début de la montée (sortie de la poulie aval)
var _s_up1: float = 0.0     ## fin de la montée (entrée poulie amont)
var _s_top1: float = 0.0    ## fin du demi-tour amont
var _profile: PackedFloat32Array = PackedFloat32Array()   ## sol sous la ligne montante
var _profile_origin: Vector3 = Vector3.ZERO
var _profile_len: float = 0.0
var _carrier_buf: PackedFloat32Array = PackedFloat32Array()
var _skier_buf: PackedFloat32Array = PackedFloat32Array()

static var _parts: Dictionary = {}
static var _meshes: Dictionary = {}
static var _mat_solid: ShaderMaterial
static var _mat_carrier: ShaderMaterial
static var _mat_skier: ShaderMaterial
static var _ghosts: Dictionary = {}


## Accumulateur de maillage non indexé (pièces pré-calculées recopiées avec une transformation).
class Acc:
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var c: PackedColorArray = PackedColorArray()
	var uv: PackedVector2Array = PackedVector2Array()

	func add(part: Array, xf: Transform3D) -> void:
		v.append_array(xf * (part[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		n.append_array(Transform3D(xf.basis, Vector3.ZERO) * (part[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		c.append_array(part[Mesh.ARRAY_COLOR] as PackedColorArray)
		uv.append_array(part[Mesh.ARRAY_TEX_UV] as PackedVector2Array)

	func to_mesh(mat: Material) -> ArrayMesh:
		var m: ArrayMesh = ArrayMesh.new()
		if v.is_empty():
			return m
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(0, mat)
		return m


# ---------------------------------------------------------------------------------------------
# API du contrat
# ---------------------------------------------------------------------------------------------

func build(lift: Lift) -> void:
	lift_id = lift.id
	_kind = lift.kind
	_ensure_nodes()
	var sp: Dictionary = lift.spec()
	_offset = offset_of(_kind)
	_wheel_h = float(sp["station_h"])
	_seats = seats_of(_kind)
	_speed = lift.speed()
	# Améliorations (Lift.look) : télésiège 6 places plus large, gares agrandies.
	var look: Dictionary = lift.look()
	_seat_w = float(look.get("seat_scale", 1.0)) if _kind != Lift.Kind.CHAIR else (1.5 if int(look.get("seats", 4)) >= 6 else 1.0)
	_station_k = float(look.get("station_scale", 1.0))
	if _kind == Lift.Kind.CHAIR and int(look.get("seats", 4)) >= 6:
		_seats = 6
	var h: float = float(sp["cable_h"])
	var flat: Vector3 = Vector3(lift.top.x - lift.bottom.x, 0.0, lift.top.z - lift.bottom.z)
	_dir = flat.normalized() if flat.length() > 0.5 else Vector3.FORWARD
	_right = _dir.cross(Vector3.UP)
	# Gare surélevée sur un socle si le relief autour de la poulie dépasse le sol de la gare
	# (sinon les sièges passent sous la neige pendant le demi-tour, surtout derrière la gare amont).
	_station_raise = PackedFloat32Array([_raise_needed(lift.bottom), _raise_needed(lift.top)])
	_wheel_centers = PackedVector3Array([lift.bottom + Vector3.UP * (_wheel_h + _station_raise[0]),
			lift.top + Vector3.UP * (_wheel_h + _station_raise[1])])
	_build_profile(lift)
	_build_loop(lift)
	_build_static(lift, h)
	_build_cable()
	# Agrès et skieurs : MultiMesh redimensionnés seulement si le nombre change.
	carrier_count = lift.carrier_count()
	_spacing = _loop_len / float(carrier_count)
	var cm: MultiMesh = _carrier_mmi.multimesh
	if cm.mesh != _carrier_mesh(_kind, far_view) or cm.instance_count != carrier_count:
		cm.instance_count = 0
		cm.mesh = _carrier_mesh(_kind, far_view)
		cm.instance_count = carrier_count
	var skm: MultiMesh = _skier_mmi.multimesh
	var max_riders: int = carrier_count * _seats if draws_riders(_kind) else 0
	if skm.mesh != _skier_mesh(_kind, far_view) or skm.instance_count != max_riders:
		skm.instance_count = 0
		skm.mesh = _skier_mesh(_kind, far_view)
		skm.instance_count = max_riders
	_carrier_buf.resize(carrier_count * STRIDE)
	_skier_buf.resize(max_riders * STRIDE)
	var wm: MultiMesh = _wheel_mmi.multimesh
	if wm.mesh != _wheel_mesh(_kind):
		wm.instance_count = 0
		wm.mesh = _wheel_mesh(_kind)
		wm.instance_count = 2
	carrier_triangles = _tri_count(_carrier_mesh(_kind))
	skier_triangles = _tri_count(_skier_mesh(_kind))
	# Boîte englobante fixe : évite tout recalcul d'AABB quand les tampons changent à chaque image.
	var box: AABB = AABB(_loop[0], Vector3.ZERO)
	for p: Vector3 in _loop:
		box = box.expand(p)
	box = box.grow(6.0)
	box.position.y -= h
	box.size.y += h
	_carrier_mmi.custom_aabb = box
	_skier_mmi.custom_aabb = box
	_wheel_mmi.custom_aabb = box
	_built = true
	_apply_mode()
	_update_dynamic()


## Écart (m) entre l'axe de la ligne et chaque voie du câble (= rayon de la poulie).
static func offset_of(kind: int) -> float:
	match kind:
		Lift.Kind.CHAIR:
			return 3.0
		Lift.Kind.CARPET:
			return 0.7
		Lift.Kind.GONDOLA:
			return 3.4
		Lift.Kind.CABLE_CAR:
			return 4.5
	return 2.0


## Places par agrès (occupation affichée).
static func seats_of(kind: int) -> int:
	match kind:
		Lift.Kind.CHAIR:
			return 4
		Lift.Kind.CARPET:
			return 1
		Lift.Kind.GONDOLA:
			return 8
		Lift.Kind.CABLE_CAR:
			return 60
	return 2


## Skieurs dessinés un par un (téléski, télésiège, tapis) ; dans les cabines, on ne les voit pas.
static func draws_riders(kind: int) -> bool:
	return kind == Lift.Kind.TBAR or kind == Lift.Kind.CHAIR or kind == Lift.Kind.CARPET


## Remontée suspendue à un câble au-dessus du sol (couloir au sol en aperçu seulement).
static func is_aerial(kind: int) -> bool:
	return kind == Lift.Kind.CHAIR or kind == Lift.Kind.GONDOLA or kind == Lift.Kind.CABLE_CAR


func set_preview(valid: bool) -> void:
	_committed = false
	_preview_valid = valid
	_apply_mode()


func commit() -> void:
	_committed = true
	_apply_mode()
	_update_dynamic()


## Lueur des fenêtres des cabanes (0 = jour, 1 = nuit). Partagée par toutes les remontées.
func set_window_glow(t: float) -> void:
	_solid_material().set_shader_parameter("glow", lerpf(0.3, 2.6, clampf(t, 0.0, 1.0)))


## Triangles dessinés par cette remontée dans l'état courant (hors ombres).
func triangle_count() -> int:
	return static_triangles + cable_triangles + carrier_count * carrier_triangles + riders_visible * skier_triangles


func _process(delta: float) -> void:
	if not _built or not _committed or time_scale <= 0.0:
		return
	_phase += delta * time_scale * _speed
	# Garde la phase bornée sans casser la suite des tours (occupation déterministe par tour).
	if _phase > _loop_len * 4096.0:
		_phase -= _loop_len * 4096.0
	_update_dynamic()


# ---------------------------------------------------------------------------------------------
# Construction
# ---------------------------------------------------------------------------------------------

func _ensure_nodes() -> void:
	if _static_mi != null:
		return
	_static_mi = MeshInstance3D.new()
	_static_mi.name = "Structure"
	add_child(_static_mi)
	_cable_mi = MeshInstance3D.new()
	_cable_mi.name = "Cable"
	add_child(_cable_mi)
	_wheel_mmi = _new_mmi("Bullwheels")
	_carrier_mmi = _new_mmi("Carriers")
	_skier_mmi = _new_mmi("Skiers")


func _new_mmi(node_name: String) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true  # requis en Compatibility, sinon COLOR arrive à zéro
	mm.use_custom_data = true
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	add_child(mmi)
	return mmi


func _apply_mode() -> void:
	if _static_mi == null:
		return
	# Le couloir au sol du télésiège n'existe qu'en aperçu : on reconstruit le câble au changement.
	if _built and heightfield != null and is_aerial(_kind) and _cable_has_corridor == _committed:
		_build_cable()
	var ghost: Material = null
	if not _committed:
		ghost = _ghost_material(_preview_valid)
	for gi: GeometryInstance3D in [_static_mi, _wheel_mmi]:
		gi.material_override = ghost
	_cable_mi.material_override = null if _committed else _ghost_material(_preview_valid, true)
	var on: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var off: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_static_mi.cast_shadow = on if _committed else off
	_wheel_mmi.cast_shadow = off   # poulies dans l'ombre de la gare : leur ombre propre ne se voit pas
	_cable_mi.cast_shadow = off
	_cable_mi.visible = not (far_view and _committed)
	_carrier_mmi.cast_shadow = off
	_skier_mmi.cast_shadow = off
	# Aperçu : ni agrès ni skieurs (lecture claire du tracé, pas d'animation).
	# Estompée (une autre chaîne est mise en avant) : agrès et skieurs masqués, la ligne reste.
	_carrier_mmi.visible = _committed and _focus >= 0
	_skier_mmi.visible = _committed and _focus >= 0


## Mise en avant d'une chaîne (toucher une remontée ou une piste) : 1 = en avant, -1 = estompée, 0 = normale.
## La ligne lisible à tout zoom et les étiquettes sont dans SkiOverlay.
func set_focus(state: int) -> void:
	_focus = clampi(state, -1, 1)
	_apply_mode()


## Profil du sol sous la ligne montante (décalée sur le côté), pour poser skieurs et trace.
func _build_profile(lift: Lift) -> void:
	_profile_origin = lift.bottom + _right * _offset
	var flat: Vector3 = Vector3(lift.top.x - lift.bottom.x, 0.0, lift.top.z - lift.bottom.z)
	_profile_len = flat.length()
	var n: int = maxi(2, int(ceil(_profile_len / PROFILE_STEP)) + 1)
	_profile.resize(n)
	if heightfield != null:
		for i: int in n:
			var p: Vector3 = _profile_origin + _dir * minf(float(i) * PROFILE_STEP, _profile_len)
			_profile[i] = VillageView.ground_height(heightfield, p.x, p.z)
		return
	# Sans relief : interpolation entre les pieds (gare aval, pylônes, gare amont).
	var feet: PackedVector3Array = PackedVector3Array([lift.bottom])
	feet.append_array(lift.pylons)
	feet.append(lift.top)
	var k: int = 1
	for i: int in n:
		var d: float = minf(float(i) * PROFILE_STEP, _profile_len)
		while k < feet.size() - 1 and _along(feet[k]) < d:
			k += 1
		var d0: float = _along(feet[k - 1])
		var d1: float = _along(feet[k])
		_profile[i] = lerpf(feet[k - 1].y, feet[k].y, clampf((d - d0) / maxf(d1 - d0, 0.01), 0.0, 1.0))


func _along(p: Vector3) -> float:
	return (p - _profile_origin).dot(_dir)


## Sol sous un point de la ligne montante, et pente locale (dy/dx le long de la ligne).
func _ground(p: Vector3) -> Vector2:
	var f: float = clampf(_along(p) / PROFILE_STEP, 0.0, float(_profile.size() - 1) - 0.001)
	var i: int = int(f)
	var y0: float = _profile[i]
	var y1: float = _profile[i + 1]
	return Vector2(lerpf(y0, y1, f - float(i)), (y1 - y0) / PROFILE_STEP)


## Boucle fermée du câble : demi-tour aval → montée → demi-tour amont → descente.
func _build_loop(lift: Lift) -> void:
	var cb: Vector3 = _wheel_centers[0]
	var ct: Vector3 = _wheel_centers[1]
	var r: float = _offset
	_loop = PackedVector3Array()
	for k: int in ARC_SEGS:
		var a: float = PI * float(k) / float(ARC_SEGS)
		_loop.append(cb + (-_right * cos(a) - _dir * sin(a)) * r)
	var i_up0: int = _loop.size()
	var supports: PackedVector3Array = PackedVector3Array([cb])
	for i: int in range(1, lift.cable.size() - 1):
		supports.append(lift.cable[i])
	supports.append(ct)
	_append_spans(supports, _right * r)
	var i_up1: int = _loop.size() - 1
	for k: int in range(1, ARC_SEGS):
		var a: float = PI * float(k) / float(ARC_SEGS)
		_loop.append(ct + (_right * cos(a) + _dir * sin(a)) * r)
	var i_top1: int = _loop.size()
	supports.reverse()
	_append_spans(supports, -_right * r)
	_loop.append(_loop[0])
	_cum.resize(_loop.size())
	_tangent.resize(_loop.size())
	_cum[0] = 0.0
	var total: float = 0.0
	for i: int in range(1, _loop.size()):
		var seg: Vector3 = _loop[i] - _loop[i - 1]
		total += seg.length()
		_cum[i] = total
		var hz: Vector3 = Vector3(seg.x, 0.0, seg.z)
		_tangent[i] = hz.normalized() if hz.length_squared() > 1e-6 else _dir
	_tangent[0] = _tangent[1]
	_loop_len = maxf(total, 1.0)
	_s_up0 = _cum[i_up0]
	_s_up1 = _cum[i_up1]
	_s_top1 = _cum[i_top1]


## Ajoute les appuis (décalés latéralement de `lateral`) et les points de chaînette simplifiée.
func _append_spans(supports: PackedVector3Array, lateral: Vector3) -> void:
	for i: int in supports.size():
		var a: Vector3 = supports[i] + lateral
		_loop.append(a)
		if i == supports.size() - 1:
			break
		var b: Vector3 = supports[i + 1] + lateral
		var span: float = Vector2(b.x - a.x, b.z - a.z).length()
		var sag: float = span * SAG_RATIO
		for j: int in range(1, SAG_SUBDIV):
			var t: float = float(j) / float(SAG_SUBDIV)
			_loop.append(a.lerp(b, t) - Vector3.UP * (sag * 4.0 * t * (1.0 - t)))


## Surélévation nécessaire d'une gare : le relief sous le demi-tour de la poulie (et le couloir
## d'embarquement) ne doit pas dépasser le sol de la gare, sous les agrès qui pendent.
func _raise_needed(station: Vector3) -> float:
	if heightfield == null or _kind == Lift.Kind.CARPET:
		return 0.0
	var worst: float = 0.0
	var r: float = _offset + 1.5
	for i: int in 16:
		var a: float = TAU * float(i) / 16.0
		for rr: float in [r * 0.5, r]:
			var p: Vector3 = station + Vector3(cos(a), 0.0, sin(a)) * rr
			worst = maxf(worst, heightfield.height_at(p.x, p.z) - station.y)
	return worst + (0.3 if worst > 0.0 else 0.0)


## Gares et pylônes : pièces pré-calculées en repère local, recopiées et fusionnées.
func _build_static(lift: Lift, h: float) -> void:
	var acc: Acc = Acc.new()
	# Repère de gare : -Z vers la ligne, +X du côté de la montée à la gare aval.
	var b_bottom: Basis = Basis(_right, Vector3.UP, -_dir)
	var b_top: Basis = Basis(-_right, Vector3.UP, _dir)
	var st_b: Vector3 = lift.bottom + Vector3.UP * _station_raise[0]
	var st_t: Vector3 = lift.top + Vector3.UP * _station_raise[1]
	var sk: Basis = Basis.from_scale(Vector3(_station_k, 1.0, _station_k))   # gares agrandies (améliorations)
	acc.add(_part("station_%d_%d" % [_kind, 1]), Transform3D(b_bottom * sk, st_b))
	acc.add(_part("station_%d_%d" % [_kind, -1]), Transform3D(b_top * sk, st_t))
	# Socles en béton sous les gares surélevées (de 1 m sous le sol jusqu'au plancher).
	var r: float = _offset * 2.0 + 3.0
	for i: int in 2:
		if _station_raise[i] > 0.05:
			var base: Vector3 = (lift.bottom if i == 0 else lift.top) - Vector3.UP
			var bb: Basis = (b_bottom if i == 0 else b_top).scaled(Vector3(r, _station_raise[i] + 1.0, r))
			acc.add(_part("plinth_0"), Transform3D(bb, base))
	var mast: Array = _part("pylon_%d" % _kind)
	var bal: Array = _part("balancier_%d" % _kind)
	for i: int in lift.pylons.size():
		var foot: Vector3 = lift.pylons[i]
		# Hauteur propre à chaque pylône (garde au sol constante) : fût étiré, balancier au sommet.
		var ph: float = lift.pylon_heights[i] if i < lift.pylon_heights.size() else h
		acc.add(mast, Transform3D(b_bottom * Basis.from_scale(Vector3(1.0, ph / h, 1.0)), foot))
		# Balanciers inclinés selon la pente moyenne du câble au passage du pylône.
		var prev: Vector3 = lift.cable[i]
		var next: Vector3 = lift.cable[i + 2]
		var run: float = Vector2(next.x - prev.x, next.z - prev.z).length()
		var pitch: float = atan2(next.y - prev.y, maxf(run, 0.01))
		acc.add(bal, Transform3D(b_bottom * Basis(Vector3.RIGHT, pitch), foot + Vector3.UP * ph))
	static_triangles = acc.v.size() / 3
	_static_mi.mesh = acc.to_mesh(_solid_material())


## Câble : tube à 3 pans lissé sur toute la boucle ; trace damée au sol pour le téléski.
func _build_cable() -> void:
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var idx: PackedInt32Array = PackedInt32Array()
	var n: int = _loop.size() - 1   # le dernier point referme la boucle sur le premier
	var dirs: Array[Vector3] = [Vector3.UP, Vector3(0.866, -0.5, 0.0), Vector3(-0.866, -0.5, 0.0)]
	if _kind == Lift.Kind.CARPET:
		n = 0  # pas de câble : la bande est posée au sol (plus bas)
	for i: int in n:
		var t: Vector3 = (_loop[(i + 1) % n] - _loop[(i - 1 + n) % n]).normalized()
		var side: Vector3 = t.cross(Vector3.UP).normalized()
		if side.length_squared() < 0.5:
			side = _right
		var up: Vector3 = side.cross(t).normalized()
		for d: Vector3 in dirs:
			var off: Vector3 = side * d.x + up * d.y
			verts.append(_loop[i] + off * CABLE_R)
			norms.append(off)
	for i: int in n:
		var j: int = (i + 1) % n
		for k: int in 3:
			var k2: int = (k + 1) % 3
			var a: int = i * 3 + k
			var b: int = i * 3 + k2
			var c: int = j * 3 + k
			var d: int = j * 3 + k2
			idx.append_array(PackedInt32Array([a, c, b, b, c, d]))
	var cols: PackedColorArray = PackedColorArray()
	cols.resize(verts.size())
	cols.fill(CABLE_COL)
	var uvs: PackedVector2Array = PackedVector2Array()
	uvs.resize(verts.size())
	uvs.fill(Vector2(0.0, KIND_METAL))
	# Trace du téléski : ruban de neige tassée sous la ligne montante (seulement si le relief est connu).
	# En aperçu, le télésiège a aussi ce couloir au sol : il rend le tracé lisible de loin.
	_cable_has_corridor = heightfield != null and _profile.size() > 1 and (_kind == Lift.Kind.TBAR or not _committed)
	if _kind == Lift.Kind.CARPET and _profile.size() > 1:
		# Tapis : bande sombre entre deux rebords clairs, posée sur le relief le long de la ligne.
		_cable_has_corridor = false
		var lanes: Array[Array] = [[-0.62, 0.62, 0.16, BELT_COL], [-0.95, -0.62, 0.34, TRACE_COL], [0.62, 0.95, 0.34, TRACE_COL]]
		for lane: Array in lanes:
			var base0: int = verts.size()
			for i: int in _profile.size():
				var p: Vector3 = _profile_origin + _dir * minf(float(i) * PROFILE_STEP, _profile_len)
				for lat: float in [float(lane[0]), float(lane[1])]:
					var q: Vector3 = p + _right * lat
					verts.append(Vector3(q.x, VillageView.ground_height(heightfield, q.x, q.z) + float(lane[2]), q.z))
					norms.append(Vector3.UP)
					cols.append(lane[3] as Color)
					uvs.append(Vector2.ZERO)
			for i: int in _profile.size() - 1:
				var a: int = base0 + i * 2
				idx.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	if _cable_has_corridor:
		var base: int = verts.size()
		var half_w: float = 0.85
		for i: int in _profile.size():
			var p: Vector3 = _profile_origin + _dir * minf(float(i) * PROFILE_STEP, _profile_len)
			for s: float in [-1.0, 1.0]:
				var q: Vector3 = p + _right * (s * half_w)
				verts.append(Vector3(q.x, VillageView.ground_height(heightfield, q.x, q.z) + 0.12, q.z))
				norms.append(Vector3.UP)
				cols.append(TRACE_COL)
				uvs.append(Vector2.ZERO)
		for i: int in _profile.size() - 1:
			var a: int = base + i * 2
			# Face visible vers le haut (même convention d'ordre que MeshKit.tri).
			idx.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, _solid_material())
	_cable_mi.mesh = m
	cable_triangles = idx.size() / 3


# ---------------------------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------------------------

func _update_dynamic() -> void:
	if not _built:
		return
	# Poulies : la jante avance à la vitesse du câble (rotation anti-horaire vue du dessus).
	var ang: float = fmod(_phase / _offset, TAU)
	var wm: MultiMesh = _wheel_mmi.multimesh
	for i: int in 2:
		wm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, ang + float(i) * 0.7), _wheel_centers[i]))
		wm.set_instance_color(i, Color.WHITE)
	if not _committed:
		return
	if _kind == Lift.Kind.CABLE_CAR:
		_update_tram()
		return
	var tbar: bool = _kind == Lift.Kind.TBAR
	var carpet: bool = _kind == Lift.Kind.CARPET
	var riders_on: bool = draws_riders(_kind)
	var riders: int = 0
	var cb: PackedFloat32Array = _carrier_buf
	var sb: PackedFloat32Array = _skier_buf
	var last: int = _cum.size() - 1
	for i: int in carrier_count:
		var s_abs: float = _phase + float(i) * _spacing
		var lap: int = int(floor(s_abs / _loop_len))
		var s: float = s_abs - float(lap) * _loop_len
		var k: int = clampi(_cum.bsearch(s), 1, last)
		var s0: float = _cum[k - 1]
		var p: Vector3 = _loop[k - 1].lerp(_loop[k], clampf((s - s0) / maxf(_cum[k] - s0, 1e-4), 0.0, 1.0))
		var fwd: Vector3 = _tangent[k]
		var x: Vector3 = fwd.cross(Vector3.UP)
		var o: int = i * STRIDE
		var ext: float = 0.0
		var tilt: float = 0.0
		var up_line: bool = s >= _s_up0 and s <= _s_up1
		if carpet:
			# Lattes de la bande : au sol sur la montée, cachées sous la neige au retour.
			p.y = _ground(p).x + (0.2 if up_line else -1.2)
		# Occupation déterministe : dépend de l'agrès, du tour et de la remontée (constante de
		# l'embarquement jusqu'au demi-tour amont, car le tour change au point s = 0, sur la poulie aval).
		var mask: int = 0
		if s < _s_top1 and riders_on:
			var hsh: int = SimRng.hash2(i, lap, lift_id * 7919 + 13)
			var u: float = float(hsh & 0xFFFF) / 65535.0
			if occupancy >= 0.0:
				# Remplissage piloté : en moyenne occupancy × places, réparti au hasard (déterministe).
				var occ_s: int = clampi(int(floor(occupancy * float(_seats) + u)), 0, _seats)
				if carpet:
					mask = 1 if occ_s >= 1 else 0
				elif tbar:
					mask = 3 if occ_s == 2 else ((1 << ((hsh >> 16) & 1)) if occ_s == 1 else 0)
				else:
					mask = _seat_mask(mini(occ_s, 4), (hsh >> 16) & 7) | ((1 << (occ_s - 4)) - 1 << 4 if occ_s > 4 else 0)
			elif carpet:
				mask = 1 if u < 0.4 else 0
			elif tbar:
				var occ_t: int = 0 if u < 0.3 else (1 if u < 0.74 else 2)
				mask = 3 if occ_t == 2 else ((1 << ((hsh >> 16) & 1)) if occ_t == 1 else 0)
			else:
				var occ_c: int = 0 if u < 0.25 else (1 if u < 0.5 else (2 if u < 0.75 else (3 if u < 0.9 else 4)))
				mask = _seat_mask(occ_c, (hsh >> 16) & 7)
		if tbar and mask != 0:
			# Perche : se déroule sur la poulie aval quand un skieur la prend, se replie au sommet.
			var f: float = 0.0
			if s < _s_up0:
				f = clampf((s / maxf(_s_up0, 0.01) - 0.5) * 2.0, 0.0, 1.0)
			elif s <= _s_up1 - 6.0:
				f = 1.0
			else:
				# Lâchée 6 m avant la poulie amont : la perche remonte jusqu'à la fin du demi-tour.
				f = 1.0 - (s - _s_up1 + 6.0) / maxf(_s_top1 - _s_up1 + 6.0, 0.01)
			if f > 0.0:
				var g: float = _ground(p).x
				var full: float = maxf(p.y - TBAR_BASE - TBAR_HIP - g, 0.0)
				tilt = full * 0.32 * f
				# Le bas de perche recule : on reprend le sol à cet endroit.
				g = _ground(p - fwd * tilt).x
				full = maxf(p.y - TBAR_BASE - TBAR_HIP - g, 0.0)
				ext = full * f
		_write_row(cb, o, x * _seat_w, Vector3.UP, -fwd, p)
		cb[o + 12] = 1.0
		cb[o + 13] = 1.0
		cb[o + 14] = 1.0
		cb[o + 15] = 1.0
		cb[o + 16] = ext
		cb[o + 17] = tilt
		cb[o + 18] = 0.0
		cb[o + 19] = 0.0
		if mask == 0 or not up_line or (tbar and s > _s_up1 - 6.0):
			continue
		var base: Transform3D
		if carpet:
			var gs2: Vector2 = _ground(p)
			base = Transform3D(Basis(x, Vector3.UP, -fwd) * Basis(Vector3.RIGHT, atan(gs2.y)), p + Vector3.UP * 0.02)
		elif tbar:
			var foot: Vector3 = p - fwd * (tilt - 0.25)
			var gs: Vector2 = _ground(foot)
			foot.y = gs.x + 0.1  # au-dessus de la trace damée (+0,12 m)
			var pitch: float = atan(gs.y)
			base = Transform3D(Basis(x, Vector3.UP, -fwd) * Basis(Vector3.RIGHT, pitch * 0.85), foot)
		else:
			base = Transform3D(Basis(x, Vector3.UP, -fwd), p)
		for seat: int in _seats:
			if (mask >> seat) & 1 == 0:
				continue
			var local: Vector3
			if carpet:
				local = Vector3.ZERO
			elif tbar:
				local = Vector3(-0.42 if seat == 0 else 0.42, 0.0, 0.0)
			else:
				local = Vector3((float(seat) - float(_seats - 1) * 0.5) * SEAT_PITCH * (_seat_w * 4.0 / float(_seats) if _seats > 4 else 1.0), -SEAT_DROP + 0.02, 0.06)
			var at: Vector3 = base * local
			var bb: Basis = base.basis
			var so: int = riders * STRIDE
			_write_row(sb, so, bb.x, bb.y, bb.z, at)
			var ch: int = SimRng.hash2(i * 4 + seat, lap, 31 + lift_id)
			var jacket: Color = JACKETS[(ch & 0xFFFF) % JACKETS.size()]
			sb[so + 12] = 1.0
			sb[so + 13] = 1.0
			sb[so + 14] = 1.0
			sb[so + 15] = 1.0
			sb[so + 16] = jacket.r
			sb[so + 17] = jacket.g
			sb[so + 18] = jacket.b
			sb[so + 19] = float((ch >> 16) % 3) * 0.5
			riders += 1
	_carrier_buf = cb
	_skier_buf = sb
	_carrier_mmi.multimesh.buffer = cb
	var skm: MultiMesh = _skier_mmi.multimesh
	if skm.instance_count > 0:
		skm.buffer = sb
		skm.visible_instance_count = riders
	riders_visible = riders


## Téléphérique : deux cabines en va-et-vient sur les deux voies (l'une monte quand l'autre descend),
## arrêt en gare puis départ et arrivée en douceur.
func _update_tram() -> void:
	var up_len: float = maxf(_s_up1 - _s_up0, 1.0)
	var cycle: float = 2.0 * (up_len + TRAM_DWELL)
	var q: float = fposmod(_phase, cycle)
	var t: float = 0.0
	if q < TRAM_DWELL:
		t = 0.0
	elif q < TRAM_DWELL + up_len:
		t = (q - TRAM_DWELL) / up_len
	elif q < 2.0 * TRAM_DWELL + up_len:
		t = 1.0
	else:
		t = 1.0 - (q - 2.0 * TRAM_DWELL - up_len) / up_len
	t = smoothstep(0.0, 1.0, t)
	var cb: PackedFloat32Array = _carrier_buf
	var last: int = _cum.size() - 1
	for i: int in mini(carrier_count, 2):
		var s: float = lerpf(_s_up0, _s_up1, t) if i == 0 else lerpf(_s_top1, _cum[last], t)
		var k: int = clampi(_cum.bsearch(s), 1, last)
		var s0: float = _cum[k - 1]
		var p: Vector3 = _loop[k - 1].lerp(_loop[k], clampf((s - s0) / maxf(_cum[k] - s0, 1e-4), 0.0, 1.0))
		var fwd: Vector3 = _tangent[k]
		var o: int = i * STRIDE
		_write_row(cb, o, fwd.cross(Vector3.UP), Vector3.UP, -fwd, p)
		for j: int in range(12, 16):
			cb[o + j] = 1.0
		for j2: int in range(16, 20):
			cb[o + j2] = 0.0
	_carrier_buf = cb
	_carrier_mmi.multimesh.buffer = cb
	riders_visible = 0


## Nombre de places offertes sur la ligne montante (agrès en montée × places par agrès).
func up_line_places() -> int:
	if not _built or _loop_len <= 0.0:
		return 0
	return maxi(1, int(round(float(carrier_count) * (_s_up1 - _s_up0) / _loop_len)) * _seats)


## --- Caméra embarquée (étape 11) : lecture seule de la ligne montante, pour RideView. ---------------

## Abscisses (m de boucle) du début et de la fin de la montée.
func ride_span() -> Vector2:
	return Vector2(_s_up0, _s_up1)


## Avance des agrès (m de boucle) et écart entre deux agrès.
func ride_phase() -> float:
	return _phase


func ride_spacing() -> float:
	return _spacing


## Repère d'un agrès à l'abscisse `s` : origine sur le câble, x = droite de la marche, y = haut, -z = avant.
func ride_frame(s: float) -> Transform3D:
	if _cum.size() < 2:
		return Transform3D.IDENTITY
	var last: int = _cum.size() - 1
	var k: int = clampi(_cum.bsearch(s), 1, last)
	var s0: float = _cum[k - 1]
	var p: Vector3 = _loop[k - 1].lerp(_loop[k], clampf((s - s0) / maxf(_cum[k] - s0, 1e-4), 0.0, 1.0))
	var fwd: Vector3 = _tangent[k]
	return Transform3D(Basis(fwd.cross(Vector3.UP), Vector3.UP, -fwd), p)


## Masque les agrès animés (téléphérique : la cabine du joueur les remplace pendant la montée).
func set_carriers_visible(on: bool) -> void:
	if _carrier_mmi != null:
		_carrier_mmi.visible = on


## Places occupées sur un siège 4 places (bits 0..3), réparties de façon plausible.
static func _seat_mask(occ: int, variant: int) -> int:
	match occ:
		1:
			return 1 << (variant & 3)
		2:
			return [3, 12, 9, 6, 5, 10, 3, 12][variant]
		3:
			return [7, 14, 11, 13, 7, 14, 11, 13][variant]
		4:
			return 15
	return 0


## Ligne de MultiMesh (transform 3×4 en lignes) à l'offset o.
static func _write_row(buf: PackedFloat32Array, o: int, x: Vector3, y: Vector3, z: Vector3, p: Vector3) -> void:
	buf[o] = x.x
	buf[o + 1] = y.x
	buf[o + 2] = z.x
	buf[o + 3] = p.x
	buf[o + 4] = x.y
	buf[o + 5] = y.y
	buf[o + 6] = z.y
	buf[o + 7] = p.y
	buf[o + 8] = x.z
	buf[o + 9] = y.z
	buf[o + 10] = z.z
	buf[o + 11] = p.z


# ---------------------------------------------------------------------------------------------
# Matériaux (partagés entre toutes les remontées)
# ---------------------------------------------------------------------------------------------

static func _shader_mat(code: String) -> ShaderMaterial:
	var sh: Shader = Shader.new()
	sh.code = code
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = sh
	return m


static func _solid_material() -> ShaderMaterial:
	if _mat_solid == null:
		_mat_solid = _shader_mat(SHADER_SOLID)
	return _mat_solid


## Matériau fantôme : bleuté (valide) ou rouge (invalide) ; `thick` gonfle le câble.
static func _ghost_material(valid: bool, thick: bool = false) -> ShaderMaterial:
	var key: int = (1 if valid else 0) + (2 if thick else 0)
	if not _ghosts.has(key):
		var m: ShaderMaterial = _shader_mat(SHADER_GHOST)
		m.set_shader_parameter("tint", Color(0.25, 0.62, 1.0, 0.55) if valid else Color(1.0, 0.24, 0.2, 0.6))
		m.set_shader_parameter("inflate", 0.32 if thick else 0.0)
		_ghosts[key] = m
	return _ghosts[key]


static func _tri_count(m: ArrayMesh) -> int:
	return (m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


# ---------------------------------------------------------------------------------------------
# Pièces low-poly (construites une fois, en repère local)
# ---------------------------------------------------------------------------------------------

## Tableaux de surface d'une pièce statique (gare, pylône, balancier), mis en cache.
static func _part(key: String) -> Array:
	if _parts.has(key):
		return _parts[key]
	var k: MeshKit = MeshKit.new()
	var bits: PackedStringArray = key.split("_")
	var kind: int = int(bits[1])
	match bits[0]:
		"station":
			_emit_station(k, kind, int(bits[2]))
		"pylon":
			_emit_pylon(k, kind)
		"balancier":
			_emit_balancier(k, kind)
		"plinth":
			_obox(k, Vector3(0.0, 0.5, 0.0), Basis.IDENTITY, Vector3(0.5, 0.5, 0.5), CONCRETE)
	var arr: Array = k.commit().surface_get_arrays(0)
	_parts[key] = arr
	return arr


static func _wheel_mesh(kind: int) -> ArrayMesh:
	var key: String = "wheel_%d" % kind
	if not _meshes.has(key):
		var k: MeshKit = MeshKit.new()
		_emit_wheel(k, offset_of(kind))
		var m: ArrayMesh = k.commit()
		m.surface_set_material(0, _solid_material())
		_meshes[key] = m
	return _meshes[key]


## Vue lointaine (BuildController, caméra au-delà de ~700 m) : sièges et skieurs assis en version
## simplifiée (2-3 blocs, moins d'un pixel à l'écran), câble masqué (la ligne de SkiOverlay le recouvre) ;
## les poulies ne projettent jamais d'ombre.
static var far_view: bool = false


## Relit LiftView.far_view : bascule les maillages des sièges et des skieurs (proche / lointain).
func refresh_detail() -> void:
	if _carrier_mmi == null or not _built:
		return
	_carrier_mmi.multimesh.mesh = _carrier_mesh(_kind, far_view)
	# De loin, la ligne de SkiOverlay (≈ 3 px, pleine opacité au-delà de 380 m) recouvre le câble.
	_cable_mi.visible = not (far_view and _committed)
	if _skier_mmi.multimesh.instance_count > 0:
		_skier_mmi.multimesh.mesh = _skier_mesh(_kind, far_view)


static func _carrier_mesh(kind: int, far: bool = false) -> ArrayMesh:
	far = far and kind == Lift.Kind.CHAIR
	var key: String = "carrier_%d%s" % [kind, "_far" if far else ""]
	if not _meshes.has(key):
		var k: MeshKit = MeshKit.new()
		match kind:
			Lift.Kind.CHAIR when far:
				_emit_chair_far(k)
			Lift.Kind.CHAIR:
				_emit_chair(k)
			Lift.Kind.CARPET:
				# Latte de la bande transporteuse.
				_obox(k, Vector3(0.0, -0.02, 0.0), Basis.IDENTITY, Vector3(0.6, 0.03, 0.1), Color(0.26, 0.28, 0.31))
			Lift.Kind.GONDOLA:
				_emit_cabin(k, GONDOLA_DROP, Vector3(0.95, 1.15, 1.05), GONDOLA_COL)
			Lift.Kind.CABLE_CAR:
				_emit_cabin(k, TRAM_DROP, Vector3(2.0, 1.4, 3.2), Color(0.86, 0.20, 0.17))
			_:
				_emit_tbar(k)
		var arr: Array = k.commit().surface_get_arrays(0)
		if kind == Lift.Kind.TBAR:
			# Marque le bas de perche (UV.x = 1) : il s'allonge et recule dans le shader.
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			for i: int in vs.size():
				if vs[i].y < -1.1:
					uvs[i] = Vector2(1.0, uvs[i].y)
			arr[Mesh.ARRAY_TEX_UV] = uvs
		var m: ArrayMesh = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if _mat_carrier == null:
			_mat_carrier = _shader_mat(SHADER_CARRIER)
		m.surface_set_material(0, _mat_carrier)
		_meshes[key] = m
	return _meshes[key]


static func _skier_mesh(kind: int, far: bool = false) -> ArrayMesh:
	var key: String = "skier_%d%s" % [kind, "_far" if far else ""]
	if not _meshes.has(key):
		var k: MeshKit = MeshKit.new()
		if far:
			_emit_skier_far(k, kind == Lift.Kind.CHAIR)
		elif kind == Lift.Kind.CHAIR:
			_emit_seated_skier(k)
		else:
			_emit_standing_skier(k)  # téléski, tapis (les cabines n'en dessinent pas)
		var m: ArrayMesh = k.commit()
		if _mat_skier == null:
			_mat_skier = _shader_mat(SHADER_SKIER)
		m.surface_set_material(0, _mat_skier)
		_meshes[key] = m
	return _meshes[key]


## Boîte orientée de centre `c`, d'axes `b` (colonnes) et de demi-tailles `half`.
static func _obox(k: MeshKit, c: Vector3, b: Basis, half: Vector3, col: Color, kind: float = MeshKit.KIND_PLAIN, skip_bottom: bool = true) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(b, c)
	k.box(Vector3.ZERO, half, col, kind, skip_bottom)
	k.xform = saved


## Poutre de section rectangulaire (demi-côtés hw, hd) entre deux points.
static func _beam(k: MeshKit, a: Vector3, b: Vector3, hw: float, hd: float, col: Color, kind: float = MeshKit.KIND_PLAIN) -> void:
	var d: Vector3 = b - a
	var length: float = d.length()
	if length < 0.001:
		return
	var y: Vector3 = d / length
	var ref: Vector3 = Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x: Vector3 = ref.cross(y).normalized()
	var z: Vector3 = x.cross(y)
	_obox(k, (a + b) * 0.5, Basis(x, y, z), Vector3(hw, length * 0.5, hd), col, kind, true)


## Gare : massif béton, poteau et tête de poulie en acier, cabane d'exploitation en bois.
## Repère : origine au sol sous l'axe de la poulie, -Z vers la ligne, `side` = côté de la cabane.
static func _emit_station(k: MeshKit, kind: int, side: int) -> void:
	if kind == Lift.Kind.CARPET:
		_emit_carpet_station(k, side)
		return
	if kind == Lift.Kind.GONDOLA or kind == Lift.Kind.CABLE_CAR:
		_emit_terminal(k, kind, side)
		return
	var chair: bool = kind == Lift.Kind.CHAIR
	var r: float = 3.0 if chair else 2.0
	var wh: float = 3.6 if chair else 3.9
	var sd: float = float(side)
	if chair:
		# Massif central.
		_obox(k, Vector3(0.0, 0.25, 0.0), Basis.IDENTITY, Vector3(1.0, 0.4, 1.0), CONCRETE)
		_beam(k, Vector3(0.0, 0.5, 0.0), Vector3(0.0, wh - 0.25, 0.0), 0.42, 0.42, STEEL, KIND_METAL)
		# Portique arrière : deux jambes obliques vers la tête de poulie.
		for sx: float in [-1.0, 1.0]:
			_obox(k, Vector3(sx * 1.5, 0.1, r + 2.2), Basis.IDENTITY, Vector3(0.45, 0.35, 0.45), CONCRETE)
			_beam(k, Vector3(sx * 1.5, 0.3, r + 2.2), Vector3(sx * 0.55, wh + 0.5, 0.9), 0.16, 0.16, STEEL, KIND_METAL)
		# Tête de poulie (carter) au-dessus du moyeu, coiffée de neige, liseré couleur de la ligne.
		_obox(k, Vector3(0.0, wh + 0.55, 0.45), Basis.IDENTITY, Vector3(0.8, 0.42, 1.35), STEEL_DARK, KIND_METAL)
		_obox(k, Vector3(0.0, wh + 0.55, 0.45), Basis.IDENTITY, Vector3(0.83, 0.12, 1.38), ACCENT)
		_obox(k, Vector3(0.0, wh + 1.02, 0.45), Basis.IDENTITY, Vector3(0.76, 0.07, 1.3), SNOW, MeshKit.KIND_SNOW)
		_emit_drive_house(k, r)
		# Quai d'embarquement : dalle damée et ligne d'embarquement rouge sous la poulie (côté ligne).
		_obox(k, Vector3(0.0, 0.02, -r - 1.2), Basis.IDENTITY, Vector3(r + 0.8, 0.1, 1.6), Color(0.78, 0.76, 0.74))
		_obox(k, Vector3(0.0, 0.13, -r - 2.2), Basis.IDENTITY, Vector3(r + 0.6, 0.02, 0.12), ACCENT)
	else:
		_obox(k, Vector3(0.0, 0.2, 0.0), Basis.IDENTITY, Vector3(0.75, 0.35, 0.75), CONCRETE)
		_beam(k, Vector3(0.0, 0.4, 0.0), Vector3(0.0, wh - 0.2, 0.0), 0.3, 0.3, STEEL, KIND_METAL)
		_beam(k, Vector3(0.0, 0.3, r + 1.6), Vector3(0.0, wh - 0.6, 0.3), 0.13, 0.13, STEEL, KIND_METAL)
		_obox(k, Vector3(0.0, 0.1, r + 1.6), Basis.IDENTITY, Vector3(0.4, 0.3, 0.4), CONCRETE)
		# Petit carter au-dessus du moyeu.
		_obox(k, Vector3(0.0, wh + 0.32, 0.0), Basis.IDENTITY, Vector3(0.45, 0.22, 0.45), TBAR_COL * 0.9)
		_obox(k, Vector3(0.0, wh + 0.58, 0.0), Basis.IDENTITY, Vector3(0.42, 0.06, 0.42), SNOW, MeshKit.KIND_SNOW)
		# Tendeur : contrepoids béton suspendu derrière la poulie (gare de téléski).
		_obox(k, Vector3(0.0, 1.3, r + 1.6), Basis.IDENTITY, Vector3(0.45, 0.5, 0.35), CONCRETE * 0.9)
	# Cabane d'exploitation (style des chalets du village), façade tournée vers la ligne.
	var hut: Chalet = Chalet.new()
	hut.width = 5.0 if chair else 3.6
	hut.depth = 5.6 if chair else 3.8
	hut.base_h = 0.7 if chair else 0.5
	hut.floors = 1
	hut.pitch_deg = 28.0
	hut.overhang_eave = 0.55 if chair else 0.45
	hut.overhang_gable = 0.7 if chair else 0.5
	hut.foundation = 1.0
	hut.balcony = false
	hut.chimney_x = 0.4 * sd
	hut.seed_value = 4242 + kind * 17 + (1 if side > 0 else 0)
	var hx: float = sd * (r + (4.6 if chair else 3.3))
	hut.emit(k, Transform3D(Basis(Vector3.UP, PI), Vector3(hx, 0.3, 0.8 if chair else 0.6)))
	k.xform = Transform3D.IDENTITY
	# Barrières de bois délimitant le couloir de départ (sous la ligne, côté cabane).
	var lane_x: float = sd * r
	for e: float in [-1.0, 1.0]:
		var fx: float = lane_x + e * 1.25
		var z0: float = -(r + 0.6)
		var z1: float = -(r + 5.5)
		_beam(k, Vector3(fx, -0.4, z0), Vector3(fx, 1.0, z0), 0.07, 0.07, Chalet.WOOD_DARK)
		_beam(k, Vector3(fx, -0.4, z1), Vector3(fx, 1.0, z1), 0.07, 0.07, Chalet.WOOD_DARK)
		_obox(k, Vector3(fx, 0.95, (z0 + z1) * 0.5), Basis.IDENTITY, Vector3(0.06, 0.06, (z0 - z1) * 0.5), Color(0.62, 0.43, 0.27))
		_obox(k, Vector3(fx, 1.05, (z0 + z1) * 0.5), Basis.IDENTITY, Vector3(0.07, 0.04, (z0 - z1) * 0.5), SNOW, MeshKit.KIND_SNOW)


## Bâtiment de gare (télésiège) : salle des machines en retrait de la poulie, soubassement béton,
## bardage bois sombre, bandeau vitré, toit à un pan enneigé à liseré rouge. Repère de gare.
static func _emit_drive_house(k: MeshKit, r: float) -> void:
	var c: Vector3 = Vector3(0.0, 0.0, r + 4.9)
	var hx: float = 2.6
	var hz: float = 1.8
	var h0: float = 1.0
	var h1: float = 3.6
	_obox(k, c + Vector3(0.0, h0 * 0.5 - 0.3, 0.0), Basis.IDENTITY, Vector3(hx + 0.1, h0 * 0.5 + 0.3, hz + 0.1), CONCRETE)
	_obox(k, c + Vector3(0.0, (h0 + h1) * 0.5, 0.0), Basis.IDENTITY, Vector3(hx, (h1 - h0) * 0.5, hz), Chalet.WOOD_DARK)
	# Bandeau vitré tourné vers la poulie (le soir : fenêtres chaudes du poste de conduite).
	_obox(k, c + Vector3(0.0, h1 - 0.85, -hz - 0.02), Basis.IDENTITY, Vector3(hx - 0.5, 0.42, 0.03), Chalet.GLASS, MeshKit.KIND_GLOW)
	# Toit à un pan (bas vers l'arrière), débord, neige épaisse et rive rouge alpin.
	var y_hi: float = h1 + 0.9
	var y_lo: float = h1 + 0.1
	var a: Vector3 = c + Vector3(-hx - 0.5, y_hi, -hz - 0.7)
	var b: Vector3 = c + Vector3(hx + 0.5, y_hi, -hz - 0.7)
	var d2: Vector3 = c + Vector3(-hx - 0.5, y_lo, hz + 0.6)
	var e2: Vector3 = c + Vector3(hx + 0.5, y_lo, hz + 0.6)
	k.quad(a, b, e2, d2, Chalet.WOOD_DARK * 0.7, MeshKit.KIND_PLAIN, Vector3.DOWN)
	var t: Vector3 = Vector3(0.0, 0.35, 0.0)
	k.quad(a + t, b + t, e2 + t, d2 + t, SNOW, MeshKit.KIND_SNOW, Vector3.UP)
	k.quad(a, b, b + t, a + t, ACCENT, MeshKit.KIND_PLAIN, Vector3.FORWARD)
	k.quad(d2, e2, e2 + t, d2 + t, Chalet.WOOD_DARK, MeshKit.KIND_PLAIN, Vector3.BACK)
	k.quad(a, d2, d2 + t, a + t, Chalet.WOOD_DARK, MeshKit.KIND_PLAIN, Vector3.LEFT)
	k.quad(b, e2, e2 + t, b + t, Chalet.WOOD_DARK, MeshKit.KIND_PLAIN, Vector3.RIGHT)
	# Pignons (triangles entre le mur et la pente du toit).
	for sx: float in [-1.0, 1.0]:
		var p0: Vector3 = c + Vector3(sx * hx, h1, -hz)
		var p1: Vector3 = c + Vector3(sx * hx, h1, hz)
		var p2: Vector3 = c + Vector3(sx * hx, h1 + 0.8 - 0.1, -hz)
		k.tri(p0, p1, p2, Chalet.WOOD_DARK * 0.9, MeshKit.KIND_PLAIN, Vector3(sx, 0.0, 0.0))


## Pylône : semelle béton, fût conique gris-bleu, traverse enneigée. Origine au pied, -Z vers l'amont.
static func _emit_pylon(k: MeshKit, kind: int) -> void:
	if kind == Lift.Kind.CABLE_CAR:
		_emit_lattice_pylon(k)
		return
	var chair: bool = kind == Lift.Kind.CHAIR or kind == Lift.Kind.GONDOLA
	var h: float = float(Lift.SPECS[kind]["cable_h"])
	var off: float = offset_of(kind)
	var top: float = h - 0.75
	var big: float = 1.25 if kind == Lift.Kind.GONDOLA else 1.0
	_obox(k, Vector3(0.0, -0.2, 0.0), Basis.IDENTITY, Vector3(0.85, 0.6, 0.85) * big, CONCRETE)
	var segs: int = 6
	var r0: float = (0.36 if chair else 0.28) * big
	var r1: float = (0.22 if chair else 0.17) * big
	for i: int in segs:
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var p0: Vector3 = Vector3(cos(a0) * r0, 0.3, sin(a0) * r0)
		var p1: Vector3 = Vector3(cos(a1) * r0, 0.3, sin(a1) * r0)
		var q0: Vector3 = Vector3(cos(a0) * r1, top, sin(a0) * r1)
		var q1: Vector3 = Vector3(cos(a1) * r1, top, sin(a1) * r1)
		var out: Vector3 = Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		var col: Color = STEEL * (1.0 if i % 2 == 0 else 0.93)
		col.a = 1.0
		k.tri(p0, p1, q1, col, KIND_METAL, out)
		k.tri(p0, q1, q0, col, KIND_METAL, out)
	# Traverse (n'atteint pas l'aplomb du câble : les suspentes des agrès passent à l'extérieur).
	var hw: float = off - 0.35
	_obox(k, Vector3(0.0, top, 0.0), Basis.IDENTITY, Vector3(hw, 0.16, 0.18), STEEL_DARK, KIND_METAL)
	_obox(k, Vector3(0.0, top + 0.2, 0.0), Basis.IDENTITY, Vector3(hw - 0.05, 0.05, 0.16), SNOW, MeshKit.KIND_SNOW)
	# Jambes de force sous la traverse (silhouette en Y des pylônes réels).
	# (plats : faces avant et arrière seulement, 4 triangles par jambe).
	for sx: float in [-1.0, 1.0]:
		var j0: Vector3 = Vector3(sx * r1, top - 1.6, 0.0)
		var j1: Vector3 = Vector3(sx * hw * 0.8, top - 0.12, 0.0)
		var jw: Vector3 = Vector3(sx * 0.08, -0.08, 0.0)
		for jz: float in [-1.0, 1.0]:
			var dz: Vector3 = Vector3(0.0, 0.0, jz * 0.07)
			k.quad(j0 + dz, j1 + dz, j1 + jw + dz, j0 + jw + dz, STEEL_DARK, KIND_METAL, Vector3(0.0, 0.0, jz))
	# Chapeau du fût, bague rouge alpin (repère de ligne, lisible de haut).
	_obox(k, Vector3(0.0, top + 0.45, 0.0), Basis.IDENTITY, Vector3(0.22, 0.25, 0.22), STEEL_DARK, KIND_METAL)
	_obox(k, Vector3(0.0, top - 0.55, 0.0), Basis.IDENTITY, Vector3(r1 + 0.05, 0.16, r1 + 0.05), ACCENT)


## Balanciers (trains de galets) des deux voies ; origine au point d'appui du câble sur l'axe.
static func _emit_balancier(k: MeshKit, kind: int) -> void:
	var chair: bool = kind != Lift.Kind.TBAR
	var off: float = offset_of(kind)
	var half_len: float = 2.2 if kind == Lift.Kind.CABLE_CAR else (1.6 if chair else 1.1)
	for s: float in [-1.0, 1.0]:
		var x: float = s * off
		# Console reliant la traverse au balancier.
		_obox(k, Vector3(x - s * 0.25, -0.62, 0.0), Basis.IDENTITY, Vector3(0.3, 0.1, 0.12), STEEL_DARK, KIND_METAL)
		_obox(k, Vector3(x, -0.42, 0.0), Basis.IDENTITY, Vector3(0.08, 0.1, half_len), STEEL_DARK, KIND_METAL)
		for z: float in [-half_len * 0.7, half_len * 0.7]:
			_obox(k, Vector3(x, -0.17, z), Basis.IDENTITY, Vector3(0.07, 0.17, 0.19), RUBBER)


## Grande poulie horizontale : jante (gorge sombre), 4 rayons, moyeu. Origine au moyeu.
static func _emit_wheel(k: MeshKit, r: float) -> void:
	var segs: int = 16
	var w: float = 0.26
	var hh: float = 0.16
	for i: int in segs:
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var d0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var d1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
		var top_col: Color = ACCENT if i % 4 == 0 else STEEL
		var o0: Vector3 = d0 * r
		var o1: Vector3 = d1 * r
		var i0: Vector3 = d0 * (r - w)
		var i1: Vector3 = d1 * (r - w)
		var up: Vector3 = Vector3(0.0, hh, 0.0)
		k.quad(i0 + up, o0 + up, o1 + up, i1 + up, top_col, KIND_METAL, Vector3.UP)
		k.quad(o0 + up, o0 - up, o1 - up, o1 + up, CABLE_COL, KIND_METAL, (d0 + d1) * 0.5)
		k.quad(i0 + up, i0 - up, i1 - up, i1 + up, STEEL_DARK, KIND_METAL, -(d0 + d1) * 0.5)
	for i: int in 4:
		var a: float = TAU * float(i) / 4.0 + PI / 16.0
		var d: Vector3 = Vector3(cos(a), 0.0, sin(a))
		_beam(k, d * 0.3, d * (r - w * 0.6), 0.08, 0.08, STEEL_DARK, KIND_METAL)
	_obox(k, Vector3.ZERO, Basis.IDENTITY, Vector3(0.36, 0.22, 0.36), ACCENT)


## Perche de téléski : pince, enrouleur, tige et barre en T (bas marqué pour l'allongement).
static func _emit_tbar(k: MeshKit) -> void:
	_obox(k, Vector3(0.0, -0.02, 0.0), Basis.IDENTITY, Vector3(0.07, 0.1, 0.22), STEEL_DARK, KIND_METAL)
	_obox(k, Vector3(0.0, -0.36, 0.0), Basis.IDENTITY, Vector3(0.15, 0.24, 0.15), TBAR_COL * 0.85)
	_beam(k, Vector3(0.0, -0.6, 0.0), Vector3(0.0, -TBAR_BASE, 0.0), 0.055, 0.055, Color(0.75, 0.77, 0.8), KIND_METAL)
	_obox(k, Vector3(0.0, -TBAR_BASE - 0.02, 0.0), Basis.IDENTITY, Vector3(0.5, 0.06, 0.08), TBAR_COL, MeshKit.KIND_PLAIN, false)


## Siège 4 places : pince, suspente, dossier et assise couleur de la ligne, repose-pieds.
static func _emit_chair(k: MeshKit) -> void:
	var y: float = -SEAT_DROP
	var hw: float = SEAT_PITCH * 2.0 + 0.08
	_obox(k, Vector3(0.0, -0.02, 0.0), Basis.IDENTITY, Vector3(0.1, 0.12, 0.28), STEEL_DARK, KIND_METAL)
	_beam(k, Vector3(0.0, 0.0, 0.0), Vector3(0.0, y + 1.05, 0.42), 0.06, 0.06, STEEL, KIND_METAL)
	_obox(k, Vector3(0.0, y + 0.5, 0.4), Basis.IDENTITY, Vector3(hw, 0.36, 0.06), SEAT_COL)
	_obox(k, Vector3(0.0, y - 0.04, 0.08), Basis.IDENTITY, Vector3(hw, 0.08, 0.34), SEAT_COL * 0.92)
	# Repose-pieds : barre plate (dessus et face avant, 4 triangles).
	var f0: Vector3 = Vector3(-hw * 0.85, y - 0.68, -0.65)
	var f1: Vector3 = Vector3(hw * 0.85, y - 0.68, -0.65)
	var fd: Vector3 = Vector3(0.0, 0.0, 0.2)
	var fh: Vector3 = Vector3(0.0, -0.08, 0.0)
	k.quad(f0, f1, f1 + fd, f0 + fd, STEEL, KIND_METAL, Vector3.UP)
	k.quad(f0, f1, f1 + fh, f0 + fh, STEEL, KIND_METAL, Vector3.FORWARD)
	# Garde-corps relevé (barre frontale) : silhouette de télésiège lisible de haut.
	# Bande mince (dessus seulement : 2 triangles par siège).
	var b0: Vector3 = Vector3(-hw * 0.9, y + 1.05, -0.54)
	var b1: Vector3 = Vector3(hw * 0.9, y + 1.05, -0.54)
	var d: Vector3 = Vector3(0.0, 0.0, 0.08)
	k.quad(b0, b1, b1 + d, b0 + d, STEEL, KIND_METAL, Vector3.UP)
	# Accoudoirs latéraux (garde-corps du siège) : tube du dossier vers l'avant, face externe seule.
	for sx: float in [-1.0, 1.0]:
		var x: float = sx * (hw + 0.03)
		var a0: Vector3 = Vector3(x, y + 0.42, 0.44)
		var a1: Vector3 = Vector3(x, y + 0.42, -0.5)
		var th: Vector3 = Vector3(0.0, 0.07, 0.0)
		k.quad(a0, a1, a1 + th, a0 + th, STEEL, KIND_METAL, Vector3(sx, 0.0, 0.0))


## Siège vu de loin : suspente, dossier et assise (sans pince, repose-pieds ni garde-corps).
static func _emit_chair_far(k: MeshKit) -> void:
	var y: float = -SEAT_DROP
	var hw: float = SEAT_PITCH * 2.0 + 0.08
	_beam(k, Vector3(0.0, 0.0, 0.0), Vector3(0.0, y + 1.05, 0.42), 0.06, 0.06, STEEL, KIND_METAL)
	_obox(k, Vector3(0.0, y + 0.5, 0.4), Basis.IDENTITY, Vector3(hw, 0.36, 0.06), SEAT_COL)
	_obox(k, Vector3(0.0, y - 0.04, 0.08), Basis.IDENTITY, Vector3(hw, 0.08, 0.34), SEAT_COL * 0.92)


## Skieur vu de loin : veste teintée et tête casquée (2 blocs au lieu de 5).
static func _emit_skier_far(k: MeshKit, seated: bool) -> void:
	if seated:
		_obox(k, Vector3(0.0, 0.5, 0.1), Basis.IDENTITY, Vector3(0.21, 0.3, 0.14), Color.WHITE, MeshKit.KIND_TINT)
		_obox(k, Vector3(0.0, 0.98, 0.08), Basis.IDENTITY, Vector3(0.135, 0.15, 0.14), Color.WHITE, KIND_HELMET)
	else:
		_obox(k, Vector3(0.0, 0.46, 0.05), Basis(Vector3.RIGHT, 0.18), Vector3(0.15, 0.4, 0.12), PANTS)
		_obox(k, Vector3(0.0, 1.13, 0.1), Basis(Vector3.RIGHT, -0.12), Vector3(0.23, 0.32, 0.15), Color.WHITE, MeshKit.KIND_TINT)
		_obox(k, Vector3(0.0, 1.62, 0.07), Basis.IDENTITY, Vector3(0.135, 0.15, 0.14), Color.WHITE, KIND_HELMET)


## Skieur debout (téléski) : skis, jambes, veste teintée, tête et casque. Origine aux pieds, -Z devant.
static func _emit_standing_skier(k: MeshKit) -> void:
	_obox(k, Vector3(0.0, 0.04, -0.15), Basis.IDENTITY, Vector3(0.17, 0.035, 0.85), SKI_COL, MeshKit.KIND_PLAIN, true)
	_obox(k, Vector3(0.0, 0.46, 0.05), Basis(Vector3.RIGHT, 0.18), Vector3(0.15, 0.4, 0.12), PANTS)
	_obox(k, Vector3(0.0, 1.13, 0.1), Basis(Vector3.RIGHT, -0.12), Vector3(0.23, 0.32, 0.15), Color.WHITE, MeshKit.KIND_TINT)
	_obox(k, Vector3(0.0, 1.57, 0.06), Basis.IDENTITY, Vector3(0.12, 0.12, 0.12), SKIN)
	_obox(k, Vector3(0.0, 1.7, 0.07), Basis.IDENTITY, Vector3(0.135, 0.07, 0.14), Color.WHITE, KIND_HELMET)


## Skieur assis (télésiège). Origine sur l'assise, -Z devant.
static func _emit_seated_skier(k: MeshKit) -> void:
	# Cuisses et jambes pendantes en un seul bloc incliné, skis sous les pieds.
	_obox(k, Vector3(0.0, -0.12, -0.36), Basis(Vector3.RIGHT, 0.75), Vector3(0.17, 0.12, 0.42), PANTS)
	_obox(k, Vector3(0.0, -0.5, -0.66), Basis(Vector3.RIGHT, -0.12), Vector3(0.16, 0.03, 0.82), SKI_COL, MeshKit.KIND_PLAIN, true)
	_obox(k, Vector3(0.0, 0.5, 0.1), Basis.IDENTITY, Vector3(0.21, 0.3, 0.14), Color.WHITE, MeshKit.KIND_TINT)
	_obox(k, Vector3(0.0, 0.93, 0.07), Basis.IDENTITY, Vector3(0.12, 0.12, 0.12), SKIN)
	_obox(k, Vector3(0.0, 1.06, 0.08), Basis.IDENTITY, Vector3(0.135, 0.07, 0.14), Color.WHITE, KIND_HELMET)


## Cabine suspendue (télécabine, téléphérique) : pince, suspente, caisse colorée, bandeau vitré, toit.
## Origine sur le câble, -Z dans le sens de la marche ; `half` = demi-tailles de la caisse.
static func _emit_cabin(k: MeshKit, drop: float, half: Vector3, col: Color) -> void:
	_obox(k, Vector3(0.0, -0.02, 0.0), Basis.IDENTITY, Vector3(0.12, 0.14, 0.4), STEEL_DARK, KIND_METAL)
	var top: float = -drop
	_beam(k, Vector3(0.0, 0.0, 0.0), Vector3(0.0, top, 0.0), 0.07, 0.07, STEEL, KIND_METAL)
	_obox(k, Vector3(0.0, top - 0.06, 0.0), Basis.IDENTITY, Vector3(half.x * 0.7, 0.06, half.z * 0.5), STEEL, KIND_METAL)
	var cy: float = top - 0.12 - half.y
	_obox(k, Vector3(0.0, cy, 0.0), Basis.IDENTITY, half, col, MeshKit.KIND_PLAIN, false)
	# Bandeau vitré sur les quatre faces (légèrement en saillie).
	_obox(k, Vector3(0.0, cy + half.y * 0.25, 0.0), Basis.IDENTITY, Vector3(half.x + 0.02, half.y * 0.42, half.z + 0.02), GLASS_COL, KIND_METAL)
	_obox(k, Vector3(0.0, top - 0.1, 0.0), Basis.IDENTITY, Vector3(half.x * 0.95, 0.08, half.z * 0.95), SNOW, MeshKit.KIND_SNOW)
	_obox(k, Vector3(0.0, cy - half.y - 0.04, 0.0), Basis.IDENTITY, Vector3(half.x * 0.9, 0.05, half.z * 0.9), STEEL_DARK, KIND_METAL, false)


## Gare de tapis : petit abri de bois au départ, rouleau et marchepied ; aucune poulie aérienne.
static func _emit_carpet_station(k: MeshKit, side: int) -> void:
	var sd: float = float(side)
	_obox(k, Vector3(0.7 * sd, 0.12, 0.0), Basis.IDENTITY, Vector3(0.9, 0.12, 0.6), STEEL_DARK, KIND_METAL)
	_obox(k, Vector3(0.7 * sd, 0.3, 0.0), Basis.IDENTITY, Vector3(0.75, 0.06, 0.18), TBAR_COL)
	if side > 0:
		var hut: Chalet = Chalet.new()
		hut.width = 2.4
		hut.depth = 2.4
		hut.base_h = 0.4
		hut.floors = 1
		hut.pitch_deg = 30.0
		hut.overhang_eave = 0.35
		hut.overhang_gable = 0.4
		hut.foundation = 1.0
		hut.balcony = false
		hut.chimney_x = 0.3
		hut.seed_value = 777
		hut.emit(k, Transform3D(Basis(Vector3.UP, PI), Vector3(3.4, 0.2, 1.0)))
		k.xform = Transform3D.IDENTITY


## Grande gare couverte (télécabine, téléphérique) : quai béton, halle à poteaux d'acier, bardage vitré
## sur les côtés, mur arrière plein, grand toit plat enneigé à bandeau rouge. Ouverte côté ligne (-Z).
static func _emit_terminal(k: MeshKit, kind: int, side: int) -> void:
	var tram: bool = kind == Lift.Kind.CABLE_CAR
	var r: float = offset_of(kind)
	var wh: float = float(Lift.SPECS[kind]["station_h"])
	var hx: float = r + (2.6 if tram else 2.0)       ## demi-largeur de la halle
	var z0: float = -(r + (5.0 if tram else 3.5))     ## face ouverte, côté ligne
	var z1: float = r + (3.0 if tram else 2.2)        ## mur arrière
	var roof_y: float = wh + (3.2 if tram else 2.0)
	var zc: float = (z0 + z1) * 0.5
	var hz: float = (z1 - z0) * 0.5
	# Quai et dalle.
	_obox(k, Vector3(0.0, 0.25, zc), Basis.IDENTITY, Vector3(hx + 0.4, 0.45, hz + 0.4), CONCRETE)
	# Mur arrière plein (béton) et poteaux d'angle.
	_obox(k, Vector3(0.0, roof_y * 0.5, z1), Basis.IDENTITY, Vector3(hx, roof_y * 0.5, 0.3), CONCRETE * 0.95)
	for sx: float in [-1.0, 1.0]:
		for z: float in [z0, zc, z1]:
			_obox(k, Vector3(sx * hx, roof_y * 0.5, z), Basis.IDENTITY, Vector3(0.22, roof_y * 0.5, 0.22), STEEL, KIND_METAL)
		# Bardage vitré latéral (haut) au-dessus d'un soubassement plein.
		_obox(k, Vector3(sx * hx, 0.9, zc), Basis.IDENTITY, Vector3(0.12, 0.6, hz), CONCRETE * 0.9)
		_obox(k, Vector3(sx * hx, (1.6 + roof_y - 0.4) * 0.5, zc), Basis.IDENTITY, Vector3(0.08, (roof_y - 2.0) * 0.5, hz - 0.2), GLASS_COL, KIND_METAL)
	# Toit : dalle débordante, bandeau rouge, neige.
	_obox(k, Vector3(0.0, roof_y + 0.25, zc), Basis.IDENTITY, Vector3(hx + 0.9, 0.25, hz + 0.9), STEEL_DARK, KIND_METAL)
	_obox(k, Vector3(0.0, roof_y + 0.1, zc), Basis.IDENTITY, Vector3(hx + 0.95, 0.12, hz + 0.95), ACCENT)
	# Neige en bandes sur le toit (le liseré sombre reste visible : la gare se lit de haut).
	for zz: float in [-0.5, 0.5]:
		_obox(k, Vector3(0.0, roof_y + 0.6, zc + zz * hz), Basis.IDENTITY, Vector3(hx * 0.8, 0.12, hz * 0.38), SNOW, MeshKit.KIND_SNOW)
	_obox(k, Vector3(0.0, roof_y + 0.62, zc), Basis.IDENTITY, Vector3(hx * 0.3, 0.14, hz * 0.95), ACCENT)
	# Poteau de la poulie (sous le moyeu) et machinerie au fond.
	_beam(k, Vector3(0.0, 0.6, 0.0), Vector3(0.0, wh - 0.25, 0.0), 0.5, 0.5, STEEL, KIND_METAL)
	_obox(k, Vector3(0.0, wh + 0.8, 0.0), Basis.IDENTITY, Vector3(1.0, 0.5, 1.2), STEEL_DARK, KIND_METAL)
	if tram:
		# Téléphérique : tour de contrepoids et cabine de commande vitrée sur le côté.
		var tx: float = float(side) * (hx + 2.4)
		_obox(k, Vector3(tx, roof_y * 0.6, z1 - 1.6), Basis.IDENTITY, Vector3(1.6, roof_y * 0.6, 1.6), CONCRETE)
		_obox(k, Vector3(tx, roof_y * 1.2 + 0.7, z1 - 1.6), Basis.IDENTITY, Vector3(1.7, 0.7, 1.7), GLASS_COL, KIND_METAL)
		_obox(k, Vector3(tx, roof_y * 1.2 + 1.5, z1 - 1.6), Basis.IDENTITY, Vector3(1.9, 0.12, 1.9), SNOW, MeshKit.KIND_SNOW)
	else:
		# Télécabine : cabine d'exploitation (chalet) accolée sur le côté.
		var hut: Chalet = Chalet.new()
		hut.width = 4.6
		hut.depth = 5.0
		hut.base_h = 0.7
		hut.floors = 1
		hut.pitch_deg = 28.0
		hut.overhang_eave = 0.5
		hut.overhang_gable = 0.6
		hut.foundation = 1.0
		hut.balcony = false
		hut.chimney_x = 0.4 * float(side)
		hut.seed_value = 5151 + (1 if side > 0 else 0)
		hut.emit(k, Transform3D(Basis(Vector3.UP, PI), Vector3(float(side) * (hx + 3.0), 0.3, zc)))
		k.xform = Transform3D.IDENTITY


## Pylône de téléphérique : tour en treillis à quatre montants convergents, entretoises, tête large.
## Origine au pied, -Z vers l'amont.
static func _emit_lattice_pylon(k: MeshKit) -> void:
	var h: float = float(Lift.SPECS[Lift.Kind.CABLE_CAR]["cable_h"])
	var off: float = offset_of(Lift.Kind.CABLE_CAR)
	var top: float = h - 0.9
	var b0: float = 3.2
	var b1: float = 1.0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_obox(k, Vector3(sx * b0, -0.1, sz * b0), Basis.IDENTITY, Vector3(0.7, 0.5, 0.7), CONCRETE)
			_beam(k, Vector3(sx * b0, 0.3, sz * b0), Vector3(sx * b1, top, sz * b1), 0.2, 0.2, STEEL, KIND_METAL)
	# Entretoises en X sur deux faces (lisibles de haut), à trois hauteurs.
	for lvl: int in 3:
		var y0: float = top * float(lvl) / 3.0 + 0.3
		var y1: float = top * float(lvl + 1) / 3.0
		var w0: float = lerpf(b0, b1, y0 / top)
		var w1: float = lerpf(b0, b1, y1 / top)
		for sz2: float in [-1.0, 1.0]:
			_beam(k, Vector3(-w0, y0, sz2 * w0), Vector3(w1, y1, sz2 * w1), 0.08, 0.08, STEEL_DARK, KIND_METAL)
			_beam(k, Vector3(w0, y0, sz2 * w0), Vector3(-w1, y1, sz2 * w1), 0.08, 0.08, STEEL_DARK, KIND_METAL)
	# Tête : traverse large portant les deux voies, bague rouge, neige.
	_obox(k, Vector3(0.0, top, 0.0), Basis.IDENTITY, Vector3(off + 0.4, 0.35, 0.6), STEEL_DARK, KIND_METAL)
	_obox(k, Vector3(0.0, top - 0.5, 0.0), Basis.IDENTITY, Vector3(b1 + 0.2, 0.2, b1 + 0.2), ACCENT)
	_obox(k, Vector3(0.0, top + 0.42, 0.0), Basis.IDENTITY, Vector3(off + 0.3, 0.07, 0.55), SNOW, MeshKit.KIND_SNOW)
