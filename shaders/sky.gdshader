shader_type sky;
render_mode use_half_res_pass;
void sky() {
	float y = EYEDIR.y;
	vec3 zen = vec3(0.05, 0.38, 0.78);
	vec3 low = vec3(0.48, 0.81, 0.94);
	vec3 col = mix(low, zen, smoothstep(0.0, 0.7, y));
	float s = dot(EYEDIR, normalize(vec3(-0.42, 0.30, -1.0)));
	col = mix(col, vec3(1.0, 0.95, 0.75), smoothstep(0.9945, 0.9952, s) * 0.35);
	col = mix(col, vec3(1.0, 0.86, 0.35), smoothstep(0.9975, 0.9979, s));
	COLOR = col;
}
