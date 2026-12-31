extends "res://tests/suite_base.gd"
## Живая деревня (§8.3): до каждого места и двери есть путь, распорядок ведёт крестьян из комнаты в комнату, никто не
## застревает, с ними можно поговорить, мечом их можно распугать — и они вернутся к делам.

const ROOMS: Array[StringName] = [&"village_street", &"village_square", &"chapel_yard"]
const NEXT := {&"village_street": [&"village_square", &"farmyard"], &"village_square": [&"village_street", &"chapel_yard"],
	&"chapel_yard": [&"village_square", &"cemetery_gate"], &"farmyard": [&"village_street"], &"cemetery_gate": [&"chapel_yard"]}


func _init() -> void:
	start_room = &"chapel_yard"
	time_limit = 300.0
	VillageLife.fixed_seed = 7


func life() -> VillageLife:
	return rooms.current_room.find_child("VillageLife", true, false) as VillageLife


## В комнату, и дождаться, пока там оживут.
func enter(room: StringName) -> void:
	await rooms.travel(room, NodePath("Spawns/%s" % {
		&"village_street": "FromHouse", &"village_square": "FromChapel", &"chapel_yard": "FromForest"}[room]))
	await alive()


func alive() -> void:
	for i in 60:
		if life() == null or life().is_alive():
			break
		await frames(1)
	await frames(2)


func until(done: Callable, limit := 40.0) -> bool:
	var left := limit
	while not done.call() and left > 0.0:
		await get_tree().physics_frame
		left -= 1.0 / 60.0
	return done.call()


## Мгновение, когда у жителя идёт строка index распорядка и до её конца left секунд.
func moment(id: StringName, index: int, left: float) -> float:
	var who := VillagerData.by_id(id)
	var at := -left - who.starts_at * 60.0
	for i in index + 1:
		at += who.plan[i].minutes * 60.0
	return fposmod(at, who.circle())


func body() -> void:
	print("-- Распорядки")
	var acts_here := {}
	for who in VillagerData.all():
		var steps := true
		for i in who.plan.size():
			var room: StringName = who.plan[i].room
			var next: StringName = who.plan[(i + 1) % who.plan.size()].room
			steps = steps and (room == next or next in NEXT[room])
			if room in ROOMS and not who.plan[i].has("home"):
				acts_here.get_or_add(room, []).append([who.id, who.plan[i].do])
		check(steps, "%s ходит только через соседние комнаты" % who.id)
		check(not who.lines.is_empty() and not who.greetings().is_empty() and not who.startled.is_empty(), "%s есть что сказать" % who.id)

	print("-- Пока не отстроились")
	await alive()
	check(life().crowd.is_empty(), "до конца пожара во дворе никого")
	GameState.set_flag(&"fire_out")
	GameState.play_seconds = 5.0 * 60.0
	rooms.refresh_room()
	await alive()
	check(life().crowd.keys() == [&"old_man", &"cook", &"boy"], "после пожара — трое у костра: %s" % [life().crowd.keys()])
	GameState.set_flag(&"shard_chapel_yard")
	for i in range(1, 5):
		GameState.set_flag(StringName("village_stage_%d" % i))
	GameState.set_flag(&"herbalist_rescued")

	print("-- Пути")
	for room in ROOMS:
		await enter(room)
		var nav := life().nav
		var from := nav.on_ground(life().doors[0].global_position)
		var lost := PackedStringArray()
		for place: Node3D in (life().spots as Array) + (life().doors as Array):
			if not nav.reaches(from, place.global_position):
				lost.append(place.name)
		check(lost.is_empty(), "%s: до каждого места и двери есть путь %s" % [room, lost])
		check(life().spots.all(func(s: VillageSpot) -> bool: return VillagerActs.ACTS.has(s.act)), "все занятия известны")
		var idle := PackedStringArray()
		for pair: Array in acts_here[room]:
			for act: StringName in pair[1]:
				if act != &"loiter" and not life().spots.any(func(s: VillageSpot) -> bool: return s.act == act):
					idle.append("%s:%s" % [pair[0], act])
		check(idle.is_empty(), "для каждого дела есть место %s" % idle)
		for who in VillagerData.all():
			for block in who.plan:
				if block.room == room and block.has("home"):
					check(life().house(block.home) != null, "у %s есть дом" % who.id)

	await walks_between_rooms()
	await talks()
	await scares()
	await boy_trails()
	await busy_day()


func walks_between_rooms() -> void:
	print("-- С площади во двор")
	GameState.play_seconds = moment(&"old_man", 1, 1.0)
	await enter(&"village_square")
	check(life().crowd.has(&"old_man"), "старик на площади")
	var old_man: Villager = life().crowd[&"old_man"]
	Engine.time_scale = 5.0
	check(await until(func() -> bool: return is_instance_valid(old_man) and old_man.door != null), "пора — встал и пошёл")
	check(old_man.door.leads_to == &"chapel_yard", "к двери во двор")
	check(await until(func() -> bool: return not life().crowd.has(&"old_man"), 90.0), "дошёл и вышел")
	Engine.time_scale = 1.0
	await enter(&"chapel_yard")
	check(life().crowd.has(&"old_man"), "во дворе он уже есть")
	old_man = life().crowd[&"old_man"]
	check(old_man.global_position.x < -25.0 and old_man.state == Villager.State.WALK, "и герой, выйдя следом, застал его у входа")


func talks() -> void:
	print("-- Разговоры")
	GameState.play_seconds = moment(&"cook", 0, 200.0)
	await enter(&"chapel_yard")
	var cook: Villager = life().crowd[&"cook"]
	for one: Villager in life().crowd.values():      # рядом сидят и другие: слушаем именно её
		if one != cook:
			one.set_process(false)
			one.enabled = false
	await put(Vector3(cook.global_position.x + 0.3, 0.1, 0.0))
	await frames(5)
	var said := await hear()
	check(said == cook.data.chapters[0].lines[0], "погорелица говорит о том, что случилось: %s" % said)
	check(GameState.has_flag(&"heard_villager_cook_herbalist_rescued_0"), "услышанное помнится за ней, а не за комнатой")
	check(cook.state != Villager.State.TALK, "договорили — вернулась к делу")
	for one: Villager in life().crowd.values():
		one.set_process(true)
	var boy: Villager = life().crowd.get(&"boy", life().crowd[&"old_man"])
	life().break_chat(cook)
	life().break_chat(boy)
	life().start_chat(cook, boy)
	await frames(2)
	check(cook.state == Villager.State.CHAT and boy.state == Villager.State.CHAT, "соседи болтают")
	cook.startle(player.global_position)
	check(boy.state != Villager.State.CHAT and cook.state == Villager.State.STARTLED, "один шарахнулся — разговор оборван")
	for i in 60:
		var talk := VillageTalk.pick(&"boy", &"cook", life().rng)
		if talk.is_empty() or not VillageTalk.TALKS.any(func(t: Dictionary) -> bool: return t.lines == talk.lines and t.has("who")):
			check(false, "ребёнку достался взрослый разговор")
			break


func scares() -> void:
	print("-- Меч и враг")
	GameState.play_seconds = moment(&"cook", 0, 200.0)
	await enter(&"chapel_yard")
	var cook: Villager = life().crowd[&"cook"]
	await put(Vector3(cook.global_position.x - 1.0, 0.1, 0.0))
	await tap("attack")
	await frames(4)
	check(cook.state == Villager.State.STARTLED, "махнул мечом рядом — шарахнулась")
	for i in 3:
		await seconds(0.8)
		await tap("attack")
	check(cook.hiding, "не унимается — бежит прятаться")
	await put(Vector3(-14.0, 0.1, 0.0))
	Engine.time_scale = 4.0
	check(await until(func() -> bool: return cook.state == Villager.State.HIDDEN), "спряталась")
	check(not cook.enabled and not cook.visible, "говорить не с кем")
	check(await until(func() -> bool: return cook.state != Villager.State.HIDDEN and cook.visible and not cook.hiding), "стихло — вышла")
	Engine.time_scale = 1.0
	var rat: Dummy = load("res://actors/enemies/rat.tscn").instantiate()
	rat.position = Vector3(16.0, 0.1, 0.0)
	rooms.current_room.get_node("Objects").add_child(rat)
	rat.set_physics_process(false)
	rat.state = Dummy.State.CHASE
	await seconds(1.0)
	var near := life().crowd.values().filter(func(v: Villager) -> bool: return v.global_position.distance_to(rat.global_position) < VillageLife.FOE_RANGE)
	check(near.all(func(v: Villager) -> bool: return v.hiding or v.state == Villager.State.HIDDEN), "враг во дворе — все по домам, и смелые")
	rat.free()


func boy_trails() -> void:
	print("-- Мальчишка увязался")
	GameState.play_seconds = moment(&"boy", 0, 100.0)
	await enter(&"chapel_yard")
	var boy: Villager = life().crowd[&"boy"]
	for one: Villager in life().crowd.values():
		life().break_chat(one)
		one.chat_wait = 60.0
	await put(Vector3(boy.global_position.x, 0.1, 0.0), -1.0)
	boy._trail_wait = 0.0
	await walk_to(player.global_position.x - 7.0)
	check(boy.trailing, "герой прошёл мимо — пошёл следом")
	await seconds(1.5)
	check(boy.global_position.distance_to(player.global_position) < 3.5, "держится за спиной")
	check(await until(func() -> bool: return not boy.trailing, 15.0), "наскучило — вернулся к своим играм")


## Две минуты жизни в каждой комнате при полной деревне: никто не застрял, не сошёл с полотна, места не делят.
func busy_day() -> void:
	print("-- День в деревне")
	var chats := 0
	for room in ROOMS:
		GameState.play_seconds = 240.0 if room == &"village_square" else 60.0
		await enter(room)
		var nav := life().nav
		await put(Vector3(rooms.current_room.center_x, 1.4 if room == &"village_street" else 0.1, 0.0))
		Engine.time_scale = 8.0
		var off := {}
		var still := {}
		var acts := {}
		var met := 0
		var worst := 0.0
		for i in 60 * 60 * 2 / 8 / 10:
			await frames(10)
			met = maxi(met, life().crowd.size())
			chats += life()._chats.size()
			for one: Villager in life().crowd.values():
				var was: Array = still.get(one, [Vector3.INF, 0])
				var stands: bool = one.state == Villager.State.WALK and one.global_position.distance_to(was[0]) < 0.05
				still[one] = [one.global_position, was[1] + 1 if stands else 0]
				worst = maxf(worst, still[one][1])
				if one.state == Villager.State.ACT:
					acts[one.act] = acts.get(one.act, 0) + 1
				if absf(one.global_position.y - nav.ground_at(one.global_position.x)) > 0.05 or one.global_position.z > 0.9:
					off[one.data.id] = one.global_position
			var taken := life().spots.filter(func(s: VillageSpot) -> bool: return s.taken_by != null)
			for s: VillageSpot in taken:
				if s.taken_by.spot != s:
					off[s.name] = s.taken_by.name
		Engine.time_scale = 1.0
		print("   %s: разом до %d, дольше всего стоял на ходу %.0f с; дела %s" % [room, met, worst * 10.0 * 8.0 / 60.0, acts])
		check(off.is_empty(), "%s: все на земле и на своих местах %s" % [room, off])
		check(worst * 10.0 * 8.0 / 60.0 < 9.0, "никто не застрял на ходу")
		check(met >= 2 and acts.size() >= 3, "разные люди за разными делами")
		check(acts.get(&"loiter", 0) * 5 < acts.values().reduce(func(a: int, b: int) -> int: return a + b), "без дела почти не стоят")
	check(chats > 0, "соседи сами заговаривают друг с другом")
