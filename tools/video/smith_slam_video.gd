extends Node
## Видео ударов сверху Кузнеца в его комнате (§6.3): крест (два подряд) и удар с задержкой, герой стоит рядом
## неуязвимый. Печатает замеры по кадрам: угол молота, высота навершия, разрыв хвата.
##
##   "/c/Program Files/Godot/Godot.exe" --path . --write-movie out.avi --fixed-fps 60 res://tools/video/smith_slam_video.tscn

const MOVES := [[Blacksmith.Blow.SLAM, Blacksmith.Blow.SLAM], [Blacksmith.Blow.SLAM_HELD]]

var _smith: Blacksmith


func _ready() -> void:
	GameState.saves_enabled = false
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = &"cursed_village"
	get_tree().root.add_child.call_deferred(main)
	await _wait(1.5)
	var rooms := main.get_node("RoomManager") as RoomManager
	var player := main.get_node("Player") as Player
	rooms.hud.popup.queue.clear()
	rooms.hud.popup.dismiss()
	player.hurtbox.invulnerable = true
	var smith := rooms.current_room.get_node("Objects/Blacksmith") as Blacksmith
	player.teleport(Vector3(smith.global_position.x - 5.0, smith.global_position.y + 0.1, 0.0))
	while not smith._engaged:
		await get_tree().physics_frame
	smith.chase_speed = 0.0
	# В сторону от камня, на котором сидел: ноги видны.
	smith.global_position.x -= 6.0
	player.teleport(Vector3(smith.global_position.x - 3.6, smith.global_position.y + 0.1, 0.0))
	rooms.hud.visible = false
	_film(smith)
	await _wait(1.5)
	print("SLAM START frame ", Engine.get_frames_drawn())
	_smith = smith
	for move: Array in MOVES:
		var chain: Array[Blacksmith.Blow] = []
		chain.assign(move)
		smith._begin(chain, -1.0)
		while smith.state != Dummy.State.CHASE:
			await get_tree().physics_frame
	await _wait(0.3)
	get_tree().quit()


## Крупно и светло: комната тёмная, а смотрим на руки и молот.
func _film(smith: Blacksmith) -> void:
	var at := smith.global_position + Vector3(-0.8, 1.9, 0.0)
	var cam := Camera3D.new()
	cam.fov = 32.0
	add_child(cam)
	cam.look_at_from_position(at + Vector3(0.0, 0.4, 11.5), at)
	cam.make_current()
	for x: float in [-4.0, 5.0]:
		var lamp := OmniLight3D.new()
		lamp.light_energy = 7.0
		lamp.omni_range = 16.0
		add_child(lamp)
		lamp.global_position = at + Vector3(x, 2.5, 5.0)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _process(_delta: float) -> void:
	if _smith == null:
		return
	var model := _smith.model
	print("SLAM %d %s t=%.2f clip=%s angle=%.2f roll=%.2f head=%.2f gap=%.3f right=%.2f left=%.2f" % [Engine.get_frames_drawn(),
		Dummy.State.keys()[_smith.state], _smith._state_time, "%.2f" % model.hero.anim.current_animation_position if model.slamming else "-",
		_smith.hammer.rotation.z, _smith.hammer.rotation.y, _smith.hammer_head.global_position.y - _smith.global_position.y,
		_smith.weapon_gap(), model.grip_at.y, model._slam_gap])
