// Fonctions partagées par les matières de la rue témoin.
float hsh(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
// Bruit lu dans une trame de 256 points au lieu d'être calculé : même dessin, une seule lecture (téléphones).
global uniform sampler2D noise_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	return texture(noise_tex, (i + f * f * (3.0 - 2.0 * f) + 0.5) / 256.0).r;
}
float fbm(vec2 p) { return vnoise(p) * 0.55 + vnoise(p * 2.13 + 7.1) * 0.30 + vnoise(p * 4.41 + 3.7) * 0.15; }
// Ombres de nuages qui glissent sur la vallée : la lumière bouge même quand rien d'autre ne bouge.
vec3 clouds_on(vec2 p) {
	float n = vnoise(p / 210.0 + TIME * vec2(0.011, 0.006)) * 0.7 + vnoise(p / 83.0 + TIME * vec2(0.019, 0.008)) * 0.3;
	return mix(vec3(0.66, 0.72, 0.84), vec3(1.05, 1.035, 1.0), smoothstep(0.34, 0.60, n));
}
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
// Normale (espace vue) perturbée par une texture, sans tangentes : le repère vient des dérivées à l'écran.
vec3 bump(vec3 n, vec3 vpos, vec2 uv, vec2 t, float k) {
	vec3 px = dFdx(vpos);
	vec3 py = dFdy(vpos);
	vec2 ux = dFdx(uv);
	vec2 uy = dFdy(uv);
	vec3 a = cross(py, n);
	vec3 b = cross(n, px);
	vec3 tt = a * ux.x + b * uy.x;
	vec3 bb = a * ux.y + b * uy.y;
	float m = inversesqrt(max(max(dot(tt, tt), dot(bb, bb)), 1e-12));
	t = (t * 2.0 - 1.0) * k;
	return normalize(tt * m * t.x - bb * m * t.y + n);
}

// Lumière de proximité du village (render/near_light.gd).
global uniform sampler2D near_occ : hint_default_black, filter_linear, repeat_disable;
global uniform sampler2D near_lamp : hint_default_black, filter_linear, repeat_disable;
global uniform float near_night;
global uniform vec4 bounce : source_color;      // lumière renvoyée par la neige au soleil
const vec3 WARM = vec3(1.0, 0.60, 0.27);
vec2 near_uv(vec2 p) { return (p + vec2(320.0, 224.0)) / 640.0; }
// Pied des murs : le ciel est caché, l'ombre est froide.
vec3 near_ao(vec2 p) {
	float o = texture(near_occ, near_uv(p)).r;
	return mix(vec3(1.0), vec3(0.52, 0.58, 0.69), smoothstep(0.02, 0.55, o));
}
vec3 lamp_on(vec2 p) {
	if (near_night < 0.02) { return vec3(0.0); }
	float l = texture(near_lamp, near_uv(p)).r;
	return WARM * (1.0 - exp(-l * l * 2.6)) * 1.15 * near_night;
}
