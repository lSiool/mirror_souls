class_name Npc
extends Interactable
## Житель, с которым можно поговорить: реплики идут по кругу. После важного события — другие.
## Может один раз отдать оружие или предмет. Разговор с выбором — timeline (Story), торговля — shop (ShopData).

@export var npc_name := "Житель"
## Диалог с выбором (Story, §9): имя таймлайна data/story/timelines/<имя>.dtl. Задан — разговор идёт
## через него, а подарки и реплики ниже не используются (их ведёт сам таймлайн). Пусто — как раньше.
@export var timeline: StringName
## Лавка (ShopData, data/shops/<id>.tres): разговор открывает её окно. Для прилавка без диалога;
## с диалогом лавку зовёт сам таймлайн (do Story.shop("…")).
@export var shop: StringName
@export var lines := PackedStringArray()
## Когда стоит этот флаг, вместо lines звучат lines_after.
@export var after_flag: StringName
@export var lines_after := PackedStringArray()
## Ставится, когда прозвучала последняя реплика lines_after — рассказ дослушан до конца
## (вдова мельника — о казни у столба, §8.13). Пусто — не нужен.
@export var told_flag: StringName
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
## Глагол подсказки: «Поговорить: Кузнец», «Осмотреть: Прилавок».
@export var prompt_verb := "Поговорить"

## Живой облик, если есть.
var model: NpcModel

var _next := 0
## Какие реплики звучали в прошлый раз: сменились (после события) — начинаем их с первой.
var _after_pool := false
var _hero: Player
var _zone: CollisionShape3D


func _ready() -> void:
	super()
	if appear_flag != &"" and not GameState.has_flag(appear_flag):
		queue_free()
		return
	prompt = "%s: %s" % [prompt_verb, npc_name]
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


func _process(_delta: float) -> void:
	# Ушёл к себе — говорить не с кем, подсказка пропадает (Player смотрит на enabled).
	if model:
		enabled = model.is_here()
		# Ходит между своими местами — говорить можно там, где он стоит.
		_zone.position.x = model.position.x


func reach_point() -> Vector3:
	return global_position + Vector3(model.position.x, 0.0, 0.0) if model else global_position


func interact(by: Player) -> void:
	_hero = by
	if timeline != &"":
		Story.talk(timeline)
		return
	if shop != &"":
		Story.shop(shop)
		return
	if (gift_weapon != &"" or gift_item != &"") and not GameState.has_flag(gift_flag):
		GameState.set_flag(gift_flag)
		if gift_weapon != &"":
			by.equip(gift_weapon)
			Events.item_found.emit(gift_weapon)
		else:
			GameState.add_item(gift_item)
			Events.item_found.emit(gift_item)
		_say(gift_line)
		return
	if tells_rumors:
		var rumor := Rumors.next_untold()
		if rumor != &"":
			_say(Rumors.tell(rumor))
			return
	var after := after_flag != &"" and GameState.has_flag(after_flag)
	var pool := lines_after if after else lines
	if pool.is_empty():
		return
	if after != _after_pool:
		_after_pool = after
		_next = 0
	_say(pool[_next % pool.size()])
	if after and told_flag != &"" and _next % pool.size() == pool.size() - 1:
		GameState.set_flag(told_flag)
	_next += 1


func _say(text: String) -> void:
	Events.message.emit("%s: %s" % [npc_name, text])
	if model:
		model.talk(_hero, clampf(text.length() * 0.06, 2.5, 7.0))
