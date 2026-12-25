shader_type spatial;
// Тряпка в руках жителя (NpcModel): место каждой точки в каждом кадре — из текстуры (точка — столбец, кадр — строка;
// tools/characters/glassblower/bake_rag.gd). Точка сетки SIDE × SIDE — в UV2.
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D frames : filter_nearest, repeat_disable;
uniform float frame = 0.0;
/** 0 — вся в кулаке, 1 — расправлена. */
uniform float grow : hint_range(0.0, 1.0) = 1.0;
uniform vec3 color : source_color = vec3(0.72, 0.64, 0.5);
const int SIDE = 15;

vec3 at(ivec2 cell) {
	cell = clamp(cell, ivec2(0), ivec2(SIDE - 1));
	int column = cell.x * SIDE + cell.y;
	int last = textureSize(frames, 0).y - 1;
	int row = clamp(int(frame), 0, last);
	return mix(texelFetch(frames, ivec2(column, row), 0).xyz, texelFetch(frames, ivec2(column, min(row + 1, last)), 0).xyz, fract(frame));
}

void vertex() {
	ivec2 cell = ivec2(round(UV2 * float(SIDE - 1)));
	vec3 fist = at(ivec2(SIDE / 2));
	VERTEX = mix(fist, at(cell), grow);
	vec3 a = at(cell + ivec2(1, 0)) - at(cell - ivec2(1, 0));
	vec3 b = at(cell + ivec2(0, 1)) - at(cell - ivec2(0, 1));
	NORMAL = normalize(cross(a, b) + vec3(0.0, 1e-6, 0.0));
}

void fragment() {
	// редкое плетение и потёртые края
	vec2 weave = sin(UV2 * 380.0);
	vec2 edge = smoothstep(vec2(0.0), vec2(0.08), min(UV2, 1.0 - UV2));
	ALBEDO = color * (0.92 + 0.06 * weave.x * weave.y) * mix(0.75, 1.0, min(edge.x, edge.y));
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	NORMAL = dot(NORMAL, VIEW) < 0.0 ? -NORMAL : NORMAL;
}
