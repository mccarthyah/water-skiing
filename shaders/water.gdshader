shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Height and foam from WaveField. See wave_field.gd for the packed layout.
// The water is lit by hand from the same sun that lights the models, so the
// shader keeps its own sky, haze and sparkle.
uniform sampler2D field_prev : filter_nearest, repeat_disable;
uniform sampler2D field_cur : filter_nearest, repeat_disable;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform bool realistic = false;
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform sampler2D lake_view : filter_linear, repeat_disable;
uniform bool reflect_scene = false;
uniform float phase = 0.0;
uniform float travel = 0.0; // metres travelled, wrapped at 200
uniform float clock = 0.0;
uniform vec4 rider_shadow = vec4(0.0, 0.0, 1.0, 0.0); // x, z, radius, opacity
uniform vec4 boat_shadow = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec3 camera_pos = vec3(0.0, 3.0, 25.0);
uniform vec3 sun_dir = vec3(-0.52, 0.62, -0.58);
uniform vec3 sun_color = vec3(1.0, 0.95, 0.86);
uniform vec3 deep : source_color = vec3(0.03, 0.42, 0.63);
uniform vec3 mid : source_color = vec3(0.07, 0.60, 0.77);
uniform vec3 light : source_color = vec3(0.30, 0.80, 0.88);
uniform vec3 haze : source_color = vec3(0.72, 0.91, 0.97);

varying float v_h;
varying float v_foam;
varying vec3 v_normal;
varying vec3 v_pos;

const int LANE = 20;
const int COLS = 80;
const int ROWS = 72;
const float TAU_200 = 0.0314159265; // 2 pi / 200 m, so travel can wrap

float cell(int i, int j, int layer) {
	if (i < 0 || i >= COLS || j < 0 || j >= ROWS) return 0.0;
	ivec2 p = ivec2(i % LANE, j + layer * ROWS);
	return mix(texelFetch(field_prev, p, 0)[i / LANE], texelFetch(field_cur, p, 0)[i / LANE], phase);
}

// Keep identical to Game.chop()
float chop(vec2 p) {
	return 0.045 * sin(TAU_200 * (9.0 * p.x + 14.0 * p.y) + clock * 1.6)
		+ 0.035 * sin(TAU_200 * (-17.0 * p.x + 21.0 * p.y) + clock * 2.1)
		+ 0.02 * sin(TAU_200 * (31.0 * p.x + 40.0 * p.y) + clock * 3.0);
}

void vertex() {
	vec3 p = VERTEX;
	int i = int(round((p.x + 19.75) * 2.0));
	int j = int(round((p.z + 5.5) * 2.0));
	bool inside = abs(p.x) < 20.0 && p.z > -5.6 && p.z < 30.1;
	float h = 0.0;
	vec2 grad = vec2(0.0);
	v_foam = 0.0;
	if (inside) {
		h = cell(i, j, 0);
		grad = vec2(cell(i + 1, j, 0) - cell(i - 1, j, 0), cell(i, j + 1, 0) - cell(i, j - 1, 0));
		v_foam = cell(i, j, 1);
		// Lip of steep crests breaks into foam
		v_foam += smoothstep(0.55, 1.5, length(grad)) * smoothstep(0.3, 1.1, h) * 0.95;
	}
	vec2 w = vec2(p.x, p.z - travel);
	float near = 1.0 - smoothstep(40.0, 90.0, length(p.xz));
	// Beyond the solver the mesh spacing grows too large to resolve chop.
	if (realistic) {
		near = 1.0 - smoothstep(19.0, 37.0, length(p.xz));
	}
	float c0 = chop(w) * near;
	grad += vec2(chop(w + vec2(0.5, 0.0)) - chop(w - vec2(0.5, 0.0)), chop(w + vec2(0.0, 0.5)) - chop(w - vec2(0.0, 0.5))) * near;
	h += c0;
	// Keep the churned hump behind the transom from hiding the boat
	h *= mix(1.0, mix(0.15, 1.0, smoothstep(3.0, 9.0, p.z)), smoothstep(3.0, 1.6, abs(p.x)));
	// The planing hull keeps water out of the cockpit
	float hull = smoothstep(1.25, 0.95, abs(p.x)) * smoothstep(-3.9, -3.0, p.z) * smoothstep(2.6, 2.2, p.z);
	h = mix(h, min(h, -0.05), hull);
	p.y = h;
	v_h = h;
	vec3 n = normalize(vec3(-grad.x, 1.0, -grad.y));
	v_normal = n;
	v_pos = p;
	VERTEX = p;
	NORMAL = n;
}

vec3 cartoon_water(vec2 w, float dist) {
	float n1 = texture(cells, w * 0.08 + vec2(clock * 0.008, 0.0)).r;
	float n2 = texture(cells, w * 0.2 - vec2(0.0, clock * 0.02)).r;
	float detail = (n1 - 0.5) * 0.16 + (n2 - 0.5) * 0.08;

	vec3 n = normalize(v_normal);
	float diff = clamp(dot(n, normalize(sun_dir)), 0.0, 1.0);
	// Faces turned away from the sun fall into shadow, lit by the sky
	float band = smoothstep(-0.05, 0.10, diff);
	vec3 shade = mix(vec3(0.30, 0.42, 0.58), vec3(1.0), band);

	// Tone chosen by height and chop; facing is handled by the light above
	float t = diff * 0.25 + v_h * 0.35 + detail + 0.18;
	float aa = fwidth(t) + 0.012;
	vec3 col = mix(deep, mid, smoothstep(0.10 - aa, 0.10 + aa, t));
	col = mix(col, light, smoothstep(0.42 - aa, 0.42 + aa, t));
	col = col * shade + vec3(0.15, 0.25, 0.33) * (1.0 - band);
	// Warm light on the sunward faces
	col += sun_color * smoothstep(0.55, 1.0, diff) * 0.22;

	// Grazing angles pick up the sky
	vec3 view = normalize(camera_pos - v_pos);
	float fres = pow(1.0 - clamp(dot(view, n), 0.0, 1.0), 3.0);
	col = mix(col, vec3(0.62, 0.80, 0.92), fres * 0.45 * (0.55 + 0.45 * band));

	// Sun glints
	float glint = texture(cells, w * vec2(0.35, 0.13) + vec2(0.0, clock * 0.03)).r;
	col = mix(col, vec3(1.0), smoothstep(0.93, 0.97, glint + diff * 0.22) * 0.42 * smoothstep(100.0, 25.0, dist));

	// Contact shadows, so height above the water can be judged
	vec2 sd = (v_pos.xz - rider_shadow.xy) / rider_shadow.z;
	col = mix(col, deep * 0.55, smoothstep(1.0, 0.85, length(sd)) * rider_shadow.w);
	vec2 bd = (v_pos.xz - boat_shadow.xy) / boat_shadow.z;
	col = mix(col, deep * 0.5, smoothstep(1.0, 0.85, length(bd)) * boat_shadow.w);

	// Foam: threshold cellular noise against the foam density
	float lace = n2 * 0.6 + texture(cells, w * 0.45).r * 0.4;
	float edge = 1.0 - clamp(v_foam, 0.0, 1.0);
	float f = smoothstep(edge - 0.05, edge + 0.05, lace * 0.85 + 0.12) * step(0.04, v_foam);
	float rim = smoothstep(edge - 0.18, edge - 0.10, lace * 0.85 + 0.12) * step(0.08, v_foam);
	col = mix(col, light * 1.12, rim * 0.8);
	col = mix(col, vec3(0.97, 1.0, 1.0), f);

	return col;
}

// The mirrored camera looks up by the angle the main camera looks down.
// Project the reflected ray into that view, fading to sky beyond its edges.
vec3 reflection(vec3 ray, vec3 eye, mat4 view_projection) {
	vec3 sky = mix(vec3(0.69, 0.86, 0.95), vec3(0.18, 0.48, 0.79), smoothstep(0.0, 0.8, ray.y));
	sky = mix(vec3(0.06, 0.26, 0.36), sky, smoothstep(-0.18, 0.04, ray.y));
	if (reflect_scene) {
		// Limit distortion at grazing angles so distant objects stay at the bank.
		vec3 projected = mix(-eye, vec3(ray.x, -ray.y, ray.z), 0.18 + 0.82 * smoothstep(0.04, 0.52, eye.y));
		vec4 clip = view_projection * vec4(projected, 0.0);
		vec2 uv = clip.xy / max(clip.w, 0.01) * vec2(0.5, -0.5) + 0.5;
		vec2 border = min(uv, 1.0 - uv);
		float visible = smoothstep(0.0, 0.08, min(border.x, border.y)) * smoothstep(-0.13, 0.035, ray.y);
		sky = mix(sky, texture(lake_view, uv).rgb, visible * 0.72);
	}
	return sky;
}

vec3 lake_water(vec2 w, float dist, mat4 view_projection) {
	// Integer texture cycles over both 200 m of travel and 10 TAU of clock.
	float time = clock / (10.0 * TAU);
	vec2 swell = texture(ripples, w * vec2(0.055, 0.10) + vec2(1.0, 3.0) * time).rg * 2.0 - 1.0;
	vec2 chop_uv = vec2(0.17 * w.x + 0.09 * w.y, -0.14 * w.x + 0.31 * w.y);
	vec2 small = texture(ripples, chop_uv + vec2(-3.0, 6.0) * time).rg * 2.0 - 1.0;
	vec2 slope = (swell * vec2(0.10, 0.18) + small * 0.125) * (1.0 - smoothstep(45.0, 220.0, dist));
	vec3 n = normalize(v_normal + vec3(slope.x, 0.0, slope.y));
	vec3 eye = normalize(camera_pos - v_pos);
	vec3 ray = reflect(-eye, n);
	float facing = clamp(dot(n, eye), 0.0, 1.0);
	float sun = max(dot(n, sun_dir), 0.0);
	float crest = smoothstep(-0.45, 1.1, v_h);

	// Deeper blue in the troughs, with light passing through thin wave lips.
	vec3 body = mix(vec3(0.012, 0.17, 0.30), vec3(0.018, 0.47, 0.56), 0.56 * crest + 0.44 * sun);
	body += vec3(0.05, 0.27, 0.21) * crest * crest * (1.0 - sun);
	float fresnel = 0.065 + 0.83 * pow(1.0 - facing, 4.0);
	vec3 col = mix(body, reflection(ray, eye, view_projection), fresnel);
	float highlight = clamp(dot(ray, sun_dir), 0.0, 1.0);
	col += sun_color * (0.24 * pow(highlight, 36.0) + 1.4 * pow(highlight, 460.0));

	// Advected wash and breaking crests share the solver's foam density.
	// Leave aerated blue water between patches of small white bubbles.
	vec2 wash_uv = w * vec2(0.26, 0.16) + swell * 0.045;
	float wash = texture(turbulence, wash_uv + vec2(2.0, -1.0) * time).r;
	float bubbles = texture(turbulence, w * 0.95 + small * 0.024 + time * 4.0).r;
	float lip = smoothstep(0.42, 1.25, v_h + (wash - 0.5) * 0.52);
	float density = clamp(v_foam * 1.28 + lip * 0.46, 0.0, 1.0);
	float froth = density + 1.42 * (wash - 0.5) + 0.93 * (bubbles - 0.5);
	float white = smoothstep(0.13, 0.6, froth) * smoothstep(0.0, 0.24, density);
	col = mix(col, vec3(0.25, 0.74, 0.77), sqrt(density) * (0.35 + 0.75 * wash));
	vec3 foam = mix(vec3(0.61, 0.81, 0.87), vec3(1.0), sun * 0.62 + bubbles * 0.55);
	col = mix(col, foam, white);

	float rider = length(v_pos.xz - rider_shadow.xy) / rider_shadow.z;
	float boat = length(v_pos.xz - boat_shadow.xy) / boat_shadow.z;
	col *= 1.0 - (1.0 - smoothstep(0.18, 1.1, rider)) * rider_shadow.w * 0.72;
	col *= 1.0 - (1.0 - smoothstep(0.25, 1.15, boat)) * boat_shadow.w;
	return col;
}

void fragment() {
	vec2 w = vec2(v_pos.x, v_pos.z - travel);
	float dist = length(v_pos.xz - vec2(0.0, 24.0));
	vec3 col;
	if (realistic) {
		col = lake_water(w, dist, PROJECTION_MATRIX * VIEW_MATRIX);
	} else {
		col = cartoon_water(w, dist);
	}
	ALBEDO = mix(col, haze, smoothstep(70.0, 420.0, dist) * 0.9);
}
