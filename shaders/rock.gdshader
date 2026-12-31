shader_type spatial;
render_mode cull_disabled;
// Weathered stone for the canyon walls, shore rocks and river boulders. Lit
// by the scene, so every water style uses the same rock.

uniform sampler2D stone : filter_linear_mipmap, repeat_enable; // slope, height, stains
// Walls carry their height above the river in UV2.x. Loose rocks carry the
// height of their centre in COLOR.a, in units of four metres.
uniform bool wall = false;
uniform vec4 tint = vec4(1.0); // for single rocks without instance colours

varying vec3 v_at;
varying vec3 v_normal;
varying float v_height;

void vertex() {
	if (wall) {
		v_at = VERTEX;
		v_height = UV2.x;
	} else {
		// Texture by true size, so big and small rocks share one grain.
		v_at = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		v_at += COLOR.rgb * 37.0;
		v_height = COLOR.a * tint.a * 4.0 + (MODEL_MATRIX * vec4(VERTEX, 0.0)).y;
	}
	v_normal = NORMAL;
}

void fragment() {
	vec3 n = normalize(v_normal);
	vec3 weight = pow(abs(n), vec3(5.0));
	weight /= weight.x + weight.y + weight.z;
	vec3 p = v_at * 0.6;
	vec4 x = texture(stone, p.zy);
	vec4 y = texture(stone, p.xz);
	vec4 z = texture(stone, p.xy);
	vec4 grain = x * weight.x + y * weight.y + z * weight.z;
	vec3 slope = vec3(0.0, x.g - 0.5, x.r - 0.5) * weight.x
		+ vec3(y.r - 0.5, 0.0, y.g - 0.5) * weight.y
		+ vec3(z.r - 0.5, z.g - 0.5, 0.0) * weight.z;
	// Broad stains and lichen from one lookup at a much larger scale.
	vec2 wide = (weight.y > 0.5 ? p.xz : weight.x > 0.5 ? p.zy : p.xy) * 0.16;
	float stain = texture(stone, wide + 0.37).a;

	// Bring the bumped normal into view space without the rock's own scale.
	vec3 bumped = normalize(n + slope * 1.7);
	mat3 frame = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	vec3 world = normalize(frame * bumped);
	NORMAL = normalize(mat3(VIEW_MATRIX) * world);

	vec3 col = COLOR.rgb * tint.rgb * mix(0.62, 1.12, smoothstep(0.05, 0.75, grain.b));
	col *= mix(vec3(0.90, 0.94, 1.0), vec3(1.10, 1.03, 0.93), smoothstep(0.3, 0.7, stain));
	float up = smoothstep(0.25, 0.8, world.y);
	float dry = smoothstep(0.25, 1.05, v_height + (grain.b - 0.5) * 0.9 + (stain - 0.5) * 0.7);
	float lichen = smoothstep(0.56, 0.68, grain.a) * up * dry * smoothstep(0.5, 2.0, v_height);
	col = mix(col, vec3(0.30, 0.32, 0.20) * (0.6 + grain.b), 0.5 * lichen);
	// The splash line is dark, smooth and shiny, with a little algae.
	col *= mix(vec3(0.36, 0.40, 0.38), vec3(1.0), dry);
	ALBEDO = col;
	ROUGHNESS = mix(0.27, 0.93, dry);
	SPECULAR = mix(0.62, 0.28, dry);
	AO = mix(0.75, 1.0, smoothstep(0.1, 0.5, grain.b));
	AO_LIGHT_AFFECT = 0.35;
}
