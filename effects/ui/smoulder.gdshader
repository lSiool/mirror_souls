shader_type canvas_item;
render_mode blend_add;
// Рама окна тлеет: по маске тёплых трещин (panel_ember.png) медленно ползёт жар.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

void fragment() {
	float crack = texture(TEXTURE, UV).a;
	float heat = smoothstep(0.35, 0.75, texture(noise, UV * vec2(1.6, 1.0) + vec2(TIME * 0.03, -TIME * 0.05)).r);
	COLOR = vec4(mix(vec3(0.75, 0.13, 0.02), vec3(1.0, 0.50, 0.14), heat) * crack * (0.35 + 1.1 * heat), 1.0) * COLOR.a;
}
