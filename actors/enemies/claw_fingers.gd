class_name ClawFingers
extends SkeletonModifier3D
## Когтистые пальцы своей модели (2026-11-28): клипы сняты на человеческой руке с прямыми пальцами — поза пальца
## из клипа задана относительно эталона профиля (SkeletonProfileHumanoid, пальцы прямые). Если ставить её как есть,
## загнутые когти модели выпрямляются, а на замахе (пальцы разогнуты) изогнутый коготь смотрит назад.
## Здесь движение пальцев из клипа берётся как добавка к позе покоя модели:
##     поза = покой модели × (эталон⁻¹ × поза клипа)
## — изгиб когтей сохраняется, клип лишь сжимает и разжимает его. Пальцы стоят в фильтре fix_silhouette (.glb.import),
## поэтому покой — как в модели.

const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Little"]
const PARTS := {
	"Thumb": ["Metacarpal", "Proximal", "Distal"],
	"Index": ["Proximal", "Intermediate", "Distal"], "Middle": ["Proximal", "Intermediate", "Distal"],
	"Ring": ["Proximal", "Intermediate", "Distal"], "Little": ["Proximal", "Intermediate", "Distal"],
}
## Доля движения клипа (1 — как в клипе; меньше — когти шевелятся скромнее).
var amount := 1.0

var _bones: Array[int] = []
var _ref: Array[Quaternion] = []
var _rest: Array[Quaternion] = []


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var profile := SkeletonProfileHumanoid.new()
	for side in ["Left", "Right"]:
		for finger: String in FINGERS:
			for part: String in PARTS[finger]:
				var name := StringName(side + finger + part)
				var bone := skeleton.find_bone(name)
				var p := profile.find_bone(name)
				if bone < 0 or p < 0:
					continue
				_bones.append(bone)
				_ref.append(profile.get_reference_pose(p).basis.get_rotation_quaternion())
				_rest.append(skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for i in _bones.size():
		var clip := skeleton.get_bone_pose_rotation(_bones[i])
		var move := _ref[i].inverse() * clip
		if amount < 1.0:
			move = Quaternion.IDENTITY.slerp(move, amount)
		skeleton.set_bone_pose_rotation(_bones[i], _rest[i] * move)
