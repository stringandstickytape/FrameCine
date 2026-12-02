shader_type spatial;
render_mode cull_back, depth_draw_opaque, unshaded;

// The traffic fleet's one material (scripts/env/vehicles/vehicle_library.gd; docs/environments/vehicles.md). Every
// vehicle and level of detail draws with it, opaque, lit by the scene's own lights; a MultiMesh of one model is one
// draw. What each surface is lives in its vertices (tools/vehicles_blender/veh_common.py):
//   COLOR.rgb  sRGB: the surface's colour times baked occlusion (BODY, BODY2: the occlusion alone)
//   UV2.x      the surface code: 0 fixed, 1 body, 2 second colour, 3 glass, 4 head, 5 tail, 6 brake,
//              7 indicator left, 8 indicator right, 9 marker, 10 retroreflective, 11 running lamp, 12 wheel
//   UV2.y      glass: the window's height (m)
//   UV         wheel: its axle's centre (z, y) in model space, y also the rolling radius;
//              glass: (sill height, depth through the cabin) (m)
// Per instance, INSTANCE_CUSTOM (vehicle_library.gd pack_custom()), or `vehicle_custom` on a lone MeshInstance3D
// (as a Vector4: a Color would be converted to linear on the way, vehicle_library.gd custom_vec4()):
//   x  1 + the body colour as 24-bit sRGB (r * 65536 + g * 256 + b)
//   y  lamp bits (1 running, 2 lights, 4 main beam, 8 brake, 16 left, 32 right) + 64 * the second colour (RGB565)
//   z  metres travelled (the wheels turn by it)
//   w  a number 0..1 of its own (the indicators' phase)
// The global `env_wet` (0 dry .. 1 streaming) makes paint and glass glossier, the tyres and road dirt darker.

global uniform float env_wet;
#include "res://shaders/env_air.gdshaderinc"
#include "res://shaders/env_outdoor.gdshaderinc"

// Every lamp's brightness, for the room to temper by day.
uniform float lamp_gain : hint_range(0.0, 4.0) = 1.0;
// 0 by day .. 1 by night: retroreflectors return the viewer's own head lamps, glass shows less through it.
uniform float night : hint_range(0.0, 1.0) = 0.0;
// What is seen through a cabin and out of its far windows: the sky's colour, dimmed.
uniform vec3 through_colour : source_color = vec3(0.55, 0.62, 0.70);
uniform float paint_roughness : hint_range(0.05, 1.0) = 0.3;
uniform float indicator_hz = 1.45;
// A lone MeshInstance3D sets this (x at least 1); a MultiMesh leaves it 0 and its instances use INSTANCE_CUSTOM.
instance uniform vec4 vehicle_custom = vec4(0.0);

varying flat vec3 v_body;
varying flat vec3 v_body2;
varying flat float v_bits;
varying flat float v_seed;
varying flat float v_code;
varying vec3 v_mpos;
varying vec3 v_mnorm;
varying vec3 v_meye;
varying vec3 v_glass;

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

bool bit(uint bits, uint b) {
	return (bits & b) != 0u;
}

void vertex() {
	vec4 d = vehicle_custom.x > 0.5 ? vehicle_custom : INSTANCE_CUSTOM;
	uint pc = uint(max(d.x - 1.0, 0.0) + 0.5);
	v_body = srgb_to_linear(vec3(float((pc >> 16u) & 255u), float((pc >> 8u) & 255u), float(pc & 255u)) / 255.0);
	uint py = uint(max(d.y, 0.0) + 0.5);
	v_bits = float(py & 63u);
	uint c2 = py >> 6u;
	v_body2 = srgb_to_linear(vec3(float((c2 >> 11u) & 31u) / 31.0, float((c2 >> 5u) & 63u) / 63.0,
			float(c2 & 31u) / 31.0));
	v_seed = d.w;
	float code = floor(UV2.x + 0.5);
	v_code = code;
	if (code == 12.0) {
		// A wheel turns about its axle (X) by the distance travelled over its radius; forward is -Z.
		float ang = -d.z / max(UV.y, 0.05);
		float c = cos(ang);
		float s = sin(ang);
		vec2 p = vec2(VERTEX.y - UV.y, VERTEX.z - UV.x);
		VERTEX.y = UV.y + p.x * c - p.y * s;
		VERTEX.z = UV.x + p.x * s + p.y * c;
		vec2 n = NORMAL.yz;
		NORMAL.yz = vec2(n.x * c - n.y * s, n.x * s + n.y * c);
	}
	v_mpos = VERTEX;
	v_mnorm = NORMAL;
	v_glass = vec3(UV, UV2.y);
	if (code == 3.0) {
		v_meye = transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	} else {
		v_meye = vec3(0.0);
	}
}

void fragment() {
	float code = v_code;
	// The colours are stored as sRGB (8 bits a channel in the mesh: linear would band in the darks).
	vec3 col = srgb_to_linear(COLOR.rgb);
	float wet = clamp(env_wet, 0.0, 1.0);
	uint bits = uint(v_bits + 0.5);
	vec3 albedo = col;
	float rough = 0.6;
	float metal = 0.0;
	float spec = 0.5;
	vec3 emit = vec3(0.0);
	float porous = 1.0;
	float blink = step(0.5, fract(TIME * indicator_hz + v_seed));
	bool lights = bit(bits, 2u);
	if (code < 0.5) {
		rough = 0.55;
	} else if (code < 1.5) {
		albedo = v_body * col.r;
		rough = paint_roughness;
		spec = 0.55;
		porous = 0.0;
	} else if (code < 2.5) {
		albedo = v_body2 * col.r;
		rough = 0.5;
		porous = 0.5;
	} else if (code < 3.5) {
		// Glass: dark and glossy, the cabin's dark behind it and, through it, the far windows' light.
		vec3 rd = normalize(v_mpos - v_meye);
		vec3 n = normalize(v_mnorm);
		float dn = dot(rd, n);
		vec3 inside = vec3(0.012);
		float through = 0.0;
		if (dn < -0.02) {
			vec3 hit = v_mpos + rd * (v_glass.y / -dn);
			float h = hit.y - v_glass.x;
			through = smoothstep(0.0, 0.05, h) * (1.0 - smoothstep(v_glass.z - 0.08, v_glass.z, h));
			// Seat backs and door cards just under the far sill: a little lighter than the floor.
			inside += vec3(0.02) * smoothstep(-0.45, -0.05, h) * (1.0 - through);
		}
		albedo = mix(col * 0.6, inside, 0.7);
		emit = through_colour * through * 0.22 * (1.0 - night * 0.92);
		rough = 0.06;
		spec = 0.5;
		porous = 0.0;
	} else if (code < 11.5 && code > 3.5) {
		rough = 0.12;
		spec = 0.7;
		porous = 0.0;
		float on = 0.0;
		vec3 lc = vec3(1.0);
		if (code < 4.5) {
			on = lights ? (bit(bits, 4u) ? 1.7 : 1.0) : 0.0;
			lc = vec3(1.0, 0.95, 0.86) * 3.2;
		} else if (code < 5.5) {
			on = lights ? 1.0 : 0.0;
			lc = vec3(1.0, 0.05, 0.02) * 1.6;
		} else if (code < 6.5) {
			on = bit(bits, 8u) ? 1.0 : 0.0;
			lc = vec3(1.0, 0.035, 0.015) * 4.5;
		} else if (code < 7.5) {
			on = bit(bits, 16u) ? blink : 0.0;
			lc = vec3(1.0, 0.42, 0.02) * 3.5;
		} else if (code < 8.5) {
			on = bit(bits, 32u) ? blink : 0.0;
			lc = vec3(1.0, 0.42, 0.02) * 3.5;
		} else if (code < 9.5) {
			on = lights ? 1.0 : 0.0;
			lc = normalize(col + 0.001) * 2.2;
		} else if (code < 10.5) {
			// Retroreflective: the viewer's own head lamps sent back, strongest face on.
			float face = max(dot(NORMAL, VIEW), 0.0);
			on = night * face * face;
			lc = col * 1.4;
			rough = 0.4;
			spec = 0.4;
		} else {
			on = bit(bits, 1u) ? (lights ? 0.45 : 1.0) : 0.0;
			lc = vec3(0.92, 0.96, 1.0) * 3.0;
		}
		emit = lc * on * lamp_gain;
		// A lit lens is pale at its heart.
		albedo = mix(col, vec3(1.0), min(on, 1.0) * 0.4 * float(code != 10.0));
	} else {
		// Wheels: tyres matt, the rims' metal brighter.
		bool rim = col.r > 0.12;
		rough = rim ? 0.32 : 0.85;
		metal = rim ? 0.55 : 0.0;
		spec = rim ? 0.6 : 0.3;
	}
	// Wet: glossier everywhere; porous things and the spray-dirtied lower body darker.
	float low = 1.0 - smoothstep(0.15, 0.7, v_mpos.y);
	albedo *= 1.0 - wet * (0.28 * porous + 0.12 * low);
	rough = mix(rough, rough * 0.35, wet);
	spec = mix(spec, max(spec, 0.65), wet);
	// Lit here, not by engine lights (env_outdoor.gdshaderinc); its lamps on top, and the air mixed in by hand.
	vec3 lit = env_outdoor_lit(albedo, normalize(NORMAL), normalize(VIEW), VIEW_MATRIX, vec3(0.0), rough, spec, metal);
	vec4 air = env_air(VERTEX);
	ALBEDO = mix(lit + emit, air.rgb, air.a);
}
