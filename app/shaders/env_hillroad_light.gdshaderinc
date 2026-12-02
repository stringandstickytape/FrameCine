// The hill road's global lighting (scripts/env/systems/hillroad.gd sets these once a frame through shader globals
// registered in project.godot): sun and sky in the land's frame, twin asymmetric UK dipped beams in the room's frame,
// storm sheet lightning, atmospheric haze with warm solar Mie scatter, and low-lying valley mist.

global uniform vec4 hill_sun_dir;      // xyz = sun_dir (land frame), w = haze_far
global uniform vec4 hill_sun_colour;   // rgb = sun_colour, w = wet
global uniform vec4 hill_sky_colour;   // rgb = sky_colour, w = head
global uniform vec4 hill_haze_colour;  // rgb = haze_colour, w = lightning
global uniform vec4 hill_env;          // x = snow, y = shine, z = mist_strength, w = mist_base_y
global uniform vec4 hill_beam_at;      // xyz = beam_at (room frame), w = carriage_x
global uniform vec4 hill_viewer_world; // xyz = cyclopean viewer world pos, w = day_level
global uniform vec4 hill_sun_world;    // xyz = unit sun dir in Godot world space, w = sun_warmth (0..1)
global uniform vec4 hill_room_inv_x;   // affine row 0 of world->room inverse
global uniform vec4 hill_room_inv_y;   // affine row 1
global uniform vec4 hill_room_inv_z;   // affine row 2
global uniform vec4 hill_deck;         // x = a sea of cloud's height (in the world), y = 1 where there is one, z = the spectre, w = 1: a lid above
global uniform vec4 hill_stage;        // x = the journey's stage (eased), y = how the wave lights the glowing cards (0 all lit, 1 where the front has passed, 2 not yet left behind, 3 a wake behind the car), z = their glow where it has not, w = the sea's own light (0..1)
global uniform vec4 hill_journey;      // x = metres along the line, y = the way (+1, -1), z = speed m/s, w = the wave's front (m)
global uniform vec4 hill_journey_b;    // x = the leg, y = the show's level, z = seconds, w = the wave's level

#define sun_dir (hill_sun_dir.xyz)
#define haze_far (hill_sun_dir.w)
#define sun_colour (hill_sun_colour.rgb)
#define wet (hill_sun_colour.w)
#define sky_colour (hill_sky_colour.rgb)
#define head (hill_sky_colour.w)
#define haze_colour (hill_haze_colour.rgb)
#define lightning (hill_haze_colour.w)
#define snow (hill_env.x)
#define shine (hill_env.y)
#define mist_strength (hill_env.z)
#define mist_base_y (hill_env.w)
#define beam_at (hill_beam_at.xyz)
#define carriage_x (hill_beam_at.w)

const vec3 SNOW_WHITE = vec3(0.80, 0.84, 0.90);

// World position to the room (the vehicle's frame): 3 dot products against the affine inverse rows.
vec3 hill_to_room(vec3 world_p) {
	vec4 wp = vec4(world_p, 1.0);
	return vec3(dot(hill_room_inv_x, wp), dot(hill_room_inv_y, wp), dot(hill_room_inv_z, wp));
}

// World direction or normal to the room frame (rigid transform).
vec3 hill_to_room_dir(vec3 world_d) {
	return vec3(dot(hill_room_inv_x.xyz, world_d), dot(hill_room_inv_y.xyz, world_d),
			dot(hill_room_inv_z.xyz, world_d));
}

// Reconstructs world->room inverse mat4 for any shader still referencing `room_inv`.
mat4 hill_room_inv_mat() {
	return mat4(
		vec4(hill_room_inv_x.x, hill_room_inv_y.x, hill_room_inv_z.x, 0.0),
		vec4(hill_room_inv_x.y, hill_room_inv_y.y, hill_room_inv_z.y, 0.0),
		vec4(hill_room_inv_x.z, hill_room_inv_y.z, hill_room_inv_z.z, 0.0),
		vec4(hill_room_inv_x.w, hill_room_inv_y.w, hill_room_inv_z.w, 1.0)
	);
}
#define room_inv hill_room_inv_mat()

// One asymmetric UK dipped headlamp beam in room space: flat offside cutoff, raised left nearside kerb kick-up,
// fast small-angle ratios instead of atan/asin.
float hill_beam_one(vec3 lamp, vec3 room_p, vec3 room_n) {
	vec3 d = room_p - lamp;
	if (d.z > -0.4) {
		return 0.0;
	}
	float dist = length(d);
	vec3 dir = d / dist;
	float hor = dir.x / max(-dir.z, 0.05);
	float ver = dir.y;
	// UK left-hand traffic: flat offside (+x) cut-off, raised nearside (-x) kerb kick-up.
	float cut = mix(-0.015, 0.045, smoothstep(-0.03, -0.20, hor));
	float v_mask = smoothstep(cut + 0.035, cut - 0.006, ver);
	float h_mask = 1.0 - smoothstep(0.36, 0.78, abs(hor));
	float facing = 0.22 + clamp(dot(room_n, -dir), 0.0, 1.0);
	float spread = 6.0 / (1.0 + (dist / 16.0) * (dist / 16.0));
	return v_mask * h_mask * facing * spread;
}

// Combined scalar intensity of both dipped headlamps at room_p with room-space normal room_n.
float hill_beam_scalar(vec3 room_p, vec3 room_n) {
	if (head <= 0.001) {
		return 0.0;
	}
	vec3 lamp_l = beam_at + vec3(-0.72, 0.0, 0.0);
	vec3 lamp_r = beam_at + vec3(0.72, 0.0, 0.0);
	return head * 0.5 * (hill_beam_one(lamp_l, room_p, room_n) + hill_beam_one(lamp_r, room_p, room_n));
}

// Twin dipped beams illumination colour with explicit room-space surface normal.
vec3 hill_beams_n(vec3 room_p, vec3 room_n) {
	return vec3(1.0, 0.95, 0.84) * hill_beam_scalar(room_p, room_n);
}

// Twin dipped beams illumination colour with default upward/facing normal.
vec3 hill_beams(vec3 room_p) {
	return hill_beams_n(room_p, vec3(0.0, 0.85, 0.5));
}

// Retroreflective return from the vehicle's own headlamps (markings, cat's-eyes, chevrons, verge reflectors).
vec3 hill_retro(vec3 albedo, vec3 room_p, vec3 room_n, float gain) {
	if (head <= 0.001) {
		return vec3(0.0);
	}
	return albedo * vec3(1.0, 0.96, 0.88) * (hill_beam_scalar(room_p, room_n) * gain);
}

// A surface's colour in this light. n: its normal in the land's frame; sun_part: how much of the sun reaches it.
vec3 hill_lit(vec3 base, vec3 n, float sun_part, vec3 room_p) {
	vec3 light = sky_colour * (0.55 + 0.45 * n.y) + sun_colour * sun_part + hill_beams(room_p)
			+ vec3(0.55, 0.62, 0.8) * (lightning * 0.7);
	return base * light;
}

// Backwards-compatible distance haze.
vec3 hill_haze(vec3 colour, float dist) {
	float t = max(dist, 0.0) / max(haze_far, 1.0);
	float haze = 1.0 - exp(-3.2 * t * sqrt(t));
	return mix(colour, haze_colour, clamp(haze, 0.0, 1.0));
}

// Extended distance haze with warm solar Mie forward-scatter and low-lying valley mist.
vec3 hill_haze_ext(vec3 colour, float dist, vec3 world_p, float local_y) {
	float t = max(dist, 0.0) / max(haze_far, 1.0);
	float haze = clamp(1.0 - exp(-3.2 * t * sqrt(t)), 0.0, 1.0);
	vec3 haze_col = haze_colour;
	if (hill_sun_world.w > 0.001) {
		vec3 dv = world_p - hill_viewer_world.xyz;
		float dlen = max(length(dv), 0.001);
		float sd = max(dot(dv / dlen, hill_sun_world.xyz), 0.0);
		float s2 = sd * sd;
		float s4 = s2 * s2;
		float mie = s4 * sd * 0.5 + s4 * s4 * 0.5;
		vec3 warm = mix(haze_colour * 1.25 + vec3(0.16, 0.08, 0.02), vec3(1.0, 0.64, 0.30), 0.6);
		haze_col = mix(haze_col, warm, clamp(mie * hill_sun_world.w * 0.85, 0.0, 0.85));
	}
	vec3 out_col = mix(colour, haze_col, haze);
	if (mist_strength > 0.001) {
		float band = 1.0 - smoothstep(mist_base_y - 8.0, mist_base_y + 45.0, local_y);
		float reach = 1.0 - exp(-max(dist - 20.0, 0.0) * 0.0018);
		float mist = clamp(band * reach * mist_strength * 0.72, 0.0, 0.78);
		vec3 mist_col = mix(haze_col, haze_col * 1.12 + vec3(0.03, 0.035, 0.04) * hill_viewer_world.w, 0.5);
		out_col = mix(out_col, mist_col, mist);
	}
	if (hill_deck.y > 0.5) {
		// A sea of cloud: the land goes softly into it (no hard shore), or up into a lid of it.
		// (By the place in the world: a plant's own heights are from its foot.)
		float into = hill_deck.w < 0.5 ? smoothstep(hill_deck.x + 7.0, hill_deck.x - 5.0, world_p.y)
				: smoothstep(hill_deck.x - 30.0, hill_deck.x, world_p.y);
		vec3 cloud_col = hill_deck.w < 0.5 ? (sky_colour * 0.5 + haze_colour * 0.3 + sun_colour * 0.42) : haze_colour;
		out_col = mix(out_col, cloud_col, into * 0.94);
	}
	return out_col;
}
