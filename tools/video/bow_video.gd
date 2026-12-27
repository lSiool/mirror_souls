extends Node
## Видео ходьбы с натянутым луком: стоит, вперёд, стоит, назад, прицел вверх и вниз на ходу; внизу кадра — что нажато.
##
##   "/c/Program Files/Godot/Godot.exe" --path . --write-movie out.avi --fixed-fps 60 res://tools/video/bow_video.tscn -- room=chapel_yard at=-6,0.1 [act=step|block] [far] [box=0.35]
## act=step — низкие выступы: мостки болота шагом с луком, бегом, кувырком и в блоке. far — обычная камера игры, box — свои мостки такой высоты.
## act=block — блок мечом и бруском: встал, пошёл вперёд и назад, опустил, частые нажатия, с бега, парирование (враг не нужен), удар из блока, кулак крупно.

var _player: Player
var _cam: Camera3D
var _keys: Label
var _prev := {}
var _far := false
var _near := false


func _ready() -> void:
	GameState.saves_enabled = false
	GameState.weapon_id = &"sword"
	var args := {"room": "chapel_yard", "at": "-6,0.1"}
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = StringName(args.room)
	get_tree().root.add_child.call_deferred(main)
	await _wait(1.5)
	var rooms := main.get_node("RoomManager") as RoomManager
	_player = main.get_node("Player") as Player
	GameState.apply_origin(HeroOrigin.by_id(&"militia"), _player.stats)
	GameState.set_flag(&"has_bow")
	rooms.hud.popup.queue.clear()
	rooms.hud.popup.dismiss()
	rooms.hud.visible = false
	var at: PackedStringArray = String(args.at).split(",")
	_player.teleport(Vector3(float(at[0]), float(at[1]), 0.0))
	_player.facing = 1.0
	_player.aim_source = Player.Aim.STICK
	_player._stick_dir = Vector2.RIGHT
	for foe in get_tree().get_nodes_in_group("enemy"):
		foe.queue_free()
	_far = "far" in args
	_captions()
	await _wait(0.5)
	print("BOW START frame ", Engine.get_frames_drawn())
	await _play(args)
	get_tree().quit()


func _play(args: Dictionary) -> void:
	if args.get("act") == "step":
		await _steps(float(args.get("box", "0")))
		return
	if args.get("act") == "block":
		for weapon: StringName in [&"sword", &"stick"]:
			_player.equip(weapon)
			await _block("меч" if weapon == &"sword" else "брусок")
		return
	Input.action_press("shoot")
	await _act("тетива натянута, стоит", "", 1.0)
	await _act("вперёд", "move_right", 2.2)
	await _act("стоит", "", 0.6)
	await _act("назад", "move_left", 2.2)
	_player._stick_dir = Vector2(0.7, 0.7)
	await _act("вперёд, прицел вверх", "move_right", 1.4)
	_player._stick_dir = Vector2(0.7, -0.7)
	await _act("вперёд, прицел вниз", "move_right", 1.4)
	Input.action_release("shoot")
	await _act("выстрел", "", 0.7)


func _block(weapon: String) -> void:
	_player.facing = 1.0
	var home := _player.global_position
	await _act("%s: стоит" % weapon, "", 0.7)
	Input.action_press("block")
	await _act("%s: блок" % weapon, "", 1.0)
	for i in 2:
		Input.action_release("block")
		await _act("%s: опустил" % weapon, "", 0.8)
		Input.action_press("block")
		await _act("%s: блок" % weapon, "", 0.7)
	for i in 3:
		Input.action_release("block")
		await _act("%s: часто жмёт блок" % weapon, "", 0.2)
		Input.action_press("block")
		await _act("%s: часто жмёт блок" % weapon, "", 0.2)
	await _wait(0.4)
	await _act("%s: блок, вправо" % weapon, "move_right", 1.6)
	await _act("%s: блок" % weapon, "", 0.5)
	await _act("%s: блок, влево" % weapon, "move_left", 1.6)
	Input.action_release("block")
	Input.action_press("move_right")
	await _act("%s: бежит" % weapon, "", 0.4)
	Input.action_press("block")
	await _act("%s: блок на ходу" % weapon, "", 0.9)
	Input.action_release("move_right")
	Input.action_release("block")
	await _act("%s: опустил" % weapon, "", 0.8)
	_player.teleport(home)
	for i in 2:
		Input.action_press("block")
		await _act("%s: удар врага отбит (парирование)" % weapon, "", 0.12)
		_player.model.parry_hit(false)
		await _wait(0.6)
		Input.action_release("block")
		await _wait(0.6)
	await _act("%s: удар" % weapon, "attack", 0.1)
	await _wait(0.6)
	Input.action_press("block")
	await _act("%s: снова блок" % weapon, "", 0.8)
	Input.action_release("block")
	await _act("%s: повернулся" % weapon, "move_left", 0.3)
	Input.action_press("block")
	await _act("%s: блок, лицом влево" % weapon, "", 1.0)
	_cam.fov = 7.0
	_near = true
	await _act("%s: кулак" % weapon, "", 1.2)
	_near = false
	_cam.fov = 32.0
	Input.action_release("block")


func _steps(box: float) -> void:
	var x := _player.global_position.x
	if box > 0.0:
		_plank(x, box)
	for how: Array in [["в блоке", "block"], ["с луком", "shoot"], ["бегом", ""], ["кувырком", "roll"]]:
		for dir: float in [1.0, -1.0]:
			_player.teleport(Vector3(x - dir * 2.6, 0.1, 0.0))
			_player.facing = dir
			_player._stick_dir = Vector2(dir, 0.0)
			_keys.text = how[0]
			await _wait(0.35)
			var key := "move_right" if dir > 0.0 else "move_left"
			Input.action_press(key)
			if how[1] != "":
				await _wait(0.08)
				Input.action_press(how[1])
				if how[1] == "roll":
					await _wait(0.05)
					Input.action_release("roll")
			while (_player.global_position.x - x) * dir < 2.4:
				await get_tree().physics_frame
			Input.action_release(key)
			if how[1] != "":
				Input.action_release(how[1])
			await _wait(0.3)


## Свои мостки высотой h — рассмотреть ноги в светлой комнате.
func _plank(x: float, h: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(2.6, h, 2.4)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	(mesh.mesh as BoxMesh).size = Vector3(2.6, h, 2.4)
	body.add_child(shape)
	body.add_child(mesh)
	add_child(body)
	body.global_position = Vector3(x, h * 0.5, 0.0)


func _act(text: String, action: String, time: float) -> void:
	_keys.text = text
	if action != "":
		Input.action_press(action)
	await _wait(time)
	if action != "":
		Input.action_release(action)


func _process(_delta: float) -> void:
	if _cam == null:
		return
	if _far:
		_player.aim_source = Player.Aim.STICK
		return
	_cam.make_current()
	_player.aim_source = Player.Aim.STICK      # чужое движение мыши прицел не перехватит
	_cam.global_position = _player.global_position + Vector3(0.0, 0.95, 5.2)
	if _near:
		_cam.global_position = _player.model.hand.global_position + Vector3(0.0, 0.05, 5.2)
	_slip()


## Насколько стопа, стоящая на земле, едет по ней: см за кадр.
func _slip() -> void:
	var skeleton: Skeleton3D = _player.model.skeleton
	var line := "BOW %.2f v=%.2f" % [Engine.get_frames_drawn() / 60.0, _player.velocity.x]
	for bone: String in ["LeftFoot", "RightFoot"]:
		var foot := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin
		line += " %s y=%.3f dx=%.4f" % [bone.left(1), foot.y - _player.global_position.y, foot.x - _prev.get(bone, foot).x]
		_prev[bone] = foot
	print(line + " x=%.2f y=%.3f %s" % [_player.global_position.x, _player.global_position.y, _keys.text])


func _captions() -> void:
	_cam = Camera3D.new()
	_cam.fov = 32.0
	_cam.attributes = CameraAttributesPractical.new()
	add_child(_cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	_keys = Label.new()
	_keys.add_theme_font_size_override(&"font_size", 34)
	_keys.add_theme_constant_override(&"outline_size", 8)
	_keys.position = Vector2(40.0, 640.0)
	layer.add_child(_keys)


func _wait(time: float) -> void:
	await get_tree().create_timer(time).timeout
