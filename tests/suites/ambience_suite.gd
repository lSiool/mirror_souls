extends "res://tests/suite_base.gd"
## Звуковой фон места (RoomAmbience): сцена по комнате и пожару, слои не прерываются, редкие звуки, стены, отражение.


func _init() -> void:
	start_room = &"village_street"
	time_limit = 90.0
	watch_stuck = false


func manager() -> RoomManager:
	return get_tree().get_first_node_in_group(&"room_manager") as RoomManager


func loops() -> int:
	return manager().ambience.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer and n.playing).size()


func wall_hz() -> float:
	return (AudioServer.get_bus_effect(AudioServer.get_bus_index(RoomAmbience.BUS), 0) as AudioEffectLowPassFilter).cutoff_hz


func cross_mirror() -> void:
	Events.mirror_used.emit(manager().current_room.find_child("MirrorPortal", true, false))
	await seconds(1.2)


func body() -> void:
	print("== Таблица")
	var lost := PackedStringArray()
	for id: StringName in RoomAmbience.SCENES:
		for layer: StringName in RoomAmbience.SCENES[id].base:
			if not ResourceLoader.exists(RoomAmbience.PATH % layer):
				lost.append(layer)
		for sound: StringName in RoomAmbience.SCENES[id].rare:
			if RoomAmbience.variants(sound) == 0:
				lost.append(sound)
	for room_id: StringName in RoomAmbience.ROOMS:
		if not ResourceLoader.exists("res://world/rooms/%s.tscn" % room_id):
			lost.append(room_id)

	check(lost.is_empty(), "все звуки и комнаты из таблицы на месте %s" % lost)

	print("== Пожар")
	var ambience: RoomAmbience = manager().ambience
	check(ambience.scene == &"fire" and ambience.layers.has(&"fire_roar"), "горящая улица — сцена пожара")
	await seconds(0.3)
	var fire: AudioStreamPlayer = ambience.layers[&"fire_roar"]
	manager().refresh_room()
	await seconds(0.3)
	check(ambience.layers[&"fire_roar"] == fire and fire.playing, "комната пересобрана — огонь не прерван")

	print("== Огонь стих")
	game_state.set_flag(&"fire_out")
	manager().refresh_room()
	await seconds(RoomAmbience.FADE_IN + 0.5)
	check(ambience.scene == &"after" and ambience.layers.keys() == [&"wind", &"embers"], "после пожара — ветер и угли")
	check(wall_hz() == RoomAmbience.OPEN_HZ, "на улице фон открытый")

	print("== Редкие звуки")
	var heard := {}
	var last: StringName
	for i in 30:
		ambience._play_rare()
		if ambience.last_rare == last:
			check(false, "звук повторился подряд: %s" % last)
		last = ambience.last_rare
		heard[last] = true
	check(heard.size() == RoomAmbience.SCENES[&"after"].rare.size(), "звучат все редкие: %s" % [heard.keys()])
	ambience._wait = 0.0
	await seconds(0.1)

	print("== Дом и отражение")
	var wind: AudioStreamPlayer = ambience.layers[&"wind"]
	await manager().travel(&"village_house", ^"Spawns/FromStreet")
	check(ambience.layers.get(&"wind") == wind and wind.playing, "в доме тот же ветер")
	check(wall_hz() == RoomAmbience.WALLS_HZ, "в доме фон за стенами")

	print("== Зеркало")
	await manager().travel(&"room_001", ^"Spawns/PlayerStart")
	var portal := manager().current_room.find_child("MirrorPortal", true, false) as MirrorPortal
	player.teleport(portal.get_entry_position())
	await seconds(0.2)
	for expected: StringName in [&"mirror", &"mirror_back", &"mirror"]:
		await cross_mirror()
		check(ambience.scene == expected and manager().reality == &"mirror", "за зеркалом — %s" % expected)
		manager()._load_room(&"mirror")
		await cross_mirror()
		check(ambience.scene == &"" and manager().reality == RoomManager.NORMAL, "вернулся — отражение смолкло")
	portal = manager().current_room.find_child("MirrorPortal", true, false) as MirrorPortal
	player.teleport(portal.global_position - Vector3(MirrorPortal.HUM_REACH + 4.0, 0.0, 0.0))
	await seconds(0.1)

	print("== Двор часовни")
	await manager().travel(&"chapel_yard", ^"Spawns/FromChapel")
	await seconds(RoomAmbience.FADE_OUT + 0.3)
	check(ambience.scene == &"yard" and ambience.layers.keys() == [&"breeze", &"crickets"], "двор — ветерок и сверчки")
	check(ambience.rare_now() == [&"owl"], "собаки нет, пока не вернулись жители")
	var camp := manager().current_room.find_child("CampSound", true, false) as RoomSound
	player.teleport(camp.global_position)
	await seconds(0.1)
	player.teleport(Vector3(-2.5, 0.1, 0.0))
	for stage in range(1, 5):
		game_state.set_flag(StringName("village_stage_%d" % stage))
	manager().refresh_room()
	await seconds(0.3)
	check(ambience.rare_now() == [&"owl", &"dog"], "жители вернулись — слышна собака")
	var hammer := manager().current_room.find_child("HammerSound", true, false) as RoomSound
	hammer._wait = 0.0
	await seconds(0.1)
	hammer.player.stop()
	player.teleport(hammer.global_position)
	hammer._wait = 0.0
	await seconds(0.1)
