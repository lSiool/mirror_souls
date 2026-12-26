shader_type spatial;
render_mode unshaded, cull_disabled;
// Окно с огнём внутри: переплёт, ярче к низу — там очаг или свеча; у каждого дома свой накал, огонь чуть дышит.
uniform vec3 color : source_color = vec3(1.0, 0.52, 0.17);
uniform float power = 5.0;
varying float own;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	own = fract(sin(dot(at.xz, vec2(12.9898, 78.233))) * 437.58);
}

void fragment() {
	vec2 cell = abs(fract(UV * vec2(2.0, 3.0)) - 0.5);
	vec2 line = fwidth(UV * vec2(2.0, 3.0));
	float bars = smoothstep(0.5, 0.5 - max(0.10, line.x), cell.x) * smoothstep(0.5, 0.5 - max(0.10, line.y), cell.y);
	float hearth = mix(0.45, 1.35, smoothstep(1.1, 0.0, distance(UV, vec2(0.35 + 0.3 * own, 0.95))));
	float breath = 0.92 + 0.08 * sin(TIME * (1.7 + own * 2.0) + own * 40.0) * sin(TIME * 5.3 + own * 11.0);
	vec3 c = mix(color * vec3(0.8, 0.5, 0.35), color, hearth);
	ALBEDO = c * power * hearth * breath * mix(0.45, 1.15, own) * mix(0.10, 1.0, bars);
}
