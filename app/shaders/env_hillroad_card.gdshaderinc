// The body of the card shaders (env_hillroad_card.gdshader, env_hillroad_tree.gdshader,
// env_hillroad_card_array.gdshader):
//   - default: single Texture2D `card`
//   - CARD_ARRAY: Texture2DArray `cards`, layer from INSTANCE_CUSTOM.a (trees)
//   - CARD_ARRAY + CARD_POOL: pooled ground-cover Texture2DArray `cards`, per-layer dimensions & flags in
//     `card_dims[64]` and `card_flags[64]` indexed by INSTANCE_CUSTOM.a.

#ifdef CARD_ARRAY
uniform sampler2DArray cards : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
#else
uniform sampler2D card : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
#endif

// The season's cast on the plant (summer: none).
uniform vec3 tint = vec3(1.0);
#include "res://shaders/env_hillroad_light.gdshaderinc"

uniform float lod_near = 25.0;
uniform float lod_far = 40.0;

#ifdef CARD_POOL
// Per-layer pooled card properties:
//   card_dims[i]  = (width, height, sway, foot_shade)
//   card_flags[i] = (thin_near, thin_far, glow, height / width)
uniform vec4 card_dims[64];
uniform vec4 card_flags[64];
#else
uniform float sway = 0.04;
// The card's width and height, metres (before the plant's own scale). The picture is square and as wide as the
// card: a card lower than it is wide shows the picture's lower part.
uniform float width = 1.5;
uniform float height = 1.5;
// How dark the foot is against the top (a low plant shades itself; a tree less).
uniform float foot_shade = 0.55;
// With distance fewer plants are drawn (by each one's seed) and those that are grow to cover the same ground:
// all of them to thin_near, one in five from thin_far.
uniform float thin_near = 90.0;
uniform float thin_far = 380.0;
// How strongly the picture's bright parts shine with their own light after dark (a tree's rides with it).
uniform float glow = 0.0;
#endif

// Packed flat per-instance attributes: x = tone, y = own_glow, z = foot_shade, w = foliage translucency flag.
varying flat vec4 v_meta;
// Sun direction projected onto this card's orthonormal (across, up, front) world basis for 3D crown shading.
varying flat vec3 v_sun_local;
#ifdef CARD_ARRAY
// x = array layer, y = height/width aspect (1.0 for square tree cards).
varying flat vec2 v_arr;
#endif
// How much of a glowing sea's light the card stands in (a journey that never was: `hill_stage.w`): all of it with
// its foot at the sea's level, none a few metres above it. A sea stack or a boat at night is black on black without.
varying flat float v_sea;
// xyz = world position, w = view distance.
varying vec4 v_world_dist;
// xyz = room position (for headlamps), w = land-frame altitude (for valley mist).
varying vec4 v_room_ly;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 up = MODEL_MATRIX[1].xyz;
	float scale = length(up);
	up /= max(scale, 0.0001);
	// Cyclopean midpoint so both eyes see the exact same billboard orientation (zero binocular rivalry).
	vec3 eye = hill_viewer_world.xyz;
	float away = distance(foot, eye);
	float far = smoothstep(lod_near, lod_far, away);

#if defined(CARD_POOL)
	int idx = clamp(int(floor(INSTANCE_CUSTOM.a + 0.5)), 0, 63);
	vec4 dims = card_dims[idx];
	vec4 flags = card_flags[idx];
	float wd = dims.x;
	float h = dims.y;
	float sw = dims.z;
	float fs = dims.w;
	float t_near = flags.x;
	float t_far = flags.y;
	float gl = flags.z;
	float aspect_hw = flags.w;
	float foliage = step(0.001, sw);
	v_arr = vec2(float(idx), aspect_hw);
#elif defined(CARD_ARRAY)
	float wd = width;
	float h = height;
	// A tree's third number: its glow, or below zero a thing that does not sway (a windmill).
	float sw_mask = step(-0.5, INSTANCE_CUSTOM.b);
	float sw = sway * sw_mask;
	float fs = foot_shade;
	float t_near = thin_near;
	float t_far = thin_far;
	float gl = max(INSTANCE_CUSTOM.b, 0.0);
	float foliage = step(0.001, sw);
	v_arr = vec2(INSTANCE_CUSTOM.a, 1.0);
#else
	float wd = width;
	float h = height;
	float sw = sway;
	float fs = foot_shade;
	float t_near = thin_near;
	float t_far = thin_far;
	float gl = glow;
	float foliage = step(0.001, sw);
#endif

	float kept = mix(1.0, 0.2, smoothstep(t_near, t_far, away));
	// A plant that is not kept shrinks to nothing over a band of seeds, so none blinks out.
	float here = 1.0 - smoothstep(kept, kept + 0.15, fract(INSTANCE_CUSTOM.r * 7.31));
	scale *= here * mix(1.0, 1.6, smoothstep(t_near, t_far, away));

	// This quad's own direction across, and the one that faces the eye. Flip `own` to align with `facing` only on
	// the primary quad (UV2.x <= 0.5) so distant billboards never mirror on bends and near quads flip only edge-on.
	vec3 own = normalize((MODEL_MATRIX * vec4(UV2.x > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0), 0.0)).xyz);
	vec3 facing = cross(up, eye - foot);
	facing = length(facing) > 0.0001 ? normalize(facing) : own;
	if (UV2.x <= 0.5 && dot(own, facing) < 0.0) {
		own = -own;
	}
	vec3 across = normalize(mix(own, facing, UV2.x > 0.5 ? 0.0 : far));
	float narrow = UV2.x > 0.5 ? 1.0 - far : 1.0;
	float rise = 1.0 - UV.y;
	vec3 world = foot + across * ((UV.x - 0.5) * wd * scale * narrow) + up * (rise * h * scale);
	// The tips move in the wind, the foot stays.
	world += across * (sin(TIME * 1.4 + INSTANCE_CUSTOM.r * 40.0) * sw * rise * rise);

	// Orthonormal card frame (across, up, front) for 3D spherical crown shading in world space.
	vec3 front = cross(across, up);
	if (dot(front, eye - foot) < 0.0) {
		front = -front;
	}
	front = length(front) > 0.0001 ? normalize(front) : vec3(0.0, 0.0, 1.0);
	v_sun_local = vec3(dot(across, hill_sun_world.xyz), dot(up, hill_sun_world.xyz), dot(front, hill_sun_world.xyz));
	v_meta = vec4(INSTANCE_CUSTOM.g, gl, fs, foliage);
	// (The sea's level is the mist's floor where there is a sea: hillroad.gd _compute_mist_base_y().)
	v_sea = hill_stage.w * (1.0 - smoothstep(mist_base_y + 0.8, mist_base_y + 3.0, foot.y));

	vec3 rp = hill_to_room(world);
	// MultiMesh node sits at land Y = 0, and `up` is land +Y in world space -> exact land elevation.
	float ly = dot(world - NODE_POSITION_WORLD, up);
	vec4 view = VIEW_MATRIX * vec4(world, 1.0);
	v_world_dist = vec4(world, length(view.xyz));
	v_room_ly = vec4(rp, ly);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	// Slight negative mip bias tuned for coverage-preserving ASTC mipmaps.
#if defined(CARD_POOL)
	vec4 t = texture(cards, vec3(UV.x, 1.0 - (1.0 - UV.y) * v_arr.y, floor(v_arr.x + 0.5)), -0.25);
#elif defined(CARD_ARRAY)
	vec4 t = texture(cards, vec3(UV, floor(v_arr.x + 0.5)), -0.25);
#else
	vec4 t = texture(card, vec2(UV.x, 1.0 - (1.0 - UV.y) * height / width), -0.35);
#endif
	// Early cutout before lighting and haze ALU.
	if (t.a < 0.45) {
		discard;
	}

	float tone = v_meta.x;
	float own_glow = v_meta.y;
	float fs = v_meta.z;
	float foliage = v_meta.w;
	vec3 world_p = v_world_dist.xyz;
	float dist = v_world_dist.w;
	vec3 room_p = v_room_ly.xyz;
	float local_y = v_room_ly.w;

	// Darker towards the foot, where the plant shades itself.
	vec3 base = t.rgb * (1.0 + tone) * mix(fs, 1.0, smoothstep(0.0, 0.7, 1.0 - UV.y));
	base *= tint * (1.0 - 0.15 * wet);

	// Subtle 3D spherical crown normal variation across the card face.
	vec2 c = vec2(UV.x * 2.0 - 1.0, (1.0 - UV.y) * 2.0 - 1.0);
	vec3 cn = normalize(vec3(c.x * 0.48, 0.62 + 0.32 * c.y, 0.42));
	float ndl = dot(cn, v_sun_local);
	float wrap_sun = max((ndl + 0.45) / 1.45, 0.0);
	float sun_part = mix(0.28 + 0.52 * max(sun_dir.y, 0.0), wrap_sun, 0.58);
	vec3 lit = hill_lit(base, vec3(0.0, cn.y, 0.0), sun_part, room_p);

	// Soft backlit sun translucency through foliage crowns when looking toward the sun.
	if (foliage > 0.5) {
		vec3 dv = world_p - hill_viewer_world.xyz;
		float dlen = max(length(dv), 0.001);
		float back_dot = max(dot(dv / dlen, hill_sun_world.xyz), 0.0);
		float back_lobe = back_dot * back_dot * back_dot;
		float edge_thin = smoothstep(0.15, 0.85, 1.0 - UV.y) * (0.45 + 0.55 * abs(c.x));
		lit += base * sun_colour * (back_lobe * edge_thin * 0.32);
	}

	// A wave of light along the line (hillroad_fantasy.gd): a glowing card is lit where the wave's front has passed
	// (the way out) or has not yet been left behind (the way back). How far ahead of the seat a card is: its place
	// in the room (the way is -z).
	vec3 glow_tint = vec3(1.0);
	if (hill_stage.y > 2.5) {
		// The wake (a profile's "wake"): a glowing card flares as the beams reach it and fades behind the car over
		// some 100 m, a ribbon in the side and rear windows, its hue drifting to violet as it fades. Elsewhere it
		// keeps `hill_stage.z` of its glow.
		float ahead_m = -room_p.z;
		float f = ahead_m >= 0.0 ? smoothstep(75.0, 12.0, ahead_m) : exp(ahead_m / 100.0);
		own_glow *= mix(hill_stage.z, 1.3, f);
		glow_tint = mix(vec3(1.0), vec3(0.74, 0.5, 1.3), clamp(-ahead_m / 160.0, 0.0, 1.0) * f);
	} else if (hill_stage.y > 0.5) {
		float lead = (hill_journey.w - hill_journey.x) * hill_journey.y;
		float ahead_m = -room_p.z;
		float lit_w = hill_stage.y < 1.5 ? smoothstep(lead + 30.0, lead - 30.0, ahead_m)
				: smoothstep(lead - 30.0, lead + 30.0, ahead_m);
		own_glow *= mix(hill_stage.z, 1.0, lit_w * hill_journey_b.w);
	}
	// A glowing sea's light on what stands in it: cold, from below, strongest at the waterline.
	if (v_sea > 0.01) {
		lit += base * vec3(0.30, 0.78, 1.0) * (v_sea * shine * mix(0.78, 0.22, smoothstep(0.0, 0.8, 1.0 - UV.y)));
	}
	// Its own light: the picture's bright and coloured parts, after dark.
	float bright = max(t.r, max(t.g, t.b));
	lit += t.rgb * glow_tint * (own_glow * shine * smoothstep(0.3, 0.75, bright) * 1.15);

	ALBEDO = hill_haze_ext(lit, dist, world_p, local_y);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
