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
## Coût : quelques opérations par fragment, aucune texture (WebGL2 / Compatibility).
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

uniform float wrap = 0.45;                       // éclairage enveloppant de la neige (0 = Lambert)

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
	// Ombres de nuages légers, très douces, qui glissent lentement (de jour seulement).
	vec2 cq = (q + TIME * vec2(5.0, 1.8)) / 330.0;
	float cl = smoothstep(0.58, 0.86, vnoise(cq) * 0.7 + vnoise(cq * 2.3 + 4.1) * 0.3);
	col *= 1.0 - cloud * 0.12 * cl * sun_up;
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


static func set_sun(to_sun: Vector3, color: Color, up: float) -> void:
	var m: ShaderMaterial = terrain_material()
	m.set_shader_parameter("sun_dir", to_sun.normalized())
	m.set_shader_parameter("sun_color", color)
	m.set_shader_parameter("sun_up", clampf(up, 0.0, 1.0))
