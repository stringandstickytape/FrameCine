// A soft shadow seen through the small frosted pane, behind the brass grille.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float centre = -2.0;

void fragment() {
	vec2 p = UV - vec2(centre, 0.16 + 0.023 * sin(centre * 10.0));
	float head = length(p * vec2(6.0, 4.9));
	float shoulders = length((p - vec2(0.0, 0.8)) * vec2(3.0, 1.62));
	float silhouette = 1.0 - smoothstep(0.73, 1.28, min(head, shoulders));
	ALBEDO = vec3(0.009, 0.006, 0.004);
	ALPHA = 0.5 * silhouette;
}
