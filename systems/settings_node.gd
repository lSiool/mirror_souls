class_name SettingsNode
extends CanvasLayer
## Живая часть настроек (заводит Settings): яркость поверх кадра, вибрация вместе с тряской камеры и то, на чём
## сейчас играют, — от этого подсказки показывают клавиши или кнопки геймпада.

const BRIGHTNESS := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform float gamma = 1.0;
void fragment() {
	COLOR = vec4(pow(texture(screen, SCREEN_UV).rgb, vec3(gamma)), 1.0);
}
"""
## Крайние положения ползунка яркости: степень для тёмного и светлого конца.
const DARK_GAMMA := 1.5
const LIGHT_GAMMA := 0.65
## Тряска камеры такой силы — вибрация во всю мощь.
const FULL_SHAKE := 0.6
const STICK_NOTICE := 0.5

var _rect: ColorRect


func _ready() -> void:
	name = "Settings"
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shader := Shader.new()
	shader.code = BRIGHTNESS
	_rect = ColorRect.new()
	_rect.material = ShaderMaterial.new()
	(_rect.material as ShaderMaterial).shader = shader
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	show_brightness(Settings.value(&"brightness"))
	Events.camera_shake_requested.connect(_rumble)


## 0…1; середина — картинка как есть, слой не рисуется.
func show_brightness(level: float) -> void:
	if _rect == null:
		return
	_rect.visible = not is_equal_approx(level, 0.5)
	(_rect.material as ShaderMaterial).set_shader_parameter(&"gamma", gamma(level))


static func gamma(level: float) -> float:
	return lerpf(DARK_GAMMA, 1.0, level * 2.0) if level < 0.5 else lerpf(1.0, LIGHT_GAMMA, level * 2.0 - 1.0)


func _input(event: InputEvent) -> void:
	var pad := KeyBindings.pad
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > STICK_NOTICE):
		pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	if pad != KeyBindings.pad:
		KeyBindings.pad = pad
		Events.input_hints_changed.emit()


## Мир тряхнуло — тряхнуло и в руках: слабый мотор откликается раньше, тяжёлый — на сильных ударах.
func _rumble(strength: float, duration: float) -> void:
	var power: float = clampf(strength / FULL_SHAKE, 0.0, 1.0) * Settings.value(&"vibration")
	if KeyBindings.pad and power > 0.0:
		for device in Input.get_connected_joypads():
			Input.start_joy_vibration(device, minf(power * 1.2, 1.0), power * power, maxf(duration, 0.1))
