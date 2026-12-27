class_name HeroModel
extends Node3D
## Манекен героя (§3.3, 2026-11-09): гуманоид на стандартном скелете Godot вместо капсулы.
## Модель и анимации — Quaternius Universal Animation Library 1 и 2 (CC0); кости при импорте
## переименованы в профиль SkeletonProfileHumanoid (tools/characters/setup_mannequin.py),
## поэтому клипы потом лягут на модель автора с тем же профилем. Герой и витрины (hero_body) — на своём теле
## MPFB (HERO, 2026-11-30) с тем же скелетом; враги на манекене.
##
## Модель только показывает: столкновения, хитбоксы и тайминги остаются у Player и AttackStep.
## Клип удара и его отрезок — в AttackStep (anim, anim_from, anim_to): отрезок растягивается
## на длительность стадии, так удар модели попадает в активное окно хитбокса.

const MODEL := preload("res://assets/characters/mannequin/ual1.glb")
const EXTRA := preload("res://assets/characters/mannequin/ual2.glb")
const DAGGER_CAPTURES := preload("res://assets/characters/mannequin/dagger_captures.res")
## Рост модели 1.83 м, капсула героя — 1.8.
const SCALE := 0.98
## Модель героя (2026-11-30, §7.4): тело MPFB на скелете манекена — клипы те же; возраст и телосложение — ключи
## формы (AgeLook.shape_weights). Собирает tools/characters/hero/build_hero_base.py. Рост основы — 1.73 м,
## на сцене — как у манекена.
const HERO := "res://assets/characters/hero/hero.glb"
const HERO_SCALE := SCALE * 1.83 / 1.73
const BLEND := 0.12
## Скорость бега, под которую снят цикл Jog_Fwd, и шага — под Walk.
const JOG_SPEED := 4.0
const WALK_SPEED := 1.6
## Настоящая скорость ног в Walk (замер стоп, tools/video/bow_video): под неё подогнан шаг с луком, чтобы стопы не скользили.
const AIM_PACE := 0.93
## Встал в прицел, пошёл, остановился с натянутым луком.
const AIM_BLEND := 0.18
## Удары серии без своего клипа — по номеру стадии.
const COMBO_ANIMS: Array[StringName] = [&"Sword_Regular_B", &"Sword_Regular_A", &"Sword_Regular_B"]
## Меч в кулаке: поворот и сдвиг от кости кисти (подобраны по снимкам tools/characters/hero_snapshot.gd).
const GRIP_ROTATION := Vector3(0.0, 0.0, -PI * 0.5)
const GRIP_OFFSET := Vector3(0.0, 0.08, 0.02)
## Щит и лук на модели (подобраны по снимкам tools/characters/hero_snapshot.gd): лицо щита —
## его ось +X, клинок лука — ось +Y.
## Поворот (рад) и сдвиг от кости.
const SHIELD_ON_ARM := [Vector3(0.0, PI, 0.0), Vector3(-0.1, 0.16, 0.0)]
const SHIELD_ON_BACK := [Vector3(0.0, PI * 0.5, 0.0), Vector3(0.0, 0.05, -0.2)]
const BOW_IN_HAND := [Vector3(0.0, 0.0, PI * 0.5), Vector3(0.0, 0.06, 0.0)]
## Фонарь (§8.13): ручка — в ладони; на поясе — у левого бедра (поворот не нужен: фонарь висит отвесно сам).
const LANTERN_IN_HAND := [Vector3.ZERO, Vector3(0.0, 0.08, 0.0)]
const LANTERN_ON_BELT := [Vector3.ZERO, Vector3(0.17, 0.02, 0.06)]
## Фонарь перед собой: ладонь впереди и на высоте пояса (доли роста модели), локоть согнут вниз.
const LANTERN_HOLD := Vector3(0.3, 0.6, -0.1)
## Удар в воздухе (2026-11-09, по замечанию автора): вертикальный, снизу вверх, и только
## верхом тела — ноги держат позу прыжка. Клип без костей ног собирается на лету.
const AIR_CLIP := &"Sword_Regular_A"
## Блок одноручным мечом (WeaponClips.TYPE_BLOCKS).
const GUARD_CLIPS := ["res://assets/characters/hero/clips/hero_sword_guard.glb",
	"res://assets/characters/hero/clips/hero_sword_guard_up.glb", "res://assets/characters/hero/clips/hero_sword_guard_down.glb"]
## Поза блока → переход в неё и обратно в стойку (ролики h3to_raise_a_s2 и h3to_lower_a_s2, выбор автора 2026-12-27), с.
const GUARD_MOVES := {&"Sword_Guard": [&"Sword_Guard_Up", &"Sword_Guard_Down"]}
const GUARD_UP_TIME := 0.3
const GUARD_DOWN_TIME := 0.45
## Подъём на ходу: темп ног шага с блоком (скорость блока / AIM_PACE).
const GUARD_WALK_PACE := 1.5
const GUARD_BLEND := 0.06
## Лестница: подъём снят с ролика (автор, 2026-12-26) — один круг, две перекладины; крутится по высоте героя,
## а не по времени, вниз — назад. Съезд — поза. Собраны tools/characters/video2rig/hero_ladder/climb_clip.py.
const LADDER_CLIPS := "res://assets/characters/hero/clips/hero_ladder.glb"
const LADDER_CLIP := &"Ladder_Climb"
const LADDER_SLIDE := &"Ladder_Slide"
## Спрыгнул у пола: [клип, отпустил, коснулся пола, выпрямился] (once_clip.py, ролик h3_drop_a_s1).
const LADDER_DROP := [&"Ladder_Drop", 0.12, 0.62, 2.25]
const LADDER_DROP_CLIP := "res://assets/characters/hero/clips/hero_ladder_drop.glb"
const LADDER_FALL_TIME := 0.25
## Через край наверху (ролик h3_vault_b_s1); _M — с другой ноги. Доля клипа — доля пути героя (Player.ladder_over).
const LADDER_OVER := [&"Ladder_Over", &"Ladder_Over_M"]
const LADDER_OVER_CLIP := "res://assets/characters/hero/clips/hero_ladder_over.glb"
const LADDER_OVER_MIX := 0.16
const LADDER_MOUNT_MIX := 0.14
const LADDER_LAND_MIX := 0.1
## Берётся за лестницу: с ходу и спокойно (ролики h3_mount_b_s1, h3_mount_a_s1). Доля клипа — Player.ladder_mount.
const LADDER_MOUNT := [&"Ladder_Mount", &"Ladder_Mount_M", &"Ladder_Mount_Calm"]
const LADDER_MOUNT_CLIPS := ["res://assets/characters/hero/clips/hero_ladder_mount.glb", "res://assets/characters/hero/clips/hero_ladder_mount_calm.glb"]
## Поворот к лестнице и обратно, рад/с.
const LADDER_TURN := 14.0
## С какой скоростью модель подходит к лестнице, стоящей в глубине, м/с.
const LADDER_STEP := 6.0
## Парирование (§6.1, 2026-11-11): клип, отрезок встречного взмаха [от, до] и до куда доигрывает
## удачное парирование. Щитом — выпад щита навстречу удару, оружием — отбив снизу вверх.
## Играет только верх тела: ноги стоят как стояли.
const PARRY_SHIELD := [&"Shield_OneShot", 0.3, 0.62, 0.83]
const PARRY_BLADE := [&"Melee_Hook", 0.0, 0.3, 0.47]
## Бег: скорость, под которую снят цикл Sprint. Таран плечом: верх тела — кадр выпада со щитом
## (плечо вперёд, голова пригнута), ноги бегут или держат позу прыжка.
const SPRINT_PACE := 9.0
const RAM_POSE := [&"Shield_Dash", 0.3]
## Сколько держится доигрыш удачного парирования.
const PARRY_HIT_TIME := 0.3
const AIR_FROM := 0.15
const LOWER_BODY: Array[String] = [
	"Root", "Hips", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
]

## Тело героя (HERO) вместо манекена — ставят герой и витрины до входа в дерево; враги остаются на манекене.
var hero_body := false
## Масштаб модели при росте по возрасту 1: SCALE у манекена, HERO_SCALE у героя.
var base_scale := SCALE
var anim: AnimationPlayer
var skeleton: Skeleton3D
## Сетки героя с ключами формы (у манекена пусто) и что на них сейчас: возраст и телосложение.
var _shaped: Array[MeshInstance3D] = []
var _shown_age := -1.0
var _shown_build := &""
## Телосложение героя по происхождению (HeroOrigin.build_of) — для update.
var _origin := &""
var _build := &"medium"
## Сетка тела героя (поверхности skin_* — по частям тела) и надетое: ячейка → [id, сетки вещи].
var _body: MeshInstance3D
var _worn := {}
## Что надето на героя сейчас (GameState.armor_slots) — для update: переодеваем, только когда сменилось.
var _dressed_hash := 0
static var _skin_off: ShaderMaterial
## Держатель оружия в правой руке — туда PlayerArms кладёт видимую копию клинка.
var hand: Node3D
## Щит на левом предплечье, щит за спиной, лук в левой руке — туда PlayerArms переносит
## свои щит и лук (§3.3).
var shield_mount: Node3D
var back_mount: Node3D
var bow_grip: Node3D
## Фонарь (§8.13): ручка в левой ладони или крюк на поясе слева.
var lantern_grip: Node3D
var belt_mount: Node3D
var _clip := &""
var _clip_end := 0.0
## Руки и ноги на перекладинах (лестница, §3.3) — создаётся при первом подъёме.
var _ladder: LadderLimbs
var _feet: StepFeet
var _pose_fade: PoseFade
var _on_rungs := false
var _ladder_mix := 0.0
var _ladder_yaw := 0.0
## Где модель была в прошлом кадре — в мире: сторона героя разворачивает родителя разом, а модель у лестницы — нет.
var _seen_yaw := 0.0
var _seen_off := Vector3.ZERO
## Сколько ещё играет взмах парирования — поза блока его не перебивает.
var _parry_left := 0.0
## Блок со своим переходом: поднял ли оружие, сколько ещё поднимать и опускать; парирование — тем же подъёмом.
var _guarding := false
var _guard_left := 0.0
var _lower_left := 0.0
var _parry_guard := false
## Свободная (левая) рука к точке — ладонь на кристалле осколка; создаётся при первом касании.
var _touch_ik: TwoBoneIK3D
var _touch_target: Node3D
var _touch_pole: Node3D


func _ready() -> void:
	# Копия облика (отзвук героя, отражение у осколка) приходит уже с моделью.
	var model := get_child(0) as Node3D if get_child_count() > 0 else null
	if model == null:
		if hero_body and ResourceLoader.exists(HERO):
			model = _hero_model()
		else:
			model = MODEL.instantiate() as Node3D
		add_child(model)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		# В копии облика под моделью и оружие (BoxMesh) — ключи формы только у ArrayMesh.
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh and mesh.get_blend_shape_count() > 0:
			_shaped.append(node as MeshInstance3D)
			if node.name == &"hero_body":
				_body = node as MeshInstance3D
	if not _shaped.is_empty():
		base_scale = HERO_SCALE
	# Модель glTF смотрит в +Z, герой — вправо (+X).
	rotation.y = PI * 0.5
	scale = Vector3.ONE * base_scale
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skeleton = model.find_child("GeneralSkeleton", true, false) as Skeleton3D
	_merge_extra(anim.get_animation_library(&""))
	# Кости без дорожки в клипе держат прежнюю позу, а не встают в покой: удар верхом тела
	# в воздухе оставляет ноги в позе прыжка.
	anim.deterministic = false
	hand = _mount(&"RightHand", &"Grip", [GRIP_ROTATION, GRIP_OFFSET])
	shield_mount = _mount(&"LeftLowerArm", &"ShieldMount", SHIELD_ON_ARM)
	back_mount = _mount(&"UpperChest", &"BackMount", SHIELD_ON_BACK)
	bow_grip = _mount(&"LeftHand", &"BowGrip", BOW_IN_HAND)
	lantern_grip = _mount(&"LeftHand", &"LanternGrip", LANTERN_IN_HAND)
	belt_mount = _mount(&"Hips", &"BeltMount", LANTERN_ON_BELT)
	play(&"Idle")


## Библиотека клипов манекена (UAL 1 + 2 после первого _merge_extra) — для моделей со своим скелетом
## того же гуманоидного профиля (EnemyModel.OWN_MODELS).
static func clip_library() -> AnimationLibrary:
	var donor := MODEL.instantiate()
	var lib := (donor.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_library(&"")
	donor.free()
	_merge_extra(lib)
	return lib


## Тело героя: своих клипов в .glb нет — плеер с общей библиотекой манекена (скелет тот же).
static func _hero_model() -> Node3D:
	var model := (load(HERO) as PackedScene).instantiate() as Node3D
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		player = AnimationPlayer.new()
		player.name = &"AnimationPlayer"
		model.add_child(player)
	if player.has_animation_library(&""):
		player.remove_animation_library(&"")
	player.add_animation_library(&"", clip_library())
	return model


## Возраст и телосложение на модели: рост — масштабом (AgeLook.body_scale), у героя лицо и тело — ключами
## формы (плечи раздаются в ключах, масштаб ровный); у манекена — как у капсулы.
func show_age(age: float, build := &"medium") -> void:
	if _shaped.is_empty():
		scale = AgeLook.body_scale(age) * base_scale
		return
	scale = Vector3.ONE * AgeLook.body_scale(age).y * base_scale
	if absf(age - _shown_age) < 0.01 and build == _shown_build:
		return
	_shown_age = age
	_shown_build = build
	var weights := AgeLook.shape_weights(age, build)
	for mesh in _shaped:
		for key: StringName in weights:
			var index := mesh.find_blend_shape_by_name(key)
			if index >= 0:
				mesh.set_blend_shape_value(index, weights[key])


## Надетое на теле героя (§8.12, 2026-12-01): у каждой ячейки брони — вещь ArmorData.look на скелете героя
## (ключи формы те же — садится на любой возраст и сложение), закрытые ею части тела не рисуются (hides).
## slots — ячейка → id, как GameState.armor_slots. У манекена вещей нет.
func dress(slots: Dictionary) -> void:
	if _body == null:
		return
	for slot: StringName in ArmorData.SLOTS:
		var id: StringName = slots.get(slot, &"")
		var worn: Array = _worn.get(slot, [&"", []])
		if worn[0] == id:
			continue
		for mesh: MeshInstance3D in worn[1]:
			_shaped.erase(mesh)
			mesh.queue_free()
		_worn[slot] = [id, _put_on(ArmorData.by_id(id))]
	_shown_age = -1.0
	var hidden: Array[StringName] = []
	for slot: StringName in _worn:
		var data := ArmorData.by_id(_worn[slot][0])
		if data:
			hidden.append_array(data.hides)
	for surface in _body.mesh.get_surface_count():
		var part := _body.mesh.surface_get_material(surface)
		var hide := part != null and StringName(part.resource_name) in hidden
		_body.set_surface_override_material(surface, _hidden_skin() if hide else null)


## Сетки надетой вещи в ячейке (пусто — ничего не видно) и спрятана ли часть тела под одеждой — для тестов и витрин.
func worn(slot: StringName) -> Array:
	return _worn.get(slot, [&"", []])[1]


func is_hidden(part: StringName) -> bool:
	if _body == null:
		return false
	for surface in _body.mesh.get_surface_count():
		var skin := _body.mesh.surface_get_material(surface)
		if skin and StringName(skin.resource_name) == part:
			return _body.get_surface_override_material(surface) == _skin_off and _skin_off != null
	return false


## Сетки вещи — на скелет героя (кости те же по именам); остальное из сцены вещи не нужно.
func _put_on(data: ArmorData) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if data == null or data.look == "" or not ResourceLoader.exists(data.look):
		return meshes
	var scene := (load(data.look) as PackedScene).instantiate()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var at := mesh.transform
		mesh.get_parent().remove_child(mesh)
		mesh.owner = null
		skeleton.add_child(mesh)
		mesh.transform = at
		mesh.skeleton = mesh.get_path_to(skeleton)
		meshes.append(mesh)
		var shapes := mesh.mesh as ArrayMesh
		if shapes and shapes.get_blend_shape_count() > 0:
			_shaped.append(mesh)
	scene.free()
	return meshes


## Кожа под одеждой: поверхность не рисуется вовсе (не просвечивает в движении сквозь ткань).
static func _hidden_skin() -> Material:
	if _skin_off == null:
		var shader := Shader.new()
		shader.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nvoid fragment() { discard; }\n"
		_skin_off = ShaderMaterial.new()
		_skin_off.shader = shader
	return _skin_off


## Точка на кости: узел-держатель со сдвигом. У копии облика она уже есть — берём её.
func _mount(bone_name: StringName, mount_name: StringName, at: Array) -> Node3D:
	var mount := skeleton.find_child(String(mount_name), true, false) as Node3D
	if mount:
		return mount
	var bone := BoneAttachment3D.new()
	bone.name = bone_name
	bone.bone_name = String(bone_name)
	skeleton.add_child(bone)
	mount = Node3D.new()
	mount.name = mount_name
	mount.rotation = at[0]
	mount.position = at[1]
	bone.add_child(mount)
	return mount


## Клипы второго набора — в общую библиотеку: скелет у них один.
static func _merge_extra(lib: AnimationLibrary) -> void:
	# Библиотека общая для всех копий модели: второй раз сливать не нужно.
	if lib.has_animation(&"Consume"):
		return
	var extra := EXTRA.instantiate()
	var from := (extra.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_library(&"")
	var libraries: Array[AnimationLibrary] = [from, DAGGER_CAPTURES]
	for path: String in GUARD_CLIPS:
		var guard := (load(path) as PackedScene).instantiate()
		libraries.append((guard.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_library(&""))
		guard.free()
	for library in libraries:
		for clip in library.get_animation_list():
			if not lib.has_animation(clip):
				lib.add_animation(clip, library.get_animation(clip))
	extra.free()


## Зацикленный или долгий клип; тот же клип не перезапускается, только меняет скорость.
func play(clip: StringName, speed := 1.0, blend := BLEND) -> void:
	if clip == _clip and anim.is_playing():
		anim.speed_scale = speed
		return
	_clip = clip
	_clip_end = 0.0
	anim.speed_scale = speed
	anim.play(clip, blend)


## Отрезок клипа [from, to] растягивается на time секунд; to = 0 — до конца клипа.
func play_span(clip: StringName, from: float, to: float, time: float, blend := 0.08) -> void:
	if not anim.has_animation(clip):
		return
	var length := anim.get_animation(clip).length
	var end := to if to > from else length
	_clip = clip
	_clip_end = end
	anim.speed_scale = (end - from) / maxf(time, 0.05)
	anim.play(clip, blend)
	anim.seek(from, true)


## Застыть на кадре клипа (вис на уступе, заряд, блок, прицел). Играется клип-поза из одного кадра:
## у остановленного клипа (speed_scale = 0) не идёт и переход, и модель оставалась в прежней стойке.
func hold(clip: StringName, at: float, blend := BLEND) -> void:
	play(_frozen(clip, at), 1.0, blend)


## Клип-поза: кадр клипа на времени at, зацикленный.
func _frozen(clip: StringName, at: float) -> StringName:
	var pose := StringName("%s@%.2f" % [clip, at])
	var lib := anim.get_animation_library(&"")
	if lib.has_animation(pose) or not anim.has_animation(clip):
		return pose if lib.has_animation(pose) else clip
	var from := anim.get_animation(clip)
	var still := Animation.new()
	still.length = 0.2
	still.loop_mode = Animation.LOOP_LINEAR
	for track in from.get_track_count():
		var kind := from.track_get_type(track)
		var value: Variant
		match kind:
			Animation.TYPE_POSITION_3D: value = from.position_track_interpolate(track, at)
			Animation.TYPE_ROTATION_3D: value = from.rotation_track_interpolate(track, at)
			Animation.TYPE_SCALE_3D: value = from.scale_track_interpolate(track, at)
			_: continue
		var to := still.add_track(kind)
		still.track_set_path(to, from.track_get_path(track))
		match kind:
			Animation.TYPE_POSITION_3D: still.position_track_insert_key(to, 0.0, value)
			Animation.TYPE_ROTATION_3D: still.rotation_track_insert_key(to, 0.0, value)
			Animation.TYPE_SCALE_3D: still.scale_track_insert_key(to, 0.0, value)
	lib.add_animation(pose, still)
	return pose


## Удар: клип стадии, иначе — по номеру в серии.
## В воздухе — всегда вертикальный удар снизу верхом тела.
func attack(step: AttackStep, index: int, airborne := false) -> void:
	if airborne and not (step.air_clip and anim.has_animation(step.anim)):
		play_span(_upper(AIR_CLIP), AIR_FROM, 0.0, step.duration)
		return
	var clip := step.anim
	if clip == &"":
		clip = COMBO_ANIMS[clampi(index - 1, 0, COMBO_ANIMS.size() - 1)]
	# Удар в прыжке своим клипом (AttackStep.air_clip) — верхом тела, ноги держат позу прыжка.
	play_span(_upper(clip) if airborne else clip, step.anim_from, step.anim_to, step.duration)


## Копия клипа без костей ног и таза — только верх тела.
func _upper(clip: StringName) -> StringName:
	var upper := StringName(String(clip) + "_Upper")
	var lib := anim.get_animation_library(&"")
	if not lib.has_animation(upper):
		var copy := anim.get_animation(clip).duplicate(true) as Animation
		for track in range(copy.get_track_count() - 1, -1, -1):
			if String(copy.track_get_path(track).get_concatenated_subnames()) in LOWER_BODY:
				copy.remove_track(track)
		lib.add_animation(upper, copy)
	return upper


## Каждый кадр: поза по состоянию героя. Удары запускает сигнал attack_step_started.
func update(player: Player) -> void:
	# Отрезок клипа доигран — держим последний кадр, а не уходим в начало.
	if _clip_end > 0.0 and anim.current_animation_position >= _clip_end:
		anim.speed_scale = 0.0
	# Рост и сложение по возрасту (§1.3), телосложение — по происхождению героя.
	if GameState.hero_origin != _origin:
		_origin = GameState.hero_origin
		_build = HeroOrigin.build_of(_origin)
	show_age(player.stats.current_age, _build)
	if GameState.armor_slots.hash() != _dressed_hash:
		_dressed_hash = GameState.armor_slots.hash()
		dress(GameState.armor_slots)
	if player.lying:
		# Лежит (пробуждение в хижине): первый кадр «встать с пола».
		hold(&"LayToIdle", 0.0)
		return
	if player.sitting:
		# Сидит у осколка: очнулся после гибели на уровне-забеге (§8.11).
		play(&"Sitting_Idle")
		return
	if player.state == Player.State.LADDER and player.ladder:
		_on_ladder(player)
		_remember(player)
		return
	_off_ladder(player)
	_remember(player)
	_left_arm(player)
	if _parry_left > 0.0:
		_parry_left -= get_physics_process_delta_time()
		if player.state in [Player.State.MOVE, Player.State.BLOCK]:
			if _parry_guard:
				_guard(player, absf(player.velocity.x))
			return
		_parry_left = 0.0
	var vx := absf(player.velocity.x)
	if player.state == Player.State.MOVE:
		if _lower(player, vx):
			return
	elif player.state != Player.State.BLOCK:
		_guarding = false
		_lower_left = 0.0
	match player.state:
		Player.State.MOVE:
			if player.ladder_drop > 0.0:
				_drop_from_ladder(player)
			elif not player.is_on_floor():
				if player.ramming:
					play(_posed(&"Jump", RAM_POSE[0], RAM_POSE[1]))
				else:
					play(&"Jump_Start" if player.velocity.y > 2.0 else &"Jump")
			elif vx < 0.3:
				# Со щитом — щитовая стойка: предплечье со щитом поднято перед корпусом.
				# У осколка — смирно, ладонь на кристалле.
				if player.touching:
					play(&"Idle")
				elif player.shield_in_hand():
					play(&"Idle_Shield")
				else:
					# Своя стойка оружия (WeaponData.idle_anim, WeaponClips), иначе общая.
					play(WeaponClips.idle(player.weapon, &"Sword_Idle") if player.arms.armed else &"Idle")
			elif vx < WALK_SPEED * 1.3:
				play(&"Walk", vx / WALK_SPEED)
			elif player.ramming:
				play(_posed(&"Sprint", RAM_POSE[0], RAM_POSE[1]), clampf(vx / SPRINT_PACE, 0.8, 1.6))
			elif player.sprinting:
				play(&"Sprint", clampf(vx / SPRINT_PACE, 0.8, 1.6))
			else:
				play(&"Jog_Fwd", clampf(vx / JOG_SPEED, 0.7, 1.8))
		Player.State.ROLL:
			if _clip != &"Roll":
				play_span(&"Roll", 0.12, 1.05, player.stats.roll_duration, 0.05)
		Player.State.SLIDE:
			play(&"Slide")
		Player.State.CLIMB, Player.State.LADDER:
			play(&"ClimbUp_1m", 0.6 if vx + absf(player.velocity.y) > 0.2 else 0.0)
		Player.State.LEDGE_HANG:
			hold(&"ClimbUp_1m", 0.0)
		Player.State.LEDGE_CLIMB:
			if _clip != &"ClimbUp_1m" or anim.speed_scale == 0.0:
				play_span(&"ClimbUp_1m", 0.0, 0.0, 0.35)
		Player.State.HURT:
			if _clip != &"Hit_Chest":
				play_span(&"Hit_Chest", 0.0, 0.0, 0.3, 0.05)
		Player.State.GUARD_BROKEN:
			play(&"Idle_Shield_Break")
		Player.State.BLOCK:
			if player.shield_in_hand():
				# Щит выставлен вперёд на вытянутой руке.
				_hold_walking(player, &"Shield_OneShot", 0.5, vx)
			else:
				_guard(player, vx)
		Player.State.DEAD:
			if _clip != &"Death01":
				play_span(&"Death01", 0.0, 0.0, 1.6, 0.1)
		Player.State.DRINK:
			play(&"Consume")
		Player.State.THROW:
			play(&"OverhandThrow", 1.6)
		Player.State.CAST:
			# Посох вперёд — вспышка на cast_time (§6.2).
			if _clip != &"Spell_Simple_Shoot":
				play_span(&"Spell_Simple_Shoot", 0.0, 0.0, player._cast_spell.duration, 0.06)
		Player.State.BOW:
			# Поза прицела: вверх, прямо, вниз.
			var aim := player._aim_angle()
			var pose := &"Pistol_Aim_Up" if aim > 0.4 else (&"Pistol_Aim_Down" if aim < -0.4 else &"Pistol_Aim_Neutral")
			_hold_walking(player, pose, 0.0, vx)
		Player.State.CHARGE:
			var pose := WeaponClips.charge(player.weapon, [&"Sword_Dash", 0.25])
			hold(pose[0], pose[1])
		Player.State.PLUNGE:
			play(&"Jump")
		Player.State.HOOK:
			# Бросок цепи — взмах сверху; дальше висит на руке, как на уступе (своего клипа пока нет).
			if player._hook_caught:
				hold(&"ClimbUp_1m", 0.0)
			else:
				hold(&"OverhandThrow", 0.45)


## Лестница: лицом к ней, спиной к камере; тело — клип по высоте, ладони и стопы на перекладинах — LadderLimbs.
func _on_ladder(player: Player) -> void:
	var delta := get_physics_process_delta_time()
	# Берётся за лестницу: переход из прежней позы — свой. Запомнить её до подготовки клипов: та ставит модель в чужие позы.
	var enter := not _on_rungs
	_on_rungs = true
	if _pose_fade == null:
		_pose_fade = PoseFade.new()
		_pose_fade.name = &"PoseFade"
		skeleton.add_child(_pose_fade)
	if enter:
		_pose_fade.start(LADDER_MOUNT_MIX)
	if _ladder == null:
		_ladder_clips()
		_ladder = LadderLimbs.new()
		_ladder.name = &"LadderLimbs"
		add_child(_ladder)
		_ladder.rig(skeleton)
		_ladder.learn(anim, skeleton, LADDER_CLIP, LADDER_SLIDE, base_scale)
		_clip = &""
	global_rotation.y = _seen_yaw
	global_position = player.global_position + _seen_off
	if player.ladder_over >= 0.0:
		_over_edge(player, enter, delta)
		return
	# Модель смотрит в +Z, а лестница перед героем — в -Z её узла, при любом развороте обоих.
	var parent := get_parent() as Node3D
	_ladder_yaw = player.ladder.global_rotation.y
	rotation.y = rotate_toward(rotation.y, PI + _ladder_yaw - parent.global_rotation.y, LADDER_TURN * delta)
	var axis := player.ladder.body_at(player.global_position.y)
	# Лестница бывает в глубине комнаты: шаг к ней, а не скачок. На самой лестнице модель уже там.
	var off := Vector2(global_position.x - axis.x, global_position.z - axis.z).move_toward(Vector2.ZERO, LADDER_STEP * delta)
	axis += Vector3(off.x, 0.0, off.y)
	global_position = axis
	if player.ladder_mount >= 0.0:
		_ladder.fade(delta)
		var mount: StringName = LADDER_MOUNT[2 if player.ladder_mount_calm else int(player.ladder_mount_other)]
		play(mount, 1.0, 0.0 if enter else LADDER_MOUNT_MIX)
		anim.seek(player.ladder_mount * (anim.get_animation(mount).length - 0.02), true)
		return
	# Подъём листает высота, но на нулевой скорости замер бы и переход из прежней позы: пока он идёт, клип играет.
	var clip := LADDER_SLIDE if player.ladder_sliding else LADDER_CLIP
	_ladder_mix = LadderLimbs.BLEND_TIME if clip != _clip else maxf(_ladder_mix - delta, 0.0)
	play(clip, 1.0 if _ladder_mix > 0.0 or player.ladder_sliding else 0.0, 0.0 if enter else LadderLimbs.BLEND_TIME)
	if not player.ladder_sliding:
		anim.seek(LadderLimbs.phase_at(player.ladder, axis.y) * anim.get_animation(LADDER_CLIP).length, true)
	_ladder.climb(player.ladder, axis, absf(player.velocity.y) > 0.05, player.ladder_sliding, delta)


func _remember(player: Player) -> void:
	_seen_yaw = global_rotation.y
	_seen_off = global_position - player.global_position


## Перелезает через край: тело — по доле пути, из глубины комнаты выходит на дорожку, у прямой лестницы — лицом к краю.
func _over_edge(player: Player, enter: bool, delta: float) -> void:
	var over := player.ladder
	var p := player.ladder_over
	var along := -PI * 0.5 * over.exit_dir
	var turn := along if over.side() != 0.0 else lerp_angle(over.global_rotation.y, along, smoothstep(0.0, 0.3, p))
	_ladder_yaw = turn
	rotation.y = rotate_toward(rotation.y, PI + turn - (get_parent() as Node3D).global_rotation.y, LADDER_TURN * delta)
	var axis := over.body_at(player.global_position.y)
	var out := 1.0 - (smoothstep(0.45, 1.0, p) if over.side() != 0.0 else smoothstep(0.0, 0.35, p))
	var to := player.global_position + Vector3(0.0, 0.0, axis.z * out)
	global_position = to + (global_position - to).move_toward(Vector3.ZERO, LADDER_STEP * delta) * Vector3(0.0, 0.0, 1.0)
	var clip: StringName = LADDER_OVER[posmod(roundi((over.over_from() - Ladder.START) / Ladder.RUNG), 2)]
	play(clip, 1.0, 0.0 if enter else LADDER_OVER_MIX)
	anim.seek(p * (anim.get_animation(clip).length - 0.02), true)
	_ladder.over(over, skeleton, p, 2 if clip == LADDER_OVER[0] else 3, delta)


## Клипы лестницы — в общую библиотеку, один раз на игру.
func _ladder_clips() -> void:
	var lib := anim.get_animation_library(&"")
	if lib.has_animation(LADDER_CLIP):
		return
	for path: String in [LADDER_CLIPS, LADDER_DROP_CLIP, LADDER_OVER_CLIP] + LADDER_MOUNT_CLIPS:
		var scene := (load(path) as PackedScene).instantiate()
		var from := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for clip in from.get_animation_list():
			var copy := from.get_animation(clip).duplicate(true) as Animation
			copy.loop_mode = Animation.LOOP_LINEAR if clip in [LADDER_CLIP, LADDER_SLIDE] else Animation.LOOP_NONE
			lib.add_animation(clip, copy)
		scene.free()


## Сошёл: модель возвращается из глубины комнаты на дорожку, а спрыгивая, до конца смотрит на лестницу.
func _off_ladder(player: Player) -> void:
	_on_rungs = false
	if _ladder == null or (position == Vector3.ZERO and rotation.y == PI * 0.5):
		return
	_ladder.release()
	global_position = player.global_position + _seen_off.move_toward(Vector3.ZERO, LADDER_STEP * get_physics_process_delta_time())
	rotation.y = PI + _ladder_yaw - (get_parent() as Node3D).global_rotation.y if player.ladder_drop > 0.0 else PI * 0.5


func _drop_from_ladder(player: Player) -> void:
	var fell := player.is_on_floor()
	if _clip != LADDER_DROP[0]:
		play_span(LADDER_DROP[0], LADDER_DROP[1], LADDER_DROP[2], LADDER_FALL_TIME)
	if fell and _clip_end == LADDER_DROP[2]:
		_pose_fade.start(LADDER_LAND_MIX)
		play_span(LADDER_DROP[0], LADDER_DROP[2], LADDER_DROP[3], Player.LADDER_LAND_TIME, 0.0)


## Левая рука: ладонь на кристалле осколка, иначе — фонарь перед собой (§8.13), иначе — по клипу.
func _left_arm(player: Player) -> void:
	var crystal := player.touching
	if crystal != null and is_instance_valid(crystal):
		_touch(crystal)
	elif player.lantern_in_hand() and player.state == Player.State.MOVE:
		_lantern_pose(player.facing)
	elif _touch_ik:
		_touch_ik.influence = 0.0


## Фонарь на чуть согнутой руке впереди, у пояса: так светят под ноги и вперёд.
func _lantern_pose(facing: float) -> void:
	_left_ik()
	var tall := scale.y / base_scale * 1.75
	_touch_target.global_position = global_position + Vector3(facing * LANTERN_HOLD.x, LANTERN_HOLD.y * tall, LANTERN_HOLD.z * facing)
	_touch_pole.global_position = global_position + Vector3(-facing * 0.15, 0.5 * tall, -0.7 * facing)
	_touch_ik.influence = 1.0


## Ладонь на кристалле осколка (§8.4, 2026-11-10): герой стоит смирно, левая рука — свободная, меч
## остаётся в правой — тянется к кристаллу.
func _touch(crystal: Node3D) -> void:
	_left_ik()
	# Ладонь — на ближней к герою грани кристалла, чуть ниже середины; локоть — вниз и наружу.
	var side := signf(crystal.global_position.x - global_position.x)
	var at := crystal.global_position + Vector3(-side * 0.18, -0.12, 0.08)
	_touch_target.global_position = at
	_touch_pole.global_position = global_position + Vector3(side * 0.1, 0.6, -0.8)
	_touch_ik.influence = 1.0


## IK левой руки (ладонь к точке) — создаётся при первом касании или фонаре.
func _left_ik() -> void:
	if _touch_ik == null:
		_touch_ik = TwoBoneIK3D.new()
		_touch_ik.name = &"TouchIK"
		skeleton.add_child(_touch_ik)
		_touch_ik.set_setting_count(1)
		_touch_ik.set_root_bone_name(0, "LeftUpperArm")
		_touch_ik.set_middle_bone_name(0, "LeftLowerArm")
		_touch_ik.set_end_bone_name(0, "LeftHand")
		_touch_target = Node3D.new()
		_touch_target.top_level = true
		add_child(_touch_target)
		_touch_pole = Node3D.new()
		_touch_pole.top_level = true
		add_child(_touch_pole)
		_touch_ik.set_target_node(0, _touch_ik.get_path_to(_touch_target))
		_touch_ik.set_pole_node(0, _touch_ik.get_path_to(_touch_pole))


## Нажат блок, герой умеет парировать: встречный взмах на окно парирования.
func parry(shield: bool, window: float, weapon: WeaponData) -> void:
	_parry_guard = not shield and GUARD_MOVES.has(WeaponClips.block(weapon, [&""])[0])
	if _parry_guard:
		_parry_left = window
		return
	var move: Array = PARRY_SHIELD if shield else PARRY_BLADE
	play_span(_upper(move[0]), move[1], move[2], window, 0.04)
	_parry_left = window


## Удар отбит: взмах доигрывает до конца — враг раскрыт.
func parry_hit(shield: bool) -> void:
	if _parry_guard:
		# Отбив — резкий конец того же подъёма: клинок встречает удар.
		_parry_guard = false
		_guarding = true
		_guard_left = 0.0
		var up: StringName = GUARD_MOVES[&"Sword_Guard"][0]
		play_span(up, anim.get_animation(up).length * 0.5, 0.0, PARRY_HIT_TIME * 0.6, 0.03)
		_parry_left = PARRY_HIT_TIME
		return
	var move: Array = PARRY_SHIELD if shield else PARRY_BLADE
	play_span(_upper(move[0]), move[2], move[3], PARRY_HIT_TIME, 0.02)
	_parry_left = PARRY_HIT_TIME


## Низкий выступ: стопы — каждая на своей опоре, модель поднимается между ними (StepFeet).
func step(player: Player, stepped: float, delta: float) -> void:
	if _feet == null:
		_feet = StepFeet.new()
		_feet.name = &"StepFeet"
		_feet.model = self
		skeleton.add_child(_feet)
	_feet.update(player, stepped, delta)
	position.y = _feet.offset


## Блок оружием. Со своим переходом (GUARD_MOVES) — сперва подъём: стоя — весь клип с шагом, на ходу — руками, ноги идут.
func _guard(player: Player, vx: float) -> void:
	var guard := WeaponClips.block(player.weapon, [&"Sword_Block", 0.35])
	if not GUARD_MOVES.has(guard[0]):
		_hold_walking(player, guard[0], guard[1], vx)
		return
	if not _guarding:
		# Опускал, но передумал — поднимает с того же места.
		_guarding = true
		_guard_left = GUARD_UP_TIME * (1.0 - _lower_left / GUARD_DOWN_TIME)
		_lower_left = 0.0
		_clip = &""
	_guard_left -= get_physics_process_delta_time()
	if _guard_left <= 0.0:
		_hold_walking(player, guard[0], guard[1], vx)
		return
	var up: StringName = GUARD_MOVES[guard[0]][0]
	var walking := vx >= 0.3 and player.is_on_floor()
	var clip := _walking_move(&"Walk", up, GUARD_UP_TIME, GUARD_WALK_PACE) if walking else up
	if _clip == clip:
		return
	var done := 1.0 - _guard_left / GUARD_UP_TIME
	if walking:
		play(clip, GUARD_WALK_PACE, GUARD_BLEND)
		anim.seek(done * GUARD_UP_TIME * GUARD_WALK_PACE)
	else:
		play_span(clip, done * anim.get_animation(clip).length, 0.0, _guard_left, GUARD_BLEND)


## Отпустил блок: опускает оружие в стойку, пока стоит или останавливается; пошёл дальше — обычный переход.
func _lower(player: Player, vx: float) -> bool:
	if _guarding:
		_guarding = false
		_lower_left = GUARD_DOWN_TIME * (1.0 - maxf(_guard_left, 0.0) / GUARD_UP_TIME)
		_clip = &""
	if _lower_left <= 0.0:
		return false
	var guard := WeaponClips.block(player.weapon, [&""])
	var going := vx >= 0.3 and Input.get_axis("move_left", "move_right") != 0.0
	if going or vx > WALK_SPEED * 1.3 or not player.is_on_floor() or not player.arms.armed or not GUARD_MOVES.has(guard[0]):
		_lower_left = 0.0
		return false
	var down: StringName = GUARD_MOVES[guard[0]][1]
	if _clip != down:
		play_span(down, (1.0 - _lower_left / GUARD_DOWN_TIME) * anim.get_animation(down).length, 0.0, _lower_left, GUARD_BLEND)
	_lower_left -= get_physics_process_delta_time()
	return true


## Клип base с движением move верхом тела: первые time секунд при темпе ног pace. Таз качается, корпус — как в move.
func _walking_move(base: StringName, move: StringName, time: float, pace: float) -> StringName:
	var mixed := StringName("%s+%s" % [base, move])
	var lib := anim.get_animation_library(&"")
	if lib.has_animation(mixed):
		return mixed
	var copy := anim.get_animation(base).duplicate(true) as Animation
	for track in range(copy.get_track_count() - 1, -1, -1):
		if String(copy.track_get_path(track).get_concatenated_subnames()) not in LOWER_BODY:
			copy.remove_track(track)
	var from := anim.get_animation(move)
	var hips := _bone_track(copy, "Hips")
	var move_hips := _bone_track(from, "Hips")
	var steps := ceili(time * 60.0)
	for track in from.get_track_count():
		var bone := String(from.track_get_path(track).get_concatenated_subnames())
		if bone in LOWER_BODY or from.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var to := copy.add_track(Animation.TYPE_ROTATION_3D)
		copy.track_set_path(to, from.track_get_path(track))
		for i in steps + 1:
			var at := from.length * i / steps
			var when := time * pace * i / steps
			var turn := from.rotation_track_interpolate(track, at)
			if bone == "Spine" and hips >= 0 and move_hips >= 0:
				turn = copy.rotation_track_interpolate(hips, when).inverse() * from.rotation_track_interpolate(move_hips, at) * turn
			copy.rotation_track_insert_key(to, when, turn)
	lib.add_animation(mixed, copy)
	return mixed


## Застывшая поза (прицел, блок); пошёл — ноги шагают, а руки и корпус держат её; пятится — шаг назад.
func _hold_walking(player: Player, pose: StringName, at: float, vx: float) -> void:
	if vx < 0.3 or not player.is_on_floor() or not anim.has_animation(pose):
		hold(pose, at, AIM_BLEND if player.state == Player.State.BOW else BLEND)
	else:
		_aim_walk(pose, at, player.velocity.x * player.facing / AIM_PACE)


## Шаг с прицелом: сменилась только высота прицела — ноги идут дальше, а не начинают шаг заново.
func _aim_walk(pose: StringName, at: float, speed: float) -> void:
	var clip := _posed(&"Walk", pose, at, true)
	var was_walking := String(_clip).begins_with("Walk+")
	var phase := anim.current_animation_position if was_walking and anim.is_playing() else 0.0
	var fresh := clip != _clip
	play(clip, speed, AIM_BLEND)
	if fresh and was_walking:
		anim.seek(phase)


## Клип base с верхом тела из кадра at клипа pose: ноги и таз идут по base, остальное застыло.
## steady — таз качается, а корпус смотрит туда же, куда в pose: поворот таза вычтен из поясницы.
func _posed(base: StringName, pose: StringName, at: float, steady := false) -> StringName:
	var mixed := StringName("%s+%s" % [base, pose])
	var lib := anim.get_animation_library(&"")
	if lib.has_animation(mixed):
		return mixed
	var copy := anim.get_animation(base).duplicate(true) as Animation
	for track in range(copy.get_track_count() - 1, -1, -1):
		if String(copy.track_get_path(track).get_concatenated_subnames()) not in LOWER_BODY:
			copy.remove_track(track)
	var from := anim.get_animation(pose)
	for track in from.get_track_count():
		if String(from.track_get_path(track).get_concatenated_subnames()) in LOWER_BODY:
			continue
		if from.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var to := copy.add_track(Animation.TYPE_ROTATION_3D)
		copy.track_set_path(to, from.track_get_path(track))
		copy.rotation_track_insert_key(to, 0.0, from.rotation_track_interpolate(track, at))
	if steady:
		_steady_waist(copy, from, at)
	lib.add_animation(mixed, copy)
	return mixed


func _steady_waist(clip: Animation, pose: Animation, at: float) -> void:
	var hips := _bone_track(clip, "Hips")
	var spine := _bone_track(clip, "Spine")
	var pose_hips := _bone_track(pose, "Hips")
	if hips < 0 or spine < 0 or pose_hips < 0:
		return
	var body := pose.rotation_track_interpolate(pose_hips, at) * clip.rotation_track_interpolate(spine, 0.0)
	var steps := ceili(clip.length * 30.0)
	for i in steps + 1:
		var time := clip.length * i / steps
		clip.rotation_track_insert_key(spine, time, clip.rotation_track_interpolate(hips, time).inverse() * body)


func _bone_track(clip: Animation, bone: String) -> int:
	for track in clip.get_track_count():
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and String(clip.track_get_path(track).get_concatenated_subnames()) == bone:
			return track
	return -1
