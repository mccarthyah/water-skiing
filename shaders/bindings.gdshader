shader_type spatial;
// Paint in board space so the pattern follows the rocker through a flip.
uniform vec2 half_size;
uniform bool twin_tip;
varying vec2 deck;
varying float face;

void vertex() {
	deck = VERTEX.xz / half_size;
	face = NORMAL.y;
}

void fragment() {
	vec2 p = deck;
	float along = twin_tip ? abs(p.y) : -p.y;
	float x = abs(p.x);
	float edge = x / sqrt(max(0.04, 1.0 - 0.96 * pow(max(along, 0.0), 6.0)));
	vec3 carbon = vec3(0.048, 0.091, 0.134);
	vec3 ivory = vec3(0.88, 0.93, 0.96);
	vec3 teal = vec3(0.035, 0.68, 0.68);
	vec3 coral = vec3(1.0, 0.256, 0.075);
	vec3 paint = carbon;
	if (abs(face) > 0.5) {
		float point = along + x * (twin_tip ? 0.21 : 0.092);
		float aa = max(fwidth(point), 0.004);
		paint = mix(carbon, teal, smoothstep(0.60-aa, 0.60+aa, point));
		paint = mix(paint, ivory, smoothstep(0.72-aa, 0.72+aa, point));
		paint = mix(paint, coral, smoothstep(0.87-aa, 0.87+aa, point));
		paint = mix(paint, teal, 1.0 - smoothstep(0.01, 0.01+aa, abs(point-0.535)));
		paint = mix(paint, ivory, smoothstep(0.77, 0.82, edge));
		paint = mix(paint, coral, smoothstep(0.91, 0.95, edge));
		if (face > 0.0) {
			float pad = abs(abs(p.y) - (twin_tip ? 0.37 : 0.0));
			float rubber = (1.0 - smoothstep(0.125, 0.15, pad)) * (1.0 - smoothstep(0.75, 0.8, edge));
			paint = mix(paint, carbon * 0.55, rubber);
		}
	}
	ALBEDO = paint;
	ROUGHNESS = 0.36;
}
