extends "res://tests/suite_base.gd"
## Музыка комнат (RoomMusic): тема по сцене, тот же трек не прерывается, после пожара — тишина и тема деревни.


func _init() -> void:
	start_room = &"village_street"
	time_limit = 60.0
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
