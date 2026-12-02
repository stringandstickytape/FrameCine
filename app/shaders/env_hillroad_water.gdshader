// Lakes and coastal sea for hillroad routes (scripts/env/systems/hillroad.gd): procedural distance-damped scrolling
// ripples, Fresnel sky gradient reflection, sun/moon glitter streak, rain-drop rings, lightning flash sheen,
// and seamless horizon melt via hill_haze_ext(). No screen-copy texture.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, specular_disabled, fog_disabled;

uniform vec3 deep_colour = vec3(0.035, 0.085, 0.135);
uniform vec3 shallow_colour = vec3(0.075, 0.155, 0.175);
uniform float ripple_scale = 1.0;
uniform float is_sea = 1.0;

#include "res://shaders/env_hillroad_light.gdshaderinc"

varying vec3 world_p;
varying vec3 local_p;
varying vec3 room_p;
varying vec3 up_world;
varying vec3 east_world;
varying vec3 south_world;
varying float dist;

float water_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	room_p = hill_to_room(world_p);
	up_world = normalize((MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	east_world = normalize((MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	south_world = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec2 xz = local_p.xz * ripple_scale;
	// Two distance-damped scrolling wave-gradient layers so distant water never shimmers at MSAA 0.
	float damp_far = 1.0 / (1.0 + dist * 0.015);
	float damp_fine = 1.0 / (1.0 + dist * 0.045);

	float p1a = dot(xz, vec2(0.19, 0.11)) + TIME * 0.95;
	float p1b = dot(xz, vec2(-0.15, 0.33)) - TIME * 1.25;
	vec2 s1 = vec2(0.19, 0.11) * cos(p1a) + vec2(-0.15, 0.33) * cos(p1b);

	float p2a = dot(xz, vec2(0.28, -0.82)) + TIME * 1.95;
	float p2b = dot(xz, vec2(-1.18, -0.49)) - TIME * 2.40;
	vec2 s2 = vec2(0.28, -0.82) * cos(p2a) + vec2(-1.18, -0.49) * cos(p2b);

	float amp1 = (0.14 + 0.11 * is_sea + 0.07 * wet) * damp_far;
	float amp2 = (0.028 + 0.018 * is_sea + 0.020 * wet) * damp_fine;

	// Subtle concentric rain-drop impact rings near the viewer when raining / wet.
	vec2 rain_slope = vec2(0.0);
	if (wet > 0.2 && dist < 90.0) {
		float r_fade = smoothstep(0.2, 0.75, wet) * (1.0 - smoothstep(25.0, 90.0, dist));
		vec2 gp = local_p.xz * 1.15;
		vec2 cell = floor(gp);
		vec2 f = fract(gp) - 0.5;
		float h = water_hash(cell);
		float age = fract(TIME * (0.75 + 0.45 * h) + h * 7.3);
		vec2 c = (vec2(water_hash(cell + 13.1), water_hash(cell + 29.7)) - 0.5) * 0.45;
		vec2 d = f - c;
		float rd = length(d);
		float rad = age * 0.42;
		float rw = (rd - rad) * 26.0;
		float ring = exp(-(rw * rw)) * (1.0 - age) * smoothstep(0.0, 0.08, age);
		vec2 rdir = rd > 0.001 ? d / rd : vec2(0.0);
		rain_slope = rdir * (ring * 0.22 * r_fade);
	}

	vec2 slope = s1 * amp1 + s2 * amp2 + rain_slope;
	vec3 uw = normalize(up_world);
	vec3 n_world = normalize(uw - normalize(east_world) * slope.x - normalize(south_world) * slope.y);

	vec3 view_w = normalize(CAMERA_POSITION_WORLD - world_p);
	float ndv = clamp(dot(n_world, view_w), 0.0, 1.0);
	float om = 1.0 - ndv;
	float om2 = om * om;
	float fres = 0.02 + 0.98 * (om2 * om2 * om);

	// Water body: deeper slate-blue on open sea, slightly shallower teal on inland lakes.
	vec3 body = mix(deep_colour, shallow_colour, 0.30 + 0.35 * (1.0 - is_sea) + 0.35 * ndv);
	vec3 water_base = body * (sky_colour * 0.95 + sun_colour * (max(sun_dir.y, 0.0) * 0.55)
			+ vec3(0.55, 0.62, 0.80) * (lightning * 0.5));

	// Sky gradient reflection along the reflected view ray (horizon haze_colour to zenith sky_colour).
	vec3 refl = reflect(-view_w, n_world);
	float refl_y = clamp(dot(refl, uw), 0.0, 1.0);
	vec3 sky_refl = mix(haze_colour, sky_colour * 1.15, smoothstep(0.0, 0.55, refl_y));
	sky_refl += vec3(0.65, 0.72, 0.92) * (lightning * 0.85);

	vec3 col = mix(water_base, sky_refl, clamp(fres * 0.92 + 0.06, 0.0, 0.96));

	// Directional sun / faint moon glitter streak along reflected hill_sun_world, damped by rain/overcast & distance.
	float sun_clear = clamp(1.0 - wet * 0.75, 0.12, 1.0);
	float r_sun = max(dot(refl, hill_sun_world.xyz), 0.0);
	float glit_damp = 1.0 / (1.0 + dist * 0.0025);
	float night_moon = smoothstep(0.22, 0.05, hill_viewer_world.w) * smoothstep(0.02, 0.18, hill_sun_world.y);
	vec3 glitter_col = sun_colour * 1.45 + vec3(0.08, 0.11, 0.18) * night_moon;
	float r2 = r_sun * r_sun;
	float r4 = r2 * r2;
	float r8 = r4 * r4;
	float r16 = r8 * r8;
	float r32 = r16 * r16;
	float r64 = r32 * r32;
	float r160 = r64 * r64 * r32;
	float streak = (r32 * 0.48 + r160 * 2.0) * sun_clear * glit_damp;
	col += glitter_col * (streak * (0.35 + 0.65 * fres));

	// A sea with its own light (the estuaries and shore waters too; a journey that never was: the profile's stages give `hill_stage.w`): from a third,
	// lines of cold light on the swell near the shore; from two thirds, the whole sea glowing softly and, far out,
	// a thousand small warm lights riding on it.
	vec3 own = vec3(0.0);
	if (hill_stage.w > 0.01) {
		float sl = hill_stage.w;
		// (The sea is a few great quads: the distance is found here, not at their far corners.)
		float fd = length(world_p - hill_viewer_world.xyz);
		float crest = sin(p1a) * 0.5 + sin(p1b) * 0.5;
		// Thin wavy lines along the swell's crests, the nearer the brighter.
		float ln = sin(p1a + 0.9 * sin(p1b * 0.7));
		float lines = smoothstep(0.93, 1.0, ln) * (1.0 - smoothstep(60.0, 700.0, fd)) * (0.6 + 0.4 * sin(p1b * 1.7));
		vec3 cold = vec3(0.10, 0.62, 0.78);
		own += cold * lines * smoothstep(0.2, 0.45, sl) * 0.45;
		float whole = smoothstep(0.55, 0.95, sl);
		own += cold * (0.022 + 0.018 * crest) * whole;
		vec2 cell = floor(local_p.xz / 23.0);
		vec2 f = fract(local_p.xz / 23.0) - 0.5;
		float hh = water_hash(cell);
		vec2 at = (vec2(water_hash(cell + 7.7), water_hash(cell + 19.3)) - 0.5) * 0.7;
		float d = length(f - at) * 23.0;
		float size = 0.45 + fd * 0.005;
		float lamp = smoothstep(size, size * 0.3, d) * step(0.6, hh)
				* (0.75 + 0.25 * sin(TIME * (0.6 + hh) + hh * 40.0));
		own += vec3(1.0, 0.66, 0.28) * lamp * whole * smoothstep(40.0, 160.0, fd) * (1.0 - smoothstep(1500.0, 3200.0, fd)) * 1.6;
	}

	// Soft headlamp bounce on immediately adjacent causeway / lakeside water.
	col += body * hill_beams_n(room_p, hill_to_room_dir(n_world)) * 0.35;

	// (Its own light is added after the haze: it is light, and it has its own fade with distance.)
	ALBEDO = hill_haze_ext(col, dist, world_p, local_p.y) + own;
}
