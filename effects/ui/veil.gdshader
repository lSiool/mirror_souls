shader_type canvas_item;
render_mode unshaded;
// Дымка под окнами без рамы (§8.12): мир за окном размыт и затемнён, сквозь темноту чуть тлеет его свет.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(0.016, 0.018, 0.028, 1.0);
uniform float dark : hint_range(0.0, 1.0) = 0.87;
uniform float left_only : hint_range(0.0, 1.0) = 0.0;   // 1 — темно только слева и у нижнего края: справа мир виден

void fragment() {
	vec3 far = vec3(0.0);
	// Размытие: мип с девятью пробами вокруг, чтобы не было видно квадратов.
	for (int i = 0; i < 9; i++) {
		vec2 shift = vec2(float(i % 3) - 1.0, float(i / 3) - 1.0) * 0.011;
		far += textureLod(screen, SCREEN_UV + shift, 4.5).rgb;
	}
	far /= 9.0;
	float left = mix(0.95, 0.0, smoothstep(0.12, 0.64, UV.x));
	float low = 0.86 * smoothstep(0.76, 1.0, UV.y);
	float top = 0.55 * smoothstep(0.2, 0.0, UV.y);
	float part = 1.0 - (1.0 - left) * (1.0 - low) * (1.0 - top);
	float amount = mix(1.0, part, left_only);
	// Там, где темно, — размыто; где светло — мир как есть.
	vec3 now = mix(textureLod(screen, SCREEN_UV, 0.0).rgb, far, smoothstep(0.25, 0.9, amount) );
	COLOR = vec4(mix(now, tint.rgb, amount * dark), 1.0);
}
