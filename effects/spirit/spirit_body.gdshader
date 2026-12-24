// Тело духа Кузнеца (§6.3, 2026-12-24): лента, тянется за головой. UV.x — поперёк, UV.y — от головы (0) к хвосту (1).
// Струи шума бегут к хвосту и рвут его; середина светится, край темнее и прозрачнее.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_premul_alpha, shadows_disabled, fog_disabled;

uniform vec4 core_color : source_color = vec4(0.72, 0.6, 0.98, 1.0);
uniform vec4 mid_color : source_color = vec4(0.4, 0.2, 0.82, 1.0);
uniform vec4 edge_color : source_color = vec4(0.13, 0.06, 0.32, 1.0);
uniform float fade = 1.0;
uniform float stretch = 3.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	vec2 q = vec2(x * 1.6, UV.y * stretch * 1.7 - TIME * 2.6);
	float n = fbm(q + fbm(q * 0.8 + 3.1) * 1.2);
	// К краю и к хвосту дух рвётся на пряди.
	float cut = abs(x) * abs(x) * 0.68 + UV.y * UV.y * 0.55 + 0.05;
	float body = smoothstep(cut - 0.06, cut + 0.26, n);
	float core = body * (1.0 - smoothstep(0.0, 0.75, abs(x))) * (1.0 - UV.y * 0.8);
	vec3 color = mix(edge_color.rgb, mid_color.rgb, smoothstep(0.1, 0.7, body));
	color = mix(color, core_color.rgb, core * smoothstep(0.35, 0.75, n) * 0.6);
	float alpha = body * mix(0.85, 0.35, UV.y) * fade;
	ALBEDO = color * alpha;
	ALPHA = alpha * 0.72;
}
