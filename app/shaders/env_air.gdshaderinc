// The outdoor air for shaders lit by the engine's own lights (the flora and the traffic fleet): fog towards a colour
// by Koschmieder's law, from one global uniform a room sets (roadway.gd; docs/environments/roadway.md, "Light").
//   env_air_fog   rgb the fog's colour (linear), a the extinction per metre (3.9 / visibility); a = 0: no fog
// The project declares the global (project.godot [shader_globals]); every room that sets nothing gets clear air.

global uniform vec4 env_air_fog;

// FOG for a fragment at VERTEX (view space): the air's colour and how much of it lies between the eye and here.
vec4 env_air(vec3 vertex_view) {
	float f = 1.0 - exp(-length(vertex_view) * max(env_air_fog.a, 0.0));
	return vec4(env_air_fog.rgb, clamp(f, 0.0, 1.0));
}

// What is left of an additive glow seen through the air.
float env_air_through(vec3 vertex_view) {
	return exp(-length(vertex_view) * max(env_air_fog.a, 0.0));
}
