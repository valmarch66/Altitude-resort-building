class_name FeatureTips
extends ProgressionSheet
## Lot V : astuces courtes, montrées une seule fois, la première fois que le joueur croise une
## fonctionnalité (éditeur de pistes, Ville, étoiles d'hôtel, Personnaliser, Annuler…). Plutôt qu'un
## long tutoriel : une bulle discrète en haut de la zone libre, « Compris » ou 9 s puis elle s'efface.
## Jamais pendant le tutoriel (file d'attente). Mémoire « déjà vues » : user://tips.cfg (séparée de la
## partie : la sauvegarde de carrière n'est jamais touchée) ; save_path "" = rien d'écrit (tests).

signal tip_shown(id: String)

const TIPS: Dictionary = {
	"piste_editor": ["ÉDITEUR DE PISTES",
		"Glisse le doigt pour tracer. Déplace une épingle pour corriger, « ↔ » élargit le tronçon choisi, ↶ et ↷ annulent ou rétablissent."],
	"piste_edit_existing": ["MODIFIER UNE PISTE",
		"Touche l'arrivée d'une piste existante pour la reprendre : épingles, largeur, puis « Construire »."],
	"undo_build": ["UNE ERREUR ?",
		"« Annuler » à droite rembourse tout pendant 10 s."],
	"placement": ["FANTÔME ROUGE",
		"Impossible ici : la raison est écrite au-dessus. Touche ailleurs pour déplacer le bâtiment."],
	"city": ["LA VILLE",
		"Habitants, emplois et besoins. Logements et services la font grandir ; elle paie des taxes chaque soir."],
	"hotel_stars": ["ÉTOILES D'HÔTEL",
		"Équipements et service font monter les étoiles : la nuit se vend plus cher et attire une clientèle aisée."],
	"customize": ["PERSONNALISER",
		"Style, façade, toit : chaque option change l'allure, et parfois l'attrait ou l'entretien. L'essai est gratuit."],
	"money_stats": ["EN BREF",
		"Touche ton argent pour les chiffres du jour : recettes, visiteurs, satisfaction."],
}
const SHOW_S: float = 9.0
const TIP_MAX_W: float = 330.0

var save_path: String = "user://tips.cfg"
## Faux tant que le tutoriel tourne : les astuces attendent (file).
var can_show: Callable = Callable()
## Zone libre (comme le tutoriel) : func() -> {"top": px, "bottom": px}.
var zone_provider: Callable = Callable()
var _seen: Dictionary = {}
var _queue: Array[String] = []
var _current: String = ""
var _bubble: PanelContainer
var _title: Label
var _text: Label
var _serial: int = 0


func _ready() -> void:
	layer = 18
	super._ready()
	_load()


## Montre l'astuce `id` si elle n'a jamais été vue (ou la met en file). Vrai si elle est nouvelle.
func show_once(id: String) -> bool:
	if not TIPS.has(id) or _seen.has(id) or _queue.has(id) or _current == id:
		return false
	_queue.append(id)
	_pump()
	return true


func was_seen(id: String) -> bool:
	return _seen.has(id)


func current() -> String:
	return _current


func dismiss() -> void:
	if _current == "":
		return
	_current = ""
	_serial += 1
	if _bubble != null:
		_bubble.visible = false
	_pump.call_deferred()


func _process(delta: float) -> void:
	super._process(delta)
	if _current == "" and not _queue.is_empty():
		_pump()


func _pump() -> void:
	if _current != "" or _queue.is_empty():
		return
	if _bubble == null:
		_relayout()   # hors arbre (tests) : contenu construit à la demande
	if can_show.is_valid() and not bool(can_show.call()):
		return
	_current = _queue.pop_front()
	_seen[_current] = true
	_save()
	var t: Array = TIPS[_current]
	_title.text = String(t[0])
	_text.text = AltitudeTheme.wrap_text(String(t[1]), _text.get_theme_font("font"),
			_text.get_theme_font_size("font_size"), _bubble_w() - 28.0)
	_bubble.visible = true
	_place()
	tip_shown.emit(_current)
	_serial += 1
	if is_inside_tree():
		var serial: int = _serial
		get_tree().create_timer(SHOW_S).timeout.connect(func() -> void:
			if serial == _serial:
				dismiss())


func _bubble_w() -> float:
	return minf(safe_rect().size.x - 24.0, TIP_MAX_W)


func _build_content(_c: bool) -> void:
	_bubble = PanelContainer.new()
	_bubble.name = "TipBubble"
	_bubble.theme_type_variation = "BubblePanel"
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE   # la carte reste jouable dessous
	_bubble.visible = false
	root.add_child(_bubble)
	var v: VBoxContainer = make_vbox(2)
	_bubble.add_child(v)
	var th: HBoxContainer = make_hbox(6)
	_title = make_label("", "BubbleTitle")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(_title)
	var ok: Button = make_button("Compris", "SkipButton")
	ok.name = "TipOk"
	ok.pressed.connect(dismiss)
	th.add_child(ok)
	v.add_child(th)
	_text = make_label("", "BubbleLabel")
	v.add_child(_text)


## En haut de la zone libre (sous le HUD et ses pastilles), centrée.
func _place() -> void:
	if _bubble == null or not _bubble.visible:
		return
	var sr: Rect2 = safe_rect()
	var top: float = sr.position.y + 120.0
	if zone_provider.is_valid():
		var z: Dictionary = zone_provider.call()
		top = vp_point_to_pt(Vector2(0.0, float(z.get("top", 0.0)))).y + 8.0
	var w: float = _bubble_w()
	_bubble.size = Vector2(w, 0.0)
	_bubble.size = Vector2(w, _bubble.get_combined_minimum_size().y)
	_bubble.position = Vector2(sr.position.x + (sr.size.x - w) * 0.5, top)


func _load() -> void:
	if save_path == "":
		return
	var cf: ConfigFile = ConfigFile.new()
	if cf.load(save_path) == OK:
		for k: String in cf.get_section_keys("seen") if cf.has_section("seen") else PackedStringArray():
			_seen[k] = true


func _save() -> void:
	if save_path == "":
		return
	var cf: ConfigFile = ConfigFile.new()
	for k: String in _seen:
		cf.set_value("seen", k, true)
	cf.save(save_path)
