// Overhead railway electrification (OHLE) catenary and contact wires (scripts/env/systems/hillroad_rail.gd):
// screen-space minimum-angle ribbon expansion with coverage-attenuated contrast so thin wires never break up or
// shimmer without MSAA.
// Vertex contract:
//   VERTEX  wire centreline (local space)
//   NORMAL  unit wire tangent along the wire (local space)
//   UV.x    -1.0 or +1.0 (ribbon edge side)
//   UV.y    nominal half-width in metres (e.g. 0.015)
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform float min_angle = 0.00085;
uniform vec3 wire_colour = vec3(0.06, 0.065, 0.075);

#include "res://shaders/env_hillroad_light.gdshaderinc"

varying float dist;
varying float v_coverage;
varying float local_y;
varying vec3 world_p;
varying vec3 room_p;

void vertex() {
	local_y = VERTEX.y;
	vec3 centre_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tang_w = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// Expand about the cyclopean viewer ray so both stereo eyes see identical wire width and zero rivalry.
	vec3 to_eye = hill_viewer_world.xyz - centre_w;
	float dist_w = length(to_eye);
	vec3 view_dir = dist_w > 0.001 ? to_eye / dist_w : vec3(0.0, 0.0, 1.0);
	vec3 side = cross(tang_w, view_dir);
	float slen = length(side);
	side = slen > 0.0001 ? side / slen : vec3(0.0, 1.0, 0.0);

	float nom_w = max(UV.y, 0.001);
	float half_w = max(nom_w, dist_w * min_angle);
	v_coverage = clamp(UV.y / max(half_w, 1e-5), 0.15, 1.0);

	world_p = centre_w + side * (UV.x * half_w);
	room_p = hill_to_room(world_p);
	vec4 view = VIEW_MATRIX * vec4(world_p, 1.0);
	dist = length(view.xyz);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	vec3 base = wire_colour * COLOR.rgb;
	vec3 lit = hill_lit(base, vec3(0.0, 0.85, 0.0), max(sun_dir.y, 0.0) * 0.5 + 0.15, room_p);
	lit += sun_colour * (0.08 * max(sun_dir.y, 0.0));
	vec3 wire_hazed = hill_haze_ext(lit, dist, world_p, local_y);
	// Attenuate sub-pixel expanded wire contrast into the background haze so distant catenaries stay smooth.
	vec3 air_bg = hill_haze_ext(haze_colour, max(dist, haze_far), world_p, local_y);
	ALBEDO = mix(air_bg, wire_hazed, v_coverage);
}
