extends "res://tests/suite_base.gd"
## Пять мест сохранения (§8.5) — только то, на чём можно потерять персонажа: места не смешиваются, удалить и заменить
## можно лишь со второго нажатия, испорченное место не задевает остальные. Файлы свои, сохранение автора не трогается.

const FILE := "user://suite_slots.sav"


func _init() -> void:
	time_limit = 60.0


func body() -> void:
	_wipe()
	GameState.save_path = FILE
	GameState.saves_enabled = true

	print("== Персонажи не смешиваются")
	_hero(1, &"militia", 3)
	GameState.visited_rooms[&"swamp"] = true
	GameState.set_flag(&"only_first")
	_save()
	var first := FileAccess.get_file_as_bytes(FILE)
	_hero(2, &"villager", 0)
	_save()
	check(FileAccess.get_file_as_bytes(FILE) == first, "второй записан — файл первого не тронут")
	# Старое сохранение без части полей: они — как в начале игры, а не от того, за кого играли только что.
	var data: Dictionary = SaveStore.read(GameState.slot_path(2), GameState.SAVE_VERSION).data
	data.erase("visited_rooms")
	SaveStore.write(GameState.slot_path(2), data, GameState.SAVE_VERSION)
	GameState.slot = 1
	GameState.load_game()
	check(GameState.has_flag(&"only_first") and GameState.hero_origin == &"militia", "загружен первый")
	GameState.slot = 2
	GameState.load_game()
	check(GameState.hero_origin == &"villager" and not GameState.has_flag(&"only_first") and GameState.visited_rooms.is_empty(),
		"загружен второй — от первого ничего не осталось")

	print("== Меню: загрузить и удалить")
	var menu := await _title()
	menu.open_slots(false)
	var screen := menu.slots_screen
	screen.rows[1].grab_focus()
	screen.delete()
	check(SaveStore.exists(GameState.slot_path(2)), "удаление сначала спрашивает")
	screen.delete()
	check(not SaveStore.exists(GameState.slot_path(2)) and SaveStore.files("user://suite_slots_2_backup_deleted_").size() == 1,
		"второе нажатие удаляет, копия файла остаётся")
	screen.choose(1)
	await seconds(1.0)
	_bind()
	check(GameState.slot == 1 and GameState.has_flag(&"only_first") and player.stats.level == 3 and not player.frozen, "выбрали первого — игра за него")

	print("== Копия удалённого не выбрасывается первой")
	for reason: String in ["newgame", "newgame", "v1", "deleted"]:
		SaveStore.backup(FILE, reason)
		await seconds(1.05)
	check(SaveStore.files("user://suite_slots_backup_deleted_").size() == 1, "из трёх хранимых копий ушла самая старая")

	print("== Одно место испорчено, все заняты")
	for number in range(1, GameState.SLOTS + 1):
		_hero(number, &"militia", number)
		_save()
	menu = await _title()
	var before := _all_bytes()
	menu.new_game()
	screen = menu.slots_screen
	screen.rows[3].grab_focus()
	screen.choose(4)
	check(screen.visible and screen.replace, "мест нет — новая игра спрашивает, кого заменить")
	screen.choose(4)
	await frames(3)
	check(GameState.slot == 4 and _all_bytes() == before, "герой ещё не выбран — ничего не стёрто")
	SaveStore.remove(GameState.slot_path(3))
	var file := FileAccess.open(GameState.slot_path(3), FileAccess.WRITE)
	file.store_string("{ это не сохранение")
	file.close()
	check(not GameState.slot_readable(GameState.slot_info(3)) and [1, 2, 4, 5].all(func(n: int) -> bool:
		return GameState.slot_readable(GameState.slot_info(n))), "третье не читается — остальные целы")

	GameState.saves_enabled = false
	GameState.save_path = "user://save.sav"
	GameState.slot = 1
	_wipe()


func _hero(number: int, origin: StringName, level: int) -> void:
	GameState.slot = number
	GameState.apply_origin(HeroOrigin.by_id(origin), player.stats)
	player.stats.level = level


func _save() -> void:
	GameState.save_game({"room": &"room_001", "position": Vector3(0, 0.1, 0), "stats": player.stats.to_dict()})


func _all_bytes() -> Array:
	return range(1, GameState.SLOTS + 1).map(func(n: int) -> PackedByteArray: return FileAccess.get_file_as_bytes(GameState.slot_path(n)))


## Запустить игру заново — до главного меню.
func _title() -> StartMenu:
	main.queue_free()
	await frames(3)
	main = load("res://main.tscn").instantiate()
	get_tree().root.add_child(main)
	await frames(4)
	_bind()
	for node in rooms.hud.get_children():
		if node is StartMenu:
			return node
	return null


func _wipe() -> void:
	SaveStore.remove(FILE)
	for file in SaveStore.files(FILE.get_basename() + "_"):
		DirAccess.remove_absolute(file)
