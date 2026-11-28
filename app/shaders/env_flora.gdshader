// The flora meshes' shader (scripts/env/flora/flora_library.gd; docs/environments/flora.md): leaf, twig and flower
// cards cut out by alpha scissor, bark opaque (the library makes that form of this shader by defining FLORA_OPAQUE).
// Lit by the scene's real lights and ambient through Godot's own lighting: no sun of its own. Two-sided leaves with
// the back face's normal turned to the viewer, a small upward bias so a canopy's underside is not black, and a cheap
// translucency term (BACKLIGHT). Wind, season and wet are global uniforms set once a frame (flora_library.gd
// set_wind(), set_season(), set_wet()); what differs between plants of one MultiMesh is in INSTANCE_CUSTOM:
//   r  a random seed 0..1 (wind phase, leaf-drop salt)
//   g  brightness offset (0 none; -0.3..0.3 is natural variety), the albedo times 1 + g
//   b  season offset in years (0 none; +-0.03 is a week or so), this plant's leaves come and go that much later
//   a  fade 0..1 (0 drawn, 1 gone), dithered: for LOD cross-fades
// A MeshInstance3D (no custom data) reads zeros: drawn, neutral.
// Vertex CUSTOM0 (RGBA8, from the exporter): wind weight, canopy occlusion, card random, dead-leaf flag.
shader_type spatial;
render_mode cull_disabled, unshaded;
//#define FLORA_OPAQUE

global uniform vec4 flora_wind;
global uniform float flora_season;
global uniform float flora_wet;
#include "res://shaders/env_air.gdshaderinc"
#include "res://shaders/env_outdoor.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_texture = true;
uniform vec4 colour : source_color = vec4(1.0);
uniform vec2 texture_size = vec2(512.0, 512.0);
// 0 bark or twigs, 1 leaf, 2 flower.
uniform int role = 1;
// Sway at full wind for a vertex of weight 1, metres; flutter of a card, metres.
uniform float wind_sway = 0.0;
uniform float wind_flutter = 0.0;
uniform bool seasonal = false;
// Year phases (0 = 1 January): bud burst, full leaf, autumn start, leaf fall start; then bare.
uniform vec4 season_times = vec4(0.31, 0.38, 0.76, 0.81);
uniform float season_bare = 0.92;
uniform float season_jitter = 0.0;
uniform vec3 spring_tint : source_color = vec3(0.59, 0.68, 0.31);
uniform vec3 autumn_c0 : source_color = vec3(0.61, 0.55, 0.23);
uniform vec3 autumn_c1 : source_color = vec3(0.75, 0.54, 0.24);
uniform vec3 autumn_c2 : source_color = vec3(0.56, 0.36, 0.2);
uniform float autumn_t1 = 0.6;
uniform vec3 dead_tint : source_color = vec3(0.55, 0.47, 0.33);
uniform float dead_amount = 0.35;
uniform float translucency = 0.3;
uniform float ao_strength = 0.6;
uniform float normal_up_bias = 0.15;

varying float v_occlusion;
varying float v_card;
varying float v_dead;
varying flat float v_seed;
varying flat float v_bright;
varying flat float v_season;
varying flat float v_fade;

void vertex() {
	vec4 ic = INSTANCE_CUSTOM;
	v_seed = ic.r;
	v_bright = ic.g;
	v_season = ic.b;
	v_fade = ic.a;
	v_occlusion = CUSTOM0.g;
	v_card = CUSTOM0.b;
	v_dead = CUSTOM0.a;
	float weight = CUSTOM0.r;
	float strength = flora_wind.z;
	if (strength > 0.0 && (wind_sway > 0.0 || wind_flutter > 0.0) && weight > 0.001) {
		vec3 origin = MODEL_MATRIX[3].xyz;
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float t = flora_wind.w;
		float phase = ic.r * 6.2832 + dot(origin.xz, vec2(0.071, 0.113));
		// A slow lean with the wind, two sways and a gust; the weight squared keeps trunks still.
		float gust = 0.5 + 0.5 * sin(t * 0.31 + phase * 0.7 + dot(origin.xz, vec2(0.013, 0.009)));
		float sway = (0.45 + sin(t * 0.83 + phase) * 0.45 + sin(t * 1.71 + phase * 1.37) * 0.2) * (0.6 + 0.4 * gust);
		vec3 dir = vec3(flora_wind.x, 0.0, flora_wind.y);
		vec3 offset = dir * (sway * wind_sway * weight * weight * strength);
		float flutter = sin(t * 5.3 + v_card * 6.2832 + world.x * 0.7 + world.z * 0.4) * wind_flutter * weight * strength;
		vec3 n_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
		offset += n_world * flutter;
		VERTEX += transpose(MODEL_NORMAL_MATRIX) * offset;
	}
}

// Year phase -> leaf presence 0..1, spring freshness 0..1, autumn turn 0..1.
vec3 season_state(float p) {
	float bud = season_times.x;
	float full = season_times.y;
	float autumn = season_times.z;
	float fall = season_times.w;
	float presence = smoothstep(bud, full, p) * (1.0 - smoothstep(fall, season_bare, p));
	float spring = smoothstep(bud - 0.01, bud + 0.02, p) * (1.0 - smoothstep(full, full + 0.08, p));
	float turn = smoothstep(autumn, season_bare, p);
	return vec3(presence, spring, turn);
}

vec3 autumn_ramp(float t) {
	return t < autumn_t1 ? mix(autumn_c0, autumn_c1, t / max(autumn_t1, 0.001))
			: mix(autumn_c1, autumn_c2, (t - autumn_t1) / max(1.0 - autumn_t1, 0.001));
}

float screen_dither(vec2 frag) {
	return fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	vec4 tex = use_texture ? texture(albedo_tex, UV) : vec4(1.0);
	vec3 albedo = tex.rgb * colour.rgb;
#ifndef FLORA_OPAQUE
	// Opaque bark never discards (a discard anywhere in a shader costs the tiler its early depth test): it shows
	// until its LOD is swapped.
	if (v_fade > 0.0 && screen_dither(FRAGCOORD.xy) < v_fade) {
		discard;
	}
	if (role == 1) {
		float lum = dot(albedo, vec3(0.299, 0.587, 0.114));
		// Green texels only: stems, berries and blossom keep their colour.
		float green = clamp((albedo.g - max(albedo.r, albedo.b)) * 6.0 + 0.2, 0.0, 1.0);
		albedo = mix(albedo, dead_tint * (lum / max(dot(dead_tint, vec3(0.299, 0.587, 0.114)), 0.01)),
				v_dead * dead_amount * green);
		if (seasonal) {
			float p = fract(flora_season + v_season + (v_seed - 0.5) * season_jitter);
			vec3 s = season_state(p);
			if (v_card > s.x + 0.002) {
				discard;
			}
			vec3 spring = spring_tint * (lum / max(dot(spring_tint, vec3(0.299, 0.587, 0.114)), 0.01));
			albedo = mix(albedo, spring, s.y * 0.5 * green);
			vec3 a = autumn_ramp(fract(v_card * 7.31) * 0.35 + s.z * 0.65);
			albedo = mix(albedo, a * (lum / max(dot(a, vec3(0.299, 0.587, 0.114)), 0.01)) * 1.15, s.z * green);
		}
	}
#endif
	albedo *= 1.0 + v_bright;
	// Wet: darker and glossier.
	albedo *= mix(1.0, 0.72, flora_wet);
	float rough = mix(0.9, 0.45, flora_wet);
	// Little specular: at a card's grazing angles a stronger one mirrors the sky and turns leaves cyan.
	float spec = mix(0.12, 0.45, flora_wet);
	vec3 n = normalize(NORMAL);
	vec3 back = vec3(0.0);
	if (!FRONT_FACING) {
		n = -n;
	}
#ifndef FLORA_OPAQUE
	if (role != 0) {
		vec3 up_view = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		n = normalize(mix(n, up_view, normal_up_bias));
		back = albedo * translucency;
	}
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	// Cut out only, no ALPHA_ANTIALIASING_EDGE: that built-in puts a material in the renderer's blended pass
	// (no depth written, pools drawn in no order of distance), so a near tree's quad hid or was hidden by the
	// trees behind it on the headset, and every plant paid for blending (2026-11-28).
#endif
	// Lit here, not by engine lights (env_outdoor.gdshaderinc), and the air mixed in by hand.
	vec3 lit = env_outdoor_lit(albedo, n, normalize(VIEW), VIEW_MATRIX, back, rough, spec, 0.0);
	vec4 air = env_air(VERTEX);
	ALBEDO = mix(lit, air.rgb, air.a);
}
