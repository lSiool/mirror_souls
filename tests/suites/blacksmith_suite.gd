extends "res://tests/suite_base.gd"
## Удар сверху Кузнеца (§6.3): своим клипом (EnemyModel.SMITH_SLAM, файла в git нет — лицензия) и без него, позой под
## молотом. Навершие приходит в пол к удару, следующий в серии снова поднимает молот, молот всегда в руке.
## Боковой и таран — набор blacksmith_moves.

var smith: Blacksmith


func _init() -> void:
	start_room = &"cursed_village"
	time_limit = 90.0


func body() -> void:
	player.hurtbox.invulnerable = true
	smith = room_node("Objects/Blacksmith") as Blacksmith
	await put(Vector3(smith.global_position.x - 5.0, 0.1, 0.0), 1.0)
	for i in 600:
		if smith._engaged:
			break
		await get_tree().physics_frame
	check(smith._engaged, "Кузнец встал")
	var music: RoomMusic = (get_tree().get_first_node_in_group(&"room_manager") as RoomManager).music
	check(music.track == &"boss_blacksmith_1" and music.playing, "встал — вступила его тема")
	smith.chase_speed = 0.0
	print("== Вторая фаза прямо из удара")
	await strike([Blacksmith.Blow.SLAM], 1.5)
	smith._transition()
	var gap := 0.0
	for i in 600:
		# Раз за кадр отрисовки: скелет и молот в руке обновляются в нём.
		await get_tree().process_frame
		await get_tree().physics_frame
		gap = maxf(gap, smith.weapon_gap())
		if not smith._scene_running:
			break
	check(gap < 0.02, "падает на колено с молотом в руке (разрыв до %.3f м)" % gap)
	check(not smith._scene_running, "вторая фаза началась")
	check(Sfx.history.count(&"smith_spirit") == 1 and Sfx.variants(&"smith_spirit") >= 2, "полёт духа слышен один раз")
	check(music.track == &"boss_blacksmith_phase2_1" and music.playing, "со второй фазой вступил её трек (%s)" % music.track)

	var with_clip := smith.model.own_clips.has(EnemyModel.SMITH_SLAM)
	if with_clip:
		await slams("клипом", true)
		# Дать ему выйти из клипа — потом отключаем.
		await seconds(EnemyModel.CLIP_OUT + 0.2)
		smith.model.own_clips = {}
		smith.model._clip_grip = null
	else:
		print("   (клипа удара на диске нет — проверяется только поза под молотом)")
	await slams("без клипа", false)

	print("== Удар прерван")
	await strike([Blacksmith.Blow.SLAM], 0.6)
	smith._set_state(Dummy.State.OFF_BALANCE)
	await seconds(1.4)
	check(not smith.model.clip_leads and smith.weapon_gap() < 0.05, "сбит в замахе: молот в руке, клип отпустил")


## Начать серию и подождать.
func strike(blows: Array, wait: float) -> void:
	for i in 600:
		if smith.state == Dummy.State.CHASE:
			break
		await get_tree().physics_frame
	# Середина арены: у края герой встал бы за дверью и комната сменилась.
	smith.global_position.x = 4.0
	await put(Vector3(0.5, 0.1, 0.0), 1.0)
	var chain: Array[Blacksmith.Blow] = []
	chain.assign(blows)
	smith._begin(chain, -1.0)
	await seconds(wait)


func slams(how: String, by_clip: bool) -> void:
	print("== Два удара сверху: ", how)
	await strike([Blacksmith.Blow.SLAM, Blacksmith.Blow.SLAM_HELD], 0.0)
	var tops: Array[float] = []
	var hits: Array[float] = []
	var top := 0.0
	var gap := 0.0
	var led := false
	var last := smith.state
	for i in 900:
		await get_tree().physics_frame
		# Неуязвимость снимает вздрог, а гибель героя перезагрузит комнату.
		player.health.current = player.health.max_health
		var head := smith.hammer_head.global_position.y - smith.global_position.y
		gap = maxf(gap, smith.weapon_gap())
		led = led or smith.model.clip_leads
		if smith.state == Dummy.State.WINDUP:
			top = maxf(top, head)
		elif smith.state == Dummy.State.ATTACK and smith._state_time > 0.08 and top > 0.0:
			tops.append(top)
			hits.append(head)
			top = 0.0
		if last == Dummy.State.RECOVER and smith.state == Dummy.State.CHASE:
			break
		last = smith.state
	check(led == by_clip, "молот ведёт %s" % ("клип" if by_clip else "поза"))
	check(tops.size() == 2 and tops.min() > 3.0, "оба раза молот поднят над головой (%s м)" % str(tops))
	check(hits.size() == 2 and hits.max() < 1.0, "оба раза навершие у пола в начале удара (%s м)" % str(hits))
	check(gap < 0.15, "молот в руке всю серию (разрыв до %.2f м)" % gap)
