extends Node
## Снимки живой деревни (§8.3): кто где и чем занят. Нужен рендер — без --headless:
##   godot --path . --fixed-fps 60 res://tools/levels/village_life_snapshot.tscn -- room=village_square minute=4 stage=4 at=-8,0.1 zoom=1.2
## minute — игровое время (распорядки VillagerData), stage — стадия восстановления, wait — сколько секунд прожить
## до снимка; at — место героя (по кадру на каждое); noclips — без имён клипов; visited=комната — в ней уже был (решётка склепа открыта). Картинки — user://village_life/.

const OUT := "user://village_life"


func _ready() -> void:
	var room := &"village_square"
	var minute := 4.0
	var stage := 4
	var wait := 6.0
	var zoom := 1.2
	var spots: Array[Vector2] = []
	GameState.saves_enabled = false
	for arg in OS.get_cmdline_user_args():
		var pair := arg.split("=")
		match pair[0]:
			"room": room = StringName(pair[1])
			"minute": minute = float(pair[1])
			"stage": stage = int(pair[1])
			"wait": wait = float(pair[1])
			"zoom": zoom = float(pair[1])
			"at": spots.append(Vector2(float(pair[1].get_slice(",", 0)), float(pair[1].get_slice(",", 1))))
			"visited": GameState.visited_rooms[StringName(pair[1])] = true
			"noclips": VillagerBody.show_clips = false
	VillageLife.fixed_seed = 3
	for flag: StringName in [&"fire_out", &"shard_chapel_yard", &"herbalist_rescued", &"got_sword", &"intro_done"]:
		GameState.set_flag(flag)
	for i in stage:
		GameState.set_flag(StringName("village_stage_%d" % (i + 1)))
	GameState.play_seconds = minute * 60.0
	# Пока ждём, кадры не рисуем: программный рендер долгий. Поэтому и нужен --fixed-fps.
	RenderingServer.render_loop_enabled = false
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = room
	get_tree().root.add_child.call_deferred(main)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await get_tree().create_timer(1.0).timeout
	var rooms := main.get_node("RoomManager") as RoomManager
	var player := main.get_node("Player") as Player
	rooms.camera_rig.zoom(zoom, 0.0)
	for i in spots.size():
		player.teleport(Vector3(spots[i].x, spots[i].y, 0.0))
		rooms.camera_rig.snap_to_target()
		await get_tree().create_timer(wait).timeout
		RenderingServer.render_loop_enabled = true
		for frame in 5:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%d_%d.png" % [OUT, room, int(minute), i])
		RenderingServer.render_loop_enabled = false
	get_tree().quit()
