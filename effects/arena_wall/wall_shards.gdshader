// Осколки в стене арены (FogGate): каждый — свой кусок зеркала из листа (tools/fx/shard_sheet.py), висит в дыму на
// своей глубине, покачивается и ловит свет под своим углом. Стена встаёт — осколки поднимаются с земли и занимают
// места; удар в неё или вспышка — вздрагивают; бой кончен — осыпаются.
// INSTANCE_CUSTOM: клетка листа, случайное число, черёд (0 — первый), дальность от лица стены.
shader_type spatial;
// Глубину пишет: иначе камера размывает осколки вместе с далёким фоном. Туман комнаты на них не ложится.
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_always, shadows_disabled;

uniform sampler2D sheet : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform vec2 grid = vec2(8.0, 3.0);
uniform vec3 tint : source_color = vec3(0.5, 0.42, 0.9);
uniform float strength = 0.0;
// 0 — висят, 1 — осыпались.
uniform float fall = 0.0;
uniform float glow = 0.38;
uniform float bright = 1.0;
uniform float reflection = 1.0;
// Кто отражается: место ног в мире и насколько проступил (FogGate выбирает того, кто ближе).
uniform vec3 seen_at = vec3(0.0);
uniform float seen_much = 0.0;

varying flat vec4 own;
varying flat float shown;
varying flat float light;
// Отражение: середина осколка на экране, долей экрана в метре, сколько отражает, сдвиг от качания (м).
varying flat vec4 middle;
varying flat vec2 mirror;

float ease(float t) { return 1.0 - pow(1.0 - t, 3.0); }

mat3 turn(vec3 a) {
	vec3 s = sin(a);
	vec3 c = cos(a);
	return mat3(vec3(c.y, 0.0, -s.y), vec3(0.0, 1.0, 0.0), vec3(s.y, 0.0, c.y))
		* mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c.x, s.x), vec3(0.0, -s.x, c.x))
		* mat3(vec3(c.z, s.z, 0.0), vec3(-s.z, c.z, 0.0), vec3(0.0, 0.0, 1.0));
}

void vertex() {
	own = INSTANCE_CUSTOM;
	float r = own.y;
	float r2 = fract(r * 17.3);
	float r3 = fract(r * 41.7);
	float come = ease(clamp((clamp(strength, 0.0, 1.0) * 1.6 - own.z * 0.6), 0.0, 1.0));
	float hit = max(strength - 1.0, 0.0);
	float go = clamp(fall * 1.7 - (1.0 - own.z) * 0.5 - r3 * 0.2, 0.0, 1.0);
	float t = TIME * mix(0.35, 0.7, r2) + r * 40.0;
	vec3 sway = vec3(sin(t * 0.8) * 0.07, sin(t) * 0.42 + (r3 - 0.5) * 0.5, sin(t * 0.6 + 2.0) * 0.035);
	sway += vec3(r - 0.5, r2 - 0.5, r3 - 0.5) * vec3(1.5, 4.0, 1.8) * ((1.0 - come) + go * 1.4);
	sway += sin(TIME * 47.0 + r * 60.0) * hit * vec3(0.06, 0.22, 0.05);
	VERTEX = turn(sway) * VERTEX;
	vec3 home = MODEL_MATRIX[3].xyz;
	vec3 shift = vec3(0.0, sin(t * 0.7 + 1.0) * 0.05, 0.0);
	// Поднимается с земли; падая, набирает ход и чуть отлетает.
	shift.y -= (1.0 - come) * (home.y - NODE_POSITION_WORLD.y) * 0.8;
	shift.y -= go * go * 7.0;
	shift.x += (r - 0.5) * (go * 1.6 + hit * 0.12);
	shift.z += (r2 - 0.3) * (go * 1.2 + hit * 0.25);
	// Блик: у каждого свой угол, под которым он вспыхивает; камера едет — блики бегут.
	float angle = sway.y * 2.6 + CAMERA_POSITION_WORLD.x * 0.45 + r * 6.283;
	light = pow(max(sin(angle), 0.0), 10.0);
	shown = smoothstep(0.0, 0.25, come) * (1.0 - smoothstep(0.75, 1.0, go));
	vec3 own_at = home + shift;
	vec4 a = PROJECTION_MATRIX * VIEW_MATRIX * vec4(own_at, 1.0);
	vec4 b = PROJECTION_MATRIX * VIEW_MATRIX * vec4(own_at + vec3(1.0, 1.0, 0.0), 1.0);
	middle = vec4(a.xy / a.w, b.xy / b.w - a.xy / a.w) * 0.5 + vec4(0.5, 0.5, 0.0, 0.0);
	float tall = length(MODEL_MATRIX[1].xyz);
	// Мелочь не отражает; зеркало (самый большой) — ясно, прочие крупные — обрывками.
	mirror = vec2(smoothstep(0.8, 1.6, tall) * mix(0.55, 1.0, step(2.4, tall)), sway.y * 0.5 + (tall < 2.4 ? (r - 0.5) * 1.4 : 0.0));
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + shift;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 at = (vec2(mod(own.x, grid.x), floor(own.x / grid.x)) + UV) / grid;
	vec2 cut = texture(sheet, at).rg;
	if (cut.g * shown < 0.5) {
		discard;
	}
	float v = cut.r;
	float hit = max(strength - 1.0, 0.0);
	// Далёкие тонут в дыму: темнее и в его цвете.
	float deep = own.w;
	vec3 glass = mix(vec3(0.72, 0.78, 0.9), tint, 0.35) * pow(v, 2.6);
	vec3 col = mix(glass, tint * pow(v, 1.6) * 0.5, deep * 0.75) * glow;
	col *= bright;
	// Тот, кто ближе к стене, — в крупных осколках: перевёрнут, как в зеркале, осколок качнулся — сдвинулся.
	if (mirror.x * seen_much > 0.01) {
		vec2 from = (SCREEN_UV - middle.xy) / middle.zw;
		vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(seen_at + vec3(mirror.y - from.x * 1.25, 1.15 + from.y * 1.05, 0.0), 1.0);
		vec2 seen_uv = clip.xy / clip.w * 0.5 + 0.5;
		vec2 inside = smoothstep(vec2(0.0), vec2(0.04), seen_uv) * smoothstep(vec2(1.0), vec2(0.96), seen_uv);
		vec3 seen = textureLod(screen, seen_uv, 0.0).rgb;
		// Старое серебро: блёкло, в цвете стены; пятна и сколы не отражают.
		seen = mix(seen, vec3(dot(seen, vec3(0.3, 0.55, 0.15))), 0.35) * mix(vec3(1.0), tint * 1.7, 0.35);
		float much = reflection * mirror.x * seen_much * inside.x * inside.y * smoothstep(0.8, 0.35, v);
		col = mix(col, seen * mix(0.8, 1.1, bright) + col * 0.35, much);
	}
	vec3 pale = mix(tint, vec3(1.0), 0.65);
	col += bright * pale * light * pow(v, 1.5) * (1.0 - deep * 0.8) * 0.42;
	col += mix(tint, pale, v) * hit * v * 0.45;
	ALBEDO = col;
	ALPHA = clamp(shown * 1.5, 0.0, 1.0) * smoothstep(0.5, 0.75, cut.g);
}
