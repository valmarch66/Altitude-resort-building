shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Flocons : un volume qui suit la caméra, chaque flocon y tourne en boucle (aucun calcul côté processeur).
uniform float amount = 0.0;
uniform vec3 tint = vec3(0.9, 0.93, 1.0);
uniform vec3 box = vec3(34.0, 20.0, 34.0);
uniform float reach = 1.0;        // vue d'ensemble : volume et flocons grandissent avec le recul de la caméra
uniform float rain = 0.0;         // 1 : gouttes étirées et rapides
varying float fade;
void vertex() {
	vec3 r = INSTANCE_CUSTOM.xyz;
	float sp = 0.7 + INSTANCE_CUSTOM.w * 0.7;
	vec3 cam = INV_VIEW_MATRIX[3].xyz + -INV_VIEW_MATRIX[2].xyz * box.z * reach * 0.42;
	vec3 bx = box * reach;
	vec3 q = r * bx + reach * vec3(TIME * 0.55 + sin(TIME * 0.8 + r.x * 40.0) * 0.35, -TIME * sp * mix(1.35, 13.0, rain), TIME * 0.22 + cos(TIME * 0.7 + r.z * 30.0) * 0.3);
	q = mod(q - cam, bx) - bx * 0.5;
	float on = step(INSTANCE_CUSTOM.w, amount);
	float size = mix(0.030, 0.072, fract(r.x * 77.0)) * on * reach;
	vec3 up = mix(INV_VIEW_MATRIX[1].xyz * size, vec3(0.045, 1.0, 0.02) * 0.62 * reach * on, rain);
	vec3 w = cam + q + INV_VIEW_MATRIX[0].xyz * VERTEX.x * size * mix(1.0, 0.20, rain) + up * VERTEX.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
	fade = smoothstep(1.2 * reach, 4.0 * reach, -(VIEW_MATRIX * vec4(w, 1.0)).z);
}
void fragment() {
	ALBEDO = mix(tint, vec3(0.62, 0.70, 0.82), rain);
	ALPHA = smoothstep(1.0, 0.25, length(UV * 2.0 - 1.0)) * mix(0.85, 0.34, rain) * fade;
}
