shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec4 styles;
varying float opacity;
varying float mist;

void vertex() {
	// One instance is one slice of a turn. All four corners of a droplet
	// have the same random seed. Keep it fixed as the slice travels aft.
	vec3 start = MODEL_MATRIX[3].xyz;
	vec4 seed = fract(vec4(UV2, VERTEX.z, VERTEX.z * 17.4) + start.x * vec4(1.73, 2.16, 3.19, 4.27));
	float age = INSTANCE_CUSTOM.w;
	float t = age * 0.6;
	float drag = (1.0 - exp(-2.5 * t)) / 2.5;
	vec3 v = INSTANCE_CUSTOM.xyz;
	float fraction = 0.16 + 0.96 * seed.x;
	vec3 p = start;
	p.xz += (v.xz * (0.28 + 0.72 * fraction) + (seed.yz - 0.5) * 5.5) * drag;
	p.y += v.y * fraction * (1.0 - exp(-1.35 * t)) / 1.35 - 4.9 * t * t;
	vec4 centre = VIEW_MATRIX * vec4(p, 1.0);
	mist = step(0.60, seed.w);
	float radius = mix(0.006 + 0.011 * seed.z, 0.055 + 0.31 * t + 0.08 * seed.y, mist);
	vec2 offset = VERTEX.xy * radius;
	vec2 dir = normalize((mat3(VIEW_MATRIX) * v).xy + vec2(0.0001));
	offset.y *= mix(2.15, 1.3, mist);
	centre.xy += mat2(vec2(dir.y, -dir.x), dir) * offset;
	POSITION = PROJECTION_MATRIX * centre;
	opacity = MODEL_MATRIX[0].x * (1.0 - smoothstep(0.34, 1.0, age));
	opacity *= 1.0 - smoothstep(-1.8, -0.5, centre.z);
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float edge = mix(0.65, 0.0, mist);
	float coverage = 1.0 - smoothstep(edge, 1.0, d);
	ALBEDO = mix(vec3(0.93, 0.98, 1.0), vec3(0.08, 0.95, 1.0), styles.w);
	ALPHA = opacity * coverage * mix(0.88, 0.24, mist);
}
