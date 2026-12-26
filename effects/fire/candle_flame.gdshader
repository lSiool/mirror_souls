shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Огонёк свечи или фитиля: капля на квадрате, лицом к камере, основание — у нижнего края. Дрожит и тянется вверх.

uniform vec3 core : source_color = vec3(1.0, 0.86, 0.55);
uniform vec3 edge : source_color = vec3(1.0, 0.42, 0.1);
uniform float strength = 2.6;
uniform float seed = 0.0;

void vertex() {
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(up, INV_VIEW_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(up, 0.0), vec4(cross(side, up), 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float h = 1.0 - UV.y;
	float t = TIME + seed;
	float sway = (sin(t * 7.3) * 0.05 + sin(t * 12.1 + 1.7) * 0.03) * h * h;
	float x = (UV.x - 0.5 - sway) * 2.0;
	float tall = 0.82 + 0.08 * sin(t * 5.1) + 0.04 * sin(t * 13.7);
	float y = h / tall;
	float wide = 0.62 * sqrt(clamp(y, 0.0, 1.0)) * pow(clamp(1.0 - y, 0.0, 1.0), 0.75) * 1.5;
	float body = smoothstep(wide, wide * 0.35, abs(x)) * step(y, 1.0);
	float heart = smoothstep(wide * 0.65, 0.0, abs(x)) * smoothstep(0.05, 0.3, y);
	ALBEDO = mix(edge, core, heart) * strength * body * smoothstep(0.0, 0.18, y);
}
