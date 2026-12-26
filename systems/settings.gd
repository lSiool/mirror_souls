class_name Settings
## Настройки игрока (§8.12, главное меню и пауза → «Настройки»): звук, экран, управление, игра. Хранятся отдельно
## от сохранения игры — «Новая игра» их не сбрасывает. Меняются сразу и сразу пишутся. По умолчанию всё — как было
## до настроек: громкость и качество картинки сами по себе не меняются.
## Тесты и снимки (сохранение выключено) идут в песочнице: файл автора не читают и не пишут, окно не трогают.

const PATH := "user://settings.cfg"
const VOLUME_STEP := 0.05

enum WindowMode { WINDOW, BORDERLESS, FULLSCREEN }
enum Quality { LOW, MEDIUM, HIGH, MAX }

## Настройка → [раздел файла, ключ, по умолчанию].
const FIELDS := {
	&"volume": ["audio", "volume", 1.0],
	&"music": ["audio", "music", 1.0],
	&"world": ["audio", "world", 1.0],
	&"ambience": ["audio", "ambience", 1.0],
	&"voice": ["audio", "voice", 1.0],
	&"ui": ["audio", "ui", 1.0],
	&"window": ["screen", "window", WindowMode.WINDOW],
	&"resolution": ["screen", "resolution", Vector2i.ZERO],
	&"quality": ["screen", "quality", Quality.HIGH],
	&"vsync": ["screen", "vsync", true],
	&"fps": ["screen", "fps", 0],
	&"brightness": ["screen", "brightness", 0.5],
	&"vibration": ["input", "vibration", 1.0],
	&"deadzone": ["input", "deadzone", 0.3],
	&"shake": ["game", "shake", 1.0],
	&"text": ["game", "text", 0],
	&"hints": ["game", "hints", true],
}
const LEVELS := {&"music": AudioBuses.MUSIC, &"world": AudioBuses.WORLD, &"ambience": RoomAmbience.BUS,
	&"voice": AudioBuses.VOICE, &"ui": AudioBuses.UI}
## Разрешение: ноль — «Авто» (в окне 1600 × 900, на весь экран — как у экрана).
const RESOLUTIONS: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(2560, 1440), Vector2i(3840, 2160)]
const FPS_LIMITS: Array[int] = [0, 30, 60, 90, 120, 144, 165, 240]
const TEXT_SCALES: Array[float] = [1.0, 1.2, 1.4]
## Качество: сглаживание, карта теней солнца и ламп, мягкость теней, размытие дали. HIGH — как в project.godot.
const QUALITY := {
	Quality.LOW: [Viewport.MSAA_DISABLED, 1024, RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.DOF_BLUR_QUALITY_VERY_LOW],
	Quality.MEDIUM: [Viewport.MSAA_2X, 2048, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.DOF_BLUR_QUALITY_VERY_LOW],
	Quality.HIGH: [],
	Quality.MAX: [Viewport.MSAA_8X, 8192, RenderingServer.SHADOW_QUALITY_SOFT_HIGH, RenderingServer.DOF_BLUR_QUALITY_HIGH],
}

static var values := {}
static var sandbox := false
## Файл песочницы: пусто — ничего не писать (наборы идут рядом и не должны делить файл).
static var sandbox_path := ""
## Общая громкость 0…1.
static var volume: float:
	get:
		return value(&"volume")
static var _loaded := false
static var _node: SettingsNode
## Что из экрана уже применено: окно не дёргается, пока его не меняли.
static var _shown := {}


static func path() -> String:
	return sandbox_path if sandbox else PATH


static func value(id: StringName) -> Variant:
	return values.get(id, FIELDS[id][2])


## Прочитать файл (один раз) и применить всё. Зовёт RoomManager при запуске; test — песочница, решается первым запуском.
static func apply(test := false) -> void:
	AudioBuses.ensure()
	if not _loaded:
		_loaded = true
		sandbox = test
		KeyBindings.install_menu_keys()
		if not sandbox:
			read()
	if not is_instance_valid(_node):
		_node = SettingsNode.new()
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_node)
	for id: StringName in FIELDS:
		_apply_one(id)


## Прочитать файл настроек. Чужой тип или число за пределами — значение по умолчанию.
static func read() -> void:
	values.clear()
	var file := ConfigFile.new()
	if file.load(path()) != OK:
		KeyBindings.reset()
		return
	for id: StringName in FIELDS:
		var field: Array = FIELDS[id]
		values[id] = _sane(id, file.get_value(field[0], field[1], field[2]))
	var keys := {}
	if file.has_section("keys"):
		for action in file.get_section_keys("keys"):
			keys[StringName(action)] = file.get_value("keys", action)
	KeyBindings.restore(keys)


static func write() -> void:
	if path() == "":
		return
	var file := ConfigFile.new()
	for id: StringName in FIELDS:
		file.set_value(FIELDS[id][0], FIELDS[id][1], value(id))
	var keys := KeyBindings.changed()
	for action: StringName in keys:
		file.set_value("keys", action, keys[action])
	file.save(path())


static func set_value(id: StringName, to: Variant) -> void:
	to = _sane(id, to)
	if value(id) == to:
		return
	values[id] = to
	_apply_one(id)
	write()


static func set_volume(to: float) -> void:
	set_value(&"volume", to)


## Вернуть настройки раздела (или всех) к началу; у «Управления» — и клавиши.
static func reset(ids: Array, keys := false) -> void:
	for id: StringName in ids:
		values[id] = FIELDS[id][2]
		_apply_one(id)
	if keys:
		KeyBindings.reset()
		Events.input_hints_changed.emit()
	write()


static func _sane(id: StringName, to: Variant) -> Variant:
	var usual: Variant = FIELDS[id][2]
	if usual is float:
		if not (to is float or to is int):
			return usual
		return clampf(snappedf(float(to), 0.01), 0.1, 0.7) if id == &"deadzone" else clampf(snappedf(float(to), 0.01), 0.0, 1.0)
	if typeof(to) != typeof(usual):
		return usual
	match id:
		&"window": return to if to in WindowMode.values() else usual
		&"quality": return to if to in Quality.values() else usual
		&"resolution": return to if to in RESOLUTIONS else usual
		&"fps": return to if to in FPS_LIMITS else usual
		&"text": return clampi(to, 0, TEXT_SCALES.size() - 1)
	return to


# ---------------------------------------------------------------- Применить

static func _apply_one(id: StringName) -> void:
	match id:
		&"volume":
			AudioBuses.set_level(&"Master", value(id))
		&"music", &"world", &"ambience", &"voice", &"ui":
			AudioBuses.set_level(LEVELS[id], value(id))
		&"window", &"resolution":
			_apply_window()
		&"quality":
			_apply_quality()
		&"vsync":
			if _changed(id):
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value(id) else DisplayServer.VSYNC_DISABLED)
		&"fps":
			if _changed(id):
				Engine.max_fps = value(id)
		&"brightness":
			if is_instance_valid(_node):
				_node.show_brightness(value(id))
		&"deadzone":
			for action in KeyBindings.STICK:
				InputMap.action_set_deadzone(action, value(id))
		&"text", &"hints":
			Events.input_hints_changed.emit()


## Менялось ли с прошлого раза; первый раз сравнивает с тем, как игра идёт без настроек.
static func _changed(id: StringName) -> bool:
	if not can_touch_screen() or _shown.get(id, FIELDS[id][2]) == value(id):
		return false
	_shown[id] = value(id)
	return true


## Окно и экран — только у настоящей игры: не в тестах, не без экрана и не внутри редактора Godot.
static func can_touch_screen() -> bool:
	return not sandbox and DisplayServer.get_name() != "headless" and not Engine.is_embedded_in_editor()


static func screen_size() -> Vector2i:
	return DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())


## Разрешения не больше экрана.
static func resolutions() -> Array[Vector2i]:
	var limit := screen_size()
	var result: Array[Vector2i] = []
	for size in RESOLUTIONS:
		if size == Vector2i.ZERO or size == value(&"resolution") or limit.x <= 0 or (size.x <= limit.x and size.y <= limit.y):
			result.append(size)
	return result


## В окне разрешение — размер окна; на весь экран — чёткость мира: интерфейс остаётся в разрешении экрана.
static func _apply_window() -> void:
	var mode_changed := _changed(&"window")
	var size_changed := _changed(&"resolution")
	if not mode_changed and not size_changed:
		return
	var mode: WindowMode = value(&"window")
	var size: Vector2i = value(&"resolution")
	var root := (Engine.get_main_loop() as SceneTree).root
	match mode:
		WindowMode.WINDOW:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			if size == Vector2i.ZERO:
				size = Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),
					ProjectSettings.get_setting("display/window/size/viewport_height"))
			DisplayServer.window_set_size(size)
			var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			DisplayServer.window_set_position(screen.position + (screen.size - size).max(Vector2i.ZERO) / 2)
			root.scaling_3d_scale = 1.0
		WindowMode.BORDERLESS, WindowMode.FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if mode == WindowMode.BORDERLESS
				else DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			var full := screen_size().y
			root.scaling_3d_scale = clampf(float(size.y) / full, 0.25, 1.0) if size != Vector2i.ZERO and full > 0 else 1.0
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if root.scaling_3d_scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR


static func _apply_quality() -> void:
	if not _changed(&"quality"):
		return
	var level: Array = QUALITY[value(&"quality")]
	if level.is_empty():
		level = [ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d"),
			ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size"),
			ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"),
			ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_bokeh_quality")]
	var root := (Engine.get_main_loop() as SceneTree).root
	root.msaa_3d = level[0]
	RenderingServer.directional_shadow_atlas_set_size(level[1], true)
	root.positional_shadow_atlas_size = level[1]
	RenderingServer.directional_soft_shadow_filter_set_quality(level[2])
	RenderingServer.positional_soft_shadow_filter_set_quality(level[2])
	RenderingServer.camera_attributes_set_dof_blur_quality(level[3], false)


## Во сколько раз крупнее реплики, подсказки и надписи в игре.
static func text_scale() -> float:
	return TEXT_SCALES[value(&"text")]


static func text_size(size: int) -> int:
	return roundi(size * text_scale())
