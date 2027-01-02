class_name Npc
extends Interactable
## Житель, с которым можно поговорить (§9). Говорит он, герой молчит, как в Dark Souls: одно нажатие — одна
## реплика (длинная делится на страницы), следующее — следующая, а сказав всё, житель повторяет последнюю.
## Услышанное помнится флагами heard_…: вернулся — не начинает сначала. Ушёл или ударили посреди реплики —
## она не засчитана. После событий мира — другие слова: lines_after или главы chapters.
## Может один раз отдать оружие или предмет. Разговор с выбором — timeline (Story), торговля — shop (ShopData).

@export var npc_name := "Житель"
## Диалог с выбором (Story, §9): имя таймлайна data/story/timelines/<имя>.dtl. Задан — разговор идёт
## через него, а подарки и реплики ниже не используются (их ведёт сам таймлайн). Пусто — как раньше.
@export var timeline: StringName
## Лавка (ShopData, data/shops/<id>.tres): разговор открывает её окно. Для прилавка без диалога;
## с диалогом лавку зовёт сам таймлайн (do Story.shop("…")).
@export var shop: StringName
## Реплики по порядку; последнюю он потом повторяет. «\n» внутри реплики — новая страница.
@export var lines := PackedStringArray()
## Когда стоит этот флаг, вместо lines звучат lines_after.
@export var after_flag: StringName
@export var lines_after := PackedStringArray()
## Ставится, когда рассказ lines_after дослушан: всё, кроме последней реплики, которую он повторяет
## (вдова мельника — о казни у столба, §8.13). Пусто — не нужен.
@export var told_flag: StringName
## Главы: что он говорит после событий мира. Словарь: "flag" — с какого флага, и "lines" — реплики
## (как lines) или "timeline" — разговор с выбором. Звучит последняя глава, чей флаг стоит; раньше неё — lines.
@export var chapters: Array[Dictionary] = []
## Каждой из lines — свой клип рассказа (look.tales в NpcModel): играется один раз вместе с репликой. Пусто — просто говорит.
@export var line_acts := PackedStringArray()
## Темы: герой что-то заметил (HutThing.noticed_flag) — житель сам заговорит об этом, один раз и раньше прочего.
## Словарь: "flag" — что заметил, "text" — реплика, "unless" — флаг, с которым говорить об этом уже поздно.
@export var topics: Array[Dictionary] = []
## Подарок при первом разговоре: оружие и флаг «уже отдал»; пусто — без подарка.
@export var gift_weapon: StringName
@export var gift_flag: StringName
@export var gift_line := ""
## Подарок-предмет вместо оружия (GameState.add_item), тоже один раз — по gift_flag.
@export var gift_item: StringName
## Есть только когда стоит этот флаг (Травница — после спасения). Пусто — всегда.
@export var appear_flag: StringName
## Рассказывает слухи (Rumors, §8.14): каждый разговор — намёк на ловушку или засаду в одном из последних открытых мест.
@export var tells_rumors := false
## Живой облик (NpcModel.LOOKS): модель и клипы. Пусто или нет файла — капсула.
@export var look: StringName
## Дверь его дома (первый ребёнок — створка) и свет в окне, пока он дома: иногда житель уходит к себе (NpcModel).
@export var home_door: NodePath
@export var home_light: NodePath
@export var look_color := Color(0.3, 0.26, 0.22)
## На сколько фигура стоит глубже плоскости героя.
@export var look_depth := 1.2
## Высота пола под ним: крыльцо, настил мастерской.
@export var look_floor := 0.0
## Не человек, а предмет (прилавок, ящик): ящик такого размера вместо фигуры. Ноль — фигура.
@export var look_box := Vector3.ZERO
## Предмет уже стоит в комнате моделью: ящик look_box не рисуется.
@export var look_placed := false
## Уход (кузнец горюет, §6.3): флаг, после которого он исчезает — но не на глазах, а когда комната загрузится
## снова: герой ушёл или отдохнул у осколка. Уходя, ставит left_flag: по нему лежит дар и меняются слова, по нему же
## закрыт прилавок (closed_while). Когда вернётся — GameState.is_away(). Пусто — никуда не уходит.
@export var leave_flag: StringName
@export var left_flag: StringName
## Без него молчит и это (стук молота в кузне).
@export var silent_without: Array[NodePath] = []
## Прилавок: пока хозяин в отлучке (его left_flag), не торгует и говорит closed_text.
@export var closed_while: StringName
@export var closed_text := ""
## Глагол подсказки: «Поговорить: Кузнец», «Осмотреть: Прилавок».
@export var prompt_verb := "Поговорить"

## Живой облик, если есть.
var model: NpcModel
## Ушёл: вещи на местах, самого нет.
var gone := false

## Столько он «говорит» с начала разговора; кончился — _converse останавливает.
const TALK_LONG := 600.0

var _hero: Player
var _zone: CollisionShape3D


func _ready() -> void:
	super()
	if appear_flag != &"" and not GameState.has_flag(appear_flag):
		queue_free()
		return
	prompt = "%s: %s" % [prompt_verb, npc_name]
	gone = _is_gone()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.4, 3.0)
	shape.shape = box
	shape.position.y = 1.2
	add_child(shape)
	_zone = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = look_color
	if look_placed:
		return
	if look_box != Vector3.ZERO:
		var crate := BoxMesh.new()
		crate.size = look_box
		crate.material = material
		var crate_mesh := MeshInstance3D.new()
		crate_mesh.mesh = crate
		crate_mesh.position = Vector3(0.0, look_box.y * 0.5, -look_depth)
		add_child(crate_mesh)
		return
	model = NpcModel.build(look)
	if model:
		model.position = Vector3(0.0, look_floor, -look_depth)
		model.door = get_node_or_null(home_door)
		model.home_light = get_node_or_null(home_light)
		if model.home_light:
			model.home_light.visible = false
		add_child(model)
		if gone:
			_leave()
		return
	if gone:
		_leave()
		return
	var body := CapsuleMesh.new()
	body.radius = 0.36
	body.height = 1.7
	body.material = material
	var body_mesh := MeshInstance3D.new()
	body_mesh.mesh = body
	body_mesh.position = Vector3(0.0, 0.85, -look_depth)
	add_child(body_mesh)
	var head := SphereMesh.new()
	head.radius = 0.2
	head.height = 0.4
	head.material = material
	var head_mesh := MeshInstance3D.new()
	head_mesh.mesh = head
	head_mesh.position = Vector3(0.0, 1.85, -look_depth)
	add_child(head_mesh)


## Пора ли ему уйти и не пора ли вернуться. Уход запоминается здесь же — при загрузке комнаты: первый раз герой
## всегда застаёт её пустой.
func _is_gone() -> bool:
	if leave_flag == &"" or not GameState.has_flag(leave_flag):
		return false
	if not GameState.has_flag(left_flag):
		GameState.set_flag(left_flag)
		GameState.go_away(left_flag, StringName(owner.scene_file_path.get_file().get_basename()))
	return GameState.is_away(left_flag)


## Его нет: тела не видно, инструменты лежат, где лежали.
func _leave() -> void:
	enabled = false
	if model:
		model.set_process(false)
		(model.get_child(0) as Node3D).hide()
	for path in silent_without:
		var thing := get_node_or_null(path)
		if thing:
			thing.process_mode = Node.PROCESS_MODE_DISABLED


func _process(_delta: float) -> void:
	if gone:
		return
	# Ушёл к себе — говорить не с кем, подсказка пропадает (Player смотрит на enabled).
	if model:
		enabled = model.is_here()
		# Ходит между своими местами — говорить можно там, где он стоит.
		_zone.position.x = model.position.x


func reach_point() -> Vector3:
	return global_position + Vector3(model.position.x, 0.0, 0.0) if model else global_position


## Человек, а не ящик или прилавок: к нему подходит камера.
func is_figure() -> bool:
	return look_box == Vector3.ZERO and not look_placed


func interact(by: Player) -> void:
	_hero = by
	if closed_while != &"" and GameState.is_away(closed_while):
		Events.message.emit(closed_text)
		return
	if timeline == &"" and shop != &"":
		Story.shop(shop)
		return
	if not Story.can_talk():
		return
	if timeline != &"":
		_converse(Story.talk.bind(timeline, self))
		return
	if (gift_weapon != &"" or gift_item != &"") and not GameState.has_flag(gift_flag):
		if await _say(gift_line):
			_give()
		return
	var topic := next_topic()
	if not topic.is_empty():
		if await _say(topic.text):
			GameState.set_flag(_told_flag(topic))
		return
	var rumor := Rumors.next_untold() if tells_rumors else &""
	if rumor != &"":
		if await _say(Rumors.text(rumor)):
			Rumors.learn(rumor)
		return
	var chapter := _chapter()
	if chapter.has("timeline"):
		_converse(Story.talk.bind(chapter.timeline, self))
		return
	var said: PackedStringArray = chapter.lines
	if said.is_empty():
		return
	var at := next_line()
	var tale := StringName(line_acts[at]) if chapter.flag == &"" and at < line_acts.size() else &""
	if not await _say(said[at], tale):
		return
	GameState.set_flag(_heard_flag(chapter, at))
	if chapter.get("told", &"") != &"" and at >= said.size() - 2:
		GameState.set_flag(chapter.told)


## Первая нерассказанная тема; пустой словарь — таких нет.
func next_topic() -> Dictionary:
	for topic in topics:
		if GameState.has_flag(topic.flag) and not GameState.has_flag(_told_flag(topic)) \
				and not (topic.has("unless") and GameState.has_flag(topic.unless)):
			return topic
	return {}


func _told_flag(topic: Dictionary) -> StringName:
	return StringName("told_%s" % topic.flag)


## Что он говорит сейчас: lines, lines_after или глава.
func _chapter() -> Dictionary:
	for i in range(chapters.size() - 1, -1, -1):
		if GameState.has_flag(chapters[i].flag):
			return chapters[i]
	if after_flag != &"" and GameState.has_flag(after_flag):
		return {"flag": after_flag, "lines": lines_after, "told": told_flag}
	return {"flag": &"", "lines": lines}


## Номер реплики, которая прозвучит следующей: первая неуслышанная, а когда услышаны все — последняя.
func next_line() -> int:
	var chapter := _chapter()
	var count: int = (chapter.get("lines", PackedStringArray()) as PackedStringArray).size()
	for i in count:
		if not GameState.has_flag(_heard_flag(chapter, i)):
			return i
	return count - 1


func _heard_flag(chapter: Dictionary, index: int) -> StringName:
	return StringName("heard_%s_%s_%s_%d" % [owner.name if owner else &"", name, chapter.flag, index])


func _give() -> void:
	GameState.set_flag(gift_flag)
	if gift_weapon != &"":
		GameState.take_weapon(gift_weapon, _hero)
	else:
		GameState.add_item(gift_item)


## Сказать реплику. true — дослушана.
func _say(text: String, tale := &"") -> bool:
	return await _converse(Story.tell.bind(self, text), tale)


## Разговор: живой облик на это время бросает дело и смотрит на героя.
func _converse(talk: Callable, tale := &"") -> bool:
	if model:
		model.talk(_hero, TALK_LONG, tale)
	var heard: bool = await talk.call()
	if model:
		model.talk(_hero, 0.5)
	return heard
