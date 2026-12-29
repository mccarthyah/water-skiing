shader_type sky;
render_mode use_half_res_pass;
// The sun sits where Game.SUN_DIR puts the light, so the disc in the sky is
// the same sun that lights the water and the models.
const vec3 SUN = normalize(vec3(-0.52, 0.62, -0.58));
void sky() {
	float y = EYEDIR.y;
	vec3 zen = vec3(0.05, 0.38, 0.78);
	vec3 low = vec3(0.48, 0.81, 0.94);
	vec3 col = mix(low, zen, smoothstep(0.0, 0.7, y));
	float s = dot(EYEDIR, SUN);
	col = mix(col, vec3(1.0, 0.94, 0.78), pow(max(s, 0.0), 24.0) * 0.16);
	col = mix(col, vec3(1.0, 0.97, 0.88), smoothstep(0.9987, 0.9991, s) * 0.55);
	col = mix(col, vec3(1.0, 0.92, 0.66), smoothstep(0.99955, 0.99975, s));
	COLOR = col;
}
