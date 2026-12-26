extends "res://tests/suite_base.gd"
## Настройки и главное меню (§8.12) — только важное: файл настроек переживает мусор, ни один звук не идёт мимо
## ползунков, без клавиши не остаться, меню слушаются клавиатуры и геймпада, авторы CC BY названы. Всё — в песочнице:
## файл автора не читается и не пишется.

const CREDITS_MANIFEST := "res://audio/_source/manifest.csv"


func _init() -> void:
	time_limit = 60.0


func body() -> void:
	check(Settings.sandbox and Settings.path() == "", "тесты не читают и не пишут настройки автора")
	Settings.sandbox_path = "user://settings_suite_%d.cfg" % OS.get_process_id()
	sound()
	files()
	keys()
	await screen_in_pause()
	await rebinding()
	await game_section()
	await start_menu()
	Settings.reset(Settings.FIELDS.keys(), true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.sandbox_path))


func sound() -> void:
	print("== Звук")
	Settings.set_value(&"music", 0.5)
	check(is_equal_approx(bus_db(AudioBuses.MUSIC), linear_to_db(0.5)) and is_zero_approx(bus_db(AudioBuses.WORLD)),
		"музыка тише, остальное — как было")
	Settings.reset(SettingsScreen.SECTION_FIELDS[SettingsScreen.Section.SOUND])
	var stray: Array[String] = []
	for type: String in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for node in main.find_children("*", type, true, false):
			if node.get("bus") == &"Master":
				stray.append(str(node.get_path()))
	check(stray.is_empty(), "мимо ползунков ничего не звучит: %s" % [stray])


func files() -> void:
	print("== Файл настроек")
	Settings.set_value(&"music", 0.35)
	Settings.set_value(&"resolution", Vector2i(1920, 1080))
	KeyBindings.bind(&"jump", KeyBindings.Slot.KEY, key_event(KEY_Z))
	Settings.write()
	Settings.values.clear()
	KeyBindings.reset()
	Settings.read()
	check(is_equal_approx(Settings.value(&"music"), 0.35) and Settings.value(&"resolution") == Vector2i(1920, 1080)
		and KeyBindings.hint(&"jump") == "Z", "настройки и клавиша записаны и прочитаны")
	var file := ConfigFile.new()
	file.set_value("audio", "volume", "громко")
	file.set_value("screen", "quality", 99)
	file.set_value("screen", "resolution", Vector2i(3, 3))
	file.set_value("keys", "jump", ["key:нет", "", "pad:0"])
	file.save(Settings.path())
	Settings.read()
	check(Settings.volume == 1.0 and Settings.value(&"quality") == Settings.Quality.HIGH
		and Settings.value(&"resolution") == Vector2i.ZERO and KeyBindings.changed().is_empty(), "мусор в файле — значения по умолчанию")
	Settings.reset(Settings.FIELDS.keys(), true)


func keys() -> void:
	print("== Клавиши")
	var nameless := KeyBindings.ACTIONS.filter(func(action: StringName) -> bool:
		return not InputMap.has_action(action) or not KeyBindings.NAMES.has(action) or InputMap.action_get_events(action).is_empty())
	check(nameless.is_empty(), "у каждого действия есть имя и клавиша (нет: %s)" % [nameless])
	KeyBindings.bind(&"jump", KeyBindings.Slot.KEY, key_event(KEY_J))
	check(KeyBindings.hint(&"jump") == "J" and KeyBindings.hint(&"attack") == "Пробел", "занятая клавиша меняется местами с новой")
	KeyBindings.clear(&"attack", KeyBindings.Slot.KEY_2)
	check(not KeyBindings.clear(&"attack", KeyBindings.Slot.KEY) and KeyBindings.clean(key_event(KEY_ESCAPE)) == null,
		"последнюю клавишу не убрать, Esc не отдать")
	KeyBindings.reset()


func screen_in_pause() -> void:
	print("== Настройки в паузе: клавиатура и геймпад")
	await pause_key()
	var menu := rooms.level_menu
	menu.pause_panel.tabs[4].grab_focus()
	await key(KEY_E)
	var screen := menu.settings
	check(screen.visible and not menu.pause_panel.visible, "E открывает «Настройки»")
	await key(KEY_LEFT)
	await pad(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(Settings.volume, 0.9), "стрелка и крестовина — тише по 5 (%.2f)" % Settings.volume)
	await pad(JOY_BUTTON_Y)
	check(is_equal_approx(Settings.volume, 0.9), "«по умолчанию» сначала спрашивает")
	await pad(JOY_BUTTON_Y)
	check(Settings.volume == 1.0, "второй раз — раздел как в начале")
	await pad(JOY_BUTTON_B)
	check(not screen.visible and menu.is_open, "B — назад в паузу")
	player.stamina = player.stats.max_stamina
	await pad(JOY_BUTTON_B)
	await seconds(0.15)
	check(not menu.is_open and player.state == Player.State.MOVE, "B ещё раз — в игру, и герой от той же кнопки не кувыркнулся")
	await pause_key()
	menu.show_page(LevelMenu.Page.SETTINGS)
	menu.close()
	check(not screen.visible and not player.in_menu, "меню закрылось само (герой погиб) — настройки тоже")


func rebinding() -> void:
	print("== Переназначить клавишу на экране")
	await pause_key()
	var menu := rooms.level_menu
	menu.show_page(LevelMenu.Page.SETTINGS)
	menu.settings.show_section(SettingsScreen.Section.CONTROLS)
	bind_row(menu.settings, &"interact").cells[KeyBindings.Slot.KEY].grab_focus()
	await key(KEY_ENTER)
	await key(KEY_K)
	Events.interact_prompt_changed.emit("Поговорить")
	check(rooms.hud.prompt_label.text == "[K]  Поговорить", "подсказка в игре — с новой клавишей")
	await key(KEY_R)
	await key(KEY_R)
	check(KeyBindings.changed().is_empty(), "R дважды — раскладка по умолчанию")
	Events.interact_prompt_changed.emit("")
	menu.close()


func game_section() -> void:
	print("== Тряска и подсказки")
	Settings.set_value(&"shake", 0.5)
	await seconds(0.6)
	Events.camera_shake_requested.emit(0.4, 0.1)
	check(is_equal_approx(rooms.camera_rig._shake_strength, 0.2), "тряска вполсилы (%.2f)" % rooms.camera_rig._shake_strength)
	Settings.set_value(&"hints", false)
	rooms.hud.show_gameplay(false)
	rooms.hud.show_gameplay(true)
	check(not (rooms.hud.get_node(^"Controls") as Label).visible, "выключенные подсказки сами не возвращаются")
	Settings.reset(Settings.FIELDS.keys())


func start_menu() -> void:
	print("== Главное меню и титры")
	var menu := StartMenu.new()
	rooms.hud.add_child(menu)
	await frames(2)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	check(menu.settings.visible, "с геймпада — вниз, вниз, A: настройки")
	await pad(JOY_BUTTON_B)
	await key(KEY_S)
	await key(KEY_E)
	check(not menu.settings.visible and menu.credits.visible, "B — назад; S, E — титры")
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


## Событие — и дать ему дойти: меню живут по кадрам отрисовки, герой — по физике.
func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	await get_tree().physics_frame
	await frames(2)
