shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, alpha_to_coverage;
// Ткань из посчитанной заранее симуляции (build_cloth.py): точка — столбец, кадр — строка. Ход — по кругу.
uniform sampler2D frames : filter_nearest, repeat_disable;
uniform ivec2 grid = ivec2(40, 52);
uniform float fps = 15.0;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 color : source_color = vec3(0.1, 0.085, 0.08);
uniform vec3 trim : source_color = vec3(0.1, 0.085, 0.08);
uniform vec3 through : source_color = vec3(0.0);
/** Рваный край: сколько снизу и с боков, доля ткани. */
uniform float torn = 0.16;
uniform float torn_side = 0.0;
uniform vec2 weave = vec2(150.0, 190.0);
uniform float emblem = 0.0;
/** Складки: насколько темнеет ложбина и светлеет гребень. */
uniform float folds = 0.0;
varying float fold;

vec3 at(ivec2 cell, int row) {
	cell = clamp(cell, ivec2(0), grid - 1);
	return texelFetch(frames, ivec2(cell.y * grid.x + cell.x, row), 0).xyz;
}

// Между кадрами — кривая Катмулла — Рома: кадров вдвое меньше, а рывков нет.
vec3 moment(ivec2 cell, ivec4 rows, vec4 w) {
	return at(cell, rows.x) * w.x + at(cell, rows.y) * w.y + at(cell, rows.z) * w.z + at(cell, rows.w) * w.w;
}

void vertex() {
	ivec2 cell = ivec2(round(UV2 * vec2(grid - 1)));
	int count = textureSize(frames, 0).y;
	float f = mod(TIME * fps, float(count));
	int now = int(f);
	ivec4 rows = ivec4((now + count - 1) % count, now, (now + 1) % count, (now + 2) % count);
	float k = fract(f);
	vec4 w = 0.5 * vec4(-k + 2.0 * k * k - k * k * k, 2.0 - 5.0 * k * k + 3.0 * k * k * k, k + 4.0 * k * k - 3.0 * k * k * k, -k * k + k * k * k);
	VERTEX = moment(cell, rows, w);
	vec3 u = moment(cell + ivec2(1, 0), rows, w) - moment(cell - ivec2(1, 0), rows, w);
	vec3 v = moment(cell + ivec2(0, 1), rows, w) - moment(cell - ivec2(0, 1), rows, w);
	NORMAL = normalize(cross(v, u) + vec3(0.0, 1e-6, 0.0));
	vec3 l = moment(cell - ivec2(2, 0), rows, w);
	vec3 r = moment(cell + ivec2(2, 0), rows, w);
	fold = dot(NORMAL, VERTEX - 0.5 * (l + r)) / max(distance(l, r), 0.01) * step(2.0, float(cell.x)) * step(float(cell.x), float(grid.x - 3));
	TANGENT = normalize(u);
	BINORMAL = normalize(v);
}

void fragment() {
	vec2 p = UV2;
	float big = texture(grain, p * vec2(1.3, 0.35)).r;
	float mid = texture(grain, p * vec2(5.0, 1.1)).r;
	float fine = texture(grain, p * vec2(17.0, 7.0)).r;
	// нити свисают: рвётся длинными полосами
	float hem = 1.0 - torn * (0.15 + 1.5 * pow(mid, 1.6) + 0.5 * big);
	float side = torn_side * (0.1 + 1.2 * texture(grain, p.yy * vec2(3.0, 0.7) + 0.3).r);
	float hole = smoothstep(0.78, 0.80, texture(grain, p * vec2(3.1, 2.3) + 0.4).r) * smoothstep(0.5, 0.9, p.y);
	float inside = min((hem - p.y) * 30.0, min((p.x - side * p.y) * 40.0, (1.0 - side * p.y - p.x) * 40.0) + step(torn_side, 0.0));
	ALPHA = clamp(min(inside, 1.0 - hole * step(0.001, torn)) + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = p * vec2(700.0, 1400.0);
	float thread = sin(p.x * weave.x * TAU) * sin(p.y * weave.y * TAU);
	vec3 c = mix(color, trim, smoothstep(0.05, 0.035, min(p.x, 1.0 - p.x)));
	// знак: треснувшее зеркало, выцвел — круг с провалами, трещины из точки не в центре
	vec2 e = (p - vec2(0.5, 0.36)) * vec2(1.0, 1.65);
	float ring = smoothstep(0.011, 0.005, abs(length(e) - 0.27)) + smoothstep(0.005, 0.002, abs(length(e) - 0.235));
	ring *= smoothstep(0.36, 0.46, texture(grain, e * 0.9 + 0.2).r);
	vec2 hub = e - vec2(0.055, -0.045);
	float crack = 0.0;
	float turns[7] = {0.3, 1.05, 1.62, 2.75, 3.7, 4.35, 5.5};
	for (int i = 0; i < 7; i++) {
		vec2 dir = vec2(cos(turns[i]), sin(turns[i]));
		float along = dot(hub, dir);
		float off = dot(hub, vec2(-dir.y, dir.x)) + 0.018 * sin(along * 38.0 + float(i) * 2.0);
		crack = max(crack, smoothstep(0.0055, 0.0015, abs(off)) * step(0.0, along));
	}
	ring = max(ring, crack * step(length(e), 0.27));
	c = mix(c, trim * 1.3, clamp(ring, 0.0, 1.0) * emblem * (0.25 + 0.6 * smoothstep(0.35, 0.6, fine)));
	ALBEDO = c * (0.55 + 0.75 * mix(big, fine, 0.5)) * (0.93 + 0.07 * thread) * mix(1.0, 0.6, smoothstep(hem - 0.18, hem, p.y));
	float ridge = fold * (dot(NORMAL, VIEW) < 0.0 ? -1.0 : 1.0);
	ALBEDO *= clamp(1.0 + folds * ridge, 0.35, 1.7);
	ROUGHNESS = 0.94;
	SPECULAR = 0.15;
	BACKLIGHT = through * (0.5 + big);
	NORMAL = dot(NORMAL, VIEW) < 0.0 ? -NORMAL : NORMAL;
}
