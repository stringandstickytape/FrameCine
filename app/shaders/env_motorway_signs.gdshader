shader_type spatial;
render_mode unshaded, cull_back, skip_vertex_transform;

// The motorway's signs (scripts/env/systems/motorway.gd): one quad an instance, its face from m1_signs_atlas.png.
// INSTANCE_CUSTOM = (u0, v0, du, dv); COLOR.r = 1 for a lit amber matrix signal, 0 for reflective sheeting.

#include "res://shaders/env_motorway_place.gdshaderinc"

uniform sampler2D sign_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float day_level = 0.5;
uniform float headlight_level = 0.0;
uniform float fog_density = 0.0;
uniform float lightning = 0.0;
uniform vec3 sky_top = vec3(0.08, 0.14, 0.28);
uniform vec3 sky_low = vec3(0.24, 0.28, 0.34);
uniform vec3 sun_col = vec3(1.0, 0.92, 0.78);
uniform vec3 fog_col = vec3(0.20, 0.24, 0.30);

varying vec2 v_uv;
varying float v_dist;
varying float v_self_lit;
varying vec3 v_pos;

void vertex() {
	v_uv = INSTANCE_CUSTOM.xy + UV * INSTANCE_CUSTOM.zw;
	v_self_lit = COLOR.r;
	mat4 inst = room_inv * MODEL_MATRIX;
	vec3 origin;
	float yaw;
	v_pos = mw_place(inst[3].xyz, mat3(inst) * VERTEX, 1.0, origin, yaw);
	v_dist = length(v_pos.xz);
	VERTEX = mw_fit((VIEW_MATRIX * (room_xf * vec4(v_pos, 1.0))).xyz);
}

void fragment() {
	vec4 tex = texture(sign_atlas, v_uv);
	if (tex.a < 0.35 || mw_dither(FRAGCOORD.xy) < smoothstep(150.0, 180.0, v_dist)) {
		discard;
	}
	vec3 col;
	if (v_self_lit > 0.5) {
		// A lit amber matrix signal: it carries through fog and night.
		float lum = dot(tex.rgb, vec3(0.35, 0.55, 0.10));
		float glow = smoothstep(0.18, 0.45, lum);
		vec3 housing = tex.rgb * (0.24 + 0.55 * day_level);
		col = mix(housing, vec3(1.0, 0.68, 0.08) * (2.6 + (1.0 - day_level) * 1.2), glow);
	} else {
		// Reflective sheeting: plain by day, bright in the car's own headlights after dark.
		vec3 amb = mix(sky_low, sky_top, 0.35) * (0.26 + 0.74 * day_level) + vec3(0.22, 0.26, 0.38) * lightning * 0.7;
		vec3 sun_lit = sun_col * (0.45 + 0.65 * day_level);
		float ahead = step(v_pos.z, -2.5);
		float retro = ahead * exp(-v_dist * 0.015) * exp(-abs(v_pos.x) * 0.045) * headlight_level;
		// The white legend returns more light than the blue ground.
		float is_white = smoothstep(0.45, 0.85, min(tex.r, min(tex.g, tex.b)));
		float retro_boost = retro * (1.25 + 0.95 * is_white);
		float sign_lamp = (1.0 - day_level) * 0.34;
		col = tex.rgb * (amb + sun_lit + vec3(sign_lamp) + vec3(0.95, 0.97, 1.0) * retro_boost);
	}
	float fog_k = v_self_lit > 0.5 ? mw_haze(v_dist, fog_density, 0.0012, 0.0055)
			: mw_haze(v_dist, fog_density, 0.0038, 0.0155);
	ALBEDO = mix(col, fog_col, clamp(fog_k, 0.0, 1.0));
}
