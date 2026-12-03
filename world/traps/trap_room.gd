class_name TrapRoom
extends Node3D
## Комната-западня (§8.14): герой берёт приманку (или просто заходит) — по краям встают туманные
## стены, из укрытий волнами выходят враги; пали все — стены растворяются, открывается награда.
## Честно: приманка стоит на виду посреди пустого зала, а укрытия (гробы, кости) видны заранее.
##
## Узел стоит на полу в зале; стены — на left_x и right_x (мир). Волны — пути к засадам (Ambush
## с held = true) или к самим врагам (тогда западня прячет их сама). Пройденная с clear_flag
## остаётся пройденной навсегда, как сундук; гибель героя посреди боя — всё сначала (комната
## перезагружается). В генераторах — Scene.trap_room().

signal sprung
signal wave_started(index: int)
signal cleared

enum Phase { IDLE, FIGHT, PAUSE, CLEARED }

## Враги волны выходят не разом, а с таким шагом, с.
const STAGGER := 0.4
## Передышка между волнами, с.
const WAVE_PAUSE := 1.5
## Без приманки западня срабатывает, когда герой зашёл на столько от стены внутрь.
const ENTER_MARGIN := 2.0

@export var left_x := -8.0
@export var right_x := 8.0
@export var height := 8.0
## Приманка: сундук (или любой узел с полем opened, или предмет, который исчезает, когда взят).
## Пусто — западня срабатывает, когда герой вошёл в зал.
@export var bait: NodePath
@export var wave_1: Array[NodePath] = []
@export var wave_2: Array[NodePath] = []
@export var wave_3: Array[NodePath] = []
## Награда: узел спрятан, пока западня не пройдена (сундук, предмет).
@export var reward: NodePath
## Флаг «пройдена»: мир запомнит. Пусто — после отдыха у осколка западня взведена снова.
@export var clear_flag: StringName

var phase := Phase.IDLE
var wave := -1
var walls: ArenaWalls

var _waves: Array = []
var _alive: Array[Dummy] = []
var _queue: Array[Node] = []
var _timer := 0.0
var _bait: Node
var _had_bait := false
var _reward: Node3D


func _ready() -> void:
	walls = ArenaWalls.new()
	walls.left_x = left_x
	walls.right_x = right_x
	walls.height = height
	add_child(walls)
	var planned := 0
	for paths: Array[NodePath] in [wave_1, wave_2, wave_3]:
		planned += paths.size()
		var nodes: Array[Node] = []
		for path in paths:
			var node := get_node_or_null(path)
			# Убитого до отдыха у осколка в комнате нет (мир помнит): засада без врага — тоже не в счёт.
			if node is Ambush and (node as Ambush).get_node_or_null((node as Ambush).enemy) == null:
				continue
			if node and not node.is_queued_for_deletion():
				nodes.append(node)
		if not nodes.is_empty():
			_waves.append(nodes)
	_bait = get_node_or_null(bait)
	_had_bait = _bait != null
	_reward = get_node_or_null(reward) as Node3D
	# Пройдена навсегда (флаг) или до отдыха у осколка (все её враги ещё числятся убитыми).
	if (clear_flag != &"" and GameState.has_flag(clear_flag)) or (planned > 0 and _waves.is_empty()):
		phase = Phase.CLEARED
		_disarm.call_deferred()
		return
	if _reward:
		_show(_reward, false)
	_hide_enemies.call_deferred()


func is_closed() -> bool:
	return walls.is_closed()


func _physics_process(delta: float) -> void:
	var hero := get_tree().get_first_node_in_group(&"player") as Player
	if hero == null or hero.is_dead():
		return
	match phase:
		Phase.IDLE:
			if _waves.is_empty():
				return
			if _bait_taken() if _had_bait else _hero_inside(hero):
				spring()
		Phase.FIGHT:
			walls.pull_inside(hero, get_parent())
			_timer -= delta
			if not _queue.is_empty() and _timer <= 0.0:
				_release(_queue.pop_front())
				_timer = STAGGER
			if _queue.is_empty() and _all_dead():
				if wave + 1 < _waves.size():
					phase = Phase.PAUSE
					_timer = WAVE_PAUSE
				else:
					_finish()
		Phase.PAUSE:
			walls.pull_inside(hero, get_parent())
			_timer -= delta
			if _timer <= 0.0:
				_start_wave(wave + 1)


## Захлопнуть западню: стены и первая волна.
func spring() -> void:
	if phase != Phase.IDLE or _waves.is_empty():
		return
	walls.close()
	Sfx.play(&"ambush_scratch", global_position + Vector3(0.0, 1.0, 0.0))
	Events.camera_shake_requested.emit(0.25, 0.3)
	sprung.emit()
	_start_wave(0)


func _start_wave(index: int) -> void:
	wave = index
	phase = Phase.FIGHT
	_queue = (_waves[index] as Array[Node]).duplicate()
	_alive.clear()
	_timer = 0.0
	walls.flare()
	wave_started.emit(index)


func _release(node: Node) -> void:
	if not is_instance_valid(node):
		return
	var enemy: Dummy = null
	if node is Ambush:
		enemy = (node as Ambush).hidden_enemy
		(node as Ambush).spring()
	else:
		enemy = node as Dummy
		if enemy:
			_show(enemy, true)
			enemy.on_revealed()
	if enemy and is_instance_valid(enemy):
		_alive.append(enemy)


func _all_dead() -> bool:
	for enemy in _alive:
		if is_instance_valid(enemy) and enemy.is_inside_tree() and enemy.state != Dummy.State.DEAD:
			return false
	return true


func _finish() -> void:
	phase = Phase.CLEARED
	walls.lower()
	if clear_flag != &"":
		GameState.set_flag(clear_flag)
	if _reward:
		_show(_reward, true)
		HitSpark.spawn(get_parent(), _reward.global_position + Vector3(0.0, 0.8, 0.3), Color(1.0, 0.85, 0.35), 24)
	cleared.emit()


func _bait_taken() -> bool:
	if not is_instance_valid(_bait) or not _bait.is_inside_tree():
		return true
	return bool(_bait.get(&"opened")) if &"opened" in _bait else false


func _hero_inside(hero: Player) -> bool:
	var x := hero.global_position.x
	return x > left_x + ENTER_MARGIN and x < right_x - ENTER_MARGIN and absf(hero.global_position.y - global_position.y) < height


## Враги волн, которых не прячет засада, ждут выключенными и невидимыми.
func _hide_enemies() -> void:
	for nodes: Array[Node] in _waves:
		for node in nodes:
			if node is Dummy and is_instance_valid(node):
				_show(node, false)


## Западня пройдена раньше: врагов нет, укрытия раскрыты, награда на месте.
func _disarm() -> void:
	for nodes: Array[Node] in _waves:
		for node in nodes:
			if not is_instance_valid(node):
				continue
			if node is Ambush:
				var hidden := (node as Ambush).hidden_enemy
				if hidden and is_instance_valid(hidden):
					hidden.queue_free()
				(node as Ambush).held = true
			else:
				node.queue_free()
	if _reward:
		_show(_reward, true)


func _show(node: Node3D, on: bool) -> void:
	node.visible = on
	node.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
