// Height and foam from WaveField. See wave_field.gd for the packed layout.
// The water is lit by hand from the same sun that lights the models, so the
// shader keeps its own sky, haze and sparkle.
uniform sampler2D field_prev : filter_nearest, repeat_disable;
uniform sampler2D field_cur : filter_nearest, repeat_disable;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
// Cartoon, Cel-shaded, Realistic, Bioluminescent. Only active terms run.
uniform vec4 styles = vec4(1.0, 0.0, 0.0, 0.0);
uniform sampler2D banks : filter_linear, repeat_enable;
uniform float bank_period;
uniform vec4 bank_frame;
uniform bool rapids = false;
uniform sampler2D rapid_field : filter_linear, repeat_disable;
uniform sampler2D rapid_foam : filter_linear, repeat_disable;
uniform vec4 rapid_rows[89];
uniform sampler2D rapid_channel : filter_nearest, repeat_disable; // level, half width
uniform float rapid_first;
uniform float rapid_scale;
uniform float rapid_height_scale;
#ifdef REFRACTION
uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
#endif
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform sampler2D lake_view : filter_linear, repeat_disable;
// Real whitewater reference textures baked from photos: foam detail and
// river colour tint, sampled to make the solved flow look like real water.
uniform sampler2D water_foam : filter_linear_mipmap, repeat_enable;
uniform sampler2D water_tint : filter_linear_mipmap, repeat_enable;
// Wake crests left by the paddle craft: x, downstream, strength, age.
// No default value: uniform arrays cannot be initialized in the shader.
uniform vec4 wake_crests[10];
uniform bool reflect_scene = false;
uniform float phase = 0.0;
uniform float crest_scale = 1.0;
uniform float travel = 0.0; // metres travelled, wrapped at 200 for tow rides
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
varying float v_wave;
varying vec3 v_normal;
varying vec3 v_pos;
varying vec2 v_current;
varying vec3 v_river; // river coordinates and depth
varying float v_shore; // metres of open water to the canyon wall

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

// Keep identical to Rapids.heave(), apart from the size, which is applied later.
float heave(vec2 p) {
	float n = 0.45 * sin(1.25 * p.y + 0.5 * p.x - 3.1 * clock)
		+ 0.33 * sin(0.9 * p.y - 1.1 * p.x + 2.3 * clock)
		+ 0.22 * sin(2.1 * p.y + 1.3 * p.x - 4.7 * clock);
	return n + 0.4 * n * n - 0.07;
}

// Bow wave and trough the paddle craft's wake pushes into the surface.
// Mirrors wake_strength() but returns a height: a crest ahead of the hull,
// a trough just behind it, fading downstream.
float wake_height(vec2 p) {
	float total = 0.0;
	for (int i = 0; i < 10; i++) {
		vec4 crest = wake_crests[i];
		if (crest.z <= 0.0) continue;
		float dx = p.x - crest.x;
		float dz = p.y - crest.y;
		float spread = 0.35 + 0.9 * crest.w;
		float dist = abs(dx) - spread * abs(dz) * 0.5 - 0.3;
		float k = (1.0 - smoothstep(0.0, 1.4, dist))
			* (1.0 - smoothstep(0.0, 4.0, abs(dz))) * crest.z;
		// Crest just ahead (negative dz), trough behind (positive dz).
		total += k * (0.22 * cos(dz * 1.6) - 0.06);
	}
	return total;
}

// River level and half width, one texel per metre.
vec2 channel(float downstream) {
	float at = clamp(downstream - rapid_first, 0.0, float(textureSize(rapid_channel, 0).x) - 1.001);
	int i = int(at);
	return mix(texelFetch(rapid_channel, ivec2(i, 0), 0).rg, texelFetch(rapid_channel, ivec2(i + 1, 0), 0).rg, fract(at));
}

void vertex() {
	vec3 p = VERTEX;
	v_current = vec2(0.0);
	v_river = vec3(0.0);
	if (rapids) {
		float downstream = travel - p.z;
		vec2 section = channel(downstream);
		// Tuck the edge of the strip under the banks.
		p.x = clamp(p.x, -section.y - 1.6, section.y + 1.6);
		// The hull uses this same map. The downstream axis points along -Z.
		vec2 size = vec2(textureSize(rapid_field, 0));
		vec2 texel = 1.0 / size;
		vec2 uv = vec2(0.5, 0.5 * texel.y) + vec2(p.x, downstream) * rapid_scale * texel;
		vec4 sample_flow = textureLod(rapid_field, uv, 0.0);
		// Waves fade before the rows grow too far apart to draw them. The
		// river's own fall never fades, so every drop ahead stays visible.
		float end = (size.y - 1.0) / rapid_scale;
		float solved = 1.0 - smoothstep(end - 20.0, end, downstream);
		float weight = (1.0 - smoothstep(70.0, 150.0, -p.z)) * solved;
		float surge = (0.1 + 0.28 * smoothstep(1.5, 5.5, length(sample_flow.ba)))
			* smoothstep(12.0, 30.0, downstream) * weight;
		vec2 here = vec2(p.x, downstream);
		float wave = sample_flow.r * weight * rapid_height_scale + surge * heave(here);
		// The craft's wake lifts the surface into a bow wave and drops a
		// trough behind the hull, so the paddler sees its own disturbance.
		wave += wake_height(here) * weight * 0.5;
		v_river = vec3(p.x, -downstream, mix(5.0, sample_flow.g, solved));
		v_shore = section.y - abs(p.x);
		v_current = vec2(sample_flow.b, -sample_flow.a) * solved;
		v_foam = solved;
		vec2 dx = vec2(texel.x, 0.0);
		vec2 dz = vec2(0.0, -texel.y);
		vec2 slope = vec2(textureLod(rapid_field, uv + dx, 0.0).r - textureLod(rapid_field, uv - dx, 0.0).r,
			textureLod(rapid_field, uv + dz, 0.0).r - textureLod(rapid_field, uv - dz, 0.0).r) * (0.5 * rapid_scale * weight * rapid_height_scale);
		slope += surge * 2.0 * vec2(heave(here + vec2(0.25, 0.0)) - heave(here - vec2(0.25, 0.0)),
			heave(here - vec2(0.0, 0.25)) - heave(here + vec2(0.0, 0.25)));
		slope.y += 0.5 * (channel(downstream - 1.0).x - channel(downstream + 1.0).x);
		p.y = section.x - channel(travel).x + wave;
		// Carry the bed, breaking fronts and velocities around each bend.
		float row = clamp((16.0 - p.z) * 0.25, 0.0, 87.999);
		int k = int(row);
		vec4 frame = mix(rapid_rows[k], rapid_rows[k + 1], row - float(k));
		vec2 right = normalize(frame.zw);
		p.xz = frame.xy + p.x * right;
		slope = right * slope.x + vec2(-right.y, right.x) * slope.y;
		v_pos = p;
		v_h = wave;
		v_wave = wave * 3.0;
		v_normal = normalize(vec3(-slope.x, 1.0, -slope.y));
		VERTEX = p;
		NORMAL = v_normal;
	} else {
		// Map world position to solver cell indices. The solver covers x in
		// [-19.75, 19.75] and z in [-5.5, 35.1] at DX = 0.5.
		float x = (p.x + 19.75) * 2.0;
		int i = int(floor(x));
		int j = int(round((p.z + 5.5) * 2.0));
		bool inside = abs(p.x) < 20.0 && p.z > -5.6 && p.z < 30.1;
		float h = 0.0;
		vec2 grad = vec2(0.0);
		v_foam = 0.0;
		if (inside) {
			// Bilinear gradient of the height field; foam read from the second layer.
			float left = cell(i - 1, j, 0);
			h = cell(i, j, 0);
			float right = cell(i + 1, j, 0);
			grad = vec2(right - left, cell(i, j + 1, 0) - cell(i, j - 1, 0));
			v_foam = cell(i, j, 1);
			if (fract(x) > 0.25) {
				// Cubic midpoint across the wake, bounded near the hull.
				// Gives the wake its curling lip between the grid rows.
				float far_right = cell(i + 2, j, 0);
				grad.x = (right - h) * 2.0;
				grad.y = 0.5 * (grad.y + cell(i + 1, j + 1, 0) - cell(i + 1, j - 1, 0));
				float bend = clamp((h + right - left - far_right) / 16.0, -0.045, 0.045);
				h = 0.5 * (h + right) + bend;
				v_foam = 0.5 * (v_foam + cell(i + 1, j, 1));
			}
		}
		vec2 w = vec2(p.x, p.z - travel);
		v_wave = h / crest_scale;
		// Break the ruler-straight silhouette with short travelling ripples.
		float lip = smoothstep(0.51, 1.0, v_wave) * smoothstep(3.0, 9.0, p.z);
		h += lip * (0.036 * sin(TAU_200 * (94.0 * w.y + 39.0 * w.x) + clock * 4.0)
			+ 0.019 * sin(TAU_200 * (137.0 * w.y - 53.0 * w.x) - clock * 2.7));
		float near = 1.0 - smoothstep(40.0, 90.0, length(p.xz));
		// Beyond the solver the mesh spacing grows too large to resolve chop.
		near = mix(1.0 - smoothstep(19.0, 37.0, length(p.xz)), near, styles.x);
		float c0 = chop(w) * near;
		// Wind chop gradient added to the surface normal.
		grad += vec2(chop(w + vec2(0.5, 0.0)) - chop(w - vec2(0.5, 0.0)), chop(w + vec2(0.0, 0.5)) - chop(w - vec2(0.0, 0.5))) * near;
		h += c0;
		// Keep the churned hump behind the transom from hiding the boat
		h *= mix(1.0, mix(0.10, 1.0, smoothstep(4.0, 9.5, p.z)), 1.0 - smoothstep(1.0, 2.8, abs(p.x)));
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
}

// Wake left by the paddle craft in the rapids. Sums the crests the craft
// dropped behind it, advected downstream and faded by age. Returns a
// strength in 0..1 used to add foam and a bow wave on the water.
float wake_strength(vec2 w) {
	float total = 0.0;
	for (int i = 0; i < 10; i++) {
		vec4 crest = wake_crests[i];
		// Crests with no strength (offscreen sentinel) contribute nothing.
		if (crest.z <= 0.0) continue;
		float dx = w.x - crest.x;
		float dz = w.y - crest.y;
		// The wake spreads into a V behind the craft as it ages.
		float spread = 0.35 + 0.9 * crest.w;
		float dist = abs(dx) - spread * abs(dz) * 0.5 - 0.3;
		float k = (1.0 - smoothstep(0.0, 1.4, dist))
			* (1.0 - smoothstep(0.0, 4.0, abs(dz))) * crest.z;
		total += k;
	}
	return clamp(total, 0.0, 1.0);
}

// Narrow curling lips, a turbulent propeller track and older foam torn into
// streaks by the flow. R = trapped air, G = white bubbles, B = crest.
vec3 whitewater(vec2 w) {
	float t = clock / (10.0 * TAU);
	float stern = smoothstep(2.15, 3.2, v_pos.z);
	float aft = max(0.0, v_pos.z - 2.3);
	float side = abs(v_pos.x);
	vec2 swirl = texture(ripples, w * vec2(0.115, 0.085) - vec2(t, 2.0 * t)).rg - 0.5;
	vec2 flow = w + swirl * vec2(0.33, 0.58);
	float wash = texture(turbulence, flow * vec2(0.21, 0.085) + vec2(t, -t)).r;
	float threads = texture(turbulence, flow * vec2(0.85, 0.19) - vec2(t, 3.0*t)).r;
	float grain = texture(turbulence, w * 1.36 + swirl * 0.09 + vec2(t, -4.0*t)).r;
	// Real whitewater foam detail, advected with the flow so the bubbles
	// travel downstream instead of sitting still on the surface.
	float real_foam = texture(water_foam, w * vec2(0.16, 0.09) - vec2(t * 1.2, 2.0 * t)).r;
	float churn = (wash - 0.5) * 0.95 + (threads - 0.5) * 0.61;
	if (rapids) {
		// Sample breaking water per pixel, so white drops show from far upstream.
		vec2 grid = vec2(textureSize(rapid_foam, 0));
		float broken = v_foam * texture(rapid_foam, vec2(0.5, 0.5 / grid.y) + vec2(v_river.x, -v_river.y) * rapid_scale / grid).r;
		// Two overlapping advection cycles keep foam travelling with the
		// local current without stretching textures indefinitely.
		float phase_a = fract(t * 80.0);
		float phase_b = fract(phase_a + 0.5);
		vec2 drift = v_current * (10.0 * TAU / 80.0);
		float bubbles = mix(texture(turbulence, (flow - drift * phase_a) * 0.84).r,
			texture(turbulence, (flow - drift * phase_b) * 0.84).r, abs(2.0 * phase_a - 1.0));
		// The craft's wake adds a plume of foam directly behind the hull.
		float wake = wake_strength(w);
		float behind = v_pos.z - rider_shadow.y;
		float gap = abs(v_pos.x - rider_shadow.x) - rider_shadow.z * 0.68 - 0.19 * behind;
		float trail = (1.0 - smoothstep(0.0, 0.62, abs(gap + churn * 0.7)))
			* smoothstep(-0.9, 0.3, behind) * (1.0 - smoothstep(1.0, 6.5, behind));
		// Blend the real foam detail into the breaking-water sample so the
		// solved flow picks up real bubble structure on top of its own.
		float breakup = (bubbles - 0.5) * 1.35 + (grain - 0.5) * 0.7 + churn * 0.58
			+ real_foam * 0.5;
		float air = clamp(broken * (0.59 + breakup) + 0.72 * trail + wake * 0.6, 0.0, 1.0);
		float froth = smoothstep(0.27, 0.80, air + breakup * 0.36) * smoothstep(0.03, 0.23, air);
		return vec3(air, froth, broken);
	}
	float ridge = smoothstep(0.58, 1.02, v_wave + churn * 0.56)
		* smoothstep(0.45, 1.45, side) * smoothstep(3.0, 9.0, aft);
	float width = 0.88 + 0.038 * aft;
	float jet = (1.0 - smoothstep(0.18, 1.2, abs(flow.x + 0.46 * churn) / width))
		* (1.0 - smoothstep(1.0, 22.0, aft)) * stern;
	float air = clamp(max(v_foam, jet * 0.93) + ridge * 0.58, 0.0, 1.0);
	float froth = air + churn + 0.91 * (grain - 0.5) + real_foam * 0.4;
	float white = smoothstep(0.18, 0.68, froth) * smoothstep(0.01, 0.28, air);
	return vec3(air, white, ridge);
}

vec3 cartoon_water(vec2 w, float dist, vec3 foam) {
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

	float froth = 0.55 * foam.g + 0.45 * foam.r + 0.24 * (n2 - 0.5);
	col = mix(col, vec3(0.49, 0.91, 0.97), smoothstep(0.11, 0.37, froth));
	col = mix(col, vec3(0.97, 1.0, 1.0), smoothstep(0.42, 0.53, froth));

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

// Undo the boat's heading and sample the same sections as both bank meshes.
float bank_distance() {
	vec2 axis = bank_frame.zw;
	vec2 p = bank_frame.xy + vec2(dot(v_pos.xz, axis), dot(v_pos.xz, vec2(-axis.y, axis.x)));
	float u = p.y / bank_period + 0.5 / float(textureSize(banks, 0).x);
	vec2 edges = texture(banks, vec2(u, 0.5)).rg;
	return min(p.x - edges.x, edges.y - p.x) + 0.6 / 0.28;
}

// Sunlight on a sandy bed. Project the viewing ray through the moving
// surface before evaluating the warped cell edges on the bottom.
vec3 shallows(vec2 w, vec3 eye, vec3 n, float shore, float time) {
	float depth = max(0.04, 0.20 * shore + v_h);
	if (rapids) depth = max(0.04, min(depth, v_river.z));
	vec3 through = refract(-eye, n, 0.75);
	vec2 bed = w + through.xz * depth / max(0.25, -through.y);
	vec2 bend = texture(ripples, bed * 0.065 + time).rg - 0.5;
	float net = texture(cells, bed * 0.085 + bend * 0.11 - time).r;
	float light_net = smoothstep(0.81, 0.97, net);
	float sand = texture(turbulence, bed * 0.23).r;
	vec3 bottom = vec3(0.97, 0.88, 0.58) * (0.68 + 0.47 * sand) + light_net * 0.36;
	if (rapids) bottom = vec3(0.36, 0.40, 0.41) * (0.5 + 0.9 * sand) + light_net * 0.12; // dark cobbles
	vec3 absorbed = exp(-depth * vec3(1.9, 0.55, 0.64));
	return mix(vec3(0.0, 0.63, 0.66), bottom, absorbed);
}

#ifdef REFRACTION
// GL Compatibility uses -1..1 clip depth. Reject foreground samples so a
// rider standing above the water cannot be dragged down into its refraction.
vec3 submerged(vec3 body, vec2 uv, vec3 view_normal, float surface_z, mat4 inv_proj) {
	vec2 bent = uv - view_normal.xy * vec2(0.009, -0.016);
	float z = texture(scene_depth, bent).r;
	vec4 point = inv_proj * vec4(bent * 2.0 - 1.0, z * 2.0 - 1.0, 1.0);
	float path = surface_z - point.z / point.w;
	vec3 transmission = exp(-max(path, 0.0) * vec3(3.7, 1.85, 1.65));
	return mix(body, texture(scene_color, bent).rgb, 0.78 * transmission * step(0.01, path));
}
#endif

vec3 lake_water(vec2 w, float dist, float shore, mat4 view_projection, vec2 screen_uv,
		mat4 view_matrix, mat4 inv_proj, float surface_z, vec3 foam) {
	// Integer texture cycles over both 200 m of travel and 10 TAU of clock.
	float time = clock / (10.0 * TAU);
	vec2 swell = texture(ripples, w * vec2(0.055, 0.10) + vec2(1.0, 3.0) * time).rg * 2.0 - 1.0;
	vec2 chop_uv = vec2(0.17 * w.x + 0.09 * w.y, -0.14 * w.x + 0.31 * w.y);
	vec2 small = texture(ripples, chop_uv + vec2(-3.0, 6.0) * time).rg * 2.0 - 1.0;
	vec2 slope = (swell * vec2(0.10, 0.18) + small * 0.125) * (1.0 - smoothstep(45.0, 220.0, dist));
	vec3 n = normalize(v_normal + vec3(slope.x, 0.0, slope.y) * (1.0 + 1.65 * foam.r));
	vec3 eye = normalize(camera_pos - v_pos);
	vec3 ray = reflect(-eye, n);
	float facing = clamp(dot(n, eye), 0.0, 1.0);
	float sun = max(dot(n, sun_dir), 0.0);
	float crest = smoothstep(-0.45, 1.1, v_h);

	// Deeper blue in the troughs, with light passing through thin wave lips.
	vec3 body = mix(vec3(0.012, 0.17, 0.30), vec3(0.018, 0.47, 0.56), 0.56 * crest + 0.44 * sun);
	body += vec3(0.05, 0.27, 0.21) * crest * crest * (1.0 - sun);
	// Tint the water toward the real river colour baked from reference
	// photos, so the solved flow reads as a real river rather than flat blue.
	vec3 tint = texture(water_tint, w * vec2(0.04, 0.03) + vec2(0.0, time)).rgb;
	tint = mix(tint, vec3(0.03, 0.30, 0.45), 0.5);
	body = mix(body, body * (0.5 + 0.5 * tint), 0.35);
	float shallow = 1.0 - smoothstep(0.25, 12.0, shore);
	if (rapids) shallow = max(shallow, 0.76 * (1.0 - smoothstep(0.3, 1.75, v_river.z)));
	body = mix(body, shallows(w, eye, n, shore, time), shallow);
#ifdef REFRACTION
	body = submerged(body, screen_uv, mat3(view_matrix) * n, surface_z, inv_proj);
#endif
	float fresnel = 0.065 + 0.83 * pow(1.0 - facing, 4.0);
	vec3 col = mix(body, reflection(ray, eye, view_projection), fresnel * (1.0 - shallow * 0.51));
	float highlight = clamp(dot(ray, sun_dir), 0.0, 1.0);
	col += sun_color * (0.24 * pow(highlight, 36.0) + 1.4 * pow(highlight, 460.0));

	float lap = 1.0 - smoothstep(0.1, 0.63, shore + swell.x * 0.64);
	vec3 lace = mix(vec3(0.57, 0.77, 0.85), vec3(1.0), 0.21 + sun * 0.47 + small.y * 0.22 + foam.b * 0.21);
	col = mix(col, vec3(0.25, 0.71, 0.75), sqrt(foam.r) * 0.68);
	col = mix(col, lace, max(foam.g, lap * 0.65));

	float rider = length(v_pos.xz - rider_shadow.xy) / rider_shadow.z;
	float boat = length(v_pos.xz - boat_shadow.xy) / boat_shadow.z;
	col *= 1.0 - (1.0 - smoothstep(0.18, 1.1, rider)) * rider_shadow.w * 0.72;
	col *= 1.0 - (1.0 - smoothstep(0.25, 1.15, boat)) * boat_shadow.w;
	return col;
}

// Sparse white arcs with a darker offset edge, flattened into ink bands.
vec3 cel_water(vec2 w, float shore, vec3 foam) {
	float t = clock / (TAU * 10.0);
	vec2 warp = texture(ripples, w * 0.045 + t).rg - 0.5;
	float pattern = texture(cells, w * 0.055 + warp * 0.07 + vec2(t, -t)).r;
	float patches = texture(turbulence, w * 0.065 + vec2(0.0, t)).r;
	float fleck = texture(cells, w * 0.305 - t * 3.0 + warp * 0.05).r;
	float slope = dot(normalize(v_normal), sun_dir);
	float tone = v_h * 0.61 + slope * 0.32 + patches * 0.13;
	vec3 col = mix(vec3(0.024, 0.22, 0.61), vec3(0.04, 0.42, 0.88), smoothstep(0.02, 0.065, tone));
	col = mix(col, vec3(0.06, 0.68, 0.96), smoothstep(0.35, 0.38, tone));
	col = mix(col, vec3(0.14, 0.82, 0.89), 1.0 - smoothstep(1.0, 7.0, shore));
	float arc = pattern + (patches - 0.5) * 0.50;
	float aa = max(0.015, fwidth(arc) * 0.5);
	col = mix(col, vec3(0.32, 0.83, 1.0), smoothstep(0.93 - aa, 0.93 + aa, arc));
	float white = smoothstep(1.01 - aa, 1.01 + aa, arc);
	float edge = foam.r * 0.54 + foam.g * 0.32 + (fleck - 0.69) * 0.41;
	col = mix(col, vec3(0.45, 0.94, 1.0), smoothstep(0.25, 0.28, edge));
	white = max(white, smoothstep(0.36, 0.41, edge));
	float surf = shore + (patches - 0.5) * 2.0;
	white = max(white, 1.0 - smoothstep(0.13, 0.24, abs(surf - 0.43)));
	return mix(col, vec3(0.97, 1.0, 1.0), white);
}

vec3 night_water(vec2 w, float shore, vec3 foam) {
	float t = clock / (TAU * 10.0);
	vec2 ripple = texture(ripples, w * vec2(0.10, 0.24) + t * 3.0).rg - 0.5;
	float cloud = texture(turbulence, w * 0.16 + ripple * 0.09 - t).r;
	float spark = texture(turbulence, w * 1.25 + t * 4.0).r;
	vec3 n = normalize(v_normal + vec3(ripple.x, 0.0, ripple.y) * 0.36);
	vec3 ray = reflect(normalize(v_pos - camera_pos), n);
	float moon = max(dot(ray, normalize(vec3(-0.39, 0.265, -1.0))), 0.0);
	vec3 col = mix(vec3(0.012, 0.03, 0.115), vec3(0.18, 0.13, 0.36), 1.0 - smoothstep(0.0, 0.36, abs(ray.y)));
	col += vec3(0.52, 0.76, 1.0) * (0.23 * pow(moon, 45.0) + pow(moon, 560.0));
	float motion = foam.r * 0.57 + foam.g * 0.49 + 0.52 * (1.0 - v_normal.y);
	motion += 0.28 * (1.0 - smoothstep(0.0, 1.45, shore));
	float glow = max(0.0, motion * (0.5 + cloud) + 0.10 * (cloud - 0.5));
	float dots = smoothstep(0.68, 0.83, spark) * (0.15 + 2.6 * glow);
	col += vec3(0.0, 0.24, 0.66) * smoothstep(0.0, 0.47, glow);
	col += vec3(0.03, 0.73, 0.44) * smoothstep(0.15, 1.03, glow + (spark - 0.5) * 0.65);
	col += vec3(0.52, 1.0, 0.92) * dots;
	return col;
}

void fragment() {
	vec2 w = rapids ? v_river.xy : vec2(v_pos.x, v_pos.z - travel);
	float dist = length(v_pos.xz - vec2(0.0, 24.0));
	float shore = rapids ? v_shore : bank_distance();
	vec3 col = vec3(0.0);
	vec3 foam = whitewater(w);
	// Sum the active styles by weight; the blend weights are per-frame
	// uniforms so styles cross-fade without restarting the run.
	if (styles.x > 0.0) col += styles.x * cartoon_water(w, dist, foam);
	if (styles.z > 0.0) {
		// Realistic needs the screen-space textures for reflection and refraction.
		mat4 river_view = VIEW_MATRIX * MODEL_MATRIX;
		col += styles.z * lake_water(w, dist, shore, PROJECTION_MATRIX * river_view,
			SCREEN_UV, river_view, INV_PROJECTION_MATRIX, VERTEX.z, foam);
	}
	if (styles.y + styles.w > 0.0) {
		// The drawn styles (cel + night) are layered, then their contact
		// shadows applied, before being added to the sum.
		vec3 drawn = vec3(0.0);
		if (styles.y > 0.0) drawn += styles.y * cel_water(w, shore, foam);
		if (styles.w > 0.0) drawn += styles.w * night_water(w, shore, foam);
		float rider = length(v_pos.xz - rider_shadow.xy) / rider_shadow.z;
		float boat = length(v_pos.xz - boat_shadow.xy) / boat_shadow.z;
		drawn *= 1.0 - (1.0 - smoothstep(0.7, 1.0, rider)) * rider_shadow.w;
		drawn *= 1.0 - (1.0 - smoothstep(0.7, 1.0, boat)) * boat_shadow.w;
		col += drawn;
	}
	// Fade to haze at the horizon so the water meets the sky.
	ALBEDO = mix(col, mix(haze, vec3(0.17, 0.15, 0.34), styles.w), smoothstep(70.0, 420.0, dist) * 0.9);
	ALPHA = 1.0; // keeps the surface out of the depth prepass
}
