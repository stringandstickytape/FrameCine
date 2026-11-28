shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, fog_disabled;
#include "res://shaders/env_air.gdshaderinc"

// The glow round the traffic's lit lamps (scripts/env/vehicles/vehicle_library.gd; docs/environments/vehicles.md):
// one small quad a lamp in each model's `<id>_halo` mesh, all four corners at the lamp's middle, spread here and
// turned to the eye. Additive and small, so it costs few blended pixels; dark lamps draw nothing.
//   UV       the corner (-1..1)
//   UV2      (the lamp's code, as env_vehicle.gdshader: 4 head .. 11 running lamp; its glow radius, m)
//   COLOR    the lamp's facing in model space, as 0..1
// INSTANCE_CUSTOM (or `vehicle_custom`) as env_vehicle.gdshader: the lamp bits in y, the phase in w.

// The glow's strength: the room raises it at night and in mist, to 0 by bright day.
uniform float glow : hint_range(0.0, 4.0) = 1.0;
uniform float indicator_hz = 1.45;
// A lamp never shrinks below this on the eye (radians), so a far one still shows as a point of light.
uniform float min_angle = 0.0022;
// A lone MeshInstance3D sets this (x at least 1); a MultiMesh leaves it 0 and its instances use INSTANCE_CUSTOM.
instance uniform vec4 vehicle_custom = vec4(0.0);

varying vec3 v_col;

bool bit(uint bits, uint b) {
	return (bits & b) != 0u;
}

void vertex() {
	vec4 d = vehicle_custom.x > 0.5 ? vehicle_custom : INSTANCE_CUSTOM;
	uint bits = uint(max(d.y, 0.0) + 0.5) & 63u;
	bool lights = bit(bits, 2u);
	float code = floor(UV2.x + 0.5);
	float blink = step(0.5, fract(TIME * indicator_hz + d.w));
	float on = 0.0;
	vec3 lc = vec3(1.0);
	vec3 facing = COLOR.rgb * 2.0 - 1.0;
	if (code < 4.5) {
		on = lights ? (bit(bits, 4u) ? 1.8 : 1.0) : 0.0;
		lc = vec3(1.0, 0.94, 0.82);
	} else if (code < 5.5) {
		on = lights ? 0.55 : 0.0;
		lc = vec3(1.0, 0.06, 0.02);
	} else if (code < 6.5) {
		on = bit(bits, 8u) ? 1.0 : 0.0;
		lc = vec3(1.0, 0.04, 0.02);
	} else if (code < 7.5) {
		on = bit(bits, 16u) ? blink : 0.0;
		lc = vec3(1.0, 0.45, 0.03);
	} else if (code < 8.5) {
		on = bit(bits, 32u) ? blink : 0.0;
		lc = vec3(1.0, 0.45, 0.03);
	} else if (code < 9.5) {
		on = lights ? 0.45 : 0.0;
		// A marker's colour by where it looks: white ahead, red behind, amber to the side.
		lc = facing.z < -0.7 ? vec3(1.0, 0.95, 0.85) : (facing.z > 0.7 ? vec3(1.0, 0.06, 0.02)
				: vec3(1.0, 0.5, 0.05));
	} else {
		on = bit(bits, 1u) ? (lights ? 0.25 : 0.6) : 0.0;
		lc = vec3(0.92, 0.96, 1.0);
	}
	vec4 cw = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - cw.xyz);
	vec3 fw = normalize(mat3(MODEL_MATRIX) * facing);
	// Strongest straight on; a little from the side; nothing from behind the lamp.
	float face = dot(fw, to_eye);
	on *= smoothstep(-0.15, 0.25, face) * (0.25 + 0.75 * face * face * step(0.0, face));
	vec3 c = (VIEW_MATRIX * cw).xyz;
	float far = length(c);
	float size = max(UV2.y, far * min_angle);
	// Brought towards the eye by its own size, so the body round the lamp does not cut it.
	c *= max(far - size * 0.8, far * 0.5) / max(far, 0.001);
	float k = length(c) / max(far, 0.001);
	float vis = step(0.001, on * glow);
	VERTEX = c + vec3(UV.x, UV.y, 0.0) * size * k * vis;
	v_col = lc * on * glow;
}

void fragment() {
	vec2 d = UV;
	float r2 = dot(d, d);
	if (r2 >= 1.0) {
		discard;
	}
	float falloff = exp(-r2 * 5.0) * (1.0 - r2);
	ALBEDO = v_col * falloff;
	float air = env_air_through(VERTEX);
	ALBEDO *= air;
	ALPHA = clamp(falloff * max(v_col.r, max(v_col.g, v_col.b)) * air, 0.0, 1.0);
}
