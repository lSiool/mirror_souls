class_name AttackTokens
extends Node
## Жетоны атаки (§6): в бою с группой одновременно замахиваются немногие, остальные держатся
## рядом и ждут очереди — у героя есть окно на каждого, а толпа не превращается в кашу.
##
## Узел живёт у RoomManager (группа attack_tokens); без него (витрины, инструменты) врагов
## никто не сдерживает. Ёмкость — Room.attack_tokens, вес удара — EnemyData.attack_weight
## (рядовой 1, тяжёлый 2; 0 — жетонов не спрашивает и не занимает: босс).
## - Обычная атака из погони спрашивает request(): нет места — враг ждёт (Dummy._wait_turn).
## - Особые ходы (засада из-за стекла, удар хвостом, контрудар) жетон берут без спроса — take():
##   внезапность остаётся, но место занято, и остальные подождут.
## - Броски и выстрелы — отдельная очередь на RANGED_CAP: стрелок не мешает ближним, а двое не кидают разом.
## - Первым получает жетон тот, кто ждёт дольше. Чужой жетон освободился — пауза GAP: окно герою.
## Пока врагов не больше, чем жетонов, бой идёт ровно как без них.

const GROUP := &"attack_tokens"
const RANGED_CAP := 1
## Пауза между чужим ударом и своим, с.
const GAP := 0.4
## Жетон, который держат дольше, считается потерянным (враг завис, упал за край).
const SAFETY := 6.0
## Перестал спрашивать на столько секунд — из очереди выбыл.
const FORGET := 0.5

## Сколько весов ударов сразу; 0 и меньше — без предела.
var capacity := 2

## враг → {weight, ranged, at}
var _holders := {}
## враг → {since, last}
var _waiting := {}
var _free_at := 0.0
var _freed_by: Dummy


static func of(node: Node) -> AttackTokens:
	return node.get_tree().get_first_node_in_group(GROUP) as AttackTokens if node.is_inside_tree() else null


func _ready() -> void:
	add_to_group(GROUP)


## Новая комната: никто ничего не держит.
func reset(room_capacity: int) -> void:
	capacity = room_capacity
	_holders.clear()
	_waiting.clear()
	_free_at = 0.0
	_freed_by = null


## Можно ли врагу начать атаку сейчас. Да — жетон его (до release). Нет — он встал в очередь.
func request(enemy: Dummy, ranged := false) -> bool:
	if enemy.attack_weight <= 0 or _holders.has(enemy):
		return true
	_prune()
	var now := _now()
	if _fits(enemy, ranged) and _first_in_line(enemy, ranged) and (now >= _free_at or _freed_by == enemy):
		_waiting.erase(enemy)
		_holders[enemy] = {"weight": enemy.attack_weight, "ranged": ranged, "at": now}
		return true
	if _waiting.has(enemy):
		_waiting[enemy].last = now
	else:
		_waiting[enemy] = {"since": now, "last": now, "ranged": ranged}
	return false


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
	_holders.erase(enemy)
	_free_at = _now() + GAP
	_freed_by = enemy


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
		return attackers(true) < RANGED_CAP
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
