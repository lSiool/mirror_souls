class_name PoseFade
extends SkeletonModifier3D
## Переход из прежней позы в клип по костям: каждая кость поворачивается кратчайшим путём.
## Своё смешивание AnimationPlayer считает от позы покоя, и у сильно согнутой ноги первый же кадр уводит стопу
## на четверть метра в сторону. Так герой берётся за лестницу. Ставить раньше IK.

var _from: Array[Quaternion] = []
var _hips := Vector3.ZERO
var _left := 0.0
var _time := 0.0


## Запомнить позу, в которой модель сейчас, и уйти из неё за time секунд. Звать до того, как поставлен новый клип.
func start(time: float) -> void:
	var skeleton := get_skeleton()
	_from.clear()
	for bone in skeleton.get_bone_count():
		_from.append(skeleton.get_bone_pose_rotation(bone))
	_hips = skeleton.get_bone_pose_position(skeleton.find_bone("Hips"))
	_time = time
	_left = time


func _physics_process(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)


func _process_modification_with_delta(_delta: float) -> void:
	if _left <= 0.0:
		return
	var skeleton := get_skeleton()
	var to := smoothstep(0.0, 1.0, 1.0 - _left / _time)
	for bone in _from.size():
		skeleton.set_bone_pose_rotation(bone, _from[bone].slerp(skeleton.get_bone_pose_rotation(bone), to))
	var hips := skeleton.find_bone("Hips")
	skeleton.set_bone_pose_position(hips, _hips.lerp(skeleton.get_bone_pose_position(hips), to))
