shader_type spatial;
// Пьедестал осколка (§8.4): текстура с TRELLIS.2, в ней руны и вода в чаше — голубые.
// Голубое в текстуре — маска: у спящего осколка руны тёмные (резьба по камню), у горящего светятся.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform bool has_normal = false;
uniform bool has_orm = false;
uniform float glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 rune_color : source_color = vec3(0.4, 0.9, 1.0);
uniform float rune_energy = 3.5;
uniform float desaturate : hint_range(0.0, 1.0) = 0.7;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	// Голубизна: синий и зелёный заметно выше красного, и пиксель не тёмный.
	float cyan = (min(c.g, c.b) - c.r) * 4.0;
	float bright = max(c.g, c.b);
	float mask = clamp(smoothstep(0.08, 0.5, cyan) * smoothstep(0.18, 0.5, bright), 0.0, 1.0);
	float grey = dot(c, vec3(0.3, 0.5, 0.2));
	// Голубой отсвет на концепте нарисован прямо в текстуре — камень и кости возвращаем к серому,
	// свет даёт сам осколок (OmniLight).
	vec3 neutral = vec3(grey * 1.05, grey, grey * 0.95);
	vec3 stone = vec3(grey * 0.55, grey * 0.56, grey * 0.6);
	ALBEDO = mix(mix(c, neutral, desaturate), stone, mask * (1.0 - glow * 0.6));
	if (has_orm) {
		vec3 orm = texture(orm_tex, UV).rgb;
		AO = orm.r;
		ROUGHNESS = max(orm.g, 0.6);
	} else {
		ROUGHNESS = 0.85;
	}
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	EMISSION = rune_color * mask * glow * rune_energy * (0.5 + bright);
}
