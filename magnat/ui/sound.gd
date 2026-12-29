class_name Sound
extends Node
## Sons : musique douce et vent en boucle, petits sons d'interface (tic, pièces, signature, objectif).
## Fichiers repris d'Altitude (générés par synthèse, aucun échantillon externe).
## Web / iOS : rien ne joue avant le premier toucher. Réglage mémorisé dans user://pp_settings.cfg.

const SETTINGS: String = "user://pp_settings.cfg"
const SFX: Dictionary = {
	"tap": "res://audio/ui_tap.ogg",
	"build": "res://audio/ui_build.ogg",
	"coins": "res://audio/ui_coins.ogg",
	"objective": "res://audio/ui_objective.ogg",
	"purchase": "res://audio/ui_purchase.ogg",
}
const MIN_GAP: float = 0.06

var enabled: bool = true
var music_on: bool = true
var unlocked: bool = false
var _music: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _next: int = 0
var _streams: Dictionary = {}
var _last: Dictionary = {}
var _clock: float = 0.0


func _ready() -> void:
	var cf: ConfigFile = ConfigFile.new()
	if OS.get_environment("MAGNAT_SAVE") != "off" and cf.load(SETTINGS) == OK:
		enabled = bool(cf.get_value("audio", "sfx", true))
		music_on = bool(cf.get_value("audio", "music", true))
	_music = _loop("res://audio/music_loop.ogg")
	_wind = _loop("res://audio/wind_loop.ogg")
	for i: int in 4:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for k: String in SFX:
		_streams[k] = load(String(SFX[k]))
	get_tree().node_added.connect(_on_node_added)
	_hook(get_tree().root)


func _loop(path: String) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	p.stream = s
	p.volume_db = -80.0
	add_child(p)
	return p


func _save() -> void:
	if OS.get_environment("MAGNAT_SAVE") == "off":
		return
	var cf: ConfigFile = ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("audio", "sfx", enabled)
	cf.set_value("audio", "music", music_on)
	cf.save(SETTINGS)


func set_enabled(on: bool) -> void:
	enabled = on
	_save()


func set_music(on: bool) -> void:
	music_on = on
	_save()


func _input(event: InputEvent) -> void:
	if unlocked:
		return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		unlocked = true
		_music.play()
		_wind.play(randf() * 10.0)


func play(id: String, vol: float = 1.0) -> void:
	if not unlocked or not enabled or not _streams.has(id):
		return
	if _clock - float(_last.get(id, -10.0)) < MIN_GAP:
		return
	if not is_inside_tree():
		return
	_last[id] = _clock
	var p: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[id]
	p.volume_db = linear_to_db(clampf(vol, 0.01, 1.0)) - 4.0
	p.play()


func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		_hook_button(n as BaseButton)


func _hook(n: Node) -> void:
	if n is BaseButton:
		_hook_button(n as BaseButton)
	for c: Node in n.get_children():
		_hook(c)


func _hook_button(b: BaseButton) -> void:
	if not b.pressed.is_connected(_on_button):
		b.pressed.connect(_on_button)


func _on_button() -> void:
	play("tap", 0.5)


func _process(delta: float) -> void:
	_clock += delta
	if not unlocked:
		return
	# Fondus doux vers le volume voulu.
	var m_target: float = -16.0 if music_on else -80.0
	var w_target: float = -22.0 if enabled else -80.0
	_music.volume_db = move_toward(_music.volume_db, m_target, delta * 30.0)
	_wind.volume_db = move_toward(_wind.volume_db, w_target, delta * 30.0)
