// The hill road's dry-stone walls (scripts/env/systems/hillroad.gd): coursed grey stones drawn in the shader, lit by
// the sun and sky in the land's own frame, into haze with distance. UV.x metres along the wall, UV.y 0 at its foot to
// 1 at its top (the cap's two rows have UV.y 1).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform float height = 1.25;
#include "res://shaders/env_hillroad_light.gdshaderinc"

varying vec3 n_land;
varying float dist;
varying vec3 room_p;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	n_land = NORMAL;
	room_p = (room_inv * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	// Courses 0.16 m high, stones 0.25 to 0.5 m long, each course set off from the one below.
	float row = floor(UV.y * height / 0.16);
	// Each course has its own length of stone, and its joints wander.
	float along = UV.x / mix(0.24, 0.52, hash(vec2(row, 9.0))) + hash(vec2(row, 3.0)) * 7.0;
	along += 0.22 * sin(along * 2.7 + row * 1.9);
	vec2 stone = vec2(floor(along), row);
	vec2 f = vec2(fract(along), fract(UV.y * height / 0.16));
	float tone = hash(stone);
	vec3 base = mix(vec3(0.17, 0.18, 0.19), vec3(0.40, 0.40, 0.38), tone * tone);
	base = mix(base, vec3(0.24, 0.30, 0.18), step(0.8, hash(stone + 17.0)) * 0.7);
	// The joints, lost with distance so the wall does not shimmer.
	float joint = 1.0 - smoothstep(0.0, 0.08, min(min(f.x, 1.0 - f.x) * 2.4, min(f.y, 1.0 - f.y)));
	float near = 1.0 - smoothstep(25.0, 90.0, dist);
	base *= 1.0 - 0.6 * joint * near;
	base = mix(vec3(0.27, 0.28, 0.27), base, 0.35 + 0.65 * near);
	vec3 n = normalize(n_land);
	base *= 1.0 - 0.3 * wet;
	ALBEDO = hill_haze(hill_lit(base, n, max(dot(n, sun_dir), 0.0), room_p), dist);
}
