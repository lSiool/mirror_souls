shader_type canvas_item;
render_mode blend_premul_alpha;
// Лист чертежа (§8.6): у героя — яркий, над ним едва заметный дым босса; выбранный светится по контуру;
// использованный — тусклый, без света. Рисует BlueprintSheet: лист по середине, вокруг — поле pad под свечение и дым.

uniform sampler2D smoke : filter_linear, repeat_disable;
uniform vec3 haze : source_color = vec3(0.54, 0.3, 1.0);
uniform float haze_power = 0.0;
uniform float glow = 0.0;
uniform float used = 0.0;
// Доля поля вокруг листа от стороны всего прямоугольника.
uniform float pad = 0.1;

float cover(sampler2D sheet, vec2 at, float lod) {
	vec2 inside = step(vec2(0.0), at) * step(at, vec2(1.0));
	return textureLod(sheet, at, lod).a * inside.x * inside.y;
}

void fragment() {
	vec2 at = (UV - pad) / (1.0 - 2.0 * pad);
	vec2 inside = step(vec2(0.0), at) * step(at, vec2(1.0));
	vec4 sheet = texture(TEXTURE, clamp(at, 0.0, 1.0)) * inside.x * inside.y;
	vec3 grey = vec3(dot(sheet.rgb, vec3(0.3, 0.59, 0.11)));
	vec3 color = mix(sheet.rgb, mix(grey, sheet.rgb, 0.16) * 0.42, used) * sheet.a;

	if (glow > 0.0) {
		float light = 0.0;
		for (int i = 0; i < 12; i++) {
			vec2 way = vec2(cos(float(i) * 0.5236), sin(float(i) * 0.5236));
			light += cover(TEXTURE, at + way * pad * 0.45, 4.0) * 0.6 + cover(TEXTURE, at + way * pad * 0.95, 5.0) * 0.4;
		}
		color += vec3(1.0, 0.45, 0.16) * light / 12.0 * glow * (1.0 - sheet.a);
	}

	if (haze_power > 0.0) {
		vec2 s = vec2(at.x, (at.y + 0.16) / 1.04);
		s.x += 0.022 * sin(s.y * 7.0 + TIME * 0.6) + 0.012 * sin(s.y * 15.0 - TIME * 0.9);
		s.y += 0.015 * sin(s.x * 6.0 + TIME * 0.4);
		vec2 edge = smoothstep(vec2(0.0), vec2(0.22, 0.2), s) * smoothstep(vec2(1.0), vec2(0.78, 0.7), s);
		vec2 rim = smoothstep(vec2(0.0), vec2(pad * 0.9), UV);
		float amount = texture(smoke, s).r * edge.x * edge.y * rim.y * haze_power * (0.8 + 0.2 * sin(TIME * 0.7));
		color += haze * amount * (1.0 - color);
	}
	COLOR = vec4(color, sheet.a);
}
