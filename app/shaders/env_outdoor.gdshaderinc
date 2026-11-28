// The outdoor light for the flora and the traffic fleet, worked out in the shader (render_mode unshaded): the sun and
// the sky's two fills as global uniforms a room sets once a frame (roadway/planter.gd set_light()), not engine lights.
// Three DirectionalLight3D cost about 3.5 ms of GPU a frame on the headset (measured 2026-11-28: every lit pixel ran
// the renderer's light loop three times); this is the same Lambert sum with none of that.
//   env_out_sun_dir    xyz towards the sun (world)
//   env_out_sun        rgb the sun's light (linear, times its energy)
//   env_out_high_dir   xyz towards the sky's high fill (world), w its share of the fill
//   env_out_low_dir    xyz towards the sky's low fill (world), w its share
//   env_out_fill       rgb the sky's light (linear, times its energy)
// The project declares them (project.godot [shader_globals]); a room that sets nothing leaves them dark.

global uniform vec4 env_out_sun_dir;
global uniform vec4 env_out_sun;
global uniform vec4 env_out_high_dir;
global uniform vec4 env_out_low_dir;
global uniform vec4 env_out_fill;

// The lit colour of a surface: n and view in view space, back the light let through from behind (leaves), spec the
// engine's SPECULAR (0.5 is a dielectric's 4 %), metal its METALLIC.
vec3 env_outdoor_lit(vec3 albedo, vec3 n, vec3 view, mat4 view_matrix, vec3 back, float rough, float spec,
		float metal) {
	vec3 ls = normalize((view_matrix * vec4(env_out_sun_dir.xyz, 0.0)).xyz);
	vec3 lh = normalize((view_matrix * vec4(env_out_high_dir.xyz, 0.0)).xyz);
	vec3 ll = normalize((view_matrix * vec4(env_out_low_dir.xyz, 0.0)).xyz);
	float ds = dot(n, ls);
	float dh = dot(n, lh);
	float dl = dot(n, ll);
	vec3 front = env_out_sun.rgb * max(ds, 0.0)
			+ env_out_fill.rgb * (env_out_high_dir.w * max(dh, 0.0) + env_out_low_dir.w * max(dl, 0.0));
	vec3 behind = env_out_sun.rgb * max(-ds, 0.0)
			+ env_out_fill.rgb * (env_out_high_dir.w * max(-dh, 0.0) + env_out_low_dir.w * max(-dl, 0.0));
	vec3 lit = albedo * (1.0 - metal) * front + back * behind;
	// The sun's highlight (Blinn-Phong, normalised) and the sky seen in a glossy or metal surface.
	vec3 f0 = mix(vec3(0.16 * spec * spec), albedo, metal);
	float a = max(rough * rough, 0.02);
	float power = 2.0 / (a * a) - 2.0;
	vec3 h = normalize(ls + view);
	float hl = pow(max(dot(n, h), 0.0), max(power, 1.0)) * (power + 8.0) * 0.0398;
	lit += f0 * (env_out_sun.rgb * hl * max(ds, 0.0) + env_out_fill.rgb * (1.0 - rough) * 0.6);
	return lit;
}
