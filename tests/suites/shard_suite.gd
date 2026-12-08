extends "res://tests/suite_base.gd"
## Облик осколка сохранения (§8.4) в room_001: нетронутый спит — кристалл в чаше, не горит; после касания
## кристалл парит над чашей, трещины горят, ладонь героя лежит на кристалле (Player.touching).


func _init() -> void:
	start_room = &"room_001"
	time_limit = 60.0


func body() -> void:
	print("== Спит до касания")
	await put(Vector3(-18.5, 0.1, 0))
	await seconds(0.2)
	var sleeping := room_node("Objects/MirrorShard") as MirrorShard
	check(sleeping.is_awake() or (sleeping.rise == 0.0 and sleeping.shine == 0.0),
		"нетронутый осколок спит: кристалл в чаше, не горит")

	print("== Пробуждение и ладонь")
	await tap("interact")
	await seconds(2.7)
	var awake := room_node("Objects/MirrorShard") as MirrorShard
	check(awake.lit and awake.rise > 0.95 and awake.shine > 0.95 and awake.crystal.position.y > MirrorShard.CRYSTAL_HOVER.y - 0.1,
		"осколок пробудился: кристалл парит над чашей, трещины горят")
	var skeleton := player.model.skeleton
	# Позу после IK скелет держит только в момент обновления (потом возвращает позу клипа) — читаем по сигналу.
	await skeleton.skeleton_updated
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")).origin
	var crystal_mesh := awake.crystal.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var crystal_box := (crystal_mesh.global_transform * crystal_mesh.get_aabb()).grow(0.12)
	check(player.touching == awake.crystal and crystal_box.has_point(hand),
		"ладонь — на кристалле (кисть %s, кристалл %s)" % [hand, crystal_box])
