shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
// Осколок Главного Зеркала: сквозь него видно землю со сдвигом, а в отражении — не это небо, а рассвет, которого здесь нет.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float power = 1.0;
varying vec3 face;
varying vec3 at;
varying vec2 place;

void vertex() {
	face = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	place = VERTEX.xy / 0.3;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 to = normalize(at - CAMERA_POSITION_WORLD);
	// стекло старое: волна в толще
	vec3 n = normalize(face + 0.05 * (texture(noise, at.xy * 0.9).rgb - 0.5));
	vec3 r = reflect(to, n);
	float facing = clamp(-dot(to, n), 0.0, 1.0);
	float mirror = 0.10 + 0.90 * pow(1.0 - facing, 3.0);
	// чужое небо: узкая полоса рассвета, выше — холодная синева; в стекле видна не вся, а бликом
	float cloud = texture(noise, r.xz / (abs(r.y) + 0.35) * 0.16 + vec2(TIME * 0.002, 0.0)).r;
	vec3 dawn = mix(vec3(1.0, 0.42, 0.14), vec3(0.95, 0.72, 0.52), smoothstep(-0.05, 0.12, r.y));
	vec3 sky = mix(dawn, vec3(0.16, 0.34, 0.52), smoothstep(0.08, 0.5, r.y)) * mix(0.15, 1.3, smoothstep(0.35, 0.7, cloud));
	// блик — косая полоса поперёк осколка, остальное стекло тёмное и прозрачное
	float slant = fract(dot(place, vec2(0.8, 0.45)) * 1.4 + dot(face.xz, vec2(1.7, 0.9)) + CAMERA_POSITION_WORLD.x * 0.8);
	float gleam = smoothstep(0.42, 0.56, slant) * smoothstep(0.80, 0.62, slant);
	vec3 vn = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 behind = textureLod(screen, SCREEN_UV - vn.xy * 0.045, 0.6).rgb;
	float bevel = UV.x;
	ALBEDO = vec3(0.0);
	METALLIC = 0.0;
	ROUGHNESS = 0.05;
	SPECULAR = 0.8;
	vec3 body = behind * vec3(0.60, 0.76, 0.80) + vec3(0.004, 0.010, 0.013);
	EMISSION = body * (1.0 - 0.5 * mirror) + sky * power * (gleam * (0.10 + 0.5 * mirror) + 0.05 * mirror)
			+ mix(vec3(0.42, 0.62, 0.70), dawn, 0.35) * power * bevel * (0.10 + 0.55 * gleam);
}
