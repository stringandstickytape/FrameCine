// The hill road's light (scripts/env/systems/hillroad.gd sets these on every material of the system): a sun and
// the sky in the land's own frame (the land turns under the car), the car's dipped beams in the room's frame,
// a storm's sheet lightning, and the air's haze with distance.

uniform vec3 sun_dir = vec3(0.3, 0.6, 0.7);
uniform vec3 sun_colour = vec3(0.8, 0.74, 0.62);
uniform vec3 sky_colour = vec3(0.27, 0.32, 0.39);
uniform vec3 haze_colour = vec3(0.66, 0.73, 0.8);
uniform float haze_far = 11000.0;
uniform float wet = 0.0;
uniform float head = 0.0;
uniform float lightning = 0.0;
// Snow lying on the land (0..1), and how much a card with its own light shines (none by day).
uniform float snow = 0.0;
uniform float shine = 0.0;
// Where the vehicle's lamps are, in the room.
uniform vec3 beam_at = vec3(0.0, 0.65, -2.1);
const vec3 SNOW_WHITE = vec3(0.80, 0.84, 0.90);
// World to the room (the car): the beams are the car's.
uniform mat4 room_inv;

// The car's dipped beams at a point of the room: a cone ahead of the lamps, little above them.
vec3 hill_beams(vec3 room_p) {
	if (head <= 0.001) {
		return vec3(0.0);
	}
	vec3 d = room_p - beam_at;
	float r = max(length(d), 0.5);
	float cone = smoothstep(0.78, 0.985, -d.z / r) * (1.0 - smoothstep(-0.02, 0.22, d.y / r));
	float fall = 1.0 / (1.0 + (r / 14.0) * (r / 14.0));
	return vec3(1.0, 0.94, 0.82) * (head * cone * fall * 3.0);
}

// A surface's colour in this light. n: its normal in the land's frame; sun_part: how much of the sun reaches it.
vec3 hill_lit(vec3 base, vec3 n, float sun_part, vec3 room_p) {
	vec3 light = sky_colour * (0.55 + 0.45 * n.y) + sun_colour * sun_part + hill_beams(room_p)
			+ vec3(0.55, 0.62, 0.8) * (lightning * 0.7);
	return base * light;
}

vec3 hill_haze(vec3 colour, float dist) {
	float haze = 1.0 - exp(-3.2 * pow(dist / haze_far, 1.5));
	return mix(colour, haze_colour, clamp(haze, 0.0, 1.0));
}
