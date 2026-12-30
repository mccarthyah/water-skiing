shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec4 styles;
uniform sampler2D mist : filter_linear_mipmap, repeat_enable;
uniform float clock;

void fragment() {
	// Open holes first at the thin, fast-moving outside of the sheet.
	vec2 p = UV * vec2(0.85, 0.42) - vec2(clock * 0.77, 0.0);
	float grain = texture(mist, p).r * 0.7 + texture(mist, p * 3.0).r * 0.3;
	float cut = UV2.x;
	float film = grain + 0.48 - UV.y * 0.53 - UV.x * 0.37;
	// Dense white core breaks into thin streaks and windblown mist above it.
	float streaks = texture(mist, p * vec2(8.0, 1.8)).r;
	film += cut * (0.16 + (streaks - 0.5) * (0.35 + UV.y * 0.43));
	float coverage = smoothstep(0.16, 0.61, film) * (1.0 - smoothstep(0.42, 1.0, UV.x));
	coverage *= 1.0 - smoothstep(0.82, 1.0, UV.y);
	coverage *= smoothstep(0.0, 0.22, UV.y);
	float cutout = smoothstep(0.28, 0.34, coverage);
	vec3 tint = mix(vec3(0.51, 0.84, 0.98), vec3(1.0), smoothstep(0.22, 0.68, grain));
	tint = mix(tint, vec3(0.95, 0.99, 1.0), cut * 0.55);
	ALBEDO = mix(tint, vec3(0.04, 0.76 + 0.48 * grain, 1.0), styles.w);
	ALPHA = mix(coverage, cutout, styles.y) * COLOR.a * (0.9 - 0.22 * styles.z);
}
