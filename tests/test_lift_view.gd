extends RefCounted
## Étape 2 : vue des remontées (LiftView), vérifications headless — construction, aperçu,
## validation, nombre d'agrès, budget de triangles, absence de fuite de nœuds, animation.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


## Point sur l'axe du secteur central, à d m (horizontaux) au-dessus du pied du versant, décalé de
## side m en x. Repères : Heightfield.difficulty_band (vert ≈ 30–450, bleu ≈ 620–1030…).
func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d) + Vector2(side, 0.0)


func _chair() -> Lift:
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20, 40.0), _up(980, 40.0))
	l.id = 2
	return l


func _tbar() -> Lift:
	var l: Lift = Lift.create(_h(), Lift.Kind.TBAR, _up(20, -70.0), _up(330, -70.0))
	l.id = 1
	return l


func test_build_and_commit_both_kinds() -> void:
	for l: Lift in [_tbar(), _chair()]:
		runner.check(l.is_valid(), "remontée de test valide : %s" % str(l.errors))
		var v: LiftView = LiftView.new()
		v.heightfield = _h()
		v.build(l)
		runner.check(v.lift_id == l.id, "lift_id repris de la simulation")
		runner.check(v.carrier_count == l.carrier_count(), "un agrès par emplacement (%d / %d)" % [v.carrier_count, l.carrier_count()])
		v.set_preview(true)
		var carriers: MultiMeshInstance3D = v.get_node("Carriers")
		runner.check(not carriers.visible, "aperçu : pas d'agrès animés")
		runner.check((v.get_node("Structure") as GeometryInstance3D).material_override != null, "aperçu : matériau fantôme")
		v.set_preview(false)
		v.commit()
		runner.check(carriers.visible, "après validation : agrès visibles")
		runner.check((v.get_node("Structure") as GeometryInstance3D).material_override == null, "après validation : matériaux normaux")
		runner.check(carriers.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "agrès sans ombre portée")
		runner.check((v.get_node("Structure") as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "gares et pylônes avec ombre")
		runner.check(carriers.multimesh.instance_count == l.carrier_count(), "MultiMesh dimensionné")
		v.free()


func test_rebuild_is_fast_and_does_not_leak() -> void:
	var v: LiftView = LiftView.new()
	v.heightfield = _h()
	var l: Lift = _chair()
	v.build(l)
	v.set_preview(true)
	var nodes: int = v.get_child_count()
	var t0: int = Time.get_ticks_usec()
	for i: int in 20:
		v.build(l)
		v.set_preview(i % 2 == 0)
	var ms: float = (Time.get_ticks_usec() - t0) / 20000.0
	runner.check(v.get_child_count() == nodes and nodes == 5, "pas de nœud créé à la reconstruction (%d)" % v.get_child_count())
	runner.check(ms < 5.0, "reconstruction d'une ligne de ~1 km en %.2f ms (< 5 ms)" % ms)
	v.free()


func test_triangle_budget() -> void:
	for l: Lift in [_tbar(), _chair()]:
		var v: LiftView = LiftView.new()
		v.heightfield = _h()
		v.build(l)
		v.commit()
		var worst: int = 0
		for step: int in 12:
			v._process(1.7)
			worst = maxi(worst, v.triangle_count())
		runner.check(worst <= 15000, "budget ≤ 15 k triangles (%d, %d skieurs)" % [worst, v.riders_visible])
		runner.check(v.riders_visible > 0, "des skieurs montent")
		v.free()


func test_animation_and_pause() -> void:
	var v: LiftView = LiftView.new()
	v.build(_tbar())   # sans relief : profil interpolé entre les pieds
	v.commit()
	v.time_scale = 0.0
	var before: float = v._phase
	v._process(1.0)
	runner.check(v._phase == before, "pause : time_scale = 0 fige l'animation")
	v.time_scale = 2.0
	v._process(1.0)
	runner.check(absf(v._phase - before - 6.0) < 0.001, "vitesse = spec speed × time_scale (%.2f m)" % (v._phase - before))
	v.free()


func test_riders_are_deterministic() -> void:
	var a: LiftView = LiftView.new()
	var b: LiftView = LiftView.new()
	for v: LiftView in [a, b]:
		v.heightfield = _h()
		v.build(_chair())
		v.commit()
		v._process(3.3)
	runner.check(a.riders_visible == b.riders_visible, "même état, mêmes skieurs (%d)" % a.riders_visible)
	a.free()
	b.free()
