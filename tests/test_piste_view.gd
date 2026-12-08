extends RefCounted
## Étape 2 : vue des pistes (PisteView) et dégagement des couloirs (ForestView, RockField). Headless.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


## Points de passage (d = m au-dessus du pied du versant, décalage x) le long d'un secteur du relief.
func _piste(pts_d: Array[Vector2], lane: int = Heightfield.Lane.CENTER) -> Piste:
	var pts: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts_d:
		pts.append(_h().fall_line(p.x, lane) + Vector2(p.y, 0.0))
	return Piste.create(_h(), pts)


## Bleue du secteur central (~620 m).
func _blue() -> Piste:
	return _piste([Vector2(1000, -30), Vector2(850, 40), Vector2(700, -40), Vector2(480, 20)])


## Piste qui traverse le bosquet le plus dense (calculé sur la forêt construite, sans coordonnées figées).
func _forest_piste(trees: PackedVector3Array) -> Piste:
	var best: Vector3 = trees[0]
	var best_n: int = -1
	for i: int in range(0, trees.size(), 7):
		var n: int = 0
		for o: Vector3 in trees:
			if absf(o.x - trees[i].x) < 15.0 and absf(o.z - trees[i].z) < 150.0:
				n += 1
		if n > best_n:
			best_n = n
			best = trees[i]
	return Piste.create(_h(), PackedVector2Array([Vector2(best.x, best.z - 160.0), Vector2(best.x + 10.0, best.z + 160.0)]))


func test_build_preview_commit() -> void:
	PisteView.far_view = false
	var p: Piste = _blue()
	runner.check(p.is_valid(), "piste de test valide : %s" % str(p.errors))
	var v: PisteView = PisteView.new()
	v.build(_h(), p)
	runner.check(v.piste_id == p.id, "piste_id recopié")
	runner.check(v.get_child_count() == 4, "4 nœuds : ruban, jalons, panneaux, étiquettes de pente (%d)" % v.get_child_count())
	var markers: MultiMeshInstance3D = v.get_node("Markers") as MultiMeshInstance3D
	# 2 bords, un jalon tous les 40 m.
	var expected: int = int(p.length / PisteView.MARKER_STEP) * 2
	runner.check(absi(markers.multimesh.instance_count - expected) <= 4, "jalons des deux bords tous les 40 m (%d, attendu ≈ %d)" % [markers.multimesh.instance_count, expected])
	v.set_preview(false)
	runner.check(not markers.visible and not (v.get_node("Signs") as Node3D).visible, "aperçu : jalons et panneaux masqués")
	# Tracé point par point : build + set_preview à chaque point, sans créer de nœud.
	var pts: PackedVector2Array = PackedVector2Array()
	var q: Piste = Piste.new()
	for w: Vector2 in p.waypoints:
		pts.append(w)
		q.waypoints = pts
		q.rebuild(_h())
		v.build(_h(), q)
		v.set_preview(q.is_valid())
	runner.check(v.get_child_count() == 4, "pas de nœud créé pendant l'aperçu (%d)" % v.get_child_count())
	v.commit()
	runner.check(markers.visible and (v.get_node("Signs") as MeshInstance3D).mesh != null, "commit : balisage et panneaux visibles")
	PisteView.far_view = true
	v.refresh_detail()
	runner.check(not markers.visible and (v.get_node("Signs") as Node3D).visible, "vue lointaine : jalons masqués, panneaux gardés")
	PisteView.far_view = false
	v.refresh_detail()
	runner.check(v.triangle_count() <= 12000, "budget ≤ 12 k triangles (%d)" % v.triangle_count())
	var ribbon: MeshInstance3D = v.get_node("Ribbon") as MeshInstance3D
	runner.check(ribbon.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "le ruban ne projette pas d'ombre")
	v.free()


func test_build_is_fast_for_one_km() -> void:
	var p: Piste = _piste([Vector2(1000, -10), Vector2(750, 60), Vector2(450, -60), Vector2(30, 20)])
	runner.check(p.length > 900.0, "tracé d'environ 1 km (%d m)" % int(p.length))
	var v: PisteView = PisteView.new()
	v.build(_h(), p)
	v.set_preview(true)
	var best: int = 1 << 30
	for i: int in 5:
		var t0: int = Time.get_ticks_usec()
		v.build(_h(), p)
		v.set_preview(true)
		best = mini(best, Time.get_ticks_usec() - t0)
	print("    build aperçu 1 km : %.2f ms" % (best / 1000.0))
	runner.check(best < 5000, "build d'aperçu < 5 ms pour 1 km (%.2f ms)" % (best / 1000.0))
	v.free()


func test_ribbon_follows_terrain_facets() -> void:
	var hf: Heightfield = _h()
	var ok: bool = true
	for z: int in range(20, 140, 13):
		for x: int in range(20, 140, 11):
			if absf(PisteView.facet_height(hf, x * hf.cell, z * hf.cell) - hf.height_at_vertex(x, z)) > 0.01:
				ok = false
	runner.check(ok, "hauteur des facettes exacte aux sommets du maillage")
	var v: PisteView = PisteView.new()
	v.build(hf, _blue())
	var verts: PackedVector3Array = ((v.get_node("Ribbon") as MeshInstance3D).mesh.surface_get_arrays(0))[Mesh.ARRAY_VERTEX]
	var worst: float = 0.0
	var banked: float = 0.0
	for p: Vector3 in verts:
		var off: float = p.y - PisteView.facet_height(hf, p.x, p.z) - PisteView.LIFT
		# Étape 12 : seul le bord extérieur des virages est relevé (dévers), jamais sous les facettes.
		worst = maxf(worst, maxf(-off, off - PisteView.BANK_H))
		banked = maxf(banked, off)
	runner.check(worst < 0.01, "ruban posé sur les facettes, dévers ≤ %.1f m (écart %.3f m, dévers max %.2f m)" % [PisteView.BANK_H, worst, banked])
	v.free()


func test_forest_clear_corridor() -> void:
	var hf: Heightfield = _h()
	var forest: ForestView = ForestView.new()
	var clear: Array[Rect2] = [hf.village_rect().grow(10.0), hf.ski_area_rect()]
	forest.build(hf, 7 * 31, 3000, clear)
	var before: PackedVector3Array = forest.get("_origins")
	var path: PackedVector3Array = _forest_piste(before).path
	var hw: float = Piste.WIDTH * 0.5 + 4.0
	var inside: int = 0
	for o: Vector3 in before:
		if ForestView.corridor_distance(path, o.x, o.z) < hw:
			inside += 1
	runner.check(inside > 20, "la piste de test traverse la forêt (%d arbres dans le couloir)" % inside)
	var removed: int = forest.clear_corridor(path, hw)
	runner.check(removed == inside, "retire exactement les arbres du couloir (%d / %d)" % [removed, inside])
	runner.check(forest.tree_count == before.size() - removed, "compte mis à jour (%d)" % forest.tree_count)
	var after: PackedVector3Array = forest.get("_origins")
	var left_inside: int = 0
	for o: Vector3 in after:
		if ForestView.corridor_distance(path, o.x, o.z) < hw:
			left_inside += 1
	runner.check(left_inside == 0 and after.size() == forest.tree_count, "plus aucun arbre dans le couloir, les autres conservés")
	runner.check(forest.instance_total() == forest.tree_count and forest.chunk_count() > 1, "tuiles MultiMesh redimensionnées (%d tuiles)" % forest.chunk_count())
	runner.check(forest.clear_corridor(path, hw) == 0, "deuxième appel : rien à retirer")
	forest.free()


func test_rocks_clear_corridor() -> void:
	var hf: Heightfield = _h()
	var rocks: RockField = RockField.new()
	rocks.build(hf, 7 * 53, 240, [hf.village_rect().grow(10.0)])
	var total: int = rocks.rock_count
	# Couloir large en travers d'une pente rocheuse : on compte ce qui doit partir.
	var a: Vector2 = hf.fall_line(1900.0, Heightfield.Lane.LEFT)
	var b: Vector2 = hf.fall_line(1900.0, Heightfield.Lane.RIGHT)
	var path: PackedVector3Array = PackedVector3Array([Vector3(a.x, 0.0, a.y), Vector3(b.x, 0.0, b.y)])
	var hw: float = 60.0
	var inside: int = 0
	var instances: Array = rocks.get("_instances")
	for list: Array in instances:
		for pair: Array in list:
			var o: Vector3 = (pair[0] as Transform3D).origin
			if ForestView.corridor_distance(path, o.x, o.z) < hw:
				inside += 1
	var removed: int = rocks.clear_corridor(path, hw)
	runner.check(inside > 0 and removed == inside, "retire exactement les rochers du couloir (%d / %d)" % [removed, inside])
	var count: int = 0
	for c: Node in rocks.get_children():
		count += (c as MultiMeshInstance3D).multimesh.instance_count
	runner.check(count == total - removed and rocks.rock_count == count, "MultiMesh et compte à jour (%d)" % count)
	rocks.free()
