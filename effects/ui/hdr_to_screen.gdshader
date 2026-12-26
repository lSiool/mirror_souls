shader_type canvas_item;
// Кадр SubViewport с use_hdr_2d — линейный; на экран — в sRGB, с шумом в полступени против полос на тёмном.
float grain(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 c = clamp(texture(TEXTURE, UV).rgb, 0.0, 1.0);
	c = mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
	COLOR = vec4(c + (grain(FRAGCOORD.xy + fract(TIME) * 61.0) - 0.5) / 255.0, COLOR.a);
}
