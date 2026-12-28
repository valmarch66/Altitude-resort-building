shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Flocons : un volume qui suit la caméra, chaque flocon y tourne en boucle (aucun calcul côté processeur).
uniform float amount = 0.0;
uniform vec3 tint = vec3(0.9, 0.93, 1.0);
uniform vec3 box = vec3(34.0, 20.0, 34.0);
varying float fade;
void vertex() {
	vec3 r = INSTANCE_CUSTOM.xyz;
	float sp = 0.7 + INSTANCE_CUSTOM.w * 0.7;
	vec3 cam = INV_VIEW_MATRIX[3].xyz + -INV_VIEW_MATRIX[2].xyz * box.z * 0.42;
	vec3 q = r * box + vec3(TIME * 0.55 + sin(TIME * 0.8 + r.x * 40.0) * 0.35, -TIME * sp * 1.35, TIME * 0.22 + cos(TIME * 0.7 + r.z * 30.0) * 0.3);
	q = mod(q - cam, box) - box * 0.5;
	float on = step(INSTANCE_CUSTOM.w, amount);
	float size = mix(0.022, 0.050, fract(r.x * 77.0)) * on;
	vec3 w = cam + q + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
	fade = smoothstep(1.2, 4.0, -(VIEW_MATRIX * vec4(w, 1.0)).z);
}
void fragment() {
	ALBEDO = tint;
	ALPHA = smoothstep(1.0, 0.25, length(UV * 2.0 - 1.0)) * 0.85 * fade;
}
