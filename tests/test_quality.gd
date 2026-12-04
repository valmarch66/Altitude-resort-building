extends RefCounted
## Qualité d'image : niveaux (résolution 3D, MSAA, ombres), modes Auto / Haute / Économie, baisse
## automatique quand les images ralentissent, remontée prudente.

var runner: Object


func _make(mobile: bool, dens: float) -> QualitySettings:
	var q: QualitySettings = QualitySettings.new()
	q.settings_path = ""
	q.mobile_override = 1 if mobile else 0
	q.density_override = dens
	q.setup(null)
	return q


func test_levels_on_iphone() -> void:
	var q: QualitySettings = _make(true, 3.0)
	runner.check(q.mode == QualitySettings.Mode.AUTO and q.level == 1, "iPhone : Auto, niveau 1 au départ")
	runner.check(absf(q.scale_3d() - 2.0 / 3.0) < 0.01, "3D à 2 px/pt sur un écran ×3 (%.2f)" % q.scale_3d())
	runner.check(q.scale_for(0) == 1.0 and q.scale_for(3) < 0.45 and q.scale_for(3) >= QualitySettings.MIN_SCALE,
			"niveaux : pleine résolution → %.2f" % q.scale_for(3))
	var d: QualitySettings = _make(false, 1.0)
	runner.check(d.level == 0 and d.scale_3d() == 1.0, "ordinateur : niveau 0, pleine résolution")
	runner.check(d.scale_for(3) == 0.7, "ordinateur en économie : 70 %")
	q.free()
	d.free()


func test_auto_drops_when_slow_and_recovers() -> void:
	var q: QualitySettings = _make(true, 3.0)
	for i: int in 60 * 4:
		q.feed(1.0 / 60.0)   # temps de stabilisation
	runner.check(q.level == 1, "60 i/s : on reste au niveau 1")
	for i: int in 30 * 5:
		q.feed(1.0 / 30.0)   # 33 ms : trop lent
	runner.check(q.level == 2, "30 i/s pendant 4 s : niveau 2 (%d)" % q.level)
	for i: int in 30 * 10:
		q.feed(1.0 / 30.0)
	runner.check(q.level == 3, "toujours lent : niveau 3, le plus léger (%d)" % q.level)
	for i: int in 30 * 10:
		q.feed(1.0 / 30.0)
	runner.check(q.level == 3, "jamais au-delà du dernier niveau")
	for i: int in 60 * 30:
		q.feed(1.0 / 60.0)
	runner.check(q.level == 2, "fluide 20 s : remonte d'un niveau (%d)" % q.level)
	for i: int in 60 * 60:
		q.feed(1.0 / 60.0)
	runner.check(q.level == 1, "jamais au-dessus du niveau de départ (%d)" % q.level)
	# Une image isolée très longue (onglet en arrière-plan) n'est pas comptée.
	for i: int in 10:
		q.feed(2.0)
	runner.check(q.level == 1, "pauses ignorées")
	q.free()


func test_fixed_modes() -> void:
	var q: QualitySettings = _make(true, 3.0)
	q.set_mode(QualitySettings.Mode.ECONOMY, false)
	runner.check(q.level == QualitySettings.LEVELS - 1 and q.summary().contains("Économie"), "Économie : niveau le plus léger (%s)" % q.summary())
	for i: int in 60 * 30:
		q.feed(1.0 / 60.0)
	runner.check(q.level == QualitySettings.LEVELS - 1, "Économie : jamais modifié par la mesure")
	q.set_mode(QualitySettings.Mode.HIGH, false)
	for i: int in 20 * 20:
		q.feed(1.0 / 20.0)
	runner.check(q.level == 0, "Haute : reste au niveau 0 même lent")
	q.cycle_mode()
	runner.check(q.mode == QualitySettings.Mode.ECONOMY, "cycle : Haute → Économie")
	q.cycle_mode()
	runner.check(q.mode == QualitySettings.Mode.AUTO and q.level == q.base_level, "cycle : Économie → Auto")
	q.free()


## Réglage mémorisé par appareil (fichier de réglages), relu au démarrage.
func test_mode_is_remembered() -> void:
	var path: String = "user://test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var q: QualitySettings = _make(true, 3.0)
	q.settings_path = path
	q.set_mode(QualitySettings.Mode.ECONOMY)
	var r: QualitySettings = QualitySettings.new()
	r.settings_path = path
	r.mobile_override = 1
	r.density_override = 3.0
	r.setup(null)
	runner.check(r.mode == QualitySettings.Mode.ECONOMY, "réglage relu")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	q.free()
	r.free()
