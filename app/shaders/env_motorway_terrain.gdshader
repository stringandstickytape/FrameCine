shader_type spatial;
render_mode unshaded, cull_back, skip_vertex_transform;

// The land either side of the motorway (scripts/env/systems/motorway.gd): two ribbons that take their height and
// colour from the route's own data. The whole route is in two textures, a column for each of the 11 distances across
// the road and a row for each sample along it (every 100 m): the system makes them once, and each vertex reads the
// four cells round where it is on the route now. Nothing is written while the car goes, and the land moves with the
// road exactly (before 2026-11-26 a 64-row copy was rewritten every 4 m, and the hills went by in 4 m steps).
// UV.x: the vertex's column, 0..10 (4.5 and 5.5: tucked under the road's edge).

#include "res://shaders/env_motorway_common.gdshaderinc"

// R: metres over the road, G: chalk, B: valley mist, A: a town's lights.
uniform sampler2D route_tex : filter_nearest, repeat_disable;
uniform sampler2D colour_tex : source_color, filter_nearest, repeat_disable;
// Where the car is on the route, in rows: a whole number and the rest (kept apart: together they would lose the rest).
uniform int row_base = 0;
uniform float row_frac = 0.0;
uniform float rows_per_m = 0.01;
uniform int n_rows = 2;
uniform float s_travel = 0.0;
uniform float dir_sign = 1.0;
uniform float wet = 0.0;
uniform float fog_density = 0.0;
uniform float lightning = 0.0;
uniform float day_level = 0.5;
uniform vec3 sky_top = vec3(0.08, 0.14, 0.28);
uniform vec3 sky_low = vec3(0.24, 0.28, 0.34);
uniform vec3 sun_dir = vec3(0.3, 0.6, -0.7);
uniform vec3 sun_col = vec3(1.0, 0.92, 0.78);
uniform vec3 fog_col = vec3(0.20, 0.24, 0.30);

varying vec3 v_world_col;
varying float v_chalk;
varying float v_mist;
varying float v_urban;
varying float v_dist;
varying float v_slope;
varying vec2 v_world_xz;
varying float v_rel_y;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// A cell of the route: its column as the car sees it (southbound, left and right change places), its row.
ivec2 cell(int column, int row) {
	return ivec2(dir_sign > 0.0 ? column : 10 - column, clamp(row, 0, n_rows - 1));
}

vec4 route_at(sampler2D tex, float column, int row, float along) {
	float cf = clamp(column, 0.0, 10.0);
	int c0 = int(floor(cf));
	int c1 = min(c0 + 1, 10);
	float across = cf - float(c0);
	vec4 here = mix(texelFetch(tex, cell(c0, row), 0), texelFetch(tex, cell(c1, row), 0), across);
	vec4 next = mix(texelFetch(tex, cell(c0, row + 1), 0), texelFetch(tex, cell(c1, row + 1), 0), across);
	return mix(here, next, along);
}

void vertex() {
	float rf = row_frac + (-VERTEX.z) * dir_sign * rows_per_m;
	int row = row_base + int(floor(rf));
	float along = rf - floor(rf);
	vec4 hdat = route_at(route_tex, UV.x, row, along);
	// The land comes down to the road's own level at its edge (motorway.gd ground_y() is the same sum).
	float edge_t = smoothstep(0.0, 18.0, abs(VERTEX.x - 6.8) - 16.0);
	float rel_y = hdat.r * edge_t;
	// The fall across the road here, for the hillside's shade and the chalk.
	v_slope = clamp((route_at(route_tex, UV.x + 1.0, row, along).r - route_at(route_tex, UV.x - 1.0, row, along).r)
			* 0.068, -1.0, 1.0);

	float z_local = VERTEX.z;
	vec4 cp = mw_curve(z_local);
	VERTEX.x += cp.x;
	VERTEX.y = -0.34 + cp.y + rel_y;

	v_world_col = route_at(colour_tex, UV.x, row, along).rgb;
	v_chalk = hdat.g;
	v_mist = hdat.b;
	v_urban = hdat.a;
	v_dist = length(VERTEX.xz);
	v_world_xz = vec2(VERTEX.x, s_travel + (-z_local) * dir_sign);
	v_rel_y = rel_y;
	VERTEX = mw_fit((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// The land cover's colour, broken into fields.
	vec2 wp = v_world_xz;
	float fine_n = vnoise(wp * 0.12) * 0.6 + vnoise(wp * 0.38) * 0.4;
	vec2 fcell = floor(wp * 0.011);
	float cell_tint = hash21(fcell) * 0.24 - 0.12;
	vec3 col = v_world_col * (0.92 + cell_tint + (fine_n - 0.5) * 0.22);

	// Chalk shows where a cutting is steep (the Chilterns).
	float steep = smoothstep(0.24, 0.62, abs(v_slope)) * smoothstep(3.0, 14.0, v_rel_y);
	float chalk_mask = clamp(v_chalk * steep * 0.95, 0.0, 0.68);
	vec3 chalk_col = vec3(0.38, 0.36, 0.30) * (0.85 + 0.28 * fine_n);
	col = mix(col, chalk_col, chalk_mask);

	col *= mix(1.0, 0.78, wet);

	vec3 norm = normalize(vec3(-v_slope * 0.8, 1.0, 0.0));
	float ndl = max(dot(norm, normalize(sun_dir)), 0.0);
	vec3 amb = mix(sky_low, sky_top, 0.45) * mw_light(day_level) + vec3(0.24, 0.28, 0.40) * lightning * 0.9;
	// 0.7: grass and crops under a full sun and sky came out paler than the trees that stand on them.
	vec3 lit = col * (amb + sun_col * ndl * mw_light(day_level)) * 0.7;

	// A town's lights after dark, where the route's data has one.
	float night_fac = 1.0 - smoothstep(0.15, 0.65, day_level);
	if (v_urban > 0.05 && night_fac > 0.05) {
		float spark = smoothstep(0.68, 0.92, vnoise(wp * 0.095)) * smoothstep(32.0, 75.0, abs(v_world_xz.x));
		// Lights only, and only away from the road: until 2026-11-27 all the land of a town also glowed amber (0.08),
		// so the verge beside the car was lit brown with black trees on it.
		lit += vec3(1.0, 0.64, 0.26) * v_urban * night_fac * 0.55 * spark;
	}

	// Mist lies in the river valleys; the weather's fog over all.
	float valley_fog = v_mist * smoothstep(14.0, -4.0, v_rel_y) * (0.14 + fog_density * 0.65);
	float fog_k = 1.0 - exp(-v_dist * (0.0044 + fog_density * 0.0175 + valley_fog * 0.012));
	float far_fade = smoothstep(118.0, 174.0, v_dist);
	vec3 mist_col = mix(fog_col, sky_low * 1.08, 0.25);
	ALBEDO = mix(lit, mist_col, clamp(max(fog_k, far_fade), 0.0, 1.0));
}
