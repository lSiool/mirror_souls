class_name SkirtSway
extends SkeletonModifier3D
## Подол на костях Skirt_<цепочка>_<звено> (tools/characters/herbalist/build_herbalist.py). Клипы о нём не знают, поэтому движение — своё:
## ткань лежит на ногах — цепочка отходит туда, куда её толкает бедро или голень, — а сверху её качает SpringBoneSimulator3D.
## Числа — в долях роста: у модели рост 1.

const LINKS := 3
## Высота, на которой ткань начинает слушаться бедра, и на которой слушается целиком.
const THIGH_FROM := 0.57
const THIGH_FULL := 0.45
## Полоса вокруг колена: ниже — голень.
const KNEE := 0.05
## Насколько подол сзади идёт за поднятой голенью: при беге пятка взлетает, а ткань — нет.
const BACK_SHIN := 0.35
## Зазор между ногой и тканью, которым она выравнивается, пока нога рядом.
const SOFT := 0.03

var _hips := -1
var _thigh := PackedInt32Array()
var _shin := PackedInt32Array()
var _chains := 0
var _knee := 0.28


## Повесить на скелет: сначала подол по ногам, потом качание. null — у модели нет костей подола.
static func attach(skeleton: Skeleton3D) -> SkirtSway:
	if skeleton.find_bone("Skirt_0_0") < 0:
		return null
	var legs := SkirtSway.new()
	legs.name = &"SkirtSway"
	skeleton.add_child(legs)
	var sim := SpringBoneSimulator3D.new()
	sim.name = &"SkirtSpring"
	skeleton.add_child(sim)
	sim.setting_count = legs._chains
	for i in legs._chains:
		sim.set_root_bone_name(i, "Skirt_%d_0" % i)
		sim.set_end_bone_name(i, "Skirt_%d_%d" % [i, LINKS - 1])
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_length(i, 0.13)
		sim.set_stiffness(i, 3.0)
		sim.set_drag(i, 0.5)
		sim.set_gravity(i, 0.0)
	return legs


func _ready() -> void:
	var s := get_skeleton()
	_hips = s.find_bone("Hips")
	for side: String in ["Left", "Right"]:
		_thigh.append(s.find_bone(side + "UpperLeg"))
		_shin.append(s.find_bone(side + "LowerLeg"))
	_knee = s.get_bone_global_rest(_shin[0]).origin.y
	while s.find_bone("Skirt_%d_0" % _chains) >= 0:
		_chains += 1


func _process_modification_with_delta(_delta: float) -> void:
	var s := get_skeleton()
	var hips := s.get_bone_global_pose(_hips) * s.get_bone_global_rest(_hips).affine_inverse()
	var legs: Array[Transform3D] = []
	for i in 2:
		legs.append(s.get_bone_global_pose(_thigh[i]) * s.get_bone_global_rest(_thigh[i]).affine_inverse())
		legs.append(s.get_bone_global_pose(_shin[i]) * s.get_bone_global_rest(_shin[i]).affine_inverse())
	for c in _chains:
		var bones := PackedInt32Array()
		var at: Array[Vector3] = []
		for k in LINKS:
			bones.append(s.find_bone("Skirt_%d_%d" % [c, k]))
			at.append(s.get_bone_global_rest(bones[k]).origin)
		at.append(at[LINKS - 1] + (at[LINKS - 1] - at[LINKS - 2]))
		var to: Array[Vector3] = []
		for p in at:
			to.append(_pushed(p, hips, legs))
		for k in LINKS:
			var rest := hips.basis * (at[k + 1] - at[k])
			var turn := Quaternion(rest.normalized(), (to[k + 1] - to[k]).normalized())
			s.set_bone_global_pose(bones[k], Transform3D(Basis(turn) * hips.basis * s.get_bone_global_rest(bones[k]).basis, to[k]))


## Куда уходит точка подола p (поза покоя): за той ногой, что толкает её наружу сильнее.
func _pushed(p: Vector3, hips: Transform3D, legs: Array[Transform3D]) -> Vector3:
	var still := hips * p
	var out := (hips.basis * Vector3(p.x, 0.0, p.z)).normalized()
	var follow := smoothstep(THIGH_FROM, THIGH_FULL, p.y)
	if follow <= 0.0:
		return still
	var lower := smoothstep(_knee + KNEE, _knee - KNEE, p.y)
	if p.z < 0.0:
		lower *= lerpf(1.0, BACK_SHIN, clampf(-p.z / 0.06, 0.0, 1.0))
	var shift := Vector3.ZERO
	var total := 0.0
	for i in 2:
		var side := smoothstep(-0.09, 0.03, p.x * (1.0 if i == 0 else -1.0))
		var gone := (legs[i * 2] * p).lerp(legs[i * 2 + 1] * p, lower) - still
		var push := gone.dot(out)
		var k := side * smoothstep(-SOFT, SOFT, push) * maxf(push + SOFT, 0.0)
		shift += gone * side * smoothstep(-SOFT, SOFT, push) * k
		total += k
	return still + (shift / total * follow if total > 0.0001 else Vector3.ZERO)
