class_name StepFeet
extends SkeletonModifier3D
## Нога на выступе (§3, автор 2026-12-27): герой не всплывает на мостки, а ставит на них ногу. У каждой стопы своя опора:
## та, что в махе, смотрит вперёд и поднимается на край; та, что стоит, остаётся где стояла; таз — посередине между ними.
## Так же и вниз. На ровном месте и на скатах ничего не меняет.

const LEGS := [["LeftUpperLeg", "LeftLowerLeg", "LeftFoot"], ["RightUpperLeg", "RightLowerLeg", "RightFoot"]]
const STATES: Array[Player.State] = [Player.State.MOVE, Player.State.BLOCK, Player.State.BOW, Player.State.DRINK]
## Скат круче этого — не ступень: стопы остаются как в клипе.
const FLAT := 0.995
## Стопа в махе обгоняет тело; она смотрит на столько вперёд, м и с.
const SWING := 1.15
const LOOK := 0.2
const LOOK_TIME := 0.04
## Как быстро стопа идёт к своей опоре (м/с, растёт с ходом) и таз — к середине (1/с).
const LIFT_SPEED := 2.6
const HIPS_PACE := 11.0
## Щиколотка стоящей ноги над полом, м.
const ANKLE := 0.1
## Щиколотка выше пола на столько, м: стоит … уже в махе.
const RAISED := Vector2(0.13, 0.26)

## От её высоты считается подъём стоп.
var model: Node3D
## На сколько модель сейчас выше тела героя.
var offset := 0.0

var _bones: Array[PackedInt32Array] = []
## Опора каждой стопы (мир) и где стопа была.
var _ground: Array[float] = [0.0, 0.0]
var _want: Array[float] = [0.0, 0.0]
var _was: Array[float] = [0.0, 0.0]
var _known := false
var _weight := 0.0


func _ready() -> void:
	for leg: Array in LEGS:
		_bones.append(PackedInt32Array(leg.map(func(bone: String) -> int: return get_skeleton().find_bone(bone))))


## Каждый физический кадр. stepped — на сколько тело в этом кадре поднялось или опустилось ступенью, а не скатом.
func update(player: Player, stepped: float, delta: float) -> void:
	offset -= stepped
	var body := player.global_position.y
	var on := player.state in STATES and player.is_on_floor()
	_weight = move_toward(_weight, 1.0 if on else 0.0, delta / 0.1)
	if on:
		_feet(player, delta)
	else:
		_known = false
	var middle := (_ground[0] + _ground[1]) * 0.5 - body if _known else 0.0
	offset = lerpf(offset, middle, 1.0 - exp(-HIPS_PACE * maxf(1.0, absf(player.velocity.x) * 0.4) * delta))
	if absf(offset) < 0.001:
		offset = 0.0


func _feet(player: Player, delta: float) -> void:
	var skeleton := get_skeleton()
	var body := player.global_position.y
	var speed := absf(player.velocity.x)
	var way := signf(player.velocity.x)
	var space := player.get_world_3d().direct_space_state
	for i in 2:
		var x := (skeleton.global_transform * skeleton.get_bone_global_pose(_bones[i][2])).origin.x
		var pace := (x - _was[i]) / delta * way
		_was[i] = x
		if not _known:
			_want[i] = body
			_ground[i] = body
		elif speed < 0.3:
			_want[i] = _under(space, player, x, body)
		elif pace > speed * SWING:
			_want[i] = maxf(_under(space, player, x, body), _under(space, player, x + way * (LOOK + speed * LOOK_TIME), body))
		if absf(_want[i] - body) > StepUp.HEIGHT + 0.05:
			_want[i] = body
		_ground[i] = move_toward(_ground[i], _want[i], LIFT_SPEED * maxf(1.0, speed) * delta)
	_known = true


## Высота пола под стопой; не ступень (скат, яма, стена) — высота тела.
func _under(space: PhysicsDirectSpaceState3D, player: Player, x: float, body: float) -> float:
	var hit := LedgeProbe._ray(space, Vector3(x, body + StepUp.HEIGHT + 0.1, 0.0), Vector3(x, body - StepUp.HEIGHT - 0.05, 0.0),
		[player.get_rid()] as Array[RID])
	if hit.is_empty() or hit.normal.y < FLAT or hit.collider is CharacterBody3D or LedgeProbe._special(hit.collider):
		return body
	return hit.position.y


func _process_modification_with_delta(_delta: float) -> void:
	if not _known and _weight <= 0.0:
		return
	var skeleton := get_skeleton()
	var up := skeleton.global_basis.inverse() * Vector3.UP
	# Опоры — от модели, а не от мира: между физическими кадрами она сглажена, и стопы идут с ней.
	var base := model.global_position.y
	for i in 2:
		var lift := _ground[i] - base
		if lift > 0.0:
			# Мах клипа и высота выступа не складываются целиком: иначе колено складывается пополам.
			var swing := skeleton.get_bone_global_pose(_bones[i][2]).origin.dot(up) / up.length_squared() - ANKLE
			lift = maxf(lift - maxf(swing, 0.0) * 0.7, 0.0)
		lift *= _weight
		if absf(lift) > 0.004:
			_reach(skeleton, _bones[i], up * lift, up)


## Сдвинуть стопу на shift, согнув ногу в колене. Стоящая стопа поворот сохраняет, а поднятая идёт за голенью: иначе сапог отрывается.
func _reach(skeleton: Skeleton3D, leg: PackedInt32Array, shift: Vector3, up: Vector3) -> void:
	var hip := skeleton.get_bone_global_pose(leg[0])
	var knee := skeleton.get_bone_global_pose(leg[1])
	var foot := skeleton.get_bone_global_pose(leg[2])
	var a := hip.origin
	var thigh := a.distance_to(knee.origin)
	var shin := knee.origin.distance_to(foot.origin)
	var to := foot.origin + shift - a
	var far := clampf(to.length(), absf(thigh - shin) + 0.02, (thigh + shin) * 0.998)
	var now := foot.origin - a
	var bend := now.cross(knee.origin - a)
	if bend.length_squared() < 1e-8 or to.length_squared() < 1e-6:
		return
	var axis := bend.normalized()
	var at_hip := _angle(thigh, far, shin) - now.angle_to(knee.origin - a)
	var at_knee := _angle(thigh, shin, far) - (a - knee.origin).angle_to(foot.origin - knee.origin)
	var turn := Quaternion(now.normalized(), to.normalized()) * Quaternion(axis, at_hip)
	var fold := turn * Quaternion(axis, at_knee)
	var knee_at := a + turn * (knee.origin - a)
	var foot_at := knee_at + fold * (foot.origin - knee.origin)
	skeleton.set_bone_global_pose(leg[0], Transform3D(Basis(turn) * hip.basis, a))
	skeleton.set_bone_global_pose(leg[1], Transform3D(Basis(fold) * knee.basis, knee_at))
	var raised := smoothstep(RAISED.x, RAISED.y, foot.origin.dot(up) / up.length_squared())
	skeleton.set_bone_global_pose(leg[2], Transform3D(Basis(Quaternion.IDENTITY.slerp(fold, raised)) * foot.basis, foot_at))


## Угол между сторонами p и q треугольника, против стороны r.
static func _angle(p: float, q: float, r: float) -> float:
	return acos(clampf((p * p + q * q - r * r) / (2.0 * p * q), -1.0, 1.0))
