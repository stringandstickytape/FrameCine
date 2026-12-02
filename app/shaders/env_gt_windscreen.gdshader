shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

// The vehicle's windscreen (scripts/env/systems/kit/m1_grand_tour.gd): a tinted band at the top, rain on the glass
// driven by gravity at low speed and reversing upward & fanning outward with motorway airflow (`speed_mph`), twin
// wiper clear-arcs parameterised per cabin variant, and subtle warm/cool night headlight bokeh on rain beads.

uniform float rain = 0.0;
uniform float wet = 0.0;
uniform float wiper_phase = 0.0; // 0..1: out and back
uniform float day_level = 0.5;
uniform float time_sec = 0.0;
uniform vec3 sky_tint = vec3(0.45, 0.55, 0.72);
uniform float speed_mph = 0.0;
uniform float aspect = 2.15;
uniform vec2 wiper_l = vec2(0.54, 1.05);
uniform vec2 wiper_r = vec2(1.48, 1.05);
uniform float wiper_r_in = 0.14;
uniform float wiper_r_out = 0.84;
uniform float wiper_arc = 1.62;
uniform float wiper_base = 0.42;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

// How lately a wiper on a pivot swept the point p: 1 just wiped, 0 outside its arc or wet again.
float wiper_clear(vec2 p, vec2 pivot, float r_in, float r_out, float ang_lo, float ang_hi, float ang_now,
		float sweep_dir) {
	vec2 d = p - pivot;
	float r = length(d);
	float in_arc = smoothstep(r_out + 0.025, r_out - 0.035, r) * smoothstep(max(r_in - 0.05, 0.0), r_in + 0.01, r);
	if (in_arc <= 0.001) {
		return 0.0;
	}
	float a = atan(-d.y, d.x);
	float in_span = smoothstep(ang_lo - 0.06, ang_lo + 0.02, a) * smoothstep(ang_hi + 0.08, ang_hi - 0.02, a);
	if (in_span <= 0.001) {
		return 0.0;
	}
	float behind = (a - ang_now) * (-sweep_dir);
	float freshness = behind >= -0.05 ? exp(-max(behind, 0.0) * 0.85) : 0.55 * exp(-abs(behind) * 0.55);
	return in_arc * in_span * clamp(freshness, 0.0, 1.0);
}

// Beads in a grid of cells: `share` of the cells have one. dir_speed: negative slides downward with gravity, positive
// streams upward with airflow. stretch: vertical streak elongation. Returns (bead visibility, warm bokeh, cool bokeh).
vec3 rain_layer(vec2 uv, vec2 scale, float dir_speed, float seed, float share, float stretch, float want_bokeh) {
	vec2 g = uv * scale;
	g.y += time_sec * dir_speed;
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	float h1 = hash21(cell + seed);
	if (h1 > share) {
		return vec3(0.0);
	}
	float h2 = hash21(cell * 1.37 + seed + 19.1);
	float k = h1 / max(share, 0.001);
	vec2 d = f - vec2((k - 0.5) * 0.5, (h2 - 0.5) * 0.5);
	float r = 0.10 + h2 * 0.12;
	float y_sq = 0.65 / max(stretch, 0.5);
	float bead = smoothstep(r, r * 0.25, length(vec2(d.x * 1.35, d.y * y_sq)));
	float glint = smoothstep(r * 0.6, 0.0, length(d - vec2(-r * 0.22, -r * 0.24))) * 0.65;
	float warm = 0.0;
	float cool = 0.0;
	if (want_bokeh > 0.001) {
		float b_sel = hash21(cell * 2.13 + seed + 7.3);
		float lens = smoothstep(r * 0.95, r * 0.12, length(vec2(d.x * 1.2, d.y * y_sq)));
		float is_warm = smoothstep(0.35, 0.72, b_sel);
		float spark = smoothstep(0.45, 0.95, h2);
		warm = lens * is_warm * spark;
		cool = lens * (1.0 - is_warm) * spark;
	}
	return vec3(bead * 0.55 + glint, warm, cool);
}

void fragment() {
	vec2 uv = UV;
	float sunband = smoothstep(0.18, 0.0, uv.y) * 0.20;
	float edge_sheen = (smoothstep(0.10, 0.0, uv.x) + smoothstep(0.90, 1.0, uv.x)) * 0.05;
	float base_alpha = 0.025 + sunband + edge_sheen;
	vec3 col = mix(vec3(0.06, 0.09, 0.12), sky_tint * (0.28 + 0.50 * day_level), 0.50);

	if (rain > 0.03 || wet > 0.08) {
		float cyc = fract(wiper_phase);
		float s_pos = cyc < 0.5 ? smoothstep(0.04, 0.46, cyc) : (1.0 - smoothstep(0.54, 0.96, cyc));
		float sweep_dir = cyc < 0.5 ? 1.0 : -1.0;
		float ang_lo = wiper_base;
		float ang_hi = wiper_base + wiper_arc;
		float ang_now = mix(ang_lo, ang_hi, s_pos);

		vec2 p_asp = vec2(uv.x * aspect, uv.y);
		float c1 = wiper_clear(p_asp, wiper_l, wiper_r_in, wiper_r_out, ang_lo, ang_hi, ang_now, sweep_dir);
		float c2 = wiper_clear(p_asp, wiper_r, wiper_r_in, wiper_r_out, ang_lo, ang_hi, ang_now, sweep_dir);
		float cleared = clamp(max(c1, c2) * smoothstep(0.05, 0.15, rain), 0.0, 0.96);

		// Airflow physics: gravity downward below ~20 mph, smoothly reversing upward and fanning outward toward the
		// A-pillars at 25-75 mph. Crossfading fixed-rate gravity and airflow passes avoids time_sec phase jumps.
		float air = smoothstep(18.0, 68.0, speed_mph);
		float fan = smoothstep(22.0, 75.0, speed_mph);
		vec2 uv_air = vec2(0.5 + (uv.x - 0.5) / (1.0 + fan * 0.32 * (1.0 - uv.y)), uv.y);
		float streak_len = mix(1.0, 1.85, fan);
		float night_k = smoothstep(0.35, 0.08, day_level);

		// A third of the cells in light rain, nearly all in a storm.
		float share = mix(0.30, 0.92, smoothstep(0.1, 1.0, rain));
		vec3 acc = vec3(0.0);
		if (air < 0.99) {
			float w_dn = 1.0 - air;
			vec3 d0 = rain_layer(uv, vec2(78.0, 39.0), -(0.45 + rain * 0.95), 3.1, share, 1.0, night_k);
			vec3 d1 = rain_layer(uv + vec2(0.37, 0.19), vec2(132.0, 69.0), -(0.70 + rain * 1.35), 11.7, share, 1.0, night_k) * 0.8;
			vec3 r_dn = rain_layer(uv + vec2(0.23, 0.0), vec2(150.0, 11.0), -(3.2 + rain * 4.5), 57.1, share * 0.45, 1.15, night_k) * 0.8;
			acc += (d0 + d1 + r_dn) * w_dn;
		}
		if (air > 0.01) {
			float w_up = air;
			vec3 u0 = rain_layer(uv_air, vec2(78.0, 34.0), 0.85 + rain * 1.5, 67.3, share, streak_len, night_k);
			vec3 u1 = rain_layer(uv_air + vec2(0.37, 0.19), vec2(132.0, 58.0), 1.25 + rain * 2.1, 83.9, share, streak_len, night_k) * 0.8;
			vec3 r_up = rain_layer(uv_air + vec2(0.23, 0.0), vec2(155.0, mix(11.0, 6.2, fan)), 4.2 + rain * 5.8, 97.7, share * 0.50, streak_len * 1.2, night_k) * 0.85;
			acc += (u0 + u1 + r_up) * w_up;
		}
		// Fine micro-beads cling by surface tension across all speeds.
		acc += rain_layer(uv_air + vec2(0.11, 0.63), vec2(234.0, 120.0), 0.0, 23.9, share, mix(1.0, 1.3, fan), night_k) * 0.6;
		acc += rain_layer(uv_air + vec2(0.71, 0.05), vec2(300.0, 152.0), 0.0, 41.3, share, 1.0, night_k) * 0.45;

		float rain_mask = smoothstep(0.03, 0.3, rain);
		float clear_keep = 1.0 - cleared * 0.94;
		float drops_vis = clamp(acc.x, 0.0, 1.0) * rain_mask * clear_keep;
		float mist_film = (0.16 * rain + 0.05 * wet) * (1.0 - cleared * 0.92);

		// By day a bead is bright with the sky; at night it catches the cabin's light and oncoming headlamp bokeh.
		vec3 drop_col = mix(vec3(0.42, 0.50, 0.62), vec3(0.88, 0.92, 0.98), 0.35 + 0.55 * day_level)
				* (0.5 + 0.5 * smoothstep(0.06, 0.6, day_level));
		if (night_k > 0.001) {
			vec3 bokeh = (vec3(1.0, 0.72, 0.36) * clamp(acc.y, 0.0, 1.2)
					+ vec3(0.74, 0.88, 1.0) * clamp(acc.z, 0.0, 1.2))
					* (0.58 * night_k * rain_mask * clear_keep);
			drop_col += bokeh;
		}
		col = mix(col * (0.3 + 0.7 * smoothstep(0.06, 0.6, day_level)), drop_col,
				clamp(mist_film * 2.2 + drops_vis * 0.75, 0.0, 0.92));
		base_alpha += mist_film * 0.48 + drops_vis * 0.5;
	}

	ALBEDO = col;
	ALPHA = clamp(base_alpha, 0.015, 0.6);
}
