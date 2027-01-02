class_name AttackTokens
extends Node
## Жетоны атаки (§6): в бою с группой одновременно замахиваются немногие, остальные держатся
## рядом и ждут очереди — у героя есть окно на каждого, а толпа не превращается в кашу.
##
## Узел живёт у RoomManager (группа attack_tokens); без него (витрины, инструменты) врагов
## никто не сдерживает. Ёмкость — Room.attack_tokens (ближний бой) и Room.ranged_tokens (броски, выстрелы), вес удара — EnemyData.attack_weight
## (рядовой 1, тяжёлый 2; 0 — жетонов не спрашивает и не занимает: босс).
## - Обычная атака из погони спрашивает request(): нет места — враг ждёт (Dummy._wait_turn).
## - Особые ходы (засада из-за стекла, удар хвостом, контрудар) жетон берут без спроса — take():
##   внезапность остаётся, но место занято, и остальные подождут.
## - Броски и выстрелы — отдельная очередь на ranged_capacity (2): стрелки бьют из-за спин ближних и им не мешают,
##   так что на героя разом идут двое вблизи и двое издали (решено автором 2026-12-08).
## - Первым получает жетон тот, кто ждёт дольше. Чужой жетон освободился — пауза GAP в своей очереди: окно герою;
##   выстрел ближних не задерживает, и наоборот.
## Пока врагов не больше, чем жетонов, бой идёт ровно как без них.

const GROUP := &"attack_tokens"
## Пауза между чужим ударом и своим, с.
const GAP := 0.4
## Жетон, который держат дольше, считается потерянным (враг завис, упал за край).
const SAFETY := 6.0
## Перестал спрашивать на столько секунд — из очереди выбыл.
const FORGET := 0.5

## Сколько весов ударов сразу; 0 и меньше — без предела.
var capacity := 2
## Сколько бросков и выстрелов сразу; 0 и меньше — без предела.
var ranged_capacity := 2

## враг → {weight, ranged, at}
var _holders := {}
## враг → {since, last}
var _waiting := {}
## Своя очередь (ranged: false — ближние, true — стрелки) → когда кончится пауза и кто её начал.
var _free_at := {false: 0.0, true: 0.0}
var _freed_by := {false: null, true: null}


static func of(node: Node) -> AttackTokens:
	return node.get_tree().get_first_node_in_group(GROUP) as AttackTokens if node.is_inside_tree() else null


func _ready() -> void:
	add_to_group(GROUP)


## Новая комната: никто ничего не держит.
func reset(room_capacity: int, room_ranged := 2) -> void:
	capacity = room_capacity
	ranged_capacity = room_ranged
	_holders.clear()
	_waiting.clear()
	_free_at = {false: 0.0, true: 0.0}
	_freed_by = {false: null, true: null}


## Можно ли врагу начать атаку сейчас. Да — жетон его (до release). Нет — он встал в очередь.
func request(enemy: Dummy, ranged := false) -> bool:
	if enemy.attack_weight <= 0 or _holders.has(enemy):
		return true
	_prune()
	var now := _now()
	if _fits(enemy, ranged) and _first_in_line(enemy, ranged) and (now >= _free_at[ranged] or _freed_by[ranged] == enemy):
		_waiting.erase(enemy)
		_holders[enemy] = {"weight": enemy.attack_weight, "ranged": ranged, "at": now}
		return true
	wait(enemy, ranged)
	return false


## Встать в очередь (или напомнить о себе), не прося жетон: ждёт поодаль, ещё не дошёл до своего удара. Без этого
## тот, кто только что бил, брал жетон снова, и остальные не дожидались никогда.
func wait(enemy: Dummy, ranged := false) -> void:
	var now := _now()
	if _waiting.has(enemy):
		_waiting[enemy].last = now
	else:
		_waiting[enemy] = {"since": now, "last": now, "ranged": ranged}


## Занято ли для него сейчас: подходить вплотную незачем. Очередь не трогает.
func busy_for(enemy: Dummy) -> bool:
	if enemy.attack_weight <= 0 or _holders.has(enemy):
		return false
	_prune()
	return not _fits(enemy, false)


## Жетон без спроса: атака уже началась (засада, особый ход).
func take(enemy: Dummy, ranged := false) -> void:
	if enemy.attack_weight <= 0 or _holders.has(enemy):
		return
	_waiting.erase(enemy)
	_holders[enemy] = {"weight": enemy.attack_weight, "ranged": ranged, "at": _now()}


func release(enemy: Dummy) -> void:
	if not _holders.has(enemy):
		return
	var ranged: bool = _holders[enemy].ranged
	_holders.erase(enemy)
	_free_at[ranged] = _now() + GAP
	_freed_by[ranged] = enemy


func holds(enemy: Dummy) -> bool:
	return _holders.has(enemy)


## Сколько врагов сейчас с жетоном ближней атаки / всего (для тестов и отладки).
func attackers(ranged := false) -> int:
	_prune()
	var count := 0
	for enemy: Dummy in _holders:
		if _holders[enemy].ranged == ranged:
			count += 1
	return count


func _fits(enemy: Dummy, ranged: bool) -> bool:
	if ranged:
		return ranged_capacity <= 0 or attackers(true) < ranged_capacity
	if capacity <= 0:
		return true
	var used := 0
	for other: Dummy in _holders:
		if not _holders[other].ranged:
			used += int(_holders[other].weight)
	# Тяжёлый, которому жетонов комнаты мало, всё равно бьёт, когда никто не бьёт.
	return used == 0 or used + enemy.attack_weight <= capacity


func _first_in_line(enemy: Dummy, ranged: bool) -> bool:
	var mine: float = _waiting[enemy].since if _waiting.has(enemy) else _now()
	for other: Dummy in _waiting:
		if other != enemy and _waiting[other].ranged == ranged and _waiting[other].since < mine:
			return false
	return true


func _prune() -> void:
	var now := _now()
	for enemy: Variant in _holders.keys():
		if not _alive(enemy) or now - float(_holders[enemy].at) > SAFETY:
			_holders.erase(enemy)
	for enemy: Variant in _waiting.keys():
		if not _alive(enemy) or now - float(_waiting[enemy].last) > FORGET:
			_waiting.erase(enemy)


func _alive(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and (enemy as Dummy).is_inside_tree() and (enemy as Dummy).state != Dummy.State.DEAD


func _now() -> float:
	return Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
