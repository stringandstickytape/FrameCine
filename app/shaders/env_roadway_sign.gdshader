// The faces of the roadway's signs (docs/environments/roadway.md): the route's sign sheet as it is, each face a quad
// of it. Retroreflective sheeting: lit by the day, the lamps, and above all by the car's own beams at night. A lane
// signal's face (COLOR.a 1) shows its blank face, or its lit one (UV2) when the signals are on: amber, lit itself.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, specular_disabled, fog_disabled;

#include "res://shaders/env_roadway_light.gdshaderinc"

uniform sampler2D sign_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float signals_on = 0.0;

varying vec3 wpos;
varying vec3 wnrm;
varying vec4 custom0;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	custom0 = CUSTOM0;
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 col;
	if (COLOR.a > 0.5 && signals_on > 0.5) {
		vec3 face = texture(sign_atlas, UV2).rgb;
		col = face * 2.2;
	} else {
		vec3 face = texture(sign_atlas, UV).rgb;
		float beam_e;
		col = face * rw_irradiance_beam(n, wpos, custom0.rgb, beam_e) * 0.92;
		col += rw_retro_beam(face, beam_e, COLOR.a > 0.5 ? 2.0 : 25.0);
	}
	ALBEDO = rw_fog(col, wpos, CAMERA_POSITION_WORLD);
}
