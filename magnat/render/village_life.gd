class_name VillageLife
extends RefCounted
## Vie du village du Hameau (rendu seulement, ne modifie jamais la simulation) :
##  - abords de chaque maison, fusionnés avec les bâtiments du quartier (aucun appel de dessin en plus) :
##    chemins tassés dans la neige, traces de pas, clôtures, haies enneigées, bonhommes de neige, granges des fermes,
##    tas de neige déblayée et sapins d'ornement devant les immeubles ;
##  - voitures garées (positions, dessinées par un seul MultiMesh) ;
##  - fumée des cheminées et piétons, animés entièrement dans le shader (aucun coût processeur par image).

const FENCE: Color = Color(0.42, 0.29, 0.19)
const PACKED: Color = Color(0.80, 0.82, 0.87)      ## neige tassée (chemins)
const STEP: Color = Color(0.60, 0.66, 0.80)        ## empreintes
const SNOW: Color = Color(0.97, 0.96, 0.95)
const HEDGE: Color = Color(0.13, 0.27, 0.20)
const BARN: Color = Color(0.43, 0.36, 0.30)
const PARCEL_HALF: float = 12.0
const ROAD_SIDE: float = 5.6   ## demi-largeur maximale d'une rue avec trottoir (+ marge)

## Rues de la ville en cours (posé par StationView) : rien ne pousse au milieu d'une chaussée.
static var city: City


## Vrai si un point du monde est sur une rue ou un trottoir. Fonctionne sur le repère local d'un bâtiment.
static func _on_road(b: Building, basis: Basis, lx: float, lz: float) -> bool:
	return city != null and city.on_road(Vector2(b.x, b.z) + Vector2(basis.x.x * lx + basis.z.x * lz, basis.x.z * lx + basis.z.z * lz), 6.4)


## Vrai si le bâtiment reçoit des abords (pas les terrains nus, chantiers, parkings, garages).
static func has_yard(b: Building) -> bool:
	return b.kind in ["chalet", "chalet_luxe", "ferme", "immeuble", "residence", "hotel"]


static func _hash(b: Building, i: int) -> float:
	return float(SimRng.hash2(b.id * 31 + b.style_seed, i, 6061)) / 4294967295.0


## Abords du bâtiment, dans son repère local (origine = plancher à `pad`, +Z = façade côté rue).
## `ground` donne la hauteur du relief en coordonnées monde. Les voitures garées sont ajoutées à `cars`
## (transformations monde).
static func yard(k: MeshKit, b: Building, pad: float, cars: Array[Transform3D]) -> void:
	var basis: Basis = Basis(Vector3.UP, deg_to_rad(b.rot))
	var origin: Vector3 = Vector3(b.x, pad, b.z)
	var gy: Callable = func(lx: float, lz: float) -> float:
		var w: Vector3 = origin + basis * Vector3(lx, 0.0, lz)
		return Terrain.height(w.x, w.z) - pad
	var hw: float = b.w * 0.5
	var hd: float = b.d * 0.5
	if b.kind in ["chalet", "chalet_luxe", "ferme"]:
		var ch: Chalet = BuildingMesh.chalet_for(b, 3.0, 0.0)
		_contact(k, gy, ch.width * 0.5 + 0.3, ch.depth * 0.5 + 0.3)
	else:
		_contact(k, gy, hw + 0.4, hd + 0.4)
	var front: float = PARCEL_HALF - ROAD_SIDE   # bord du trottoir côté parcelle (repère local)
	var side: float = 1.0 if _hash(b, 1) < 0.5 else -1.0
	if b.kind in ["chalet", "chalet_luxe", "ferme"]:
		hw = 6.5 if b.kind == "chalet" else 8.0
		hd = 6.5 if b.kind == "chalet" else 8.5
		# Allée tassée : de la porte au trottoir, puis vers la place de stationnement sur le côté.
		_strip(k, gy, Vector2(0.0, hd + 0.5), Vector2(0.0, front + 0.6), 0.8, PACKED)
		var park_x: float = side * (hw + 3.2)
		if absf(park_x) + 1.4 < PARCEL_HALF:
			_strip(k, gy, Vector2(park_x, front + 0.6), Vector2(park_x, -1.5), 1.5, PACKED)
			if _hash(b, 2) < 0.5 and not _on_road(b, basis, park_x, 0.6):
				_car(b, basis, origin, gy, Vector2(park_x, 0.6), 0.0, cars)
		# Clôture de bois au fond et sur un côté (une maison sur trois), sinon haie de buissons enneigés.
		var hk: float = _hash(b, 4)
		var fx: float = PARCEL_HALF - 0.8
		if hk < 0.45:
			if not _on_road(b, basis, 0.0, -fx):
				_fence(k, gy, Vector2(-fx, -fx), Vector2(fx, -fx))
			if not _on_road(b, basis, -side * fx, 0.0):
				_fence(k, gy, Vector2(-side * fx, -fx), Vector2(-side * fx, front - 0.5))
		else:
			var n: int = 8 + int(hk * 3.0)
			for i: int in n:
				var t: float = (float(i) + 0.5) / float(n)
				var px: float = lerpf(-fx + 1.0, fx - 1.0, t) + (_hash(b, 40 + i) - 0.5) * 0.8
				if _on_road(b, basis, px, -fx + 0.6):
					continue
				var r: float = 0.95 + 0.45 * _hash(b, 20 + i)
				var by: float = float(gy.call(px, -fx + 0.6)) - 0.1
				CivicMesh.dome(k, Vector3(px, by, -fx + 0.6), r, r * 1.0, 9, 3, HEDGE, MeshKit.KIND_PLAIN, r * 0.75)
				CivicMesh.dome(k, Vector3(px + 0.08, by + r * 0.52, -fx + 0.6), r * 0.80, r * 0.58, 10, 3, SNOW, MeshKit.KIND_SNOW, r * 0.60)
		# Bonhomme de neige (une maison sur quatre).
		if _hash(b, 5) < 0.28 and not _on_road(b, basis, -side * (hw + 2.4), -hd - 1.5):
			_snowman(k, Vector3(-side * (hw + 2.4), float(gy.call(-side * (hw + 2.4), -hd - 1.5)), -hd - 1.5), _hash(b, 6))
		# Ferme : grange en bardage gris sur le côté et meule de bois.
		if b.kind == "ferme":
			_barn(k, gy, Vector2(-side * (hw + 1.0), -hd - 0.5), _hash(b, 7))
	else:
		# Immeubles : voitures garées le long du pignon, tas de neige déblayée, sapins d'ornement.
		var px2: float = side * minf(hw + 3.0, PARCEL_HALF - 1.3)
		_strip(k, gy, Vector2(px2, front + 0.6), Vector2(px2, -hd + 1.0), 2.4, PACKED)
		var nc: int = 1 + int(_hash(b, 8) * 1.99)
		for i: int in nc:
			var cz: float = front - 2.8 - float(i) * 4.8
			if cz > -hd:
				_car(b, basis, origin, gy, Vector2(px2, cz), 0.0, cars)
		var hx: float = -side * minf(hw + 1.6, PARCEL_HALF - 1.5)
		for hp: Vector3 in [Vector3(hx, front - 1.0, 1.6), Vector3(hx * 0.95, -hd + 1.5, 1.2)]:
			if not _on_road(b, basis, hp.x, hp.y):
				CivicMesh.dome(k, Vector3(hp.x, float(gy.call(hp.x, hp.y)) - 0.35, hp.y), hp.z, hp.z * 0.72, 12, 4, SNOW, MeshKit.KIND_SNOW, hp.z * 0.8)
		if _hash(b, 9) < 0.7 and not _on_road(b, basis, hx, 0.0):
			CivicMesh.fir(k, Vector3(hx, float(gy.call(hx, 0.0)), 0.0), 3.6 + _hash(b, 10) * 1.5)


## Ombre de contact : la neige s'assombrit en bleu au pied des murs et retrouve sa teinte 2,2 m plus loin.
static func _contact(k: MeshKit, gy: Callable, hx: float, hz: float) -> void:
	var dark: Color = Color(0.80, 0.84, 0.92)
	var clear: Color = Color(0.955, 0.94, 0.915)
	var m: float = 2.2
	var inner: Array[Vector2] = [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	var outer: Array[Vector2] = [Vector2(-hx - m, -hz - m), Vector2(hx + m, -hz - m), Vector2(hx + m, hz + m), Vector2(-hx - m, hz + m)]
	for i: int in 4:
		var j: int = (i + 1) % 4
		var a: Vector3 = _gp(gy, inner[i], 0.05)
		var b: Vector3 = _gp(gy, inner[j], 0.05)
		var c: Vector3 = _gp(gy, outer[j], 0.05)
		var d: Vector3 = _gp(gy, outer[i], 0.05)
		_vtri(k, a, b, c, dark, dark, clear)
		_vtri(k, a, c, d, dark, clear, clear)


static func _gp(gy: Callable, q: Vector2, lift: float) -> Vector3:
	return Vector3(q.x, float(gy.call(q.x, q.y)) + lift, q.y)


## Triangle à couleurs par sommet (dégradé), face vers le haut, genre « neige au sol ».
static func _vtri(k: MeshKit, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var pa: Vector3 = k.xform * a
	var pb: Vector3 = k.xform * b
	var pc: Vector3 = k.xform * c
	var n: Vector3 = (pc - pa).cross(pb - pa)
	if n.y < 0.0:
		var t: Vector3 = pb
		pb = pc
		pc = t
		var tc: Color = cb
		cb = cc
		cc = tc
	for v: Array in [[pa, ca], [pb, cb], [pc, cc]]:
		k.st.set_color(v[1] as Color)
		k.st.set_normal(Vector3.UP)
		k.st.set_uv(Vector2(0.0, MeshKit.KIND_GROUND))
		k.st.add_vertex(v[0] as Vector3)
	k.tri_count += 1


## Bande de neige tassée de a à b (repère local), largeur w, qui suit le relief.
static func _strip(k: MeshKit, gy: Callable, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var len: float = a.distance_to(b)
	if len < 0.5:
		return
	var d: Vector2 = (b - a) / len
	var nrm: Vector2 = Vector2(-d.y, d.x) * w * 0.5
	var n: int = maxi(1, int(len / 3.0))
	for i: int in n:
		var p0: Vector2 = a.lerp(b, float(i) / float(n))
		var p1: Vector2 = a.lerp(b, float(i + 1) / float(n))
		var q: Array[Vector2] = [p0 + nrm, p1 + nrm, p1 - nrm, p0 - nrm]
		var v: Array[Vector3] = []
		for qq: Vector2 in q:
			v.append(Vector3(qq.x, float(gy.call(qq.x, qq.y)) + 0.07, qq.y))
		k.quad(v[0], v[1], v[2], v[3], col, MeshKit.KIND_GROUND, Vector3.UP)


## Empreintes de pas en courbe douce entre a et b.
static func _footsteps(k: MeshKit, gy: Callable, a: Vector2, b: Vector2, h: float) -> void:
	var len: float = a.distance_to(b)
	if len < 1.0:
		return
	var d: Vector2 = (b - a) / len
	var nrm: Vector2 = Vector2(-d.y, d.x)
	var n: int = int(len / 0.7)
	for i: int in n:
		var t: float = float(i) / float(maxi(1, n - 1))
		var p: Vector2 = a.lerp(b, t) + nrm * (sin(t * PI) * (1.5 + h * 2.0) + (0.16 if i % 2 == 0 else -0.16))
		var e: Vector2 = d * 0.12
		var f: Vector2 = nrm * 0.055
		var y: float = float(gy.call(p.x, p.y)) + 0.06
		k.quad(Vector3(p.x - e.x - f.x, y, p.y - e.y - f.y), Vector3(p.x + e.x - f.x, y, p.y + e.y - f.y),
			Vector3(p.x + e.x + f.x, y, p.y + e.y + f.y), Vector3(p.x - e.x + f.x, y, p.y - e.y + f.y), STEP, MeshKit.KIND_GROUND, Vector3.UP)


## Clôture de bois (piquets coiffés de neige, deux lisses) de a à b, posée sur le relief.
static func _fence(k: MeshKit, gy: Callable, a: Vector2, b: Vector2) -> void:
	var len: float = a.distance_to(b)
	var n: int = maxi(1, int(len / 2.4))
	var prev: Vector3 = Vector3.ZERO
	for i: int in n + 1:
		var p: Vector2 = a.lerp(b, float(i) / float(n))
		var y: float = float(gy.call(p.x, p.y))
		var base: Vector3 = Vector3(p.x, y, p.y)
		k.box(base + Vector3(0.0, 0.55, 0.0), Vector3(0.08, 0.6, 0.08), FENCE)
		k.box(base + Vector3(0.0, 1.2, 0.0), Vector3(0.12, 0.06, 0.12), SNOW, MeshKit.KIND_SNOW)
		if i > 0:
			for ry: float in [0.45, 0.9]:
				_beam(k, prev + Vector3(0.0, ry, 0.0), base + Vector3(0.0, ry, 0.0), 0.05, FENCE * 1.15)
			_beam(k, prev + Vector3(0.0, 0.99, 0.0), base + Vector3(0.0, 0.99, 0.0), 0.04, SNOW, MeshKit.KIND_SNOW)
		prev = base


## Poutre de section carrée (demi-côté r) entre deux points.
static func _beam(k: MeshKit, a: Vector3, b: Vector3, r: float, col: Color, kind: float = MeshKit.KIND_PLAIN) -> void:
	var d: Vector3 = b - a
	var side: Vector3 = Vector3(-d.z, 0.0, d.x).normalized() * r
	var up: Vector3 = Vector3(0.0, r, 0.0)
	k.quad(a + up - side, b + up - side, b + up + side, a + up + side, col, kind, Vector3.UP)
	k.quad(a - up + side, b - up + side, b + up + side, a + up + side, col, kind, side)
	k.quad(a - up - side, b - up - side, b + up - side, a + up - side, col, kind, -side)


static func _snowman(k: MeshKit, at: Vector3, h: float) -> void:
	CivicMesh.dome(k, at + Vector3(0.0, -0.05, 0.0), 0.62, 0.62, 12, 4, SNOW, MeshKit.KIND_SNOW)
	CivicMesh.dome(k, at + Vector3(0.0, 0.45, 0.0), 0.5, 0.5, 12, 4, SNOW, MeshKit.KIND_SNOW)
	CivicMesh.dome(k, at + Vector3(0.0, 1.05, 0.0), 0.34, 0.34, 12, 4, SNOW, MeshKit.KIND_SNOW)
	# Bonnet et écharpe colorés, nez carotte.
	var hat: Color = [Color(0.70, 0.13, 0.14), Color(0.16, 0.30, 0.55), Color(0.18, 0.42, 0.28)][int(h * 2.99)]
	CivicMesh.dome(k, at + Vector3(0.0, 1.25, 0.0), 0.3, 0.32, 6, 2, hat)
	CivicMesh.cyl(k, at + Vector3(0.0, 0.78, 0.0), Vector3.UP, 0.4, 0.16, 8, hat * 1.1)
	CivicMesh.cyl(k, at + Vector3(0.0, 1.07, 0.3), Vector3(0.0, 0.0, 1.0), 0.06, 0.3, 5, Color(0.95, 0.48, 0.12), MeshKit.KIND_PLAIN, true, Color(0, 0, 0, 0), 0.0)


## Grange de ferme : bardage gris en planches, toit à deux pans enneigé, porte de grange, bois empilé.
static func _barn(k: MeshKit, gy: Callable, c: Vector2, h: float) -> void:
	var y: float = float(gy.call(c.x, c.y))
	var hx: float = 2.6
	var hz: float = 3.2
	var wall_h: float = 3.2
	var base: Vector3 = Vector3(c.x, y, c.y)
	k.box(base + Vector3(0.0, 0.25, 0.0), Vector3(hx + 0.1, 0.45, hz + 0.1), Color(0.55, 0.52, 0.48))
	k.box(base + Vector3(0.0, wall_h * 0.5 + 0.6, 0.0), Vector3(hx, wall_h * 0.5, hz), BARN, MeshKit.KIND_PLAIN, true)
	# Planches verticales du bardage (couvre-joints).
	for side: float in [-1.0, 1.0]:
		var z: float = -hz + 0.4
		while z < hz:
			k.box(base + Vector3(side * (hx + 0.03), wall_h * 0.5 + 0.6, z), Vector3(0.03, wall_h * 0.5, 0.06), BARN * 0.78)
			z += 0.8
	k.box(base + Vector3(0.0, 1.6, hz + 0.04), Vector3(1.1, 1.0, 0.05), BARN * 0.65)
	k.box(base + Vector3(0.0, 1.6, hz + 0.08), Vector3(1.0, 0.05, 0.03), BARN * 1.2)
	var saved: Transform3D = k.xform
	k.xform = Transform3D(Basis.IDENTITY, base + Vector3(0.0, 0.6, 0.0))
	Chalet.snow_roof(k, hx + 0.8, hz + 0.7, wall_h + hx * tan(deg_to_rad(30.0)), tan(deg_to_rad(30.0)), 0.22, 0.55, Color(0.33, 0.25, 0.19), int(h * 1000.0), BARN * 0.7)
	k.xform = saved
	# Bûches empilées contre le pignon.
	k.box(base + Vector3(0.0, 0.55, -hz - 0.55), Vector3(hx * 0.8, 0.55, 0.42), Color(0.45, 0.31, 0.20), MeshKit.KIND_PLAIN, true, Color(0.78, 0.62, 0.42))
	k.box(base + Vector3(0.0, 1.15, -hz - 0.55), Vector3(hx * 0.8 + 0.05, 0.07, 0.47), SNOW, MeshKit.KIND_SNOW)


static func _car(b: Building, basis: Basis, origin: Vector3, gy: Callable, at: Vector2, rot: float, cars: Array[Transform3D]) -> void:
	var w: Vector3 = origin + basis * Vector3(at.x, 0.0, at.y)
	var y: float = Terrain.height(w.x, w.z)
	var bs: Basis = (basis * Basis(Vector3.UP, rot + (PI if _hash(b, 30 + int(at.y)) < 0.5 else 0.0))).scaled(Vector3(1.12, 1.12, 1.12))
	cars.append(Transform3D(bs, Vector3(w.x, y + 0.05, w.z)))


# =============================================================================================
# Fumée des cheminées : quads face caméra, montée, dérive et fondu calculés par le shader.
# =============================================================================================

const SMOKE_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 smoke_col : source_color = vec3(0.86, 0.87, 0.90);
uniform vec3 wind = vec3(4.5, 0.0, 1.2);
varying float fade;
varying float shade;
varying float vdist;
void vertex() {
	float ph = INSTANCE_CUSTOM.x;
	float t = fract(TIME * 0.055 + ph);
	vec3 base = MODEL_MATRIX[3].xyz;
	float size = mix(1.7, 6.4, t) * INSTANCE_CUSTOM.y;
	vec3 off = wind * t * t * 1.6 + vec3(sin(t * 7.0 + ph * 40.0) * 0.5, t * 14.0, cos(t * 5.0 + ph * 23.0) * 0.4);
	vec3 r = INV_VIEW_MATRIX[0].xyz;
	vec3 u = INV_VIEW_MATRIX[1].xyz;
	vec3 w = base + off + (r * VERTEX.x + u * VERTEX.y) * size;
	vec4 vp = VIEW_MATRIX * vec4(w, 1.0);
	vdist = -vp.z;
	POSITION = PROJECTION_MATRIX * vp;
	fade = smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.35, 1.0, t));
	shade = 0.82 + 0.18 * t;
}
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = dot(d, d);
	float a = (1.0 - smoothstep(0.1, 1.0, r)) * fade * 0.30 * smoothstep(18.0, 45.0, vdist);
	ALBEDO = smoke_col * shade * (0.92 + 0.08 * d.y);
	ALPHA = a;
}
"""


static func smoke(chimneys: PackedVector3Array) -> MultiMeshInstance3D:
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var mat: ShaderMaterial = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = SMOKE_SHADER
	mat.shader = sh
	q.material = mat
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	var per: int = 16
	mm.instance_count = chimneys.size() * per
	for i: int in chimneys.size():
		for j: int in per:
			var n: int = i * per + j
			mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, chimneys[i]))
			var ph: float = (float(j) + float(SimRng.hash2(i, j, 707) % 1000) / 1000.0 * 0.6) / float(per)
			mm.set_instance_custom_data(n, Color(ph, 0.85 + 0.3 * float(SimRng.hash2(i, 3, 709) % 100) / 100.0, 0.0, 0.0))
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-500.0, -100.0, -500.0), Vector3(1000.0, 400.0, 1000.0))
	return mi


# =============================================================================================
# Piétons : petits personnages en anorak qui marchent sur les trottoirs (aller-retour sur un tronçon).
# La transformation d'instance porte le départ (origine) et le trajet (colonne X) ; INSTANCE_CUSTOM : phase et
# couleur de l'anorak. Tout le mouvement est calculé dans le shader.
# =============================================================================================

const WALKER_SHADER: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley, skip_vertex_transform;
// Tenues : 11 lignes de 4 teintes (manteau, pantalon, bonnet et écharpe, sac), puis les teintes fixes (peau, chaussures).
uniform vec3 pal[44];
uniform float night = 0.0;
varying vec3 base;
varying float ao;
varying float snowy;
void vertex() {
	vec3 seg = MODEL_MATRIX[0].xyz;
	vec3 start = MODEL_MATRIX[3].xyz;
	float len = max(length(seg.xz), 1.0);
	float ph = INSTANCE_CUSTOM.x;
	float size = INSTANCE_CUSTOM.z;
	float speed = INSTANCE_CUSTOM.w;
	float u = fract(TIME * speed / (2.0 * len) + ph);
	float s = u < 0.5 ? u * 2.0 : 2.0 - u * 2.0;
	// Demi-tour en douceur au bout du trottoir.
	float turn = smoothstep(0.0, 0.03, u) - smoothstep(0.5, 0.53, u);
	vec3 d = normalize(vec3(seg.x, 0.0, seg.z));
	float a = (1.0 - turn) * 3.14159;
	vec3 side0 = vec3(-d.z, 0.0, d.x);
	vec3 f = d * cos(a) + side0 * sin(a);
	vec3 r = vec3(f.z, 0.0, -f.x);
	float w = TIME * speed * 6.2 / size + ph * 60.0;
	float swing = sin(w) * sign(VERTEX.x);
	vec3 q = VERTEX;
	float leg = step(0.5, UV.x) * step(UV.x, 1.5);
	float arm = step(1.5, UV.x);
	// Cuisse puis genou : la jambe arrière se plie, le pied se lève.
	float drop = max(0.84 - q.y, 0.0);
	float ang = 0.44 * swing * leg;
	float knee = max(-cos(w) * sign(VERTEX.x), 0.0) * leg * max(0.45 - q.y, 0.0);
	q.z += drop * ang - knee * 0.75;
	q.y += drop * ang * ang * 0.5 + knee * 0.35;
	float hang = max(1.36 - q.y, 0.0);
	q.z -= hang * 0.42 * swing * arm;
	q.y += abs(cos(w)) * 0.028 - 0.014;
	q *= size;
	vec3 p = start + seg * s + r * q.x + f * q.z + vec3(0.0, q.y, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(r * NORMAL.x + f * NORMAL.z + vec3(0.0, NORMAL.y, 0.0), 0.0)).xyz);
	int role = int(UV.y + 0.5);
	base = role > 0 ? pal[int(INSTANCE_CUSTOM.y + 0.5) * 4 + role - 1] : pow(COLOR.rgb, vec3(2.2));
	ao = COLOR.a;
}
void fragment() {
	ALBEDO = base * mix(0.55, 1.0, ao);
	// Liseré de contre-jour : la silhouette se détache de la neige comme du bitume.
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = vec3(0.55, 0.62, 0.75) * rim * 0.10 * (1.0 - night);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
"""

const SKI_WALKER: int = 2   ## le passant aux skis sur l'épaule
const WALKER_MODELS: Array[String] = ["passant_a", "passant_b", "passant_c", "passant_d"]
const WALKER_SLOTS: Dictionary = {"coat": 1, "trousers": 2, "fabric_a": 3, "fabric_b": 3, "shutter": 4, "letters": 4}
static var walker_mat: ShaderMaterial


## Promeneur du kit alpin, au format lu par WALKER_SHADER : UV.x = 1 jambes, 2 bras ; UV.y = rôle dans la tenue.
static func walker_mesh(model: String = "passant_a") -> ArrayMesh:
	var d: Dictionary = KitMesh.raw(model)
	var p: PackedVector3Array = d["p"]
	var s: PackedByteArray = d["s"]
	var ao: PackedByteArray = d["a"]
	var col: PackedColorArray = PackedColorArray()
	var uv: PackedVector2Array = PackedVector2Array()
	var tall: float = 0.0
	for q: Vector3 in p:
		tall = maxf(tall, q.y)
	var k: float = 1.895 / maxf(tall, 0.5)      # tous les modèles sont ramenés à la même taille : l'instance fixe la sienne
	for i: int in p.size():
		var slot: String = KitMesh.SLOTS[s[i]]
		var c: Color = (KitMesh.BASE[slot] as Array)[2] as Color
		c.a = float(ao[i]) / 255.0
		col.append(c)
		p[i] *= k
		var part: float = 0.0
		if p[i].y < 0.84:
			part = 1.0
		elif absf(p[i].x) > 0.205 and p[i].y < 1.36 and slot in ["coat", "tyre"]:
			part = 2.0
		uv.append(Vector2(part, float(WALKER_SLOTS.get(slot, 0))))
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = d["n"]
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = d["i"]
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


static func _walker_material() -> ShaderMaterial:
	if walker_mat == null:
		walker_mat = ShaderMaterial.new()
		var sh: Shader = Shader.new()
		sh.code = WALKER_SHADER
		walker_mat.shader = sh
		var pal: PackedVector3Array = PackedVector3Array()
		for i: int in KitLook.OUTFITS.size():
			var o: Array = KitLook.OUTFITS[i]
			for hex: String in [o[0], o[1], o[2], (KitLook.OUTFITS[(i + 4) % KitLook.OUTFITS.size()] as Array)[0]]:
				var l: Color = Color(hex).srgb_to_linear()
				pal.append(Vector3(l.r, l.g, l.b))
		walker_mat.set_shader_parameter("pal", pal)
	return walker_mat


## Boîte dont les sommets portent UV = (jambe, teinte).
static func _kbox(k: MeshKit, c: Vector3, h: Vector3, col: Color, leg: float, tint: float) -> void:
	var p: Array[Vector3] = []
	for i: int in 8:
		p.append(c + Vector3(h.x * (1.0 if i & 1 else -1.0), h.y * (1.0 if i & 2 else -1.0), h.z * (1.0 if i & 4 else -1.0)))
	var faces: Array[Array] = [[2, 3, 7, 6, Vector3.UP], [0, 2, 6, 4, Vector3.LEFT], [1, 3, 7, 5, Vector3.RIGHT],
		[0, 1, 3, 2, Vector3.FORWARD], [4, 5, 7, 6, Vector3.BACK]]
	for f: Array in faces:
		k.tri(p[int(f[0])], p[int(f[1])], p[int(f[2])], col, tint, f[4] as Vector3, leg, leg, leg)
		k.tri(p[int(f[0])], p[int(f[2])], p[int(f[3])], col, tint, f[4] as Vector3, leg, leg, leg)


## Piétons sur les trottoirs des rues (runs = rues droites densifiées) : seuls, à deux ou en famille, au plus `max_n`.
## `blocked` écarte un tronçon (rond-point, passage à niveau). Un appel de dessin par silhouette.
## Sans neige, plus personne ne porte de skis sur l'épaule : le modèle aux skis laisse place au promeneur.
static func walkers_season(root: Node3D, summer: float) -> void:
	for n: Node in root.get_children():
		var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
		if int(mm.get_meta("model", -1)) == SKI_WALKER:
			mm.mesh = walker_mesh(WALKER_MODELS[0 if summer > 0.5 else SKI_WALKER] + "_l")


static func walkers(runs: Array[PackedVector2Array], max_n: int, blocked: Callable = Callable()) -> Node3D:
	var xfs: Array[Array] = [[], [], [], []]
	var total: int = 0
	var idx: int = 0
	for run: PackedVector2Array in runs:
		if run.size() < 2 or total >= max_n:
			continue
		var a: Vector2 = run[0]
		var b: Vector2 = run[run.size() - 1]
		var length: float = a.distance_to(b)
		var d: Vector2 = (b - a) / maxf(length, 0.001)
		var nrm: Vector2 = Vector2(-d.y, d.x)
		var pieces: int = maxi(1, int(length / 24.0))
		for pi: int in pieces:
			idx += 1
			var h: float = float(SimRng.hash2(idx, 5, 8181) % 1000) / 1000.0
			if h < 0.22:
				continue
			var side: float = 1.0 if h > 0.62 else -1.0
			# On s'arrête avant les carrefours : personne ne traverse au milieu des voitures.
			var c0: Vector2 = a.lerp(b, float(pi) / float(pieces)) + d * 4.6
			var c1: Vector2 = a.lerp(b, float(pi + 1) / float(pieces)) - d * 4.6
			if blocked.is_valid() and (bool(blocked.call(c0)) or bool(blocked.call(c1))):
				continue
			var group: int = 1 + (1 if h > 0.45 else 0) + (1 if h > 0.86 else 0)
			var pace: float = 1.0 + 0.35 * float(SimRng.hash2(idx, 6, 8181) % 100) / 100.0
			for gi: int in group:
				var lat: float = 4.10 + 0.80 * float(gi % 2) + 0.2 * h
				var lag: float = 0.75 * float(gi / 2) - 0.25 * float(gi % 2)
				var p0: Vector2 = c0 + nrm * side * lat - d * lag
				var p1: Vector2 = c1 + nrm * side * lat - d * lag
				var y0: float = Terrain.height(p0.x, p0.y) + 0.42
				var y1: float = Terrain.height(p1.x, p1.y) + 0.42
				var seg: Vector3 = Vector3(p1.x - p0.x, y1 - y0, p1.y - p0.y)
				var kid: bool = gi == 2
				var model: int = 3 if kid else SimRng.hash2(idx, 20 + gi, 8282) % 3
				if model == 2 and h < 0.40:
					model = 0
				var outfit: int = SimRng.hash2(idx, 9 + gi, 8282) % KitLook.OUTFITS.size()
				var size: float = 0.80 if kid else 1.10 + 0.12 * float(SimRng.hash2(idx, 40 + gi, 8282) % 100) / 100.0
				# Colonne X = trajet ; Y et Z unitaires (le shader ne s'en sert pas pour la taille).
				var bs: Basis = Basis(seg, Vector3.UP, Vector3(-seg.z, 0.0, seg.x).normalized())
				xfs[model].append([Transform3D(bs, Vector3(p0.x, y0, p0.y)), Color(h * 7.0, float(outfit), size, pace)])
				total += 1
			if total >= max_n:
				break
	var root: Node3D = Node3D.new()
	for mi2: int in WALKER_MODELS.size():
		var list: Array = xfs[mi2]
		if list.is_empty():
			continue
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = walker_mesh(WALKER_MODELS[mi2] + "_l")
		mm.set_meta("model", mi2)
		mm.instance_count = list.size()
		for i: int in list.size():
			mm.set_instance_transform(i, list[i][0] as Transform3D)
			mm.set_instance_custom_data(i, list[i][1] as Color)
		var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _walker_material()
		mi.custom_aabb = AABB(Vector3(-500.0, -100.0, -500.0), Vector3(1000.0, 400.0, 1000.0))
		root.add_child(mi)
	return root


# =============================================================================================
# Prés du Hameau : mazots (petites granges d'alpage) et clôtures de pré à moitié enfouies, posés sur les
# parcelles encore vides ; ils disparaissent quand la parcelle est zonée, achetée ou bâtie (comme les sapins).
# =============================================================================================

## Mazot : soubassement de pierre, madriers gris, toit enneigé. Origine au sol, faîtage selon Z.
static func mazot_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var hx: float = 2.2
	var hz: float = 2.7
	k.box(Vector3(0.0, -0.2, 0.0), Vector3(hx + 0.1, 0.75, hz + 0.1), Color(0.56, 0.53, 0.49))
	k.box(Vector3(0.0, 1.8, 0.0), Vector3(hx, 1.25, hz), BARN, MeshKit.KIND_PLAIN, true)
	for sx: float in [-1.0, 1.0]:
		var z: float = -hz + 0.35
		while z < hz:
			k.box(Vector3(sx * (hx + 0.03), 1.8, z), Vector3(0.03, 1.25, 0.05), BARN * 0.75)
			z += 0.7
	k.box(Vector3(0.0, 1.5, hz + 0.04), Vector3(0.6, 0.95, 0.04), BARN * 0.6)
	k.box(Vector3(0.0, 2.5, -hz - 0.04), Vector3(0.3, 0.3, 0.04), BARN * 0.5)
	Chalet.snow_roof(k, hx + 0.7, hz + 0.6, 3.05 + hx * tan(deg_to_rad(32.0)), tan(deg_to_rad(32.0)), 0.2, 0.6, Color(0.32, 0.24, 0.18), 5, BARN * 0.7)
	# Congère contre le pignon exposé.
	CivicMesh.dome(k, Vector3(0.0, -0.05, -hz - 0.4), hx + 0.6, 1.0, 7, 2, SNOW, MeshKit.KIND_GROUND, 1.3)
	return k.commit()


## Clôture de pré : 7 piquets sur 18 m, une lisse, coiffes de neige ; le bas est noyé dans la neige.
static func meadow_fence_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var n: int = 7
	for i: int in n:
		var x: float = -9.0 + 18.0 * float(i) / float(n - 1)
		var lean: float = 0.05 * sin(float(i) * 2.3)
		k.box(Vector3(x + lean, 0.45, 0.0), Vector3(0.07, 0.7, 0.07), FENCE * 0.9)
		k.box(Vector3(x + lean, 1.18, 0.0), Vector3(0.11, 0.05, 0.11), SNOW, MeshKit.KIND_SNOW)
	_beam(k, Vector3(-9.0, 0.85, 0.0), Vector3(9.0, 0.85, 0.0), 0.05, FENCE)
	_beam(k, Vector3(-9.0, 0.93, 0.0), Vector3(9.0, 0.93, 0.0), 0.035, SNOW, MeshKit.KIND_SNOW)
	return k.commit()


## Blocs de rocher enneigés et deux arbustes (groupe d'environ 6 m).
static func boulders_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var rock: Color = Color(0.50, 0.48, 0.47)
	for e: Vector4 in [Vector4(0.0, 0.0, 1.3, 0.9), Vector4(1.7, 0.8, 0.8, 0.6), Vector4(-1.4, 1.1, 0.6, 0.45)]:
		CivicMesh.dome(k, Vector3(e.x, -0.1, e.y), e.z, e.w * 1.3, 5, 2, rock)
		CivicMesh.dome(k, Vector3(e.x - 0.08, e.w * 0.75, e.y + 0.05), e.z * 0.78, e.w * 0.5, 5, 1, SNOW, MeshKit.KIND_SNOW)
	for t: Vector3 in [Vector3(-2.4, 0.0, -1.2), Vector3(2.2, 0.0, -1.6)]:
		CivicMesh.dome(k, t, 0.9, 1.1, 6, 2, HEDGE)
		CivicMesh.dome(k, t + Vector3(0.0, 0.6, 0.0), 0.75, 0.55, 6, 1, SNOW, MeshKit.KIND_SNOW)
	return k.commit()


## Candidats décor des prés : [0 = mazot | 1 = clôture | 2 = rochers, Transform3D] pour chaque parcelle (tirage fixe).
static func meadow_candidates() -> Array[Array]:
	var out: Array[Array] = []
	for p: int in City.parcel_count():
		var c: Vector2 = City.center(p)
		var h: float = float(SimRng.hash2(p, 1, 3131) % 10000) / 10000.0
		var h2: float = float(SimRng.hash2(p, 2, 3131) % 10000) / 10000.0
		if h < 0.13:
			var o: Vector2 = Vector2(h2 - 0.5, float(SimRng.hash2(p, 3, 3131) % 1000) / 1000.0 - 0.5) * 9.0
			var at: Vector2 = c + o
			var rot: float = (0.0 if h2 < 0.5 else PI * 0.5) + (h2 - 0.5) * 0.3
			out.append([0, Transform3D(Basis(Vector3.UP, rot), Vector3(at.x, Terrain.height(at.x, at.y) - 0.1, at.y))])
		elif h < 0.21:
			var at3: Vector2 = c + Vector2(h2 - 0.5, float(SimRng.hash2(p, 4, 3131) % 1000) / 1000.0 - 0.5) * 12.0
			out.append([2, Transform3D(Basis(Vector3.UP, h2 * TAU), Vector3(at3.x, Terrain.height(at3.x, at3.y) - 0.2, at3.y))])
		elif h < 0.36:
			var along_x: bool = h2 < 0.5
			var off: float = (h2 * 2.0 - floorf(h2 * 2.0) - 0.5) * 12.0
			var at2: Vector2 = c + (Vector2(0.0, off) if along_x else Vector2(off, 0.0))
			var rot2: float = 0.0 if along_x else PI * 0.5
			out.append([1, Transform3D(Basis(Vector3.UP, rot2), Vector3(at2.x, Terrain.height(at2.x, at2.y) - 0.15, at2.y))])
	return out
