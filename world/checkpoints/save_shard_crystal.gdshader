shader_type spatial;
// Кристалл осколка Главного Зеркала (§8.4): мутное холодное стекло с сетью трещин.
// Трещины — края ячеек Вороного в пространстве модели (не плывут, когда кристалл вращается).
// glow 0 — спит (трещины тёмные), 1 — горит (трещины и кромка светятся голубым).

uniform float glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 glass_color : source_color = vec3(0.3, 0.33, 0.36);
uniform vec3 lit_color : source_color = vec3(0.6, 0.72, 0.8);
uniform vec3 crack_color : source_color = vec3(0.45, 0.92, 1.0);
uniform float crack_scale = 6.5;
uniform float crack_width = 0.035;
uniform float crack_energy = 2.2;

varying vec3 local_pos;

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

// Расстояние до границы ячеек: F2 − F1.
float cell_edge(vec3 p) {
	vec3 cell = floor(p);
	vec3 local = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 o = vec3(float(x), float(y), float(z));
				vec3 d = o + hash3(cell + o) - local;
				float dist = dot(d, d);
				if (dist < f1) {
					f2 = f1;
					f1 = dist;
				} else if (dist < f2) {
					f2 = dist;
				}
			}
		}
	}
	return sqrt(f2) - sqrt(f1);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	// Крупные трещины вытянуты вдоль кристалла, мелкие — сетка между ними.
	vec3 p = local_pos * vec3(1.0, 0.55, 1.0) * crack_scale;
	float big = 1.0 - smoothstep(crack_width * 0.4, crack_width, cell_edge(p));
	float small = 1.0 - smoothstep(crack_width * 0.25, crack_width * 0.6, cell_edge(local_pos * crack_scale * 2.3 + 7.0));
	float crack = max(big, small * 0.55);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 base = mix(glass_color, lit_color, glow);
	// Спящий кристалл: трещины — тёмные прожилки; горящий — светятся изнутри.
	ALBEDO = mix(base, base * 0.35, crack * (1.0 - glow));
	METALLIC = 0.2;
	ROUGHNESS = mix(0.3, 0.12, glow);
	SPECULAR = mix(0.5, 0.8, glow);
	EMISSION = crack_color * crack * glow * crack_energy
		+ crack_color * (fresnel * 0.6 + 0.05) * glow;
}
