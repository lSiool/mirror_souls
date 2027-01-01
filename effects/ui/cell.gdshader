shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// Подсветка выбранного пункта (§8.12, автор 2026-12-31). Без зеркала — «Угли»: вино, медь и янтарь, хлопья золы, искры.
// С зеркалом — «Угли в зеркале»: слева стекло треснуло, и в осколках видно чужое место, справа — те же угли.
// Ведёт CellGlow: размеры, сколько пункт выбран и нажат, какое место, где удар.
uniform vec2 room = vec2(100.0);        // пункт, пикс
uniform float pad = 26.0;               // запас вокруг него под свечение и искры
uniform float hover = 9.0;              // с, как выбран
uniform float press = -1.0;             // с, как нажат; меньше нуля — не нажат
uniform float seed = 0.0;
uniform float mirror : hint_range(0.0, 1.0) = 0.0;
uniform float chip = 0.0;               // удар у левого края: −1 внизу, 0 посередине, 1 вверху
uniform float row = 0.0;                // 1 — строка списка: полоса гаснет к правому краю; 0 — ячейка
uniform float open_top = 0.0;           // 1 — без верхней границы: огонь тает кверху
uniform float strength = 1.0;
uniform sampler2D place : source_color, filter_linear_mipmap, repeat_disable;

float h1(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 h2(vec2 p) {
	return vec2(h1(p), h1(p + 17.7));
}

float ss(float a, float b, float x) {
	x = clamp((x - a) / (b - a), 0.0, 1.0);
	return x * x * (3.0 - 2.0 * x);
}

float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) {
		s += a * n2(p);
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 3.1;
		a *= 0.5;
	}
	return s;
}

vec2 corner(vec2 k, float n) {
	k.x = mod(k.x, n);
	return h2(k + seed) * vec2(0.80, 0.94) + vec2(0.1, 0.03);
}

// Трещины от точки удара — длинные осколки лучами и дугами: xy — номер осколка, z — расстояние до трещины.
vec3 web(vec2 p, float n) {
	float r = length(p);
	vec2 x = vec2((atan(p.y, p.x) / TAU + 0.5) * n, log(r * 2.4 + 0.16) * n / 15.0);
	vec2 at = floor(x);
	vec2 f = fract(x);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 q = g + corner(at + g, n) - f;
			float d = dot(q, q);
			if (d < md) {
				md = d;
				mr = q;
				mg = g;
			}
		}
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 q = g + corner(at + g, n) - f;
			if (dot(mr - q, mr - q) > 1e-5) {
				md = min(md, dot(0.5 * (mr + q), normalize(q - mr)));
			}
		}
	}
	vec2 id = at + mg;
	id.x = mod(id.x, n);
	return vec3(id, md * (r + 0.05) * 8.0 / n);
}

vec3 ember(float e) {
	vec3 c = mix(vec3(0.028, 0.009, 0.014), vec3(0.150, 0.022, 0.030), ss(0.0, 0.34, e));
	c = mix(c, vec3(0.43, 0.105, 0.040), ss(0.30, 0.60, e));
	c = mix(c, vec3(0.83, 0.40, 0.140), ss(0.58, 0.92, e));
	return mix(c, vec3(1.0, 0.82, 0.52), ss(0.95, 1.30, e));
}

float motes(vec2 c, vec2 b, float count) {
	float s = 0.0;
	for (int i = 0; i < 16; i++) {
		float f = float(i);
		if (f >= count) {
			break;
		}
		float a = h1(vec2(f, seed + 3.0));
		float life = 2.2 + 2.6 * h1(vec2(f, 9.0));
		float turn = floor(TIME / life + a);
		float t = fract(TIME / life + a);
		vec2 q = vec2((h1(vec2(f, turn)) * 2.0 - 1.0) * b.x * 0.95 + sin(t * 6.0 + f) * 0.09, -b.y + t * (2.0 * b.y + 0.55));
		float z = 0.010 + 0.018 * h1(vec2(f, 5.0));
		vec2 v = c - q;
		v.y *= 0.55;
		s += ss(z * 2.4, 0.0, length(v)) * ss(0.0, 0.12, t) * ss(1.0, 0.45, t) * (0.6 + 0.4 * sin(TIME * 9.0 + f * 7.0));
	}
	return s;
}

void fragment() {
	vec2 at = UV * (room + 2.0 * pad) - pad;
	float u = min(room.x, room.y) * 0.5;
	vec2 c = (at - room * 0.5) / u;
	c.y = -c.y;
	vec2 b = room * 0.5 / u;
	vec2 w = abs(c) - b;
	float d = length(max(w, vec2(0.0))) + min(max(w.x, w.y), 0.0);
	float rr = length(c / b);
	float soft = 1.0 - row;                                     // у ячейки край дымный, у строки — ровный
	float on = ss(0.0, 0.35, hover);
	float near = ss(pad / u, pad / u * 0.25, d);                 // свечение гаснет раньше, чем кончится запас

	// Угли.
	float burn = d + 0.085 * (fbm(c * 3.2 + vec2(0.0, -TIME * 0.25) + seed) - 0.5) + 0.03 * (n2(c * 13.0) - 0.5);
	vec2 wp = vec2(fbm(c * 1.5 + vec2(seed, -TIME * 0.22)), fbm(c * 1.5 + vec2(4.0, TIME * 0.13)));
	float heat = fbm(c * vec2(1.7, 1.25) + wp * 1.5 + vec2(0.0, -TIME * 0.42));
	float vein = pow(1.0 - abs(2.0 * fbm(c * 2.6 + wp * 1.3 + 7.0) - 1.0), 14.0);
	float ash = ss(0.50, 0.72, fbm(c * 5.5 + wp * 2.0 + vec2(0.0, -TIME * 0.18)));
	float bottom = ss(b.y * 1.05, -b.y, c.y);
	float e = 0.12 + 0.46 * bottom * bottom + 0.85 * (heat - 0.44) + 0.24 * (1.0 - 0.8 * soft) * exp(-abs(burn) * 9.0) + vein * 0.22 * bottom;
	e *= 1.0 - 0.45 * ash;
	e *= mix(0.62, 1.0, ss(0.1, 0.95, mix(rr, abs(c.y), row)));
	float smoke = (fbm(c * 2.6 + vec2(seed, -TIME * 0.16)) - 0.5) * 0.34;
	float haze = ss(0.10, -0.26, d + smoke);
	float run = pow(0.5 + 0.5 * cos(atan(c.y, c.x) - TIME * 0.9), 10.0);
	// Верхняя граница: огонь тает кверху, линии там нет.
	float rise = mix(1.0, ss(b.y * 0.98, -b.y * 0.45, c.y + smoke * 0.8), open_top);

	vec3 col;
	float al;
	if (mirror < 0.5) {
		float body = mix(ss(0.015, -0.035, burn), haze, soft) * rise;
		col = ember(e) * body;
		col += vec3(0.95, 0.58, 0.26) * exp(-abs(burn + 0.02) * 30.0) * (0.22 + 0.75 * run) * (1.0 - 0.85 * soft) * rise;
		al = body * 0.96;
		float g = exp(-max(burn, 0.0) * 5.0) * (1.0 - body) * rise * near;
		col += vec3(0.55, 0.15, 0.05) * g * 0.34;
		al = max(al, g * 0.30);
		float m = motes(c, b, 16.0);
		col += vec3(1.0, 0.6, 0.22) * m;
		al = max(al, m * 0.8);
	} else {
		// Удар всегда у левого края: внизу, посередине или вверху.
		vec2 hit = vec2(-b.x + mix(0.16, 0.55, row), chip * 0.62 * b.y);
		vec2 from = c - hit;
		vec3 shard = web(from, 11.0);
		vec2 off = h2(shard.xy + seed) - 0.5;
		float far = length(from / vec2(mix(1.5, 7.5, row), mix(1.9, 3.2, row)));
		float crack_width = ss(1.25, 0.10, far);
		float wave = sin(rr * 13.0 - hover * 11.0) * exp(-hover * 1.9) * exp(-rr * 0.7);
		vec2 uv = c / b * 0.5;
		uv.y *= mix(1.0, b.y / b.x * 2.0, row);
		uv = uv * mix(0.80, 0.9, row) + 0.5 + off * 0.13 * crack_width + normalize(c + 1e-4) * wave * 0.05
			+ vec2(sin(TIME * 0.31 + seed), cos(TIME * 0.23)) * 0.025 + (vec2(n2(c * 2.0 + TIME * 0.4), n2(c * 2.0 - TIME * 0.35)) - 0.5) * 0.022;
		uv = clamp(vec2(uv.x, 1.0 - uv.y), 0.01, 0.99);
		float split = 0.0010 + 0.0022 * crack_width;
		vec3 seen = vec3(texture(place, uv + vec2(split, 0.0)).r, texture(place, uv).g, texture(place, uv - vec2(split, 0.0)).b);
		vec3 glass = mix(vec3(dot(seen, vec3(0.3, 0.55, 0.15))), seen, 0.92) * vec3(0.94, 1.02, 1.14) * 1.25;
		glass *= mix(0.62, 1.05, ss(0.05, 1.05, rr)) * mix(1.0, 0.72, row);
		glass *= 0.72 + 0.6 * h1(shard.xy + 2.0);
		glass += vec3(0.02, 0.035, 0.055);
		float sweep = mod(TIME + seed, 5.0) * 1.6 - 3.2;
		glass += vec3(0.55, 0.72, 0.9) * ss(0.30, 0.0, abs((c.x / b.x + c.y / b.y * 0.55) - sweep + off.x * 0.35)) * 0.20;
		float crack = ss(0.020, 0.0, shard.z) * crack_width * (0.35 + 0.65 * h1(shard.xy + 8.0));
		float shown = ss(length(from) * 0.4 - 0.35, length(from) * 0.4, hover * 3.2);
		// Стекло — слева, угли — справа: граница идёт по осколкам.
		float inside = ss(1.02, 0.62, far + 0.30 * off.x) * shown;
		col = mix(ember(e * 0.98), glass * vec3(1.06, 0.97, 0.92), inside * 0.94);
		col += mix(vec3(1.0, 0.58, 0.24), vec3(0.8, 0.9, 1.0), inside * 0.8) * crack * 0.62;
		float body = mix(ss(1.0 / u, -1.0 / u, d + 0.012 * (n2(c * 6.0 + seed) - 0.5)), ss(0.10, -0.24, d + smoke), soft) * rise;
		float line = exp(-abs(d + 0.02) * 34.0) * (1.0 - 0.85 * soft) * rise;
		col *= body;
		al = body * 0.97;
		col += mix(vec3(1.0, 0.66, 0.3), vec3(0.75, 0.9, 1.0), inside) * line * (0.24 + 0.85 * run);
		al = max(al, line * 0.7);
		float g = exp(-max(d, 0.0) * 5.0) * (1.0 - body) * rise * near;
		col += vec3(0.62, 0.17, 0.05) * g * 0.40;
		al = max(al, g * 0.28);
		float m = motes(c, b, 11.0) * ss(-0.9, 0.1, c.x / b.x);
		col += vec3(1.0, 0.62, 0.26) * m;
		al = max(al, m * 0.7);
	}
	if (press >= 0.0) {
		col += col * exp(-press * 6.0) * 1.1;
		if (mirror > 0.5) {
			// Нажали — трещины бегут от места удара дальше.
			vec3 more = web(c, 13.0);
			float front = ss(press * 9.0 - rr * 1.4 + 0.25, press * 9.0 - rr * 1.4, 0.0);
			col += vec3(1.0, 0.95, 0.86) * ss(0.035, 0.0, more.z) * front * exp(-press * 4.0) * 1.2 * step(d, 0.0);
		}
	}
	// Строка: слева начинается сразу, вправо — тает.
	float side = mix(1.0, ss(-1.0, -0.94, c.x / b.x) * ss(1.0, 0.1, c.x / b.x), row);
	float gain = on * side * strength;
	// COLOR на входе — прозрачность окна вокруг: оно проявляется и гаснет, угли — вместе с ним.
	COLOR = vec4(col * gain, clamp(al * gain, 0.0, 1.0)) * COLOR.a;
}
