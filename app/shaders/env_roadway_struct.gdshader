// What stands on the roadway (docs/environments/roadway.md): barriers, lamp columns, gantries, sign backs, bridges,
// pylons, landmarks, studs, and the planting's stand-in shapes, one material for a chunk's all. COLOR: the albedo;
// UV2.x the kind (roadway/mesh_kit.gd KIND_*), UV2.y how glossy; CUSTOM0.rgb the street lamps' light.
//   0 matte, 1 metal, 2 retroreflective (studs, markers: they answer the car's beams), 3 a lamp's lantern (lit
//   with rw_lamps), 4 a warning beacon (always lit), 5 a lit window, 6 water, 7 grass (planting stand-ins), 9 a
//   sign's back.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

#include "res://shaders/env_roadway_light.gdshaderinc"

uniform float lamp_glow = 4.0;
uniform float night = 0.0;

varying vec3 wpos;
varying vec3 wnrm;
varying vec4 custom0;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	custom0 = CUSTOM0;
}

void fragment() {
	float kind = floor(UV2.x + 0.5);
	float gloss = UV2.y;
	vec3 albedo = rw_lin(COLOR.rgb);
	vec3 n = normalize(wnrm);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 view = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 col;
	if (kind == 3.0) {
		// A lantern: its glass glows when the lamps are on, a dull grey by day.
		col = mix(albedo * 0.25 * rw_irradiance(n, wpos, vec3(0.0)), albedo * lamp_glow, rw_lamps);
	} else if (kind == 4.0) {
		col = albedo * mix(0.6, 3.0, night);
	} else if (kind == 5.0) {
		col = mix(albedo * 0.35 * rw_irradiance(n, wpos, vec3(0.0)), albedo * 1.6, night);
	} else if (kind == 6.0) {
		vec3 r = reflect(-view, n);
		col = mix(rw_sky_low, rw_sky_up, clamp(r.y, 0.0, 1.0)) * 0.7 + albedo * 0.2;
	} else {
		if (kind == 7.0) {
			albedo *= 0.9 + 0.2 * rw_noise(wpos.xz * 0.9);
		}
		float beam_e;
		col = albedo * rw_irradiance_beam(n, wpos, custom0.rgb, beam_e);
		if (kind == 1.0 || kind == 9.0) {
			// Galvanised steel: a broad sheen of the sky, and of the lamps.
			float ndv = clamp(dot(n, view), 0.0, 1.0);
			float om = 1.0 - ndv;
			float om2 = om * om;
			float fres = 0.05 + 0.6 * (om2 * om2);
			col += (rw_sky_up * 0.5 + custom0.rgb * rw_lamps * 0.6) * fres * gloss;
		}
		if (kind == 2.0) {
			col += rw_retro_beam(albedo, beam_e, 120.0);
		}
	}
	ALBEDO = rw_fog(col, wpos, CAMERA_POSITION_WORLD);
}
