shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform bool canyon = false; // UV2.x holds the height above a sloping river
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
varying float height_above_water;
varying vec3 n;
varying float distance_to_eye;

void vertex() {
	vec3 pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	height_above_water = dot(pos, normalize(MODEL_MATRIX[1].xyz));
	if (canyon) height_above_water = COLOR.r < 1.0 ? 0.35 : UV2.x;
	n = MODEL_NORMAL_MATRIX * NORMAL;
	distance_to_eye = length(pos - CAMERA_POSITION_WORLD);
}

void fragment() {
	float shade = texture(detail, UV * vec2(0.031, 0.025)).r;
	float speckle = texture(detail, UV * vec2(0.29, 0.35)).r;
	vec3 col;
	if (COLOR.g < 0.5) {
		float sun = max(dot(normalize(n), vec3(-0.52, 0.62, -0.58)), 0.0);
		col = mix(vec3(0.17, 0.20, 0.23), vec3(0.73, 0.65, 0.54), sun);
		col *= COLOR.r * (0.45 + speckle);
		// Bare granite instead of earth.
		if (canyon) col = mix(col, dot(col, vec3(0.33)) * vec3(0.95, 1.0, 1.06), 0.75) * (0.75 + 0.6 * shade);
	} else if (COLOR.b < 0.5) {
		col = mix(vec3(0.075, 0.12, 0.06), vec3(0.73, 0.75, 0.32), COLOR.r);
	} else {
		float cover = smoothstep(2.8, 7.9, UV.x + 4.0 * (shade - 0.5) + 2.7 * (speckle - 0.5));
		vec3 sand = mix(vec3(0.36, 0.30, 0.22), vec3(0.84, 0.75, 0.57), speckle);
		vec3 grass = mix(vec3(0.09, 0.16, 0.065), vec3(0.48, 0.54, 0.19), shade);
		col = mix(sand, grass, cover) * (0.4 + shade * 0.63 + speckle * 0.46);
		col *= 1.0 - 0.53 * smoothstep(6.0, 15.0, UV.x);
	}
	col *= 0.54 + 0.46 * smoothstep(-0.06, 0.46, height_above_water);
	ALBEDO = mix(col, vec3(0.65, 0.79, 0.91), 1.0 - exp(-0.00196 * distance_to_eye));
}
