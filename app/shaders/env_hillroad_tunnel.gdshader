// A railway tunnel's lining and the underside of a bridge over the line (scripts/env/systems/hillroad_rail.gd):
// sooty brick with derivative-filtered mortar, wet damp streaks glinting in the passing carriage's window light
// patches (centred on carriage_x from hill_beam_at.w), and daylight/haze near mouths and bridge undersides.
// UV.x metres round the arch, UV.y metres along the line; COLOR.g is the daylight share (1 at a mouth, 0 deep inside).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

// The carriage's windows: their pitch along it (m), their foot and head over its floor, how bright their light is.
// The lining's bricks (or a line's own stone: larger blocks): the darkest, the lightest, a block's length and height.
uniform vec3 brick_dark = vec3(0.20, 0.13, 0.10);
uniform vec3 brick_light = vec3(0.30, 0.20, 0.15);
uniform vec2 brick_size = vec2(0.225, 0.075);
uniform float bay_pitch = 2.1;
// A window's middle, metres behind the seat (negative: ahead).
uniform float bay_at = -0.71;
uniform float window_foot = 0.8;
uniform float window_head = 1.8;
uniform float window_light = 0.5;
#include "res://shaders/env_hillroad_light.gdshaderinc"

varying float dist;
varying vec3 room_p;
varying vec3 world_p;
varying float local_y;
varying vec3 room_n;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	local_y = VERTEX.y;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	room_p = hill_to_room(world_p);
	room_n = normalize(hill_to_room_dir(mat3(MODEL_MATRIX) * NORMAL));
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	// Brick in courses 75 mm high, each its own red-brown under the soot; derivative-filtered mortar joints.
	float row = floor(UV.x / brick_size.y);
	float along = UV.y / brick_size.x + 0.5 * mod(row, 2.0);
	vec2 f = vec2(fract(along), fract(UV.x / brick_size.y));
	float near = 1.0 - smoothstep(8.0, 40.0, dist);
	float bw = max(0.12, length(fwidth(vec2(UV.y / brick_size.x, UV.x / brick_size.y))));
	float joint = (1.0 - smoothstep(0.0, bw, min(min(f.x, 1.0 - f.x) * 3.0, min(f.y, 1.0 - f.y)))) * (0.12 / bw);
	vec3 base = mix(brick_dark, brick_light, hash(vec2(floor(along), row)));
	base *= 1.0 - 0.5 * joint * near;
	float damp = smoothstep(0.55, 0.9, hash(vec2(floor(UV.y / 1.7), 3.0))) * (0.5 + 0.5 * sin(UV.x * 0.9));
	base *= mix(0.55, 1.0, 1.0 - 0.6 * damp);

	// The carriage windows' light: beside the carriage (using carriage_x), at window height, a patch a bay.
	float side = 1.0 - smoothstep(1.2, 5.5, abs(room_p.x - carriage_x));
	float high = smoothstep(window_foot - 0.9, window_foot + 0.2, room_p.y) * (1.0 - smoothstep(window_head + 0.1, window_head + 1.6, room_p.y));
	float bay = 0.55 + 0.45 * smoothstep(-0.2, 0.5, cos((room_p.z - bay_at) * 6.28318 / bay_pitch));
	float reach = 1.0 - smoothstep(6.0, 16.0, abs(room_p.z));
	vec3 cabin = vec3(1.0, 0.86, 0.66) * (window_light * high * bay * reach * (0.35 + 0.65 * side));

	// Subtle wet-brick specular sheen on damp streaks illuminated by the passing carriage window patches.
	vec3 v_dir = normalize(hill_to_room(CAMERA_POSITION_WORLD) - room_p);
	vec3 rn = normalize(room_n);
	if (dot(rn, v_dir) < 0.0) {
		rn = -rn;
	}
	vec3 win_p = vec3(carriage_x, clamp(room_p.y, window_foot, window_head), clamp(room_p.z, -8.0, 8.0));
	vec3 l_dir = normalize(win_p - room_p);
	vec3 h_vec = normalize(l_dir + v_dir);
	float ndh = max(dot(rn, h_vec), 0.0);
	float n2 = ndh * ndh;
	float n4 = n2 * n2;
	float n8 = n4 * n4;
	float wet_spec = (n8 * n8 * n8) * damp * (0.28 + 0.55 * wet) * (1.0 - 0.65 * joint * near);
	vec3 sheen = cabin * (wet_spec * 0.85);

	// The day at the mouth / bridge underside.
	vec3 day = (sky_colour * 0.9 + sun_colour * 0.25) * (COLOR.g * COLOR.g);
	vec3 col = base * (vec3(0.012) + cabin + day + hill_beams_n(room_p, rn)) + sheen;
	ALBEDO = mix(col, hill_haze_ext(col, dist, world_p, local_y), COLOR.g);
}
