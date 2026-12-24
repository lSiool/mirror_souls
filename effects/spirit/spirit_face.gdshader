// Лицо духа Кузнеца (§6.3): тёмный череп под рваным капюшоном, злые провалы глаз с углём внутри, рот открывается
// в крике (scream 0…1).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_premul_alpha, shadows_disabled, fog_disabled;

uniform float scream = 0.0;
uniform float fade = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0, -2.0);
	float n = noise(p * 5.0 + vec2(0.0, -TIME * 2.5));
	// Капюшон: шире черепа, острый сверху, края рвутся вверх.
	vec2 c = p - vec2(0.0, 0.04);
	float cowl_wide = 0.66 * (1.0 - smoothstep(0.1, 0.95, c.y) * 0.75);
	float cowl = 1.0 - smoothstep(0.7, 1.0, length(vec2(c.x / cowl_wide, c.y / 0.86)) + (n - 0.4) * 0.45);
	// Череп: широкий лоб, скулы, узкая челюсть опускается с криком.
	float drop = scream * 0.2;
	float wide = mix(0.4, 0.2, smoothstep(0.0, -0.62 - drop, p.y));
	float d = length(vec2(p.x / wide, (p.y + 0.06 + drop * 0.5) / (0.56 + drop * 0.6)));
	float skull = 1.0 - smoothstep(0.75, 1.0, d);
	// Глаза злые: внутренние углы ниже внешних.
	float ax = abs(p.x) - 0.17;
	vec2 e = vec2(ax, p.y - 0.06 - ax * 0.75);
	float socket = 1.0 - smoothstep(0.65, 1.0, length(e / vec2(0.16, 0.12)));
	float ember = 1.0 - smoothstep(0.0, 1.0, length(e / vec2(0.055, 0.04)));
	float halo = 1.0 - smoothstep(0.0, 1.0, length(e / vec2(0.2, 0.16)));
	float nose = 1.0 - smoothstep(0.5, 1.0, length((p + vec2(0.0, 0.13)) / vec2(0.045, 0.075)));
	// Рот — рваная щель с зубами, в крике — провал.
	vec2 m = vec2(p.x, p.y + 0.36 + drop * 0.7);
	float tall = 0.05 + scream * 0.24;
	float teeth = abs(fract(p.x * 13.0) - 0.5) * 0.07;
	float mouth = 1.0 - smoothstep(0.75, 1.0, length(m / vec2(0.13 + scream * 0.03, tall - teeth)));
	float cheek = 1.0 - smoothstep(0.2, 1.0, length(vec2(abs(p.x) - 0.27, p.y + 0.24) / vec2(0.1, 0.17)));
	float hollow = clamp(max(max(socket, mouth), nose) + cheek * 0.55, 0.0, 1.0);
	vec3 cloth = mix(vec3(0.012, 0.004, 0.04), vec3(0.14, 0.05, 0.38), n * smoothstep(0.3, 1.0, length(c)));
	vec3 bone = mix(vec3(0.035, 0.012, 0.12), vec3(0.3, 0.2, 0.55), smoothstep(1.0, 0.1, d) * (0.5 + n * 0.5) + max(p.y, 0.0) * 0.1);
	bone = mix(bone, vec3(0.012, 0.0, 0.035), hollow);
	vec3 color = mix(cloth, bone, skull);
	color += vec3(0.3, 0.05, 0.8) * halo * halo * 0.35 + vec3(1.0, 0.8, 1.0) * ember * 3.0;
	// Углы квадрата не видны никогда.
	float alpha = max(cowl * 0.92, skull) * (1.0 - smoothstep(0.86, 1.0, length(p))) * fade;
	ALBEDO = color * alpha;
	ALPHA = alpha;
}
