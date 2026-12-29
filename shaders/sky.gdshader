shader_type sky;
render_mode use_half_res_pass;
// The sun sits where Game.SUN_DIR puts the light, so the disc in the sky is
// the same sun that lights the water and the models.
const vec3 SUN = normalize(vec3(-0.52, 0.62, -0.58));
uniform float night = 0.0;
uniform float alpine = 0.0;
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;

vec3 alpine_sky(vec3 ray, float sun) {
	float elevation = max(ray.y, 0.0);
	vec3 blue = mix(vec3(0.90, 0.95, 0.99), vec3(0.12, 0.44, 0.80), 1.0 - exp(-4.4 * elevation));
	blue += vec3(0.28, 0.20, 0.11) * pow(sun, 7.0);
	vec2 uv = 0.096 * ray.xz / (elevation + 0.045);
	float shape = texture(cloud_noise, uv).r;
	float fine = texture(cloud_noise, uv * 3.2).r;
	float cloud = shape + 0.34 * (fine - 0.5);
	float shade = texture(cloud_noise, uv + vec2(0.005, 0.016)).r;
	vec3 cotton = mix(vec3(1.0, 0.99, 0.96), vec3(0.66, 0.76, 0.86), smoothstep(0.5, 0.83, shade));
	return mix(blue, cotton, smoothstep(0.50, 0.74, cloud) * smoothstep(0.05, 0.18, elevation));
}
void sky() {
	float y = EYEDIR.y;
	vec3 zen = vec3(0.05, 0.38, 0.78);
	vec3 low = vec3(0.48, 0.81, 0.94);
	vec3 col = mix(low, zen, smoothstep(0.0, 0.7, y));
	float s = dot(EYEDIR, SUN);
	if (alpine > 0.0) col = mix(col, alpine_sky(EYEDIR, max(s, 0.0)), alpine);
	col = mix(col, vec3(1.0, 0.94, 0.78), pow(max(s, 0.0), 24.0) * 0.16);
	col = mix(col, vec3(1.0, 0.97, 0.88), smoothstep(0.9987, 0.9991, s) * 0.55);
	col = mix(col, vec3(1.0, 0.92, 0.66), smoothstep(0.99955, 0.99975, s));
	if (night > 0.0) {
		vec3 dusk = mix(vec3(0.29, 0.20, 0.48), vec3(0.021, 0.04, 0.16), smoothstep(-0.04, 0.37, y));
		vec2 p = EYEDIR.xy * 78.0;
		vec2 id = floor(p);
		float star = fract(sin(dot(id, vec2(17.83, 77.21))) * 2873.3);
		float size = length(fract(p) - vec2(0.21 + 0.6 * fract(star * 12.0), 0.5));
		dusk += smoothstep(0.87, 1.0, star) * (1.0 - smoothstep(0.0, 0.16, size)) * smoothstep(0.03, 0.18, y);
		float moon = distance(EYEDIR, normalize(vec3(-0.39, 0.265, -1.0)));
		dusk += vec3(0.18, 0.35, 0.54) * exp(-moon * 12.0);
		dusk = mix(dusk, vec3(0.84, 0.98, 1.0), 1.0 - smoothstep(0.053, 0.055, moon));
		col = mix(col, dusk, night);
	}
	COLOR = col;
}
