// The hill road's dry-stone walls and masonry (scripts/env/systems/hillroad.gd, hillroad_rail.gd): coursed grey stones
// drawn in the shader, lit by the sun and sky in the land's own frame, into haze with distance. UV.x metres along the
// wall, UV.y 0 at its foot to 1 at its top (the cap's two rows have UV.y 1; railway stone uses height = 12 m).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform float height = 1.25;
// The stones' colours, darkest and lightest (a route's own stone), and how much of the wall ivy covers.
uniform vec3 stone_dark = vec3(0.17, 0.18, 0.19);
uniform vec3 stone_light = vec3(0.40, 0.40, 0.38);
uniform float ivy = 0.0;
#include "res://shaders/env_hillroad_light.gdshaderinc"

varying vec3 n_land;
varying float dist;
varying vec3 room_p;
varying vec3 world_p;
varying float local_y;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	n_land = NORMAL;
	local_y = VERTEX.y;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	room_p = hill_to_room(world_p);
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 n = normalize(n_land);
	// Courses 0.16 m high, stones 0.25 to 0.5 m long, each course set off from the one below.
	float h_m = UV.y * height;
	float row = floor(h_m / 0.16);
	// Each course has its own length of stone, and its joints wander.
	float along = UV.x / mix(0.24, 0.52, hash(vec2(row, 9.0))) + hash(vec2(row, 3.0)) * 7.0;
	along += 0.22 * sin(along * 2.7 + row * 1.9);
	vec2 stone = vec2(floor(along), row);
	vec2 f = vec2(fract(along), fract(h_m / 0.16));
	float tone = hash(stone);
	vec3 base = mix(stone_dark, stone_light, tone * tone);
	base = mix(base, vec3(0.24, 0.30, 0.18), step(0.8, hash(stone + 17.0)) * 0.7);
	// The joints, lost with distance and filtered by screen derivative (energy-preserved so walls don't darken).
	float jw = max(0.08, length(fwidth(vec2(UV.x * 2.5, h_m / 0.16))));
	float joint = (1.0 - smoothstep(0.0, jw, min(min(f.x, 1.0 - f.x) * 2.4, min(f.y, 1.0 - f.y)))) * (0.08 / jw);
	float near = 1.0 - smoothstep(25.0, 90.0, dist);
	base *= 1.0 - 0.6 * joint * near;
	base = mix(mix(stone_dark, stone_light, 0.42), base, 0.35 + 0.65 * near);
	// Ivy: in patches along the wall, hanging from the top, leaves drawn near.
	if (ivy > 0.0) {
		float patch = sin(UV.x * 0.21) * 0.5 + sin(UV.x * 0.057 + 1.7) * 0.5 + (hash(vec2(floor(UV.x / 1.3), 4.0)) - 0.5) * 0.5;
		float hang = UV.y + 0.35 * sin(UV.x * 3.1) + 0.25 * sin(UV.x * 7.3 + 1.0);
		float cover = smoothstep(1.0 - ivy * 1.6, 1.25 - ivy * 1.6, patch * 0.5 + 0.5 + (hang - 0.8) * 0.5);
		// Leaves 6 cm across in offset rows, each its own green, round-edged; one plain green from far off.
		vec2 lp = vec2(UV.x / 0.06, h_m / 0.05);
		lp.x += 0.5 * mod(floor(lp.y), 2.0);
		float lt = hash(floor(lp));
		vec2 lf = fract(lp) - 0.5;
		float edge = smoothstep(0.5, 0.25, length(lf * vec2(1.0, 1.25)));
		vec3 green = mix(vec3(0.07, 0.15, 0.06), vec3(0.13, 0.25, 0.09), lt) * mix(0.72, 1.0, edge);
		green = mix(vec3(0.10, 0.20, 0.075), green, near);
		// Less of it lies on the cap than hangs down the faces.
		base = mix(base, green, cover * (n.y > 0.5 ? 0.45 * step(0.4, lt) : 1.0));
	}
	// Subtle ground-contact AO darkening the bottom ~0.35 m of wall faces (skip cap and negative-UV viaduct piers).
	float base_ao = mix(0.68, 1.0, smoothstep(0.0, 0.35, h_m));
	base *= mix(1.0, base_ao, step(-0.001, UV.y) * (1.0 - step(0.5, n.y)));
	// Snow on the cap and blown against the top courses.
	float capped = snow * max(step(0.5, n.y), smoothstep(0.86, 0.97, UV.y + 0.04 * sin(UV.x * 5.0)) * 0.9);
	base = mix(base, SNOW_WHITE, capped);
	base *= 1.0 - 0.3 * wet * (1.0 - capped);
	ALBEDO = hill_haze_ext(hill_lit(base, n, max(dot(n, sun_dir), 0.0), room_p), dist, world_p, local_y);
}
