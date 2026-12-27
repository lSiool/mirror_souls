extends Node
## Посмотреть фон главного меню (§8.12) без игры: один фон или с меню поверх.
## timeout 60 "/c/Program Files/Godot/Godot.exe" --path . res://tools/ui/menu_scene/show_menu_scene.tscn -- shot=имя [menu]
##   — кадр в user://menu_scene/имя.png и время видеокарты на кадр;
## … --write-movie фон.avi --fixed-fps 30 --path . <эта сцена> -- seconds=10 [menu] — ролик («ПЕРВЫЙ КАДР» — откуда резать).
## quality=0…3 — качество графики.
## castle=файл.glb [castle_at=высота,низ,поворот,вбок] — примерить замок, не занося модель в проект. Без аргументов — просто смотреть.

const Build := preload("res://tools/ui/menu_scene/build_menu_scene.gd")


func _ready() -> void:
	GameState.saves_enabled = false
	var args := {}
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	Settings.apply(true)
	if args.has("quality"):
		Settings.set_value(&"quality", int(args["quality"]))
	var started := Time.get_ticks_msec()
	var backdrop: MenuBackdrop
	if args.has("menu"):
		var menu := StartMenu.new()
		menu.info = {"room": &"chapel_yard", "age": 17.25, "seconds": 11520.0}
		menu.slots = [{"slot": 1, "status": SaveStore.Status.OK}] as Array[Dictionary]
		add_child(menu)
		backdrop = menu.get_child(0)
	else:
		backdrop = MenuBackdrop.new()
		add_child(backdrop)
	await backdrop.shown
	if args.has("castle"):
		_try_castle(backdrop.scene, args["castle"], (args.get("castle_at", "165,0,-0.25,136") as String).split_floats(","))
	print("ГОТОВО через %d мс, из них проступает %d" % [Time.get_ticks_msec() - started, roundi(MenuBackdrop.FADE * 1000)])
	print("ПЕРВЫЙ КАДР ", Engine.get_frames_drawn())
	if args.has("shot"):
		var port := backdrop.scene.get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(port, true)
		await get_tree().create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		print("ВИДЕОКАРТА %.1f мс на кадр" % RenderingServer.viewport_get_measured_render_time_gpu(port))
		DirAccess.make_dir_recursive_absolute("user://menu_scene")
		get_viewport().get_texture().get_image().save_png("user://menu_scene/%s.png" % args["shot"])
		get_tree().quit()
	elif args.has("seconds"):
		await get_tree().create_timer(float(args["seconds"])).timeout
		get_tree().quit()


func _try_castle(scene: MenuScene, file: String, about: PackedFloat64Array) -> void:
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	if gltf.append_from_file(file, state) != OK:
		push_error("Не читается: " + file)
		return
	(scene.find_child("Castle", true, false) as Node3D).visible = false
	var model := gltf.generate_scene(state) as Node3D
	Build.place(scene, model, Vector3(about[3], about[1], Build.CASTLE.z), about[0], about[2])
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).layers = 2
