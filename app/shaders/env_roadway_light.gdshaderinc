// The roadway's one lighting model (docs/environments/roadway.md): every roadway shader includes this and is lit
// the same way, without a live light. roadway.gd sets the uniforms on its few materials when the light changes, and
// the car's frame every frame:
//   the sun          rw_sun_dir (towards it, in the world), rw_sun_col (linear, its strength in it)
//   the sky          a hemisphere: rw_sky_up from above, rw_sky_low from the horizon and below
//   street lamps     baked into each vertex (CUSTOM0.rgb, linear) by the chunk builder; rw_lamps turns them on
//   the car's lamps  two dipped beams from the car's own front (rw_head, rw_head_l/r), lighting the road and
//                    answering from what is retroreflective (signs, studs, markers, paint): what a motorway at night is
//   the air          fog towards rw_fog_col, rw_fog_k per metre (Koschmieder: 3.9 / visibility), with solar Mie glow
//   the wet          rw_wet: darker, glossier surfaces that mirror the sky and the lamps
// Colours in the meshes are sRGB-ish and squared to linear here.

uniform vec3 rw_sun_dir = vec3(0.3, 0.6, -0.7);
uniform vec3 rw_sun_col = vec3(1.0, 0.95, 0.88);
uniform vec3 rw_sky_up = vec3(0.35, 0.45, 0.6);
uniform vec3 rw_sky_low = vec3(0.45, 0.48, 0.5);
uniform vec3 rw_fog_col = vec3(0.6, 0.65, 0.7);
uniform float rw_fog_k = 0.0002;
uniform float rw_lamps = 0.0;
uniform float rw_head = 0.0;
uniform float rw_wet = 0.0;
uniform float rw_lightning = 0.0;
// The room's frame (the car's: the viewer's seat at its origin, the car facing -z) from the world.
uniform mat4 rw_room_inv = mat4(1.0);
// The vehicle's dipped-beam lamp origins in room space (configurable per cabin height / wheelbase).
uniform vec3 rw_head_l = vec3(-0.72, 0.36, -2.3);
uniform vec3 rw_head_r = vec3(0.72, 0.36, -2.3);

vec3 rw_lin(vec3 c) {
	return c * c;
}

// One dipped beam's light at p (the room's frame), on a surface with normal n (room frame): a flat cut-off just
// under the lamp's level, raised on the nearside (the left: traffic keeps left), spread about 25 degrees each way.
// Uses fast small-angle ratios calibrated to the original atan/asin cutoffs.
float rw_beam(vec3 lamp, vec3 p, vec3 n) {
	vec3 d = p - lamp;
	if (d.z > -0.5) {
		return 0.0;
	}
	float dist = length(d);
	vec3 dir = d / dist;
	float hor = dir.x / max(-dir.z, 0.05);
	float ver = dir.y;
	float cut = mix(-0.012, 0.035, smoothstep(-0.030, -0.182, hor));
	float v_mask = smoothstep(cut + 0.025, cut - 0.004, ver);
	float h_mask = 1.0 - smoothstep(0.331, 0.714, abs(hor));
	// A grazing road still shows in the beams (the beam's hot spot is tens of thousands of candela and the eye is
	// dark-adapted): what reads is closer to a wrapped light than to the bare cosine.
	float facing = 0.2 + clamp(dot(n, -dir), 0.0, 1.0);
	float spread = 11.0 / (1.0 + (dist / 15.0) * (dist / 15.0));
	return v_mask * h_mask * facing * spread;
}

// Both beams at a world point with a world normal: their light (0 when they are off).
float rw_headlamps(vec3 p_world, vec3 n_world) {
	if (rw_head <= 0.001) {
		return 0.0;
	}
	vec3 p = (rw_room_inv * vec4(p_world, 1.0)).xyz;
	vec3 n = normalize(mat3(rw_room_inv) * n_world);
	return rw_head * 0.5 * (rw_beam(rw_head_l, p, n) + rw_beam(rw_head_r, p, n));
}

// The light falling on a surface (linear, before its albedo), also returning the scalar headlamp term `beam_e`
// so retroreflective surfaces reuse the same beam evaluation without running rw_beam() again.
vec3 rw_irradiance_beam(vec3 n_world, vec3 p_world, vec3 lamp_rgb, out float beam_e) {
	float sun = max(dot(n_world, normalize(rw_sun_dir)), 0.0);
	vec3 sky = mix(rw_sky_low, rw_sky_up, clamp(n_world.y * 0.5 + 0.5, 0.0, 1.0));
	beam_e = rw_headlamps(p_world, n_world);
	vec3 light = rw_sun_col * sun + sky + lamp_rgb * rw_lamps * 1.15;
	light += vec3(0.96, 0.97, 1.0) * beam_e;
	light += vec3(0.55, 0.62, 0.85) * rw_lightning * 0.6;
	return light;
}

// Backwards-compatible irradiance helper.
vec3 rw_irradiance(vec3 n_world, vec3 p_world, vec3 lamp_rgb) {
	float beam_e;
	return rw_irradiance_beam(n_world, p_world, lamp_rgb, beam_e);
}

// Retroreflective return reusing the precomputed scalar headlamp intensity `beam_e`.
vec3 rw_retro_beam(vec3 albedo, float beam_e, float gain) {
	return albedo * (beam_e * gain);
}

// What a retroreflective surface sends back to the eye from the car's own beams (the eye is beside the lamps).
vec3 rw_retro(vec3 albedo, vec3 p_world, vec3 n_world, float gain) {
	return rw_retro_beam(albedo, rw_headlamps(p_world, n_world), gain);
}

// The air between the eye and the surface, with subtle sun-warmed forward-scatter (Mie glow) toward rw_sun_dir.
vec3 rw_fog(vec3 col, vec3 p_world, vec3 cam) {
	vec3 dv = p_world - cam;
	float dist = length(dv);
	float f = clamp(1.0 - exp(-dist * rw_fog_k), 0.0, 1.0);
	vec3 fog_c = rw_fog_col;
	float sun_lum = max(rw_sun_col.r, max(rw_sun_col.g, rw_sun_col.b));
	if (sun_lum > 0.02 && dist > 1.0) {
		vec3 sun_d = normalize(rw_sun_dir);
		float low_sun = smoothstep(0.55, 0.04, sun_d.y) * smoothstep(-0.04, 0.06, sun_d.y);
		float sd = max(dot(dv / dist, sun_d), 0.0);
		float s2 = sd * sd;
		float s4 = s2 * s2;
		float mie = (s4 * sd * 0.5 + s4 * s4 * 0.5) * (0.22 + 0.78 * low_sun);
		vec3 sun_tint = rw_sun_col / max(sun_lum, 0.001);
		vec3 warm_fog = fog_c + sun_tint * (0.35 * min(sun_lum, 1.2));
		fog_c = mix(fog_c, warm_fog, clamp(mie * 0.65, 0.0, 0.65));
	}
	return mix(col, fog_c, f);
}

// A wet surface's mirror: the sky towards the reflected ray, more at a grazing angle.
vec3 rw_wet_mirror(vec3 n_world, vec3 view_world, vec3 lamp_rgb, float amount) {
	float ndv = clamp(dot(n_world, view_world), 0.0, 1.0);
	float om = 1.0 - ndv;
	float om2 = om * om;
	float fres = 0.03 + 0.97 * (om2 * om2 * om);
	vec3 r = reflect(-view_world, n_world);
	vec3 sky = mix(rw_sky_low, rw_sky_up, clamp(r.y, 0.0, 1.0));
	return (sky * 0.9 + lamp_rgb * rw_lamps * 1.6) * fres * amount;
}

float rw_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float rw_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(rw_hash(i), rw_hash(i + vec2(1.0, 0.0)), u.x),
			mix(rw_hash(i + vec2(0.0, 1.0)), rw_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
