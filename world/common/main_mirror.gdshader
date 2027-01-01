shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// Стекло Главного Зеркала (§8.4): за ним не комната, а замок в дождливом мареве — куда герой идёт всю игру, и сам он, но старше.
// Зеркало показывает путь: share — доля осколков мира. mode: 0 — картина собирается осколками, 1 — марево отступает,
// 2 — в замке по одному загораются окна. hollow — подложка в трещинах.
// UV — по всему проёму; UV2.x = 1 на фаске осколка, UV2.y — его наклон.

uniform sampler2D vision : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D figure : filter_linear, repeat_disable;
// Размер проёма, м.
uniform vec2 size = vec2(1.76, 4.02);
uniform float hollow = 0.0;
uniform float share = 0.0;
uniform int mode = 1;
// Стоит ли на месте этот осколок (mode 0).
instance uniform float lit = 1.0;
// Окна замка, доли картины; горят первые.
const vec2 WINDOWS[20] = {vec2(0.20, 0.56), vec2(0.655, 0.44), vec2(0.43, 0.60), vec2(0.285, 0.44), vec2(0.58, 0.855), vec2(0.535, 0.37), vec2(0.15, 0.61),
	vec2(0.68, 0.52), vec2(0.50, 0.47), vec2(0.33, 0.66), vec2(0.64, 0.33), vec2(0.41, 0.84), vec2(0.60, 0.59), vec2(0.26, 0.60), vec2(0.70, 0.60), vec2(0.47, 0.53),
	vec2(0.64, 0.885), vec2(0.56, 0.66), vec2(0.19, 0.50), vec2(0.665, 0.27)};
// Насколько зеркало проснулось: 0 — молчит, 1 — открыто.
uniform float awake = 0.0;
// Видно ли того, кто в зеркале.
uniform float seen = 0.0;
// Вспышка нового осколка.
uniform float flash = 0.0;

varying vec3 at;
varying vec3 eye;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	return float((q.x ^ q.y) * 1597334673u) * (1.0 / 4294967295.0);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float clouds(vec2 p) {
	return noise(p) * 0.5 + noise(p * 2.1 + 7.3) * 0.3 + noise(p * 4.3 + 1.9) * 0.2;
}

void vertex() {
	at = VERTEX;
	eye = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX[3]).xyz;
}

void fragment() {
	vec3 ray = at - eye;
	vec2 slope = vec2(ray.x, -ray.y) / max(-ray.z, 0.05);
	vec2 m = UV * size;
	vec2 tilt = (vec2(fract(UV2.y * 7.31), UV2.y) - 0.5) * vec2(0.05, 0.03) * (1.0 - hollow);
	vec2 q = (UV - 0.5) * 0.9 + 0.5 + tilt;

	// Глубина: светлое марево дальше, чёрные башни ближе — едут по-разному, когда идёт камера.
	float far = dot(textureLod(vision, q, 3.5).rgb, vec3(0.4));
	vec2 seat = q + slope * vec2(1.0, 0.35) * mix(0.03, 0.14, smoothstep(0.02, 0.22, far));
	// По стеклу стекает дождь: мир за ним чуть плывёт вниз.
	float runs = noise(vec2(m.x * 34.0, m.y * 1.3 - TIME * 0.35)) * noise(vec2(m.x * 11.0 + 5.0, m.y * 0.7 - TIME * 0.2));
	seat += vec2((runs - 0.25) * 0.012, -runs * 0.01);
	vec3 col = textureLod(vision, seat, mix(0.0, 2.5, hollow)).rgb;
	col = pow(col, vec3(1.2)) * 3.6;

	// Луна за тучами: свет медленно дышит и ходит.
	float drift = clouds(vec2(m.x * 0.9 - TIME * 0.07, m.y * 0.5 + TIME * 0.02) + slope * 0.6);
	col *= 0.55 + 1.1 * smoothstep(0.25, 0.75, drift);
	col += vec3(0.05, 0.065, 0.09) * smoothstep(0.45, 0.85, clouds(m * vec2(1.2, 2.2) + vec2(TIME * 0.11, 0.0) + slope * 1.4)) * smoothstep(0.35, 1.0, UV.y);
	col *= 1.0 + awake * 1.3;
	col += vec3(0.10, 0.15, 0.24) * awake * far * 4.0;

	// Путь игрока.
	float fog = clouds(m * vec2(1.1, 0.8) + vec2(TIME * 0.05, TIME * 0.015) + slope * 0.8);
	vec3 murk = vec3(0.020, 0.025, 0.034) * (0.35 + 1.3 * fog);
	if (mode == 0) {
		col = mix(murk + col * 0.10, col, lit);
	} else if (mode == 1) {
		// Сначала видна одна луна в тумане, последней — земля у ног.
		float way = length((UV - vec2(0.74, 0.27)) * vec2(0.55, 1.0)) * 1.15 + (fog - 0.5) * 0.55;
		float open = smoothstep(way - 0.22, way + 0.22, share * 1.35);
		float moon = exp(-dot((UV - vec2(0.74, 0.27)) * vec2(2.4, 4.6), (UV - vec2(0.74, 0.27)) * vec2(2.4, 4.6)));
		col = mix(murk * 1.5 + vec3(0.10, 0.125, 0.17) * moon * (0.5 + fog) + col * 0.07, col, open);
	} else {
		col = col * mix(0.34, 1.0, share) + murk * (1.0 - share) * 0.5;
		for (int i = 0; i < 20; i++) {
			float on = clamp(share * 20.0 - float(i), 0.0, 1.0);
			vec2 w = (seat - WINDOWS[i]) * size;
			float shape = smoothstep(0.014, 0.008, abs(w.x)) * smoothstep(0.034, 0.024, abs(w.y) + abs(w.x) * 0.8);
			float halo = exp(-dot(w, w) * 260.0) * 0.20 + exp(-dot(w, w) * 30.0) * 0.035;
			col += vec3(1.0, 0.56, 0.2) * on * (shape * 1.3 + halo) * (0.85 + 0.15 * sin(TIME * (2.0 + float(i) * 0.37) + float(i) * 2.1));
		}
	}

	// Тот, кто стоит в зеркале: снизу его держит туман.
	vec4 who = texture(figure, clamp(UV + tilt * 0.35, vec2(0.002), vec2(0.998)));
	float mist = smoothstep(1.02, 0.78, UV.y + 0.06 * (clouds(m * 2.5 + vec2(TIME * 0.15, 0.0)) - 0.5));
	col = mix(col, who.rgb / max(who.a, 0.01), who.a * seen * mix(0.25, 1.0, mist) * mix(0.45, 1.0, share));

	// Подложка видна только в трещинах.
	col *= 1.0 - 0.85 * hollow;

	// Осколок: скол ловит свет, по старому серебру — пятна, изредка проходит блик.
	// Чем полнее зеркало, тем тише трещины.
	float edge = UV2.x * (1.0 - hollow) * (mode == 0 ? mix(0.35, 1.0, lit) : mix(0.9, 0.3, share));
	float glint = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(slope.x * 9.0 + m.y * 1.7 + UV2.y * 30.0 + TIME * 0.35), 3.0);
	col += vec3(0.34, 0.46, 0.62) * edge * edge * glint * (0.55 + awake);
	float sweep = m.x * 0.8 + m.y * 0.35 + slope.x * 2.0 - fract(TIME * 0.045 + UV2.y * 0.06) * 7.0 + 2.0;
	col += vec3(0.10, 0.13, 0.17) * exp(-sweep * sweep * 9.0) * (1.0 - hollow);
	col *= 1.0 - 0.35 * smoothstep(0.55, 0.8, clouds(m * 13.0)) * (1.0 - hollow);
	col += vec3(0.6, 0.8, 1.0) * flash * (1.0 - hollow);
	ALBEDO = col;
}
