class_name SnowSurface
extends RefCounted
## Matériau partagé du relief enneigé (terrain jouable et décor lointain) : un seul shader, couleurs de
## sommet (sRGB, comme le StandardMaterial d'origine), sans texture ni passe supplémentaire.
## Ce qu'il ajoute à la couleur de sommet, uniquement sur la neige (la roche reste telle quelle) :
## - orientation au soleil : faces tournées vers le soleil légèrement plus chaudes, faces opposées plus
##   bleues (la neige n'est plus un blanc uniforme vu de haut) ;
## - grain doux de neige soufflée (bruit de valeur ~9 m et ~31 m, ±3 %) qui casse les grands aplats ;
## - paillettes : rares points brillants au soleil, qui scintillent quand la caméra bouge (le tirage dépend
##   de la direction de vue), estompés au loin et à l'ombre ; jamais sur la roche.
## - ombres de nuages légers qui glissent lentement sur le relief (bruit animé, ±12 %).
## Étape 14 (lot X, réalisme, esprit carte postale) :
## - congères : rides de neige soufflée allongées en travers du vent, côté abrité bleuté (plaques, pentes douces,
##   estompées au loin et dès qu'elles deviendraient plus fines qu'un pixel) ;
## - sous-bois : masque de densité de la forêt (ForestView) ; la neige sous les massifs passe en bleu-gris
##   froid, les forêts se lisent en masses et la lisière naturelle se dessine ;
## - ombres de nuages en aplats (bord net, teinte bleutée), deux couches qui glissent à des vitesses différentes ;
## - brume de vallée : voile clair au fond de la vallée, au-delà de la station (jamais sur le premier plan),
##   dosé par Atmosphere selon l'heure (matin surtout).
## Coût : quelques opérations par fragment, une seule petite texture (masque forêt), aucun appel de dessin.
## Le soleil est fourni par Atmosphere.set_hour → set_sun().

const SHADER_CODE: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;

uniform vec3 sun_dir = vec3(0.4, 0.6, 0.4);     // vers le soleil (monde)
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.8);
uniform float sun_up = 1.0;                       // 0 la nuit (pas de paillettes)
uniform float sparkle = 1.0;
uniform float grain = 1.0;
uniform float cloud = 1.0;                       // ombres de nuages (0 = ciel dégagé)
// Secteurs du domaine encore à acheter (Domain) : masque monde (R = 1 verrouillé), voile gris + liseré.
uniform sampler2D domain_mask : hint_default_black, filter_linear, repeat_disable;
uniform float domain_size = 2880.0;
uniform float domain_on = 0.0;

// Étape 14 : masque du sous-bois (R = densité d'arbres), brume de vallée, congères.
uniform sampler2D forest_mask : hint_default_black, filter_linear, repeat_disable;
uniform float forest_size = 2880.0;
uniform float forest_on = 0.0;
uniform float drift = 1.0;
uniform float mist = 0.0;
uniform vec3 mist_color : source_color = vec3(0.93, 0.94, 0.97);
uniform float valley_y = 0.0;
uniform float mist_depth = 150.0;

uniform float wrap = 0.45;                       // éclairage enveloppant de la neige (0 = Lambert)
// Étape 15 (retour iPhone) : ombrage de relief « cuit » dans la couleur, indépendant des ombres temps réel
// et de la qualité graphique : faces tournées vers le soleil chaudes, faces opposées bleu froid.
uniform float hillshade = 1.0;
uniform float hillshade_elev = 0.62;              // sinus de la hauteur du soleil fictif (≈ 38°)

varying vec3 w_pos;
varying vec3 w_nrm;
varying float v_snow;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	// Couleurs de sommet exprimées en sRGB (même conversion que StandardMaterial3D).
	// (Compatibility rend en sRGB : pas de conversion, comme le StandardMaterial3D d'origine.)
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / (1.0 + 0.055)), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
	}
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 col = COLOR.rgb;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	// Étape 13 (affiche) : limite neige / roche découpée. La couleur de sommet interpolée passe en dégradé
	// gris d'un sommet à l'autre ; on la tranche au milieu (bord anticrénelé) : la roche redevient sombre,
	// la neige reste blanche, comme les barres rocheuses en aplats des affiches. Sans effet sur la neige
	// pleine (ombres de creux gardées) ni sur la roche pleine.
	float l_rock = OUTPUT_IS_SRGB ? 0.30 : 0.074;
	float l_snow = OUTPUT_IS_SRGB ? 0.58 : 0.30;
	float wcut = clamp((luma - l_rock) / (l_snow - l_rock), 0.0, 1.0);
	float aa = fwidth(wcut) + 0.03;
	float wp = smoothstep(0.5 - aa, 0.5 + aa, wcut);
	float lsafe = max(luma, 1e-3);
	col = mix(col * min(1.0, l_rock * 0.9 / lsafe), col * max(1.0, l_snow / lsafe), wp);
	luma = dot(col, vec3(0.299, 0.587, 0.114));
	// Part de neige : clair (linéaire) ; la roche, plus sombre, n'est pas touchée.
	float snow = OUTPUT_IS_SRGB ? smoothstep(0.50, 0.66, luma) : smoothstep(0.22, 0.40, luma);
	vec3 n = normalize(w_nrm);
	float ndl = dot(n, normalize(sun_dir));
	float dist = length(w_pos - CAMERA_POSITION_WORLD);
	// Orientation : chaud au soleil, bleuté à contre-jour (léger, la lumière fait le reste).
	float facing = smoothstep(-0.3, 0.55, ndl);
	// Étape 10 : côté ombre plus neutre et un peu plus clair (le ciel bleute déjà l'ombre : l'albédo
	// bleuté doublait l'effet et dessinait des stries gris-bleu dans les couloirs du haut).
	vec3 tint = mix(vec3(1.05, 1.05, 1.04), vec3(1.035, 1.0, 0.94), facing);   // étape 13 : crème au soleil
	col = mix(col, col * tint, snow * sun_up);
	// Étape 10 : couloirs et creux du haut de la montagne (couleur de sommet bleutée) : on retire la moitié
	// du bleu et on éclaircit un peu les tons moyens ; le relief reste porté par l'éclairage et la luminance.
	float cool = clamp((col.b - col.r) * 12.0, 0.0, 1.0) * smoothstep(0.0, 0.6, snow);
	float l0 = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(l0) * vec3(1.0, 1.0, 1.02) * 1.06, 0.75 * cool);
	// Grain de neige soufflée (deux échelles), estompé au très loin.
	vec2 q = w_pos.xz;
	float g = vnoise(q / vec2(9.0, 5.0)) * 0.55 + vnoise(q / 31.0 + 7.3) * 0.45;
	float g_k = grain * (1.0 - smoothstep(900.0, 2200.0, dist));
	col *= 1.0 + (g - 0.5) * 0.10 * snow * g_k;
	// Étape 15 : ombrage de relief (hillshade) d'un soleil fictif dans l'azimut du vrai, à hauteur fixe :
	// lisible même sans ombres temps réel (téléphone), sous ciel couvert et vu de dessus. Le sol plat n'est
	// pas touché ; versants à contre-jour bleu froid, versants au soleil crème chaud.
	if (hillshade > 0.001) {
		vec2 az = sun_dir.xz;
		az = length(az) > 1e-3 ? normalize(az) : vec2(0.6, 0.8);
		float ce = sqrt(1.0 - hillshade_elev * hillshade_elev);
		vec3 hl = vec3(az.x * ce, hillshade_elev, az.y * ce);
		float hs = (dot(n, hl) - hillshade_elev) * 2.4;
		float shade = clamp(-hs, 0.0, 1.0);
		float lit = clamp(hs, 0.0, 1.0);
		float hk = hillshade * (1.0 - smoothstep(2600.0, 5200.0, dist) * 0.5);
		col *= mix(vec3(1.0), mix(vec3(0.70, 0.78, 0.94), vec3(0.62, 0.66, 0.78), 1.0 - snow), shade * hk);
		col *= mix(vec3(1.0), vec3(1.035, 1.0, 0.93), lit * hk * snow);
		// Creux et pentes soutenues un peu plus soutenus (relief lisible à plat).
		col *= 1.0 - 0.10 * hk * smoothstep(0.97, 0.70, n.y);
	}
	// Barres rocheuses (étape 9) : strates horizontales et vires enneigées sur la roche ; la neige n'est
	// pas touchée (aucune strie sur les pistes).
	float rk = 1.0 - snow;
	if (rk > 0.01) {
		float sw = vnoise(q / 140.0) * 6.0;
		float strata = vnoise(vec2((q.x + q.y) / 55.0, (w_pos.y + sw) / 2.6)) * 0.65 + vnoise(q / 7.0) * 0.35;
		col *= mix(1.0, 0.72 + strata * 0.5, rk * (1.0 - smoothstep(1400.0, 2600.0, dist) * 0.6));
		float ledge = smoothstep(0.42, 0.62, n.y) * smoothstep(0.45, 0.7, vnoise(vec2(q.x / 9.0, w_pos.y / 1.6)));
		col = mix(col, vec3(0.80, 0.81, 0.84), ledge * rk * 0.8);
	}
	// Étape 14 : congères (rides allongées en travers du vent de nord-ouest, côté abrité bleuté, crête claire).
	if (drift > 0.0 && dist < 900.0) {
		vec2 wd = vec2(0.8, 0.6);
		vec2 wq = vec2(dot(q, wd), dot(q, vec2(-wd.y, wd.x)));
		float ph = (wq.x + vnoise(wq / vec2(60.0, 22.0)) * 16.0) / 11.0;
		float r = fract(ph);
		float lee = smoothstep(0.66, 0.76, r) * (1.0 - smoothstep(0.90, 1.0, r));
		float crest = smoothstep(0.50, 0.64, r) * (1.0 - smoothstep(0.64, 0.68, r));
		float pch = smoothstep(0.42, 0.72, vnoise(wq / vec2(110.0, 45.0) + 2.7)) * smoothstep(0.80, 0.94, n.y);
		pch *= smoothstep(0.35, 0.65, vnoise(wq / vec2(13.0, 34.0) + 5.3));   // rides en tronçons, pas en courbes de niveau
		float dk = drift * pch * snow * (1.0 - smoothstep(350.0, 900.0, dist)) * (1.0 - smoothstep(0.06, 0.22, fwidth(ph)));
		col = mix(col, col * vec3(0.89, 0.93, 1.0), lee * dk * 0.65);
		col = mix(col, col * vec3(1.03, 1.025, 1.0), crest * dk * 0.6);
	}
	// Étape 14 : sous-bois froid sous les massifs (masque ForestView), sur la neige seulement.
	if (forest_on > 0.5) {
		vec2 fuv = w_pos.xz / forest_size;
		if (fuv.x > 0.0 && fuv.y > 0.0 && fuv.x < 1.0 && fuv.y < 1.0) {
			float fm = texture(forest_mask, fuv).r;
			col = mix(col, col * vec3(0.72, 0.80, 0.92), smoothstep(0.08, 0.6, fm) * snow * 0.72);
		}
	}
	// Ombres de nuages en aplats (étape 14) : bord net, teinte bleutée ; deux couches à vitesses différentes.
	vec2 cq = (q + TIME * vec2(5.0, 1.8)) / 330.0;
	float c1 = vnoise(cq) * 0.7 + vnoise(cq * 2.3 + 4.1) * 0.3;
	vec2 cq2 = (q + TIME * vec2(-2.4, 3.6)) / 560.0 + 11.0;
	float c2 = vnoise(cq2) * 0.75 + vnoise(cq2 * 2.1 + 1.7) * 0.25;
	float e1 = fwidth(c1) + 0.012;
	float e2 = fwidth(c2) + 0.012;
	float cl = max(smoothstep(0.66 - e1, 0.66 + e1, c1), smoothstep(0.70 - e2, 0.70 + e2, c2) * 0.6);
	col = mix(col, col * vec3(0.80, 0.85, 0.96), cloud * 0.62 * cl * sun_up);
	// Brume de vallée (étape 14) : au fond de la vallée et au-delà de la station seulement.
	if (mist > 0.001) {
		float mh = 1.0 - smoothstep(valley_y + mist_depth * 0.15, valley_y + mist_depth * 0.8, w_pos.y);
		float md = smoothstep(280.0, 950.0, dist);
		float mw = 0.72 + 0.28 * vnoise(q / 210.0 + TIME * 0.004);
		col = mix(col, mist_color, clamp(mist * mh * md * mw, 0.0, 0.85));
	}
	// Terrain hors domaine : voile gris-bleu léger, frontière nette (liseré laiton d'environ 2 px).
	float locked = 0.0;
	if (domain_on > 0.5) {
		vec2 duv = w_pos.xz / domain_size;
		if (duv.x > 0.0 && duv.y > 0.0 && duv.x < 1.0 && duv.y < 1.0) {
			float lk = texture(domain_mask, duv).r;
			float fw = max(fwidth(lk), 1e-4);
			locked = smoothstep(0.5 - fw, 0.5 + fw, lk);
			float lum = dot(col, vec3(0.299, 0.587, 0.114));
			col = mix(col, vec3(lum) * vec3(0.86, 0.865, 0.88), 0.45 * locked);
			float edge = 1.0 - smoothstep(1.0, 2.2, abs(lk - 0.5) / fw);
			col = mix(col, vec3(0.80, 0.63, 0.33), 0.85 * edge);
		}
	}
	v_snow = snow;
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.8, snow);
	SPECULAR = mix(0.2, 0.32, snow);
	// Paillettes : cellules de 0,55 m ; une sur ~250 allumée, re-tirée selon la direction de vue.
	float sp_k = sparkle * sun_up * (1.0 - cl) * (1.0 - locked) * snow * smoothstep(0.05, 0.45, ndl) * (1.0 - smoothstep(300.0, 600.0, dist));
	if (sp_k > 0.001) {
		vec2 cp = w_pos.xz / 0.55;
		vec2 cell = floor(cp);
		vec3 vdir = normalize(CAMERA_POSITION_WORLD - w_pos);
		float h = hash12(cell + floor(vdir.xz * 9.0) * 17.31);
		float on = step(0.996, h);
		vec2 c = fract(cp) - 0.5 - (vec2(hash12(cell + 3.1), hash12(cell + 9.7)) - 0.5) * 0.4;
		float fw = max(fwidth(cp.x), 1e-3);
		float dotm = 1.0 - smoothstep(0.08, 0.08 + fw * 1.2, length(c));
		EMISSION = sun_color * on * dotm * sp_k * 1.1;
	}
}

// Lumière : diffus « enveloppant » sur la neige (la neige diffuse la lumière dans la masse) : en lumière
// rasante, les flancs des côtes à l'ombre restent clairs au lieu de dessiner de longues stries sombres ;
// le relief reste lisible (le côté au soleil garde tout son éclat). Roche : Lambert, plus contrastée.
// Reflet doux et large (pas de point brillant), atténué par les ombres portées.
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float w = wrap * mix(0.5, 1.0, v_snow);
	float d = clamp((ndl + w) / (1.0 + w), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * d / PI;
	// Étape 10 : lumière renvoyée par la neige alentour (teinte du soleil) dans les faces à l'ombre :
	// les couloirs ne virent plus au gris-bleu du seul ciel ; le relief reste lisible (≤ 22 % du plein soleil).
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(ATTENUATION, 1.0, 0.5) * (1.0 - d) * 0.17 * v_snow / PI;
	vec3 hv = normalize(LIGHT + VIEW);
	float sp = pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 18.0) * mix(0.04, 0.10, v_snow) * clamp(ndl * 3.0, 0.0, 1.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * sp / PI;
}
"""

static var _shader: Shader
static var _terrain: ShaderMaterial


## Matériau du relief (partagé : un seul jeu d'uniformes pour le terrain et le décor lointain).
static func terrain_material() -> ShaderMaterial:
	if _terrain == null:
		_terrain = ShaderMaterial.new()
		_terrain.shader = shader()
	return _terrain


static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	return _shader


## Soleil courant : `to_sun` = direction monde vers le soleil, `up` 0..1 (0 = nuit, pas de paillettes).
## Masque des secteurs verrouillés (Image L8 couvrant la carte, 1 = voilé), ou null pour l'ôter.
static func set_domain_mask(mask: Texture2D, world_size: float) -> void:
	var m: ShaderMaterial = terrain_material()
	m.set_shader_parameter("domain_mask", mask)
	m.set_shader_parameter("domain_size", world_size)
	m.set_shader_parameter("domain_on", 1.0 if mask != null else 0.0)


## Étape 14 : masque du sous-bois (Image L8 couvrant la carte, 1 = forêt dense), ou null pour l'ôter.
static func set_forest_mask(mask: Texture2D, world_size: float) -> void:
	var m: ShaderMaterial = terrain_material()
	m.set_shader_parameter("forest_mask", mask)
	m.set_shader_parameter("forest_size", world_size)
	m.set_shader_parameter("forest_on", 1.0 if mask != null else 0.0)


## Étape 14 : fond de vallée (hauteur monde) et épaisseur de la brume (m).
static func set_valley(floor_y: float, depth: float) -> void:
	var m: ShaderMaterial = terrain_material()
	m.set_shader_parameter("valley_y", floor_y)
	m.set_shader_parameter("mist_depth", depth)
	ForestView.tree_material().set_shader_parameter("valley_y", floor_y)
	ForestView.tree_material().set_shader_parameter("mist_depth", depth)


## Étape 14 : brume de vallée (0..1) et sa teinte, partagées avec les sapins.
static func set_mist(amount: float, color: Color) -> void:
	var m: ShaderMaterial = terrain_material()
	m.set_shader_parameter("mist", amount)
	m.set_shader_parameter("mist_color", color)
	ForestView.tree_material().set_shader_parameter("mist", amount)
	ForestView.tree_material().set_shader_parameter("mist_color", color)


static func set_sun(to_sun: Vector3, color: Color, up: float) -> void:
	var m: ShaderMaterial = terrain_material()
	m.set_shader_parameter("sun_dir", to_sun.normalized())
	m.set_shader_parameter("sun_color", color)
	m.set_shader_parameter("sun_up", clampf(up, 0.0, 1.0))
