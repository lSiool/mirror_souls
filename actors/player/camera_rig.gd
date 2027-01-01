class_name CameraRig
extends Node3D
## Боковая камера с лёгким наклоном сверху (как у Mandragora). Следует за целью
## со сглаживанием и заглядывает вперёд по направлению взгляда героя.

@export var target_path: NodePath
@export_range(0.0, 30.0) var pitch_deg := 9.0
@export var distance := 15.0
@export var height_offset := 1.4
@export var look_ahead := 1.6
@export var follow_speed := 6.0
@export var fov := 45.0

## Глубина резкости картинки (ставит RoomManager).
var focus: CameraAttributesPractical

var _target: Node3D
var _look := 0.0
var _shake_strength := 0.0
var _shake_time := 0.0
var _shake_duration := 0.0
var _base_distance := 0.0
var _zoom_tween: Tween
## Вид на что-то большое (Главное Зеркало): камера выше и дальше, ведёт тот, кто его просит.
var _vista_lift := 0.0
var _vista_zoom := 1.0
## Катсцена (вступление босса): камера держит точку, а не героя; вес — плавный переход.
var _hold_at := Vector3.ZERO
var _hold := 0.0
var _hold_tween: Tween

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_target = get_node_or_null(target_path)
	camera.fov = fov
	_base_distance = distance
	add_to_group(&"camera_rig")
	Events.camera_shake_requested.connect(shake)
	snap_to_target()


func _process(delta: float) -> void:
	if _target == null:
		return
	var player := _target as Player
	var facing := player.facing if player else 1.0
	# На боковой лестнице — со стороны спины: иначе героя закрывает стена, к которой он прижат, и не видно перекладин.
	if player and player.state == Player.State.LADDER and player.ladder and player.ladder.side() != 0.0:
		facing = -player.ladder.side()
	_look = lerpf(_look, facing * look_ahead, 1.0 - exp(-2.5 * delta))
	global_position = global_position.lerp(_focus(), 1.0 - exp(-follow_speed * delta))

	var pitch := deg_to_rad(pitch_deg)
	var offset := Vector3(0.0, sin(pitch), cos(pitch)) * distance * _vista_zoom
	var shake_offset := Vector3.ZERO
	if _shake_time > 0.0:
		_shake_time -= delta
		var k := _shake_strength * (_shake_time / _shake_duration)
		shake_offset = Vector3(randf_range(-k, k), randf_range(-k, k), 0.0)
	camera.position = offset + shake_offset
	camera.rotation = Vector3(-pitch, 0.0, 0.0)


func shake(strength: float, duration: float) -> void:
	if strength < _shake_strength * (_shake_time / maxf(_shake_duration, 0.001)):
		return
	_shake_strength = strength
	_shake_duration = duration
	_shake_time = duration


## Наезд или отъезд камеры для сцены: factor от обычного расстояния; 1 — как было.
func zoom(factor: float, time: float) -> void:
	if _zoom_tween:
		_zoom_tween.kill()
	if time <= 0.0:
		distance = _base_distance * factor
		return
	_zoom_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_zoom_tween.tween_property(self, "distance", _base_distance * factor, time)


## Приподнять взгляд на lift м и отойти в factor раз: вид целиком на высокое. 0 и 1 — как обычно.
func vista(lift: float, factor: float) -> void:
	_vista_lift = lift
	_vista_zoom = factor


## Сцена: камера плавно переходит на точку at и держит её, пока не позовут release_hold().
func hold(at: Vector3, time: float) -> void:
	_hold_at = at
	_tween_hold(1.0, time)


## Точка уже держится — перевести взгляд на другую (HutView); плавность даёт сама камера.
func move_hold(at: Vector3) -> void:
	_hold_at = at


## Ближе скольких метров от камеры всё размыто (передний план, RoomManager).
func near_blur() -> float:
	return focus.dof_blur_near_distance if focus else 0.0


func set_near_blur(from: float) -> void:
	if focus:
		focus.dof_blur_near_distance = from


func release_hold(time: float) -> void:
	_tween_hold(0.0, time)


func _tween_hold(to: float, time: float) -> void:
	if _hold_tween:
		_hold_tween.kill()
	_hold_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_hold_tween.tween_property(self, "_hold", to, maxf(time, 0.01))


func snap_to_target() -> void:
	if _target:
		global_position = _focus()


func _focus() -> Vector3:
	# Камера движется в _process, поэтому берём сглаженную позицию цели между тиками физики.
	var origin := _target.get_global_transform_interpolated().origin
	var follow := origin + Vector3(_look, height_offset + _vista_lift, 0.0)
	return follow.lerp(_hold_at, _hold) if _hold > 0.0 else follow
