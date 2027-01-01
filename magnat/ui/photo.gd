class_name Photo
extends Control
## Carte postale d'un bien ou d'un équipement : rendu du vrai modèle 3D du jeu (tools/thumbs.gd), coins arrondis, recadré pour remplir.

var tex: Texture2D
var radius: float = 12.0
var frame: Color = Color(0, 0, 0, 0)
var shade: float = 0.0          ## fondu bleu nuit vers le bas, pour écrire par-dessus


## Image du bâtiment tel qu'il existe dans le village (modèle et style de la région).
static func id_for(b: Building) -> String:
	var m: String = KitLook.model_for(b) if b != null else ""
	if m == "":
		return "terrain"
	return "commerce" if m == "boutique" else m


## Image d'un article du catalogue de construction, dans le style du village.
static func id_for_item(id: String) -> String:
	var m: String = VillageLook.local("boutique" if id == "commerce" else id)
	return m if has(m) else id


static func has(id: String) -> bool:
	return id != "" and ResourceLoader.exists(_path(id))


## « dom/xxx » : illustration d'un grand domaine (assets/domaines) ; sinon, un bien du village.
static func _path(id: String) -> String:
	return "res://assets/domaines/%s.webp" % id.substr(4) if id.begins_with("dom/") else "res://assets/biens/%s.webp" % id


static func make(id: String, px: Vector2, r: float = 12.0) -> Photo:
	var p: Photo = Photo.new()
	p.tex = load(_path(id)) as Texture2D if has(id) else null
	p.radius = r
	p.custom_minimum_size = px
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _draw() -> void:
	if tex == null or size.x < 2.0 or size.y < 2.0:
		return
	var r: float = minf(radius, minf(size.x, size.y) * 0.5)
	var pts: PackedVector2Array = PackedVector2Array()
	for c: int in 4:
		var o: Vector2 = [Vector2(size.x - r, r), Vector2(size.x - r, size.y - r), Vector2(r, size.y - r), Vector2(r, r)][c] as Vector2
		for k: int in 7:
			pts.append(o + Vector2.from_angle(-PI * 0.5 + PI * 0.5 * (float(c) + float(k) / 6.0)) * r)
	# Recadrage centré : l'image remplit toujours la carte sans se déformer.
	var t: Vector2 = tex.get_size()
	var s: float = maxf(size.x / t.x, size.y / t.y)
	var vis: Vector2 = size / (t * s)
	var org: Vector2 = (Vector2.ONE - vis) * 0.5
	var uv: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		uv.append(org + p / size * vis)
	draw_colored_polygon(pts, Color.WHITE, uv, tex)
	if shade > 0.0:
		# Fondu suivi point par point sur le même contour arrondi, sans texture ni nœud en plus.
		var inner: PackedVector2Array = PackedVector2Array()
		var y0: float = size.y * 0.34
		inner.append(Vector2(0.0, y0))
		inner.append(Vector2(size.x, y0))
		for q: Vector2 in pts:
			if q.y > size.y * 0.5:
				inner.append(q)
		var cols: PackedColorArray = PackedColorArray()
		for q2: Vector2 in inner:
			cols.append(Color(Kit.INK, shade * smoothstep(y0, size.y * 0.92, q2.y)))
		draw_polygon(inner, cols)
	if frame.a > 0.0:
		pts.append(pts[0])
		draw_polyline(pts, frame, 1.5, true)
