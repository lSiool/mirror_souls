class_name NpcModel
extends Node3D
## Живой облик жителя вместо капсулы: модель на скелете гуманоида, клипы — из общей библиотеки (HeroModel.clip_library).
## Стоит, меняя позы; говорит — поворачивается к герою. Уходит к себе и возвращается по игровому времени (goes_home).
## Новый житель — строка в LOOKS и Npc.look; без файла модели остаётся капсула.

const LOOKS := {
	&"glassblower": {
		scene = "res://assets/characters/glassblower/glassblower.glb",
		height = 1.75,
		## Позы покоя: клип и сколько секунд его держать (от, до).
		idle = [[&"Idle", 7.0, 14.0], [&"Idle_FoldArms", 8.0, 15.0]],
		talk = &"Idle_Talking",
		walk = &"Walk",
		pace = 1.1,
		## Блик по материалам модели: ткань матовая, кожа чуть лоснится (как у Кузнеца, EnemyModel.SPECULAR).
		shine = {"cloth": 0.12, "leather": 0.3, "skin": 0.3, "glass": 0.6},
		## Игровое время, с: первый уход, как часто и на сколько (автор, 2026-12-25: примерно 15 минут).
		first = 1200.0, every = 3600.0, away = 900.0,
	},
}
const BLEND := 0.45
## Шаг, под который снят клип Walk (HeroModel.WALK_SPEED), и рост манекена.
const WALK_SPEED := 1.6
const WALK_HEIGHT := 1.83
const TURN := 4.0
## Стоит чуть вполоборота к камере.
const REST_YAW := 0.35
## После разговора не уходит столько секунд.
const STAY := 8.0

enum State { HERE, LEAVING, HOME, RETURNING }

var look: Dictionary
var state := State.HERE
var anim: AnimationPlayer
## Дверь, за которой его дом, и то, что видно, только пока он дома (свет в окне). Пусто — никуда не уходит.
var door: Node3D
var home_light: Node3D

var _spot := Vector3.ZERO
var _path: Array[Vector3] = []
var _hold := 0.0
var _talk := 0.0
var _stay := 0.0
var _pose := 0
var _listener: Node3D


static func build(id: StringName) -> NpcModel:
	if not LOOKS.has(id) or not ResourceLoader.exists(LOOKS[id].scene):
		return null
	var model := NpcModel.new()
	model.name = &"Model"
	model.look = LOOKS[id]
	return model


## Дома ли житель в этот миг игрового времени: одинаково в любой комнате и после загрузки.
static func is_away(data: Dictionary, seconds: float) -> bool:
	return data.has("away") and seconds >= data.first and fposmod(seconds - data.first, data.every) < data.away


func _ready() -> void:
	var body: Node3D = (load(look.scene) as PackedScene).instantiate()
	body.scale = Vector3.ONE * look.height
	add_child(body)
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(i) as BaseMaterial3D
			material.metallic_specular = look.shine.get(material.resource_name, 0.3)
	anim = AnimationPlayer.new()
	body.add_child(anim)
	anim.add_animation_library(&"", _clips())
	anim.playback_default_blend_time = BLEND
	_spot = position
	rotation.y = REST_YAW
	_rest()
	if door and is_away(look, GameState.play_seconds):
		_set_home(true)


## Свои копии нужных клипов: по кругу, не трогая общую библиотеку.
func _clips() -> AnimationLibrary:
	var all := HeroModel.clip_library()
	var own := AnimationLibrary.new()
	var names := [look.talk, look.walk]
	for pose: Array in look.idle:
		names.append(pose[0])
	for clip: StringName in names:
		if own.has_animation(clip):
			continue
		var copy: Animation = all.get_animation(clip).duplicate()
		copy.loop_mode = Animation.LOOP_LINEAR
		own.add_animation(clip, copy)
	return own


## Говорит с героем столько секунд.
func talk(to: Node3D, seconds: float) -> void:
	if state != State.HERE:
		return
	_listener = to
	_talk = seconds
	_stay = seconds + STAY
	anim.speed_scale = 1.0
	anim.play(look.talk)


## Можно ли с ним поговорить: на месте и никуда не идёт.
func is_here() -> bool:
	return state == State.HERE


func _process(delta: float) -> void:
	match state:
		State.HERE:
			_stand(delta)
			if door and _stay <= 0.0 and is_away(look, GameState.play_seconds):
				_go(State.LEAVING, _way_home())
		State.HOME:
			if not is_away(look, GameState.play_seconds):
				_set_home(false)
				var way := _way_home()
				way.reverse()
				position = way[0]
				way.append(_spot)
				_swing_door()
				_go(State.RETURNING, way)
		_:
			_walk(delta)


func _stand(delta: float) -> void:
	_stay = maxf(_stay - delta, 0.0)
	var yaw := REST_YAW
	if _talk > 0.0:
		_talk -= delta
		if is_instance_valid(_listener):
			var to := _listener.global_position - global_position
			yaw = atan2(to.x, to.z)
		if _talk <= 0.0:
			_rest()
	else:
		_hold -= delta
		if _hold <= 0.0:
			_pose += 1
			_rest()
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-TURN * delta))


func _rest() -> void:
	var pose: Array = look.idle[_pose % look.idle.size()]
	_hold = randf_range(pose[1], pose[2])
	anim.speed_scale = 1.0
	anim.play(pose[0])


func _go(next: State, way: Array[Vector3]) -> void:
	state = next
	_path = way
	anim.speed_scale = look.pace / (WALK_SPEED * look.height / WALK_HEIGHT)
	anim.play(look.walk)


func _walk(delta: float) -> void:
	var to := _path[0] - position
	to.y = 0.0
	var step: float = look.pace * delta
	if to.length() <= step:
		position = _path.pop_front()
		if state == State.LEAVING and _path.size() == 1:
			_swing_door()
		if _path.is_empty():
			if state == State.LEAVING:
				_set_home(true)
			else:
				state = State.HERE
				_rest()
		return
	position += to.normalized() * step
	rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 1.0 - exp(-2.0 * TURN * delta))


## Вдоль навеса до двери, потом в неё.
func _way_home() -> Array[Vector3]:
	var at: Vector3 = get_parent().to_local(door.global_position)
	return [Vector3(at.x, _spot.y, _spot.z), Vector3(at.x, _spot.y, at.z)]


func _set_home(inside: bool) -> void:
	visible = not inside
	if inside:
		state = State.HOME
	if home_light:
		home_light.visible = inside


## Створка — первый ребёнок двери — открывается и сама закрывается.
func _swing_door() -> void:
	var leaf := door.get_child(0) as Node3D
	var move := create_tween()
	move.tween_property(leaf, "rotation:y", -1.7, 0.5).set_trans(Tween.TRANS_SINE)
	move.tween_interval(1.4)
	move.tween_property(leaf, "rotation:y", 0.0, 0.6).set_trans(Tween.TRANS_SINE)
