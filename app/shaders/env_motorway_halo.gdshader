shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform;

// The glow round the motorway's lamps (scripts/env/systems/motorway.gd): street lamps, matrix signals, headlights and
// tail lights at night and in mist. One quad an instance, turned to the eye. Small, so few blended layers.
// COLOR.rgb: the lamp's colour; INSTANCE_CUSTOM.x: its speed (1: it stands by the road; a vehicle's lamp has its own).

#include "res://shaders/env_motorway_place.gdshaderinc"

uniform float halo_strength = 0.6;
uniform float fog_density = 0.0;

varying vec3 v_col;
varying float v_fade;

void vertex() {
	v_col = COLOR.rgb;
	mat4 inst = room_inv * MODEL_MATRIX;
	vec3 origin;
	float yaw;
	mw_place(inst[3].xyz, vec3(0.0), INSTANCE_CUSTOM.x, origin, yaw);
	float dist = length(origin.xz);
	v_fade = (1.0 - smoothstep(115.0, 178.0, dist)) * smoothstep(3.0, 12.0, dist);
	// Turned to the eye: the instance's own size, on the view's axes.
	float sx = length(inst[0].xyz);
	float sy = length(inst[1].xyz);
	vec3 centre = (VIEW_MATRIX * (room_xf * vec4(origin, 1.0))).xyz;
	VERTEX = centre + vec3(VERTEX.x * sx, VERTEX.y * sy, 0.0);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r2 = dot(d, d);
	if (r2 >= 1.0) {
		discard;
	}
	float falloff = exp(-r2 * 4.5) * (1.0 - r2);
	float boost = halo_strength * (1.0 + fog_density * 1.15) * v_fade;
	ALBEDO = v_col * falloff * boost;
	ALPHA = clamp(falloff * boost, 0.0, 1.0);
}
