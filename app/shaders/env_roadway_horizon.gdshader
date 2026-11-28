// The roadway's horizon (docs/environments/roadway.md): a low ring round the car beyond the furthest land, the air's
// own colour, so the land's far edge goes into the haze and never shows as an edge against the sky.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform vec3 fog_col = vec3(0.6, 0.65, 0.7);
uniform vec3 sky_low = vec3(0.6, 0.65, 0.7);

void fragment() {
	// UV.y: 0 at its foot, 1 at its top (the horizon's line).
	ALBEDO = mix(fog_col, mix(fog_col, sky_low, 0.5), smoothstep(0.7, 1.0, UV.y));
}
