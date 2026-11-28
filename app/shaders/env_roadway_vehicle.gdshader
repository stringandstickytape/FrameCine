// The roadway's traffic (docs/environments/roadway.md): every vehicle of a class in one MultiMesh. The instance's
// COLOR is its paint; INSTANCE_CUSTOM.r its lamps (0 off .. 1 on: dipped beams and tail lamps), .g its brake lamps,
// .b which way it faces the viewer (unused here). UV2.x on the mesh: 0 body, 1 head lamp, 2 tail lamp, 3 glass,
// 4 tyre or underside, 5 rear reflector.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, specular_disabled, fog_disabled;

#include "res://shaders/env_roadway_light.gdshaderinc"

varying vec3 wpos;
varying vec3 wnrm;
varying vec4 paint;
varying vec4 lamps;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	paint = COLOR;
	lamps = INSTANCE_CUSTOM;
}

void fragment() {
	float kind = floor(UV2.x + 0.5);
	vec3 n = normalize(wnrm);
	vec3 view = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 part = kind == 1.0 ? vec3(0.85, 0.86, 0.88) : (kind == 2.0 ? vec3(0.45, 0.04, 0.03)
			: (kind == 3.0 ? vec3(0.06, 0.07, 0.08) : (kind == 5.0 ? vec3(0.8, 0.05, 0.03) : vec3(0.05, 0.05, 0.05))));
	vec3 albedo = rw_lin(kind == 0.0 ? paint.rgb : part);
	vec3 col = albedo * rw_irradiance(n, wpos, vec3(0.0));
	if (kind == 0.0) {
		float ndv = clamp(dot(n, view), 0.0, 1.0);
		col += mix(rw_sky_low, rw_sky_up, clamp(reflect(-view, n).y, 0.0, 1.0)) * (0.04 + 0.4 * pow(1.0 - ndv, 4.0));
	} else if (kind == 1.0) {
		col = mix(col, vec3(1.0, 0.97, 0.9) * 3.0, lamps.r);
	} else if (kind == 2.0) {
		col = mix(col, vec3(1.0, 0.06, 0.03) * (0.9 + 2.6 * lamps.g), max(lamps.r * 0.6, lamps.g));
	} else if (kind == 3.0) {
		col = albedo * 0.3 * rw_irradiance(n, wpos, vec3(0.0))
				+ mix(rw_sky_low, rw_sky_up, clamp(reflect(-view, n).y, 0.0, 1.0)) * 0.25;
	} else if (kind == 5.0) {
		col += rw_retro(albedo, wpos, n, 60.0);
	}
	ALBEDO = rw_fog(col, wpos, CAMERA_POSITION_WORLD);
}
