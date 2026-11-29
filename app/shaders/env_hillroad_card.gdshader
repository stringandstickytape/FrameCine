// A ground-cover card (scripts/env/systems/hillroad.gd): one picture of a plant on two crossed quads, cut out by
// its alpha, lit by the sun and sky as the land is, into haze with distance. UV.y 1 at the plant's foot.
// INSTANCE_CUSTOM: r a random seed, g a brightness offset.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform sampler2D card : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 sun_dir = vec3(0.3, 0.6, 0.7);
uniform vec3 sun_colour = vec3(0.8, 0.74, 0.62);
uniform vec3 sky_colour = vec3(0.27, 0.32, 0.39);
uniform vec3 haze_colour = vec3(0.66, 0.73, 0.8);
uniform float haze_far = 3600.0;
uniform float sway = 0.04;

varying float dist;
varying float tone;

void vertex() {
	float up = 1.0 - UV.y;
	// The tips move in the wind, the foot stays.
	VERTEX.x += sin(TIME * 1.4 + INSTANCE_CUSTOM.r * 40.0) * sway * up * up;
	VERTEX.z += cos(TIME * 1.1 + INSTANCE_CUSTOM.r * 23.0) * sway * 0.6 * up * up;
	tone = INSTANCE_CUSTOM.g;
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	// A level sharper than the engine would choose: the headset's lenses and the cards' slant soften them.
	vec4 t = texture(card, UV, -1.0);
	// Darker towards the foot, where the plant shades itself.
	vec3 base = t.rgb * (1.0 + tone) * mix(0.55, 1.0, smoothstep(0.0, 0.7, 1.0 - UV.y));
	vec3 lit = base * (sky_colour * 0.95 + sun_colour * (0.35 + 0.65 * max(sun_dir.y, 0.0)));
	float haze = 1.0 - exp(-3.2 * pow(dist / haze_far, 1.5));
	ALBEDO = mix(lit, haze_colour, clamp(haze, 0.0, 1.0));
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
