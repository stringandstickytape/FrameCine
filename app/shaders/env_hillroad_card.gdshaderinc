// The body of the card shaders (env_hillroad_card.gdshader, env_hillroad_tree.gdshader): CARD_ARRAY set, the
// picture is a layer of an array (INSTANCE_CUSTOM.a says which).

#ifdef CARD_ARRAY
uniform sampler2DArray cards : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying float layer;
#else
uniform sampler2D card : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
#endif
uniform float sway = 0.04;
// The season's cast on the plant (summer: none).
uniform vec3 tint = vec3(1.0);
#include "res://shaders/env_hillroad_light.gdshaderinc"
// The card's width and height, metres (before the plant's own scale). The picture is square and as wide as the
// card: a card lower than it is wide shows the picture's lower part.
uniform float width = 1.5;
uniform float height = 1.5;
// How dark the foot is against the top (a low plant shades itself; a tree less).
uniform float foot_shade = 0.55;
uniform float lod_near = 25.0;
uniform float lod_far = 40.0;
// With distance fewer plants are drawn (by each one's seed) and those that are grow to cover the same ground:
// all of them to thin_near, one in five from thin_far.
uniform float thin_near = 90.0;
uniform float thin_far = 380.0;
// How strongly the picture's bright parts shine with their own light after dark (a tree's rides with it).
uniform float glow = 0.0;
varying float own_glow;

varying float dist;
varying float tone;
varying vec3 room_p;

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
#ifdef CARD_ARRAY
	// A tree's third number: its glow, or below zero a thing that does not sway (a windmill).
	layer = INSTANCE_CUSTOM.a;
	own_glow = max(INSTANCE_CUSTOM.b, 0.0);
	world += across * (sin(TIME * 1.4 + INSTANCE_CUSTOM.r * 40.0) * sway * rise * rise * step(-0.5, INSTANCE_CUSTOM.b));
#else
	own_glow = glow;
	world += across * (sin(TIME * 1.4 + INSTANCE_CUSTOM.r * 40.0) * sway * rise * rise);
#endif
	tone = INSTANCE_CUSTOM.g;
	room_p = (room_inv * vec4(world, 1.0)).xyz;
	vec4 view = VIEW_MATRIX * vec4(world, 1.0);
	dist = length(view.xyz);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	// A level sharper than the engine would choose: the headset's lenses and the cards' slant soften them.
#ifdef CARD_ARRAY
	vec4 t = texture(cards, vec3(UV, floor(layer + 0.5)), -0.5);
#else
	vec4 t = texture(card, vec2(UV.x, 1.0 - (1.0 - UV.y) * height / width), -1.0);
#endif
	// Darker towards the foot, where the plant shades itself.
	vec3 base = t.rgb * (1.0 + tone) * mix(foot_shade, 1.0, smoothstep(0.0, 0.7, 1.0 - UV.y));
	base *= tint * (1.0 - 0.15 * wet);
	// A plant takes the sun from every side: most of it whatever the card faces.
	vec3 lit = hill_lit(base, vec3(0.0, 0.9, 0.0), 0.35 + 0.65 * max(sun_dir.y, 0.0), room_p);
	// Its own light: the picture's bright and coloured parts, breathing slowly.
	float bright = max(t.r, max(t.g, t.b));
	lit += t.rgb * (own_glow * shine * smoothstep(0.3, 0.75, bright) * 1.15);
	ALBEDO = hill_haze(lit, dist);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
