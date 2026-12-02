// Night-time cabin interior window reflection (scripts/env/systems/kit/m1_grand_tour.gd): subtle blurred warm
// interior reflection vignetted gently toward the glass edges so the centre view stays clear. Zero cost when off.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform float strength = 0.0;
uniform vec3 warm_colour = vec3(0.95, 0.78, 0.52);
uniform float aspect = 1.8;

void fragment() {
	if (strength <= 0.002) {
		discard;
	}
	vec2 c = (UV - 0.5) * 2.0;
	float edge_r = length(vec2(c.x * 0.92, c.y * 1.08));
	// Gentle edge vignette leaving the central viewing window clean and unobstructed.
	float vignette = smoothstep(0.32, 1.18, edge_r);
	float upper_lamp = smoothstep(0.58, 0.04, UV.y) * (0.55 + 0.45 * (0.5 + 0.5 * cos((UV.x - 0.5) * aspect * 3.2)));
	float lower_sill = smoothstep(0.60, 1.0, UV.y) * 0.55;
	float interior = clamp(vignette * 0.75 + upper_lamp * 0.42 + lower_sill * 0.32, 0.0, 1.0);
	float centre_clear = mix(0.28, 1.0, smoothstep(0.18, 0.85, edge_r));
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float om = 1.0 - clamp(ndv, 0.0, 1.0);
	float angle = mix(0.75, 1.0, om * om);
	ALBEDO = warm_colour * mix(0.75, 1.15, upper_lamp);
	ALPHA = clamp(interior * centre_clear * angle * 0.16 * strength, 0.0, 0.18);
}
