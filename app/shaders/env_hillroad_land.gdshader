// The hill road's land and verges (scripts/env/systems/hillroad.gd): the land's baked colour by its place,
// lit by a sun and the sky in the land's own frame (the land turns under the car), into haze with distance.
shader_type spatial;
render_mode unshaded, shadows_disabled, specular_disabled, fog_disabled;

uniform sampler2D land_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 flat_colour = vec3(0.2, 0.3, 0.4);
uniform float flat_mix = 0.0;
// Snow lies the year round above this height, metres (a high mountain line; far above any land: none).
uniform float snow_above = 100000.0;
#include "res://shaders/env_hillroad_light.gdshaderinc"

varying vec3 n_land;
varying float dist;
varying vec2 near_xz;
varying vec3 room_p;
varying vec3 world_p;
varying float local_y;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	n_land = NORMAL;
	// Metres within this piece of land, for the ground's grain near the car.
	near_xz = VERTEX.xz;
	local_y = VERTEX.y;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	room_p = hill_to_room(world_p);
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 n = normalize(n_land);
	vec3 base = mix(texture(land_tex, UV).rgb, flat_colour, flat_mix);
	// Rough ground near the car (tussocks at 0.6 m, patches at 5 m), gone by 250 m.
	float g = grain(near_xz / 0.6) * 0.6 + grain(near_xz / 5.0) * 0.4;
	base *= mix(1.0, 0.72 + 0.56 * g, (1.0 - flat_mix) * (1.0 - smoothstep(60.0, 250.0, dist)));
	// Snow lies on all but the steepest ground, a little of the land showing through in patches near the car;
	// it is blue in its own shade.
	// The year's snow line wanders 250 m with the ground's lie (lower in a hollow's shade than on a sunny spur).
	float line_at = snow_above + 250.0 * (grain(UV * 40.0) - 0.5) - 180.0 * (n.z - n.x) * 0.7;
	float high = smoothstep(line_at - 90.0, line_at + 160.0, local_y);
	float lying = max(snow, high) * (1.0 - flat_mix) * smoothstep(0.62, 0.82, n.y + 0.08 * (g - 0.5));
	lying *= mix(1.0, smoothstep(0.08, 0.3, g), 0.35 * (1.0 - smoothstep(20.0, 120.0, dist)));
	base = mix(base, SNOW_WHITE * (0.94 + 0.06 * grain(near_xz / 0.25)), lying);
	// Wet ground is darker.
	base *= 1.0 - 0.22 * wet * (1.0 - flat_mix) * (1.0 - lying);
	ALBEDO = hill_haze_ext(hill_lit(base, n, max(dot(n, sun_dir), 0.0), room_p), dist, world_p, local_y);
}
