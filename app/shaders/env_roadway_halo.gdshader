// The glow round a lamp seen at night or in fog (docs/environments/roadway.md): a quad turned to the eye, added to
// the picture, never smaller than a few pixels so lamps far down the road still show. INSTANCE_CUSTOM.r: its size
// (metres), .g: how much it follows rw_lamps (1 a street lamp, 0 always lit, like a vehicle's own lamps).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform float halo_level = 1.0;
uniform float lamps_on = 0.0;
uniform float fog_k = 0.0002;
uniform vec3 fog_col = vec3(0.5);

varying float strength;
varying float dist;
varying vec3 tint;

void vertex() {
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cam = CAMERA_POSITION_WORLD;
	dist = length(centre - cam);
	float size = max(INSTANCE_CUSTOM.r, dist * 0.004);
	vec3 to_cam = normalize(cam - centre);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam));
	vec3 up = cross(to_cam, right);
	vec3 world = centre + (right * VERTEX.x + up * VERTEX.y) * size + to_cam * 0.3;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	tint = COLOR.rgb;
	strength = halo_level * mix(1.0, lamps_on, INSTANCE_CUSTOM.g);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = dot(d, d);
	float core = exp(-r * 18.0);
	float glow = exp(-r * 4.0) * 0.35;
	// In fog the glow is wider and the core dimmer; far off the air takes it.
	float air = exp(-dist * fog_k);
	vec3 c = tint * (core * air + glow * (0.4 + 0.6 * (1.0 - air))) * strength;
	ALBEDO = c;
}
