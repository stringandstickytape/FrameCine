// The roadway's paving (docs/environments/roadway.md): both carriageways, hard shoulders, the central reserve, slip
// roads and their markings, from the chunk builder's strips. UV.x: metres from the central reserve's middle; UV.y:
// metres along (from the last whole kilometre); UV2.x the surface (0 lane, 1 hard shoulder, 2 concrete, 3 grass,
// 4 paint); UV2.y the surface's age (0 new, 1 old); CUSTOM0.rgb the street lamps' light, CUSTOM0.a where the lanes
// end (metres from the middle). Asphalt with its grain, wheel tracks, patches and joints; wet from the weather.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, specular_disabled, fog_disabled;

#include "res://shaders/env_roadway_light.gdshaderinc"

varying vec3 wpos;
varying vec3 wnrm;
varying vec4 custom0;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	custom0 = CUSTOM0;
}

void fragment() {
	float kind = floor(UV2.x + 0.5);
	float age = UV2.y;
	vec2 uv = UV;
	vec3 albedo = rw_lin(COLOR.rgb);
	float gloss = 0.0;
	float retro = 0.0;
	// How fine detail may be here: none where a metre is under a pixel or so (no shimmer far off).
	float fine = 1.0 - smoothstep(0.08, 0.5, length(fwidth(uv)));
	if (kind < 1.5) {
		// Asphalt: its grain, blotches over tens of metres, polished wheel tracks, patches, transverse joints.
		float grain = rw_noise(uv * vec2(9.0, 7.0)) * 0.5 + rw_noise(uv * vec2(31.0, 27.0)) * 0.5;
		float blotch = rw_noise(uv * vec2(0.18, 0.05) + 17.0);
		albedo *= 0.86 + 0.24 * mix(0.5, grain, fine) + 0.12 * (blotch - 0.5);
		if (kind < 0.5) {
			float lane_t = (uv.x - 1.8) / 3.65;
			float f = fract(lane_t);
			float t0 = (f - 0.27) / 0.07;
			float t1 = (f - 0.73) / 0.07;
			float track = exp(-(t0 * t0)) + exp(-(t1 * t1));
			track *= step(uv.x, custom0.a);
			albedo *= 1.0 - 0.16 * track * (0.4 + age);
			gloss = 0.25 * track;
			// Patches: a lane's length now and then laid again (darker when new, a seam round it).
			float lane = floor(lane_t);
			float cell = floor(uv.y / 37.0);
			float h = rw_hash(vec2(lane * 7.1 + 3.0, cell));
			if (h < 0.10 + age * 0.12) {
				float along = fract(uv.y / 37.0);
				float a0 = 0.15 + 0.3 * rw_hash(vec2(cell, lane + 9.0));
				float a1 = a0 + 0.2 + 0.4 * rw_hash(vec2(lane, cell + 4.0));
				float inside = step(a0, along) * step(along, a1) * step(0.08, f) * step(f, 0.92);
				albedo = mix(albedo, albedo * (0.72 + 0.1 * h), inside);
				float seam = inside * (1.0 - smoothstep(0.0, 0.02, min(min(along - a0, a1 - along) * 37.0 / 3.65,
						min(f - 0.08, 0.92 - f))));
				albedo = mix(albedo, albedo * 0.6, seam * fine);
			}
		} else {
			// The hard shoulder: older, rougher, lighter, with the drainage channel's join.
			albedo *= 1.08;
		}
		// Joints across the road every so often.
		float joint = 1.0 - smoothstep(0.0, 0.05, abs(fract(uv.y / 61.3) - 0.5) * 61.3 - 30.6);
		albedo *= 1.0 - 0.25 * joint * fine * step(0.4, age);
	} else if (kind < 2.5) {
		float n = rw_noise(uv * vec2(3.0, 2.0));
		albedo *= 0.9 + 0.2 * mix(0.5, n, fine);
	} else if (kind < 3.5) {
		float n = rw_noise(uv * vec2(2.3, 1.7)) * 0.6 + rw_noise(uv * 0.3) * 0.4;
		albedo *= 0.8 + 0.4 * n;
	} else {
		// Paint: worn where the wheels cross it, beaded (it returns the car's beams).
		float wear = rw_noise(uv * vec2(6.0, 1.3) + 5.0);
		albedo *= 0.82 + 0.18 * mix(0.6, wear, fine);
		retro = 12.0;
	}
	vec3 n = normalize(wnrm);
	vec3 lamp = custom0.rgb;
	float wet = rw_wet * (kind < 3.5 ? 1.0 : 0.3);
	// Water lies in the wheel tracks first.
	albedo *= 1.0 - 0.45 * wet;
	float beam_e;
	vec3 col = albedo * rw_irradiance_beam(n, wpos, lamp, beam_e);
	if (retro > 0.0) {
		col += rw_retro_beam(albedo, beam_e, retro);
	}
	vec3 view = normalize(CAMERA_POSITION_WORLD - wpos);
	col += rw_wet_mirror(n, view, lamp, wet * (0.55 + gloss * 2.0) + gloss * 0.15);
	ALBEDO = rw_fog(col, wpos, CAMERA_POSITION_WORLD);
}
