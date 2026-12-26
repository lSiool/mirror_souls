class_name KeepVolume
extends SkeletonModifier3D
## Сустав держит объём, когда рука скручена: то же, что «Preserve Volume» в Blender (в Godot такого скиннинга нет).
## Вспомогательные кости Volume-<кость>-<поворот, %>-<сгиб, %> кладёт в модель tools/characters/rig/volume_bones.py;
## здесь каждая встаёт на свою долю между родителем и этой костью: поворот вокруг оси руки — отдельно, сгиб — отдельно.
## Ставить последним модификатором: считает по готовой позе.

const PREFIX := "Volume-"

## Кость → {parent, target — номера; bind_* — привязки скина; pivot — сустав, axis_* — оси до и после него (в пространстве сетки); parts}.
var _joints := {}


## Нужен ли модели: есть ли у скелета такие кости.
static func attach(skeleton: Skeleton3D) -> KeepVolume:
	for bone in skeleton.get_bone_count():
		if skeleton.get_bone_name(bone).begins_with(PREFIX):
			var keep := KeepVolume.new()
			keep.name = &"KeepVolume"
			skeleton.add_child(keep)
			return keep
	return null


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var mesh: MeshInstance3D = skeleton.find_children("*", "MeshInstance3D", true, false)[0]
	var binds := {}
	for i in mesh.skin.get_bind_count():
		var bone := mesh.skin.get_bind_bone(i)
		binds[bone if bone >= 0 else skeleton.find_bone(mesh.skin.get_bind_name(i))] = mesh.skin.get_bind_pose(i)
	for bone in skeleton.get_bone_count():
		var words := skeleton.get_bone_name(bone).split("-")
		if words.size() != 4 or not skeleton.get_bone_name(bone).begins_with(PREFIX):
			continue
		var target := skeleton.find_bone(words[1])
		if target < 0:
			push_error("KeepVolume: нет кости " + words[1])
			continue
		if not _joints.has(target):
			var parent := skeleton.get_bone_parent(target)
			var tip := -1
			for child in skeleton.get_bone_children(target):
				if tip < 0 and not skeleton.get_bone_name(child).begins_with(PREFIX):
					tip = child
			var pivot: Vector3 = binds[target].affine_inverse().origin
			_joints[target] = {parent = parent, bind_parent = binds[parent], bind_target = binds[target], pivot = pivot,
					axis_in = (pivot - binds[parent].affine_inverse().origin).normalized(),
					axis_out = (binds[tip].affine_inverse().origin - pivot).normalized(), parts = []}
		_joints[target].parts.append({bone = bone, turn = float(words[2]) / 100.0, bend = float(words[3]) / 100.0,
				unbind = binds[bone].affine_inverse()})


func _process_modification_with_delta(_delta: float) -> void:
	apply()


func apply() -> void:
	var skeleton := get_skeleton()
	for target: int in _joints:
		var joint: Dictionary = _joints[target]
		var from: Transform3D = skeleton.get_bone_global_pose(joint.parent) * joint.bind_parent
		var to: Transform3D = skeleton.get_bone_global_pose(target) * joint.bind_target
		var turn := (from.basis.orthonormalized().inverse() * to.basis.orthonormalized()).get_rotation_quaternion()
		# поворот вокруг оси предплечья и остаток — сгиб
		var out: Vector3 = joint.axis_out
		var angle := wrapf(2.0 * atan2(Vector3(turn.x, turn.y, turn.z).dot(out), turn.w), -PI, PI)
		var bend := turn * Quaternion(out, angle).inverse()
		for part: Dictionary in joint.parts:
			var axis: Vector3 = (joint.axis_in as Vector3).lerp(out, part.bend).normalized()
			var basis := Basis(Quaternion.IDENTITY.slerp(bend, part.bend) * Quaternion(axis, angle * part.turn))
			var move := Transform3D(basis, joint.pivot - basis * joint.pivot)
			skeleton.set_bone_global_pose(part.bone, from * move * part.unbind)
