extends "res://tests/suite_base.gd"
## Встреча с оборотнем на площади (§6.3, §9.2): ждёт один, без растерзанного тела и не терзает никого;
## услышал героя — ревёт и вступает в бой.


func _init() -> void:
	start_room = &"village_square"
	time_limit = 60.0
	watch_stuck = false


func body() -> void:
	player.hurtbox.invulnerable = true

	print("== До боя")
	var wolf := room_node("Objects/Werewolf") as Werewolf
	check(wolf != null and wolf.state == Dummy.State.DORMANT and not wolf.engaged, "зверь ждёт на площади")
	check(room_node("Burning") != null and room_node("Burning/Victim") == null, "деревня горит, тела рядом со зверем нет")
	check(wolf._model_pose() != &"Beast_Maul", "до боя никого не терзает")

	print("== Встреча")
	await put(Vector3(wolf.global_position.x - 7.0, 0.1, 0.0), 1.0)
	await seconds(1.2 + maxf(wolf._roar_time - Werewolf.ROAR_TIME, 0.0))
	check(wolf.engaged and wolf.state != Dummy.State.DORMANT, "зверь услышал героя и бросается")
	var music: RoomMusic = (get_tree().get_first_node_in_group(&"room_manager") as RoomManager).music
	check(music.track == &"boss_werewolf" and music.playing, "бой начался — тема оборотня")

	print("== Зов")
	wolf.heed_call()
	await seconds(RoomMusic.BOSS_CUT + 0.2)
	check(music.track == &"" and not music.playing, "зов из леса — музыка оборвалась")
