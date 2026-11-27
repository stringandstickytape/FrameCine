shader_type spatial;
render_mode unshaded, cull_back, skip_vertex_transform;

// The motorway's carriageways (scripts/env/systems/motorway.gd): one ribbon, bent by the road's profile.
//   x from -10.2 to +24 m: hard shoulder -8.6..-5.4, lanes 1, 2, 3 at -3.6, 0, +3.6 (the car is in lane 2), the central
//   reservation +5.4..+9.2, the other carriageway +9.2..+20, its shoulder beyond. z from +32 to -182 m.
// Everything along the road is drawn from s_wrap: the distance along the route, wrapped every S_WRAP metres. The
// whole chainage (to 310 km) in a 32-bit float is only good to 3 cm, which a marking that passes at 31 m/s shows as
// a judder; wrapped, it is good to a tenth of a millimetre. Every pattern here repeats in S_WRAP.

#include "res://shaders/env_motorway_common.gdshaderinc"

// 1260 m: a multiple of the lane line's 9 m, the studs' 18 m, the lamps' 42 m and the surface grain's 3.5 m.
const float S_WRAP = 1260.0;

uniform float s_wrap = 0.0;
uniform float dir_sign = 1.0;
uniform float wet = 0.0;
uniform float fog_density = 0.0;
uniform float headlight_level = 0.0;
uniform float lightning = 0.0;
uniform float time_sec = 0.0;
uniform vec3 sky_top = vec3(0.08, 0.14, 0.28);
uniform vec3 sky_low = vec3(0.24, 0.28, 0.34);
uniform vec3 sun_dir = vec3(0.3, 0.6, -0.7);
uniform vec3 sun_col = vec3(1.0, 0.92, 0.78);
uniform float day_level = 0.5;
uniform vec3 fog_col = vec3(0.20, 0.24, 0.30);

varying float v_x;
varying float v_z;
varying float v_lit;
varying float v_lamp_style;
varying float v_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	vec4 cp = mw_curve(VERTEX.z);
	v_x = VERTEX.x;
	v_z = VERTEX.z;
	VERTEX.x += cp.x;
	VERTEX.y += cp.y;
	v_lit = cp.z;
	v_lamp_style = cp.w;
	v_dist = length(VERTEX.xz);
	VERTEX = mw_fit((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Metres along the route here, in 0..S_WRAP.
	float s = mod(s_wrap + (-v_z) * dir_sign, S_WRAP);

	// The surface: a grain drawn out along the way it goes by (at speed a short grain only flickers), darker where
	// the wheels run.
	vec2 fine = vec2(floor(v_x * 22.8), mod(floor(s * 6.0 / 21.0), 360.0));
	vec2 coarse = vec2(floor(v_x * 7.6), mod(floor(s * 2.0 / 21.0), 120.0));
	float grain = hash21(fine) * 0.08 + hash21(coarse) * 0.05;
	float is_median = step(5.45, v_x) * step(v_x, 9.15);
	float is_verge = step(v_x, -8.55) + step(23.15, v_x);

	vec3 tarmac = vec3(0.032, 0.035, 0.039) + vec3(grain * 0.14);
	float lane_dist = min(
		min(abs(v_x + 3.6), abs(v_x)),
		min(abs(v_x - 3.6), min(abs(v_x - 11.0), min(abs(v_x - 14.6), abs(v_x - 18.2))))
	);
	float tyre_track = smoothstep(1.15, 0.55, abs(lane_dist - 0.72));
	tarmac *= mix(1.0, 0.80, tyre_track * (1.0 - is_median));
	if (v_x < -5.45 || v_x > 20.05) {
		tarmac = mix(tarmac, vec3(0.048, 0.044, 0.042), 0.45);
	}
	if (is_median > 0.5) {
		tarmac = vec3(0.028, 0.036, 0.022) + vec3(grain * 0.12);
	}
	if (is_verge > 0.5) {
		tarmac = vec3(0.024, 0.048, 0.018);
	}

	// The markings: lane lines 2 m long every 9 m, the edge lines whole.
	float dash9 = smoothstep(0.0, 0.15, mod(s, 9.0)) * (1.0 - smoothstep(1.85, 2.05, mod(s, 9.0)));
	float solid_l = smoothstep(0.14, 0.06, abs(v_x + 5.4));
	float solid_r = smoothstep(0.14, 0.06, abs(v_x - 5.4));
	float solid_o1 = smoothstep(0.14, 0.06, abs(v_x - 9.2));
	float solid_o2 = smoothstep(0.14, 0.06, abs(v_x - 20.0));
	float lane_d1 = smoothstep(0.11, 0.04, abs(v_x + 1.8)) * dash9;
	float lane_d2 = smoothstep(0.11, 0.04, abs(v_x - 1.8)) * dash9;
	float lane_o1 = smoothstep(0.11, 0.04, abs(v_x - 12.8)) * dash9;
	float lane_o2 = smoothstep(0.11, 0.04, abs(v_x - 16.4)) * dash9;
	float paint_mask = clamp(solid_l + solid_r + solid_o1 + solid_o2 + lane_d1 + lane_d2 + lane_o1 + lane_o2, 0.0, 1.0);
	// Fine lines go before they shimmer.
	paint_mask *= 1.0 - smoothstep(85.0, 165.0, v_dist);
	vec3 paint_col = vec3(0.86, 0.87, 0.85);

	// Road studs every 18 m: red at the shoulder, white between lanes, amber at the central reservation.
	float stud_z = abs(mod(s + 4.5, 18.0) - 9.0);
	float stud_len = smoothstep(0.32, 0.06, stud_z) * smoothstep(2.5, 8.0, -v_z) * (1.0 - smoothstep(65.0, 125.0, v_dist));
	vec3 stud_glow = vec3(0.0);
	float stud_strength = 0.25 + headlight_level * 2.1;
	stud_glow += vec3(1.0, 0.14, 0.08) * smoothstep(0.18, 0.04, abs(v_x + 5.4)) * stud_len * stud_strength;
	stud_glow += vec3(0.95, 0.97, 1.0) * (smoothstep(0.16, 0.04, abs(v_x + 1.8)) + smoothstep(0.16, 0.04, abs(v_x - 1.8))) * stud_len * stud_strength;
	stud_glow += vec3(1.0, 0.64, 0.08) * smoothstep(0.18, 0.04, abs(v_x - 5.4)) * stud_len * stud_strength;

	float wet_dark = mix(1.0, 0.56, wet * (1.0 - is_median));
	vec3 ambient_col = mix(sky_low, sky_top, 0.35) * mw_light(day_level) + vec3(0.22, 0.26, 0.36) * lightning * 0.85;
	float ndl = max(sun_dir.y, 0.0);
	vec3 direct_col = sun_col * ndl * mw_light(day_level);
	vec3 base = mix(tarmac * wet_dark, paint_col, paint_mask * 0.92);
	vec3 lit_road = base * (ambient_col + direct_col);

	// The street lamps' light on the road, under each column, on the stretches that are lit (motorway.gd lamp_plan()
	// has the styles: 1 and 2 sodium in the middle every 42 m, 3 white LED on both verges every 36 m, 4 sodium in the
	// middle every 63 m). The columns stand at the multiples of their spacing, and every spacing divides S_WRAP.
	float verge_led = step(2.5, v_lamp_style) * step(v_lamp_style, 3.5);
	float pitch = v_lamp_style > 3.5 ? 63.0 : mix(42.0, 36.0, verge_led);
	float lamp_z = abs(mod(s + pitch * 0.5, pitch) - pitch * 0.5);
	float across = mix(smoothstep(20.0, 4.0, abs(v_x - 6.8)),
			max(smoothstep(15.0, 2.0, abs(v_x + 4.5)), smoothstep(15.0, 2.0, abs(v_x - 18.5))), verge_led);
	float pool = exp(-(lamp_z * lamp_z) / 145.0) * across;
	vec3 lamp_rgb = mix(mix(vec3(1.0, 0.48, 0.08), vec3(1.0, 0.74, 0.34), step(1.5, v_lamp_style)),
			vec3(0.86, 0.92, 1.0), verge_led);
	float night_fac = 1.0 - smoothstep(0.18, 0.68, day_level);
	// (A third brighter until 2026-11-27: the pools were too bright against the rest of the night.)
	lit_road += base * lamp_rgb * pool * v_lit * night_fac * (3.2 + wet * 1.4);

	// Wet tarmac: the sky and the lamps at a grazing angle.
	float fresnel = clamp(pow(1.0 - clamp(abs(VIEW.y), 0.0, 1.0), 3.2), 0.0, 1.0);
	vec3 refl_col = mix(sky_low, sky_top, 0.25) * mw_light(day_level);
	refl_col += lamp_rgb * exp(-(lamp_z * lamp_z) / 90.0) * v_lit * night_fac * 1.05;
	// (18 waves in S_WRAP: no step where s wraps.)
	float oncoming_shimmer = smoothstep(9.0, 12.5, v_x) * smoothstep(21.0, 17.5, v_x)
			* (0.5 + 0.5 * sin(s * (TAU * 18.0 / S_WRAP) + time_sec * 3.8)) * night_fac;
	refl_col += vec3(0.95, 0.92, 0.82) * oncoming_shimmer * 0.06;
	lit_road = mix(lit_road, refl_col, wet * (1.0 - is_median) * (0.18 + 0.52 * fresnel) * (0.75 + 0.25 * tyre_track));

	// The car's own dipped beams on the road ahead.
	if (headlight_level > 0.01 && v_z < -1.5) {
		float d_fwd = -v_z;
		float spread = 1.15 + d_fwd * 0.145;
		float cone_l = exp(-pow((v_x + 0.72) / spread, 2.0));
		float cone_r = exp(-pow((v_x - 0.72) / spread, 2.0));
		float beam = (cone_l + cone_r) * 0.55 * exp(-d_fwd * 0.024) * smoothstep(1.5, 5.5, d_fwd);
		lit_road += base * vec3(0.92, 0.96, 1.0) * beam * headlight_level * 7.0;
	}

	lit_road += stud_glow;

	float fog_k = 1.0 - exp(-v_dist * (0.0042 + fog_density * 0.0185));
	float far_fade = smoothstep(125.0, 178.0, v_dist);
	ALBEDO = mix(lit_road, fog_col, clamp(max(fog_k, far_fade), 0.0, 1.0));
}
