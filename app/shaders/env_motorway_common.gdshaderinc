// The motorway system's road frame (scripts/env/systems/motorway.gd; docs/environments/motorway.md), shared by all of
// its shaders. The viewer sits still at the room's origin and the road comes to them along -Z. The road's bend and
// rise ahead and behind are a profile the system writes every frame:
//   curve_prof  32 slots from z = +32 to z = -182: (x offset, y offset, lit 0..1, lamp style 1 SOX / 2 SON)
//   far_prof    40 slots from z = -182, one every 100 m, to 4 km: (x offset, y offset, the road's yaw there, 0)
// Every vertex and every instance is moved by the profile at its own z, so road, land and things stay together.

const float MW_Z_BACK = 32.0;
const float MW_Z_FRONT = -182.0;
const float MW_Z_SPAN = 214.0;
const int MW_SLOTS = 32;
const int MW_FAR_SLOTS = 40;
const float MW_FAR_STEP = 100.0;

uniform vec4 curve_prof[32];
uniform vec4 far_prof[40];

vec4 mw_curve(float z_local) {
	float t = clamp((MW_Z_BACK - z_local) / MW_Z_SPAN, 0.0, 1.0) * float(MW_SLOTS - 1);
	int i0 = int(floor(t));
	int i1 = min(i0 + 1, MW_SLOTS - 1);
	return mix(curve_prof[i0], curve_prof[i1], fract(t));
}

// The road's place at z: its x and y offset there, and its yaw (positive: it bends to the left, as Basis(UP, yaw)).
vec3 mw_frame(float z_local) {
	if (z_local < MW_Z_FRONT) {
		float t = clamp((MW_Z_FRONT - z_local) / MW_FAR_STEP, 0.0, float(MW_FAR_SLOTS - 1));
		int i0 = int(floor(t));
		int i1 = min(i0 + 1, MW_FAR_SLOTS - 1);
		vec4 f = mix(far_prof[i0], far_prof[i1], fract(t));
		return f.xyz;
	}
	vec4 c = mw_curve(z_local);
	return vec3(c.x, c.y, atan(mw_curve(z_local + 3.0).x - mw_curve(z_local - 3.0).x, 6.0));
}

// Haze over a distance in metres. The air near the car is thick (the land ends 180 m off and must be gone by then);
// past 150 m only the weather's own fog goes on thickening, so a cooling tower two miles off still stands in the haze.
float mw_haze(float dist, float fog_density, float near_rate, float fog_rate) {
	float tau = (near_rate + fog_density * fog_rate) * min(dist, 150.0)
			+ (0.00035 + fog_density * fog_rate) * max(dist - 150.0, 0.0);
	return 1.0 - exp(-tau);
}

// A vertex in view space, brought nearer along its own ray when it is further than MW_NEAR: the same picture for
// that eye, and for both eyes, since each ray is its own eye's. The sky's Moon is a quad 178 m off and its stars are
// at 185 m (sky.gd), the camera's far plane is 200 m (scenes/main.tscn), and a cooling tower is seen from two miles:
// so everything of the motorway further than 160 m is drawn in the 14 m after it, in its true order. Every shader of
// the system ends its vertex() with this (render_mode skip_vertex_transform), the road and the land too, or a hill
// 170 m off would be drawn behind a tower a mile beyond it.
const float MW_NEAR = 160.0;

vec3 mw_fit(vec3 view_pos) {
	float d = length(view_pos);
	if (d > MW_NEAR) {
		view_pos *= (MW_NEAR + 14.0 * (1.0 - exp(-(d - MW_NEAR) / 1500.0))) / d;
	}
	return view_pos;
}

// How much of the sky's and the sun's light there is, from the system's day_level: all of it by day, a fifth at
// dusk, next to none at night. After dark the road and the land are black but for what a lamp, a headlight or
// lightning puts on them (until 2026-11-26 a night kept a third of the day's light).
float mw_light(float day) {
	return 0.012 + 0.988 * smoothstep(0.06, 0.62, day);
}

// A screen-door pattern (interleaved gradient noise) for things that come out of the distance: 0..1 per pixel.
float mw_dither(vec2 frag) {
	return fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
}
