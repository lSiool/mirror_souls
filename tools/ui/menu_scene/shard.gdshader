shader_type spatial;
render_mode cull_disabled;
// Осколок: зеркалит не это небо, а другое — рассвет, которого здесь нет.
uniform float power = 1.0;
uniform float edge = 0.0;
uniform float metal = 0.85;
uniform float rough = 0.08;
uniform vec3 body : source_color = vec3(0.05, 0.06, 0.09);
varying vec3 face;
varying vec3 at;

void vertex() {
	face = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 to = normalize(at - CAMERA_POSITION_WORLD);
	vec3 r = reflect(to, normalize(face));
	float h = r.y * 0.5 + 0.5;
	vec3 other = mix(vec3(0.9, 0.42, 0.2), vec3(0.95, 0.78, 0.55), smoothstep(0.35, 0.55, h));
	other = mix(other, vec3(0.25, 0.5, 0.75), smoothstep(0.55, 0.95, h));
	// в плоской грани — кусок неба с облаками, а не ровный цвет
	float drift = sin(dot(at, vec3(9.0, 23.0, 7.0)) + r.x * 6.0) * 0.5 + 0.5;
	drift *= sin(dot(at, vec3(31.0, 11.0, 19.0)) + r.z * 4.0 + TIME * 0.15) * 0.5 + 0.5;
	other *= mix(0.12, 1.5, drift * drift);
	float glance = pow(clamp(1.0 + dot(to, normalize(face)), 0.0, 1.0), 2.0);
	float sway = 0.75 + 0.25 * sin(TIME * 0.5 + at.x * 3.0 + at.z * 2.0);
	ALBEDO = body;
	METALLIC = metal;
	ROUGHNESS = rough;
	// скол по краю ловит свет, середина почти прозрачна темнотой
	EMISSION = other * power * sway * (0.10 + 1.1 * glance) + vec3(0.75, 0.85, 1.0) * edge * smoothstep(0.93, 1.0, UV.x);
}
