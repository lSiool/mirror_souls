extends Node
## Видео лестницы в комнате игры: подъём, спуск, съезд по стойкам и переходы между ними; внизу кадра — что нажато.
## room=… — комната (forest_wall), down — без подъёма, drop — только спрыгивания внизу, over — только верх, mount — только вход снизу, ladder=… — имя узла (первая), far — обычная камера игры, а не крупная.
##
##   "/c/Program Files/Godot/Godot.exe" --path . --write-movie out.avi --fixed-fps 60 res://tools/video/ladder_video.tscn -- room=forest_wall

const KEYS := {"move_up": "вверх", "move_down": "вниз", "roll": "перекат", "jump": "прыжок", "move_left": "влево", "move_right": "вправо"}

var _player: Player
var _cam: Camera3D
var _keys: Label
var _shift := 0.0


func _ready() -> void:
	GameState.saves_enabled = false
	var args := {}
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = StringName(args.get("room", "forest_wall"))
	get_tree().root.add_child.call_deferred(main)
	await _wait(1.5)
	var rooms := main.get_node("RoomManager") as RoomManager
	_player = main.get_node("Player") as Player
	rooms.hud.popup.queue.clear()
	rooms.hud.popup.dismiss()
	rooms.hud.visible = false
	_player.hurtbox.invulnerable = true
	for foe in get_tree().get_nodes_in_group("enemy"):
		foe.queue_free()
	var ladder: Ladder
	for node in rooms.current_room.find_children("*", "Ladder", true, false):
		if ladder == null or node.name == args.get("ladder", ""):
			ladder = node
	_player.teleport(ladder.global_position + Vector3(0.0, 0.1, 0.0))
	_captions()
	if "far" not in args:
		_near(ladder)
	await _wait(0.6)
	print("LADDER START frame ", Engine.get_frames_drawn())
	var full := ladder.height / _player.stats.ladder_speed
	if "over" in args:
		# Только верх: перелез, постоял, назад на лестницу и вниз, снова наверх и сразу бег.
		_player.teleport(ladder.global_position + Vector3(0.0, maxf(ladder.height - 2.4, 0.1), 0.0))
		await _hold(["move_up"], 2.6)
		await _wait(1.0)
		await _hold(["move_down"], 2.0)
		await _wait(0.4)
		await _hold(["move_up"], 1.9)
		await _hold(["move_right" if ladder.exit_dir > 0.0 else "move_left"], 0.6)
		# Прыжок с пола с зажатым «вверх»: пролетает и ловится за перекладину снизу.
		_player.teleport(ladder.global_position + Vector3(0.0, 0.1, 0.0))
		await _wait(0.4)
		await _hold(["jump"], 0.12)
		await _hold(["move_up"], 1.2)
		get_tree().quit()
		return
	if "mount" in args:
		# Только вход снизу: с разбега, постояв вплотную, в прыжке с места и в прыжке с разбега.
		var side := "move_right" if ladder.exit_dir > 0.0 else "move_left"
		var run_up := Vector3(-ladder.exit_dir * 2.6, 0.1, 0.0)
		for jump: bool in [false, true]:
			_player.teleport(ladder.global_position + run_up)
			await _wait(0.4)
			Input.action_press(side)
			while absf(_player.global_position.x - ladder.global_position.x) > (0.9 if jump else 0.3):
				await get_tree().physics_frame
			Input.action_release(side)
			if jump:
				Input.action_press("jump")
				await _wait(0.08)
				Input.action_release("jump")
			await _hold(["move_up"], 1.7)
			_player.teleport(ladder.global_position + run_up)
			await _wait(0.3)
			_player.teleport(ladder.global_position + Vector3(0.0, 0.1, 0.0))
			await _wait(1.0)
			if jump:
				await _hold(["jump"], 0.12)
			await _hold(["move_up"], 1.9)
			await _wait(0.3)
		get_tree().quit()
		return
	if "drop" in args:
		# Только низ: съезд до пола, прыжок с нижних перекладин, прыжок и сразу бег.
		_top(ladder)
		await _wait(0.4)
		await _hold(["move_down"], 0.3)
		await _hold(["move_down", "roll"], Player.LADDER_OVER_TIME + ladder.height / _player.stats.ladder_slide_speed + 0.4)
		await _wait(1.4)
		for run: bool in [false, true]:
			_player.teleport(ladder.global_position + Vector3(0.0, 0.1, 0.0))
			await _hold(["move_up"], 0.9)
			await _hold(["jump"], 0.1)
			await _wait(0.45 if run else 1.6)
		await _hold(["move_right" if ladder.exit_dir < 0.0 else "move_left"], 0.7)
		get_tree().quit()
		return
	if "down" not in args:
		await _hold(["move_up"], full * 0.45)
		await _wait(0.6)
		await _hold(["move_up"], full * 0.6 + 0.3)
		await _wait(0.6)
	# Обычный спуск, остановка, снова вниз, передумал — вверх.
	_top(ladder)
	await _wait(0.4)
	await _hold(["move_down"], full * 0.35)
	await _wait(0.5)
	await _hold(["move_down"], full * 0.2)
	await _hold(["move_up"], full * 0.3)
	await _wait(0.3)
	# Съезд, посреди него отпустил перекат — тормозит и переступает до пола.
	_top(ladder)
	await _wait(0.4)
	await _hold(["move_down"], 0.35)
	await _hold(["move_down", "roll"], 0.3)
	await _hold(["move_down"], full * 0.8)
	await _wait(0.3)
	# Съезд до конца: у пола отпускает и спрыгивает.
	_top(ladder)
	await _wait(0.4)
	await _hold(["move_down"], 0.3)
	await _hold(["move_down", "roll"], ladder.height / _player.stats.ladder_slide_speed + 0.9)
	await _wait(0.8)
	# Прыжок с середины и у самого верха, «вверх» зажато: снова не хватает.
	for part: float in [0.4, 0.8]:
		_player.teleport(ladder.global_position + Vector3(-0.6 * ladder.exit_dir, 0.1, 0.0))
		_player.facing = ladder.exit_dir
		await _wait(0.4)
		await _hold(["move_up"], full * part)
		await _hold(["move_up", "jump"], 0.3)
		await _wait(1.0)
	get_tree().quit()


## Встать наверху, у проёма.
func _top(ladder: Ladder) -> void:
	_player.teleport(Vector3(ladder.global_position.x + ladder.exit_dir * 0.9, ladder.top_y() + 0.05, 0.0))
	_player.facing = -ladder.exit_dir


func _hold(actions: Array, time: float) -> void:
	for action: String in actions:
		Input.action_press(action)
	_keys.text = " + ".join(actions.map(func(a: String) -> String: return KEYS[a]))
	await _wait(time)
	for action: String in actions:
		Input.action_release(action)
	_keys.text = ""


func _captions() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_keys = Label.new()
	_keys.add_theme_font_size_override("font_size", 34)
	_keys.add_theme_constant_override("outline_size", 10)
	_keys.add_theme_color_override("font_outline_color", Color.BLACK)
	_keys.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_keys.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_keys.position.y -= 70.0
	layer.add_child(_keys)


func _near(ladder: Ladder) -> void:
	_cam = Camera3D.new()
	_cam.fov = 38.0
	_cam.attributes = CameraAttributesPractical.new()        # без размытия дали
	add_child(_cam)
	_cam.current = true
	var light := OmniLight3D.new()
	light.light_energy = 1.6
	light.omni_range = 9.0
	light.light_color = Color(1.0, 0.93, 0.84)
	light.position = Vector3(1.6, 1.5, -1.0)
	_cam.add_child(light)
	_shift = -1.7 * ladder.exit_dir        # со стороны спины: видно и героя, и перекладины
	_cam.global_position = ladder.global_position + Vector3(_shift, 1.6, 4.8)


func _process(delta: float) -> void:
	if _cam == null or _player == null:
		return
	var at := _player.global_position + Vector3(_shift, 1.5, 4.8)
	_cam.global_position = _cam.global_position.lerp(at, 1.0 - exp(-7.0 * delta))
	_cam.look_at(_cam.global_position + Vector3(-_shift, -0.45, -5.0))


func _wait(time: float) -> void:
	await get_tree().create_timer(time).timeout
