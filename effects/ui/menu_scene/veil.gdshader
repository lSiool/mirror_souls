shader_type canvas_item;
// Тень под строками меню и по краям кадра.
void fragment() {
	float left = smoothstep(0.46, 0.0, UV.x) * 0.72;
	vec2 c = (UV - vec2(0.56, 0.47)) * vec2(1.0, 0.95);
	float rim = smoothstep(0.38, 0.82, length(c)) * 0.75;
	COLOR = vec4(0.006, 0.007, 0.014, 1.0 - (1.0 - left) * (1.0 - rim));
}
