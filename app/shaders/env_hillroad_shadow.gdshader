// Ground-contact ambient occlusion shadow blob (scripts/env/systems/hillroad.gd, hillroad_traffic.gd):
// soft dark ellipse in UV (0..1), smoothly faded with distance and softened at night.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, specular_disabled, fog_disabled;

uniform float opacity = 0.52;

#include "res://shaders/env_hillroad_light.gdshaderinc"

varying float dist;

void vertex() {
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float fade = smoothstep(220.0, 50.0, dist);
	if (fade <= 0.001) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	float r2 = dot(p, p);
	if (r2 >= 1.0) {
		discard;
	}
	float edge = 1.0 - smoothstep(0.16, 1.0, r2);
	float soft = edge * edge;
	float day_w = mix(0.3, 1.0, clamp(hill_viewer_world.w, 0.0, 1.0));
	ALBEDO = vec3(0.015, 0.02, 0.028) * COLOR.rgb;
	ALPHA = clamp(soft * opacity * fade * day_w * COLOR.a, 0.0, 1.0);
}
