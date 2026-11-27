shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;

// The motorway's trees and hedges (scripts/env/systems/motorway.gd): two crossed cards an instance, cut out of
// uk_trees_impostors.png (a 4 x 4 sheet). A cut-out, never blended: it costs no blended layer.
// INSTANCE_CUSTOM: (the sheet's column, its row, a shade, 0).

#include "res://shaders/env_motorway_place.gdshaderinc"

uniform sampler2D tree_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float fog_density = 0.0;
uniform float day_level = 0.5;
uniform float lightning = 0.0;
uniform vec3 sky_top = vec3(0.08, 0.14, 0.28);
uniform vec3 sky_low = vec3(0.24, 0.28, 0.34);
uniform vec3 sun_col = vec3(1.0, 0.92, 0.78);
uniform vec3 fog_col = vec3(0.20, 0.24, 0.30);
uniform float s_wrap = 0.0;
uniform float dir_sign = 1.0;

varying vec2 v_uv;
varying float v_dist;
varying float v_tint;
varying float v_hfrac;
// The street lamps' light on it (env_motorway_road.gdshader has the lamps: where they stand, their colours).
varying vec3 v_lamp;

void vertex() {
	v_uv = (INSTANCE_CUSTOM.xy + UV) * 0.25;
	v_tint = INSTANCE_CUSTOM.z;
	v_hfrac = 1.0 - UV.y;
	mat4 inst = room_inv * MODEL_MATRIX;
	vec3 origin;
	float yaw;
	vec3 p = mw_place(inst[3].xyz, mat3(inst) * VERTEX, 1.0, origin, yaw);
	v_dist = length(p.xz);
	// The nearest column along the road, and the nearer of its lamps across it: 11 m up, falling off with the
	// square of the distance. A hedge at the fence under a lamp takes a third of what the road does.
	vec4 cp = mw_curve(p.z);
	float x = p.x - cp.x;
	float verge_led = step(2.5, cp.w) * step(cp.w, 3.5);
	float pitch = cp.w > 3.5 ? 63.0 : mix(42.0, 36.0, verge_led);
	float s = mod(s_wrap - p.z * dir_sign, 1260.0);
	float along = abs(mod(s + pitch * 0.5, pitch) - pitch * 0.5);
	float across = mix(min(abs(x - 4.8), abs(x - 9.8)), min(abs(x + 10.0), abs(x - 22.8)), verge_led);
	float up = 11.0 - (p.y - cp.y);
	float d2 = along * along + across * across + up * up;
	vec3 lamp_rgb = mix(mix(vec3(1.0, 0.48, 0.08), vec3(1.0, 0.74, 0.34), step(1.5, cp.w)),
			vec3(0.86, 0.92, 1.0), verge_led);
	v_lamp = lamp_rgb * cp.z * (1.0 - smoothstep(0.18, 0.68, day_level)) * 150.0 / (d2 + 30.0);
	VERTEX = mw_fit((VIEW_MATRIX * (room_xf * vec4(p, 1.0))).xyz);
}

void fragment() {
	vec4 tex = texture(tree_atlas, v_uv);
	// The cut-out, and the same screen-door fade out of the distance as the other things by the road.
	if (tex.a < 0.42 || mw_dither(FRAGCOORD.xy) < smoothstep(150.0, 180.0, v_dist)) {
		discard;
	}
	float crown = 0.68 + 0.38 * v_hfrac;
	vec3 amb = mix(sky_low, sky_top, 0.4) * mw_light(day_level) + vec3(0.22, 0.26, 0.38) * lightning * 0.85;
	vec3 direct = sun_col * mw_light(day_level) * (0.55 + 0.45 * v_hfrac);
	vec3 col = tex.rgb * v_tint * crown * (amb + direct + v_lamp);
	ALBEDO = mix(col, fog_col, clamp(mw_haze(v_dist, fog_density, 0.0046, 0.0185), 0.0, 1.0));
}
