extends "res://tests/suite_base.gd"
## Листание действий на одной кнопке (PlayerReach.flip) и «Рассмотреть хижину» (HutView, §8.3): кнопка у вещи не сразу,
## фразы по флагам и по тому, дома ли хозяин, новая тема у него, возврат героя, камеры и интерфейса, удар прерывает.


func _init() -> void:
	start_room = &"chapel_yard"
	time_limit = 200.0


func smithy() -> HutView:
	return room_node("Objects/SmithyView") as HutView


func click(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().physics_frame
		await get_tree().physics_frame


func until(done: Callable, limit := 6.0) -> bool:
	var left := limit
	while not done.call() and left > 0.0:
		await frames(1)
		left -= 1.0 / 60.0
	return done.call()


## Довести взгляд до вещи и дождаться кнопки.
func look_at_thing(view: HutView, id: String) -> bool:
	var x := (view.get_node(id) as HutThing).global_position.x
	var way: StringName = &"move_right" if x > view.at else &"move_left"
	if absf(x - view.at) > HutView.NEAR:
		Input.action_press(way)
		await until(func() -> bool: return absf(x - view.at) < 0.3)
		Input.action_release(way)
	return await until(func() -> bool: return view.offers() and view.thing.name == id)


## Выслушать фразу и вернуть её текст.
func listen(view: HutView) -> String:
	await click(&"interact")
	await until(func() -> bool: return view.talking and Story.box != null and Story.box.text_label.text != "")
	var text: String = Story.box.text_label.get_parsed_text()
	for i in 6:
		if not view.talking:
			break
		await click(&"interact")
		await seconds(0.4)
	return text


func body() -> void:
	# Прохожий рядом с кузницей — ещё одно действие в листании, а проходит он когда как: тут только хозяин и хижина.
	room_node("Objects/VillageLife").queue_free()
	GameState.set_flag(&"got_sword")
	var smith := room_node("Objects/Smith") as Npc
	smith.model.set_process(false)
	var view := smithy()
	var hud := rooms.hud
	var rig := rooms.camera_rig
	print("-- Листание действий")
	await put(Vector3(view.global_position.x - 3.6, 0.1, 0.0))
	await seconds(0.3)
	check(hud.prompt_label.text.ends_with("Рассмотреть кузню") and not hud._next_row.visible, "в стороне от кузнеца — только рассмотреть, листать нечего")
	await put(Vector3(smith.reach_point().x, 0.1, 0.0))
	await seconds(0.3)
	check(hud.prompt_label.text.ends_with("Поговорить: Кузнец"), "у кузнеца первым — разговор («%s»)" % hud.prompt_label.text)
	await click(&"interact_next")
	check(hud.prompt_label.text.ends_with("Рассмотреть кузню") and hud._next_text.text == "Поговорить: Кузнец", "пролистал — поменялись местами")
	await click(&"interact_next")
	KeyBindings.pad = true
	await click(&"arrow_swap")
	check(hud.prompt_label.text.ends_with("Рассмотреть кузню"), "на геймпаде листает «вправо» на крестовине")
	KeyBindings.pad = false

	print("-- Просмотр кузни")
	var home := rig.distance
	await click(&"interact")
	await seconds(1.6)
	check(view.is_open and Story.busy and player.in_menu, "просмотр идёт, герой стоит")
	var x := player.global_position.x
	Input.action_press(&"move_left")
	await until(func() -> bool: return absf((view.get_node("Helmet") as Node3D).global_position.x - view.at) < 0.3)
	Input.action_release(&"move_left")
	await seconds(0.3)
	check(view.thing != null and view.thing.name == &"Helmet" and not view.offers(), "взгляд на шлеме — кнопки ещё нет")
	await click(&"interact")
	check(await look_at_thing(view, "Helmet"), "задержал взгляд — кнопка проступила")
	check((await listen(view)).begins_with("Хорошо он себя в бою"), "о шлеме говорит кузнец")
	check(view.is_open and Story.busy and player.in_menu, "дослушал — всё ещё рассматривает")
	smith.gone = true
	check((view.get_node("Helmet") as HutThing).line(view.master_here()).is_empty(), "кузнеца нет — его слов тоже")
	smith.gone = false

	print("-- Новая тема")
	check(smith.next_topic().is_empty(), "пока инструменты не замечены, темы нет")
	await look_at_thing(view, "Tools")
	check((await listen(view)).contains("подмастерье") and GameState.has_flag(&"noticed_smith_tools"), "инструменты замечены")
	check(not smith.next_topic().is_empty(), "у кузнеца новая тема")
	await click(&"roll")
	await seconds(1.5)
	check(not view.is_open and not Story.busy and not player.in_menu and player.state == Player.State.MOVE, "отошёл — герой свободен и не кувыркнулся")
	check(player.visual.visible and is_equal_approx(rig.distance, home) and (hud.get_node("TopLeft") as CanvasItem).visible, "герой, камера и интерфейс на месте")
	check(hud.prompt_label.text.ends_with("Поговорить: Кузнец"), "кнопка снова предлагает разговор")
	await click(&"interact")
	await seconds(1.0)
	check(Story.current == &"tell" and Story.box.text_label.get_parsed_text().begins_with("На балку глядел"), "кузнец сам заговорил о балке")
	for i in 8:
		if not Story.busy:
			break
		await click(&"interact")
		await seconds(0.4)
	check(smith.next_topic().is_empty(), "тема звучит один раз")

	print("-- Прервать")
	await seconds(1.0)
	await click(&"interact_next")
	await click(&"interact")
	await seconds(1.2)
	check(view.is_open, "снова рассматривает")
	player.health.take_damage(1.0)
	await frames(3)
	check(not view.is_open and not player.in_menu and player.visual.visible and not Story.busy, "ударили — просмотр кончился сразу")

	print("-- Зеркало стекольщика")
	GameState.set_flag(Rumors.INTRO_FLAG)
