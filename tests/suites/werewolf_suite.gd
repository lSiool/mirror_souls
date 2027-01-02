extends "res://tests/suite_base.gd"
## Встреча с оборотнем на площади (§6.3, §9.2): ждёт один, без растерзанного тела и не терзает никого;
## услышал героя — ревёт и вступает в бой. Бой по кругу: бежит → крадётся → бросается → серия → отскок.


func _init() -> void:
	start_room = &"village_square"
	time_limit = 120.0
	watch_stuck = false


func body() -> void:
	player.hurtbox.invulnerable = true

	print("== До боя")
	var wolf := room_node("Objects/Werewolf") as Werewolf
	check(wolf != null and wolf.state == Dummy.State.DORMANT and not wolf.engaged, "зверь ждёт на площади")
	check(wolf._model_pose() == EnemyModel.WOLF_STAND and wolf._model_span().is_empty(), "до боя просто стоит")
	var lost: Array = EnemyModel.OWN_CLIPS[EnemyModel.WEREWOLF_YOUNG].keys().filter(func(clip: StringName) -> bool: return not wolf.model.own_clips.has(clip))
	check(lost.is_empty(), "все движения на месте %s" % [lost])

	print("== Встреча")
	await put(Vector3(wolf.global_position.x - 7.0, 0.1, 0.0), 1.0)
	await seconds(Werewolf.ROAR_AFTER_NOTICE + 0.2)
	check(not wolf._model_span().is_empty() and wolf._model_span()[0] == EnemyModel.WOLF_ROAR, "ревёт своим движением")
	await seconds(Werewolf.ROAR_TIME - Werewolf.ROAR_AFTER_NOTICE + 0.1)
	check(wolf.engaged and wolf.state != Dummy.State.DORMANT, "зверь услышал героя и бросается")
	var music: RoomMusic = (get_tree().get_first_node_in_group(&"room_manager") as RoomManager).music
	check(music.track == &"boss_werewolf" and music.playing, "бой начался — тема оборотня")

	print("== Круг боя")
	# Герой стоит поодаль, пока зверь не бросится, потом — вплотную. Цель — каждый приём хотя бы раз.
	var seen := {}
	var blows := {}
	var away := 0.0
	for i in 60 * 60:
		await frames(1)
		player.restore()
		if wolf.state == Dummy.State.CHASE:
			if wolf._drop_t >= 0.0:
				seen[&"drop"] = true
			elif wolf.on_fours and absf(wolf.velocity.x) > 0.3:
				seen[&"stalk" if wolf._stalking else &"run"] = true
			if player.state == Player.State.MOVE and not player.lying:
				var side := 1.0 if wolf.global_position.x < 0.0 else -1.0
				var gap := 1.6 * wolf.facing if seen.has(Werewolf.Move.POUNCE) else side * (10.0 if not seen.has(&"run") else 5.5)
				player.global_position.x = wolf.global_position.x + gap
		elif wolf.state == Dummy.State.ATTACK:
			if wolf.move == Werewolf.Move.DODGE and not seen.has(wolf.move):
				away = wolf.global_position.x
			if wolf.move == Werewolf.Move.SERIES:
				blows[wolf.series[wolf._blow]] = true
			seen[wolf.move] = true
		elif wolf.move == Werewolf.Move.DODGE and wolf.state == Dummy.State.RECOVER:
			away = absf(wolf.global_position.x - away)
			break
	for what: Array in [[&"run", "бежит на четвереньках"], [&"stalk", "крадётся"], [Werewolf.Move.POUNCE, "бросается"],
			[Werewolf.Move.SERIES, "бьёт серией"], [Werewolf.Move.DODGE, "отскакивает"]]:
		check(seen.has(what[0]), what[1])
	check(away > 2.5 and away < 6.0 and wolf.on_fours, "отскочил на %.1f м, на четвереньках" % away)
	check(blows.size() >= 2, "удары в серии разные: %s" % [blows.keys()])

	print("== Зов")
	wolf.heed_call()
	await seconds(RoomMusic.BOSS_CUT + 0.2)
	check(music.track == &"" and not music.playing, "зов из леса — музыка оборвалась")

	print("== Смерть")
	# Падает и лежит, а не сплющивается, как фигура из примитивов; потом исчезает сам.
	await fresh(&"room_001")
	wolf = (load("res://actors/enemies/werewolf.tscn") as PackedScene).instantiate() as Werewolf
	rooms.current_room.add_child(wolf)
	wolf.global_position = player.global_position + Vector3(3.0, 0.2, 0.0)
	await seconds(0.5)
	wolf.health.take_damage(wolf.health.max_health * 2.0)
	await seconds(1.0)
	check(wolf.state == Dummy.State.DEAD and wolf._model_span()[0] == EnemyModel.WOLF_DEATH and wolf.visual.scale.y > 0.9, "падает своим движением")
	await seconds(Werewolf.DEATH_TIME + Werewolf.DEATH_LIES - 0.6)
	check(not is_instance_valid(wolf), "полежал и исчез")
