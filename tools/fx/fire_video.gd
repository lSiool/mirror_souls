extends Node
## Видео огня крупно (§6.2): костёр и горящая крыша деревни, огненная лужа, факел в руке — стоит и бьёт; пожар
## из забега, печь мастерской, костёр привала. Нужен рендер:
##   godot --path . --write-movie out.avi --fixed-fps 30 res://tools/fx/fire_video.tscn
## Огонь правится в Flame и в листах кадров (tools/fx/fire_sheet.py); этим фильмом его показывают автору.

const SHOT := 3.0

var _cam: Camera3D


func _ready() -> void:
	GameState.saves_enabled = false
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = &"village_street"
	get_tree().root.add_child.call_deferred(main)
	await _wait(1.5)
	var rooms := main.get_node("RoomManager") as RoomManager
	var player := main.get_node("Player") as Player
	rooms.hud.popup.queue.clear()
	rooms.hud.popup.dismiss()
	rooms.hud.visible = false
	_cam = Camera3D.new()
	_cam.fov = 32.0
	add_child(_cam)
	var ground: FireSpot
	var roof: FireSpot
	for node in get_tree().get_nodes_in_group(&"fire_source"):
		var spot := node as FireSpot
		if spot == null or absf(spot.global_position.z) > 6.0:
			continue
		if spot.roof and (roof == null or spot.global_position.z > roof.global_position.z):
			roof = spot
		elif not spot.roof and (ground == null or spot.global_position.z > ground.global_position.z):
			ground = spot
	player.teleport(Vector3(ground.global_position.x - 1.8, 0.1, 0.0))
	print("FIRE START ", Engine.get_frames_drawn())
	await _look(ground.global_position + Vector3(-0.4, 1.1, 0.0), 7.5)
	await _look(roof.global_position + Vector3(0.0, roof.size.y * 0.6, 0.0), 13.0)
	var pool := FlaskZone.spawn(rooms.current_room, player.global_position + Vector3(-2.5, 0.0, 0.0), ConsumableData.by_id(&"fire_flask"))
	await _look(player.global_position + Vector3(-2.5, 0.8, 0.0), 7.5)
	if is_instance_valid(pool):
		pool.queue_free()
	player.equip(&"torch")
	player.teleport(Vector3(ground.global_position.x - 1.8, 0.1, 0.0))
	await _wait(0.4)
	_cam.global_position = player.global_position + Vector3(0.6, 1.2, 5.5)
	await _wait(1.6)
	for i in 3:
		Input.action_press(&"attack")
		await _wait(0.1)
		Input.action_release(&"attack")
		await _wait(0.6)
	await _wait(0.6)
	for place: Array in [[&"run_village", 2.8, 9.0], [&"run_village", 4.0, 16.0], [&"chapel_yard", 0.6, 4.0, ^"Spawns/FromChapel"], [&"frost_range", 1.3, 5.5]]:
		if rooms.current_room.scene_file_path.get_file().get_basename() != place[0]:
			await rooms.travel(place[0], place[3] if place.size() > 3 else ^"Spawns/PlayerStart")
			rooms.hud.visible = false
		for node in rooms.current_room.find_children("*", "", true, false):
			var spot := node as FireSpot
			if spot and not spot.roof and is_equal_approx(spot.size.y, place[1]):
				print("FIRE ", place[0], " ", spot.size, " ", Engine.get_frames_drawn())
				await _look(spot.global_position + Vector3(0.0, spot.size.y * 0.5, 0.0), place[2])
				break
	get_tree().quit()


func _look(at: Vector3, from: float) -> void:
	_cam.global_position = at + Vector3(0.0, 0.2, from)
	_cam.make_current()
	await _wait(SHOT)


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout
