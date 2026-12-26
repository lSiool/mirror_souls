extends Node
## Снимки лестниц в комнатах (§3.3): герой у низа, потом на середине лестницы — обычной камерой игры.
## Нужен рендер — запускать без --headless. Картинки — в user://ladder_snapshots/. Комнаты — аргументами после «--».

const OUT := "user://ladder_snapshots"
const ROOMS: Array[StringName] = [&"village_house", &"chapel", &"forest_wall", &"ossuary", &"mill", &"rye_field"]

var _player: Player


func _ready() -> void:
	GameState.saves_enabled = false
	GameState.weapon_id = &"sword"
	GameState.set_flag(&"got_sword")
	var wanted := ROOMS
	if not OS.get_cmdline_user_args().is_empty():
		wanted = []
		for arg in OS.get_cmdline_user_args():
			wanted.append(StringName(arg))
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = wanted[0]
	get_tree().root.add_child.call_deferred(main)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await get_tree().create_timer(1.5).timeout
	var rooms := main.get_node("RoomManager") as RoomManager
	_player = main.get_node("Player") as Player
	_player.hurtbox.invulnerable = true
	rooms.hud.visible = false
	for room in wanted:
		if rooms.current_room_id != room:
			var probe := (load(RoomManager.ROOM_PATH % room) as PackedScene).instantiate()
			var spawn := probe.get_node("Spawns").get_child(0).name
			probe.free()
			await rooms.travel(room, NodePath("Spawns/" + spawn))
		for foe in get_tree().get_nodes_in_group("enemy"):
			foe.process_mode = Node.PROCESS_MODE_DISABLED
		var ladder := rooms.current_room.find_children("*", "Ladder", true, false)[0] as Ladder
		_player.teleport(ladder.global_position + Vector3(-1.2 * ladder.exit_dir, 0.1, 0.0))
		rooms.camera_rig.snap_to_target()
		await get_tree().create_timer(0.7).timeout
		await _shot("%s_0" % room)
		_player.teleport(ladder.global_position + Vector3(0.0, ladder.height * 0.4, 0.0))
		Input.action_press("move_up")
		await get_tree().create_timer(1.1).timeout
		await _shot("%s_1" % room)
		Input.action_release("move_up")
	get_tree().quit()


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, shot_name])
