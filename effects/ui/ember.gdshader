shader_type particles;
// Искры костра (§8.12, главное меню): поднимаются с горячим воздухом, их треплет ветер, остывая — темнеют и мельчают.
uniform vec2 area = vec2(1000.0, 60.0);   // откуда летят, полуразмер
uniform float rise = 110.0;               // подъём, пикс/с
uniform float wind = 40.0;                // снос вправо
uniform float swirl = 60.0;               // завихрения
uniform float size = 1.0;
uniform float bright = 3.0;
uniform float fan = 0.0;                  // разлёт в стороны (сноп с ползунка)

float hash(uint n) {
	n = (n ^ 61u) ^ (n >> 16u);
	n *= 9u;
	n = n ^ (n >> 4u);
	n *= 0x27d4eb2du;
	n = n ^ (n >> 15u);
	return float(n) / 4294967295.0;
}

void start() {
	uint seed = NUMBER * 7u + RANDOM_SEED * 13u;
	CUSTOM = vec4(hash(seed), 0.0, hash(seed + 1u), hash(seed + 2u));
	vec2 from = vec2(hash(seed + 3u) * 2.0 - 1.0, hash(seed + 4u) * 2.0 - 1.0) * area;
	TRANSFORM = EMISSION_TRANSFORM;
	TRANSFORM[3].xy += from;
	float angle = (hash(seed + 5u) - 0.5) * 2.6;
	VELOCITY = vec3(sin(angle) * fan, -abs(cos(angle)) * fan - rise * 0.4, 0.0);
	COLOR = vec4(0.0);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	float age = CUSTOM.y;
	float kind = CUSTOM.x;
	vec2 at = TRANSFORM[3].xy;
	float gust = 0.7 + 0.5 * sin(TIME * 0.7 + at.y * 0.002) + 0.3 * sin(TIME * 1.9 + at.x * 0.004);
	vec2 air = vec2(wind * gust, -rise * mix(0.55, 1.5, CUSTOM.z));
	air += swirl * vec2(sin(at.y * 0.013 + TIME * 1.3 + kind * 6.0) + 0.5 * sin(at.y * 0.041 - TIME * 2.1 + kind * 17.0),
		0.55 * cos(at.x * 0.017 + TIME * 1.1 + kind * 9.0) + 0.3 * sin(at.x * 0.05 + TIME * 3.0));
	VELOCITY.xy += (air - VELOCITY.xy) * min(1.0, DELTA * mix(1.4, 3.2, CUSTOM.w));
	float speed = length(VELOCITY.xy);
	vec2 along = speed > 1.0 ? VELOCITY.xy / speed : vec2(0.0, -1.0);
	float fade = smoothstep(0.0, 0.06, age) * (1.0 - smoothstep(0.75, 1.0, age));
	float width = size * mix(0.45, 1.25, kind * kind) * (0.35 + 0.65 * fade);
	TRANSFORM[0].xy = vec2(-along.y, along.x) * width;
	TRANSFORM[1].xy = along * width * (1.0 + speed / 95.0);
	TRANSFORM[2] = vec4(0.0, 0.0, 1.0, 0.0);
	vec3 hot = vec3(1.0, 0.60, 0.22);
	vec3 warm = vec3(1.0, 0.30, 0.06);
	vec3 cold = vec3(0.55, 0.07, 0.01);
	vec3 color = age < 0.45 ? mix(hot, warm, age / 0.45) : mix(warm, cold, (age - 0.45) / 0.55);
	float flicker = 0.62 + 0.38 * sin(TIME * mix(7.0, 19.0, kind) + kind * 40.0) * sin(TIME * 3.1 + kind * 11.0);
	COLOR = vec4(color * bright * flicker * mix(0.5, 1.2, CUSTOM.w), fade);
	if (age >= 1.0) {
		ACTIVE = false;
	}
}
