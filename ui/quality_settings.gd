class_name QualitySettings
extends Node
## Qualité d'image : « Auto » (par défaut), « Haute » ou « Économie ». Un niveau (0 = le plus beau,
## 3 = le plus léger) règle la résolution 3D (l'interface reste nette : seul le rendu 3D est mis à
## l'échelle), le MSAA et la taille / douceur des ombres.
##
## Résolution 3D : un iPhone affiche 3 pixels par point ; rendre la 3D à 3 px/pt coûte 9 fois plus
## qu'à 1 px/pt pour un gain à peine visible sur des facettes low-poly. Chaque niveau plafonne donc la
## densité 3D (pixels par point) : niveau 1 = 2 px/pt (échelle 0,67 sur iPhone), niveau 3 = 1,25 px/pt.
##
## Auto : part du niveau 1 sur téléphone / tablette (0 sur ordinateur), mesure le temps d'image par
## fenêtres de 2 s et descend d'un niveau si les images ralentissent (> 22 ms en moyenne deux fenêtres
## de suite), remonte doucement (jamais au-dessus du départ) après 20 s fluides (< 18 ms, 60 i/s tenus).
## Le réglage est mémorisé par appareil (user://settings.cfg ; rien d'écrit si ALTITUDE_SAVE=off).

signal changed

enum Mode { AUTO, HIGH, ECONOMY }

const MODE_NAMES: Array[String] = ["Auto", "Haute", "Économie"]
const LEVELS: int = 4
## Densité 3D maximale (pixels du rendu 3D par point d'écran) par niveau.
const DENSITY_CAP: Array[float] = [3.0, 2.0, 1.6, 1.25]
## Échelle 3D maximale par niveau, même sur un écran peu dense (ordinateur).
const SCALE_CAP: Array[float] = [1.0, 1.0, 0.85, 0.7]
const MSAA: Array[int] = [Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED]
const SHADOW_SIZE: Array[int] = [4096, 2048, 2048, 1024]
const SOFT_SHADOWS: Array[int] = [
	RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
	RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_HARD]
const MIN_SCALE: float = 0.4
const MAX_FPS: int = 60

const WINDOW_S: float = 2.0
const SLOW_MS: float = 22.0
const FAST_MS: float = 18.0       ## ≈ 60 i/s tenus (16,7 ms par image)
const RECOVER_S: float = 20.0
const SETTLE_S: float = 4.0       ## après le démarrage ou un changement : on laisse les shaders se compiler
const HITCH_S: float = 0.25       ## image plus longue : onglet en arrière-plan, chargement (ignorée)

var settings_path: String = "user://settings.cfg"
var mode: Mode = Mode.AUTO
var level: int = 0
## Niveau de départ du mode Auto (et plafond de la remontée).
var base_level: int = 0
## Densité de l'écran (pixels par point) ; 0 = lue sur l'appareil.
var density_override: float = 0.0
## Appareil mobile forcé (tests) : -1 auto.
var mobile_override: int = -1

var _vp: Viewport
var _win_t: float = 0.0
var _win_sum: float = 0.0
var _win_n: int = 0
var _slow_windows: int = 0
var _fast_t: float = 0.0
var _settle: float = SETTLE_S
var _last_avg_ms: float = 0.0
var _changes: int = 0


func _ready() -> void:
	Engine.max_fps = MAX_FPS
	if OS.get_environment("ALTITUDE_SAVE") == "off":
		settings_path = ""
	setup(get_viewport())


## Applique le réglage mémorisé à une vue (appelé par _ready ; public pour les tests).
func setup(vp: Viewport) -> void:
	_vp = vp
	base_level = 1 if is_mobile() else 0
	var m: int = Mode.AUTO
	if settings_path != "":
		var cf: ConfigFile = ConfigFile.new()
		if cf.load(settings_path) == OK:
			m = int(cf.get_value("graphics", "quality", Mode.AUTO))
	set_mode(clampi(m, 0, 2) as Mode, false)


func is_mobile() -> bool:
	if mobile_override >= 0:
		return mobile_override == 1
	return OS.has_feature("mobile") or OS.has_feature("web_ios") or OS.has_feature("web_android") \
			or DisplayServer.is_touchscreen_available()


func density() -> float:
	return density_override if density_override > 0.0 else AltitudeTheme.screen_scale()


func set_mode(m: Mode, save: bool = true) -> void:
	mode = m
	match m:
		Mode.HIGH:
			_set_level(0)
		Mode.ECONOMY:
			_set_level(LEVELS - 1)
		_:
			_set_level(base_level)
	if save and settings_path != "":
		var cf: ConfigFile = ConfigFile.new()
		cf.load(settings_path)
		cf.set_value("graphics", "quality", int(m))
		cf.save(settings_path)


## Mode suivant (Auto → Haute → Économie → Auto) : bouton du panneau Objectifs.
func cycle_mode() -> void:
	set_mode(((int(mode) + 1) % 3) as Mode)


## Échelle du rendu 3D pour un niveau (0,4..1).
func scale_for(lv: int) -> float:
	var l: int = clampi(lv, 0, LEVELS - 1)
	return clampf(minf(DENSITY_CAP[l] / maxf(density(), 0.01), SCALE_CAP[l]), MIN_SCALE, 1.0)


func scale_3d() -> float:
	return scale_for(level)


func _set_level(lv: int) -> void:
	level = clampi(lv, 0, LEVELS - 1)
	_reset_window()
	_settle = SETTLE_S
	_changes += 1
	if _vp != null:
		var s: float = scale_for(level)
		_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		_vp.scaling_3d_scale = s
		_vp.msaa_3d = MSAA[level] as Viewport.MSAA
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_SIZE[level], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(SOFT_SHADOWS[level] as RenderingServer.ShadowQuality)
	changed.emit()


func _reset_window() -> void:
	_win_t = 0.0
	_win_sum = 0.0
	_win_n = 0
	_slow_windows = 0
	_fast_t = 0.0


func _process(delta: float) -> void:
	feed(delta)


## Mesure d'une image (s). Public pour les tests (temps d'image simulés).
func feed(delta: float) -> void:
	if mode != Mode.AUTO:
		return
	if _settle > 0.0:
		_settle -= minf(delta, HITCH_S)
		return
	if delta > HITCH_S:
		return
	_win_t += delta
	_win_sum += delta
	_win_n += 1
	if _win_t < WINDOW_S:
		return
	var avg_ms: float = _win_sum / float(maxi(_win_n, 1)) * 1000.0
	_last_avg_ms = avg_ms
	var t: float = _win_t
	_win_t = 0.0
	_win_sum = 0.0
	_win_n = 0
	if avg_ms > SLOW_MS:
		_fast_t = 0.0
		_slow_windows += 1
		if _slow_windows >= 2 and level < LEVELS - 1:
			_set_level(level + 1)
		return
	_slow_windows = 0
	if avg_ms < FAST_MS and level > base_level:
		_fast_t += t
		if _fast_t >= RECOVER_S:
			_set_level(level - 1)
	else:
		_fast_t = 0.0


## Ligne courte pour le panneau de performance et le bouton du panneau Objectifs.
func summary() -> String:
	var s: String = "Qualité %s" % MODE_NAMES[int(mode)]
	if mode == Mode.AUTO:
		s += " (niveau %d/%d)" % [level + 1, LEVELS]
	return s + " · 3D %d %%" % int(round(scale_3d() * 100.0))


func last_avg_ms() -> float:
	return _last_avg_ms
