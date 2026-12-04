class_name ParkingLot
extends RefCounted
## Plan d'un parking (type BuildingCatalog.PARKING, emprise 24 × 24 m) : STALLS emplacements tracés,
## partagés par le rendu (marquage au sol) et le trafic (où se garent les voitures). Données pures.
##
## Repère local (comme les modèles de bâtiments) : centre de l'emprise, entrée vers +z (façade).
## - rang du fond : 10 places (nez vers -z), z = -8,75 ;
## - allée de circulation : z ≈ -3 ;
## - rang avant : 8 places (nez vers +z), z = +2,75, laissant à droite (x > +7) la voie d'entrée ;
## - bande d'entrée (z > +5,5) : guérite, panneau, voie d'accès à x = +9.
## Capacité réelle = effet "parking" du catalogue (60 / 140 / 260 places) ; chaque emplacement tracé
## représente capacity / STALLS places (une voiture dessinée = 3 à 15 voitures réelles).

const STALLS: int = 18
const STALL_W: float = 2.25
const BACK_Z: float = -8.75
const FRONT_Z: float = 2.75
const AISLE_Z: float = -3.0
const LANE_X: float = 9.0
const STALL_DEPTH: float = 4.6


## Places réelles du parking (niveau compris).
static func capacity(b: Building) -> int:
	return int(b.effects().get("parking", 0))


## Emplacement i en repère local : (x, z, cap en radians autour de y ; 0 = nez vers +z).
static func stall_local(i: int) -> Vector3:
	if i < 10:
		return Vector3(-10.125 + STALL_W * float(i), BACK_Z, PI)
	var j: int = i - 10
	return Vector3(-10.125 + STALL_W * float(j), FRONT_Z, 0.0)


static func _to_world(b: Building, p: Vector2) -> Vector2:
	var a: float = deg_to_rad(float(b.rotation))
	# Rotation autour de y (même convention que Basis(Vector3.UP, a)) : x' = x cos + z sin, z' = -x sin + z cos.
	return b.xz + Vector2(p.x * cos(a) + p.y * sin(a), -p.x * sin(a) + p.y * cos(a))


## Emplacement i en monde : Vector3(x, z, cap) (cap : angle autour de y, 0 = nez vers +z).
static func stall_world(b: Building, i: int) -> Vector3:
	var l: Vector3 = stall_local(i)
	var w: Vector2 = _to_world(b, Vector2(l.x, l.y))
	return Vector3(w.x, w.y, l.z + deg_to_rad(float(b.rotation)))


## Entrée du parking (milieu de la voie d'entrée, au bord de l'emprise) en monde.
static func gate_world(b: Building) -> Vector2:
	return _to_world(b, Vector2(LANE_X, 12.0))


## Trajet intérieur, de l'entrée jusqu'à l'emplacement i (monde).
static func inner_path(b: Building, i: int) -> PackedVector2Array:
	var l: Vector3 = stall_local(i)
	var out: PackedVector2Array = PackedVector2Array()
	out.append(_to_world(b, Vector2(LANE_X, 12.0)))
	out.append(_to_world(b, Vector2(LANE_X, AISLE_Z)))
	out.append(_to_world(b, Vector2(l.x, AISLE_Z)))
	out.append(_to_world(b, Vector2(l.x, l.y)))
	return out
