class_name MenuBackdrop
extends TextureRect
## Фон главного меню (§8.12): пока чёрный, живут только искры. Картину даст выбор автора — она встанет в _build()
## под искры. Рисуется в своём SubViewport с HDR: иначе свечение искр не работает, у игры 2D без HDR.

const SCREEN := Vector2i(1600, 900)

var _port: SubViewport


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_port = SubViewport.new()
	_port.use_hdr_2d = true
	_port.own_world_3d = true
	_port.size_2d_override = SCREEN
	_port.size_2d_override_stretch = true
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_port)
	_build()
	texture = _port.get_texture()
	var look := ShaderMaterial.new()
	look.shader = preload("res://effects/ui/hdr_to_screen.gdshader")
	material = look
	get_window().size_changed.connect(_fit)
	_fit()


## Кадр — в точках экрана, а не в 1600 × 900: искры тонкие, растянутыми они мылятся.
func _fit() -> void:
	var window := Vector2(get_window().size)
	var scale_to := clampf(minf(window.x / SCREEN.x, window.y / SCREEN.y), 0.5, 2.4)
	_port.size = Vector2i(Vector2(SCREEN) * scale_to)


func _build() -> void:
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = SCREEN
	_port.add_child(black)
	var light := Environment.new()
	light.background_mode = Environment.BG_CANVAS
	light.glow_enabled = true
	light.glow_intensity = 0.9
	light.glow_bloom = 0.0
	light.glow_hdr_threshold = 1.0
	light.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var levels: Array[float] = [0.6, 0.8, 1.0, 0.7, 0.35, 0.0, 0.0]
	for i in levels.size():
		light.set_glow_level(i, levels[i])
	var world := WorldEnvironment.new()
	world.environment = light
	_port.add_child(world)
	for layer: GPUParticles2D in [
			MenuKit.embers(260, 0.12, 62.0, 1.3, 13.0, Vector2(1000, 260)),   # дальние, мелкие
			MenuKit.embers(120, 0.21, 118.0, 3.4, 8.5, Vector2(1000, 260))]:  # ближние
		layer.position = Vector2(700, 1000)
		_port.add_child(layer)
