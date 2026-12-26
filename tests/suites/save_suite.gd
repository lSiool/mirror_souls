extends "res://tests/suite_base.gd"
## Сохранение (§8.9): запись и чтение, оборванная запись, порча файла и копии, старый формат,
## версии и перевод между ними, копии перед новой игрой, пропавшая комната.

const FILE := "user://suite_save.sav"

var _migrated: Array[int] = []


func _init() -> void:
	time_limit = 120.0


func body() -> void:
	_wipe()
	print("== Запись и чтение")
	check(SaveStore.read(FILE, 1).status == SaveStore.Status.NONE, "файла нет — читать нечего, не ошибка")
	var world := {"echoes": 5, "flags": {&"probe": true}, "extra": {"room": &"room_001", "position": Vector3(1, 2, 3)}}
	check(SaveStore.write(FILE, world, 1), "сохранение записано")
	check(not SaveStore.exists(FILE + ".tmp"), "временного файла после записи нет")
	var got := SaveStore.read(FILE, 1)
	check(got.status == SaveStore.Status.OK and got.data["echoes"] == 5, "прочитано то, что записано")
	check(got.data["flags"].has(&"probe") and got.data["extra"]["room"] is StringName
		and got.data["extra"]["position"] == Vector3(1, 2, 3), "типы целы: StringName, Vector3")
	check(not SaveStore.exists(FILE + ".bak"), "первой записи копировать нечего")
	world["echoes"] = 9
	SaveStore.write(FILE, world, 1)
	check(SaveStore.exists(FILE + ".bak"), "вторая запись оставила прежнее сохранение копией")
	check(SaveStore.read(FILE, 1).data["echoes"] == 9, "читается новое")

	print("== Порча основного файла")
	_spoil(FILE)
	check(SaveStore.read(FILE, 1, Callable(), false).status == SaveStore.Status.RESTORED
		and SaveStore.files(_stem() + "_corrupt_").is_empty(), "взгляд без правок: копия читается, файлы на месте")
	got = SaveStore.read(FILE, 1)
	check(got.status == SaveStore.Status.RESTORED and got.data["echoes"] == 5, "основной испорчен — прочитана прежняя копия")
	check(got.note != "", "игроку есть что сказать")
	check(SaveStore.files(_stem() + "_corrupt_").size() == 1, "испорченный файл отложен, не стёрт")
	got = SaveStore.read(FILE, 1)
	check(got.status == SaveStore.Status.OK and got.data["echoes"] == 5, "копия встала на место основного")

	print("== Испорченный файл не затирает годную копию")
	world["echoes"] = 11
	SaveStore.write(FILE, world, 1)
	_spoil(FILE)
	world["echoes"] = 12
	SaveStore.write(FILE, world, 1)
	_spoil(FILE)
	check(SaveStore.read(FILE, 1).data.get("echoes") == 5, "запись поверх испорченного оставила прежнюю годную копию")

	print("== Оба файла испорчены")
	_spoil(FILE)
	_spoil(FILE + ".bak")
	got = SaveStore.read(FILE, 1)
	check(got.status == SaveStore.Status.FAILED and got.data.is_empty(), "оба испорчены — честный отказ")
	check(not SaveStore.exists(FILE) and not SaveStore.exists(FILE + ".bak"), "оба отложены: новая игра их не затрёт")
	check(SaveStore.files(_stem() + "_corrupt_").size() >= 2, "отложенные лежат рядом")

	print("== Обрезанный файл и правка руками")
	_wipe()
	SaveStore.write(FILE, world, 1)
	var text := FileAccess.get_file_as_string(FILE)
	_put(FILE, text.substr(0, text.length() / 2))
	check(SaveStore.read(FILE, 1, Callable(), false).status == SaveStore.Status.FAILED, "оборванная запись не читается как годная")
	_put(FILE, text.replace("\\\"echoes\\\": 12", "\\\"echoes\\\": 99999"))
	check(text != FileAccess.get_file_as_string(FILE), "правка попала в файл")
	check(SaveStore.read(FILE, 1, Callable(), false).status == SaveStore.Status.FAILED, "правка руками видна по контрольной сумме")

	print("== Старый формат и версии")
	_wipe()
	_put(FILE, var_to_str({"echoes": 3, "version": 1, "extra": {"room": &"room_001"}}))
	got = SaveStore.read(FILE, 1)
	check(got.status == SaveStore.Status.OK and got.data["echoes"] == 3, "сохранение до конверта читается")
	got = SaveStore.read(FILE, 3, _migrate)
	check(got.status == SaveStore.Status.OK and _migrated == [1, 2] and got.data.get("added") == [1, 2],
		"перевод версий идёт по шагам: %s" % [_migrated])
	check(SaveStore.files(_stem() + "_backup_v1_").size() == 1, "перед переводом — копия старой версии")
	check(SaveStore.read(FILE, 3).status == SaveStore.Status.FAILED, "без перевода старая версия — отказ, а не мусор")
	SaveStore.write(FILE, world, 7)
	got = SaveStore.read(FILE, 3, _migrate)
	check(got.status == SaveStore.Status.FAILED and SaveStore.exists(FILE), "сохранение из будущей версии не трогаем")
	for i in 5:
		SaveStore.backup(FILE, "probe")
		await frames(2)
	check(SaveStore.files(_stem() + "_backup_probe_").size() <= SaveStore.KEEP_BACKUPS
		and SaveStore.files(_stem() + "_backup_").size() == SaveStore.KEEP_BACKUPS, "копий хранится не больше трёх")

	print("== Игра: сохранить, испортить, продолжить")
	_wipe()
	GameState.save_path = FILE
	GameState.saves_enabled = true
	GameState.add_echoes(321 - GameState.echoes)
	GameState.set_flag(&"suite_probe")
	player.stats.level = 4
	rooms.save_now()
	GameState.add_echoes(1)
	rooms.save_now()
	check(GameState.has_save() and GameState.probe_save() == SaveStore.Status.OK and GameState.can_resume(), "игра сохранена и читается")
	_spoil(FILE)
	check(GameState.probe_save() == SaveStore.Status.RESTORED and GameState.can_resume() and GameState.load_note != "",
		"испорчено — меню узнаёт о восстановлении")
	GameState.reset()
	player.stats.reset_progress()
	var extra := GameState.load_game()
	check(GameState.echoes == 321 and GameState.has_flag(&"suite_probe"), "мир вернулся из прежней копии (%d)" % GameState.echoes)
	check(GameState.load_status == SaveStore.Status.RESTORED, "пометка о восстановлении дожила до загрузки")
	check(extra.get("room") == &"room_001" and extra.get("stats", {}).get("level") == 4, "место и герой — тоже")
	_spoil(FILE)
	SaveStore.remove(FILE + ".bak")
	check(GameState.probe_save() == SaveStore.Status.FAILED and not GameState.can_resume() and not GameState.has_save(),
		"испорчено без копии — продолжать нечего, файл отложен")
	check(GameState.load_game().is_empty(), "и загрузка честно пуста")

	print("== Меню: продолжить нельзя — кнопки нет, причина названа")
	var menu := StartMenu.new()
	menu.can_resume = false
	menu.note = GameState.load_note
	rooms.hud.add_child(menu)
	await frames(2)
	var texts := menu.buttons.map(func(button: Button) -> String: return button.text)
	check(texts[0] == "Новая игра" and not texts.has("Продолжить"), "«Продолжить» нет, первая — «Новая игра»")
	check((menu.find_child("Info", true, false) as Label).text == GameState.load_note, "и строка о сохранении")
	menu.queue_free()

	print("== Копия перед новой игрой")
	rooms.save_now()
	var copy := GameState.backup_save("newgame")
	check(copy != "" and SaveStore.read(copy, GameState.SAVE_VERSION).status == SaveStore.Status.OK, "копия прежней игры читается")

	print("== Комнаты из сохранения больше нет")
	GameState.set_flag(&"shard_chapel_yard")
	player.stats.level = 6
	var player_age := player.stats.current_age
	rooms.save_now()
	var data: Dictionary = SaveStore.read(FILE, GameState.SAVE_VERSION).data
	data["extra"]["room"] = &"room_that_was_renamed"
	SaveStore.write(FILE, data, GameState.SAVE_VERSION)
	main.queue_free()
	await frames(3)
	GameState.reset()
	main = load("res://main.tscn").instantiate()
	get_tree().root.add_child(main)
	await frames(3)
	var menu_now: StartMenu = null
	for child in main.get_node("RoomManager").hud.get_children():
		if child is StartMenu:
			menu_now = child
	check(menu_now != null and menu_now.can_resume, "с годным сохранением меню предлагает продолжить")
	check(menu_now != null and menu_now.buttons[0].text == "Продолжить" and int(menu_now.info.get("age", 0)) == int(player_age),
		"и говорит, что в нём: %s" % [menu_now.info if menu_now else {}])
	if menu_now:
		menu_now.chosen.emit(true)
	await seconds(1.0)
	_bind()
	check(rooms.current_room_id == &"chapel_yard", "комнаты нет — герой у главного осколка, а не в новой игре (%s)" % rooms.current_room_id)
	check(player.stats.level == 6 and GameState.has_flag(&"suite_probe") and GameState.echoes == 321,
		"уровень, флаги и отзвуки при этом целы")
	check(not player.is_dead() and absf(player.global_position.y) < 5.0, "герой стоит на земле")

	GameState.saves_enabled = false
	GameState.save_path = "user://save.sav"
	_wipe()


func _migrate(data: Dictionary, from: int) -> Dictionary:
	_migrated.append(from)
	data["added"] = data.get("added", []) + [from]
	data["version"] = from + 1
	return data


func _stem() -> String:
	return FILE.get_basename()


func _put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _spoil(path: String) -> void:
	_put(path, "{ это не сохранение")


func _wipe() -> void:
	SaveStore.remove(FILE)
	for file in SaveStore.files(_stem() + "_"):
		DirAccess.remove_absolute(file)
