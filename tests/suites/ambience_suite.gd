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
	for id: StringName in RoomAmbience.SCENES:
		for layer: StringName in RoomAmbience.SCENES[id].base:
			check(ResourceLoader.exists(RoomAmbience.PATH % layer), "%s: есть петля %s" % [id, layer])
		for sound: StringName in RoomAmbience.SCENES[id].rare:
			check(RoomAmbience.variants(sound) > 0, "%s: есть звук %s" % [id, sound])
	for room_id: StringName in RoomAmbience.ROOMS:
		check(ResourceLoader.exists("res://world/rooms/%s.tscn" % room_id), "есть комната %s" % room_id)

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
	check(loops() == 2 and not is_instance_valid(fire), "огонь убран")
	check(absf(ambience.layers[&"wind"].volume_db - RoomAmbience.SCENES[&"after"].base[&"wind"]) < 0.5, "ветер на своей громкости")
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
	check(ambience._wait > RoomAmbience.SCENES[&"after"].gap.x - 1.0 and ambience._rare_player.playing, "пауза вышла — звук и новая пауза")

	print("== Дом и отражение")
	var wind: AudioStreamPlayer = ambience.layers[&"wind"]
	await manager().travel(&"village_house", ^"Spawns/FromStreet")
	check(ambience.layers.get(&"wind") == wind and wind.playing, "в доме тот же ветер")
	check(wall_hz() == RoomAmbience.WALLS_HZ, "в доме фон за стенами")

	print("== Зеркало")
	await manager().travel(&"room_001", ^"Spawns/PlayerStart")
	check(ambience.scene == &"", "в замке своего фона пока нет")
	var portal := manager().current_room.find_child("MirrorPortal", true, false) as MirrorPortal
	player.teleport(portal.get_entry_position())
	await seconds(0.2)
	check(portal.hum.volume_db > MirrorPortal.HUM_VOLUME_DB - 6.0, "у зеркала слышен гул: %.0f дБ" % portal.hum.volume_db)
	for expected: StringName in [&"mirror", &"mirror_back", &"mirror"]:
		await cross_mirror()
		check(ambience.scene == expected and manager().reality == &"mirror", "за зеркалом — %s" % expected)
		manager()._load_room(&"mirror")
		check(ambience.scene == expected, "комната пересобрана — отражение звучит то же")
		await cross_mirror()
		check(ambience.scene == &"" and manager().reality == RoomManager.NORMAL, "вернулся — отражение смолкло")
	portal = manager().current_room.find_child("MirrorPortal", true, false) as MirrorPortal
	player.teleport(portal.global_position - Vector3(MirrorPortal.HUM_REACH + 4.0, 0.0, 0.0))
	await seconds(0.1)
	check(portal.hum.volume_db <= RoomSound.SILENT_DB, "издалека гула нет")

	print("== Двор часовни")
	await manager().travel(&"chapel_yard", ^"Spawns/FromChapel")
	await seconds(RoomAmbience.FADE_OUT + 0.3)
	check(ambience.scene == &"yard" and ambience.layers.keys() == [&"breeze", &"crickets"], "двор — ветерок и сверчки")
	check(ambience.rare_now() == [&"owl"], "собаки нет, пока не вернулись жители")
	var camp := manager().current_room.find_child("CampSound", true, false) as RoomSound
	check(camp != null and camp.player.playing and camp.player.volume_db <= RoomSound.SILENT_DB, "костёр горит, издалека не слышен")
	player.teleport(camp.global_position)
	await seconds(0.1)
	check(camp.player.volume_db > camp.volume_db - 3.0, "у костра его слышно: %.0f дБ" % camp.player.volume_db)
	player.teleport(Vector3(-2.5, 0.1, 0.0))
	check(manager().current_room.find_child("HammerSound", true, false) == null, "молота нет, пока кузнец не куёт")
	for stage in range(1, 5):
		game_state.set_flag(StringName("village_stage_%d" % stage))
	manager().refresh_room()
	await seconds(0.3)
	check(ambience.rare_now() == [&"owl", &"dog"], "жители вернулись — слышна собака")
	var hammer := manager().current_room.find_child("HammerSound", true, false) as RoomSound
	check(hammer != null and not hammer.player.playing, "молот есть, сначала пауза")
	hammer._wait = 0.0
	await seconds(0.1)
	check(hammer.player.playing, "молот стучит, пока герой далеко")
	hammer.player.stop()
	player.teleport(hammer.global_position)
	hammer._wait = 0.0
	await seconds(0.1)
	check(not hammer.player.playing, "рядом с кузнецом молот молчит")
