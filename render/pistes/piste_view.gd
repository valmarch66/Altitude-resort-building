class_name PisteView
extends Node3D
## Vue d'une piste : ruban damé posé sur le relief, balisage coloré selon la difficulté, panneau de départ.
## CONTRAT (fixé par l'orchestrateur, ne pas changer les signatures) :
## - build(hf: Heightfield, piste: Piste) -> void : (re)construit la vue (lecture seule de la simulation).
## - set_preview(valid: bool) -> void : aperçu pendant le tracé (couleur de difficulté translucide si valide,
##   rouge sinon) ; peut être appelé à chaque nouveau point (build puis set_preview).
## - commit() -> void : passe en vue définitive.
## - piste_id: int.
## Version provisoire (ligne simple) en attendant l'agent « pistes ».

const DIFFICULTY_COLORS: Array[Color] = [
	Color(0.18, 0.62, 0.32), Color(0.16, 0.42, 0.85), Color(0.86, 0.2, 0.2), Color(0.1, 0.1, 0.12),
]

var piste_id: int = 0
var _mat: StandardMaterial3D = StandardMaterial3D.new()
var _color: Color = Color.WHITE


func build(_hf: Heightfield, piste: Piste) -> void:
	piste_id = piste.id
	for c: Node in get_children():
		c.queue_free()
	_color = DIFFICULTY_COLORS[piste.difficulty]
	var im: ImmediateMesh = ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p: Vector3 in piste.path:
		im.surface_add_vertex(p + Vector3(0.0, 1.0, 0.0))
	im.surface_end()
	if piste.path.size() < 2:
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = im
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = _color
	mi.material_override = _mat
	add_child(mi)


func set_preview(valid: bool) -> void:
	_mat.albedo_color = _color if valid else Color(1.0, 0.3, 0.25)


func commit() -> void:
	_mat.albedo_color = _color
