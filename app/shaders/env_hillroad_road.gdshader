// The hill road's paving (scripts/env/systems/hillroad.gd): worn tarmac with edge lines and a broken centre line.
// UV.x across the road (0 left, 1 right), UV.y metres along it.
shader_type spatial;
render_mode unshaded, shadows_disabled, specular_disabled, fog_disabled;

uniform float width = 5.5;
#include "res://shaders/env_hillroad_light.gdshaderinc"

varying float dist;
varying vec3 room_p;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Derivative-filtered line of width 2 * half_w centred at d = 0 (sub-pixel fades out instead of crawling without MSAA).
float aa_line(float d, float half_w, float fw) {
	float w = max(fw, 0.002);
	return (1.0 - smoothstep(max(half_w - w, 0.0), half_w + w, abs(d))) * clamp(half_w / w, 0.0, 1.0);
}

void vertex() {
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	room_p = (room_inv * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float across = UV.x * width;
	// Worn tarmac: fine grit near the car, soft patches along the road.
	vec2 p = vec2(across, UV.y);
	float grit = hash(floor(p * 40.0)) * (1.0 - smoothstep(6.0, 30.0, dist));
	float patch = sin(p.y * 0.37) * sin(p.y * 0.11 + across * 0.9) * 0.5 + 0.5;
	vec3 base = vec3(0.20, 0.20, 0.21) * (0.9 + 0.1 * grit + 0.12 * patch);
	// Edge lines 0.1 m wide 0.2 m in; a centre line 0.1 m wide, 4 m marks and 2 m gaps, derivative-filtered.
	float fw_x = fwidth(across);
	float fw_y = max(fwidth(UV.y), 0.002);
	float edge = aa_line(across - 0.25, 0.05, fw_x) + aa_line(across - (width - 0.25), 0.05, fw_x);
	float dash_y = mod(UV.y, 6.0);
	float dash = smoothstep(0.0, fw_y, dash_y) * (1.0 - smoothstep(4.0 - fw_y, 4.0 + fw_y, dash_y));
	float centre = aa_line(across - width * 0.5, 0.05, fw_x) * dash;
	base = mix(base, vec3(0.78), clamp(edge + centre, 0.0, 1.0) * 0.85);
	// Snow: ploughed to the sides, a ridge of slush down the middle, the wheel tracks clear and wet.
	float side = min(across, width - across);
	float slush = snow * max(1.0 - smoothstep(0.35, 0.95 + 0.25 * sin(UV.y * 0.9), side),
			0.55 * (1.0 - smoothstep(0.1, 0.4 + 0.12 * sin(UV.y * 1.7), abs(across - width * 0.5))));
	base = mix(base * (1.0 - 0.3 * snow), SNOW_WHITE * (0.82 + 0.1 * grit), slush);
	// Wet tarmac is darker and takes a little of the sky.
	base *= 1.0 - 0.45 * wet;
	vec3 lit = hill_lit(base, vec3(0.0, 1.0, 0.0), max(sun_dir.y, 0.0), room_p) + sky_colour * (0.12 * wet);
	ALBEDO = hill_haze(lit, dist);
}
