// Additive soft radial glow (scripts/env/systems/hillroad.gd, hillroad_traffic.gd): oncoming vehicle night
// headlight ground pools and glowing ambient motes. Soft radial falloff from UV (0..1), tinted by COLOR.rgb *
// intensity, with smooth distance fade and atmospheric extinction.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform float intensity = 1.0;
uniform float fade_near = 140.0;
uniform float fade_far = 360.0;

#include "res://shaders/env_hillroad_light.gdshaderinc"

varying float dist;

void vertex() {
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float fade = smoothstep(fade_far, fade_near, dist);
	if (fade <= 0.001) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	float r2 = dot(p, p);
	if (r2 >= 1.0) {
		discard;
	}
	float fall = 1.0 - r2;
	float radial = fall * fall * (0.45 + 0.55 * fall);
	float t = max(dist, 0.0) / max(haze_far, 1.0);
	float air = exp(-2.4 * t * sqrt(t));
	float a = clamp(radial * fade * air * COLOR.a, 0.0, 1.0);
	if (a <= 0.001) {
		discard;
	}
	ALBEDO = COLOR.rgb * intensity;
	ALPHA = a;
}
