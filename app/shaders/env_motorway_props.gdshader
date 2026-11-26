shader_type spatial;
render_mode unshaded, cull_back, skip_vertex_transform;

// The motorway's solid things (scripts/env/systems/motorway.gd): barriers, lamp columns, gantries, bridges, vehicles,
// pylons, masts, chimneys, cooling towers, turbines and their lamps. One unit box or one unit cylinder an instance.
// COLOR.rgb: the surface's colour; COLOR.a: 1 for a thing placed only near (it comes out of the distance through a
// screen-door fade), 0 for one seen from afar (it comes out of the haze).
// INSTANCE_CUSTOM: x how much it glows (0: lit by the sky and sun), y its speed (1: it stands by the road),
// z radians a second it turns about its own Z (a turbine's blade, hung by its end), w above 0: a cooling tower
// (the unit cylinder is drawn in to a hyperbola).

#include "res://shaders/env_motorway_place.gdshaderinc"

uniform float day_level = 0.5;
uniform float fog_density = 0.0;
uniform float lightning = 0.0;
uniform float time_sec = 0.0;
uniform float headlight_level = 0.0;
uniform vec3 sky_top = vec3(0.08, 0.14, 0.28);
uniform vec3 sky_low = vec3(0.24, 0.28, 0.34);
uniform vec3 sun_dir = vec3(0.3, 0.6, -0.7);
uniform vec3 sun_col = vec3(1.0, 0.92, 0.78);
uniform vec3 fog_col = vec3(0.20, 0.24, 0.30);

varying vec3 v_col;
varying float v_emissive;
varying vec3 v_norm;
varying float v_dist;
varying float v_near_only;
varying vec2 v_road;

void vertex() {
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (INSTANCE_CUSTOM.w > 0.0) {
		// A natural-draught tower: widest at its foot, a throat three quarters of the way up, a little wider at the rim.
		float from_throat = (v.y + 0.5 - 0.75) / 0.494;
		v.xz *= 0.55 * sqrt(1.0 + from_throat * from_throat);
	}
	mat4 inst = room_inv * MODEL_MATRIX;
	vec3 rel = mat3(inst) * v;
	n = mat3(inst) * n;
	if (INSTANCE_CUSTOM.z != 0.0) {
		// A blade: hung by its end at the hub, turning in the plane that faces along the road.
		rel = mat3(inst) * (v + vec3(0.5, 0.0, 0.0));
		float a = time_sec * INSTANCE_CUSTOM.z;
		float ca = cos(a);
		float sa = sin(a);
		rel = vec3(ca * rel.x - sa * rel.y, sa * rel.x + ca * rel.y, rel.z);
		n = vec3(ca * n.x - sa * n.y, sa * n.x + ca * n.y, n.z);
	}
	vec3 origin;
	float yaw;
	vec3 p = mw_place(inst[3].xyz, rel, INSTANCE_CUSTOM.y, origin, yaw);
	float c = cos(yaw);
	float s = sin(yaw);
	v_norm = normalize(vec3(c * n.x + s * n.z, n.y, c * n.z - s * n.x));
	v_col = COLOR.rgb;
	v_emissive = INSTANCE_CUSTOM.x;
	v_near_only = COLOR.a;
	v_dist = length(p.xz);
	v_road = p.xz;
	VERTEX = mw_fit((VIEW_MATRIX * (room_xf * vec4(p, 1.0))).xyz);
	NORMAL = normalize((VIEW_MATRIX * (room_xf * vec4(v_norm, 0.0))).xyz);
}

void fragment() {
	if (v_near_only > 0.5 && mw_dither(FRAGCOORD.xy) < smoothstep(150.0, 180.0, v_dist)) {
		discard;
	}
	vec3 col;
	if (v_emissive > 0.05) {
		col = v_col * v_emissive;
	} else {
		vec3 nn = normalize(v_norm);
		float ndl = max(dot(nn, normalize(sun_dir)), 0.0);
		float up_fac = clamp(nn.y * 0.5 + 0.5, 0.0, 1.0);
		vec3 amb = mix(sky_low * 0.78, sky_top * 1.15, up_fac) * mw_light(day_level)
				+ vec3(0.22, 0.26, 0.38) * lightning * 0.8;
		vec3 direct = sun_col * ndl * mw_light(day_level);
		col = v_col * (amb + direct);
		// The car's own dipped beams, as on the road (env_motorway_road.gdshader): what stands ahead and near the
		// carriageway shows in them after dark.
		float ahead = -v_road.y;
		if (headlight_level > 0.01 && ahead > 1.5) {
			float across = v_road.x / (1.6 + ahead * 0.14);
			float beam = exp(-across * across) * exp(-ahead * 0.024) * smoothstep(4.0, 12.0, ahead);
			col += v_col * vec3(0.92, 0.96, 1.0) * beam * headlight_level * 0.8;
		}
	}
	// A lamp carries further through the air than a lit surface does.
	float fog_k = v_emissive > 0.2 ? mw_haze(v_dist, fog_density, 0.0028, 0.011)
			: mw_haze(v_dist, fog_density, 0.0042, 0.0175);
	ALBEDO = mix(col, fog_col, clamp(fog_k, 0.0, 1.0));
}
