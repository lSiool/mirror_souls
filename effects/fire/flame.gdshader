// Пламя (Flame): живой огонь из листа кадров (effects/fire/sheets, tools/fx/fire_sheet.py). В листе только жар
// (яркость), цвет — палитрой: тот же огонь бывает оранжевым и фиолетовым. Кадры плавно перетекают, у каждого
// очага своё место в петле, темп и сторона. Квад всегда стоит вертикально и поворачивается к камере вокруг оси Y.
// Работает и на частицах (COLOR — их цвет и прозрачность).
shader_type spatial;
// Без тумана: он ложился на весь квад и показывал его прямоугольник.
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, blend_premul_alpha, shadows_disabled;

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(8.0, 8.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.86, 0.5, 1.0);
uniform vec4 flame_color : source_color = vec4(1.0, 0.42, 0.06, 1.0);
uniform vec4 tip_color : source_color = vec4(0.5, 0.05, 0.01, 1.0);
uniform float intensity = 1.25;
uniform float fps = 24.0;
// Насколько огонь закрывает то, что за ним: 0 — чистый свет, 1 — плотный.
uniform float body = 0.55;
// Своё у каждого очага: место в петле и общая сила (угасание).
instance uniform float seed = 0.0;
instance uniform float fade = 1.0;
// Размер квада в метрах: нужен, чтобы основание шло по поверхности, а не по краю квада.
instance uniform vec2 dim = vec2(1.0, 1.0);
// Поверхность под огнём в метрах от низа квада: (сдвиг конька по x от центра квада, высота конька над
// низом, наклон dy/dx). Горит ровно — (0, 0, 0): плоский низ; на скате крыши основание огня ложится по скату,
// а сам огонь всё равно растёт вертикально вверх.
instance uniform vec3 surface = vec3(0.0, 0.0, 0.0);
// Снос верхушки в метрах (мир): очаг движется — огонь отстаёт и тянется следом (Flame.drag).
// Огонь на весу (рука духа, молот): низ не на земле.
instance uniform float hang = 0.0;
instance uniform vec3 pull = vec3(0.0, 0.0, 0.0);

void vertex() {
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 at = MODEL_MATRIX[3].xyz + right * VERTEX.x * size.x + vec3(0.0, VERTEX.y * size.y, 0.0) + pull * up * up;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

float cell(vec2 uv, float index) {
	vec2 at = vec2(mod(index, grid.x), floor(index / grid.x));
	return texture(sheet, (at + uv) / grid).r;
}

void fragment() {
	float count = grid.x * grid.y;
	// Основание лежит на поверхности: кадр сжимается к ней, а не режется.
	float surf = surface.y - surface.z * abs((UV.x - 0.5) * dim.x - surface.x);
	float h = ((1.0 - UV.y) * dim.y - surf) / max(dim.y - surf, 0.05);
	// Гаснет — оседает.
	h /= mix(0.55, 1.0, clamp(fade, 0.0, 1.0));
	float side = step(0.5, fract(seed * 7.31));
	vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, side), 1.0 - h);
	float t = (TIME * mix(0.85, 1.1, fract(seed * 3.7))) * fps + seed * 97.0;
	float now = mod(floor(t), count);
	float heat = 0.0;
	if (h > 0.0 && h < 1.0) {
		uv = clamp(uv, vec2(0.004), vec2(0.996));
		heat = mix(cell(uv, now), cell(uv, mod(now + 1.0, count)), fract(t));
	}
	vec3 col = mix(tip_color.rgb, flame_color.rgb, smoothstep(0.12, 0.5, heat));
	col = mix(col, core_color.rgb, smoothstep(0.5, 0.92, heat));
	float cover = smoothstep(0.03, 0.42, heat) * smoothstep(0.0, 0.6, fade) * COLOR.a;
	// Горящий низ на весу растворяется, а не обрывается ровной линией.
	cover *= mix(1.0, smoothstep(0.0, 0.3, h), hang);
	ALBEDO = col * intensity * COLOR.rgb * cover * mix(0.45, 1.0, smoothstep(0.1, 0.7, heat));
	ALPHA = cover * body;
	PREMUL_ALPHA_FACTOR = 1.0;
}
