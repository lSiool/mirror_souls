class_name MenuBackdrop
extends TextureRect
## Фон главного меню (§8.12): 3D-сцена MenuScene и искры поверх. Сцена большая — грузится в потоке: меню открывается
## сразу на чёрном, с искрами, и сцена проступает, когда готова. Искры рисуются в своём SubViewport с HDR: иначе их
## свечение не работает, у игры 2D без HDR.

## Сцена на экране целиком.
signal shown

const SCREEN := Vector2i(1600, 900)
const FADE := 1.6

var scene: MenuScene
var _port: SubViewport
var _stage: SubViewport
var _picture: TextureRect
var _waiting := PackedStringArray()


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
	set_process(false)
	# Без экрана (тесты) рисовать нечего.
	if DisplayServer.get_name() != "headless":
		_waiting = MenuScene.files()
		for file in _waiting:
			ResourceLoader.load_threaded_request(file, "", true)
		set_process(true)


func _process(_delta: float) -> void:
	if _stage:
		# Графику меняют тут же, в настройках поверх меню.
		var root := get_tree().root
		if _stage.msaa_3d != root.msaa_3d or _stage.scaling_3d_scale != root.scaling_3d_scale:
			_fit()
		return
	for file in _waiting:
		if ResourceLoader.load_threaded_get_status(file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	_raise()


## Ушли из меню, пока сцена грузится: поток надо дождаться, иначе выход из игры в этот миг роняет её.
func _exit_tree() -> void:
	if not _stage:
		for file in _waiting:
			ResourceLoader.load_threaded_get(file)
	_waiting.clear()


## Всё загружено: поставить сцену и вывести её из темноты.
func _raise() -> void:
	var kept: Array[Resource] = []
	for file in _waiting:
		kept.append(ResourceLoader.load_threaded_get(file))
	if kept.has(null):
		push_warning("Фон меню не загрузился — остаётся чёрный")
		set_process(false)
		_waiting.clear()
		return
	_stage = SubViewport.new()
	_stage.own_world_3d = true
	_stage.use_debanding = true
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_stage)
	_fit()
	scene = MenuScene.new()
	_stage.add_child(scene)
	_picture.texture = _stage.get_texture()
	# Первые кадры собирают шейдеры и дёргаются — их не видно.
	for i in 4:
		await get_tree().process_frame
	var tween := create_tween()
	tween.tween_property(_picture, "modulate:a", 1.0, FADE).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(shown.emit)


## Кадр — в точках экрана, а не в 1600 × 900: искры тонкие, растянутыми они мылятся. Сглаживание и доля разрешения
## у сцены — те же, что у игры в настройках графики.
func _fit() -> void:
	var window := Vector2(get_window().size)
	var scale_to := clampf(minf(window.x / SCREEN.x, window.y / SCREEN.y), 0.5, 2.4)
	_port.size = Vector2i(Vector2(SCREEN) * scale_to)
	if _stage:
		var root := get_tree().root
		_stage.size = _port.size
		_stage.msaa_3d = root.msaa_3d
		_stage.scaling_3d_mode = root.scaling_3d_mode
		_stage.scaling_3d_scale = root.scaling_3d_scale


func _build() -> void:
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = SCREEN
	_port.add_child(black)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.size = SCREEN
	_picture.modulate.a = 0.0
	_port.add_child(_picture)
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
			MenuKit.embers(110, 0.12, 62.0, 1.2, 13.0, Vector2(1000, 260)),   # дальние, мелкие
			MenuKit.embers(40, 0.2, 114.0, 2.8, 8.5, Vector2(1000, 260))]:  # ближние
		layer.position = Vector2(700, 1000)
		_port.add_child(layer)
