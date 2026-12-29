shader_type spatial;

// Model-local grain and joints stay attached as the bank recycles.
varying vec3 local;
varying vec3 face;

void vertex() {
	local = VERTEX;
	face = NORMAL;
}

float grain(vec2 p) {
	vec3 k = fract(p.xyx * vec3(0.1031, 0.0973, 0.1099));
	k += dot(k, k.yzx + 33.33);
	return fract((k.x + k.y) * k.z);
}

void fragment() {
	vec3 colour = COLOR.rgb;
	float u = abs(face.x) > 0.7 ? local.z : local.x;
	vec2 wall = vec2(u, abs(face.y) > 0.7 ? local.z : local.y);
	ROUGHNESS = 0.79;
	// Vertex alpha marks metal (0), glass (1/3), stone (2/3) or wood (1).
	if (COLOR.a > 0.16 && COLOR.a < 0.5) {
		// The panes reflect a dark treeline beneath a brighter band of sky.
		vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float a = atan(ray.x, ray.z);
		float ridge = 0.05 + sin(a * 9.0) * 0.047 + 0.049 * sin(a * 27.0)
			+ 0.092 * grain(vec2(floor(145.0 * a), 7.0));
		float sky = smoothstep(ridge - 0.04, ridge + 0.04, ray.y);
		ALBEDO = colour * 0.18;
		EMISSION = mix(vec3(0.038, 0.095, 0.101), vec3(0.29, 0.44, 0.56), sky);
		ROUGHNESS = 0.19;
	} else if (COLOR.a > 0.83) {
		float rings = sin(105.0 * wall.y + 2.5 * sin(1.4 * u + wall.y * 17.0));
		float detail = grain(floor(wall * vec2(6.0, 56.0)));
		ALBEDO = colour * (0.83 + 0.048 * rings + 0.14 * (detail - 0.5));
	} else if (COLOR.a > 0.5) {
		vec2 block = wall * vec2(1.47, 3.3);
		block.x += 0.5 * mod(floor(block.y), 2.0);
		vec2 joint = abs(fract(block) - 0.5);
		float mortar = smoothstep(0.44, 0.5, max(joint.x, joint.y));
		ALBEDO = colour * (0.62 + 0.43 * grain(floor(block)) - 0.18 * mortar);
	} else {
		ALBEDO = colour;
		ROUGHNESS = 0.5;
		METALLIC = 0.16;
	}
}
