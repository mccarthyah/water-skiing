shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
varying vec3 pos;
varying vec3 slope;

void vertex() {
	pos = VERTEX;
	slope = NORMAL;
}

void fragment() {
	vec3 n = normalize(slope);
	if (n.y < 0.0) n = -n;
	vec2 face = vec2(atan(pos.x, -pos.z) * 550.0 + 0.21 * pos.y, pos.y);
	float seams = texture(detail, face * vec2(0.005, 0.002)).r;
	face.x += 18.0 * seams;
	float cracks = texture(detail, face * vec2(0.019, 0.009)).r;
	float gravel = texture(detail, face * 0.092).r;
	float sun = smoothstep(-0.7, 0.74, dot(n, vec3(-0.82, 0.58, -0.05)) + (cracks - 0.5) * 1.14);
	float drift = pos.y + 85.0 * (n.y - 0.75) + 125.0 * (seams - 0.5)
		+ 59.0 * (cracks - 0.5) + 32.0 * (gravel - 0.5);
	float snow = smoothstep(101.0, 123.0, drift);
	vec3 granite = mix(vec3(0.14, 0.22, 0.34), vec3(0.59, 0.57, 0.56), sun);
	granite *= 0.68 + 0.47 * gravel + 0.30 * (cracks - 0.5);
	vec3 ice = mix(vec3(0.56, 0.71, 0.86), vec3(1.0, 0.98, 0.93), sun);
	vec3 peak = mix(granite, ice, snow);
	vec3 forest = mix(vec3(0.06, 0.17, 0.23), vec3(0.18, 0.34, 0.32), sun * gravel);
	peak = mix(forest, peak, smoothstep(51.0, 87.0, pos.y + 24.0 * (cracks - 0.5)));
	float air = smoothstep(288.0, 735.0, length(pos.xz));
	float mist = (0.27 + air * 0.53) * (1.0 - smoothstep(0.0, 195.0, pos.y) * 0.88);
	ALBEDO = mix(peak, vec3(0.70, 0.84, 0.95), mist);
}
