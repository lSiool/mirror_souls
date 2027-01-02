@tool
class_name Ladder
extends Area3D
## Лестница: стоя рядом, герой жмёт «вверх» и лезет. Наверху сам подтягивается на этаж (exit_dir).
##
## Форма у всех одна, перекладины — на одних местах: первая на FIRST_RUNG над полом, дальше через RUNG.
## Под этот шаг снят подъём героя (LadderLimbs), поэтому от места меняется только материал (skin).
##
## Стоит боком к зрителю, прислонённая к краю этажа (scenery.py, Scene.ladder). Повёрнут может быть как угодно:
## герой лезет лицом к перекладинам (−Z узла), и где бы ни стоял узел по глубине, ходит он по-прежнему по z = 0.

const LAYER_PLAYER := 1 << 1
## Просвет и первая перекладина, м. Те же числа — в tools/props/ladder и tools/characters/video2rig/hero_ladder.
const RUNG := 0.4
const FIRST_RUNG := 0.4
## Клипы сняты на лестнице с первой перекладиной в 0,2: на столько выше стоит герой у той же ступени.
const START := FIRST_RUNG - 0.2
## Стойки от оси и плоскость лестницы: перед героем, а он — в REACH от неё.
const RAIL_X := 0.29
const DEPTH := -0.45
const REACH := 0.4
## Выход наверх (клип Ladder_Over): начинается, когда до пола этажа OVER_RISE, а край — в EDGE от героя.
const OVER_RISE := 1.2
const EDGE := 0.46
## На этой высоте от низа (и через каждую RUNG) все четыре конечности стоят на перекладинах: так герой ловится в прыжке.
const HANG := START + 0.23
const MODEL := "res://assets/props/ladder/prop_ladder_%s.glb"
## Материал по комнатам; остальные — деревенская, на верёвках.
const ROOM_SKINS := {
	&"village_house": &"burnt", &"cursed_village": &"burnt", &"run_village": &"burnt",
	&"chapel": &"iron", &"cemetery_gate": &"iron", &"bell_tower": &"iron", &"trap_range": &"iron", &"hook_range": &"iron",
	&"ash_peaks": &"iron", &"obsidian_steps": &"iron",
	&"forest_wall": &"forest", &"fallen_giant": &"forest", &"root_maze": &"forest",
	&"catacombs": &"crypt", &"ossuary": &"crypt", &"gravedigger_quarter": &"crypt",
	&"mill": &"mine", &"mine_shafts": &"mine", &"pump_wheel": &"mine",
}

@export var height := 4.0:
	set(value):
		height = value
		_rebuild()
## В какую сторону сойти наверху: -1 влево, 1 вправо.
@export var exit_dir := -1.0
## Материал: village, burnt, iron, forest, crypt, mine. Пусто — по комнате (ROOM_SKINS).
@export var skin: StringName = &"":
	set(value):
		skin = value
		_rebuild()
## Во сколько раз быстрее обычного лезет герой: в погоне (забег) он спешит.
@export var hurry := 1.0


func _ready() -> void:
	if Engine.is_editor_hint():     # в редакторе — только вид: лестницу можно поворачивать и двигать
		_build()
		return
	add_to_group(&"ladder")
	collision_layer = 0
	collision_mask = LAYER_PLAYER
	monitorable = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.1, height + 0.6, 2.0)
	shape.shape = box
	add_child(shape)
	# Зона — вдоль дорожки героя, как бы ни стояла сама лестница.
	shape.global_transform = Transform3D(Basis.IDENTITY, Vector3(global_position.x, global_position.y + height * 0.5 + 0.3, 0.0))
	_build()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


## Выше этого герой уже на этаже.
func top_y() -> float:
	return global_position.y + height + 0.05


## Где на высоте y стоит модель героя: ноги под тазом, лицом к перекладинам.
func body_at(y: float) -> Vector3:
	var at := global_transform * Vector3(0.0, 0.0, DEPTH + REACH)
	return Vector3(at.x, y, at.z)


## С какой высоты от низа он перелезает через край: на ней ноги стоят на перекладинах, как в клипе.
func over_from() -> float:
	# Посередине между двумя ступенями — с верхней: 0,01 решает за погрешность дробей.
	return START + maxf(snappedf(height - OVER_RISE - START + 0.01, RUNG), 0.0)


## Ближайшая снизу высота, на которой можно повиснуть; ниже первой — −INF. Не выше места, откуда перелезают через край.
func hang_below(y: float) -> float:
	var steps := floorf((minf(y - global_position.y, over_from()) - HANG) / RUNG)
	return global_position.y + HANG + steps * RUNG if steps >= 0.0 else -INF


## Открыт ли проём наверху: над лестницей тайника часовни лежит настил, пока его не проломили (§5.1).
func is_open() -> bool:
	var from := Vector3(body_at(0.0).x, top_y() + 0.2, 0.0)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 0.8, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Где край этажа (x). Боковая прислонена к нему, у прямой он сбоку от проёма — ищем лучом.
func edge_x() -> float:
	if side() != 0.0:
		return body_at(0.0).x + side() * EDGE
	var from := Vector3(global_position.x, global_position.y + height - 0.12, 0.0)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3(exit_dir * 1.6, 0.0, 0.0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.x if hit else from.x + exit_dir * 0.6


## В какую сторону герой смотрит на лестнице: на этаж, если она стоит боком, иначе 0.
func side() -> float:
	return signf(-global_basis.z.x) if absf(global_basis.z.x) > 0.5 else 0.0


## Сколько перекладин: последняя — не выше пола этажа.
func rungs() -> int:
	return maxi(int((height - FIRST_RUNG) / RUNG + 0.001) + 1, 3)


## Высоту или материал поменяли в редакторе — собрать заново.
func _rebuild() -> void:
	if not Engine.is_editor_hint() or not is_node_ready():
		return
	for child in get_children(true):
		if child is MeshInstance3D and child.owner == null:
			child.free()
	_build()


## Последняя перекладина и концы стоек — от низа.
func last_rung() -> float:
	return FIRST_RUNG + RUNG * (rungs() - 1)


func rail_end() -> float:
	return last_rung() + RUNG


## Кусок на перекладину — по кругу Mid5…Mid0. Начало и конец — один и тот же кусок голых стоек (End): наверху он перевёрнут.
func _build() -> void:
	var room := owner.scene_file_path.get_file().get_basename() if owner else ""
	var look: StringName = skin if skin != &"" else ROOM_SKINS.get(StringName(room), &"village")
	var source := (load(MODEL % look) as PackedScene).instantiate()
	var count := rungs()
	for i in count:
		_piece(source, "Mid%d" % posmod(count - 1 - i, 6), FIRST_RUNG + RUNG * i)
	_piece(source, "End", FIRST_RUNG - RUNG * 0.5)
	_piece(source, "End", last_rung() + RUNG * 0.5).rotation.z = PI
	source.free()


func _piece(source: Node, piece: String, y: float) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = (source.find_child(piece, true, false) as MeshInstance3D).mesh
	mesh.position = Vector3(0.0, y, DEPTH)
	add_child(mesh)
	return mesh


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		body.ladder = self


func _on_body_exited(body: Node3D) -> void:
	if body is Player and body.ladder == self:
		body.ladder = null
