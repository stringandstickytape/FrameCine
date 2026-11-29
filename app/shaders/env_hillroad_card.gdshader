// A ground-cover card (scripts/env/systems/hillroad.gd): one picture of a plant, cut out by its alpha, lit by the
// sun and sky as the land is, into haze with distance. Near the eye it is two crossed quads; from lod_near to
// lod_far the second quad narrows to nothing and the first turns about the plant's own up to face the eye, so
// beyond lod_far each plant is one quad (the owner's idea, 2026-11-29). The eye is the middle of the two eyes, so
// both see the same card.
// UV: x across the card, y 1 at the plant's foot. UV2.x: 0 the first quad, 1 the second.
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
// The card's width and height, metres (before the plant's own scale). The picture is square and as wide as the
// card: a card lower than it is wide shows the picture's lower part.
uniform float width = 1.5;
uniform float height = 1.5;
uniform float lod_near = 18.0;
uniform float lod_far = 30.0;
// With distance fewer plants are drawn (by each one's seed) and those that are grow to cover the same ground:
// all of them to thin_near, one in five from thin_far.
uniform float thin_near = 90.0;
uniform float thin_far = 380.0;

varying float dist;
varying float tone;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 up = MODEL_MATRIX[1].xyz;
	float scale = length(up);
	up /= scale;
	vec3 eye = CAMERA_POSITION_WORLD;
	float away = distance(foot, eye);
	float far = smoothstep(lod_near, lod_far, away);
	float kept = mix(1.0, 0.2, smoothstep(thin_near, thin_far, away));
	// A plant that is not kept shrinks to nothing over a band of seeds, so none blinks out.
	float here = 1.0 - smoothstep(kept, kept + 0.15, fract(INSTANCE_CUSTOM.r * 7.31));
	scale *= here * mix(1.0, 1.6, smoothstep(thin_near, thin_far, away));
	// This quad's own direction across, and the one that faces the eye (the same way round, so the picture never
	// mirrors as it turns).
	vec3 own = normalize((MODEL_MATRIX * vec4(UV2.x > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0), 0.0)).xyz);
	vec3 facing = cross(up, eye - foot);
	facing = length(facing) > 0.0001 ? normalize(facing) : own;
	if (dot(facing, own) < 0.0) {
		facing = -facing;
	}
	vec3 across = normalize(mix(own, facing, UV2.x > 0.5 ? 0.0 : far));
	float narrow = UV2.x > 0.5 ? 1.0 - far : 1.0;
	float rise = 1.0 - UV.y;
	vec3 world = foot + across * ((UV.x - 0.5) * width * scale * narrow) + up * (rise * height * scale);
	// The tips move in the wind, the foot stays.
	world += across * (sin(TIME * 1.4 + INSTANCE_CUSTOM.r * 40.0) * sway * rise * rise);
	tone = INSTANCE_CUSTOM.g;
	vec4 view = VIEW_MATRIX * vec4(world, 1.0);
	dist = length(view.xyz);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	// A level sharper than the engine would choose: the headset's lenses and the cards' slant soften them.
	vec4 t = texture(card, vec2(UV.x, 1.0 - (1.0 - UV.y) * height / width), -1.0);
	// Darker towards the foot, where the plant shades itself.
	vec3 base = t.rgb * (1.0 + tone) * mix(0.55, 1.0, smoothstep(0.0, 0.7, 1.0 - UV.y));
	vec3 lit = base * (sky_colour * 0.95 + sun_colour * (0.35 + 0.65 * max(sun_dir.y, 0.0)));
	float haze = 1.0 - exp(-3.2 * pow(dist / haze_far, 1.5));
	ALBEDO = mix(lit, haze_colour, clamp(haze, 0.0, 1.0));
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
