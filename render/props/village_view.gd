class_name VillageView
extends Node3D
## Hameau d'ambiance : 6 à 10 chalets procéduraux orientés vers la vallée, reliés par des chemins
## damés bordés de petits talus de neige, lanternes et quelques sapins.
## Tout le bâti est fusionné en un seul maillage (1 appel de dessin) + 1 MultiMesh de sapins.
##
## Village construit par le joueur (étape 3) : si `reserved_rect` est renseigné AVANT build() (zone
## constructible, Village.buildable_rect()), le hameau fixe n'est plus posé : aucun chalet, seulement
## une route d'accès damée qui arrive de l'aval jusqu'au bord de la zone, quelques lampadaires et des
## sapins en lisière, tous HORS de la zone réservée (les bâtiments du joueur sont dessinés par
## PlayerVillageView). Choix : garder un décor discret pour que la vallée ne paraisse pas vide au
## démarrage, sans jamais gêner la construction. Sans `reserved_rect` (valeur par défaut), comportement
## inchangé : le hameau décoratif d'origine (compatibilité avec les scènes existantes).

const PATH_COL: Color = Color(0.80, 0.765, 0.72)
const BANK_COL: Color = Color(0.89, 0.88, 0.86)
const PATH_W: float = 2.6
const DAY_GLOW: float = 0.3
const NIGHT_GLOW: float = 2.6

const SHADER_CODE: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform float glow = 0.3;
uniform vec3 glow_color : source_color = vec3(1.0, 0.62, 0.30);
varying float kind;

void vertex() {
	kind = UV.y;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.3;
	if (kind > 2.5) {
		ALBEDO = COLOR.rgb * 0.55;
		ROUGHNESS = 0.25;
		EMISSION = glow_color * glow * 2.2;
	}
}
"""

## Zone réservée au village du joueur (vide = ancien hameau décoratif). Voir l'en-tête.
var reserved_rect: Rect2 = Rect2()
var chalets: Array[Chalet] = []
var chalet_transforms: Array[Transform3D] = []
var triangle_count: int = 0
var _material: ShaderMaterial


## Construit le hameau dans `area` (rectangle x, z en mètres). Renvoie le nombre de chalets.
func build(hf: Heightfield, area: Rect2, seed_value: int) -> int:
	if reserved_rect.has_area():
		_build_decor_only(hf, seed_value)
		return 0
	var rng: SimRng = SimRng.new(seed_value)
	var centre: Vector2 = area.get_center()
	var target: int = clampi(int(area.get_area() / 3800.0), 6, 10)
	var placed: Array[Vector2] = []
	var radii: Array[float] = []
	var attempts: int = 600
	var max_d: float = area.size.length() * 0.5
	chalets.clear()
	chalet_transforms.clear()
	while placed.size() < target and attempts > 0:
		attempts -= 1
		var size_class: int = 1
		var rs: float = rng.next_float()
		if placed.is_empty():
			size_class = 2
		elif rs < 0.35:
			size_class = 0
		elif rs > 0.85:
			size_class = 2
		var c: Chalet = Chalet.random(rng, size_class)
		var ext: Vector2 = c.half_extent()
		var rad: float = ext.length()
		var inset: Rect2 = area.grow(-maxf(ext.x, ext.y))
		if inset.size.x <= 0.0 or inset.size.y <= 0.0:
			continue
		var p: Vector2 = Vector2(rng.range_float(inset.position.x, inset.end.x), rng.range_float(inset.position.y, inset.end.y))
		if placed.is_empty():
			p = centre + Vector2(rng.range_float(-8.0, 8.0), rng.range_float(-8.0, 8.0))
		# Regroupement : plus on s'éloigne du centre, moins on accepte.
		if rng.next_float() > 1.0 - 0.8 * (p.distance_to(centre) / max_d):
			continue
		if hf.slope_deg(p.x, p.y) > 16.0:
			continue
		var ok: bool = true
		for i: int in placed.size():
			if p.distance_to(placed[i]) < (rad + radii[i]) * 0.92 + 2.0:
				ok = false
				break
		if not ok:
			continue
		# Orientation : pignon vers la vallée (+Z), un peu tourné vers l'extérieur du hameau.
		var radial: Vector2 = (p - centre).normalized() if p.distance_to(centre) > 1.0 else Vector2.ZERO
		var dir: Vector2 = (Vector2(0.0, 1.0) + radial * 0.45).normalized()
		var yaw: float = atan2(dir.x, dir.y) + rng.range_float(-0.18, 0.18)
		var basis: Basis = Basis(Vector3.UP, yaw)
		# Plancher au-dessus du point le plus haut de l'emprise, pierre jusqu'au plus bas.
		var hi: float = -INF
		var lo: float = INF
		var hx: float = c.width * 0.5 + 0.2
		var hz: float = c.depth * 0.5 + 0.2
		for corner: Vector3 in [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz), Vector3.ZERO]:
			var w: Vector3 = basis * corner
			var gy: float = ground_height(hf, p.x + w.x, p.y + w.z)
			hi = maxf(hi, gy)
			lo = minf(lo, gy)
		c.foundation = hi - lo + 0.8
		chalets.append(c)
		chalet_transforms.append(Transform3D(basis, Vector3(p.x, hi + 0.25, p.y)))
		placed.append(p)
		radii.append(rad)
	var k: MeshKit = MeshKit.new()
	for i: int in chalets.size():
		chalets[i].emit(k, chalet_transforms[i])
	var nodes: Array[Vector3] = _path_nodes(area)
	var edges: Array[Vector2i] = _mst(nodes)
	var lamps: Array[Vector3] = []
	for e: Vector2i in edges:
		_path(hf, k, nodes[e.x], nodes[e.y], e.x * 31 + e.y, lamps)
	for lp: Vector3 in lamps:
		_lamp(k, lp)
	var mesh: ArrayMesh = k.commit()
	_material = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = SHADER_CODE
	_material.shader = sh
	mesh.surface_set_material(0, _material)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	triangle_count = k.tri_count
	_trees(hf, area, rng, nodes, edges)
	return chalets.size()


## Décor discret autour de la zone réservée : route d'accès depuis l'aval, lampadaires, sapins en lisière.
func _build_decor_only(hf: Heightfield, seed_value: int) -> void:
	var rng: SimRng = SimRng.new(seed_value)
	chalets.clear()
	chalet_transforms.clear()
	var zone: Rect2 = reserved_rect
	var k: MeshKit = MeshKit.new()
	var lamps: Array[Vector3] = []
	# Étape 5 : la route d'accès est dessinée par RoadView (RoadNetwork) ; ici, seulement les sapins
	# de lisière, tenus à l'écart de son tracé.
	var nodes: Array[Vector3] = []
	var edges: Array[Vector2i] = []
	var access: PackedVector2Array = RoadNetwork.new(hf).access_points()
	for i: int in access.size():
		nodes.append(Vector3(access[i].x, 0.0, access[i].y))
		if i > 0:
			edges.append(Vector2i(i - 1, i))
	for lp: Vector3 in lamps:
		if not zone.grow(2.0).has_point(Vector2(lp.x, lp.z)):
			_lamp(k, lp)
	if k.tri_count > 0:
		var mesh: ArrayMesh = k.commit()
		_material = ShaderMaterial.new()
		var sh: Shader = Shader.new()
		sh.code = SHADER_CODE
		_material.shader = sh
		mesh.surface_set_material(0, _material)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = mesh
		add_child(mi)
	triangle_count = k.tri_count
	# Sapins en lisière, dans une bande de 45 m autour de la zone (jamais dedans).
	_trees(hf, zone.grow(45.0), rng, nodes, edges, zone.grow(4.0))


## Allumage des fenêtres et lanternes : 0 = plein jour (lueur discrète), 1 = crépuscule/nuit.
## Compatible avec le signal Atmosphere.window_glow_changed.
func set_window_glow(t: float) -> void:
	if _material != null:
		_material.set_shader_parameter("glow", lerpf(DAY_GLOW, NIGHT_GLOW, clampf(t, 0.0, 1.0)))


## Hauteur exacte du maillage de terrain (mêmes triangles que TerrainView).
static func ground_height(hf: Heightfield, x: float, z: float) -> float:
	var fx: float = clampf(x / hf.cell, 0.0, float(hf.size - 1) - 0.001)
	var fz: float = clampf(z / hf.cell, 0.0, float(hf.size - 1) - 0.001)
	var x0: int = int(floor(fx))
	var z0: int = int(floor(fz))
	var tx: float = fx - x0
	var tz: float = fz - z0
	var h00: float = hf.height_at_vertex(x0, z0)
	var h10: float = hf.height_at_vertex(x0 + 1, z0)
	var h01: float = hf.height_at_vertex(x0, z0 + 1)
	var h11: float = hf.height_at_vertex(x0 + 1, z0 + 1)
	if (x0 + z0) % 2 == 0:
		# Diagonale p00-p11.
		if tx >= tz:
			return h00 + (h10 - h00) * tx + (h11 - h10) * tz
		return h00 + (h11 - h01) * tx + (h01 - h00) * tz
	# Diagonale p10-p01.
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)


func _path_nodes(area: Rect2) -> Array[Vector3]:
	var nodes: Array[Vector3] = []
	for i: int in chalets.size():
		nodes.append(chalet_transforms[i] * chalets[i].door_point())
	# Départ du chemin vers le domaine (bord amont de la zone) et vers l'aval.
	var c: Vector2 = area.get_center()
	nodes.append(Vector3(c.x + area.size.x * 0.08, 0.0, area.position.y + 2.0))
	nodes.append(Vector3(c.x - area.size.x * 0.12, 0.0, area.end.y - 2.0))
	return nodes


static func _mst(nodes: Array[Vector3]) -> Array[Vector2i]:
	var edges: Array[Vector2i] = []
	if nodes.size() < 2:
		return edges
	var in_tree: Array[bool] = []
	in_tree.resize(nodes.size())
	in_tree.fill(false)
	in_tree[0] = true
	for step: int in nodes.size() - 1:
		var best: float = INF
		var be: Vector2i = Vector2i(-1, -1)
		for a: int in nodes.size():
			if not in_tree[a]:
				continue
			for b: int in nodes.size():
				if in_tree[b]:
					continue
				var d: float = Vector2(nodes[a].x - nodes[b].x, nodes[a].z - nodes[b].z).length()
				if d < best:
					best = d
					be = Vector2i(a, b)
		if be.x < 0:
			break
		in_tree[be.y] = true
		edges.append(be)
	return edges


func _blocked_by_chalet(x: float, z: float, margin: float) -> bool:
	for i: int in chalets.size():
		var local: Vector3 = chalet_transforms[i].affine_inverse() * Vector3(x, chalet_transforms[i].origin.y, z)
		if absf(local.x) < chalets[i].width * 0.5 + margin and absf(local.z) < chalets[i].depth * 0.5 + margin:
			return true
	return false


## Chemin damé : ruban légèrement incurvé qui suit le relief, bordé de talus de neige.
func _path(hf: Heightfield, k: MeshKit, a: Vector3, b: Vector3, key: int, lamps: Array[Vector3]) -> void:
	var a2: Vector2 = Vector2(a.x, a.z)
	var b2: Vector2 = Vector2(b.x, b.z)
	var length: float = a2.distance_to(b2)
	if length < 1.0:
		return
	var side: Vector2 = (b2 - a2).normalized().orthogonal()
	var bend: float = (float(SimRng.hash2(key, 3, 77)) / 4294967295.0 - 0.5) * length * 0.5
	var ctrl: Vector2 = (a2 + b2) * 0.5 + side * bend
	var steps: int = maxi(2, int(length / 2.5))
	var pts: Array[Vector2] = []
	for i: int in steps + 1:
		var t: float = float(i) / steps
		pts.append(a2.lerp(ctrl, t).lerp(ctrl.lerp(b2, t), t))
	var hw: float = PATH_W * 0.5
	var prev_l: Vector3
	var prev_r: Vector3
	var prev_bl: Array[Vector3] = []
	var prev_br: Array[Vector3] = []
	for i: int in pts.size():
		var p: Vector2 = pts[i]
		var tan2: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var nrm: Vector2 = tan2.orthogonal()
		var l: Vector3 = _on_ground(hf, p + nrm * hw, 0.12)
		var r: Vector3 = _on_ground(hf, p - nrm * hw, 0.12)
		# Talus : sommet arrondi puis retour au sol.
		var bl: Array[Vector3] = [_on_ground(hf, p + nrm * (hw + 0.8), 0.07), _on_ground(hf, p + nrm * (hw + 2.0), -0.05)]
		var br: Array[Vector3] = [_on_ground(hf, p - nrm * (hw + 0.8), 0.07), _on_ground(hf, p - nrm * (hw + 2.0), -0.05)]
		if i > 0:
			var col: Color = MeshKit.jitter(PATH_COL, key * 100 + i, 0.012)
			k.quad(prev_l, l, r, prev_r, col, MeshKit.KIND_PLAIN, Vector3.UP)
			k.quad(prev_l, l, bl[0], prev_bl[0], BANK_COL * 0.97, MeshKit.KIND_SNOW, Vector3.UP)
			k.quad(prev_bl[0], bl[0], bl[1], prev_bl[1], BANK_COL, MeshKit.KIND_SNOW, Vector3.UP)
			k.quad(prev_r, r, br[0], prev_br[0], BANK_COL * 0.97, MeshKit.KIND_SNOW, Vector3.UP)
			k.quad(prev_br[0], br[0], br[1], prev_br[1], BANK_COL, MeshKit.KIND_SNOW, Vector3.UP)
		if i > 0 and i < pts.size() - 1 and i % 12 == 6:
			var lp: Vector2 = p + nrm * (hw + 2.0) * (1.0 if (i / 12) % 2 == 0 else -1.0)
			if not _blocked_by_chalet(lp.x, lp.y, 2.0):
				lamps.append(_on_ground(hf, lp, 0.0))
		prev_l = l
		prev_r = r
		prev_bl = bl
		prev_br = br


static func _on_ground(hf: Heightfield, p: Vector2, lift: float) -> Vector3:
	return Vector3(p.x, ground_height(hf, p.x, p.y) + lift, p.y)


## Réverbère : poteau sombre, lanterne chaude, chapeau enneigé.
static func _lamp(k: MeshKit, at: Vector3) -> void:
	var dark: Color = Color(0.17, 0.14, 0.12)
	k.box(at + Vector3(0, 0.25, 0), Vector3(0.3, 0.25, 0.3), Color(0.5, 0.48, 0.45))
	k.box(at + Vector3(0, 1.9, 0), Vector3(0.08, 1.5, 0.08), dark)
	k.box(at + Vector3(0, 3.55, 0), Vector3(0.22, 0.26, 0.22), Chalet.GLASS, MeshKit.KIND_GLOW)
	k.box(at + Vector3(0, 3.88, 0), Vector3(0.32, 0.07, 0.32), dark)
	k.box(at + Vector3(0, 4.0, 0), Vector3(0.28, 0.07, 0.28), Chalet.SNOW, MeshKit.KIND_SNOW)


## Quelques sapins autour des chalets (hors chemins et bâtiments).
func _trees(hf: Heightfield, area: Rect2, rng: SimRng, nodes: Array[Vector3], edges: Array[Vector2i], keep_out: Rect2 = Rect2()) -> void:
	var transforms: Array[Transform3D] = []
	var customs: Array[Color] = []
	var tries: int = 400
	var want: int = (10 + chalets.size() * 2) if not keep_out.has_area() else 26
	while transforms.size() < want and tries > 0:
		tries -= 1
		var x: float = rng.range_float(area.position.x, area.end.x)
		var z: float = rng.range_float(area.position.y, area.end.y)
		# Plutôt en périphérie et en petits groupes.
		var edge_d: float = minf(minf(x - area.position.x, area.end.x - x), minf(z - area.position.y, area.end.y - z))
		if edge_d > 30.0 and rng.next_float() < 0.75:
			continue
		if _blocked_by_chalet(x, z, 6.0):
			continue
		if keep_out.has_area() and keep_out.has_point(Vector2(x, z)):
			continue
		var near_path: bool = false
		for e: Vector2i in edges:
			var a: Vector2 = Vector2(nodes[e.x].x, nodes[e.x].z)
			var b: Vector2 = Vector2(nodes[e.y].x, nodes[e.y].z)
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, b)
			if q.distance_to(Vector2(x, z)) < 9.0:
				near_path = true
				break
		if near_path:
			continue
		var sz: float = rng.range_float(0.7, 1.25)
		var b3: Basis = Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3(sz, sz * rng.range_float(0.95, 1.15), sz))
		transforms.append(Transform3D(b3, Vector3(x, ground_height(hf, x, z) - 0.3, z)))
		customs.append(Color(rng.next_float(), rng.range_float(0.9, 1.1), 0.0, 0.0))
	if transforms.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true  # requis : sans couleurs, COLOR arrive à zéro en Compatibility
	mm.mesh = ForestView.tree_mesh(true)
	mm.instance_count = transforms.size()
	for i: int in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, customs[i])
		mm.set_instance_color(i, Color.WHITE)
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
