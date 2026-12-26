extends "res://tests/suite_base.gd"
## Настройки и меню (§8.12): громкость по шинам, файл настроек, клавиши, экран настроек с клавиатуры, мыши и
## геймпада, главное меню, титры. Всё — в песочнице: файл автора не читается и не пишется.

const CREDITS_MANIFEST := "res://audio/_source/manifest.csv"


func _init() -> void:
	time_limit = 120.0


func body() -> void:
	check(Settings.sandbox and Settings.path() == "", "тесты не читают и не пишут настройки автора")
	Settings.sandbox_path = "user://settings_suite_%d.cfg" % OS.get_process_id()
	await sound()
	files()
	await keys()
	await screen_in_pause()
	await rebinding()
	await game_section()
	await start_menu()
	Settings.reset(Settings.FIELDS.keys(), true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.sandbox_path))


func sound() -> void:
	print("== Звук: шины и громкость")
	for bus: StringName in [&"Master", AudioBuses.MUSIC, AudioBuses.WORLD, RoomAmbience.BUS, AudioBuses.VOICE, AudioBuses.UI]:
		check(is_zero_approx(bus_db(bus)), "%s по умолчанию без изменений — 0 дБ" % bus)
	Settings.set_value(&"music", 0.5)
	check(is_equal_approx(bus_db(AudioBuses.MUSIC), linear_to_db(0.5)) and is_zero_approx(bus_db(AudioBuses.WORLD)),
		"музыка тише, остальное — как было")
	Settings.set_value(&"voice", 0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioBuses.VOICE)), "ноль — тишина")
	Settings.reset(SettingsScreen.SECTION_FIELDS[SettingsScreen.Section.SOUND])
	check(is_zero_approx(bus_db(AudioBuses.MUSIC)) and not AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioBuses.VOICE)),
		"раздел вернулся к началу")
	var hit := Sfx.play(&"sword_hit", player.global_position)
	check(hit != null and hit.bus == AudioBuses.WORLD, "удар — «Бой и мир»")
	var voice := Sfx.play(&"beast_roar", player.global_position)
	check(voice != null and voice.bus == AudioBuses.VOICE, "рёв — «Голоса»")
	for event in Sfx.VOICES:
		check(Sfx.EVENTS.has(event), "голос %s есть в списке звуков" % event)
	var stray: Array[String] = []
	for type: String in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for node in main.find_children("*", type, true, false):
			if node.get("bus") == &"Master":
				stray.append(str(node.get_path()))
	check(stray.is_empty(), "мимо ползунков ничего не звучит: %s" % [stray])
	await frames(2)


func files() -> void:
	print("== Файл настроек")
	Settings.set_value(&"music", 0.35)
	Settings.set_value(&"quality", Settings.Quality.LOW)
	Settings.set_value(&"resolution", Vector2i(1920, 1080))
	Settings.set_value(&"hints", false)
	KeyBindings.bind(&"jump", KeyBindings.Slot.KEY, key_event(KEY_Z))
	Settings.write()
	Settings.values.clear()
	KeyBindings.reset()
	Settings.read()
	check(is_equal_approx(Settings.value(&"music"), 0.35) and Settings.value(&"quality") == Settings.Quality.LOW
		and Settings.value(&"resolution") == Vector2i(1920, 1080) and Settings.value(&"hints") == false, "записано и прочитано")
	check(KeyBindings.changed().keys() == [&"jump"] and KeyBindings.hint(&"jump") == "Z", "клавиша — тоже, и только она")
	var file := ConfigFile.new()
	file.set_value("audio", "volume", "громко")
	file.set_value("audio", "music", 7.0)
	file.set_value("screen", "quality", 99)
	file.set_value("screen", "resolution", Vector2i(3, 3))
	file.set_value("game", "text", -4)
	file.set_value("keys", "jump", ["key:нет", "", "pad:0"])
	file.set_value("keys", "roll", "мусор")
	file.save(Settings.path())
	Settings.read()
	check(Settings.volume == 1.0 and Settings.value(&"music") == 1.0 and Settings.value(&"quality") == Settings.Quality.HIGH
		and Settings.value(&"resolution") == Vector2i.ZERO and Settings.value(&"text") == 0, "мусор в файле — значения по умолчанию")
	check(KeyBindings.changed().is_empty(), "мусор в клавишах — раскладка по умолчанию")
	# Файл прежней версии: там была только громкость.
	file = ConfigFile.new()
	file.set_value("audio", "volume", 0.4)
	file.save(Settings.path())
	Settings.read()
	check(is_equal_approx(Settings.volume, 0.4) and Settings.value(&"vsync") == true, "прежний файл с одной громкостью читается")
	Settings.reset(Settings.FIELDS.keys(), true)


func keys() -> void:
	print("== Клавиши")
	for action in KeyBindings.ACTIONS:
		check(InputMap.has_action(action) and KeyBindings.NAMES.has(action) and InputMap.action_get_events(action).size() > 0,
			"у «%s» есть имя и клавиша" % action)
	check(KeyBindings.bind(&"jump", KeyBindings.Slot.KEY, key_event(KEY_Z)) == &"", "прыжок — на свободную Z")
	check(await jumps_by(KEY_Z), "по Z герой прыгает")
	await seconds(1.2)
	check(not await jumps_by(KEY_SPACE), "по пробелу — уже нет")
	check(KeyBindings.bind(&"jump", KeyBindings.Slot.KEY, key_event(KEY_J)) == &"attack", "занятая J отобрана у удара")
	check(KeyBindings.hint(&"jump") == "J" and KeyBindings.hint(&"attack") == "Z", "они поменялись местами")
	check(KeyBindings.clean(key_event(KEY_ESCAPE)) == null and KeyBindings.clean(key_event(KEY_F4)) == null, "Esc и отладочные клавиши не отдаются")
	check(not KeyBindings.fits(KeyBindings.Slot.PAD, key_event(KEY_Q)), "клавиша в место геймпада не встаёт")
	check(KeyBindings.clear(&"attack", KeyBindings.Slot.KEY_2) and not KeyBindings.clear(&"attack", KeyBindings.Slot.KEY),
		"вторую клавишу убрать можно, последнюю — нет")
	KeyBindings.reset()
	check(KeyBindings.changed().is_empty() and KeyBindings.hint(&"jump") == "Пробел", "всё как в начале")


func screen_in_pause() -> void:
	print("== Настройки в паузе: клавиатура и геймпад")
	await pause_key()
	var menu := rooms.level_menu
	check(menu.is_open and menu.pause_panel.visible, "пауза открыта")
	menu.pause_panel.tabs[4].grab_focus()
	await key(KEY_E)
	var screen := menu.settings
	check(screen.visible and menu.is_open and player.in_menu, "E открывает «Настройки»")
	check(not menu.pause_panel.visible and not menu._margin.visible, "под ними пусто: только мир")
	await key(KEY_LEFT)
	check(is_equal_approx(Settings.volume, 0.95), "стрелка влево — тише на 5 (%.2f)" % Settings.volume)
	await key(KEY_D)
	check(is_equal_approx(Settings.volume, 1.0), "D — громче")
	await key(KEY_S)
	await key(KEY_A)
	check(is_equal_approx(Settings.value(&"music"), 0.95), "S — следующая строка, A — тише")
	await key(KEY_TAB)
	check(screen.section == SettingsScreen.Section.SCREEN, "Tab — следующий раздел")
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(screen.section == SettingsScreen.Section.SOUND and KeyBindings.pad, "LB — прежний, подсказки — геймпада")
	await pad(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(Settings.volume, 0.95), "крестовина влево — тише")
	await stick(JOY_AXIS_LEFT_X, -1.0)
	check(is_equal_approx(Settings.volume, 0.90), "стик толкнули один раз — один шаг (%.2f)" % Settings.volume)
	await pad(JOY_BUTTON_Y)
	check(is_equal_approx(Settings.volume, 0.90) and screen.note.text.contains("Ещё раз"), "«по умолчанию» сначала спрашивает")
	await pad(JOY_BUTTON_Y)
	check(Settings.volume == 1.0 and Settings.value(&"music") == 1.0, "второй раз — раздел как в начале")
	await click_slider(screen.rows()[2] as SettingsScreen.SliderRow, 0.25)
	check(is_equal_approx(Settings.value(&"world"), 0.25), "мышью — щелчок по дорожке (%.2f)" % Settings.value(&"world"))
	Settings.reset(SettingsScreen.SECTION_FIELDS[SettingsScreen.Section.SOUND])
	await pad(JOY_BUTTON_B)
	check(not screen.visible and menu.pause_panel.visible and menu.is_open, "B — назад в паузу")
	player.stamina = player.stats.max_stamina
	await pad(JOY_BUTTON_B)
	check(not menu.is_open and not player.in_menu, "B ещё раз — меню закрыто")
	await seconds(0.15)
	check(player.state == Player.State.MOVE, "и герой не кувыркнулся от той же кнопки")
	await pause_key()
	menu.show_page(LevelMenu.Page.SETTINGS)
	menu.close()
	check(not menu.is_open and not screen.visible and not player.in_menu, "меню закрылось само (герой погиб) — настройки тоже")
	await pause_key()
	menu.show_page(LevelMenu.Page.SETTINGS)
	await key(KEY_ESCAPE)
	check(menu.is_open and menu.pause_panel.visible and not screen.visible, "Esc — в паузу, а не в игру")
	await key(KEY_ESCAPE)
	check(not menu.is_open, "Esc ещё раз — в игру")


func rebinding() -> void:
	print("== Переназначить клавишу на экране")
	await pause_key()
	var menu := rooms.level_menu
	menu.show_page(LevelMenu.Page.SETTINGS)
	var screen := menu.settings
	screen.show_section(SettingsScreen.Section.CONTROLS)
	var row := bind_row(screen, &"interact")
	row.cells[KeyBindings.Slot.KEY].grab_focus()
	await key(KEY_ENTER)
	check(screen.waiting == row.cells[0], "Enter на месте — ждёт клавишу")
	await key(KEY_ESCAPE)
	check(screen.waiting == null and screen.visible and KeyBindings.hint(&"interact") == "E", "Esc — оставить как было, экран открыт")
	await key(KEY_ENTER)
	await pad(JOY_BUTTON_X)
	check(screen.waiting != null, "кнопка геймпада в место клавиши не идёт")
	await key(KEY_K)
	check(screen.waiting == null and row.cells[0].text == "K" and bind_row(screen, &"block").cells[0].text == "E",
		"K — взаимодействие, блок получил E")
	Events.interact_prompt_changed.emit("Поговорить")
	check(rooms.hud.prompt_label.text == "[K]  Поговорить", "подсказка в игре — с новой клавишей")
	row.cells[KeyBindings.Slot.PAD].grab_focus()
	await pad(JOY_BUTTON_A)
	await stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	check(row.cells[2].text == "RT" and bind_row(screen, &"quick_hold").cells[2].text == "Y", "курок геймпада тоже назначается")
	await key(KEY_R)
	await key(KEY_R)
	check(KeyBindings.changed().is_empty() and row.cells[0].text == "E", "R дважды — раскладка по умолчанию")
	Events.interact_prompt_changed.emit("")
	menu.close()


func game_section() -> void:
	print("== Игра: тряска, текст, подсказки")
	var rig := rooms.camera_rig
	Settings.set_value(&"shake", 0.5)
	await seconds(0.6)
	Events.camera_shake_requested.emit(0.4, 0.1)
	check(is_equal_approx(rig._shake_strength, 0.2), "тряска вполсилы (%.2f)" % rig._shake_strength)
	await seconds(0.3)
	Settings.set_value(&"shake", 0.0)
	Events.camera_shake_requested.emit(0.4, 0.1)
	check(is_zero_approx(rig._shake_strength), "ноль — камера стоит")
	var usual := rooms.hud.prompt_label.get_theme_font_size("font_size")
	Settings.set_value(&"text", 1)
	check(rooms.hud.prompt_label.get_theme_font_size("font_size") == roundi(usual * 1.2), "крупный текст подсказок")
	var controls := rooms.hud.get_node(^"Controls") as Label
	check(controls.visible and controls.text.contains("прыжок"), "строки с клавишами видны")
	Settings.set_value(&"hints", false)
	check(not controls.visible, "и выключаются")
	rooms.hud.show_gameplay(false)
	rooms.hud.show_gameplay(true)
	check(not controls.visible, "после меню сами не возвращаются")
	check(is_equal_approx(SettingsNode.gamma(0.5), 1.0) and SettingsNode.gamma(0.0) > 1.0 and SettingsNode.gamma(1.0) < 1.0, "яркость: середина — как есть")
	Settings.reset(Settings.FIELDS.keys())


func start_menu() -> void:
	print("== Главное меню и титры")
	var menu := StartMenu.new()
	menu.info = {"room": &"chapel_yard", "age": 17.25, "seconds": 11520.0}
	var picked: Array[bool] = []
	menu.chosen.connect(func(resume: bool) -> void: picked.append(resume))
	rooms.hud.add_child(menu)
	await frames(2)
	check(menu.buttons.map(func(b: Button) -> String: return b.text) == ["Продолжить", "Новая игра", "Настройки", "Титры", "Выйти из игры"],
		"пять пунктов")
	check(StartMenu.info_line(menu.info) == "Двор часовни · 17 лет · 3 ч 12 мин", "что в сохранении: %s" % StartMenu.info_line(menu.info))
	check(StartMenu.info_line({}) == "" and StartMenu.info_line({"room": &"chapel_yard", "age": 16.0, "seconds": 5.0}) == "Двор часовни · 16 лет",
		"без сохранения строки нет, меньше минуты — без времени")
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	check(menu.settings.visible and not menu._front.visible, "с геймпада — вниз, вниз, A: настройки")
	await pad(JOY_BUTTON_B)
	check(not menu.settings.visible and menu.buttons[2].has_focus(), "B — назад, на том же пункте")
	await key(KEY_S)
	await key(KEY_E)
	check(menu.credits.visible, "S, E — титры")
	var shown := "\n".join(menu.credits.list.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	var file := FileAccess.open(CREDITS_MANIFEST, FileAccess.READ)
	var missing: Array[String] = []
	var head := file.get_csv_line()
	while not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() < head.size() or not line[head.find("license")].begins_with("CC-BY"):
			continue
		var author := line[head.find("author")].get_slice(" (Freesound)", 0)
		if not shown.contains(author) and not missing.has(author):
			missing.append(author)
	check(missing.is_empty(), "все авторы CC BY названы (нет: %s) — python tools/ui/build_credits.py" % [missing])
	await key(KEY_ESCAPE)
	check(not menu.credits.visible and menu.buttons[3].has_focus(), "Esc — назад")
	check(picked.is_empty(), "игра сама не началась")
	menu.buttons[0].grab_focus()
	await key(KEY_ENTER)
	check(picked == [true], "Enter — продолжить")
	menu.queue_free()
	await frames(2)


# ---------------------------------------------------------------- Ввод

func bus_db(bus: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))


func bind_row(screen: SettingsScreen, action: StringName) -> SettingsScreen.BindRow:
	for row in screen.rows():
		if row is SettingsScreen.BindRow and row.action == action:
			return row
	return null


func key_event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	return event


## Нажать и отпустить настоящую клавишу — тем же путём, что и у игрока.
func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := key_event(code)
		event.pressed = down
		await _send(event)


func pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		await _send(event)


## Стик или курок: толкнули (движение приходит несколькими событиями) и отпустили.
func stick(axis: JoyAxis, to: float) -> void:
	for value: float in [to * 0.7, to * 0.9, to, 0.0]:
		var event := InputEventJoypadMotion.new()
		event.axis = axis
		event.axis_value = value
		await _send(event)


func click_slider(row: SettingsScreen.SliderRow, share: float) -> void:
	var track := SettingsScreen.SliderRow.TRACK
	var at := row.global_position + Vector2(track.position.x + track.size.x * share, track.get_center().y)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = get_viewport().get_final_transform() * at
		event.global_position = event.position
		await _send(event)


## Оторвался ли герой от земли за полсекунды после клавиши.
func jumps_by(code: Key) -> bool:
	await key(code)
	for i in 30:
		if not player.is_on_floor():
			return true
		await get_tree().physics_frame
	return false


## Событие — и дать ему дойти: меню живут по кадрам отрисовки, герой — по физике.
func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	await get_tree().physics_frame
	await frames(2)
