// A low strip light's glow on the floor (the touring coach's toe strips: scripts/env/systems/kit/m1_grand_tour.gd),
// added over what is under it. Drawn flat just above the floor, after it; no depth write, never baked, so the
// furniture over it hides it, and it keeps its own level (the rig sets colour and energy: warm before the film, a
// low blue in it) while the house lights go down.
//   UV2.y 0: a pool along a strip. UV.x metres along it, UV2.x its length (each end fades over END metres); UV.y 0 at
//            the strip, 1 at the pool's far edge.
//   UV2.y 1: a round pool (an ellipse filling the quad: under a table).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform vec3 colour : source_color = vec3(1.0, 0.7, 0.42);
uniform float energy = 0.1;

const float END = 0.18;

void fragment() {
	float k;
	if (UV2.y > 0.5) {
		float r = length(UV * 2.0 - 1.0);
		k = pow(max(1.0 - r, 0.0), 1.6);
	} else {
		float along = smoothstep(0.0, END, UV.x) * smoothstep(0.0, END, UV2.x - UV.x);
		float away = 1.0 - clamp(UV.y, 0.0, 1.0);
		k = along * away * away * (0.35 + 0.65 * away);
	}
	ALBEDO = colour * energy * k;
}
