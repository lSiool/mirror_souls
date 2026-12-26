shader_type spatial;
render_mode unshaded, shadows_disabled;

// Стекло зеркала правды (§8.14): почти всегда — старое тёмное зеркало с настоящим отражением (TruthMirror),
// изредка — окно в потустороннее: отражение тонет во мгле, и в ней проносится душа.

uniform sampler2D reflection : source_color, filter_linear, repeat_disable;
uniform sampler2D soul : filter_linear_mipmap, repeat_disable;
// Размер стекла, м.
uniform vec2 size = vec2(0.6, 1.78);
// 0 — зеркало, 1 — мгла вместо отражения.
uniform float beyond = 0.0;
// Душа: центр от середины стекла (м, вниз — плюс), куда летит (1 — вправо), наклон, видимость.
uniform vec2 soul_at = vec2(9.0);
uniform float soul_way = 1.0;
uniform float soul_tilt = 0.0;
uniform float soul_seen = 0.0;
uniform float soul_length = 0.62;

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
	vec2 m = (UV - 0.5) * size;
	// Старое стекло: лёгкая волна, потемневшее серебро, пятна у краёв.
	vec2 wave = vec2(noise(m * 9.0), noise(m * 9.0 + 31.0)) - 0.5;
	vec2 look = vec2(1.0 - UV.x, UV.y) + wave * (0.012 + 0.05 * beyond);
	vec3 mirror = texture(reflection, look).rgb * vec3(0.62, 0.66, 0.7) + vec3(0.006, 0.008, 0.011);
	vec2 edge = min(UV, 1.0 - UV) * size;
	float worn = clouds(m * 22.0) - smoothstep(0.0, 0.16, min(edge.x, edge.y)) * 0.42;
	mirror *= 1.0 - 0.75 * smoothstep(0.32, 0.55, worn);

	// Мгла за стеклом — с глубиной: ближний и дальний слой едут по-разному, когда идёт камера.
	vec3 ray = at - eye;
	vec2 slope = vec2(ray.x, -ray.y) / max(-ray.z, 0.05);
	float far = clouds((m + slope * 1.6) * 1.7 + vec2(TIME * 0.09, TIME * 0.03));
	float near = clouds((m + slope * 0.4) * 3.1 - vec2(TIME * 0.16, 0.0));
	vec3 mist = vec3(0.004, 0.007, 0.012) + vec3(0.022, 0.034, 0.052) * smoothstep(0.35, 0.8, far) + vec3(0.008, 0.012, 0.018) * smoothstep(0.4, 0.8, near);

	vec2 q = m - soul_at;
	q = mat2(vec2(cos(soul_tilt), -sin(soul_tilt)), vec2(sin(soul_tilt), cos(soul_tilt))) * q;
	q.x *= soul_way;
	q = q / (soul_length * vec2(1.0, 0.684)) + 0.5;
	// саван полощется к хвосту, след чуть смазан
	q.y += sin(q.x * 9.0 + TIME * 8.0) * 0.035 * (1.0 - q.x);
	float ghost = 0.0;
	for (int i = 0; i < 4; i++) {
		ghost += texture(soul, q + vec2(float(i) * 0.025, 0.0)).r * 0.25;
	}
	mist += vec3(0.34, 0.45, 0.58) * ghost * soul_seen * (0.6 + 0.4 * near);

	ALBEDO = mix(mirror, mist, beyond);
}
