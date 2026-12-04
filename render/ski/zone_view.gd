class_name ZoneView
extends Node3D
## Vue d'une zone spéciale (lecture seule de la simulation), un seul maillage low-poly :
## - Snowpark : banderole d'entrée, puis alternance tremplin / rail / box tous les ~32 m sur le damé ;
## - Stade de slalom géant : cabane de départ, portes rouges et bleues alternées tous les ~26 m,
##   filets orange le long des bords, arche d'arrivée.
## Objets exagérés (échelle maquette ×1,6) pour rester lisibles sur un téléphone.

const SCALE: float = 1.6
const SNOW: Color = Color(0.97, 0.97, 0.96)
const SNOW_SIDE: Color = Color(0.78, 0.83, 0.92)
const STEEL: Color = Color(0.45, 0.5, 0.56)
const ORANGE: Color = Color(0.96, 0.5, 0.12)
const RED: Color = Color(0.784, 0.196, 0.235)
const BLUE: Color = Color(0.16, 0.38, 0.78)
const WOOD: Color = Color(0.55, 0.36, 0.22)
const INVALID: Color = Color(1.0, 0.35, 0.3)

var zone_id: int = 0
var _mi: MeshInstance3D
var _mat: StandardMaterial3D
var _hf: Heightfield
var _path: PackedVector3Array


func _init() -> void:
	_mi = MeshInstance3D.new()
	_mi.name = "Zone"
	add_child(_mi)
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.7


func build(hf: Heightfield, piste: Piste, zone: SpecialZone) -> void:
	zone_id = zone.id
	_hf = hf
	_path = piste.path if piste != null else PackedVector3Array()
	if _path.size() < 3 or zone.to_i >= _path.size():
		_mi.mesh = null
		return
	var k: MeshKit = MeshKit.new()
	if zone.kind == SpecialZone.Kind.SNOWPARK:
		_build_park(k, zone)
	else:
		_build_stadium(k, zone)
	var m: ArrayMesh = k.commit()
	m.surface_set_material(0, _mat)
	_mi.mesh = m


## Aperçu pendant la pose : teinte rouge si la zone est refusée.
func set_preview(valid: bool) -> void:
	_mat.albedo_color = Color.WHITE if valid else INVALID
	_mi.transparency = 0.25


func commit() -> void:
	_mat.albedo_color = Color.WHITE
	_mi.transparency = 0.0


## Repère posé sur la piste à l'abscisse `s` (échantillons, fractionnaire), décalé de `lateral` m.
func _frame(s: float, lateral: float) -> Transform3D:
	var i: int = clampi(int(s), 0, _path.size() - 2)
	var t: float = s - float(i)
	var a: Vector3 = _path[i].lerp(_path[i + 1], t)
	var d: Vector3 = _path[mini(i + 1, _path.size() - 1)] - _path[maxi(i - 1, 0)]
	d.y = 0.0
	var fwd: Vector3 = d.normalized() if d.length() > 0.01 else Vector3.FORWARD
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var p: Vector3 = a + right * lateral
	p.y = PisteView.facet_height(_hf, p.x, p.z) + 0.1
	return Transform3D(Basis(right, Vector3.UP, -fwd).scaled(Vector3.ONE * SCALE), p)


## Prisme triangulaire (tremplin) dans le repère courant : largeur w, longueur l, hauteur h, lèvre à -z.
func _kicker(k: MeshKit, w: float, l: float, h: float) -> void:
	var a0: Vector3 = Vector3(-w, 0.0, l * 0.5)
	var a1: Vector3 = Vector3(w, 0.0, l * 0.5)
	var b0: Vector3 = Vector3(-w, 0.0, -l * 0.5)
	var b1: Vector3 = Vector3(w, 0.0, -l * 0.5)
	var c0: Vector3 = Vector3(-w, h, -l * 0.5)
	var c1: Vector3 = Vector3(w, h, -l * 0.5)
	k.quad(a0, a1, c1, c0, SNOW, MeshKit.KIND_PLAIN, Vector3(0.0, 1.0, 0.6))
	k.quad(b0, b1, c1, c0, SNOW_SIDE, MeshKit.KIND_PLAIN, Vector3.FORWARD)
	k.tri(a0, b0, c0, SNOW_SIDE, MeshKit.KIND_PLAIN, Vector3.LEFT)
	k.tri(a1, b1, c1, SNOW_SIDE, MeshKit.KIND_PLAIN, Vector3.RIGHT)
	k.box(Vector3(0.0, h - 0.05, -l * 0.5 + 0.1), Vector3(w, 0.06, 0.12), ORANGE)   # lèvre balisée


func _build_park(k: MeshKit, z: SpecialZone) -> void:
	# Banderole d'entrée.
	k.xform = _frame(float(z.from_i), 0.0)
	for sx: float in [-6.0, 6.0]:
		k.box(Vector3(sx, 1.6, 0.0), Vector3(0.12, 1.6, 0.12), STEEL)
	k.box(Vector3(0.0, 3.0, 0.0), Vector3(6.0, 0.45, 0.06), ORANGE, MeshKit.KIND_PLAIN, false)
	var step: float = 3.2   # échantillons de 10 m
	var s: float = float(z.from_i) + 2.0
	var n: int = 0
	while s < float(z.to_i) - 0.5:
		var lat: float = -4.0 if n % 2 == 0 else 4.0
		k.xform = _frame(s, lat)
		match n % 3:
			0:
				_kicker(k, 2.4, 5.0, 1.5)
			1:
				k.box(Vector3(0.0, 0.9, 0.0), Vector3(0.12, 0.08, 4.0), STEEL)    # rail
				for pz: float in [-3.4, 3.4]:
					k.box(Vector3(0.0, 0.45, pz), Vector3(0.1, 0.45, 0.1), STEEL)
			_:
				k.box(Vector3(0.0, 0.5, 0.0), Vector3(0.7, 0.5, 3.5), BLUE, MeshKit.KIND_PLAIN, true, BLUE.darkened(0.25))  # box
		s += step
		n += 1


func _build_stadium(k: MeshKit, z: SpecialZone) -> void:
	# Cabane de départ.
	k.xform = _frame(float(z.from_i), 0.0)
	k.box(Vector3(0.0, 1.3, 1.5), Vector3(2.2, 1.3, 1.4), WOOD, MeshKit.KIND_PLAIN, true, WOOD.darkened(0.2))
	k.box(Vector3(0.0, 2.75, 1.5), Vector3(2.6, 0.15, 1.8), RED)
	# Portes alternées.
	var s: float = float(z.from_i) + 1.5
	var n: int = 0
	while s < float(z.to_i) - 1.0:
		var col: Color = RED if n % 2 == 0 else BLUE
		k.xform = _frame(s, -5.0 if n % 2 == 0 else 5.0)
		for px: float in [-0.9, 0.9]:
			k.box(Vector3(px, 1.0, 0.0), Vector3(0.05, 1.0, 0.05), col)
		k.box(Vector3(0.0, 1.35, 0.0), Vector3(0.85, 0.4, 0.03), col, MeshKit.KIND_PLAIN, false)
		s += 2.6
		n += 1
	# Filets orange le long des bords (segments de 2 échantillons).
	var i: int = z.from_i
	while i < z.to_i:
		for side: float in [-1.0, 1.0]:
			k.xform = _frame(float(i) + 1.0, side * (Piste.WIDTH * 0.5 + 1.0))
			k.box(Vector3(0.0, 0.6, 0.0), Vector3(0.03, 0.6, 6.2), ORANGE, MeshKit.KIND_PLAIN, false)
		i += 2
	# Arche d'arrivée.
	k.xform = _frame(float(z.to_i), 0.0)
	for sx: float in [-7.0, 7.0]:
		k.box(Vector3(sx, 1.8, 0.0), Vector3(0.18, 1.8, 0.18), RED)
	k.box(Vector3(0.0, 3.5, 0.0), Vector3(7.2, 0.4, 0.1), RED, MeshKit.KIND_PLAIN, false)
