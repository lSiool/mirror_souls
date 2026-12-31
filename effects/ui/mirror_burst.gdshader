shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// Открыли страницу из паузы или главного меню (§8.12): от нажатого пункта по экрану катится волна осколков — в них
// мелькает чужое место — и осыпается; чем дальше от пункта, тем бледнее. Новая страница уже под ней: волна никого не ждёт. Ведёт CellGlow.burst().
uniform vec2 screen = vec2(1600.0, 900.0);
uniform vec2 centre = vec2(0.0);
uniform float age = 0.0;                // с
uniform float seed = 0.0;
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

vec2 corner(vec2 k, float n) {
	k.x = mod(k.x, n);
	return h2(k + seed) * vec2(0.80, 0.94) + vec2(0.1, 0.03);
}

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

void fragment() {
	vec2 c = (UV * screen - centre) / screen.y;
	c.y = -c.y;
	vec3 shard = web(c * 1.6, 23.0);
	// Осколок живёт сам по себе: волна дошла до его середины — вспыхнул, потом осыпается к середине.
	float at = max((exp((shard.y + 0.5) * 15.0 / 23.0) - 0.16) / 2.4 / 1.6, 0.0);
	float odd = h1(shard.xy + 4.0);
	float local = age * 5.2 - at - 0.12 * odd;
	float alive = ss(0.0, 0.10, local);
	float gone = clamp((local - 0.35 - 0.2 * odd) * 1.9, 0.0, 1.0);
	float edge = gone * (0.03 + at * 0.42);
	float live = alive * step(edge, shard.z + 0.0001) * ss(1.0, 0.35, gone) * ss(1.25, 0.15, at);
	vec2 uv = 0.5 + (UV - 0.5) * (0.92 - 0.25 * age) + (h2(shard.xy) - 0.5) * (0.05 + 0.10 * gone);
	vec3 seen = texture(place, clamp(uv, 0.01, 0.99)).rgb * vec3(0.95, 1.03, 1.15) * (0.55 + 0.5 * odd);
	float crack = ss(0.0055 + 0.005 * at, 0.0, shard.z - edge);
	vec3 col = seen + vec3(0.8, 0.92, 1.0) * (crack * 0.42 + exp(-abs(local) * 7.0) * 0.30);
	COLOR = vec4(col * live, live);
}
