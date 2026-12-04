class_name DomainOverlay
extends CanvasLayer
## Rendu du domaine (lecture seule de Domain, jamais d'écriture) :
## - voile des secteurs à acheter sur le relief (masque passé à SnowSurface : terrain grisé, liseré laiton) ;
## - panneau touchable au centre de chaque secteur fermé (« Versant Soleil · Acheter 30 000 ») qui ouvre
##   une confirmation ; « Acheter » émet buy_requested (la scène débite et ouvre le secteur) ;
## - repère « Sommet 2 858 m » au point culminant ;
## - en mode Pistes / Remontées : altitude sous le doigt, et pour le brouillon altitudes de départ,
##   d'arrivée et dénivelé (« 2 310 m → 1 870 m · 440 m de dénivelé »).

signal buy_requested(sector: int)

const MASK_RES: int = 288                 ## texels par côté (10 m sur la carte de 2 880 m)
const SIGN_MIN_DIST: float = 260.0        ## caméra plus proche : panneaux masqués (on construit)

var heightfield: Heightfield
var domain: Domain
var rig: CameraRig
var build: BuildController               ## lu seulement (outil, brouillon)
var stars_source: Callable               ## () -> int : étoiles de la station
var money_source: Callable               ## () -> int : trésorerie

var root: Control
var _signs: Dictionary = {}              ## secteur -> PanelContainer
var _sign_labels: Dictionary = {}        ## secteur -> Label (ligne prix / condition)
var _summit: PanelContainer
var _summit_pos: Vector3
var _alt_chip: PanelContainer
var _alt_label: Label
var _pointer: Variant = null             ## dernière position écran du doigt / pointeur
var _confirm_layer: CanvasLayer
var _confirm_root: Control
var _confirm: PanelContainer
var _confirm_title: Label
var _confirm_body: Label
var _confirm_reason: Label
var _confirm_buy: Button
var _confirm_sector: int = -1
var _u: float = 1.0
var _theme: Theme


func setup(hf: Heightfield, dom: Domain, p_rig: CameraRig, p_build: BuildController = null) -> void:
	heightfield = hf
	domain = dom
	rig = p_rig
	build = p_build
	var sp: Vector3 = hf.summit_position()
	_summit_pos = sp
	domain.sector_opened.connect(func(_s: int) -> void: refresh())
	if is_inside_tree():
		_build_ui()
		_relayout()
	refresh()


func _ready() -> void:
	layer = 8
	_build_ui()
	get_viewport().size_changed.connect(_relayout)
	_relayout()


## Recalcule le voile et les panneaux (après un achat ou un chargement).
func refresh() -> void:
	if domain == null:
		return
	SnowSurface.set_domain_mask(mask_texture(), heightfield.world_size())
	for s: Variant in _signs:
		(_signs[s] as Control).visible = not domain.is_sector_open(int(s))


## Masque L8 (1 = secteur fermé, dans l'enveloppe du domaine) couvrant toute la carte ; null si tout est ouvert.
func mask_texture() -> Texture2D:
	if domain.locked_sectors().is_empty():
		return null
	var img: Image = Image.create(MASK_RES, MASK_RES, false, Image.FORMAT_L8)
	var w: float = heightfield.world_size()
	for y: int in MASK_RES:
		for x: int in MASK_RES:
			var xz: Vector2 = Vector2((x + 0.5) / MASK_RES, (y + 0.5) / MASK_RES) * w
			var lk: bool = domain.in_veil(xz) and not domain.is_open(xz)
			img.set_pixel(x, y, Color(1, 1, 1) if lk else Color(0, 0, 0))
	return ImageTexture.create_from_image(img)


func _build_ui() -> void:
	if root != null or domain == null:
		return
	_theme = AltitudeTheme.build(true)
	root = Control.new()
	root.name = "DomainOverlayRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme
	add_child(root)
	for s: int in Domain.count():
		if s == Domain.Sector.FRONT:
			continue
		var p: PanelContainer = _chip(true)
		var v: VBoxContainer = VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(v)
		var t: Label = _label(Domain.sector_name(s), 15, AltitudeTheme.SLATE)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t)
		var sub: Label = _label("", 12, AltitudeTheme.BRASS_DARK)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(sub)
		p.gui_input.connect(_on_sign_input.bind(s))
		root.add_child(p)
		_signs[s] = p
		_sign_labels[s] = sub
	_summit = _chip(false)
	_summit.add_child(_label("Sommet %s" % Domain.altitude_text(Domain.display_altitude(heightfield, _summit_pos.y)), 12, AltitudeTheme.SLATE))
	root.add_child(_summit)
	_alt_chip = _chip(false)
	_alt_label = _label("", 13, AltitudeTheme.SLATE)
	_alt_chip.add_child(_alt_label)
	_alt_chip.visible = false
	root.add_child(_alt_chip)
	_build_confirm()


func _build_confirm() -> void:
	_confirm_layer = CanvasLayer.new()
	_confirm_layer.layer = 13
	add_child(_confirm_layer)
	_confirm_root = Control.new()
	_confirm_root.theme = _theme
	_confirm_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_layer.add_child(_confirm_root)
	_confirm = PanelContainer.new()
	_confirm.add_theme_stylebox_override("panel", AltitudeTheme._glass(Color(0.975, 0.978, 0.985, 1.0), AltitudeTheme.BRASS, 1, 18, 12.0))
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.visible = false
	_confirm_root.add_child(_confirm)
	var m: MarginContainer = MarginContainer.new()
	for k: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, 16)
	_confirm.add_child(m)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	_confirm_title = _label("", 20, AltitudeTheme.SLATE)
	v.add_child(_confirm_title)
	_confirm_body = _label("", 14, AltitudeTheme.SLATE_SOFT)
	_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_confirm_body)
	_confirm_reason = _label("", 14, Color("B0452F"))
	_confirm_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_confirm_reason)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(h)
	var cancel: Button = Button.new()
	cancel.text = "Annuler"
	cancel.custom_minimum_size = Vector2(110, 44)
	cancel.pressed.connect(close_confirm)
	h.add_child(cancel)
	_confirm_buy = Button.new()
	_confirm_buy.custom_minimum_size = Vector2(150, 44)
	_confirm_buy.pressed.connect(func() -> void: buy_requested.emit(_confirm_sector))
	h.add_child(_confirm_buy)


func _chip(touch: bool) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = AltitudeTheme._glass(Color(0.975, 0.978, 0.985, 0.90), AltitudeTheme.BRASS if touch else Color(AltitudeTheme.BRASS, 0.5), 1, 12, 6.0)
	sb.content_margin_left = 12.0 if touch else 8.0
	sb.content_margin_right = sb.content_margin_left
	sb.content_margin_top = 5.0 if touch else 3.0
	sb.content_margin_bottom = sb.content_margin_top
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP if touch else Control.MOUSE_FILTER_IGNORE
	return p


func _label(text: String, px: int, col: Color) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _relayout() -> void:
	_u = AltitudeTheme.units_per_pt(get_viewport())
	var vis: Rect2 = get_viewport().get_visible_rect()
	for r: Control in [root, _confirm_root]:
		if r == null:
			continue
		r.position = vis.position
		r.scale = Vector2(_u, _u)
		r.size = vis.size / _u
	_place_confirm()


func _on_sign_input(event: InputEvent, s: int) -> void:
	var tap: bool = (event is InputEventMouseButton and (event as InputEventMouseButton).pressed
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
	if tap:
		open_confirm(s)
		get_viewport().set_input_as_handled()


## Fiche d'achat d'un secteur : description, prix, condition manquante ; « Acheter » si possible.
func open_confirm(s: int) -> void:
	if _confirm == null:
		return
	_confirm_sector = s
	_confirm_title.text = Domain.sector_name(s)
	_confirm_body.text = "%s\nPrix : %s pièces · %d étoiles requises." % [String(Domain.SECTORS[s]["pitch"]),
			Domain._thousands(Domain.sector_price(s)), Domain.sector_stars(s)]
	var why: String = domain.buy_block_reason(s, _stars(), _money())
	_confirm_reason.text = why
	_confirm_reason.visible = why != ""
	_confirm_buy.text = "Acheter · %s" % Domain._thousands(Domain.sector_price(s))
	_confirm_buy.disabled = why != ""
	_confirm.visible = true
	_place_confirm()


func close_confirm() -> void:
	if _confirm != null:
		_confirm.visible = false
	_confirm_sector = -1


func is_confirm_open() -> bool:
	return _confirm != null and _confirm.visible


func _place_confirm() -> void:
	if _confirm == null or _confirm_root == null:
		return
	var w: float = minf(_confirm_root.size.x - 32.0, 420.0)
	_confirm.size = Vector2(w, 0.0)
	_confirm.size = Vector2(w, _confirm.get_combined_minimum_size().y)
	_confirm.position = (_confirm_root.size - _confirm.size) * 0.5


func _stars() -> int:
	return int(stars_source.call()) if stars_source.is_valid() else 0


func _money() -> int:
	return int(money_source.call()) if money_source.is_valid() else 0


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseMotion:
		_pointer = (event as InputEventFromWindow).get("position")


func _process(_delta: float) -> void:
	if root == null or rig == null or rig.camera == null or domain == null:
		return
	var cam: Camera3D = rig.camera
	var tool_id: String = build.tool if build != null else ""
	var show_signs: bool = tool_id != BuildController.TOOL_VILLAGE and rig.distance > SIGN_MIN_DIST
	var stars: int = _stars()
	var money: int = _money()
	for s: Variant in _signs:
		var p: PanelContainer = _signs[s]
		var open: bool = domain.is_sector_open(int(s))
		var a: Vector2 = domain.sector_anchor(int(s))
		var w: Vector3 = Vector3(a.x, heightfield.height_at(a.x, a.y) + 25.0, a.y)
		p.visible = show_signs and not open and _place_at(p, cam, w) and _clear_of_hud(p)
		if p.visible:
			var sub: Label = _sign_labels[s]
			var need: int = Domain.sector_stars(int(s))
			sub.text = ("Acheter · %s" % Domain._thousands(Domain.sector_price(int(s)))) if stars >= need else ("%d étoiles requises" % need)
			sub.add_theme_color_override("font_color", AltitudeTheme.BRASS_DARK if stars >= need and money >= Domain.sector_price(int(s)) else AltitudeTheme.SLATE_SOFT)
	_summit.visible = _place_at(_summit, cam, _summit_pos + Vector3(0, 20, 0)) and _clear_of_hud(_summit)
	_update_altitude_chip(cam, tool_id)


## Hors des bandeaux du HUD (haut et bas).
func _clear_of_hud(c: Control) -> bool:
	var hud: Hud = get_tree().get_first_node_in_group("altitude_hud") as Hud
	if hud == null:
		return true
	return c.position.y > hud.top_reserved_px() / _u and c.position.y + c.size.y < root.size.y - hud.bottom_reserved_px() / _u


## Place un panneau centré au-dessus d'un point 3D ; false s'il est derrière la caméra ou hors écran.
func _place_at(c: Control, cam: Camera3D, w: Vector3) -> bool:
	if cam.is_position_behind(w):
		return false
	var sp: Vector2 = cam.unproject_position(w) / _u
	var sz: Vector2 = c.get_combined_minimum_size()
	c.size = sz
	c.position = sp - Vector2(sz.x * 0.5, sz.y)
	var r: Rect2 = Rect2(Vector2.ZERO, root.size).grow(-8.0)
	return r.encloses(Rect2(c.position, sz))


func _update_altitude_chip(_cam: Camera3D, tool_id: String) -> void:
	var active: bool = tool_id == BuildController.TOOL_PISTES or tool_id == BuildController.TOOL_LIFTS
	if not active:
		_alt_chip.visible = false
		return
	var txt: String = ""
	var top_h: float = NAN
	var bot_h: float = NAN
	if build.draft_lift != null:
		bot_h = build.draft_lift.bottom.y
		top_h = build.draft_lift.top.y
	elif build.draft_piste != null and build.draft_piste.path.size() >= 2:
		top_h = build.draft_piste.path[0].y
		bot_h = build.draft_piste.path[build.draft_piste.path.size() - 1].y
	if not is_nan(top_h):
		var a: String = Domain.altitude_text(Domain.display_altitude(heightfield, top_h if build.draft_lift == null else bot_h))
		var b: String = Domain.altitude_text(Domain.display_altitude(heightfield, bot_h if build.draft_lift == null else top_h))
		# « de … à … » : la police de l'interface n'a pas de flèche (→ s'affichait en carré vide).
		txt = "de %s à %s · %d m de dénivelé" % [a, b, Domain.display_drop(heightfield, top_h, bot_h)]
	elif _pointer != null:
		var g: Variant = rig.screen_to_ground(_pointer as Vector2)
		if g is Vector3:
			var gp: Vector3 = g
			var s: int = domain.sector_at(Vector2(gp.x, gp.z))
			txt = "Altitude %s · %s" % [Domain.altitude_text(Domain.display_altitude(heightfield, gp.y)), Domain.sector_name(s)]
			if not domain.is_sector_open(s):
				txt += " (à acheter)"
	_alt_chip.visible = txt != ""
	if txt == "":
		return
	_alt_label.text = txt
	var sz: Vector2 = _alt_chip.get_combined_minimum_size()
	_alt_chip.size = sz
	var bottom: float = root.size.y - AltitudeTheme.safe_insets_pt().w - 160.0
	var hud: Hud = get_tree().get_first_node_in_group("altitude_hud") as Hud
	if hud != null:
		bottom = root.size.y - hud.bottom_reserved_px() / _u
	# Au-dessus de la barre de construction et de son message (plus hauts que la réserve du HUD) :
	# sinon la pastille passait derrière les boutons Annuler / Construire.
	if build != null and build.bar != null:
		for r: Rect2 in build.bar.panel_rects().values():
			if r.size.y > 0.0 and r.position.y / _u > root.size.y * 0.4:
				bottom = minf(bottom, r.position.y / _u)
	_alt_chip.position = Vector2((root.size.x - sz.x) * 0.5, bottom - 10.0 - sz.y)
