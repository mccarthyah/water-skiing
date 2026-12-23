shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled, shadows_disabled;

// Two-tone cel shading. Vertex colour multiplies the material colour.
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 haze : source_color = vec3(0.72, 0.91, 0.97);
uniform float haze_start = 70.0;
uniform float haze_end = 420.0;
uniform vec3 shade_tint = vec3(0.48, 0.54, 0.72);
const vec3 SUN = vec3(-0.55, 0.72, 0.42);

varying vec3 v_normal;
varying vec3 v_color;

vec3 to_linear(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }

void vertex() {
	v_normal = MODEL_NORMAL_MATRIX * NORMAL;
	v_color = to_linear(COLOR.rgb);
}

void fragment() {
	vec3 n = normalize(v_normal);
	float l = dot(n, SUN);
	float lit = smoothstep(-0.02, 0.03, l);
	vec3 base = tint * v_color;
	vec3 col = mix(base * shade_tint, base, lit);
	col = mix(col, min(base * 1.18 + 0.04, vec3(1.0)), smoothstep(0.72, 0.76, l));
	float d = length(VERTEX);
	ALBEDO = vec3(0.0);
	EMISSION = mix(col, haze, smoothstep(haze_start, haze_end, d) * 0.85);
}
