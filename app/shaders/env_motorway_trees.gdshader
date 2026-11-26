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

varying vec2 v_uv;
varying float v_dist;
varying float v_tint;
varying float v_hfrac;

void vertex() {
	v_uv = (INSTANCE_CUSTOM.xy + UV) * 0.25;
	v_tint = INSTANCE_CUSTOM.z;
	v_hfrac = 1.0 - UV.y;
	mat4 inst = room_inv * MODEL_MATRIX;
	vec3 origin;
	float yaw;
	vec3 p = mw_place(inst[3].xyz, mat3(inst) * VERTEX, 1.0, origin, yaw);
	v_dist = length(p.xz);
	VERTEX = mw_fit((VIEW_MATRIX * (room_xf * vec4(p, 1.0))).xyz);
}

void fragment() {
	vec4 tex = texture(tree_atlas, v_uv);
	// The cut-out, and the same screen-door fade out of the distance as the other things by the road.
	if (tex.a < 0.42 || mw_dither(FRAGCOORD.xy) < smoothstep(150.0, 180.0, v_dist)) {
		discard;
	}
	float crown = 0.68 + 0.38 * v_hfrac;
	vec3 amb = mix(sky_low, sky_top, 0.4) * (0.24 + 0.76 * day_level) + vec3(0.22, 0.26, 0.38) * lightning * 0.85;
	vec3 direct = sun_col * (0.28 + 0.62 * day_level) * (0.55 + 0.45 * v_hfrac);
	vec3 col = tex.rgb * v_tint * crown * (amb + direct);
	ALBEDO = mix(col, fog_col, clamp(mw_haze(v_dist, fog_density, 0.0046, 0.0185), 0.0, 1.0));
}
