class_name Jaw
extends SkeletonModifier3D
## Челюсть своей модели (2026-11-28): кость mixamorig_Jaw (tools/characters/rig/add_jaw.py) клипы не двигают —
## в карте костей её нет, у Mixamo челюсти нет вовсе. Пасть ведёт этот узел по текущему клипу: в покое и на ходу
## закрыта, на рыке, укусе и прыжке раскрыта. Модель сделана с раскрытой пастью (рык), поэтому «закрыть» —
## повернуть челюсть вверх на CLOSED, «раскрыть шире» — вниз на OPEN_EXTRA; 0 — как в модели.
##
## Ось поворота — поперёк морды: перпендикуляр к направлению кости (её +Y) и к «верху» скелета.

const BONE := &"mixamorig_Jaw"
## Закрыть пасть (рад): поворот челюсти вверх от позы модели.
const CLOSED := deg_to_rad(28.0)
## Нижняя челюсть модели коротка (подбородок за носом — «тупорылый»): длиннее вдоль кости и чуть вперёд, всегда.
## Подобрано в Blender по снимкам сбоку (2026-11-28): ×1.35 и 2 см.
const LENGTH := 1.35
const FORWARD := 0.02
## Раскрыть шире модели (рад) — при раскрытости 1.
const OPEN_EXTRA := deg_to_rad(12.0)
## Скорость, с какой пасть следует за клипом (раскрытость в секунду).
const SPEED := 6.0
## Раскрытость по клипам: 0 — закрыта, 0.75 — как в модели, 1 — шире. Прочие клипы — закрыта.
const OPEN_CLIPS := {
	&"Beast_Roar": 1.0, &"Beast_Scream": 1.0, &"Beast_Pounce": 0.9, &"Beast_Maul": 0.8,
	&"Beast_Leap": 0.7, &"Beast_Swipe": 0.35, &"Beast_Punch": 0.3, &"Death01": 0.5,
}

## Плеер клипов модели (HeroModel.anim).
var player: AnimationPlayer
## Раскрытость сейчас (0..1) — для проверки (витрина персонажей).
var openness := 0.0

var _bone := -1
var _axis := Vector3.RIGHT


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	_bone = skeleton.find_bone(BONE)
	if _bone < 0:
		return
	var rest := skeleton.get_bone_global_rest(_bone)
	var forward := rest.basis.y.normalized()
	var side := forward.cross(Vector3.UP).normalized()
	# В системе кости: поворот на +угол вокруг side ведёт кончик челюсти вверх (к Vector3.UP).
	_axis = (rest.basis.inverse() * side).normalized()


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _bone < 0:
		return
	var want := 0.0
	if player and player.is_playing():
		want = OPEN_CLIPS.get(StringName(player.current_animation), 0.0)
	openness = move_toward(openness, want, SPEED * delta)
	# 0 → закрыта (+CLOSED), 0.75 → как в модели (0), 1 → шире (−OPEN_EXTRA).
	var angle := lerpf(CLOSED, 0.0, openness / 0.75) if openness <= 0.75 \
		else lerpf(0.0, -OPEN_EXTRA, (openness - 0.75) / 0.25)
	var rest := skeleton.get_bone_rest(_bone)
	skeleton.set_bone_pose_rotation(_bone, rest.basis.get_rotation_quaternion() * Quaternion(_axis, angle))
	skeleton.set_bone_pose_position(_bone, rest.origin + rest.basis.y.normalized() * FORWARD)
	skeleton.set_bone_pose_scale(_bone, Vector3(1.0, LENGTH, 1.0))
