extends Node3D
## Проба рига травницы: готовые клипы из общей библиотеки, подол на физике, фартук и земля на лице — включаются.
##   <godot> --path . --write-movie out.avi --fixed-fps 30 res://tools/characters/herbalist/rig_video.tscn [-- shots] [clips=tale_beast,tale_rope turn=0.9]
## clips — свои клипы (assets/characters/herbalist/clips), каждый один раз; turn — поворот модели.

const MODEL := "res://assets/characters/herbalist/herbalist.glb"
const DIRT := "res://assets/characters/herbalist/herbalist_dirt.png"
## Клип, секунд, поворот модели, фартук, земля на лице, сколько метров камеры по высоте, высота середины.
const PLAN := [[&"Idle", 2.5, 0.0, false, false, 2.1, 0.9], [&"Idle_Talking", 3.5, 0.35, false, false, 1.2, 1.3], [&"Walk", 3.0, 1.57, false, false, 2.1, 0.9],
	[&"Walk", 2.5, 0.5, true, false, 2.1, 0.9], [&"Jog_Fwd", 2.0, 1.2, true, false, 2.1, 0.9], [&"Crouch_Idle", 2.5, 0.9, true, true, 2.1, 0.8],
	[&"Sitting_Enter", 1.6, 0.9, false, false, 2.1, 0.8], [&"Sitting_Talking", 2.5, 0.9, false, false, 2.1, 0.8], [&"Idle", 2.5, 0.2, true, true, 0.62, 1.58]]

var _cam := Camera3D.new()


func _ready() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.3, 0.31, 0.34)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	world.environment.ambient_light_energy = 0.55
	world.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(world)
	for turn: Vector3 in [Vector3(-0.7, 0.6, 1.5), Vector3(-0.5, -1.9, 0.6)]:
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(turn.x, turn.y, 0.0)
		sun.light_energy = turn.z
		sun.shadow_enabled = turn.z > 1.0
		add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(12, 12)
	add_child(floor_mesh)
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(_cam)
	_cam.make_current()
	var body := (load(MODEL) as PackedScene).instantiate() as Node3D
	body.scale = Vector3.ONE * 1.7
	add_child(body)
	var skeleton := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	KeepVolume.attach(skeleton)
	SkirtSway.attach(skeleton)
	var player := AnimationPlayer.new()
	body.add_child(player)
	player.add_animation_library(&"", HeroModel.clip_library())
	player.playback_default_blend_time = 0.3
	var apron := body.find_child("Apron*", true, false) as MeshInstance3D
	print("BONES ", skeleton.get_bone_count(), " apron ", apron)
	var plan := PLAN.duplicate()
	var turned := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("turn="):
			turned = float(arg.trim_prefix("turn="))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("clips="):
			plan = _own_clips(player, arg.trim_prefix("clips=").split(","), turned)
	for i in plan.size():
		var s: Array = plan[i]
		if not player.has_animation(s[0]):
			print("НЕТ КЛИПА ", s[0], " ", player.get_animation_list())
			continue
		body.rotation.y = s[2]
		apron.visible = s[3]
		_dirty(body, s[4])
		_cam.size = s[5]
		_cam.position = Vector3(0.0, s[6], 5.0)
		player.play(s[0])
		await get_tree().create_timer(s[1] * 0.6).timeout
		if "shots" in OS.get_cmdline_user_args():
			get_viewport().get_texture().get_image().save_png("user://herb_%d.png" % i)
		await get_tree().create_timer(s[1] * 0.4).timeout
	get_tree().quit()


## Свои клипы — в плеер; строки плана той же длины, что клип.
func _own_clips(player: AnimationPlayer, names: PackedStringArray, turned: float) -> Array:
	var own := AnimationLibrary.new()
	var rows := []
	for clip in names:
		var scene := (load("res://assets/characters/herbalist/clips/%s.glb" % clip) as PackedScene).instantiate()
		var from := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var moves := from.get_animation(from.get_animation_list()[0]).duplicate() as Animation
		for t in range(moves.get_track_count() - 1, -1, -1):        # подол — за физикой, а не за клипом
			if "Skirt" in String(moves.track_get_path(t)):
				moves.remove_track(t)
		own.add_animation(clip, moves)
		rows.append([StringName("own/" + clip), moves.length, turned, false, false, 2.1, 0.9])
		scene.free()
	player.add_animation_library(&"own", own)
	return rows


func _dirty(body: Node3D, on: bool) -> void:
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var skin := part.mesh.surface_get_material(i) as BaseMaterial3D
			if skin.resource_name == "face":
				var soil := StandardMaterial3D.new()
				soil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				soil.albedo_texture = load(DIRT)
				soil.roughness = 0.95
				skin.next_pass = soil if on else null
