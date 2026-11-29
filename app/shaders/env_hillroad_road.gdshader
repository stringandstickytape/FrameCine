// The hill road's paving (scripts/env/systems/hillroad.gd): worn tarmac with edge lines and a broken centre line.
// UV.x across the road (0 left, 1 right), UV.y metres along it.
shader_type spatial;
render_mode unshaded, shadows_disabled, specular_disabled, fog_disabled;

uniform vec3 sun_dir = vec3(0.3, 0.6, 0.7);
uniform vec3 sun_colour = vec3(1.25, 1.15, 0.98);
uniform vec3 sky_colour = vec3(0.42, 0.5, 0.6);
uniform vec3 haze_colour = vec3(0.66, 0.73, 0.8);
uniform float haze_far = 3600.0;
uniform float width = 5.5;

varying float dist;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float across = UV.x * width;
	// Worn tarmac: fine grit near the car, soft patches along the road.
	vec2 p = vec2(across, UV.y);
	float grit = hash(floor(p * 40.0)) * (1.0 - smoothstep(6.0, 30.0, dist));
	float patch = sin(p.y * 0.37) * sin(p.y * 0.11 + across * 0.9) * 0.5 + 0.5;
	vec3 base = vec3(0.20, 0.20, 0.21) * (0.9 + 0.1 * grit + 0.12 * patch);
	// Edge lines 0.1 m wide 0.2 m in; a centre line 0.1 m wide, 4 m marks and 2 m gaps.
	float edge = step(abs(across - 0.25), 0.05) + step(abs(across - (width - 0.25)), 0.05);
	float centre = step(abs(across - width * 0.5), 0.05) * step(fract(UV.y / 6.0), 0.667);
	base = mix(base, vec3(0.78), clamp(edge + centre, 0.0, 1.0) * 0.85);
	vec3 lit = base * (sky_colour + sun_colour * max(sun_dir.y, 0.0));
	float haze = 1.0 - exp(-3.2 * pow(dist / haze_far, 1.5));
	ALBEDO = mix(lit, haze_colour, clamp(haze, 0.0, 1.0));
}
