shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// Inverted-hull ink line with roughly constant screen width.
uniform vec3 ink : source_color = vec3(0.07, 0.13, 0.24);
uniform float width = 0.0028;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec2 dir = (PROJECTION_MATRIX * vec4(n, 0.0)).xy;
	clip.xy += normalize(dir + vec2(1e-5)) * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * width * min(clip.w, 30.0);
	POSITION = clip;
}
void fragment() { ALBEDO = ink; }
