shader_type fog;

// Туман по полу: стелется, клубится и тает кверху. Объём — FogVolume, цвет даёт свет комнаты.

uniform float thickness = 0.22;
uniform vec3 tint : source_color = vec3(0.62, 0.7, 0.85);
uniform float speed = 0.12;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fog() {
	vec3 p = WORLD_POSITION * vec3(0.55, 1.1, 0.7) + vec3(TIME * speed, 0.0, TIME * speed * 0.3);
	float n = noise(p) * 0.6 + noise(p * 2.3 + 4.0) * 0.4;
	float h = UVW.y;
	float side = smoothstep(0.0, 0.12, UVW.x) * smoothstep(1.0, 0.88, UVW.x);
	DENSITY = thickness * side * pow(1.0 - h, 2.5) * smoothstep(0.3, 0.75, n);
	ALBEDO = tint;
}
