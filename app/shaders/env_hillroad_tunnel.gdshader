// A railway tunnel's lining and the underside of a bridge over the line (scripts/env/systems/hillroad_rail.gd):
// sooty brick, lit only by the carriage's windows (patches of light that keep their place by the train while the
// brick goes by) and, near a mouth, by the day. UV.x metres round the arch, UV.y metres along the line; the colour's
// green is the daylight that reaches the place (1 at a mouth, 0 deep inside).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

// The carriage's windows: their pitch along it (m), their foot and head over its floor, how bright their light is.
uniform float bay_pitch = 2.1;
// A window's middle, metres behind the seat (negative: ahead).
uniform float bay_at = -0.71;
uniform float window_foot = 0.8;
uniform float window_head = 1.8;
uniform float window_light = 0.5;
#include "res://shaders/env_hillroad_light.gdshaderinc"

varying float dist;
varying vec3 room_p;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	room_p = (room_inv * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	// Brick in courses 75 mm high, each its own red-brown under the soot; streaks of damp down the wall.
	float row = floor(UV.x / 0.075);
	float along = UV.y / 0.225 + 0.5 * mod(row, 2.0);
	vec2 f = vec2(fract(along), fract(UV.x / 0.075));
	float near = 1.0 - smoothstep(8.0, 40.0, dist);
	float joint = 1.0 - smoothstep(0.0, 0.12, min(min(f.x, 1.0 - f.x) * 3.0, min(f.y, 1.0 - f.y)));
	vec3 base = mix(vec3(0.20, 0.13, 0.10), vec3(0.30, 0.20, 0.15), hash(vec2(floor(along), row)));
	base *= 1.0 - 0.5 * joint * near;
	float damp = smoothstep(0.55, 0.9, hash(vec2(floor(UV.y / 1.7), 3.0))) * (0.5 + 0.5 * sin(UV.x * 0.9));
	base *= mix(0.55, 1.0, 1.0 - 0.6 * damp);
	// The windows' light: beside the carriage, at the windows' height, a patch a bay.
	float side = 1.0 - smoothstep(1.2, 5.5, abs(room_p.x - 1.0));
	float high = smoothstep(window_foot - 0.9, window_foot + 0.2, room_p.y) * (1.0 - smoothstep(window_head + 0.1, window_head + 1.6, room_p.y));
	float bay = 0.55 + 0.45 * smoothstep(-0.2, 0.5, cos((room_p.z - bay_at) * 6.28318 / bay_pitch));
	float reach = 1.0 - smoothstep(6.0, 16.0, abs(room_p.z));
	vec3 cabin = vec3(1.0, 0.86, 0.66) * (window_light * high * bay * reach * (0.35 + 0.65 * side));
	// The day at the mouth.
	vec3 day = (sky_colour * 0.9 + sun_colour * 0.25) * (COLOR.g * COLOR.g);
	ALBEDO = base * (vec3(0.012) + cabin + day + hill_beams(room_p));
}
