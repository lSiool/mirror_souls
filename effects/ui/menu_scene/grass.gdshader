shader_type spatial;
render_mode cull_disabled;
uniform vec3 color : source_color = vec3(0.13, 0.12, 0.09);
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float gust = sin(TIME * 1.7 + w.x * 1.1 + w.z * 0.7) * 0.5 + sin(TIME * 4.1 + w.x * 3.0) * 0.18;
	VERTEX.x -= VERTEX.y * VERTEX.y * (2.2 + 1.6 * gust);
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	ALBEDO = color * (0.35 + 0.9 * UV.y);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	BACKLIGHT = color * 0.6;
}
