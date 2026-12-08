extends "res://tests/suite_base.gd"
## Жетоны атаки (§6): в группе одновременно бьют не больше, чем разрешает комната, остальные ждут
## рядом и получают очередь; пока врагов не больше жетонов, бой идёт как без них.

const DUMMY := preload("res://actors/enemies/dummy.tscn")
const BUSY := [Dummy.State.WINDUP, Dummy.State.ATTACK, Dummy.State.RECOVER]

var _pack: Array[Dummy] = []
var _sampling := false
var _most_busy := 0
var _most_weight := 0
var _struck := {}
var _windups := 0
var _waited_far := false
var _was := {}


func _init() -> void:
	time_limit = 200.0
	# Болванки здесь подолгу ждут очереди нарочно.
	watch_stuck = false


func body() -> void:
	var tokens := rooms.attack_tokens
	check(tokens != null and AttackTokens.of(player) == tokens and tokens.capacity == 2,
		"жетоны живут у менеджера комнат, ёмкость — от комнаты")
	for node in get_tree().get_nodes_in_group("enemy"):
		node.free()
	await put(Vector3(0.0, 0.1, 0.0))

	print("== Четверо на одного: бьют по двое")
	_spawn([-3.0, -4.5, 3.0, 4.5])
	await _fight(30.0)
	check(_most_busy == 2, "одновременно в ударе — не больше двух (было %d)" % _most_busy)
	check(_struck.size() == 4, "очередь доходит до каждого: били %d из 4" % _struck.size())
	check(_waited_far, "ждущий отступает на свою дистанцию, а не стоит вплотную")
	check(_windups >= 12, "бой не замирает: %d замахов за 30 с" % _windups)
	check(not player.is_dead(), "герой цел (болванки не добивают)")

	print("== Двое: как без жетонов")
	_clear()
	_spawn([-3.0, 3.0])
	await _fight(14.0)
	var with_tokens := _windups
	check(_most_busy == 2, "двоим жетонов хватает: бьют оба сразу")
	_clear()
	tokens.capacity = 0
	_spawn([-3.0, 3.0])
	await _fight(14.0)
	check(absi(with_tokens - _windups) <= 2, "темп тот же: %d замахов с жетонами, %d без" % [with_tokens, _windups])

	print("== Комната без предела")
	_clear()
	_spawn([-3.0, -4.5, 3.0, 4.5])
	await _fight(12.0)
	check(_most_busy >= 3, "attack_tokens = 0 — толпа давит вся (%d разом)" % _most_busy)
	tokens.capacity = 2

	print("== Тяжёлый занимает оба жетона")
	_clear()
	_spawn([-3.0, 3.0, 4.5])
	_pack[0].attack_weight = 2
	await _fight(24.0)
	check(_most_weight <= 2 and _struck.size() == 3, "вес ударов разом — не больше ёмкости (%d), били все (%d)" % [_most_weight, _struck.size()])

	print("== Особый ход берёт жетон без спроса, босс — не берёт")
	_clear()
	_spawn([-3.0, 3.0, 4.5])
	await seconds(0.2)
	for enemy in _pack:
		enemy.on_revealed()
	check(tokens.attackers() == 3, "засада бьёт вся, жетонов не спрашивая (%d)" % tokens.attackers())
	_clear()
	_spawn([3.0])
	_pack[0].attack_weight = 0
	_pack[0].on_revealed()
	check(tokens.attackers() == 0 and tokens.request(_pack[0]), "вес 0 — жетонов не занимает и не ждёт")

	print("== Стрелки — своя очередь на двоих (решено 2026-12-08)")
	_clear()
	_spawn([-6.0, -7.5, -9.0, 6.0, 7.5, 9.0])
	for enemy in _pack:
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await seconds(AttackTokens.GAP + 0.1)
	var archers := _pack.slice(0, 3)
	var blades := _pack.slice(3, 6)
	check(tokens.ranged_capacity == 2 and tokens.request(archers[0], true) and tokens.request(archers[1], true)
		and not tokens.request(archers[2], true), "стреляют разом двое, третий ждёт")
	check(tokens.request(blades[0]) and tokens.request(blades[1]) and tokens.attackers() == 2 and tokens.attackers(true) == 2,
		"двое вблизи бьют вместе с двумя стрелками — очереди не мешают друг другу")
	tokens.release(blades[0])
	check(not tokens.request(archers[2], true), "удар мечника стрелку места не дал: стрелков всё ещё двое")
	tokens.release(archers[0])
	check(tokens.request(blades[2]) == false and not tokens.request(archers[2], true), "в каждой очереди — своя пауза после удара")
	await seconds(AttackTokens.GAP + 0.1)
	check(tokens.request(archers[2], true) and tokens.request(blades[2]), "после паузы оба ждущих получают жетоны")
	tokens.ranged_capacity = 0
	check(tokens.request(archers[0], true), "ranged_tokens = 0 — стрелков без предела")
	tokens.ranged_capacity = 2

	print("== Жетон возвращается")
	_clear()
	_spawn([-3.0, 3.0, 4.5])
	_pack[0].on_revealed()
	_pack[1].on_revealed()
	check(tokens.attackers() == 2 and not tokens.request(_pack[2]) and tokens.busy_for(_pack[2]), "третьему места нет")
	_pack[0].health.take_damage(99999.0)
	await frames(2)
	check(tokens.attackers() == 1, "погибший жетон вернул")
	_pack[1].free()
	check(tokens.attackers() == 0, "исчезнувший — тоже")
	await seconds(AttackTokens.GAP + 0.1)
	check(tokens.request(_pack[2]) and tokens.holds(_pack[2]), "после паузы очередь получает жетон")
	rooms._load_room(rooms.reality)
	check(tokens.attackers() == 0, "новая комната — жетоны свободны")
	_pack.clear()


func _spawn(xs: Array) -> void:
	for x: float in xs:
		var enemy := DUMMY.instantiate() as Dummy
		enemy.position = Vector3(x, 0.0, 0.0)
		enemy.non_lethal = true
		enemy.name = "Token%d" % _pack.size()
		rooms.current_room.get_node("Objects").add_child(enemy)
		# Болванки не умирают и не шатаются: считаем только очередь.
		enemy.health.max_health = 99999.0
		enemy.health.heal_full()
		_pack.append(enemy)


func _clear() -> void:
	for enemy in _pack:
		if is_instance_valid(enemy):
			enemy.free()
	_pack.clear()


func _fight(time: float) -> void:
	_most_busy = 0
	_most_weight = 0
	_windups = 0
	_waited_far = false
	_struck.clear()
	_was.clear()
	_sampling = true
	var left := time
	while left > 0.0:
		await seconds(0.5)
		left -= 0.5
		# Герой — мишень: стоит и не падает.
		player.health.heal_full()
		if player.is_dead():
			break
	_sampling = false


func _physics_process(delta: float) -> void:
	super(delta)
	if not _sampling:
		return
	var busy := 0
	var weight := 0
	for enemy in _pack:
		if is_instance_valid(enemy) and enemy.state in BUSY:
			busy += 1
			weight += enemy.attack_weight
	for enemy in _pack:
		if not is_instance_valid(enemy):
			continue
		var gap := absf(player.global_position.x - enemy.global_position.x)
		# Ждущий: в погоне, жетоны заняты, он в пределах своего удара — и отходит от героя, а не замахивается.
		var away := enemy.velocity.x * signf(enemy.global_position.x - player.global_position.x)
		if enemy.state == Dummy.State.CHASE and busy >= 2 and gap <= enemy.attack_range + 1.0 and away > 0.5:
			_waited_far = true
		if enemy.state == Dummy.State.WINDUP and _was.get(enemy) != Dummy.State.WINDUP:
			_windups += 1
			_struck[enemy] = true
		_was[enemy] = enemy.state
	_most_busy = maxi(_most_busy, busy)
	_most_weight = maxi(_most_weight, weight)
