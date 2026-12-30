class_name SectorLook
extends RefCounted
## Décor des secteurs hors grille : borne d'entrée tant qu'ils sont libres, chantier, puis l'aménagement choisi,
## composé avec les modèles du kit. Lit City.sectors, ne l'écrit jamais.

## Modèles par aménagement : [modèle, x, z, rotation, échelle].
const SCENES: Dictionary = {
	"bois": [["pub_scierie", 0.0, -4.0, 0.0, 1.0], ["fourgon", 11.0, 9.0, 60.0, 1.0], ["break", -12.0, 9.0, 20.0, 1.0]],
	"sentiers": [["pub_pavillon", 0.0, -3.0, 0.0, 1.0], ["banc", -9.0, 5.0, 20.0, 1.0], ["banc", 9.0, 6.0, -25.0, 1.0], ["lampadaire", -5.0, 9.0, 0.0, 1.0], ["lampadaire", 6.0, 10.0, 0.0, 1.0]],
	"chalets": [["chalet_luxe", -15.0, -9.0, 14.0, 0.9], ["chalet", 3.0, -13.0, 0.0, 0.95], ["chalet_luxe", 18.0, -4.0, -18.0, 0.85], ["chalet", -14.0, 11.0, 24.0, 0.9], ["chalet", 9.0, 12.0, -14.0, 0.9], ["suv", -3.0, 3.0, 80.0, 1.0]],
	"verger": [["ferme", -9.0, -7.0, 10.0, 1.0], ["pub_fromagerie", 12.0, -3.0, -16.0, 0.9], ["break", 0.0, 12.0, 70.0, 1.0]],
	"loisirs": [["pub_pavillon", -10.0, -2.0, 180.0, 0.9], ["boutique", 9.0, -4.0, 180.0, 0.9], ["banc", -2.0, 12.0, 0.0, 1.0], ["banc", 5.0, 13.0, 0.0, 1.0]],
	"thermes": [["pub_fetes", 0.0, -8.0, 180.0, 1.15], ["suv", 17.0, -12.0, 90.0, 1.0], ["citadine", 17.0, -8.0, 90.0, 1.0]],
	"refuge": [["chalet_luxe", 0.0, -4.0, 0.0, 1.05], ["banc", -9.0, 8.0, 0.0, 1.0], ["banc", -3.0, 9.0, 0.0, 1.0], ["banc", 4.0, 9.0, 0.0, 1.0]],
	"ciel": [["chalet", 11.0, 1.0, -20.0, 0.85], ["banc", -4.0, 11.0, 0.0, 1.0]],
}


## Forgeval : l'ancienne forge et ses cheminées de brique, au pied du versant.
const FORGE: Vector2 = Vector2(112.0, -262.0)
const STACKS: Array[Vector3] = [Vector3(-13.0, 25.0, -9.0), Vector3(-4.0, 31.0, -12.0)]   ## x, hauteur, z


static func smoke_of(place: int) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if place == 3:
		var y: float = Terrain.height(FORGE.x, FORGE.y)
		for s: Vector3 in STACKS:
			for i: int in 3:
				out.append(Vector3(FORGE.x + s.x, y + s.y + 0.3 + 0.5 * float(i), FORGE.y + s.z))
	return out


static func _forge(view: StationView, k: MeshKit, keys: Array[String]) -> void:
	var y: float = Terrain.height(FORGE.x, FORGE.y)
	for s: Vector3 in STACKS:
		var o: Vector3 = Vector3(FORGE.x + s.x, y - 0.5, FORGE.y + s.z)
		CivicMesh.cyl(k, o, Vector3.UP, 1.9, s.y + 0.5, 16, Color("8f4a36"), MeshKit.KIND_PLAIN, true, Color("2b2422"), 1.25)
		CivicMesh.cyl(k, o + Vector3(0, s.y - 1.4, 0), Vector3.UP, 1.55, 0.7, 16, Color("e6ded0"))
	for m: Array in [["pub_btp", 13.0, 2.0, 0.0], ["pub_blanchisserie", -9.0, 3.0, 0.0], ["pub_scierie", 4.0, -14.0, 180.0]]:
		var key: String = "f%d" % keys.size()
		view.houses.put(key, String(m[0]), Transform3D(Basis(Vector3.UP, deg_to_rad(float(m[3]))), Vector3(FORGE.x + float(m[1]), y + 0.08, FORGE.y + float(m[2]))), CivicLook.data(String(m[0]).substr(4), keys.size()), 14.0)
		keys.append(key)


static func build(view: StationView, k: MeshKit, c: City, keys: Array[String], firs: Array[Transform3D]) -> void:
	var place: int = view.game.place
	if place == 3:
		_forge(view, k, keys)
	for i: int in Sectors.LIST.size():
		var id: String = String(Sectors.LIST[i]["id"])
		var at: Vector2 = Sectors.at(place, id)
		var y: float = Terrain.height(at.x, at.y)
		var face: Vector2 = City.CENTER - at
		var yaw: float = atan2(face.x, face.y)
		if id == "alpage":
			yaw = 0.0
		var base: Transform3D = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, y + 0.08, at.y))
		var e: Dictionary = c.sectors.get(id, {}) as Dictionary
		_post(k, base * Transform3D(Basis.IDENTITY, Vector3(-21.0, 0.0, 17.0)), not e.is_empty())
		for f: int in 9:
			var a: float = float(f) * 0.7 + float(i)
			var q: Vector3 = base * Vector3(cos(a) * 24.0, 0.0, -absf(sin(a)) * 22.0 - 2.0)
			firs.append(Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * (1.3 + 0.5 * absf(sin(a * 3.0)))), Vector3(q.x, Terrain.height(q.x, q.z) - 0.2, q.z)))
		var opt: String = String(e.get("opt", ""))
		if opt == "":
			continue
		if int(e["left"]) > 0:
			CivicMesh.site(k, City.item("mairie"), base, 1.0 - float(int(e["left"])) / float(int(e["days"])), 900 + i)
			continue
		for m: Array in (SCENES[opt] as Array):
			var key: String = "s%d_%d" % [i, keys.size()]
			var name: String = String(m[0])
			var t: Transform3D = base * Transform3D(Basis(Vector3.UP, deg_to_rad(float(m[3]))).scaled(Vector3.ONE * float(m[4])), Vector3(float(m[1]), 0.0, float(m[2])))
			t.origin.y = Terrain.height(t.origin.x, t.origin.z) + 0.06
			var data: Color = CivicLook.data(name.substr(4), 40 + i) if name.begins_with("pub_") else Color(float((i * 3 + keys.size()) % 6), 0.9, 0.0, 0.0)
			if VillageLook.local(name) != name:
				name = VillageLook.local(name)
				data.r = float(VillageLook.row(i + keys.size()))
			view.houses.put(key, name, t, data, 14.0)
			keys.append(key)
		match opt:
			"ciel":
				var o: Vector3 = base * Vector3(-7.0, 0.0, -3.0)
				CivicMesh.cyl(k, o, Vector3.UP, 5.4, 4.6, 20, Color("e9e4da"))
				CivicMesh.dome(k, o + Vector3(0, 4.6, 0), 5.6, 5.2, 20, 7, Color("c9ced6"))
				k.box(o + Vector3(0, 7.6, 4.6), Vector3(0.7, 2.6, 0.9), Color("2b3140"))
			"thermes":
				for px: float in [-9.0, 1.5]:
					var w: Vector3 = base * Vector3(px, 0.0, 9.0)
					CivicMesh.cyl(k, w - Vector3(0, 0.1, 0), Vector3.UP, 4.8, 0.5, 24, Color("b9b1a5"))
					CivicMesh.cyl(k, w + Vector3(0, 0.02, 0), Vector3.UP, 4.2, 0.42, 24, Color("4fb3bf"))
			"loisirs":
				# Ponton et barques, au bord de l'eau.
				var l: Vector4 = City.LAKES[place]
				var shore: Vector2 = Vector2(l.x, l.y)
				var dir: Vector2 = (shore - at).normalized()
				var p: Vector2 = at
				while City.lake_d(p.x, p.y) > 0.98 and p.distance_to(at) < 90.0:
					p += dir
				var lv: float = Terrain.lake_level()
				for n: int in 12:
					var q2: Vector2 = p + dir * (float(n) * 1.3 - 3.0)
					k.box(Vector3(q2.x, lv + 0.45, q2.y), Vector3(0.9, 0.07, 0.9), Color("8b6642"))
				for n2: int in 3:
					var b2: Vector2 = p + dir * (4.0 + 3.4 * float(n2)) + Vector2(-dir.y, dir.x) * (2.2 if n2 % 2 == 0 else -2.2)
					k.box(Vector3(b2.x, lv + 0.22, b2.y), Vector3(0.6, 0.22, 1.35), [Color("a83a30"), Color("2f5a7a"), Color("d9a94e")][n2] as Color)


## Borne du secteur : poteau et panneau de bois, liseré doré quand il est à vous.
static func _post(k: MeshKit, t: Transform3D, mine: bool) -> void:
	var o: Vector3 = t.origin
	o.y = Terrain.height(o.x, o.z)
	for s: float in [-1.0, 1.0]:
		k.box(o + t.basis * Vector3(s * 1.5, 1.1, 0.0), Vector3(0.11, 1.2, 0.11), Color("6b4a33"))
	k.box(o + Vector3(0, 1.9, 0), Vector3(1.75, 0.55, 0.08), Color("d9a94e") if mine else Color("8b6642"))
	k.box(o + Vector3(0, 1.9, 0), Vector3(1.55, 0.42, 0.12), Color("5b3b28"))
