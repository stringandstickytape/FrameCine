// The land either side of the roadway (docs/environments/roadway.md): fields on a grid turned off the compass
// (roadway/planting_plan.gd field_at() is the same grid, so the hedges stand on these fields' edges), each field
// pasture, rough grass, stubble, ploughed or drilled by its hash and by how green the land cover is there; grass
// margins at their edges; the cuttings' and embankments' grass, chalk where the route says. UV: the point's absolute
// east and north (metres); COLOR: the land cover's colour; UV2.x the kind (0 land, 1 earthworks, 2 chalk), UV2.y how
// much it is earthworks; CUSTOM0.rgb the street lamps' light, CUSTOM0.a metres from the road's middle.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, specular_disabled, fog_disabled;

#include "res://shaders/env_roadway_light.gdshaderinc"

const float FIELD_ANGLE = 0.42;
const float FIELD_W = 260.0;
const float FIELD_WJ = 110.0;
const float FIELD_H = 210.0;
const float FIELD_HJ = 120.0;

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

void fragment() {
	vec3 data = COLOR.rgb;
	float kind = floor(UV2.x + 0.5);
	float earth = UV2.y;
	float x_abs = UV.x;
	float z_abs = -UV.y;
	float c = cos(FIELD_ANGLE);
	float s = sin(FIELD_ANGLE);
	float u = x_abs * c + z_abs * s;
	float v = -x_abs * s + z_abs * c;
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
	float edge_d = min(min(u - u0, u1 - u), min(v - v0, v1 - v));
	float px = length(fwidth(UV));
	float fine = 1.0 - smoothstep(0.15, 1.2, px);
	// The field's use: greener land cover, more grass.
	float green = clamp((data.g - (data.r + data.b) * 0.5) * 9.0 + 0.45, 0.0, 1.0);
	float h = hash2(i * 7 + 3, j * 13 + 5);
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
	// The region's own colour from the land cover, a little.
	col = mix(col, data * vec3(1.0, 1.05, 0.95), 0.25);
	// Earthworks and verges: rough grass in tussocks, chalk where the cutting is in chalk.
	vec3 grass = mix(vec3(0.31, 0.40, 0.18), vec3(0.42, 0.45, 0.24), rw_noise(vec2(u, v) * 0.6));
	grass *= 0.88 + 0.24 * mix(0.5, rw_noise(vec2(u, v) * 3.1), fine);
	if (custom0.a < 30.0) {
		// The mown strip by the road.
		grass = mix(grass, vec3(0.33, 0.44, 0.19), 1.0 - smoothstep(0.0, 4.0, custom0.a - 0.0) * 0.0);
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
