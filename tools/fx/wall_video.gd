extends Node
## Видео стены арены (FogGate) в комнате Кузнеца: встаёт, стоит, герой идёт к ней, вспышка, растворяется.
##   godot --path . --write-movie out.avi --fixed-fps 30 res://tools/fx/wall_video.tscn -- tint=8068e6 [bright=0.7] [still]
## still — камера у стены, она одна в кадре

var _cam: Camera3D
var _player: Player


func _ready() -> void:
	GameState.saves_enabled = false
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = &"cursed_village"
	get_tree().root.add_child.call_deferred(main)
	await _wait(1.2)
	var rooms := main.get_node("RoomManager") as RoomManager
	_player = main.get_node("Player") as Player
	rooms.hud.popup.queue.clear()
	rooms.hud.popup.dismiss()
	rooms.hud.visible = false
	var smith := rooms.current_room.get_node("Objects/Blacksmith") as Node3D
	smith.process_mode = Node.PROCESS_MODE_DISABLED
	var y := smith.global_position.y
	_player.teleport(Vector3(-3.5, y + 0.1, 0.0))
	var walls := ArenaWalls.new()
	walls.left_x = -10.0
	walls.right_x = 19.0
	walls.height = 9.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("tint="):
			walls.tint = Color(arg.trim_prefix("tint="))
		elif arg.begins_with("bright="):
			walls.bright = float(arg.trim_prefix("bright="))
	rooms.current_room.add_child(walls)
	walls.global_position = Vector3(0.0, y, 0.0)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	add_child(_cam)
	_cam.global_position = Vector3(-5.2, y + 2.9, 11.0)
	_cam.make_current()
	await _wait(0.4)
	if "still" in OS.get_cmdline_user_args():
		await _still(walls, y)
		return
	print("WALL START ", Engine.get_frames_drawn())
	walls.close()
	await _wait(2.2)
	Input.action_press(&"move_left")
	await _wait(1.6)
	Input.action_release(&"move_left")
	await _wait(0.8)
	walls.flare()
	await _wait(1.2)
	Input.action_press(&"move_right")
	await _wait(0.7)
	Input.action_release(&"move_right")
	walls.lower()
	await _wait(1.8)
	get_tree().quit()


## Одна стена вблизи: встала, стоит, вспышка, осыпалась; камера чуть плывёт, чтобы слои сдвигались.
func _still(walls: ArenaWalls, y: float) -> void:
	_player.teleport(Vector3(-7.4, y + 0.1, 0.0))
	var cam := _cam
	_cam = null
	cam.global_position = Vector3(-9.6, y + 3.1, 11.0)
	var drift := create_tween()
	drift.tween_property(cam, "global_position:x", -8.4, 5.0)
	await _wait(0.3)
	print("WALL START ", Engine.get_frames_drawn())
	walls.close()
	await _wait(3.4)
	walls.flare()
	await _wait(1.1)
	walls.lower()
	await _wait(1.4)
	get_tree().quit()


## Камера мягко идёт за героем, как в игре: видно, как слои стены сдвигаются.
func _process(delta: float) -> void:
	if _cam and _player:
		_cam.global_position.x = lerpf(_cam.global_position.x, _player.global_position.x - 1.2, minf(delta * 2.5, 1.0))


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout
