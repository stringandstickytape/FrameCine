// A sea of cloud for the hill roads' journeys that never were (scripts/env/systems/hillroad.gd, the profile's
// `cloud_sea`; hillroad_fantasy.gd gives its height): one great plane of slow billows lit by the sun, seen from
// above. Out of the window away from the sun it carries the Brocken spectre: the train's own shadow on the cloud
// and a small ring of colour round it (a glory), both about the point opposite the sun. Seen from below it is a
// grey lid. No textures, no screen copy; the billows' slopes are the noise's own derivatives.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform vec3 top_colour = vec3(1.0, 0.97, 0.93);
uniform vec3 shade_colour = vec3(0.46, 0.52, 0.68);
uniform vec3 under_colour = vec3(0.30, 0.32, 0.36);
// How fast the billows drift (m/s, east and south).
uniform vec2 drift = vec2(1.6, 0.7);

#include "res://shaders/env_hillroad_light.gdshaderinc"

varying vec3 world_p;
varying vec3 local_p;
varying vec3 up_world;
varying vec3 east_world;
varying vec3 south_world;

float deck_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Value noise and its slopes: x the value (0..1), yz its derivatives.
vec3 deck_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = deck_hash(i);
	float b = deck_hash(i + vec2(1.0, 0.0));
	float c = deck_hash(i + vec2(0.0, 1.0));
	float d = deck_hash(i + vec2(1.0, 1.0));
	float v = a + (b - a) * u.x + (c - a) * u.y + (a - b - c + d) * u.x * u.y;
	vec2 g = du * (vec2(b - a, c - a) + (a - b - c + d) * u.yx);
	return vec3(v, g);
}

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_world = normalize((MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	east_world = normalize((MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	south_world = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	// The plane is one great quad: the distance is found here, not at its far corners.
	float dist = length(world_p - hill_viewer_world.xyz);
	vec2 xz = local_p.xz + drift * TIME;
	// Three sizes of billow; the finer two fade with distance so the far cloud never shimmers.
	float mid = 1.0 / (1.0 + dist * 0.0012);
	float fine = 1.0 / (1.0 + dist * 0.006);
	vec3 n1 = deck_noise(xz * 0.0016);
	vec3 n2 = deck_noise(xz * 0.0057 + vec2(17.0, 5.0));
	vec3 n3 = deck_noise(xz * 0.021 + vec2(3.0, 41.0));
	float h = n1.x * 0.58 + n2.x * 0.30 * mid + n3.x * 0.12 * fine;
	vec2 slope = n1.yz * 0.75 + n2.yz * (0.65 * mid) + n3.yz * (0.28 * fine);
	vec3 uw = normalize(up_world);
	vec3 n_world = normalize(uw - normalize(east_world) * slope.x - normalize(south_world) * slope.y);
	vec3 view_w = normalize(world_p - hill_viewer_world.xyz);
	vec3 col;
	if (!FRONT_FACING) {
		// From below: a lid of grey, a little lighter where it is thin.
		col = under_colour * (sky_colour * 0.9 + haze_colour * 0.5) * (0.82 + 0.3 * h);
		ALBEDO = mix(hill_haze(col, dist * 0.7), haze_colour, smoothstep(2500.0, 9000.0, dist));
	} else {
		// White cloud under the sky's light and the sun's: the billows' sunward sides bright, the others in the
		// sky's blue shade. The light is pressed softly under one so the bright sides keep their colour.
		float ndl = max(dot(n_world, hill_sun_world.xyz), 0.0);
		vec3 shade = shade_colour * (sky_colour * 0.95 + haze_colour * 0.25) * (0.7 + 0.5 * h);
		vec3 bright = top_colour * sun_colour;
		col = shade + bright * (ndl * 1.7);
		// The hollows between the billows are deeper in colour.
		col *= 0.5 + 0.5 * smoothstep(0.3, 0.62, h);
		col = vec3(1.0) - exp(-col * 1.15);
		// Towards the sun the cloud's edge shines.
		float sd = max(dot(view_w, hill_sun_world.xyz), 0.0);
		float s2 = sd * sd;
		col += sun_colour * (s2 * s2 * s2 * 0.35);
		// The spectre: about the point opposite the sun, the train's shadow and the glory's rings round it.
		float spectre = hill_deck.z * smoothstep(0.02, 0.12, hill_sun_world.y) * (1.0 - smoothstep(600.0, 1500.0, dist));
		if (spectre > 0.001) {
			float ca = clamp(dot(view_w, -hill_sun_world.xyz), -1.0, 1.0);
			float ang = degrees(acos(ca));
			if (ang < 12.0) {
				float shadow = 1.0 - smoothstep(0.5, 2.0, ang);
				col *= 1.0 - 0.42 * shadow * spectre;
				vec3 ring = vec3(exp(-pow((ang - 4.5) / 0.55, 2.0)), exp(-pow((ang - 3.8) / 0.55, 2.0)),
						exp(-pow((ang - 3.1) / 0.55, 2.0)));
				vec3 ring2 = vec3(exp(-pow((ang - 8.2) / 0.8, 2.0)), exp(-pow((ang - 7.3) / 0.8, 2.0)),
						exp(-pow((ang - 6.4) / 0.8, 2.0)));
				col += (ring * 0.30 + ring2 * 0.10 + vec3(0.12) * exp(-pow(ang / 2.6, 2.0)) * (1.0 - shadow))
						* spectre * (0.5 + 0.5 * sun_colour);
			}
		}
		// The far cloud goes into the sky's own haze: no edge at the horizon.
		ALBEDO = mix(hill_haze(col, dist * 0.35), haze_colour * 0.7 + (vec3(1.0) - exp(-bright * 0.6)) * 0.3,
				smoothstep(5000.0, 13000.0, dist));
	}
}
