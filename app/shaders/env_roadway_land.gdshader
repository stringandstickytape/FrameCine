// The land either side of the roadway (docs/environments/roadway.md): fields on a grid turned off the compass and
// bent by a slow warp, some split in two, lanes along some column edges (roadway/planting_plan.gd field_at() is the
// same grid with the same numbers and hashes, so the hedges stand on these fields' edges), each field
// pasture, rough grass, stubble, ploughed or drilled by its hash and by how green the land cover is there; grass
// margins at their edges; the cuttings' and embankments' grass, chalk where the route says. UV: the point's absolute
// east and north (metres); COLOR.rgb: the land cover's colour, COLOR.a: mown-strip share (1 at paving edge, 0 at 2.5 m);
// UV2.x the kind (0 land, 1 earthworks, 2 chalk), UV2.y how much it is earthworks; CUSTOM0.rgb the street lamps' light,
// CUSTOM0.a metres from the road's middle.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, specular_disabled, fog_disabled;

#include "res://shaders/env_roadway_light.gdshaderinc"

const float FIELD_ANGLE = 0.42;
const float FIELD_COS = 0.91308894;
const float FIELD_SIN = 0.40776045;
const float FIELD_W = 260.0;
const float FIELD_WJ = 170.0;
const float FIELD_H = 210.0;
const float FIELD_HJ = 160.0;
const float WARP = 70.0;
const float WARP_SCALE = 640.0;
const float SPLIT_SHARE = 0.35;
const float LANE_SHARE = 0.1;
const float LANE_HALF = 2.3;
const float LANE_FROM_ROAD = 90.0;

varying vec3 wpos;
varying vec3 wnrm;
varying vec4 custom0;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	custom0 = CUSTOM0;
}

// route_data.gd hash2(): the same bits.
float hash2(int ix, int iy) {
	uint h = uint(ix) * 374761393u + uint(iy) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = h ^ (h >> 16u);
	return float(h & 16777215u) / 16777216.0;
}

float col_edge(int i) {
	return float(i) * FIELD_W + (hash2(i, 7) - 0.5) * FIELD_WJ;
}

float row_edge(int i, int j) {
	return float(j) * FIELD_H + (hash2(i * 31 + 5, j) - 0.5) * FIELD_HJ;
}

// planting_plan.gd value_noise(): the same lattice and bits.
float value_noise(vec2 p, int salt) {
	vec2 fl = floor(p);
	int ix = int(fl.x);
	int iy = int(fl.y);
	vec2 f = p - fl;
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(ix + salt, iy);
	float b = hash2(ix + 1 + salt, iy);
	float c = hash2(ix + salt, iy + 1);
	float d = hash2(ix + 1 + salt, iy + 1);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec3 data = COLOR.rgb;
	float kind = floor(UV2.x + 0.5);
	float earth = UV2.y;
	float x_abs = UV.x;
	float z_abs = -UV.y;
	float c = FIELD_COS;
	float s = FIELD_SIN;
	vec2 uv0 = vec2(x_abs * c + z_abs * s, -x_abs * s + z_abs * c);
	vec2 wp = uv0 / WARP_SCALE;
	vec2 wo = vec2(value_noise(wp, 17) - 0.5, value_noise(wp, 4099) - 0.5) * (2.0 * WARP);
	float u = uv0.x + wo.x;
	float v = uv0.y + wo.y;
	int i = int(floor(u / FIELD_W));
	if (u < col_edge(i)) {
		i -= 1;
	} else if (u >= col_edge(i + 1)) {
		i += 1;
	}
	int j = int(floor(v / FIELD_H));
	if (v < row_edge(i, j)) {
		j -= 1;
	} else if (v >= row_edge(i, j + 1)) {
		j += 1;
	}
	float u0 = col_edge(i);
	float u1 = col_edge(i + 1);
	float v0 = row_edge(i, j);
	float v1 = row_edge(i, j + 1);
	// A field split across its column (planting_plan.gd split_u()).
	int k = 0;
	float hs = hash2(i * 19 + 3, j * 23 + 7);
	if (hs < SPLIT_SHARE) {
		float su = u0 + (0.3 + 0.4 * hs / SPLIT_SHARE) * (u1 - u0);
		if (u >= su) {
			k = 1;
			u0 = su;
		} else {
			u1 = su;
		}
	}
	// A lane along a column's edge (planting_plan.gd is_lane()), shown away from the motorway.
	float lane_d = 1e6;
	if (hash2(i * 3 + 1, 91) < LANE_SHARE) {
		lane_d = abs(u - col_edge(i));
	}
	if (hash2((i + 1) * 3 + 1, 91) < LANE_SHARE) {
		lane_d = min(lane_d, abs(col_edge(i + 1) - u));
	}
	float edge_d = min(min(u - u0, u1 - u), min(v - v0, v1 - v));
	float px = length(fwidth(UV));
	float fine = 1.0 - smoothstep(0.15, 1.2, px);
	// The field's use: greener land cover, more grass.
	float green = clamp((data.g - (data.r + data.b) * 0.5) * 9.0 + 0.45, 0.0, 1.0);
	float h = hash2(i * 7 + 3 + k * 101, j * 13 + 5);
	float h2 = hash2(j * 5 + 11, i * 3 + 1);
	vec3 col;
	float rows_u = (u - u0);
	if (h < 0.25 + green * 0.4) {
		// Pasture: green, mottled; grazed darker patches.
		col = mix(vec3(0.30, 0.42, 0.16), vec3(0.38, 0.47, 0.20), h2);
		col *= 0.9 + 0.2 * rw_noise(vec2(u, v) * 0.08);
	} else if (h < 0.4 + green * 0.4) {
		col = mix(vec3(0.44, 0.47, 0.24), vec3(0.50, 0.50, 0.30), h2);
	} else if (h < 0.62 + green * 0.25) {
		// Stubble, its drill rows along the field.
		col = mix(vec3(0.66, 0.58, 0.36), vec3(0.74, 0.66, 0.44), h2);
		col *= 1.0 - 0.07 * fine * step(0.5, fract(rows_u / 0.6));
	} else if (h < 0.85) {
		// Ploughed: furrows.
		col = mix(vec3(0.36, 0.27, 0.19), vec3(0.45, 0.35, 0.25), h2);
		col *= 1.0 - 0.18 * fine * smoothstep(0.3, 0.7, abs(fract(rows_u / 1.4) - 0.5) * 2.0);
	} else {
		// Drilled: a green haze of the new crop in rows over brown.
		col = mix(vec3(0.40, 0.36, 0.24), vec3(0.34, 0.42, 0.20), 0.4 + 0.3 * h2);
		col *= 1.0 - 0.1 * fine * step(0.6, fract(rows_u / 0.25));
	}
	// Tramlines in arable fields; a grass margin at every edge.
	if (h >= 0.4 + green * 0.4) {
		float tram = 1.0 - smoothstep(0.2, 0.5, abs(fract(rows_u / 24.0) - 0.5) * 24.0 - 0.9);
		col *= 1.0 - 0.12 * tram * fine;
	}
	col = mix(vec3(0.30, 0.40, 0.17), col, smoothstep(2.0, 4.0, edge_d));
	// The lane: tarmac between grass verges.
	float lane_show = smoothstep(LANE_FROM_ROAD - 20.0, LANE_FROM_ROAD, custom0.a);
	col = mix(col, vec3(0.30, 0.40, 0.17), lane_show * (1.0 - smoothstep(LANE_HALF + 0.8, LANE_HALF + 1.6, lane_d)));
	col = mix(col, vec3(0.27, 0.27, 0.27), lane_show * (1.0 - smoothstep(LANE_HALF - 0.6, LANE_HALF - 0.3, lane_d)));
	// The region's own colour from the land cover, a little.
	col = mix(col, data * vec3(1.0, 1.05, 0.95), 0.25);
	// Earthworks and verges: rough grass in tussocks, chalk where the cutting is in chalk.
	float g_fine = mix(0.5, rw_noise(vec2(u, v) * 3.1), fine);
	vec3 grass = mix(vec3(0.31, 0.40, 0.18), vec3(0.42, 0.45, 0.24), rw_noise(vec2(u, v) * 0.6));
	grass *= 0.88 + 0.24 * g_fine;
	if (COLOR.a > 0.001) {
		// The mown strip beside the paving edge (COLOR.a: 1 at the channel, 0 at the 2.5 m verge column), keeping subtle blade grain.
		vec3 mown_col = vec3(0.33, 0.44, 0.19) * (0.94 + 0.12 * g_fine);
		grass = mix(grass, mown_col, smoothstep(0.0, 1.0, COLOR.a) * 0.75);
	}
	if (kind > 1.5) {
		float patch = smoothstep(0.35, 0.65, rw_noise(vec2(u, v) * 0.35));
		grass = mix(vec3(0.80, 0.79, 0.73), grass, patch * 0.6);
	}
	col = mix(col, grass, clamp(earth, 0.0, 1.0));
	vec3 albedo = rw_lin(col);
	vec3 n = normalize(wnrm);
	albedo *= 1.0 - 0.25 * rw_wet;
	vec3 lit = albedo * rw_irradiance(n, wpos, custom0.rgb);
	ALBEDO = rw_fog(lit, wpos, CAMERA_POSITION_WORLD);
}
