// A railway's own ground (scripts/env/systems/hillroad_rail.gd): the ballast with its sleepers, the rails, the cess,
// a station's platforms and lamps, a bridge's road. What a face is comes in its colour's red (x 10):
// 0 ballast (UV.x metres across from our track's middle, UV.y metres along), 1 a rail's top, 2 a rail's side,
// 3 cess, 4 a platform's top (UV.x metres back from its edge), 5 brick, 6 a lamp (and a carriage's windows),
// 7 dark metal, 8 tarmac, 9 earth, 10 a carriage's paint.
// The colour's blue (x 10) says more: 1 to 3 a signal's face (UV: one lamp to each unit up, red, yellow, green from
// the bottom), the green, the yellow or the red lit; 4 a milepost's yellow paint; 5 white paint.
// The colour's green is the daylight that reaches the place (0 deep in a tunnel: lit by the carriage's windows).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

// The second track's middle, metres across from ours.
uniform float other_at = -3.4;
#include "res://shaders/env_hillroad_light.gdshaderinc"

varying vec3 n_land;
varying float dist;
varying vec3 room_p;
varying vec2 near_xz;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	n_land = NORMAL;
	near_xz = VERTEX.xz;
	room_p = (room_inv * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	int what = int(floor(COLOR.r * 10.0 + 0.5));
	vec3 n = normalize(n_land);
	float near = 1.0 - smoothstep(12.0, 60.0, dist);
	vec3 base = vec3(0.3);
	float glow = 0.0;
	if (what == 0) {
		// Ballast: grey-brown stones, darker and oil-stained between the rails; a concrete sleeper every 0.65 m
		// under each track.
		float stones = hash(floor(UV * 22.0)) * near;
		float from_track = min(abs(UV.x), abs(UV.x - other_at));
		base = vec3(0.36, 0.34, 0.32) * (0.82 + 0.3 * stones + 0.1 * grain(UV * 0.7));
		base *= mix(1.0, 0.72, 1.0 - smoothstep(0.5, 1.1, from_track));
		float fw_x = max(fwidth(UV.x), 0.002);
		float fw_y = max(fwidth(UV.y), 0.002);
		float sy = mod(UV.y, 0.65);
		float sleeper_x = 1.0 - smoothstep(1.25 - fw_x, 1.25 + fw_x, from_track);
		float sleeper_y = smoothstep(0.0, fw_y, sy) * (1.0 - smoothstep(0.247 - fw_y, 0.247 + fw_y, sy));
		float sleeper = sleeper_x * sleeper_y;
		// From far off the sleepers are one tone with the stones between them (no shimmer).
		base = mix(base, vec3(0.50, 0.49, 0.46) * (0.92 + 0.08 * stones), sleeper * near * 0.9 + sleeper_x * (1.0 - near) * 0.34);
	} else if (what == 1) {
		// A rail's running top: bright steel that takes the sky.
		base = vec3(0.52, 0.53, 0.55) + sky_colour * 0.35;
	} else if (what == 2) {
		base = vec3(0.22, 0.14, 0.10);
	} else if (what == 3) {
		// The cess: ash and grit, thin grass in patches.
		float g = grain(near_xz / 0.7) * 0.6 + grain(near_xz / 4.0) * 0.4;
		base = mix(vec3(0.27, 0.25, 0.22), vec3(0.24, 0.30, 0.16), smoothstep(0.45, 0.7, g)) * (0.85 + 0.3 * g);
	} else if (what == 4) {
		// A platform: paving slabs 0.6 m square, a white line at the edge and a yellow one 0.9 m back.
		vec2 slab = UV / 0.6;
		vec2 f = fract(slab);
		float jw = max(0.04, length(fwidth(slab)));
		float joint = (1.0 - smoothstep(0.0, jw, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)))) * (0.04 / jw);
		base = vec3(0.43, 0.43, 0.42) * (0.9 + 0.12 * hash(floor(slab))) * (1.0 - 0.35 * joint * near);
		float fw_px = max(fwidth(UV.x), 0.002);
		float white_line = smoothstep(0.04 - fw_px, 0.04 + fw_px, UV.x) * (1.0 - smoothstep(0.19 - fw_px, 0.19 + fw_px, UV.x))
				* clamp(0.075 / fw_px, 0.0, 1.0);
		float yellow_line = smoothstep(0.90 - fw_px, 0.90 + fw_px, UV.x) * (1.0 - smoothstep(1.00 - fw_px, 1.00 + fw_px, UV.x))
				* clamp(0.05 / fw_px, 0.0, 1.0);
		base = mix(base, vec3(0.86, 0.86, 0.82), white_line);
		base = mix(base, vec3(0.82, 0.66, 0.12), yellow_line);
	} else if (what == 5) {
		// Brick in courses.
		float row = floor(UV.y / 0.075);
		vec2 f = vec2(fract(UV.x / 0.225 + 0.5 * mod(row, 2.0)), fract(UV.y / 0.075));
		float bw = max(0.12, fwidth(UV.y / 0.075));
		float joint = (1.0 - smoothstep(0.0, bw, min(min(f.x, 1.0 - f.x) * 3.0, min(f.y, 1.0 - f.y)))) * (0.12 / bw);
		base = mix(vec3(0.30, 0.17, 0.13), vec3(0.40, 0.24, 0.18), hash(vec2(floor(UV.x / 0.225 + 0.5 * mod(row, 2.0)), row)));
		base *= 1.0 - 0.45 * joint * near;
	} else if (what == 6) {
		base = vec3(0.86, 0.84, 0.76);
		glow = 1.0;
	} else if (what == 7) {
		base = vec3(0.07, 0.08, 0.09);
	} else if (what == 8) {
		base = vec3(0.19, 0.19, 0.20) * (0.9 + 0.1 * grain(UV * 3.0));
	} else if (what == 10) {
		// A carriage's paint.
		base = vec3(0.16, 0.24, 0.30);
	} else {
		float g = grain(near_xz / 0.8) * 0.6 + grain(near_xz / 5.0) * 0.4;
		base = vec3(0.22, 0.29, 0.14) * (0.75 + 0.5 * g);
	}
	int more = int(floor(COLOR.b * 10.0 + 0.5));
	vec3 lamp = vec3(0.0);
	if (more >= 1 && more <= 3) {
		// A signal's face: three lamps, the lit one bright by day and by night.
		float cell = floor(UV.y);
		float r = length(vec2(UV.x, fract(UV.y)) - 0.5);
		float disc = 1.0 - smoothstep(0.30, 0.37, r);
		float lit_cell = more == 1 ? 2.0 : (more == 2 ? 1.0 : 0.0);
		vec3 hue = more == 1 ? vec3(0.10, 1.0, 0.45) : (more == 2 ? vec3(1.0, 0.72, 0.08) : vec3(1.0, 0.08, 0.05));
		base = mix(base, vec3(0.025), disc);
		lamp = hue * disc * float(abs(cell - lit_cell) < 0.5) * (1.0 - smoothstep(0.0, 0.37, r) * 0.45);
	} else if (more == 4) {
		base = vec3(0.80, 0.62, 0.08);
	} else if (more == 5) {
		base = vec3(0.84, 0.84, 0.80);
	}
	// Snow lies on what is level, but for the rails; wet darkens the rest.
	float level_part = smoothstep(0.6, 0.85, n.y) * float(what != 1 && what != 2 && what != 6);
	float lying = snow * level_part * (what == 0 ? 0.75 : 1.0);
	base = mix(base, SNOW_WHITE, lying);
	base *= 1.0 - 0.3 * wet * (1.0 - lying) * float(what != 6);
	vec3 lit = hill_lit(base, n, max(dot(n, sun_dir), 0.0), room_p);
	float daylight = COLOR.g * COLOR.g;
	float by_train = (1.0 - smoothstep(1.5, 7.0, abs(room_p.x))) * (1.0 - smoothstep(6.0, 16.0, abs(room_p.z)));
	lit = mix(base * (vec3(0.012) + vec3(1.0, 0.86, 0.66) * (0.16 * by_train) + hill_beams(room_p)), lit, daylight);
	// A lamp is lit when the day is not (shine: none by day).
	lit = mix(lit, vec3(1.0, 0.9, 0.7) * 1.6, glow * shine);
	ALBEDO = mix(lit, hill_haze(lit, dist), daylight) + lamp * 1.7;
}
