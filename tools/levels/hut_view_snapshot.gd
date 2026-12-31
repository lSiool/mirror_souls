extends Node
## Снимки просмотра хижин (HutView, §8.3): подсказка с листанием, общий вид, каждая вещь с кнопкой и с фразой, возврат.
## Нужен рендер — без --headless:
##   godot --path . --fixed-fps 60 res://tools/levels/hut_view_snapshot.tscn -- view=SmithyView stage=1 [at=-20.8] [movie]
## movie — не прятать кадры ожидания: для --write-movie. Картинки — user://hut_view/.

const OUT := "user://hut_view"

var _view_name := &"SmithyView"
var _movie := false
var _player: Player
var _shots := 0


func _ready() -> void:
	var stage := 1
	var at := INF
	GameState.saves_enabled = false
	for arg in OS.get_cmdline_user_args():
		var pair := arg.split("=")
		match pair[0]:
			"view": _view_name = StringName(pair[1])
			"stage": stage = int(pair[1])
			"at": at = float(pair[1])
			"movie": _movie = true
	VillageLife.fixed_seed = 3
	VillagerBody.show_clips = false
	for flag: StringName in [&"fire_out", &"shard_chapel_yard", &"herbalist_rescued", &"got_sword", &"rumor_intro"]:
		GameState.set_flag(flag)
	for i in stage:
		GameState.set_flag(StringName("village_stage_%d" % (i + 1)))
	GameState.play_seconds = 240.0
	_draw(_movie)
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = &"chapel_yard"
	get_tree().root.add_child.call_deferred(main)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _wait(1.0)
	var rooms := main.get_node("RoomManager") as RoomManager
	_player = main.get_node("Player") as Player
	var view := rooms.current_room.get_node("Objects/%s" % _view_name) as HutView
	_player.teleport(Vector3(at if at != INF else view.get_node(view.master).reach_point().x + 0.6, 0.1, 0.0))
	rooms.camera_rig.snap_to_target()
	await _wait(2.5)
	await _shot("подсказка")
	for i in 4:
		if _player._reach.current(_player.global_position) != view:
			await _tap(&"interact_next")
			await _wait(0.8)
	await _shot("пролистал")
	await _tap(&"interact")
	await _wait(1.8)
	await _shot("общий вид")
	var things := view.things()
	things.sort_custom(func(a: HutThing, b: HutThing) -> bool: return a.position.x < b.position.x)
	for thing in things:
		if thing.line(view.master_here()).is_empty():
			continue
		var side := signf(thing.global_position.x - view.at)
		var way: StringName = &"move_right" if side > 0.0 else &"move_left"
		if absf(thing.global_position.x - view.at) > HutView.NEAR:
			Input.action_press(way)
			while (thing.global_position.x - view.at) * side > 0.3 and view.is_open:
				await get_tree().process_frame
			Input.action_release(way)
		await _wait(HutView.DWELL + HutView.APPEAR + 0.6)
		await _shot("%s, кнопка" % thing.name)
		await _tap(&"interact")
		await _wait(2.6)
		await _shot("%s, фраза" % thing.name)
		while view.talking:
			await _tap(&"interact")
			await _wait(0.8)
	await _tap(&"roll")
	await _wait(1.8)
	await _shot("отошёл")
	get_tree().quit()


func _tap(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().physics_frame
		await get_tree().physics_frame


func _wait(time: float) -> void:
	await get_tree().create_timer(time).timeout


func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on


func _shot(what: String) -> void:
	_draw(true)
	for frame in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [OUT, _view_name, _shots])
	print("%02d — %s" % [_shots, what])
	_shots += 1
	_draw(_movie)
