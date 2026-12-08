extends "res://tests/suite_base.gd"
## Сюжетный инструментарий (§9): диалог с выбором через Story / Dialogic, ключевой выбор флагом,
## NPC с таймлайном, катсцена на Cutscene и её пропуск.


func _init() -> void:
	start_room = &"room_001"
	time_limit = 150.0


## Нажатие настоящим событием: Dialogic слушает _unhandled_input, а не опрос Input.
func key(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await frames(3)
	# Отпускание — без события: Dialogic принял бы и его за нажатие (настоящая клавиша так не делает).
	Input.action_release(action)
	await frames(2)


func until_state(state: int, limit := 4.0) -> void:
	var left := limit
	while Dialogic.current_state != state and left > 0.0:
		await frames(1)
		left -= 1.0 / 60.0


func body() -> void:
	await dialogue()
	await npc_talks()
	await cutscene_plays()
	await cutscene_skips()
	await hut_intro()
	await polygon()


func dialogue() -> void:
	print("-- Диалог с выбором")
	check(Story.has_timeline(&"test_talk"), "таймлайн найден по имени")
	check(not Story.has_timeline(&"no_such_talk"), "несуществующего таймлайна нет")
	check(not await Story.talk(&"no_such_talk"), "диалог без таймлайна не начинается")
	check(not Story.busy, "после отказа сюжет свободен")
	var ended := [false]
	Story.finished.connect(func(_what: StringName) -> void: ended[0] = true, CONNECT_ONE_SHOT)
	Story.talk(&"test_talk")
	await seconds(0.6)
	check(Story.busy and Story.current == &"test_talk", "идёт диалог")
	check(player.in_menu, "герой на время диалога не действует")
	check(Story.box.is_open(), "окно диалога открыто")
	check(Story.box.name_label.text == "Старик", "имя говорящего на плашке (%s)" % Story.box.name_label.text)
	check(Story.box.text_label.get_parsed_text().begins_with("Здравствуй"), "реплика в окне")
	check(not Story.can_talk(), "второй диалог поверх не начинается")
	var x := player.global_position.x
	press("move_right")
	await seconds(0.4)
	release("move_right")
	check(absf(player.global_position.x - x) < 0.05, "герой в диалоге не ходит")
	# Меню паузы поверх диалога не открывается.
	await key(&"pause")
	check(not rooms.level_menu.is_open, "пауза в диалоге не открывается")
	# Варианты появляются сами, когда реплика допечатана.
	await until_state(DialogicGameHandler.States.AWAITING_CHOICE)
	await seconds(0.4)
	check(Dialogic.current_state == DialogicGameHandler.States.AWAITING_CHOICE, "показан выбор")
	var shown := Story.box.shown_choices()
	check(shown.size() == 2 and shown[0] == "Спросить о дороге", "два варианта на экране (%s)" % ", ".join(shown))
	check(Story.box.choices[0].has_focus(), "первый вариант под курсором")
	await key(&"move_down")
	check(Story.box.choices[1].has_focus(), "вниз — второй вариант")
	await key(&"move_up")
	check(Story.box.choices[0].has_focus(), "вверх — снова первый")
	await key(&"interact")
	await seconds(0.5)
	check(GameState.has_flag(&"test_talk_asked"), "выбор поставил флаг мира")
	check(Story.box.text_label.get_parsed_text().begins_with("Дорога одна"), "ответ на выбор")
	await key(&"interact")
	await seconds(0.5)
	check(Story.box.text_label.get_parsed_text().begins_with("Ступай"), "ветка по флагу GameState")
	await key(&"interact")
	for i in 60:
		if not Story.busy:
			break
		await frames(1)
	check(not Story.can_talk(), "та же кнопка не начинает диалог заново сразу")
	check(ended[0] and not Story.busy, "диалог кончился")
	check(not player.in_menu, "герой снова действует")
	check(not Story.box.is_open(), "окно диалога закрыто")
	await seconds(0.5)
	check(Story.can_talk(), "через миг говорить снова можно")

	print("-- Ключевой выбор")
	Story.talk(&"test_talk")
	await seconds(0.6)
	# Варианты появляются сами, когда реплика допечатана.
	await until_state(DialogicGameHandler.States.AWAITING_CHOICE)
	await seconds(0.4)
	Dialogic.Choices.select_choice(2)
	await seconds(0.6)
	if Story.busy:
		await key(&"interact")
		await seconds(0.5)
	if Story.busy:
		await key(&"interact")
		await seconds(0.5)
	check(not Story.busy, "второй проход кончился")
	check(Story.chose(&"test_talk", &"left"), "выбор записан флагом choice_test_talk_left")
	check(GameState.has_flag(&"choice_test_talk_left"), "это обычный флаг GameState")
	check(Story.choice_of(&"test_talk") == &"left", "выбранное читается по id")
	Story.choose(&"test_talk", &"other")
	check(Story.choice_of(&"test_talk") == &"left" and not Story.chose(&"test_talk", &"other"), "выбор необратим")
	check(Story.choice_of(&"nothing") == &"", "без выбора — пусто")

	print("-- Помощники таймлайнов")
	GameState.echoes = 100
	check(not Story.pay(150) and GameState.echoes == 100, "не хватило — ничего не списано")
	check(Story.pay(60) and GameState.echoes == 40, "плата отзвуками")
	var had: int = GameState.item_count(&"flask")
	Story.give(&"flask", 2)
	check(GameState.item_count(&"flask") == had + 2, "предмет выдан")


func npc_talks() -> void:
	print("-- NPC с таймлайном")
	await seconds(0.5)
	var npc := Npc.new()
	npc.npc_name = "Старик"
	npc.timeline = &"test_talk"
	npc.lines = PackedStringArray(["Старая реплика."])
	rooms.current_room.add_child(npc)
	npc.global_position = player.global_position + Vector3(1.0, 0.0, 0.0)
	await frames(3)
	messages.clear()
	npc.interact(player)
	await seconds(0.6)
	check(Story.busy and Story.current == &"test_talk", "NPC с таймлайном открывает диалог")
	check(messages.is_empty(), "прежние реплики при таймлайне молчат")
	Story.stop_talk()
	await seconds(0.5)
	check(not Story.busy and not player.in_menu, "оборванный диалог отпускает героя")
	npc.queue_free()
	await seconds(0.5)


func cutscene_plays() -> void:
	print("-- Катсцена")
	var cut := Cutscene.begin(rooms, &"test_scene", true, &"test_scene_played")
	check(cut != null and Story.busy and Story.cutscene == cut, "катсцена началась")
	check(Cutscene.begin(rooms, &"other") == null, "вторая поверх не начинается")
	cut.bars(true, 0.2)
	cut.freeze()
	await seconds(0.4)
	check(rooms.hud._bars.size() == 2, "кинополосы на экране")
	check(player.frozen, "герой в руках сцены")
	await key(&"pause")
	check(not rooms.level_menu.is_open, "пауза в катсцене не открывается")
	var rig: CameraRig = get_tree().get_first_node_in_group(&"camera_rig")
	var before := rig.global_position
	var began := Time.get_ticks_msec()
	await cut.cam(player.global_position + Vector3(6.0, 0.0, 0.0), 1.2, 0.5)
	check(rig.global_position.distance_to(before) > 1.0, "камера ушла к точке")
	check(Time.get_ticks_msec() - began >= 400, "шаг камеры ждёт")
	await cut.wait(0.3)
	check(not cut.skipped, "без кнопки сцена не пропущена")
	cut.end()
	await seconds(1.0)
	check(not Story.busy and Story.cutscene == null, "катсцена кончилась")
	check(not player.frozen, "герой отпущен")
	check(GameState.has_flag(&"test_scene_played"), "флаг «сыграна» поставлен")
	check(Cutscene.begin(rooms, &"test_scene", true, &"test_scene_played") == null, "сыгранная не начинается снова")
	check(not Story.busy, "отказ не занимает сюжет")
	check(rig.global_position.distance_to(before) < 1.0, "камера вернулась к герою")


func cutscene_skips() -> void:
	print("-- Пропуск катсцены")
	var cut := Cutscene.begin(rooms, &"test_skip", true)
	check(cut != null, "катсцена началась")
	cut.bars(true, 0.2)
	cut.freeze()
	var world := [0]
	var runner := func() -> void:
		await cut.wait(30.0)
		world[0] += 1
		await cut.talk(&"test_talk")
		await cut.cam(player.global_position, 1.0, 20.0)
		world[0] += 1
		cut.end()
	runner.call()
	await seconds(0.3)
	var began := Time.get_ticks_msec()
	press("interact")
	await seconds(0.6)
	check(not cut.skipped, "короткое нажатие не пропускает")
	await seconds(0.8)
	release("interact")
	await seconds(0.5)
	check(world[0] == 2, "после пропуска сценарий дошёл до конца (%d из 2)" % world[0])
	check((Time.get_ticks_msec() - began) < 4000, "и не ждал своих пауз")
	check(not Story.busy and not player.frozen and not player.in_menu, "мир возвращён игроку")
	check(Dialogic.current_timeline == null, "диалог внутри пропущенной сцены не начался")

	# Непропускаемая сцена кнопку не слушает.
	var fixed := Cutscene.begin(rooms, &"test_fixed")
	press("interact")
	await seconds(1.4)
	release("interact")
	check(fixed != null and not fixed.skipped, "непропускаемую кнопка не пропускает")
	fixed.end()
	await seconds(0.3)
	check(not Story.busy, "сюжет свободен")


func hut_intro() -> void:
	print("-- Пробуждение в избе — на общих шагах")
	release_all()
	main.queue_free()
	await frames(2)
	GameState.reset()
	GameState.set_flag(&"dream_seen")
	start_room = &"village_hut"
	start_weapon = &""
	await setup()
	await seconds(0.3)
	check(Story.busy and Story.current == &"hut_intro", "заставка идёт как катсцена")
	check(player.lying and player.frozen, "герой лежит")
	check(GameState.has_flag(&"intro_done"), "флаг заставки стоит с начала")
	await seconds(3.0)
	check(not Story.busy and not player.lying and not player.frozen, "герой встал, сюжет свободен")
	check(messages.has("И теперь… это не сон."), "строки заставки прозвучали")
	# Комната выгружена посреди сцены — сюжет не остаётся занятым.
	var cut := Cutscene.begin(rooms.current_room, &"test_gone")
	check(cut != null and Story.busy, "сцена с хозяином-комнатой")
	main.queue_free()
	await frames(3)
	check(not Story.busy, "хозяин ушёл из дерева — сцена кончилась")
	GameState.reset()
	start_room = &"room_001"
	start_weapon = &"sword"
	await setup()


## Реплика допечатана и ждёт кнопки (или показан выбор) — можно жать дальше.
func settle() -> void:
	await seconds(0.9)


func polygon() -> void:
	print("-- Полигон сюжета: выбор меняет комнату")
	await fresh(&"story_range")
	check(room_node("Objects/Stash") == null, "до выбора тайника нет")
	check(room_node("Decor/CampLit") != null and room_node("Decor/CampCold") == null, "костёр горит")
	var stranger := room_node("Objects/Stranger") as Npc
	put(Vector3(stranger.global_position.x - 1.0, 0.1, 0.0), 1.0)
	await seconds(0.4)
	await key(&"interact")
	await until_state(DialogicGameHandler.States.AWAITING_CHOICE)
	await seconds(0.4)
	check(Story.busy and Story.current == &"range_stranger", "кнопка «взаимодействие» начинает разговор")
	check(Story.box.shown_choices().size() == 3, "три варианта (%d)" % Story.box.shown_choices().size())
	# Третий вариант — расспросить: выбор не сделан, разговор можно начать снова.
	Dialogic.Choices.select_choice(3)
	await settle()
	check(Story.box.text_label.get_parsed_text().begins_with("Стекольщик"), "ответ на расспрос")
	await key(&"interact")
	await settle()
	check(not Story.busy and not Story.made(&"stranger"), "расспрос — не выбор")
	await key(&"interact")
	await until_state(DialogicGameHandler.States.AWAITING_CHOICE)
	await seconds(0.4)
	check(Story.box.shown_choices().size() == 3, "вопрос задан снова")
	await key(&"interact")
	await settle()
	check(Story.chose(&"stranger", &"gave"), "первый вариант выбран кнопкой — выбор записан")
	await key(&"interact")
	await settle()
	check(not Story.busy, "разговор кончился")
	check(room_node("Objects/Stash") == null, "комната меняется не на глазах, а со следующего захода")
	await key(&"interact")
	await settle()
	check(Story.box.text_label.get_parsed_text().begins_with("Твоя вода"), "после выбора у странника другие слова")
	check(Dialogic.current_state != DialogicGameHandler.States.AWAITING_CHOICE, "и вопроса больше нет")
	await key(&"interact")
	await settle()
	# Новый заход: тайник на месте.
	rooms._load_room(RoomManager.NORMAL, &"story_range")
	await seconds(0.5)
	check(room_node("Objects/Stash/StashChest") != null, "поделился — у камня появился тайник")
	check(room_node("Decor/CampLit") != null, "костёр по-прежнему горит")
	# Другой выбор — другой мир.
	GameState.flags.erase(&"choice_stranger_gave")
	Story.choose(&"stranger", &"kept")
	rooms._load_room(RoomManager.NORMAL, &"story_range")
	await seconds(0.5)
	check(room_node("Objects/Stash") == null and room_node("Decor/CampCold") != null and room_node("Decor/CampLit") == null,
		"отказал — тайника нет, костёр остыл")

	print("-- Полигон сюжета: катсцена без кода")
	var scene := room_node("Objects/StatueScene") as StoryScene
	var rig: CameraRig = get_tree().get_first_node_in_group(&"camera_rig")
	messages.clear()
	put(Vector3(scene.global_position.x - 4.0, 0.1, 0.0), 1.0)
	await seconds(0.3)
	check(not Story.busy, "вдали от статуи сцены нет")
	put(Vector3(scene.global_position.x, 0.1, 0.0), 1.0)
	await seconds(1.2)
	check(Story.busy and Story.current == &"range_statue", "герой дошёл — сцена идёт")
	check(player.frozen and rooms.hud._bars.size() == 2, "полосы и герой у сцены")
	check(rig.global_position.x > player.global_position.x + 2.0, "камера ушла к статуе")
	check(messages.has("Камень смотрит на тебя."), "первая строка")
	await seconds(4.6)
	check(messages.has("И, кажется, дышит."), "вторая строка")
	check(Story.box != null and Story.box.is_open() and Story.box.name_label.text == "Голос из камня", "диалог внутри сцены")
	await key(&"interact")
	await settle()
	await key(&"interact")
	await seconds(1.5)
	check(not Story.busy and not player.frozen, "сцена кончилась, герой свободен")
	check(GameState.has_flag(&"story_range_statue"), "флаг «сыграна»")
	put(Vector3(scene.global_position.x - 4.0, 0.1, 0.0), 1.0)
	await seconds(0.2)
	put(Vector3(scene.global_position.x, 0.1, 0.0), 1.0)
	await seconds(0.6)
	check(not Story.busy, "второй раз не играет")
	# Пропуск: мир тот же, что после просмотра.
	GameState.flags.erase(&"story_range_statue")
	rooms._load_room(RoomManager.NORMAL, &"story_range")
	await seconds(0.4)
	scene = room_node("Objects/StatueScene") as StoryScene
	put(Vector3(scene.global_position.x, 0.1, 0.0), 1.0)
	await seconds(0.6)
	check(Story.busy, "сцена идёт снова")
	press("interact")
	await seconds(1.6)
	release("interact")
	await seconds(0.6)
	check(not Story.busy and not player.frozen, "удержание кнопки пропускает сцену")
	check(GameState.has_flag(&"story_range_statue"), "пропущенная сцена тоже отмечена сыгранной")
	check(Dialogic.current_timeline == null, "диалог пропущенной сцены не начался")
