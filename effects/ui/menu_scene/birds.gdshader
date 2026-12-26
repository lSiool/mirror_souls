shader_type spatial;
render_mode unshaded, cull_disabled;
// Вороны над деревней: у каждой свой круг, взмах и пауза в парении.
void vertex() {
	float n = float(INSTANCE_ID);
	float a = TIME * 0.11 + n * 0.13 + sin(n * 7.0) * 0.3;
	float flap = sin(TIME * (7.0 + sin(n * 3.0)) + n * 2.0) * smoothstep(-0.5, 0.4, sin(TIME * 0.6 + n * 1.7));
	vec3 p = VERTEX * 1.5;
	p.y += abs(VERTEX.x) * flap * 1.2;
	p.xz = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * p.xz;
	float r = 13.0 + 5.0 * sin(n * 2.4);
	VERTEX = p + vec3(cos(a) * r * 1.8, sin(n * 5.0) * 3.5 + sin(a * 3.0) * 1.2, sin(a) * r);
}
void fragment() {
	ALBEDO = vec3(0.012, 0.013, 0.02);
}
