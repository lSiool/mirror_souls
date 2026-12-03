extends "res://tests/suite_base.gd"
## Комната-западня (§8.14) на полигоне combat_range: приманка, стены тумана, волны, награда, память.


func _init() -> void:
	start_room = &"combat_range"
	time_limit = 150.0
	watch_stuck = false


func body() -> void:
	var trap := room_node("Objects/TrapRoom") as TrapRoom
	var bait := room_node("Objects/BaitChest") as Chest
	var reward := room_node("Objects/RewardChest") as Chest
	var rats: Array[Dummy] = [room_node("Objects/TrapRat0") as Dummy, room_node("Objects/TrapRat1") as Dummy]
	var bandits: Array[Dummy] = [room_node("Objects/TrapHeavy") as Dummy, room_node("Objects/TrapKnife") as Dummy]
	player.hurtbox.invulnerable = true

	print("== До приманки тихо")
	check(trap.phase == TrapRoom.Phase.IDLE and not trap.is_closed(), "западня взведена, тумана нет")
	check(not rats[0].visible and rats[0].process_mode == Node.PROCESS_MODE_DISABLED and not bandits[0].visible,
		"враги спрятаны в укрытиях")
	check(not reward.visible, "награды не видно")
	await put(Vector3(-11.0, 0.1, 0.0))
	await walk_to(-3.0)
	await seconds(0.8)
	check(trap.phase == TrapRoom.Phase.IDLE and not rats[0].visible, "прошёл мимо укрытий — засады ждут приманку, сами не выходят")

	print("== Взял приманку")
	await put(bait.global_position + Vector3(0.6, 0.1, 0.8), -1.0)
	bait.interact(player)
	await frames(3)
	check(bait.opened and trap.phase == TrapRoom.Phase.FIGHT and trap.wave == 0, "сундук открыт — западня захлопнулась")
	await seconds(0.2)
	check(rats[0].visible and rats[0].state != Dummy.State.DORMANT and not rats[1].visible, "первый вышел сразу, второй — с шагом")
	await seconds(0.8)
	check(rats[1].visible and trap.is_closed(), "вторая крыса вышла, туман стоит")
	check(not bandits[0].visible, "вторая волна ещё ждёт")
	await put(Vector3(-20.0, 0.1, 0.0))
	await frames(4)
	check(player.global_position.x > -12.0, "за стену не уйти: туман вернул героя внутрь (x = %.1f)" % player.global_position.x)

	print("== Волны")
	for rat in rats:
		rat.health.take_damage(99999.0)
	await seconds(0.3)
	check(trap.phase == TrapRoom.Phase.PAUSE and trap.is_closed(), "первая волна пала — передышка, туман стоит")
	await seconds(TrapRoom.WAVE_PAUSE + 0.2)
	check(trap.wave == 1 and bandits[0].visible, "вторая волна пошла")
	await seconds(0.8)
	check(bandits[1].visible and bandits[1].state != Dummy.State.DORMANT and not reward.visible, "мародёры вышли из гробов")
	bandits[0].health.take_damage(99999.0)
	await seconds(0.4)
	check(trap.phase == TrapRoom.Phase.FIGHT, "пока жив хоть один — западня закрыта")
	bandits[1].health.take_damage(99999.0)
	await seconds(0.4)
	check(trap.phase == TrapRoom.Phase.CLEARED, "все пали — западня пройдена")
	check(reward.visible and reward.process_mode == Node.PROCESS_MODE_INHERIT, "награда открылась")
	await seconds(2.0)
	check(not trap.is_closed(), "туман растворился")
	await put(Vector3(-20.0, 0.1, 0.0))
	await frames(4)
	check(player.global_position.x < -15.0, "выход свободен")
	var had := GameState.echoes
	reward.interact(player)
	check(GameState.echoes == had + 150, "награду можно забрать")

	print("== Память")
	rooms._load_room(rooms.reality)
	await frames(4)
	trap = room_node("Objects/TrapRoom") as TrapRoom
	check(trap.phase == TrapRoom.Phase.CLEARED and (room_node("Objects/RewardChest") as Node3D).visible,
		"вернулся, не отдыхая: враги ещё убиты — западня не взводится, награда на месте")
	await put(Vector3(0.0, 0.1, 0.0))
	await seconds(0.5)
	check(not trap.is_closed(), "и тумана нет")
	GameState.killed.clear()
	rooms._load_room(rooms.reality)
	await frames(4)
	trap = room_node("Objects/TrapRoom") as TrapRoom
	check(trap.phase == TrapRoom.Phase.IDLE and not (room_node("Objects/TrapRat0") as Node3D).visible
		and not (room_node("Objects/RewardChest") as Node3D).visible, "после отдыха у осколка западня без флага взведена снова")

	print("== Флаг «пройдена» и западня без приманки")
	var objects := rooms.current_room.get_node("Objects")
	GameState.set_flag(&"suite_trap_done")
	var done := _make(objects, "DoneTrap", 30.0, &"suite_trap_done")
	await frames(4)
	check(done.phase == TrapRoom.Phase.CLEARED and objects.get_node_or_null("DoneTrapFoe") == null
		and (objects.get_node("DoneTrapPrize") as Node3D).visible, "с флагом: врага нет, награда видна, западня не взводится")
	var open := _make(objects, "OpenTrap", 46.0, &"suite_trap_open")
	await frames(4)
	var foe := objects.get_node("OpenTrapFoe") as Dummy
	check(open.phase == TrapRoom.Phase.IDLE and not foe.visible, "без приманки: ждёт героя в зале")
	await put(Vector3(46.0, 0.1, 0.0))
	await seconds(0.3)
	check(open.phase == TrapRoom.Phase.FIGHT and foe.visible and open.is_closed(), "вошёл в зал — западня захлопнулась")
	foe.health.take_damage(99999.0)
	await seconds(0.4)
	check(open.phase == TrapRoom.Phase.CLEARED and GameState.has_flag(&"suite_trap_open"), "пройдена — флаг поставлен")


func _make(objects: Node, trap_name: String, x: float, flag: StringName) -> TrapRoom:
	var foe := (load("res://actors/enemies/dummy.tscn") as PackedScene).instantiate() as Dummy
	foe.name = trap_name + "Foe"
	foe.position = Vector3(x + 2.0, 0.0, 0.0)
	foe.dormant = true
	objects.add_child(foe)
	var prize := Node3D.new()
	prize.name = trap_name + "Prize"
	prize.position = Vector3(x, 0.0, 0.0)
	objects.add_child(prize)
	var trap := TrapRoom.new()
	trap.name = trap_name
	trap.position = Vector3(x, 0.0, 0.0)
	trap.left_x = x - 5.0
	trap.right_x = x + 5.0
	trap.wave_1 = [NodePath("../" + foe.name)] as Array[NodePath]
	trap.reward = NodePath("../" + prize.name)
	trap.clear_flag = flag
	objects.add_child(trap)
	return trap
