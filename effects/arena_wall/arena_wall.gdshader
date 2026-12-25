// Дым стены арены (FogGate), в котором висят осколки (wall_shards). Текстура серая (tools/fx/wall_texture.py),
// цвет — tint: один рисунок узнаётся у всех боссов, а цвет у каждого свой. Дым течёт: два искажения, сдвинутых по фазе.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, blend_premul_alpha, shadows_disabled;

uniform sampler2D pattern : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.5, 0.42, 0.9);
// 0 — стены нет, 1 — стоит, больше — вспышка.
uniform float strength = 0.0;
// Течение: скорость (доли высоты в секунду; плюс — вверх) и размах искажения. Ноль — слой неподвижен.
uniform float flow = 0.0;
uniform float warp = 0.0;
// Насколько слой закрывает то, что за ним, и насколько светится сам.
uniform float body = 0.5;
uniform float glow = 1.0;
uniform float bright = 1.0;
// Густота: больше — прорехи между прядями затягивает, меньше — остаются тонкие пряди.
uniform float density = 1.0;
// Края: ширина мягкого растворения (доля ширины).
uniform float soft = 0.3;
uniform float mirrored = 0.0;
uniform float top_fade = 0.35;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float flowing(vec2 uv, float phase) {
	vec2 bend = vec2(noise(uv * vec2(3.0, 5.0) + vec2(0.0, TIME * 0.12)), noise(uv * vec2(4.0, 3.0) + 17.0 - vec2(0.0, TIME * 0.1))) - 0.5;
	vec2 at = uv + bend * warp * (phase + 0.35) + vec2(0.0, flow * phase * 6.0);
	// Зеркальный повтор: у края картинки нет шва.
	return texture(pattern, 1.0 - abs(1.0 - mod(at, 2.0))).r;
}

void fragment() {
	vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, mirrored), UV.y);
	float up = 1.0 - UV.y;
	float a = fract(TIME / 6.0);
	float v = mix(flowing(uv, a), flowing(vec2(1.0 - uv.x, uv.y), fract(a + 0.5)), abs(a * 2.0 - 1.0));
	v = clamp(pow(v, 1.0 / density) * mix(0.75, 1.0, min(density, 1.0)), 0.0, 1.0);
	// Встаёт снизу вверх рваным краем.
	float ragged = noise(vec2(UV.x * 7.0, UV.y * 5.0)) * 0.3;
	float risen = smoothstep(up, up + 0.12, clamp(strength, 0.0, 1.0) * 1.45 - ragged);
	float side = min(UV.x, 1.0 - UV.x) + (noise(vec2(UV.y * 9.0, UV.x * 3.0 + TIME * 0.1)) - 0.5) * soft * 0.6;
	// Низ тонет в клубах у земли, а не режется по линии.
	float foot = smoothstep(0.0, 0.07, up - ragged * 0.12 + 0.012);
	float mask = foot * smoothstep(0.02, soft, side) * smoothstep(0.0, top_fade, UV.y + (ragged - 0.15) * 0.5) * risen;
	float flare = max(strength - 1.0, 0.0);
	// Выцветший дым мрачнее яркого: четверть цвета — серая.
	vec3 faded = mix(tint, vec3(dot(tint, vec3(0.3, 0.55, 0.15))), 0.28);
	vec3 deep = faded * faded * 0.3;
	vec3 pale = mix(faded, vec3(1.0), 0.35);
	vec3 col = mix(deep, faded, smoothstep(0.05, 0.55, v));
	col = mix(col, pale, smoothstep(0.5, 1.0, v));
	float shine = pow(v, 1.35);
	float cover = smoothstep(0.02, 0.35, v) * mask;
	ALBEDO = col * mix(0.2, 1.0, shine) * glow * bright * (1.0 + flare * 1.6) * cover;
	ALPHA = clamp(cover * body * density, 0.0, 1.0);
	PREMUL_ALPHA_FACTOR = 1.0;
}
