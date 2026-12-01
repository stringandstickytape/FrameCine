// The hill road's houses (scripts/env/systems/hillroad.gd): a box and a pitched roof each from the map's footprint,
// their stone, windows and slates drawn here, lit by the sun and sky in the land's own frame, into haze with
// distance. After dark some windows are lit.
// UV: on a wall, x counts window bays along it (whole numbers at the piers) and y is metres over the floor; on a roof,
// metres along and up the slope. UV2.x: 0 wall, 1 roof; 2 and a bit a ruin's wall (the bit: its height in
// hundredths of a metre: its top is broken and its windows are open arches), 3 a ruin's gable. UV2.y: the house's own random number. COLOR: the wall's or
// the roof's colour; a: how much coursed stone shows (0: render or whitewash).
// A town's building (the map's height and kind, hillroad.gd _house()): UV2.x 4, 5 or 6 and its height in
// thousandths of a metre: 4 a brick block (a window in every bay of every storey), 5 a works (brick below,
// ribbed cladding above, a strip of lights under the eaves, a roller door), 6 an office block (bands of glass);
// their bays are 3, 6 and 3.2 m. 7 a flat roof, 8 a works' ribbed metal roof.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled, depth_prepass_alpha;

#include "res://shaders/env_hillroad_light.gdshaderinc"

varying vec3 n_land;
varying float dist;
varying vec3 room_p;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Derivative-filtered thin bar/mullion of half-width half_w centred at d = 0.
float aa_bar(float d, float half_w, float fw) {
	float w = max(fw, 0.002);
	return (1.0 - smoothstep(max(half_w - w, 0.0), half_w + w, abs(d))) * clamp(half_w / w, 0.0, 1.0);
}

void vertex() {
	n_land = NORMAL;
	room_p = (room_inv * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 n = normalize(n_land);
	float near = 1.0 - smoothstep(40.0, 160.0, dist);
	vec3 base = COLOR.rgb;
	vec3 glow = vec3(0.0);
	if (UV2.x > 6.5) {
		// A flat roof's felt and gravel, or a works' ribbed sheet (faded when ribs are sub-pixel).
		float rib_vis = 1.0 - smoothstep(0.25, 0.75, fwidth(UV.x / 0.9));
		float ribs = UV2.x > 7.5 ? 0.86 + 0.14 * mix(0.5, step(0.5, fract(UV.x / 0.9)), rib_vis) : 0.92 + 0.16 * hash(floor(UV * 1.4));
		base *= mix(1.0, ribs, near);
		base = mix(base, SNOW_WHITE, snow);
	} else if (UV2.x > 3.5) {
		int town = int(floor(UV2.x + 0.25));
		float high = fract(UV2.x) * 1000.0;
		float bay_w = town == 5 ? 6.0 : (town == 6 ? 3.2 : 3.0);
		float floor_h = town == 6 ? 3.5 : 3.1;
		float storey = floor(UV.y / floor_h);
		float up = UV.y - storey * floor_h;
		float bay = floor(UV.x);
		float across = (fract(UV.x) - 0.5) * bay_w;
		float fw_x = fwidth(UV.x) * bay_w;
		float fw_y = fwidth(UV.y);
		// No window where the storey would run past the eaves, nor below the ground.
		float in_wall = step(0.0, UV.y) * step(0.001, UV.x) * step((storey + 1.0) * floor_h, high + 0.4);
		float win = 0.0;
		float bars = 0.0;
		float door = 0.0;
		if (town == 4) {
			// Brick in courses, a stone band at each floor; sash windows, a door in some ground bays.
			float row = floor(UV.y / 0.075);
			float brick = hash(vec2(floor(UV.x * bay_w / 0.225 + 0.5 * mod(row, 2.0)), row));
			float close = 1.0 - smoothstep(10.0, 45.0, dist);
			base *= mix(1.0, 0.82 + 0.36 * brick, close) * (0.94 + 0.12 * hash(vec2(floor(UV.y / 0.9), bay)));
			base = mix(base, vec3(0.62, 0.58, 0.50), step(up, 0.22) * step(0.5, storey) * near * 0.7);
			win = in_wall * step(abs(across), 0.55) * step(0.95, up) * step(up, 2.55);
			door = in_wall * step(storey, 0.5) * step(hash(vec2(bay, UV2.y * 13.0)), 0.3) * step(abs(across), 0.6) * step(up, 2.3);
			bars = aa_bar(across, 0.03, fw_x) + aa_bar(up - 1.75, 0.03, fw_y);
		} else if (town == 5) {
			// A works: brick to 2.4 m, ribbed cladding over it, a strip of lights under the eaves in some bays, a
			// roller door in one bay in five.
			float brickwork = step(UV.y, 2.4);
			float row = floor(UV.y / 0.075);
			float brick = hash(vec2(floor(UV.x * bay_w / 0.225 + 0.5 * mod(row, 2.0)), row));
			vec3 lower = vec3(0.40, 0.22, 0.17) * (0.85 + 0.3 * brick * near);
			float rib_vis = 1.0 - smoothstep(0.25, 0.75, fw_x / 0.3);
			float rib = 0.9 + 0.1 * mix(0.5, step(0.5, fract(UV.x * bay_w / 0.3)), rib_vis);
			base = mix(base * mix(1.0, rib, near), lower, brickwork);
			win = step(0.001, UV.x) * step(high - 1.5, UV.y) * step(UV.y, high - 0.5) * step(abs(across), 2.5)
					* step(hash(vec2(bay, UV2.y * 7.0)), 0.55);
			bars = aa_bar((fract(across / 1.25) - 0.5) * 1.25, 0.025, fw_x);
			door = step(0.001, UV.x) * step(0.0, UV.y) * step(UV.y, min(4.2, high - 1.8)) * step(abs(across), 2.1)
					* step(hash(vec2(bay, UV2.y * 29.0)), 0.2);
		} else {
			// An office block: a band of glass in every storey between concrete, a mullion each 1.6 m.
			base *= 0.94 + 0.1 * hash(vec2(storey, bay));
			win = in_wall * step(0.9, up) * step(up, 2.7) * step(abs(across), bay_w * 0.5 - 0.12);
			bars = aa_bar((fract(across / 1.6) - 0.5) * 1.6, 0.04, fw_x);
			// The ground floor: glass to the pavement.
			win = max(win, in_wall * step(storey, 0.5) * step(0.25, up) * step(up, 2.7) * step(abs(across), bay_w * 0.5 - 0.12));
		}
		vec3 glass = mix(vec3(0.05, 0.06, 0.08), sky_colour * 0.6, town == 6 ? 0.7 : 0.5);
		glass = mix(glass, town == 6 ? vec3(0.2, 0.21, 0.22) : vec3(0.85, 0.85, 0.82), clamp(bars, 0.0, 1.0) * near);
		base = mix(base, glass, win * (1.0 - door));
		vec3 door_col = town == 5 ? vec3(0.30, 0.33, 0.36) * (0.85 + 0.15 * step(0.5, fract(UV.y / 0.12)))
				: mix(vec3(0.12, 0.15, 0.2), vec3(0.28, 0.1, 0.08), step(0.5, hash(vec2(UV2.y, bay))));
		base = mix(base, door_col, door);
		// After dark: some rooms are lit, an office's by whole floors.
		float dark = 1.0 - smoothstep(0.04, 0.22, dot(sky_colour, vec3(0.3, 0.59, 0.11)));
		float lit = step(town == 6 ? 0.45 : 0.6, hash(vec2((town == 6 ? floor(bay / 3.0) : bay) + storey * 7.0, UV2.y * 91.0)));
		glow = (town == 6 ? vec3(0.95, 0.92, 0.8) : vec3(1.0, 0.72, 0.38))
				* (win * (1.0 - door) * (1.0 - clamp(bars, 0.0, 1.0)) * lit * dark * (town == 5 ? 0.5 : 0.9));
	} else if (UV2.x > 1.5) {
		// A ruin: coursed stone, ivy climbing it, its top broken, tall pointed windows open to the sky.
		float high = UV2.x > 2.5 ? 1000.0 : fract(UV2.x) * 100.0;
		float row = floor(UV.y / 0.3);
		float along = UV.x * 3.6 / mix(0.4, 0.8, hash(vec2(row, 5.0))) + hash(vec2(row, 2.0)) * 5.0;
		float tone = hash(vec2(floor(along), row));
		base *= mix(1.0, 0.7 + 0.5 * tone, near);
		float u = UV.x * 3.6;
		// The broken top: whole at the corners, bitten down between.
		float bite = 0.5 + 0.5 * sin(u * 0.37 + UV2.y * 40.0) * sin(u * 0.13 + UV2.y * 17.0);
		float top = high * (0.55 + 0.45 * bite) + 0.35 * sin(u * 2.3) + 0.2 * step(0.5, hash(vec2(floor(u / 0.8), 6.0)));
		float gone = step(top, UV.y) * step(high, 999.0);
		// A lancet in each bay: 1.3 m wide, from 1.6 m up to two thirds of the wall, its head pointed.
		float across = (fract(UV.x) - 0.5) * 3.6;
		float arch_top = high * 0.66;
		float arch = arch_top - 1.6 * abs(across) * abs(across) / 0.42;
		float lancet = step(0.001, UV.x) * step(abs(across), 0.65) * step(1.6, UV.y) * step(UV.y, arch) * step(high, 999.0);
		if (gone + lancet > 0.5) {
			discard;
		}
		float climb = sin(u * 0.5 + UV2.y * 9.0) * 0.5 + 0.5;
		float ivy_cover = smoothstep(0.35, 0.7, climb * 1.2 - UV.y / (UV2.x > 2.5 ? 16.0 : max(high, 6.0)) + 0.25 * sin(u * 2.1 + UV.y * 1.3));
		vec2 leaf = vec2(u / 0.1, UV.y / 0.1);
		float lt = hash(floor(leaf));
		base = mix(base, mix(vec3(0.05, 0.13, 0.05), vec3(0.16, 0.30, 0.10), lt), ivy_cover * mix(1.0, step(0.15, lt), near));
	} else if (UV2.x > 0.5) {
		// Slates in courses 0.3 m up the slope, each a little its own tone.
		float row = floor(UV.y / 0.3);
		float along = UV.x / 0.45 + mod(row, 2.0) * 0.5;
		float tone = hash(vec2(floor(along), row));
		base *= mix(1.0, 0.82 + 0.3 * tone, near);
		base *= 1.0 - 0.25 * near * (1.0 - smoothstep(0.0, 0.12, fract(UV.y / 0.3)));
		// Snow on the roof, thin at the eaves.
		base = mix(base, SNOW_WHITE, snow * smoothstep(0.1, 0.5, UV.y + 0.15 * sin(UV.x * 2.3)));
	} else {
		// Coursed stone where the wall shows it.
		float row = floor(UV.y / 0.22);
		float along = (UV.x * 2.7 + UV.y * 0.0) / mix(0.3, 0.6, hash(vec2(row, 5.0))) + hash(vec2(row, 2.0)) * 5.0;
		float tone = hash(vec2(floor(along), row));
		base *= mix(1.0, 0.72 + 0.5 * tone, COLOR.a * near);
		// A window in the middle of each bay of each storey, 1 m wide and 1.25 m high; under the eaves only.
		float storey = floor(UV.y / 2.7);
		float up = UV.y - storey * 2.7;
		float bay = floor(UV.x);
		float across = (fract(UV.x) - 0.5) * 2.7;
		float in_wall = step(0.0, UV.y) * step(UV.y, 19.0) * step(0.001, UV.x) * step(storey, 2.5);
		float win = in_wall * step(abs(across), 0.5) * step(0.85, up) * step(up, 2.1);
		// A door in place of the first bay's ground window on some walls.
		float door = in_wall * step(storey, 0.5) * step(bay, 0.5) * step(hash(vec2(UV2.y, 3.0)), 0.6)
				* step(abs(across), 0.48) * step(up, 2.05);
		float frame = max(win, door) * (1.0 - step(abs(across), 0.43) * step(0.92, up) * step(up, 2.03));
		vec3 glass = mix(vec3(0.05, 0.06, 0.08), sky_colour * 0.5, 0.5);
		// Glazing bars (derivative-filtered so thin bars don't crawl).
		float fw_cx = fwidth(UV.x) * 2.7;
		float fw_cy = fwidth(UV.y);
		float bars = aa_bar(across, 0.03, fw_cx) + aa_bar(up - 1.48, 0.03, fw_cy);
		glass = mix(glass, vec3(0.85, 0.85, 0.82), clamp(bars, 0.0, 1.0) * near);
		base = mix(base, glass, win * (1.0 - door));
		base = mix(base, mix(vec3(0.16, 0.2, 0.17), vec3(0.3, 0.1, 0.08), step(0.5, hash(vec2(UV2.y, 8.0)))), door);
		base = mix(base, vec3(0.85, 0.84, 0.8), frame * near * (1.0 - door));
		// After dark: some rooms are lit.
		float dark = 1.0 - smoothstep(0.04, 0.22, dot(sky_colour, vec3(0.3, 0.59, 0.11)));
		float lit = step(0.58, hash(vec2(bay + storey * 7.0, UV2.y * 91.0)));
		glow = vec3(1.0, 0.72, 0.38) * (win * (1.0 - door) * (1.0 - clamp(bars, 0.0, 1.0)) * lit * dark * 0.9);
	}
	base *= 1.0 - 0.25 * wet;
	// A wall away from the sun is in its own shade; a little of the sun reaches round.
	ALBEDO = hill_haze(hill_lit(base, n, max(dot(n, sun_dir), 0.0) * 0.9 + 0.05, room_p) + glow, dist);
}
