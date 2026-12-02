// The route map's panel (scripts/env/systems/route_map.gd): the land's relief and water, the road over it (the part
// driven in amber, the part ahead pale), the places' dots, and the car as a ringed dot that breathes slowly. A lit
// screen: unshaded, its brightness `level`.
shader_type spatial;
render_mode unshaded, shadows_disabled, specular_disabled, fog_disabled;

// RGB: the land. R: the road/track line (dashed in tunnels), G: progress along it (0..1),
// B: places / stations (filled calling dots, hollow passing rings), A: bridge / viaduct gold accent.
uniform sampler2D land : source_color, filter_linear, repeat_disable;
uniform sampler2D road : filter_linear, repeat_disable;
// How far along the road the car is (0..1), and where it is on the panel (UV).
uniform float progress = 0.0;
uniform vec2 car = vec2(0.5);
// The panel's width over its height.
uniform float aspect = 1.5;
uniform float level = 1.0;
// The look (route_map.gd SKINS): the line driven and ahead, the car's dot, the edge under the line, the places.
uniform vec3 done_colour : source_color = vec3(1.0, 0.62, 0.2);
uniform vec3 ahead_colour : source_color = vec3(0.88, 0.87, 0.8);
uniform vec3 dot_colour : source_color = vec3(1.0, 0.72, 0.25);
uniform vec3 edge_colour : source_color = vec3(0.02, 0.03, 0.04);
uniform vec3 place_colour : source_color = vec3(1.0, 0.98, 0.93);

void fragment() {
	vec3 colour = texture(land, UV).rgb;
	vec4 r = texture(road, UV);
	// A dark edge under the line and viaducts so they read over pale land or sea.
	colour = mix(colour, edge_colour, smoothstep(0.0, 0.6, max(r.r, r.a * 0.85)) * 0.62);
	// Bridge / viaduct warm-gold flanking highlight.
	colour = mix(colour, vec3(0.95, 0.76, 0.30), smoothstep(0.25, 0.85, r.a) * 0.92);
	vec3 line = r.g <= progress + 0.002 ? done_colour : ahead_colour;
	line = mix(line, vec3(1.0, 0.85, 0.44), smoothstep(0.35, 0.9, r.a) * 0.42);
	colour = mix(colour, line, smoothstep(0.35, 0.9, r.r));
	colour = mix(colour, place_colour, r.b * 0.95);
	// The car: a dot, a clear ring round it, and a wider ring that breathes (2.4 s, never a flash).
	vec2 d = (UV - car) * vec2(aspect, 1.0);
	float dist = length(d);
	float breathe = 0.5 + 0.5 * sin(TIME * 2.6);
	float ring_r = mix(0.045, 0.06, breathe);
	float ring = smoothstep(0.008, 0.0, abs(dist - ring_r)) * mix(0.9, 0.35, breathe);
	float dot_in = smoothstep(0.024, 0.019, dist);
	float dot_edge = smoothstep(0.032, 0.027, dist);
	colour = mix(colour, edge_colour, dot_edge);
	colour = mix(colour, dot_colour, dot_in);
	colour = mix(colour, dot_colour, ring);
	// A soft edge to the panel's picture.
	vec2 e = min(UV, 1.0 - UV);
	colour *= smoothstep(0.0, 0.012, min(e.x * aspect, e.y));
	ALBEDO = colour * level;
}
