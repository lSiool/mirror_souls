shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Полоса тумана: рваный верх, медленно идёт, мягко встречается с землёй.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest;
uniform vec3 color : source_color = vec3(0.5, 0.53, 0.68);
uniform float alpha = 0.5;
uniform float speed = 0.004;
uniform vec2 tile = vec2(2.0, 0.6);
uniform float soft = 12.0;
uniform float seed = 0.0;

void fragment() {
	vec2 p = UV * tile + vec2(seed, seed * 0.37);
	float a = texture(noise, p + vec2(TIME * speed, 0.0)).r;
	float b = texture(noise, p * vec2(2.1, 1.6) + vec2(TIME * speed * 1.8, TIME * speed * 0.4)).r;
	float body = smoothstep(0.26, 0.86, a * 0.8 + b * 0.2);
	float edge = smoothstep(0.0, 0.2, UV.x) * smoothstep(1.0, 0.8, UV.x) * smoothstep(0.0, 0.55, UV.y) * smoothstep(1.0, 0.72, UV.y);
	float raw = texture(depth_map, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float gap = clamp((VERTEX.z - v.z / v.w) / soft, 0.0, 1.0);
	ALBEDO = color * (0.75 + 0.5 * b);
	ALPHA = alpha * body * edge * gap;
}
