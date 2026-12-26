extends Node
## Скачки позы на лестнице: кадр, где кисть, стопа или голова прыгает в сторону и возвращается. Без рендера:
##   godot --headless --path . --fixed-fps 60 res://tools/video/ladder_jumps.tscn -- mount
## Гоняет тот же фильм, что ladder_video, и печатает кадры, где точка дальше JUMP от середины между соседними.

const BONES := ["Head", "Hips", "RightHand", "LeftHand", "RightFoot", "LeftFoot"]
const JUMP := 0.045

var _was: Array = []
var _seen: Array = []
var _n := 0
var _found := 0


func _ready() -> void:
	add_child((load("res://tools/video/ladder_video.tscn") as PackedScene).instantiate())
	await get_tree().create_timer(1.9).timeout
	var player := get_tree().get_first_node_in_group(&"player") as Player
	player.model.skeleton.skeleton_updated.connect(_look.bind(player))
	tree_exiting.connect(func() -> void: print("JUMPS: ", _found, " из ", _n, " кадров"))


func _look(player: Player) -> void:
	var skeleton := player.model.skeleton
	var now := []
	for bone: String in BONES:
		now.append((skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin)
	# За кадр поза обновляется не раз; на экран попадает последняя.
	_seen = [now, "%s лест %.2f верх %.2f клип %s %.2f" % [player.state, player.ladder_mount, player.ladder_over, player.model._clip, player.model.anim.current_animation_position if player.model.anim.is_playing() else -1.0]]


func _process(_delta: float) -> void:
	if _seen.is_empty():
		return
	_n += 1
	_was.append(_seen)
	_seen = []
	if "all" in OS.get_cmdline_user_args():
		var line := ""
		for i in BONES.size():
			var at: Vector3 = _was[-1][0][i] - (_was[-1][0][1] if i != 1 else Vector3.ZERO)
			line += " %s(%.2f %.2f %.2f)" % [BONES[i], at.x, at.y, at.z]
		print("ALL %d [%s]%s" % [_n, _was[-1][1], line])
	if _was.size() < 3:
		return
	var out := ""
	for i in BONES.size():
		var off: Vector3 = _was[1][0][i] - (_was[0][0][i] + _was[2][0][i]) * 0.5
		if off.length() > JUMP and (_was[2][0][i] - _was[0][0][i]).length() < 1.0:
			out += " %s %.2f" % [BONES[i], off.length()]
	if out:
		_found += 1
		print("JUMP кадр %d [%s]%s" % [_n - 1, _was[1][1], out])
	_was.pop_front()
