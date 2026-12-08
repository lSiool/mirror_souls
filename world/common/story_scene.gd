class_name StoryScene
extends Node3D
## Простая катсцена без своего скрипта (§9): герой дошёл до узла — полосы, камера на точку look_at,
## строки по одной, по желанию диалог, и мир возвращается игроку. Играет один раз (played_flag).
## Сцены сложнее (враги, двери, своя анимация) пишутся кодом на Cutscene — docs/STORY_TOOLKIT.md.

## Имя сцены (для Story.current и отладки).
@export var scene_id: StringName = &"scene"
## Флаг «сыграна»: стоит — сцена не повторяется. Пусто — играет при каждом заходе в комнату.
@export var played_flag: StringName
## Сцена ждёт этого флага мира (пусто — не ждёт).
@export var need_flag: StringName
## На каком расстоянии по X от узла герой запускает сцену.
@export var reach := 1.5
## Можно пропустить, удержав «взаимодействие».
@export var skippable := true
## Куда смотрит камера (пусто — на этот узел).
@export var look_at_path: NodePath
@export var zoom := 1.15
## Строки над HUD, по одной.
@export var lines: PackedStringArray
## Пауза после каждой строки.
@export var line_time := 2.2
## Диалог после строк (имя таймлайна; пусто — без него).
@export var timeline: StringName

var _hero: Player


func _ready() -> void:
	if played_flag != &"" and GameState.has_flag(played_flag):
		set_physics_process(false)


func _physics_process(_delta: float) -> void:
	if _hero == null or not is_instance_valid(_hero):
		_hero = get_tree().get_first_node_in_group(&"player") as Player
		return
	if _hero.is_dead() or absf(_hero.global_position.x - global_position.x) > reach:
		return
	if need_flag != &"" and not GameState.has_flag(need_flag):
		return
	var cut := Cutscene.begin(self, scene_id, skippable, played_flag)
	if cut == null:
		return
	set_physics_process(false)
	_play(cut)


func _play(cut: Cutscene) -> void:
	var target := get_node_or_null(look_at_path) as Node3D
	var at := target.global_position if target else global_position
	cut.bars(true)
	cut.freeze()
	cut.face(at)
	await cut.cam(at, zoom, 0.7)
	for line in lines:
		if not cut.skipped:
			cut.say(line)
		await cut.wait(line_time)
	if timeline != &"":
		await cut.talk(timeline)
	cut.end()
