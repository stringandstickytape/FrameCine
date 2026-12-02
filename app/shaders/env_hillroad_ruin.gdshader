// The hill road's ruins (scripts/env/systems/hillroad.gd): roofless shells with broken tops, open pointed lancet
// windows, coursed stone and climbing ivy, lit by the sun and sky in the land's own frame, into haze with distance.
// Kept separate from env_hillroad_house.gdshader so ordinary buildings stay opaque with back-face culling (no
// discard, no depth pre-pass).
// UV: x counts window bays along a wall, y is metres over the floor. UV2.x: 2 and a bit a ruin's wall (the bit: its
// height in hundredths of a metre), 3 a ruin's gable. UV2.y: the ruin's own random number. COLOR: the wall's colour.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled, depth_prepass_alpha;

#include "res://shaders/env_hillroad_light.gdshaderinc"

varying vec3 n_land;
varying float dist;
varying vec3 room_p;
varying vec3 world_p;
varying float local_y;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	n_land = NORMAL;
	local_y = VERTEX.y;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	room_p = hill_to_room(world_p);
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 n = normalize(n_land);
	if (!FRONT_FACING) {
		n = -n;
	}
	float near = 1.0 - smoothstep(40.0, 160.0, dist);
	vec3 base = COLOR.rgb;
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
	base *= mix(0.68, 1.0, smoothstep(0.0, 0.35, UV.y));
	base *= 1.0 - 0.25 * wet;
	ALBEDO = hill_haze_ext(hill_lit(base, n, max(dot(n, sun_dir), 0.0) * 0.9 + 0.05, room_p), dist, world_p, local_y);
}
