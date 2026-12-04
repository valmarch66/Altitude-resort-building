class_name GameAudio
extends Node
## Ambiance sonore : vent en boucle, rumeur de foule (selon les visiteurs présents), cliquetis de la
## remontée la plus proche de la caméra, musique douce, sons d'interface.
##
## Sons générés par tools/gen_audio.py (synthèse, aucun échantillon externe) dans res://audio/.
## Deux bus : « Musique » et « Effets » (ambiances + interface), volumes réglés dans le panneau
## Objectifs et mémorisés dans user://settings.cfg (section [audio]).
## Web / iOS : le navigateur refuse le son avant un geste ; rien ne démarre avant le premier toucher.

signal changed

const MUSIC_BUS: String = "Musique"
const SFX_BUS: String = "Effets"
## Paliers proposés par les boutons (cycle).
const STEPS: Array[float] = [0.0, 0.25, 0.5, 0.75, 1.0]
const SFX: Dictionary = {
	"tap": "res://audio/ui_tap.ogg",
	"build": "res://audio/ui_build.ogg",
	"coins": "res://audio/ui_coins.ogg",
	"objective": "res://audio/ui_objective.ogg",
	"purchase": "res://audio/ui_purchase.ogg",
}
## Écart minimal entre deux lectures d'un même son (s) : pas de mitraillage.
const MIN_GAP: float = 0.06
const POOL: int = 5

var settings_path: String = "user://settings.cfg"
var music_volume: float = 0.5
var sfx_volume: float = 0.75
## Sources lues à chaque image (branchées par main.gd) ; vides = valeurs neutres.
var visitors_source: Callable = Callable()      ## () -> int
var lifts_source: Callable = Callable()         ## () -> Array (de Lift)
var lifts_running_source: Callable = Callable() ## () -> bool
var camera: Camera3D
## Distance caméra → point visé (m) ; règle le mélange (de près la foule, de loin le vent).
var view_distance_source: Callable = Callable()  ## () -> float

var unlocked: bool = false
var _wind: AudioStreamPlayer
var _crowd: AudioStreamPlayer
var _lift: AudioStreamPlayer
var _music: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _next_pool: int = 0
var _streams: Dictionary = {}
var _last_play: Dictionary = {}
var _clock: float = 0.0
var _duck: float = 0.0   ## 1 = musique baissée derrière une fanfare, revient doucement


func _ready() -> void:
	if OS.get_environment("ALTITUDE_SAVE") == "off":
		settings_path = ""
	_ensure_buses()
	_load_settings()
	_wind = _make_loop("res://audio/wind_loop.ogg", SFX_BUS)
	_crowd = _make_loop("res://audio/crowd_loop.ogg", SFX_BUS)
	_lift = _make_loop("res://audio/lift_loop.ogg", SFX_BUS)
	_music = _make_loop("res://audio/music_loop.ogg", MUSIC_BUS)
	for i: int in POOL:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = SFX_BUS
		add_child(p)
		_pool.append(p)
	for k: String in SFX:
		_streams[k] = load(String(SFX[k]))
	_apply_volumes()
	# Tout bouton de l'interface (présent ou à venir) fait un petit « tic ».
	get_tree().node_added.connect(_on_node_added)
	_hook_buttons(get_tree().root)


static func _ensure_bus(bus_name: String) -> int:
	var i: int = AudioServer.get_bus_index(bus_name)
	if i >= 0:
		return i
	AudioServer.add_bus()
	i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, "Master")
	return i


func _ensure_buses() -> void:
	_ensure_bus(MUSIC_BUS)
	_ensure_bus(SFX_BUS)


func _make_loop(path: String, bus: String) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	p.stream = s
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	return p


func _load_settings() -> void:
	if settings_path == "":
		return
	var cf: ConfigFile = ConfigFile.new()
	if cf.load(settings_path) == OK:
		music_volume = clampf(float(cf.get_value("audio", "music", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cf.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)


func _save_settings() -> void:
	if settings_path == "":
		return
	var cf: ConfigFile = ConfigFile.new()
	cf.load(settings_path)   # garde les autres sections (qualité d'image)
	cf.set_value("audio", "music", music_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.save(settings_path)


static func _to_db(v: float) -> float:
	return -80.0 if v <= 0.001 else linear_to_db(v)


func _apply_volumes() -> void:
	var mi: int = AudioServer.get_bus_index(MUSIC_BUS)
	var si: int = AudioServer.get_bus_index(SFX_BUS)
	AudioServer.set_bus_volume_db(mi, _to_db(music_volume))
	AudioServer.set_bus_mute(mi, music_volume <= 0.001)
	AudioServer.set_bus_volume_db(si, _to_db(sfx_volume))
	AudioServer.set_bus_mute(si, sfx_volume <= 0.001)


func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	_apply_volumes()
	_save_settings()
	changed.emit()


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_apply_volumes()
	_save_settings()
	changed.emit()


static func next_step(v: float) -> float:
	for s: float in STEPS:
		if s > v + 0.01:
			return s
	return STEPS[0]


func cycle_music() -> void:
	set_music_volume(next_step(music_volume))


func cycle_sfx() -> void:
	set_sfx_volume(next_step(sfx_volume))


static func percent_label(v: float) -> String:
	return "coupée" if v <= 0.001 else "%d %%" % int(round(v * 100.0))


# --- Démarrage après le premier geste -----------------------------------------------------------

func _input(event: InputEvent) -> void:
	if unlocked:
		return
	if (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed) \
			or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
			or (event is InputEventKey and (event as InputEventKey).pressed):
		unlock()


## Démarre les boucles (premier geste du joueur ; public pour les tests et les captures).
func unlock() -> void:
	if unlocked:
		return
	unlocked = true
	for p: AudioStreamPlayer in [_wind, _crowd, _lift, _music]:
		p.volume_db = -80.0
		p.play(randf() * maxf(p.stream.get_length() - 1.0, 0.0) if p != _music else 0.0)


# --- Effets -------------------------------------------------------------------------------------

## Joue un effet d'interface (« tap », « build », « coins », « objective », « purchase »).
func play(id: String, volume: float = 1.0) -> void:
	if not unlocked or not _streams.has(id) or sfx_volume <= 0.001:
		return
	if _clock - float(_last_play.get(id, -10.0)) < MIN_GAP:
		return
	_last_play[id] = _clock
	var p: AudioStreamPlayer = _pool[_next_pool]
	_next_pool = (_next_pool + 1) % _pool.size()
	p.stream = _streams[id]
	p.volume_db = linear_to_db(clampf(volume, 0.01, 1.0))
	p.pitch_scale = randf_range(0.97, 1.03) if id == "tap" or id == "coins" else 1.0
	p.play()
	# Fanfare : la musique s'efface un instant derrière elle.
	if id == "objective" or id == "purchase":
		_duck = 1.0


func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		_hook_button(n as BaseButton)


func _hook_buttons(n: Node) -> void:
	if n is BaseButton:
		_hook_button(n as BaseButton)
	for c: Node in n.get_children():
		_hook_buttons(c)


func _hook_button(b: BaseButton) -> void:
	if not b.pressed.is_connected(_on_button):
		b.pressed.connect(_on_button)


func _on_button() -> void:
	play("tap", 0.55)


# --- Ambiances ----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	if not unlocked:
		return
	_duck = maxf(_duck - delta * 0.35, 0.0)
	var zoom: float = 0.5   # 0 = au ras du sol, 1 = vue d'ensemble
	var cam_pos: Vector3 = Vector3.ZERO
	var has_cam: bool = camera != null and is_instance_valid(camera)
	if has_cam:
		cam_pos = camera.global_position
	if view_distance_source.is_valid():
		zoom = clampf((float(view_distance_source.call()) - 80.0) / 1600.0, 0.0, 1.0)
	var visitors: int = int(visitors_source.call()) if visitors_source.is_valid() else 0
	# Vent : toujours là, plus présent de loin (au-dessus des crêtes).
	var wind_v: float = lerpf(0.22, 0.55, zoom)
	# Foule : proportionnelle aux visiteurs, s'éteint quand la caméra s'éloigne.
	var crowd_v: float = clampf(float(visitors) / 400.0, 0.0, 1.0) * lerpf(0.6, 0.08, zoom)
	var lift_v: float = 0.0
	var running: bool = bool(lifts_running_source.call()) if lifts_running_source.is_valid() else false
	if has_cam and running and lifts_source.is_valid():
		var best: float = INF
		for l: Variant in lifts_source.call():
			var lift: Lift = l as Lift
			if lift == null:
				continue
			var q: Vector3 = Geometry3D.get_closest_point_to_segment(cam_pos, lift.bottom, lift.top)
			best = minf(best, cam_pos.distance_to(q))
		lift_v = clampf(1.0 - (best - 120.0) / 380.0, 0.0, 1.0) * 0.5
	var music_v: float = 0.45 * (1.0 - 0.6 * _duck)
	_fade_to(_wind, wind_v, delta)
	_fade_to(_crowd, crowd_v, delta)
	_fade_to(_lift, lift_v, delta)
	_fade_to(_music, music_v, delta * 0.4)


## Glissement doux du volume (linéaire) vers la cible.
func _fade_to(p: AudioStreamPlayer, target: float, delta: float) -> void:
	var cur: float = db_to_linear(p.volume_db) if p.volume_db > -79.0 else 0.0
	var v: float = move_toward(cur, target, delta * 0.8)
	p.volume_db = _to_db(v)
