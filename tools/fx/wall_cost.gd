extends Node
## Сколько стоит стена арены (FogGate) видеокарте: без стены, со стеной без отражения, с отражением. Стена в кадре целиком.
##   godot --path . --resolution 1920x1080 res://tools/fx/wall_cost.tscn
## Печатает миллисекунды кадра (медиана) при 1080p и при четырёхкратном числе точек (4K).

const FRAMES := 150


func _ready() -> void:
	GameState.saves_enabled = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = &"cursed_village"
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.5).timeout
	var rooms := main.get_node("RoomManager") as RoomManager
	var player := main.get_node("Player") as Player
	rooms.hud.popup.queue.clear()
	rooms.hud.popup.dismiss()
	var smith := rooms.current_room.get_node("Objects/Blacksmith") as Node3D
	smith.process_mode = Node.PROCESS_MODE_DISABLED
	var y := smith.global_position.y
	player.teleport(Vector3(-7.4, y + 0.1, 0.0))
	var walls := ArenaWalls.new()
	walls.left_x = -10.0
	walls.right_x = 19.0
	walls.height = 9.0
	rooms.current_room.add_child(walls)
	walls.global_position = Vector3(0.0, y, 0.0)
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.global_position = Vector3(-9.0, y + 3.1, 11.0)
	cam.make_current()
	walls.close()
	await get_tree().create_timer(1.5).timeout
	var glass: ShaderMaterial = walls.gates[0]._glass
	var full := glass.shader
	var plain := Shader.new()
	var code := full.code.replace("uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;", "")
	plain.code = code.replace("textureLod(screen, seen_uv, 0.0).rgb", "vec3(0.0)")
	var view := get_viewport()
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	print("COST ", RenderingServer.get_video_adapter_name(), " ", view.get_visible_rect().size, " window ", DisplayServer.window_get_size())
	for scale: float in [1.0, 2.0]:
		view.scaling_3d_scale = scale
		# Два круга: порядок замеров не должен влиять.
		for turn in 2:
			for what: String in ["no wall", "no reflection", "reflection"]:
				walls.visible = what != "no wall"
				for gate in walls.gates:
					gate._glass.shader = full if what == "reflection" else plain
				await _frames(40)
				print("COST x%.0f %-14s %.3f ms" % [scale, what, await _median(view)])
	get_tree().quit()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _median(view: Viewport) -> float:
	var all: Array[float] = []
	for i in FRAMES:
		await get_tree().process_frame
		all.append(RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid()))
	all.sort()
	return all[FRAMES / 2]
