class_name LiftView
extends Node3D
## Vue d'une remontée (téléski ou télésiège) : gares, pylônes, câble, agrès animés.
## CONTRAT (fixé par l'orchestrateur, ne pas changer les signatures) :
## - build(lift: Lift) -> void : (re)construit toute la vue à partir de la simulation (lecture seule).
## - set_preview(valid: bool) -> void : aperçu fantôme pendant le tracé (vert/bleuté si valide, rouge sinon),
##   sans animation ; set_preview n'est appelé qu'après build.
## - commit() -> void : passe de l'aperçu à la vue définitive (matériaux normaux, animation).
## - time_scale: float : vitesse du jeu (0 = pause, 1..3).
## - lift_id: int : id de la remontée affichée.
## Version provisoire (lignes simples) en attendant l'agent « remontées ».

var lift_id: int = 0
var time_scale: float = 1.0
var _mat: StandardMaterial3D = StandardMaterial3D.new()


func build(lift: Lift) -> void:
	lift_id = lift.id
	for c: Node in get_children():
		c.queue_free()
	var im: ImmediateMesh = ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i: int in range(1, lift.cable.size()):
		im.surface_add_vertex(lift.cable[i - 1])
		im.surface_add_vertex(lift.cable[i])
	for p: Vector3 in lift.pylons:
		im.surface_add_vertex(p)
		im.surface_add_vertex(p + Vector3(0.0, float(lift.spec()["cable_h"]), 0.0))
	im.surface_end()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = im
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(0.2, 0.2, 0.25)
	mi.material_override = _mat
	add_child(mi)


func set_preview(valid: bool) -> void:
	_mat.albedo_color = Color(0.3, 0.8, 1.0) if valid else Color(1.0, 0.3, 0.25)


func commit() -> void:
	_mat.albedo_color = Color(0.2, 0.2, 0.25)
