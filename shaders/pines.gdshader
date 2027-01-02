shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D branches : filter_linear_mipmap, repeat_disable;
varying vec3 seed;
varying float distance_to_eye;

void vertex() {
	// Remain upright in both the ride and the mirrored camera.
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 pos = MODEL_MATRIX[3].xyz;
	pos += right * (VERTEX.x * length(MODEL_MATRIX[0].xyz));
	pos.y += VERTEX.y * length(MODEL_MATRIX[1].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
	seed = COLOR.rgb;
	distance_to_eye = length(pos - CAMERA_POSITION_WORLD);
}

void fragment() {
	vec2 uv = vec2(0.25 * UV.x + seed.b, UV.y);
	vec4 texel = texture(branches, uv);
	if (texel.a < 0.31) discard;
	float rim = 1.0 - UV.x;
	float sun = (0.3 + 0.71 * rim) * texel.r + 0.5 * (1.0 - UV.y);
	vec3 needles = mix(vec3(0.075, 0.24, 0.19), vec3(0.43, 0.51, 0.19), seed.r * seed.r);
	vec3 tree = mix(vec3(0.021, 0.081, 0.081), needles, sun * (0.6 + seed.g * 0.63));
	tree = mix(tree, vec3(0.19, 0.14, 0.105), texel.g * 2.0);
	float fog = 1.0 - exp(-0.00196 * distance_to_eye);
	ALBEDO = mix(tree, vec3(0.65, 0.79, 0.91), fog);
}
