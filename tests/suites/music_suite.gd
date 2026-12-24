extends "res://tests/suite_base.gd"
## Музыка комнат (RoomMusic): тема по сцене, тот же трек не прерывается, после пожара — тишина и тема деревни.


func _init() -> void:
	start_room = &"village_street"
	time_limit = 90.0
	watch_stuck = false


func music_players() -> int:
	return manager().music.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer).size()


func manager() -> RoomManager:
	return get_tree().get_first_node_in_group(&"room_manager") as RoomManager


func body() -> void:
	print("== Таблица")
	var names: Array = RoomMusic.ROOMS.values() + [RoomMusic.COMMON, RoomMusic.BURNING]
	for id: StringName in names:
		check(ResourceLoader.exists(RoomMusic.PATH % id), "есть трек %s" % id)
	for room_id: StringName in RoomMusic.ROOMS:
		check(ResourceLoader.exists("res://world/rooms/%s.tscn" % room_id), "есть комната %s" % room_id)

	print("== Пожар")
	var music: RoomMusic = manager().music
	check(manager().current_room.is_burning() and music.track == &"village_fire", "горящая улица — тема пожара")
	await seconds(0.3)
	check(music.playing, "тема играет")
	var first := music._player
	manager().refresh_room()
	await seconds(0.3)
	check(music._player == first and first.playing, "комната пересобрана — тот же трек не прерван")

	print("== Огонь стих")
	game_state.set_flag(&"fire_out")
	manager().refresh_room()
	await seconds(1.0)
	check(music.track == &"village" and not music.playing, "сначала тишина")
	await seconds(RoomMusic.AFTER_FIRE_PAUSE + RoomMusic.FADE_IN)
	check(music.playing and absf(music._player.volume_db - RoomMusic.VOLUME_DB) < 0.5, "вступила тема деревни")
	check((music._player.stream as AudioStreamOggVorbis).loop, "тема играет по кругу")
	check(music_players() == 1, "старый трек убран")

	print("== Быстрая смена")
	music.play(&"village_run")
	music.play(&"room_music")
	await seconds(RoomMusic.FADE_OUT + RoomMusic.FADE_IN)
	check(music.track == &"room_music" and music.playing and music_players() == 1, "две смены подряд — играет только последний")

	print("== Тема босса")
	for id: StringName in RoomMusic.BOSSES:
		for theme: Dictionary in RoomMusic.BOSSES[id]:
			var stream := load(RoomMusic.PATH % theme.track) as AudioStreamOggVorbis
			check(stream != null and theme.fight < theme.loop and theme.loop + 30.0 < stream.get_length(), "%s: появление, бой, петля по порядку" % theme.track)
	var smith: Array = range(1, 5).map(func(n: int) -> StringName: return RoomMusic.boss_theme(&"blacksmith", n).track)
	check(smith == [&"boss_blacksmith_1", &"boss_blacksmith_2", &"boss_blacksmith_1", &"boss_blacksmith_2"], "Кузнец: темы по очереди на разных попытках")
	var heard: Array = range(1, 8).map(RoomMusic.has_opening)
	check(heard == [true, true, false, true, false, true, false], "появление: первые две попытки, дальше через раз: %s" % [heard])

	await boss_fight(1, true)
	await boss_fight(2, true)
	await boss_fight(3, false)
	check(manager().music.track == &"" and music_players() == 0, "бой кончился — тишина")
	game_state.set_flag(&"fire_out")
	manager().refresh_room()
	await seconds(1.0)
	check(manager().music.track == &"village" and not manager().music.playing, "после зверя и пожара — сначала тишина")
	await seconds(RoomMusic.AFTER_FIRE_PAUSE)
	check(manager().music.playing, "потом тема деревни")

	print("== Кузнец: гибель героя и новая попытка")
	await fresh(&"cursed_village")
	for attempt in [1, 2, 3]:
		var place := manager().music.track
		Events.boss_engaged.emit(room_node("Objects/Blacksmith") as Dummy)
		await seconds(0.3)
		check(manager().music.track == RoomMusic.boss_theme(&"blacksmith", attempt).track and manager().music.playing, "попытка %d: %s" % [attempt, manager().music.track])
		# Так же комнату собирает заново гибель героя.
		manager()._load_room(&"normal")
		await seconds(0.3)
		check(manager().music.track == place, "комната заново — музыка места")
	await second_phase()
	Events.boss_engaged.emit(room_node("Objects/Blacksmith") as Dummy)
	await seconds(0.2)
	Events.enemy_killed.emit(room_node("Objects/Blacksmith") as Dummy)
	check(manager().music.track == &"" and not manager().music.playing, "Кузнец побеждён — тишина")


## Кузнец меняет фазу: тема глохнет, с ударом вступает другой трек; хор — только в первый раз.
func second_phase() -> void:
	print("== Кузнец: вторая фаза")
	var music: RoomMusic = manager().music
	for theme: Dictionary in RoomMusic.SECOND_PHASE[&"blacksmith"]:
		var stream := load(RoomMusic.PATH % theme.track) as AudioStreamOggVorbis
		check(stream != null and theme.loop > 6.0 and theme.loop + 30.0 < stream.get_length(), "%s: петля обходит фразу хора" % theme.track)
	var heard: Array[StringName] = []
	for time in 4:
		var smith := room_node("Objects/Blacksmith") as Dummy
		Events.boss_engaged.emit(smith)
		await seconds(0.2)
		var before := music.track
		Events.boss_phase_changing.emit(smith)
		await seconds(RoomMusic.VEIL_FADE + 0.2)
		check(music.track == before and music._player.bus == RoomMusic.VEIL and music._player.volume_db < -50.0, "сцена перехода: музыка заглохла (%.0f дБ)" % music._player.volume_db)
		Events.boss_phase_begun.emit(smith)
		await seconds(0.3)
		heard.append(music.track)
		check(music.playing and music._player.bus == &"Master" and music._player.volume_db == RoomMusic.VOLUME_DB, "удар: сразу в полную силу звучит %s" % music.track)
		manager()._load_room(&"normal")
		await seconds(0.3)
	check(heard[0] == &"boss_blacksmith_phase2_1" and heard.count(heard[0]) == 1, "с хором — только в первый раз: %s" % [heard])
	check(heard[1] != heard[2] and heard[2] != heard[3], "дальше два других по очереди")


## Бой с оборотнем на площади: сигналы те же, что шлёт он сам.
func boss_fight(attempt: int, opening: bool) -> void:
	if attempt == 1:
		await fresh(&"village_square")
	var music: RoomMusic = manager().music
	var wolf := room_node("Objects/Werewolf") as Werewolf
	Events.boss_engaged.emit(wolf)
	await seconds(0.4)
	var theme := RoomMusic.boss_theme(&"werewolf", attempt)
	var at := music._player.get_playback_position()
	check(music.track == theme.track and music.playing, "попытка %d: звучит тема зверя" % attempt)
	check(game_state.boss_tries.get(&"werewolf") == attempt, "попытка %d сосчитана" % attempt)
	check((at < 3.0) if opening else (at >= theme.fight and at < theme.fight + 3.0), "попытка %d: начало с %.1f с" % [attempt, at])
	Events.boss_engaged.emit(wolf)
	check(game_state.boss_tries.get(&"werewolf") == attempt, "повторный сигнал того же боя не считается")
	if attempt == 3:
		music._player.seek(music._player.stream.get_length() - 0.3)
		await seconds(1.0)
		at = music._player.get_playback_position()
		check(music.playing and at >= theme.loop and at < theme.loop + 3.0, "с конца — в середину боя, не в появление: %.1f с" % at)
	Events.boss_left.emit(wolf)
	await seconds(RoomMusic.BOSS_CUT + 0.2)
