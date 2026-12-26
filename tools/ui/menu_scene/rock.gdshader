shader_type spatial;
// Скала без развёртки: шум с трёх сторон. Верх светлее и пыльнее, щели темнее.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 dark : source_color = vec3(0.05, 0.046, 0.05);
uniform vec3 light : source_color = vec3(0.165, 0.155, 0.155);
uniform vec3 top : source_color = vec3(0.105, 0.10, 0.08);
uniform float tile = 0.35;
uniform float depth = 1.1;
uniform float shine = 0.12;
varying vec3 at;
varying vec3 face;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = pow(abs(face), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = at * tile;
	float g = texture(grain, p.zy).r * w.x + texture(grain, p.xz).r * w.y + texture(grain, p.xy).r * w.z;
	float fine = texture(grain, p.zy * 4.3).r * w.x + texture(grain, p.xz * 4.3).r * w.y + texture(grain, p.xy * 4.3).r * w.z;
	vec3 nx = texture(bumps, p.zy * 1.7).xyz * 2.0 - 1.0;
	vec3 ny = texture(bumps, p.xz * 1.7).xyz * 2.0 - 1.0;
	vec3 nz = texture(bumps, p.xy * 1.7).xyz * 2.0 - 1.0;
	vec3 n = normalize(face + depth * (vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float tone = smoothstep(0.25, 0.8, g * 0.65 + fine * 0.35);
	vec3 c = mix(dark, light, tone);
	ALBEDO = mix(c, top * (0.5 + fine), smoothstep(0.62, 0.95, n.y) * 0.7);
	ROUGHNESS = mix(0.72, 0.95, fine);
	SPECULAR = shine;
	AO = mix(0.35, 1.0, smoothstep(0.15, 0.5, g));
}
