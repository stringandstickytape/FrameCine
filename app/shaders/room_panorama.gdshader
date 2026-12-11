shader_type canvas_item;
render_mode unshaded;

// Four level 90 degree views across the texture. Project through a 2:1 window
// so the room stays in perspective, including while crossing a cube edge.
uniform float yaw = 0.0;

void fragment() {
	vec2 ray = (UV - 0.5) * vec2(2.0, 1.0);
	float direction = atan(ray.x) + yaw;
	float face = floor(direction / (PI * 0.5) + 0.5);
	float local = direction - face * (PI * 0.5);
	vec2 plane = vec2(tan(local), ray.y * inversesqrt(1.0 + ray.x * ray.x) / cos(local));
	vec2 st = 0.5 + 0.5 * plane;
	float inset = 0.5 * TEXTURE_PIXEL_SIZE.y;
	st = clamp(st, vec2(inset), vec2(1.0 - inset));
	st.x = (mod(face, 4.0) + st.x) * 0.25;
	COLOR = texture(TEXTURE, st);
}
