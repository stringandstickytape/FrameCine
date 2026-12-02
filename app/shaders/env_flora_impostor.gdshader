// The flora impostors' shader (scripts/env/flora/flora_library.gd; docs/environments/flora.md): a plant far away as
// one quad showing the library's baked view of it from the nearest capture direction, lit by the scene's real lights
// and ambient through the baked view-space normals (no sun of its own), with the baked canopy occlusion as ambient
// occlusion and the meshes' translucency.
//
// The quad (a 1 x 1 QuadMesh) is turned to the eye about the plant's centre in the plant's own space, so an
// instance's yaw turns which side is seen, and it never rolls with the head. Two capture layouts:
//   mode 0  hemi-octahedral: frames x frames views over the upper hemisphere (trees, shrubs); the four nearest views
//           are mixed by a stable per-pixel dither, so turning past a tree does not pop
//   mode 1  four elevations (0, 30, 60, 90 degrees) seen from the plant's +Z (low plants and patches); the plant's
//           +Z side always faces the eye
// INSTANCE_CUSTOM as env_flora.gdshader: r seed, g brightness offset, b season offset (years), a fade (0 drawn).
shader_type spatial;
render_mode cull_disabled, unshaded;

global uniform vec4 flora_wind;
global uniform float flora_season;
global uniform float flora_wet;
#include "res://shaders/env_air.gdshaderinc"
#include "res://shaders/env_outdoor.gdshaderinc"

uniform sampler2D albedo_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_atlas : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform bool use_normal = true;
uniform int mode = 0;
uniform float frames = 5.0;
// The square each frame shows, metres, and its centre's height above the plant's origin.
uniform float capture_size = 10.0;
uniform float center_y = 5.0;
uniform float atlas_pixels = 1280.0;
uniform float wind_sway = 0.0;
uniform bool seasonal = false;
uniform vec4 season_times = vec4(0.31, 0.38, 0.76, 0.81);
uniform float season_bare = 0.92;
uniform float season_jitter = 0.0;
uniform vec3 spring_tint : source_color = vec3(0.59, 0.68, 0.31);
uniform vec3 autumn_c0 : source_color = vec3(0.61, 0.55, 0.23);
uniform vec3 autumn_c1 : source_color = vec3(0.75, 0.54, 0.24);
uniform vec3 autumn_c2 : source_color = vec3(0.56, 0.36, 0.2);
uniform float autumn_t1 = 0.6;
uniform float translucency = 0.3;
uniform float ao_strength = 0.6;

// Mode 0: the lower-left frame of the four (x, y) and the mix towards the next column and row (z, w).
// Mode 1: the elevation frame (x) and the mix towards the next (z).
varying flat vec4 v_frame;
varying vec3 v_right;
varying vec3 v_up;
varying vec3 v_back;
varying flat vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 center = vec3(0.0, center_y, 0.0);
	vec3 d = eye - center;
	float dl = length(d);
	d = dl > 0.0001 ? d / dl : vec3(0.0, 0.0, 1.0);
	vec3 right;
	vec3 up;
	if (mode == 0) {
		right = cross(vec3(0.0, 1.0, 0.0), d);
		right = length(right) > 0.0001 ? normalize(right) : vec3(1.0, 0.0, 0.0);
		up = cross(d, right);
		float denom = max(abs(d.x) + max(d.y, 0.0) + abs(d.z), 0.00001);
		vec2 uv = vec2(d.x, d.z) / denom * 0.5 + 0.5;
		vec2 g = clamp(uv * frames - 0.5, vec2(0.0), vec2(frames - 1.0));
		vec2 base = min(floor(g), vec2(frames - 2.0));
		v_frame = vec4(base, g - base);
	} else {
		vec3 flat_d = vec3(d.x, 0.0, d.z);
		flat_d = length(flat_d) > 0.0001 ? normalize(flat_d) : vec3(0.0, 0.0, 1.0);
		right = normalize(cross(vec3(0.0, 1.0, 0.0), flat_d));
		up = cross(d, right);
		float e = clamp(degrees(asin(clamp(d.y, -1.0, 1.0))) / 30.0, 0.0, 3.0);
		float k = min(floor(e), 2.0);
		v_frame = vec4(k, 0.0, e - k, 0.0);
	}
	vec2 q = VERTEX.xy;
	if (wind_sway > 0.0 && flora_wind.z > 0.0) {
		vec3 origin = MODEL_MATRIX[3].xyz;
		float phase = v_custom.r * 6.2832 + dot(origin.xz, vec2(0.071, 0.113));
		float sway = (0.45 + sin(flora_wind.w * 0.83 + phase) * 0.45) * wind_sway * flora_wind.z / capture_size;
		vec3 wind_local = transpose(MODEL_NORMAL_MATRIX) * vec3(flora_wind.x, 0.0, flora_wind.y);
		q.x += dot(normalize(wind_local + vec3(0.00001)), right) * sway * clamp(q.y + 0.5, 0.0, 1.0);
	}
	VERTEX = center + (right * q.x + up * q.y) * capture_size;
	v_right = normalize((MODELVIEW_MATRIX * vec4(right, 0.0)).xyz);
	v_up = normalize((MODELVIEW_MATRIX * vec4(up, 0.0)).xyz);
	v_back = normalize((MODELVIEW_MATRIX * vec4(d, 0.0)).xyz);
	NORMAL = d;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float screen_dither(vec2 frag) {
	return fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
}

vec3 autumn_ramp(float t) {
	return t < autumn_t1 ? mix(autumn_c0, autumn_c1, t / max(autumn_t1, 0.001))
			: mix(autumn_c1, autumn_c2, (t - autumn_t1) / max(1.0 - autumn_t1, 0.001));
}

void fragment() {
	if (v_custom.a > 0.0 && screen_dither(FRAGCOORD.xy) < v_custom.a) {
		discard;
	}
	float n = screen_dither(FRAGCOORD.xy + vec2(17.0, 5.0));
	vec2 cell;
	float grid;
	if (mode == 0) {
		grid = frames;
		// Mostly the nearest view; the next only across the middle of the step, so few pixels are dithered.
		vec2 f = smoothstep(vec2(0.3), vec2(0.7), v_frame.zw);
		// Pick one of the four nearest views with their bilinear weights.
		float w00 = (1.0 - f.x) * (1.0 - f.y);
		float w10 = f.x * (1.0 - f.y);
		float w01 = (1.0 - f.x) * f.y;
		vec2 step_ = n < w00 ? vec2(0.0) : (n < w00 + w10 ? vec2(1.0, 0.0) : (n < w00 + w10 + w01 ? vec2(0.0, 1.0)
				: vec2(1.0)));
		cell = v_frame.xy + step_;
	} else {
		grid = 2.0;
		float k = v_frame.x + (n < smoothstep(0.3, 0.7, v_frame.z) ? 1.0 : 0.0);
		cell = vec2(mod(k, 2.0), floor(k / 2.0));
	}
	vec2 auv = (cell + clamp(UV, vec2(0.002), vec2(0.998))) / grid;
	vec2 dx = dFdx(UV) / grid;
	vec2 dy = dFdy(UV) / grid;
	vec4 tex = textureGrad(albedo_atlas, auv, dx, dy);
	vec3 albedo = tex.rgb;
	float alpha = tex.a;
	if (seasonal) {
		float p = fract(flora_season + v_custom.b + (v_custom.r - 0.5) * season_jitter);
		float presence = smoothstep(season_times.x, season_times.y, p) * (1.0 - smoothstep(season_times.w, season_bare,
				p));
		float spring = smoothstep(season_times.x - 0.01, season_times.x + 0.02, p)
				* (1.0 - smoothstep(season_times.y, season_times.y + 0.08, p));
		float turn = smoothstep(season_times.z, season_bare, p);
		float lum = dot(albedo, vec3(0.299, 0.587, 0.114));
		float green = clamp((albedo.g - max(albedo.r, albedo.b)) * 6.0 + 0.2, 0.0, 1.0);
		// Leaves thin as the meshes' cards drop: a stable dither on the atlas texel, green texels only.
		float key = hash12(floor(auv * atlas_pixels * 0.5) + v_custom.r * 91.0);
		if (green > 0.5 && key > presence) {
			alpha = 0.0;
		}
		vec3 sp = spring_tint * (lum / max(dot(spring_tint, vec3(0.299, 0.587, 0.114)), 0.01));
		albedo = mix(albedo, sp, spring * 0.5 * green);
		vec3 a = autumn_ramp(key * 0.35 + turn * 0.65);
		albedo = mix(albedo, a * (lum / max(dot(a, vec3(0.299, 0.587, 0.114)), 0.01)) * 1.15, turn * green);
	}
	if (alpha < 0.5) {
		discard;
	}
	albedo *= (1.0 + v_custom.g) * mix(1.0, 0.72, flora_wet);
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	// Cut out only, no ALPHA_ANTIALIASING_EDGE: that built-in puts a material in the renderer's blended pass
	// (no depth written, pools drawn in no order of distance), so a near tree's quad hid or was hidden by the
	// trees behind it on the headset, and every plant paid for blending (2026-11-28).
	float rough = mix(0.9, 0.45, flora_wet);
	float spec = mix(0.12, 0.45, flora_wet);
	vec3 back = albedo * translucency;
	vec3 nrm = v_back;
	if (use_normal) {
		vec4 pn = textureGrad(normal_atlas, auv, dx, dy);
		vec3 nb = pn.xyz * 2.0 - 1.0;
		// The baked normal is the mean of a texel's leaves: short where they spread. A spread texel is lit less
		// than its mean normal says (the meshes' cards turn every way): darker by its length, so the impostor
		// keeps the meshes' brightness.
		float spread = mix(0.55, 1.0, clamp(length(nb), 0.0, 1.0));
		albedo *= spread;
		back = albedo * translucency;
		if (dot(nb, nb) > 0.01) {
			nrm = normalize(nb.x * v_right + nb.y * v_up + nb.z * v_back);
		}
	}
	// Lit here, not by engine lights (env_outdoor.gdshaderinc), and the air mixed in by hand.
	vec3 lit = env_outdoor_lit(albedo, normalize(nrm), normalize(VIEW), VIEW_MATRIX, back, rough, spec, 0.0);
	vec4 air = env_air(VERTEX);
	ALBEDO = mix(lit, air.rgb, air.a);
}
