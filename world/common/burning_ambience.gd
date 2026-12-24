class_name BurningAmbience
extends Node
## Голос в горящей деревне (§9.2): зовёт на помощь и ведёт героя вперёд. Сам огонь — RoomAmbience.

const VOICE_DB := -8.0

## Что слышит герой, по очереди. Пусто — никто не зовёт.
@export var calls := PackedStringArray()
@export var every := 12.0

var _wait := 3.0
var _next := 0


func _process(delta: float) -> void:
	if calls.is_empty():
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = every
		Sfx.play_ui(&"villager_call", VOICE_DB)
		Events.message.emit(calls[_next])
		_next = (_next + 1) % calls.size()
