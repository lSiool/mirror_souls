extends "res://tests/suite_base.gd"
## Данные врага в ресурсе (EnemyData, §6.3): ресурс применяется к врагу, свойства экземпляра
## в комнате остаются поверх, враг без ресурса живёт на своих экспортах.


func _init() -> void:
	time_limit = 90.0


func body() -> void:
	print("== Ресурс применяется")
	var rat := EnemyData.by_id(&"rat")
	check(rat != null and rat.max_poise == 12.0 and not rat.parry_allowed and rat.creature == CreatureKind.Kind.BEAST,
		"data/enemies/rat.tres читается по имени")
	check(EnemyData.by_id(&"crawler_riposte") == null and EnemyData.by_id(&"нет_такого") == null,
		"чужой ресурс и пустое имя — null, а не ошибка")
	var one := (load("res://actors/enemies/rat.tscn") as PackedScene).instantiate() as Dummy
	check(one.data == rat and one.max_poise == 12.0 and one.echoes == 6 and not one.armored_attack,
		"сцена крысы берёт числа из ресурса")
	one.free()

	print("== Свойства экземпляра — поверх ресурса")
	# Отражённый солдат комнаты-прототипа: та же болванка, но комната задаёт ему свои числа.
	var room := (load("res://world/rooms/room_001.tscn") as PackedScene).instantiate()
	var tough := room.get_node("Objects/MirrorSoldier") as Dummy
	var plain := room.get_node("Objects/Soldier") as Dummy
	check(tough.data != null and tough.data.max_poise == 50.0 and tough.max_poise == 120.0 and tough.turn_time == 0.1
		and not tough.backstab_allowed, "числа, заданные комнатой, остаются поверх ресурса (стойкость %.0f)" % tough.max_poise)
	check(plain.data == tough.data and plain.max_poise == 50.0 and plain.backstab_allowed, "соседняя болванка — с числами ресурса")
	room.free()
	var knight := (load("res://actors/enemies/vampire.tscn") as PackedScene).instantiate() as Dummy
	check(knight.data.id == &"vampire" and knight.unholy and knight.creature == CreatureKind.Kind.VAMPIRE
		and knight.max_poise == 40.0, "сцена-наследник (вампир от болванки) получает свой ресурс, а не болванки")
	knight.free()

	print("== Замена и отсутствие ресурса")
	var bare := Dummy.new()
	check(bare.data == null and bare.max_poise == 50.0 and bare.attack_weight == 1, "без ресурса — числа экспортов")
	bare.max_poise = 77.0
	bare.data = EnemyData.by_id(&"blacksmith")
	check(bare.max_poise == 300.0 and bare.rank == Dummy.Rank.BOSS and bare.attack_weight == 0
		and bare.blind_resistance == 0.5, "ресурс, заданный позже, перекрывает числа типа")
	bare.data = null
	check(bare.max_poise == 300.0, "снятый ресурс ничего не сбрасывает")
	bare.free()

	print("== Каждое поле ресурса есть у врага")
	var probe := Dummy.new()
	var data := EnemyData.new()
	var missing: Array[StringName] = []
	for field in EnemyData.FIELDS:
		if not field in probe or not field in data:
			missing.append(field)
	check(missing.is_empty(), "поля EnemyData.FIELDS есть и у ресурса, и у Dummy %s" % [missing])
	probe.free()
