extends Node
## Движение костей модели в клипах — для tools/characters/rig/cloth_fit.py (одежда не заходит в тело).
## <godot> --headless --path . res://tools/characters/rig/clip_bones.tscn -- model=res://….glb clips=Walk,Idle out=C:/…/bones.json
## Ещё: frames=20 — кадров на клип; libs=res://a.glb,res://b.res — откуда клипы (по умолчанию наборы манекена).
## Матрица кости — поза × привязка скина, строками 3×4, порядок костей — как в скине .glb.

const LIBS := "res://assets/characters/mannequin/ual1.glb,res://assets/characters/mannequin/ual2.glb"


func _ready() -> void:
	var args := {"frames": "20", "libs": LIBS}
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.substr(a.find("=") + 1)
	if not (args.has("model") and args.has("clips") and args.has("out")):
		push_error("Нужны model=, clips=, out=")
		get_tree().quit(1)
		return
	var library := AnimationLibrary.new()
	for path: String in args.libs.split(","):
		var found := _library(path)
		for clip in found.get_animation_list():
			if not library.has_animation(clip):
				library.add_animation(clip, found.get_animation(clip))
	var model: Node3D = load(args.model).instantiate()
	add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var mesh: MeshInstance3D = skeleton.find_children("*", "MeshInstance3D", true, false)[0]
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.root_node = player.get_path_to(skeleton.owner)
	player.add_animation_library("", library)
	var volume := KeepVolume.attach(skeleton)
	var out := {}
	for clip: String in args.clips.split(","):
		if not library.has_animation(clip):
			push_error("Нет клипа " + clip)
			continue
		player.play(clip)
		var frames := []
		for i in int(args.frames):
			player.seek(player.current_animation_length * i / int(args.frames), true)
			skeleton.force_update_all_bone_transforms()
			if volume:
				volume.apply()
			frames.append(_bones(skeleton, mesh.skin))
		out[clip] = {"length": player.current_animation_length, "frames": frames}
	var file := FileAccess.open(args.out, FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	print("BONES: OK (%d клипов) %s" % [out.size(), args.out])
	get_tree().quit()


func _library(path: String) -> AnimationLibrary:
	var res := load(path)
	if res is AnimationLibrary:
		return res
	var scene: Node = res.instantiate()
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var library := player.get_animation_library("")
	scene.free()
	return library


func _bones(skeleton: Skeleton3D, skin: Skin) -> Array:
	var row := []
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(i))
		var t := skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(i)
		for r in 3:
			row.append_array([t.basis.x[r], t.basis.y[r], t.basis.z[r], t.origin[r]])
	return row
