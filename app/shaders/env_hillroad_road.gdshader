// The hill road's paving and roadside markers (scripts/env/systems/hillroad.gd): worn tarmac with polished wheel
// tracks, Fresnel wet sky reflection, derivative-filtered edge lines, broken centre dashes, procedural cat's-eyes,
// twin asymmetric UK dipped beams and retroreflection.
// Vertex contract:
//   UV2.x == 0 (default tarmac, COLOR.a == 1): UV.x across the road (0 left, 1 right), UV.y metres along it.
//   UV2.x == 1: chevron warning sign face (UV.x arrow repeats, UV.y 0..1 vertical, UV2.y < -0.5 flips direction).
//   UV2.x == 2: verge post / marker (COLOR.rgb albedo, UV2.y retro gain 0..1).
//   UV2.x == 3: pure retroreflective marker (COLOR.rgb red/white/amber reflector).
//   Fallback (UV2.x == 0 && COLOR.a < 0.95): furniture coded in COLOR.a (<0.15 matte, 0.15..0.65 chevron/white retro,
//     0.65..0.95 verge red/white reflector).
shader_type spatial;
render_mode unshaded, shadows_disabled, specular_disabled, fog_disabled;

uniform float width = 5.5;
#include "res://shaders/env_hillroad_light.gdshaderinc"

varying float dist;
varying vec3 room_p;
varying vec3 world_p;
varying float local_y;
varying vec3 v_nland;
varying vec3 v_wnrm;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Derivative-filtered line of width 2 * half_w centred at d = 0 (sub-pixel fades out instead of crawling without MSAA).
float aa_line(float d, float half_w, float fw) {
	float w = max(fw, 0.002);
	return (1.0 - smoothstep(max(half_w - w, 0.0), half_w + w, abs(d))) * clamp(half_w / w, 0.0, 1.0);
}

void vertex() {
	local_y = VERTEX.y;
	v_nland = NORMAL;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	room_p = hill_to_room(world_p);
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 n_land = normalize(v_nland);
	vec3 n_w = normalize(v_wnrm);
	vec3 n_r = normalize(hill_to_room_dir(n_w));
	float beam_e = hill_beam_scalar(room_p, n_r);

	// Road furniture path: chevron boards & verge marker reflectors.
	if (UV2.x > 0.5 || COLOR.a < 0.95) {
		vec3 base = COLOR.rgb;
		float retro_gain = 0.0;
		if (UV2.x > 0.5 && UV2.x < 1.5) {
			// UK black-and-white chevron warning board with retroreflective white arrows.
			float dir = UV2.y < -0.5 ? -1.0 : 1.0;
			float v_abs = abs(UV.y - 0.5) * 2.0;
			float u_chev = UV.x * dir + v_abs * 0.5;
			float fw_c = max(fwidth(u_chev), 0.004);
			float cell = fract(u_chev);
			float white_mask = smoothstep(0.0, fw_c, cell) * (1.0 - smoothstep(0.5 - fw_c, 0.5 + fw_c, cell));
			base = mix(vec3(0.035, 0.038, 0.042), vec3(0.88, 0.88, 0.86), white_mask);
			retro_gain = white_mask * 16.0;
		} else if (UV2.x >= 2.5) {
			retro_gain = 24.0 * max(COLOR.a, 0.25);
		} else if (UV2.x >= 1.5) {
			retro_gain = UV2.y * 24.0;
		} else {
			// Fallback COLOR.a encoding when UV2 is unused.
			if (COLOR.a >= 0.65) {
				retro_gain = 24.0;
			} else if (COLOR.a >= 0.15) {
				retro_gain = 14.0;
			}
		}
		base *= 1.0 - 0.20 * wet * (1.0 - clamp(retro_gain * 0.04, 0.0, 0.8));
		vec3 light = sky_colour * (0.55 + 0.45 * n_land.y) + sun_colour * max(dot(n_land, sun_dir), 0.0)
				+ vec3(1.0, 0.95, 0.84) * beam_e + vec3(0.55, 0.62, 0.8) * (lightning * 0.7);
		vec3 lit = base * light;
		if (retro_gain > 0.001 && beam_e > 0.0001) {
			lit += base * vec3(1.0, 0.96, 0.88) * (beam_e * retro_gain);
		}
		ALBEDO = hill_haze_ext(lit, dist, world_p, local_y);
	} else {
		float across = UV.x * width;
		// Worn tarmac: fine grit near the car, soft patches along the road, polished darker wheel tracks per lane.
		vec2 p = vec2(across, UV.y);
		float grit = hash(floor(p * 40.0)) * (1.0 - smoothstep(6.0, 30.0, dist));
		float patch = sin(p.y * 0.37) * sin(p.y * 0.11 + across * 0.9) * 0.5 + 0.5;
		vec3 base = vec3(0.20, 0.20, 0.21) * (0.9 + 0.1 * grit + 0.12 * patch);

		float lane_pos = fract(UV.x * 2.0);
		float t0 = (lane_pos - 0.27) / 0.09;
		float t1 = (lane_pos - 0.73) / 0.09;
		float track = exp(-(t0 * t0)) + exp(-(t1 * t1));
		base *= 1.0 - 0.16 * track;
		float track_gloss = 0.28 * track;

		// Edge lines 0.1 m wide 0.2 m in; broken centre line (4 m marks, 2 m gaps) and cat's-eyes in alternate gaps.
		float fw_x = fwidth(across);
		float fw_y = max(fwidth(UV.y), 0.002);
		float edge = aa_line(across - 0.25, 0.05, fw_x) + aa_line(across - (width - 0.25), 0.05, fw_x);
		float dash_y = mod(UV.y, 6.0);
		float dash = smoothstep(0.0, fw_y, dash_y) * (1.0 - smoothstep(4.0 - fw_y, 4.0 + fw_y, dash_y));
		float centre = aa_line(across - width * 0.5, 0.05, fw_x) * dash;
		float paint = clamp(edge + centre, 0.0, 1.0) * 0.85;

		float cat_x = aa_line(across - width * 0.5, 0.06, fw_x);
		float cat_y = aa_line(mod(UV.y + 1.0, 12.0) - 6.0, 0.08, fw_y);
		float cats_eye = cat_x * cat_y * (1.0 - smoothstep(100.0, 220.0, dist));

		base = mix(base, vec3(0.80, 0.80, 0.78), paint);
		base = mix(base, vec3(0.95, 0.95, 0.92), cats_eye);

		// Snow: ploughed to the sides, a ridge of slush down the middle, the wheel tracks clear and wet.
		float side = min(across, width - across);
		float slush = snow * max(1.0 - smoothstep(0.35, 0.95 + 0.25 * sin(UV.y * 0.9), side),
				0.55 * (1.0 - smoothstep(0.1, 0.4 + 0.12 * sin(UV.y * 1.7), abs(across - width * 0.5))));
		base = mix(base * (1.0 - 0.3 * snow), SNOW_WHITE * (0.82 + 0.1 * grit), slush);

		// Wet tarmac darkens and picks up Fresnel sky reflection (strongest in the polished wheel tracks).
		float road_wet = wet * (1.0 - slush);
		base *= 1.0 - 0.45 * road_wet;

		vec3 view_w = normalize(CAMERA_POSITION_WORLD - world_p);
		float ndv = clamp(dot(n_w, view_w), 0.0, 1.0);
		float om = 1.0 - ndv;
		float om2 = om * om;
		float fres = 0.03 + 0.97 * (om2 * om2 * om);
		vec3 refl = reflect(-view_w, n_w);
		vec3 refl_sky = mix(haze_colour, sky_colour * 1.25, clamp(refl.y, 0.0, 1.0));
		float gloss_w = road_wet * (0.55 + track_gloss * 2.0) + track_gloss * 0.12;
		vec3 mirror = (refl_sky * 0.85 + vec3(0.55, 0.62, 0.82) * (lightning * 0.6)) * fres * gloss_w;
		// Wet headlamp sheen along the glistening road ahead.
		mirror += vec3(1.0, 0.95, 0.84) * (beam_e * road_wet * fres * (0.18 + track_gloss * 0.45));

		vec3 light = sky_colour * (0.55 + 0.45 * n_land.y) + sun_colour * max(dot(n_land, sun_dir), 0.0)
				+ vec3(1.0, 0.95, 0.84) * beam_e + vec3(0.55, 0.62, 0.8) * (lightning * 0.7);
		vec3 lit = base * light + mirror;

		// Retroreflection on markings and centre cat's-eyes from the twin dipped beams.
		float retro_gain = (paint * 4.5 + cats_eye * 24.0) * (1.0 - slush);
		if (retro_gain > 0.001 && beam_e > 0.0001) {
			lit += base * vec3(1.0, 0.96, 0.88) * (beam_e * retro_gain);
		}
		ALBEDO = hill_haze_ext(lit, dist, world_p, local_y);
	}
}
