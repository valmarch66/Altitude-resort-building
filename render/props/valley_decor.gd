class_name ValleyDecor
extends Node3D
## Décor de la plaine de la vallée, entre le village du joueur et l'horizon (passe premium) : la route de
## la vallée qui continue au-delà du bord de la carte, haies de sapins le long de la route, prés clos de
## barrières en bois, granges, ruisseau gelé, bosquets et deux hameaux lointains (chalets non constructibles).
##
## Purement décoratif et hors de toute zone de jeu : jamais dans la zone constructible du village
## (rectangles `keep_out`), ni à moins de quelques mètres d'une route (`road_distance`), ni au-dessus du
## pied du versant (domaine skiable). Au-delà du bord de la carte, le sol est lu sur le maillage du décor
## lointain (BackdropView), en lecture seule. Ne projette pas d'ombre (budget mobile).
## Budget : 2 appels de dessin (bâti + barrières + ruisseau + route fusionnés ; sapins en MultiMesh).

const RIVER_COL: Color = Color(0.50, 0.68, 0.82)
const RIVER_BANK: Color = Color(0.92, 0.93, 0.95)
const ROAD_COL: Color = Color(0.33, 0.34, 0.37)
const ROAD_EDGE: Color = Color(0.90, 0.90, 0.92)
const FENCE_COL: Color = Color(0.46, 0.33, 0.22)
const BARN_WOOD: Color = Color(0.55, 0.31, 0.21)
const BARN_DARK: Color = Color(0.36, 0.22, 0.15)
const ROOF_SNOW: Color = Color(0.95, 0.96, 0.98)
const STONE: Color = Color(0.58, 0.56, 0.54)
## Profondeur du décor au-delà du bord aval de la carte (m).
const BEYOND: float = 420.0
const GRID: float = 40.0

var triangle_count: int = 0
var tree_count: int = 0
var _material: ShaderMaterial
var _hf: Heightfield
var _keep_out: Array[Rect2] = []
var _road_distance: Callable = Callable()
var _roads: Array[PackedVector2Array] = []   ## routes du décor (prolongement de la route de la vallée)
var _foot: float = 0.0
var _size: float = 0.0
var _x0: float = 0.0
var _x1: float = 0.0
var _tris: PackedVector3Array = PackedVector3Array()   ## triangles du décor lointain près du bord aval
var _cells: Dictionary = {}                             ## Vector2i → PackedInt32Array (indices de triangles)


## `keep_out` : rectangles monde (x, z) à laisser libres ; `road_distance(p: Vector2) -> float` : distance
## à la route la plus proche ; `backdrop` : maillage du décor lointain (sol au-delà du bord), ou null.
func build(hf: Heightfield, keep_out: Array[Rect2], road_distance: Callable, backdrop: Mesh, seed_value: int) -> void:
	_hf = hf
	_keep_out = keep_out
	_road_distance = road_distance
	_size = hf.world_size()
	var k_s: float = hf.scale()
	_foot = hf.foot_z() + 45.0 * k_s
	var v: Rect2 = hf.village_rect()
	var cx: float = v.get_center().x
	_x0 = cx - 1150.0 * k_s
	_x1 = cx + 1150.0 * k_s
	if backdrop != null:
		_index_backdrop(backdrop)
	var rng: SimRng = SimRng.new(seed_value)
	var k: MeshKit = MeshKit.new()
	var trees: Array[Transform3D] = []
	# 1. La route de la vallée continue au-delà du bord : elle rejoint le fond de la vallée lointaine.
	var access: PackedVector2Array = RoadNetwork.new(hf).access_points()
	var road: PackedVector2Array = PackedVector2Array()
	if access.size() >= 2:
		var e: Vector2 = access[0]
		var d0: Vector2 = (access[0] - access[1]).normalized()
		road.append(e)
		var p: Vector2 = e
		var dir: Vector2 = d0
		var z_goal: float = _size + BEYOND
		while p.y < z_goal:
			# Vise l'axe de la vallée lointaine (BackdropView._range_height) en virage doux.
			var axis_x: float = _size * 0.5 + 260.0 * sin((p.y + 60.0) / 900.0)
			var want: Vector2 = Vector2((axis_x - p.x) * 0.012, 1.0).normalized()
			dir = dir.lerp(want, 0.25).normalized()
			p += dir * 18.0
			road.append(p)
		_roads.append(road)
		_ribbon(k, road, RoadNetwork.ACCESS_W * k_s, ROAD_COL, ROAD_EDGE, 1.0, 0.18, true)
	# 2. Ruisseau gelé : descend de la lisière gauche, passe sous le village puis longe la route de la
	# vallée sur sa rive ouest (sans jamais la croiser).
	var river: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in [Vector2(cx - 820.0 * k_s, _foot + 60.0 * k_s), Vector2(cx - 600.0 * k_s, _foot + 170.0 * k_s),
			Vector2(cx - 400.0 * k_s, _size - 50.0), Vector2(cx - 220.0 * k_s, _size + 30.0),
			Vector2(cx - 60.0 * k_s, _size + 140.0), Vector2(cx + 10.0 * k_s, _size + 250.0)]:
		river.append(q)
	# Puis parallèle à la route, à 80 m sur sa rive ouest (normale gauche de la route), lissé.
	for i: int in range(4, road.size() - 1, 3):
		var rd: Vector2 = (road[i + 1] - road[i - 1]).normalized()
		var rp: Vector2 = road[i] + Vector2(-rd.y, rd.x) * (80.0 + 20.0 * sin(float(i) * 0.5)) * k_s
		if road[i].y > _size + 300.0 and rp.y > river[river.size() - 1].y + 20.0:
			river.append(rp)
	river = _chaikin(_chaikin(river))
	_ribbon(k, river, 7.0 * k_s, RIVER_COL, RIVER_BANK, 2.2, 0.15, false)
	# 3. Prés clos : parcelles candidates dans la plaine, gardées si tout le pré est libre.
	var paddocks: Array[Rect2] = []
	var tries: int = 160
	while paddocks.size() < 6 and tries > 0:
		tries -= 1
		var w: float = rng.range_float(80.0, 130.0) * k_s
		var h: float = rng.range_float(50.0, 80.0) * k_s
		var c: Vector2 = Vector2(rng.range_float(_x0 + 80.0, _x1 - 80.0), rng.range_float(_foot + 50.0, _size + BEYOND - 60.0))
		if tries % 2 == 0:
			# Une parcelle sur deux tentée juste sous le village : c'est la plaine vue depuis la station.
			c = Vector2(rng.range_float(cx - 480.0 * k_s, cx + 520.0 * k_s), rng.range_float(_size - 40.0, _size + 260.0))
		var r: Rect2 = Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
		var ok: bool = _rect_free(r, 10.0)
		for o: Rect2 in paddocks:
			if o.grow(30.0).intersects(r):
				ok = false
		if ok and _near_river(r.grow(14.0), river):
			ok = false
		if ok:
			paddocks.append(r)
			_fence_rect(k, r, rng)
	# 4. Granges : à côté de la plupart des prés.
	for r: Rect2 in paddocks:
		if rng.next_float() < 0.25:
			continue
		var left: bool = rng.next_float() < 0.5
		var p2: Vector2 = Vector2(r.position.x - 10.0 * k_s if left else r.end.x + 10.0 * k_s, r.get_center().y + rng.range_float(-15.0, 15.0))
		if _free(p2, 9.0):
			_barn(k, p2, rng.range_float(-0.25, 0.25) + (PI * 0.5 if rng.next_float() < 0.5 else 0.0), rng)
	# 5. Hameaux lointains : chalets d'ambiance regroupés, de part et d'autre de la route, loin du village.
	for hc: Vector2 in [Vector2(cx - 340.0 * k_s, _size + 230.0), Vector2(cx + 560.0 * k_s, _size + 330.0),
			Vector2(cx - 980.0 * k_s, _foot + 200.0 * k_s)]:
		var placed: Array[Vector2] = []
		var t2: int = 50
		while placed.size() < 3 and t2 > 0:
			t2 -= 1
			var p3: Vector2 = hc + Vector2(rng.range_float(-70.0, 70.0), rng.range_float(-45.0, 45.0)) * k_s
			var ok2: bool = _free(p3, 14.0) and _slope_ok(p3, 0.96)
			for q: Vector2 in placed:
				if q.distance_to(p3) < 26.0:
					ok2 = false
			if not ok2 or _near_river(Rect2(p3, Vector2.ZERO).grow(12.0), river):
				continue
			var ch: Chalet = Chalet.random(rng, 0 if rng.next_float() < 0.6 else 1)
			ch.balcony = false
			ch.foundation = 1.6
			# Pignon tourné vers la route.
			var yaw: float = rng.range_float(-0.5, 0.5) + (PI if p3.y > _size + 200.0 and rng.next_float() < 0.3 else 0.0)
			ch.emit(k, Transform3D(Basis(Vector3.UP, yaw), Vector3(p3.x, _ground(p3) + 0.25, p3.y)))
			placed.append(p3)
			for j: int in 3:
				var tp: Vector2 = p3 + Vector2(rng.range_float(-20.0, 20.0), rng.range_float(-20.0, 20.0))
				if tp.distance_to(p3) > 10.0 and _free(tp, 3.0):
					trees.append(_tree_xf(tp, rng, 0.9))
	# 6. Haies de sapins le long des routes (accès et prolongement), en rangs irréguliers.
	var hedge: Array[PackedVector2Array] = [access]
	hedge.append_array(_roads)
	for line: PackedVector2Array in hedge:
		for i: int in line.size() - 1:
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			var d: Vector2 = (b - a).normalized()
			var side: Vector2 = Vector2(-d.y, d.x)
			var length: float = a.distance_to(b)
			var s: float = rng.range_float(0.0, 4.0)
			while s < length:
				for sgn: float in [-1.0, 1.0]:
					if rng.next_float() < 0.35:
						continue
					var off: float = (RoadNetwork.ACCESS_W * 0.5 + 8.0 + rng.range_float(0.0, 2.5)) * k_s
					var tp2: Vector2 = a + d * s + side * sgn * off
					if _free(tp2, 2.0):
						trees.append(_tree_xf(tp2, rng, 0.8))
				s += rng.range_float(6.5, 9.0) * k_s
	# 7. Haies de bord de pré (côté aval et un côté) : le bocage structure la plaine ; puis bosquets épars.
	for r: Rect2 in paddocks:
		var sides: Array = [[Vector2(r.position.x, r.end.y + 7.0 * k_s), Vector2(r.end.x, r.end.y + 7.0 * k_s)]]
		if rng.next_float() < 0.6:
			sides.append([Vector2(r.position.x - 7.0 * k_s, r.position.y), Vector2(r.position.x - 7.0 * k_s, r.end.y)])
		for sd: Array in sides:
			var ha: Vector2 = sd[0]
			var hb: Vector2 = sd[1]
			var s2: float = 0.0
			var ln: float = ha.distance_to(hb)
			while s2 < ln:
				var tp3: Vector2 = ha.lerp(hb, s2 / ln)
				if _free(tp3, 2.0):
					trees.append(_tree_xf(tp3, rng, 0.8))
				s2 += rng.range_float(7.0, 10.0) * k_s
	var groves: int = 0
	var t3: int = 300
	while groves < 9 and t3 > 0:
		t3 -= 1
		var gp: Vector2 = Vector2(rng.range_float(_x0, _x1), rng.range_float(_foot, _size + BEYOND))
		if not _free(gp, 16.0):
			continue
		var in_paddock: bool = false
		for r: Rect2 in paddocks:
			if r.grow(6.0).has_point(gp):
				in_paddock = true
		if in_paddock:
			continue
		groves += 1
		for j: int in rng.range_int(3, 7):
			var tp4: Vector2 = gp + Vector2(rng.range_float(-15.0, 15.0), rng.range_float(-15.0, 15.0)) * k_s
			if _free(tp4, 2.0):
				trees.append(_tree_xf(tp4, rng, 1.0))
	_commit(k, trees, rng)


func _commit(k: MeshKit, trees: Array[Transform3D], rng: SimRng) -> void:
	if k.tri_count > 0:
		var mesh: ArrayMesh = k.commit()
		_material = ShaderMaterial.new()
		var sh: Shader = Shader.new()
		sh.code = VillageView.SHADER_CODE
		_material.shader = sh
		mesh.surface_set_material(0, _material)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "ValleyProps"
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	triangle_count = k.tri_count
	tree_count = trees.size()
	if trees.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true  # requis : sans couleurs, COLOR arrive à zéro en Compatibility
	mm.mesh = ForestView.tree_mesh(false)
	mm.instance_count = trees.size()
	for i: int in trees.size():
		mm.set_instance_transform(i, trees[i])
		mm.set_instance_custom_data(i, Color(rng.next_float(), rng.range_float(0.9, 1.1), 0.0, 0.0))
		mm.set_instance_color(i, Color.WHITE)
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "ValleyTrees"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	triangle_count += mm.mesh.get_faces().size() / 3 * trees.size()


## Fenêtres des hameaux : même rythme que le village (Atmosphere.window_glow_changed).
func set_window_glow(t: float) -> void:
	if _material != null:
		_material.set_shader_parameter("glow", lerpf(VillageView.DAY_GLOW, VillageView.NIGHT_GLOW, t))


# --- Sol : relief jouable, puis décor lointain au-delà du bord ---------------------------------

func _index_backdrop(m: Mesh) -> void:
	var faces: PackedVector3Array = m.get_faces()
	var zmin: float = _size - 30.0
	var zmax: float = _size + BEYOND + 80.0
	for i: int in range(0, faces.size(), 3):
		var a: Vector3 = faces[i]
		var b: Vector3 = faces[i + 1]
		var c: Vector3 = faces[i + 2]
		var lo: Vector2 = Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
		var hi: Vector2 = Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
		if hi.y < zmin or lo.y > zmax or hi.x < _x0 - 80.0 or lo.x > _x1 + 80.0:
			continue
		var ti: int = _tris.size() / 3
		_tris.append(a)
		_tris.append(b)
		_tris.append(c)
		for gx: int in range(int(floor(lo.x / GRID)), int(floor(hi.x / GRID)) + 1):
			for gz: int in range(int(floor(lo.y / GRID)), int(floor(hi.y / GRID)) + 1):
				var key: Vector2i = Vector2i(gx, gz)
				if not _cells.has(key):
					_cells[key] = PackedInt32Array()
				var arr: PackedInt32Array = _cells[key]
				arr.append(ti)
				_cells[key] = arr


## Triangle du décor lointain sous p (indice) ou -1.
func _backdrop_tri(p: Vector2) -> int:
	var key: Vector2i = Vector2i(int(floor(p.x / GRID)), int(floor(p.y / GRID)))
	if not _cells.has(key):
		return -1
	for ti: int in (_cells[key] as PackedInt32Array):
		var a: Vector3 = _tris[ti * 3]
		var b: Vector3 = _tris[ti * 3 + 1]
		var c: Vector3 = _tris[ti * 3 + 2]
		if Geometry2D.point_is_inside_triangle(p, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
			return ti
	return -1


func _ground(p: Vector2) -> float:
	if p.y <= _size - 1.0 or _tris.is_empty():
		return VillageView.ground_height(_hf, clampf(p.x, 0.0, _size), minf(p.y, _size - 0.01))
	var ti: int = _backdrop_tri(p)
	if ti < 0:
		return VillageView.ground_height(_hf, clampf(p.x, 0.0, _size), _size - 0.01)
	var a: Vector3 = _tris[ti * 3]
	var b: Vector3 = _tris[ti * 3 + 1]
	var c: Vector3 = _tris[ti * 3 + 2]
	var bc: Vector3 = Geometry3D.get_triangle_barycentric_coords(Vector3(p.x, 0.0, p.y),
			Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z), Vector3(c.x, 0.0, c.z))
	return a.y * bc.x + b.y * bc.y + c.y * bc.z


## Terrain assez plat (normale), sur la carte comme au-delà.
func _slope_ok(p: Vector2, min_ny: float) -> bool:
	var e: float = 6.0
	var dx: float = _ground(p + Vector2(e, 0.0)) - _ground(p - Vector2(e, 0.0))
	var dz: float = _ground(p + Vector2(0.0, e)) - _ground(p - Vector2(0.0, e))
	var n: Vector3 = Vector3(-dx, 2.0 * e, -dz).normalized()
	return n.y >= min_ny


## Point libre : dans la plaine, hors des zones réservées et à l'écart des routes.
func _free(p: Vector2, margin: float, flat: bool = true) -> bool:
	if p.y < _foot or p.y > _size + BEYOND or p.x < _x0 or p.x > _x1:
		return false
	if p.y > _size - 1.0 and _backdrop_tri(p) < 0 and not _tris.is_empty():
		return false
	for r: Rect2 in _keep_out:
		if r.grow(margin).has_point(p):
			return false
	var lim: float = RoadNetwork.ACCESS_W * 0.5 + 2.0 + margin * 0.5
	if _road_distance.is_valid() and float(_road_distance.call(p)) < lim:
		return false
	for line: PackedVector2Array in _roads:
		for i: int in line.size() - 1:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])) < lim:
				return false
	return not flat or _slope_ok(p, 0.93)


func _rect_free(r: Rect2, margin: float) -> bool:
	for c: Vector2 in [r.position, r.end, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.get_center()]:
		if not _free(c, margin):
			return false
	for o: Rect2 in _keep_out:
		if o.grow(margin).intersects(r):
			return false
	# La route ne traverse pas le pré.
	for line: PackedVector2Array in _roads:
		for p: Vector2 in line:
			if r.grow(margin).has_point(p):
				return false
	return true


func _near_river(r: Rect2, river: PackedVector2Array) -> bool:
	for i: int in river.size() - 1:
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(r.get_center(), river[i], river[i + 1])
		if r.grow(6.0).has_point(q):
			return true
	return false


func _tree_xf(p: Vector2, rng: SimRng, scale: float) -> Transform3D:
	var sz: float = rng.range_float(0.75, 1.2) * scale
	var b: Basis = Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3(sz, sz * rng.range_float(0.95, 1.15), sz))
	return Transform3D(b, Vector3(p.x, _ground(p) - 0.3, p.y))


# --- Géométrie ----------------------------------------------------------------------------------

## Ruban posé sur le sol (route ou ruisseau gelé), bordé de deux bandes claires (talus, berges).
## `road` : le tronçon sur la carte jouable est laissé à RoadView (seul le prolongement est dessiné).
func _ribbon(k: MeshKit, pts: PackedVector2Array, width: float, col: Color, edge_col: Color, edge_w: float,
		lift: float, road: bool) -> void:
	var dense: PackedVector2Array = PackedVector2Array()
	for i: int in pts.size() - 1:
		var n: int = maxi(1, int(pts[i].distance_to(pts[i + 1]) / 9.0))
		for j: int in n:
			dense.append(pts[i].lerp(pts[i + 1], float(j) / float(n)))
	dense.append(pts[pts.size() - 1])
	for i: int in dense.size() - 1:
		var a: Vector2 = dense[i]
		var b: Vector2 = dense[i + 1]
		if road:
			if b.y < _size - 2.0:
				continue
		elif not (_free(a, 1.0, false) and _free(b, 1.0, false)):
			continue
		var da: Vector2 = (b - a).normalized()
		var db: Vector2 = da if i + 2 >= dense.size() else (dense[i + 2] - b).normalized()
		var sa: Vector2 = Vector2(-da.y, da.x)
		var sb: Vector2 = Vector2(-(da + db).y, (da + db).x).normalized()
		var w: float = width if road else width * (0.85 + 0.15 * sin(float(i) * 1.7))
		for band: Array in [[w * 0.5 + edge_w, w * 0.5, edge_col, lift * 0.7], [w * 0.5, -w * 0.5, col, lift],
				[-w * 0.5, -w * 0.5 - edge_w, edge_col, lift * 0.7]]:
			var o0: float = float(band[0])
			var o1: float = float(band[1])
			var l: float = float(band[3])
			k.quad(_v(a + sa * o0, l), _v(b + sb * o0, l), _v(b + sb * o1, l), _v(a + sa * o1, l), band[2] as Color,
					MeshKit.KIND_PLAIN, Vector3.UP)
		if road and i % 3 == 0:
			# Marquage central discontinu.
			var m0: Vector2 = a.lerp(b, 0.2)
			var m1: Vector2 = a.lerp(b, 0.8)
			k.quad(_v(m0 + sa * 0.12, lift + 0.03), _v(m1 + sb * 0.12, lift + 0.03), _v(m1 - sb * 0.12, lift + 0.03),
					_v(m0 - sa * 0.12, lift + 0.03), Color(0.92, 0.92, 0.90), MeshKit.KIND_PLAIN, Vector3.UP)


## Lissage de Chaikin (coins arrondis), extrémités conservées.
static func _chaikin(pts: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([pts[0]])
	for i: int in pts.size() - 1:
		out.append(pts[i].lerp(pts[i + 1], 0.25))
		out.append(pts[i].lerp(pts[i + 1], 0.75))
	out.append(pts[pts.size() - 1])
	return out


func _v(p: Vector2, lift: float) -> Vector3:
	return Vector3(p.x, _ground(p) + lift, p.y)


## Barrière en bois autour d'un pré : poteaux tous les ~4,5 m (deux planches croisées), deux lisses par
## travée de 9 m qui suivent le sol. ≈ 1,8 triangle par mètre de clôture.
func _fence_rect(k: MeshKit, r: Rect2, rng: SimRng) -> void:
	var c: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var gate_side: int = rng.range_int(0, 3)
	for i: int in 4:
		var a: Vector2 = c[i]
		var b: Vector2 = c[(i + 1) % 4]
		var n: int = maxi(1, int(a.distance_to(b) / 9.0))
		var dir: Vector2 = (b - a).normalized()
		for j: int in n:
			var t0: float = float(j) / float(n)
			var t1: float = float(j + 1) / float(n)
			if i == gate_side and j == n / 2:
				continue   # portail ouvert
			var p0: Vector2 = a.lerp(b, t0)
			var p1: Vector2 = a.lerp(b, t1)
			var y0: float = _ground(p0)
			var y1: float = _ground(p1)
			for pp: Vector2 in [p0, p0.lerp(p1, 0.5)]:
				_post(k, Vector3(pp.x, _ground(pp), pp.y), dir)
			for hh: float in [0.55, 1.0]:
				_beam(k, Vector3(p0.x, y0 + hh, p0.y), Vector3(p1.x, y1 + hh, p1.y), 0.11, FENCE_COL)


## Poteau : deux planches croisées (lisibles sous tous les angles, 4 triangles).
func _post(k: MeshKit, at: Vector3, dir: Vector2) -> void:
	var col: Color = FENCE_COL.darkened(0.12)
	for d: Vector2 in [dir, Vector2(-dir.y, dir.x)]:
		var o: Vector3 = Vector3(d.x, 0.0, d.y) * 0.1
		k.quad(at - o * 1.6, at + o * 1.6, at + o * 1.6 + Vector3(0, 1.4, 0), at - o * 1.6 + Vector3(0, 1.4, 0), col)


## Poutre fine entre deux points (dessus enneigé + face extérieure).
func _beam(k: MeshKit, a: Vector3, b: Vector3, h: float, col: Color) -> void:
	var d: Vector3 = b - a
	var side: Vector3 = Vector3(-d.z, 0.0, d.x).normalized() * h
	var up: Vector3 = Vector3(0.0, h, 0.0)
	k.quad(a + up - side, b + up - side, b + up + side, a + up + side, ROOF_SNOW, MeshKit.KIND_PLAIN, Vector3.UP)
	k.quad(a - up + side, b - up + side, b + up + side, a + up + side, col, MeshKit.KIND_PLAIN, side)


## Grange : soubassement en pierre, bardage rouge sombre, grand toit à deux pans (35°) enneigé.
func _barn(k: MeshKit, p: Vector2, yaw: float, rng: SimRng) -> void:
	var w: float = rng.range_float(11.0, 13.0)
	var d: float = rng.range_float(16.0, 20.0)
	var hw: float = 4.5
	var save: Transform3D = k.xform
	k.xform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, _ground(p), p.y))
	k.box(Vector3(0.0, 0.2, 0.0), Vector3(w * 0.5, 1.4, d * 0.5), STONE)
	k.box(Vector3(0.0, 1.6 + hw * 0.5, 0.0), Vector3(w * 0.5 - 0.05, hw * 0.5, d * 0.5 - 0.05), BARN_WOOD)
	var top: float = 1.6 + hw
	var tn: float = tan(deg_to_rad(35.0))
	var ridge: float = top + w * 0.5 * tn
	var zf: float = d * 0.5 - 0.05
	k.tri(Vector3(-w * 0.5, top, zf), Vector3(w * 0.5, top, zf), Vector3(0.0, ridge, zf), BARN_WOOD.darkened(0.08), MeshKit.KIND_PLAIN, Vector3(0, 0, 1))
	k.tri(Vector3(w * 0.5, top, -zf), Vector3(-w * 0.5, top, -zf), Vector3(0.0, ridge, -zf), BARN_WOOD.darkened(0.08), MeshKit.KIND_PLAIN, Vector3(0, 0, -1))
	# Grande porte de grange (pignon avant).
	k.quad(Vector3(-1.7, 1.6, zf + 0.06), Vector3(1.7, 1.6, zf + 0.06), Vector3(1.7, 4.8, zf + 0.06),
			Vector3(-1.7, 4.8, zf + 0.06), BARN_DARK, MeshKit.KIND_PLAIN, Vector3(0, 0, 1))
	var ov: float = w * 0.25 * 0.5
	var ex: float = w * 0.5 + ov
	var ey: float = top - ov * tn
	var dz: float = d * 0.5 + ov
	for xs: float in [-1.0, 1.0]:
		var n: Vector3 = Vector3(xs * sin(deg_to_rad(35.0)), cos(deg_to_rad(35.0)), 0.0)
		var e0: Vector3 = Vector3(xs * ex, ey, -dz)
		var e1: Vector3 = Vector3(xs * ex, ey, dz)
		var r0: Vector3 = Vector3(0.0, ridge + 0.5, -dz)
		var r1: Vector3 = Vector3(0.0, ridge + 0.5, dz)
		k.quad(e0, r0, r1, e1, ROOF_SNOW, MeshKit.KIND_PLAIN, n)
		k.quad(e0, e1, e1 + Vector3(0, -0.4, 0), e0 + Vector3(0, -0.4, 0), BARN_DARK, MeshKit.KIND_PLAIN, Vector3(xs, 0, 0))
	k.xform = save
