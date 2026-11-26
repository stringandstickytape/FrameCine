// The motorway system's instances (scripts/env/systems/motorway.gd): each is written once where it stood when the
// system last placed them, in the room's frame with the road straight, and the shader does the rest every frame:
//   - it comes towards the viewer by `scroll` metres (how far the car has gone since), times its own speed (1 for
//     what stands by the road; a vehicle has its own);
//   - it takes the road's bend and rise at its z (env_motorway_common.gdshaderinc) and turns with the road;
//   - further off than MW_NEAR it is drawn nearer along the eye's own ray (mw_fit, in the common include), which
//     is the same picture for that eye: a landmark is seen from miles away.
// Shaders that include this use render_mode skip_vertex_transform and finish with
//   VERTEX = mw_fit((VIEW_MATRIX * (room_xf * vec4(p, 1.0))).xyz);

#include "res://shaders/env_motorway_common.gdshaderinc"

uniform mat4 room_xf = mat4(1.0);
uniform mat4 room_inv = mat4(1.0);
uniform float scroll = 0.0;

// o: the instance's origin as written; rel: the vertex from that origin (instance basis applied), room frame.
// Returns the vertex in the room's frame, where it truly is. origin: the instance's origin on the road as it bends;
// yaw: the road's there.
vec3 mw_place(vec3 o, vec3 rel, float speed, out vec3 origin, out float yaw) {
	float z = o.z + scroll * speed;
	vec3 fr = mw_frame(z);
	yaw = fr.z;
	float c = cos(yaw);
	float s = sin(yaw);
	rel = vec3(c * rel.x + s * rel.z, rel.y, c * rel.z - s * rel.x);
	origin = vec3(o.x + fr.x, o.y + fr.y, z);
	return origin + rel;
}
