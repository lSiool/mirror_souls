shader_type sky;
// Сумеречное небо меню: тяжёлые облака идут над долиной, просвет — за замком.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 moon = vec3(0.2, 0.2, -1.0);
uniform vec3 deep : source_color = vec3(0.112, 0.115, 0.150);
uniform vec3 low : source_color = vec3(0.40, 0.395, 0.455);
uniform vec3 shine : source_color = vec3(0.98, 0.92, 0.88);

float clouds(vec2 p, float t) {
	float n = texture(noise, p * 0.045 + vec2(t * 0.0016, 0.0)).r * 0.52;
	n += texture(noise, p * 0.11 + vec2(t * 0.0031, t * 0.0008)).r * 0.27;
	n += texture(noise, p * 0.27 + vec2(t * 0.005, -t * 0.0012)).r * 0.14;
	n += texture(noise, p * 0.63 + vec2(t * 0.008, 0.0)).r * 0.07;
	return n;
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec2 p = d.xz / (up + 0.16);
	float n = clouds(p, TIME);
	// свет сверху облака: разница плотности к луне
	vec2 m = moon.xz / (moon.y + 0.16);
	float lit = clamp((n - clouds(p + normalize(m - p + 1e-4) * 0.35, TIME)) * 5.0, -0.6, 1.0);
	float cover = smoothstep(0.34, 0.66, n);
	float near = max(dot(d, normalize(moon)), 0.0);
	float halo = pow(near, 26.0) * 0.55 + pow(near, 140.0) * 1.1;
	vec3 base = mix(low, deep, smoothstep(0.0, 0.42, up));
	vec3 thick = base * mix(1.0, 0.30, cover) * (1.0 + 0.55 * lit);
	COLOR = thick + shine * halo * mix(1.25, 0.16, cover) * (1.0 + lit);
}
