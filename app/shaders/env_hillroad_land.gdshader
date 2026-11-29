// The hill road's land, verges and water (scripts/env/systems/hillroad.gd): the land's baked colour by its place,
// lit by a sun and the sky in the land's own frame (the land turns under the car), into haze with distance.
shader_type spatial;
render_mode unshaded, shadows_disabled, specular_disabled, fog_disabled;

uniform sampler2D land_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 flat_colour = vec3(0.2, 0.3, 0.4);
uniform float flat_mix = 0.0;
uniform vec3 sun_dir = vec3(0.3, 0.6, 0.7);
uniform vec3 sun_colour = vec3(1.25, 1.15, 0.98);
uniform vec3 sky_colour = vec3(0.42, 0.5, 0.6);
uniform vec3 haze_colour = vec3(0.66, 0.73, 0.8);
uniform float haze_far = 3600.0;

varying vec3 n_land;
varying float dist;
varying vec2 near_xz;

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
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 n = normalize(n_land);
	vec3 base = mix(texture(land_tex, UV).rgb, flat_colour, flat_mix);
	// Rough ground near the car (tussocks at 0.6 m, patches at 5 m), gone by 250 m.
	float g = grain(near_xz / 0.6) * 0.6 + grain(near_xz / 5.0) * 0.4;
	base *= mix(1.0, 0.72 + 0.56 * g, (1.0 - flat_mix) * (1.0 - smoothstep(60.0, 250.0, dist)));
	vec3 lit = base * (sky_colour * (0.55 + 0.45 * n.y) + sun_colour * max(dot(n, sun_dir), 0.0));
	float haze = 1.0 - exp(-3.2 * pow(dist / haze_far, 1.5));
	ALBEDO = mix(lit, haze_colour, clamp(haze, 0.0, 1.0));
}
