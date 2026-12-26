class_name LadderLimbs
extends Node3D
## Лестница (§3.3): позу тела даёт клип подъёма, а кисти и стопы этот узел ставит точно на перекладины (TwoBoneIK3D).
##
## Клип — один круг, две перекладины (CYCLE), и листается высотой героя, а не временем: на любой скорости ладони
## и стопы стоят на месте, пока тело проходит мимо. Вниз — тот же клип в обратную сторону (автор, 2026-12-26).
## Съезд — одна поза: ладони и подошвы на стойках. Между шагом и съездом цели перетекают за BLEND_TIME: герой
## тормозит, и руки с ногами сами находят перекладины той высоты, на которой он оказался.
## Остановился посреди шага — конечность в воздухе доходит до ближней перекладины.

const CYCLE := 2.0 * Ladder.RUNG
## Ноль круга: на этой высоте над полом герой в начале клипа (так собран клип, climb_clip.py).
const START := 0.0
const SAMPLES := 64
const BLEND_TIME := 0.16
const SETTLE_TIME := 0.22
const GRAB_TIME := 0.12
## Концы стоек над полом этажа: выше запястье не поднимается.
const HAND_OVER := 0.0

## Порядок настроек IK: правая кисть, левая кисть, правая стопа, левая стопа.
const LIMBS := [
	["RightUpperArm", "RightLowerArm", "RightHand"],
	["LeftUpperArm", "LeftLowerArm", "LeftHand"],
	["RightUpperLeg", "RightLowerLeg", "RightFoot"],
	["LeftUpperLeg", "LeftLowerLeg", "LeftFoot"],
]

var _ik: TwoBoneIK3D
var _targets: Array[Node3D] = []
var _poles: Array[Node3D] = []
## Путь каждой конечности за круг и её точки опоры: от оси лестницы, высота — от начала круга.
var _path: Array[PackedVector3Array] = []
var _bend: Array[PackedVector3Array] = []
var _rests: Array[Array] = []
var _slide_at: Array[Vector3] = []
var _slide_bend: Array[Vector3] = []
var _slide := 0.0
var _settle := 0.0


## Создать IK на скелете модели. Зовёт HeroModel один раз.
func rig(skeleton: Skeleton3D) -> void:
	_ik = TwoBoneIK3D.new()
	_ik.name = &"LadderIK"
	skeleton.add_child(_ik)
	_ik.set_setting_count(LIMBS.size())
	for i in LIMBS.size():
		_ik.set_root_bone_name(i, LIMBS[i][0])
		_ik.set_middle_bone_name(i, LIMBS[i][1])
		_ik.set_end_bone_name(i, LIMBS[i][2])
		_targets.append(_point("Target%d" % i))
		_ik.set_target_node(i, _ik.get_path_to(_targets[i]))
		_poles.append(_point("Pole%d" % i))
		_ik.set_pole_node(i, _ik.get_path_to(_poles[i]))
	_ik.influence = 0.0


## Снять с клипов путь конечностей: size — масштаб модели, под который собран клип.
func learn(anim: AnimationPlayer, skeleton: Skeleton3D, climb: StringName, slide: StringName, size: float) -> void:
	var length := anim.get_animation(climb).length
	anim.play(climb, 0.0, 0.0)
	for i in LIMBS.size():
		_path.append(PackedVector3Array())
		_bend.append(PackedVector3Array())
	for k in SAMPLES:
		var phase := float(k) / SAMPLES
		anim.seek(phase * length, true)
		for i in LIMBS.size():
			var up := Vector3(0.0, phase * CYCLE, 0.0)
			_path[i].append(_bone(skeleton, LIMBS[i][2]) * size + up)
			_bend[i].append(_pole_of(skeleton, i) * size + up)
	for i in LIMBS.size():
		_rests.append(_rests_of(_path[i]))
	anim.play(slide, 0.0, 0.0)
	anim.seek(0.0, true)
	for i in LIMBS.size():
		_slide_at.append(_bone(skeleton, LIMBS[i][2]) * size)
		_slide_bend.append(_pole_of(skeleton, i) * size)


## Доля круга на высоте героя.
static func phase_at(ladder: Ladder, y: float) -> float:
	return fposmod((y - ladder.global_position.y - START) / CYCLE, 1.0)


## Каждый кадр, пока герой на лестнице. moving — переступает, а не висит; axis — точка на оси модели у ног героя.
func climb(ladder: Ladder, axis: Vector3, moving: bool, sliding: bool, delta: float) -> void:
	if _ik.influence <= 0.0:
		_slide = 1.0 if sliding else 0.0
		_settle = 0.0
	_slide = move_toward(_slide, 1.0 if sliding else 0.0, delta / BLEND_TIME)
	_settle = move_toward(_settle, 0.0 if moving or sliding else 1.0, delta / SETTLE_TIME)
	var turns := (axis.y - ladder.global_position.y - START) / CYCLE
	var phase := turns - floorf(turns)
	var ground := Vector3(axis.x, ladder.global_position.y + START + floorf(turns) * CYCLE, axis.z)
	var turn := Basis(Vector3.UP, ladder.global_rotation.y)
	var slide := smoothstep(0.0, 1.0, _slide)
	for i in LIMBS.size():
		var at := _sample(_path[i], phase)
		at = at.lerp(_nearest(_rests[i], at), smoothstep(0.0, 1.0, _settle))
		# Выше лестницы держаться не за что: ладони остаются на концах стоек и упираются в край.
		if i < 2:
			at.y = minf(at.y, ladder.top_y() + HAND_OVER - ground.y)
		_targets[i].global_position = (ground + turn * at).lerp(axis + turn * _slide_at[i], slide)
		_poles[i].global_position = (ground + turn * _sample(_bend[i], phase)).lerp(axis + turn * _slide_bend[i], slide)
	_ik.influence = move_toward(_ik.influence, 1.0, delta / GRAB_TIME)


## Перелезает через край: руки и ноги плавно переходят к клипу.
func fade(delta: float) -> void:
	_ik.influence = move_toward(_ik.influence, 0.0, delta / BLEND_TIME)


## Герой сошёл с лестницы: IK отпускает конечности.
func release() -> void:
	if _ik:
		_ik.influence = 0.0


func _point(point_name: String) -> Node3D:
	var node := Node3D.new()
	node.name = point_name
	add_child(node)
	node.top_level = true
	return node


## Начало кости: модель смотрит в +Z, а на лестнице — в -Z, поэтому x и z с обратным знаком.
func _bone(skeleton: Skeleton3D, bone: String) -> Vector3:
	var at := skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
	return Vector3(-at.x, at.y, -at.z)


## Куда смотрит локоть или колено: от середины хорды через сустав, на полметра дальше.
func _pole_of(skeleton: Skeleton3D, i: int) -> Vector3:
	var from := _bone(skeleton, LIMBS[i][0])
	var joint := _bone(skeleton, LIMBS[i][1])
	var end := _bone(skeleton, LIMBS[i][2])
	var chord := (end - from).normalized()
	var out := joint - from - chord * (joint - from).dot(chord)
	return joint + out.normalized() * 0.5


## Точки, где конечность стоит: четверть круга и дольше без движения. Плюс те же на круг выше и ниже.
func _rests_of(path: PackedVector3Array) -> Array:
	var rests := []
	for k in SAMPLES:
		var still := true
		for j in range(1, 7):
			var next := path[(k + j) % SAMPLES] + Vector3(0.0, CYCLE if k + j >= SAMPLES else 0.0, 0.0)
			still = still and next.distance_to(path[k]) < 0.02
		if still and (rests.is_empty() or (rests[-1] as Vector3).distance_to(path[k]) > 0.1):
			rests.append(path[k])
	for rest: Vector3 in rests.duplicate():
		rests.append(rest + Vector3(0.0, CYCLE, 0.0))
		rests.append(rest - Vector3(0.0, CYCLE, 0.0))
	return rests


func _nearest(rests: Array, at: Vector3) -> Vector3:
	var best := at
	var far := INF
	for rest: Vector3 in rests:
		if rest.distance_to(at) < far:
			far = rest.distance_to(at)
			best = rest
	return best


func _sample(path: PackedVector3Array, phase: float) -> Vector3:
	var k := phase * SAMPLES
	var from := int(k) % SAMPLES
	var next := path[(from + 1) % SAMPLES] + Vector3(0.0, CYCLE if from == SAMPLES - 1 else 0.0, 0.0)
	return path[from].lerp(next, k - floorf(k))
