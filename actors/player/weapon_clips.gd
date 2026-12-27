class_name WeaponClips
extends RefCounted
## Клипы оружия героя (§6.2, 2026-11-29): удары и стойки из Mixamo, орка-берсерка и «Free Animation Pack» —
## по таблице CLIPS кладутся в библиотеку модели героя, когда оружие берут в руку (PlayerArms.set_weapon).
## Исходники клипов не в git (лицензии: Mixamo — Adobe, орк и стойки — CGTrader Royalty Free no AI), поэтому
## файла нет (чистая копия репозитория, облако) — под тем же именем запасной клип UAL, растянутый на длину
## клипа-оригинала: отрезки AttackStep.anim_from/anim_to (секунды) остаются осмысленными, тайминги боя — те же.
## Клипы имеют дорожки по костям гуманоидного профиля (%GeneralSkeleton:<кость>) — ложатся на любую модель
## героя с этим профилем.
##
## Замер ударов (длина, момент удара, замах) — tools/characters/clip_hits.gd; как перевести в тайминги шага —
## docs/ANIMATION_PIPELINE.md.

const FOLDERS := {
	"mx": "res://assets/characters/anims/mixamo/%s.fbx",
	"ork": "res://assets/characters/anims/ork/%s.fbx",
	"idl": "res://assets/characters/anims/idle_pack/%s.fbx",
	# Нарезка своего мокапа с видео (tools/characters/mocap_split.gd): «mc:библиотека#клип».
	"mc": "res://assets/characters/anims/mocap/%s.res",
}
## Имя в библиотеке → [источник «папка:файл», обработка, запасной клип UAL, длина оригинала (с)].
## Обработка: "loop" — по кругу; "ground" — таз не выше начала (высоту прыжка даёт физика); "mirror" — клип
## левой руки на правую (у Mixamo факел и удар «lead hand» — левой, оружие героя — в правой); через «+».
const CLIPS := {
	# Двуручный меч — Mixamo Great Sword Pack.
	&"GS_Idle": ["mx:gs great sword idle", "loop", &"Sword_Idle", 2.0],
	&"GS_Block": ["mx:gs great sword blocking", "", &"Sword_Block", 0.5],
	&"GS_Slash": ["mx:gs great sword slash", "", &"Sword_Regular_B", 1.27],
	&"GS_Slash2": ["mx:gs great sword slash (2)", "", &"Sword_Regular_A", 3.53],
	&"GS_Slash3": ["mx:gs great sword slash (3)", "", &"Sword_Regular_C", 1.83],
	&"GS_Slash5": ["mx:gs great sword slash (5)", "", &"Sword_Regular_C", 1.43],
	&"GS_Attack": ["mx:gs great sword attack", "", &"Sword_Attack", 1.2],
	&"GS_Spin": ["mx:gs great sword high spin attack", "", &"Sword_Attack", 1.87],
	&"GS_Jump": ["mx:gs great sword jump attack", "ground", &"Sword_Regular_A", 2.17],
	&"GS_Slide": ["mx:gs great sword slide attack", "", &"Sword_Attack", 2.13],
	&"GS_Kick": ["mx:gs great sword kick", "", &"Melee_Hook", 1.5],
	&"GS_PowerUp": ["mx:gs great sword power up", "", &"Sword_Dash", 3.5],
	# Топор — Mixamo Pro Melee Axe Pack + удар орка (atack3, выбор автора 2026-11-29).
	&"Axe_Idle": ["mx:ax standing idle", "loop", &"Sword_Idle", 0.0],
	&"Axe_Block": ["mx:ax standing block idle", "loop", &"Sword_Block", 0.0],
	&"Axe_Combo1": ["mx:ax standing melee combo attack ver. 1", "", &"Sword_Regular_Combo", 4.67],
	&"Axe_Combo2": ["mx:ax standing melee combo attack ver. 2", "", &"Sword_Regular_Combo", 4.2],
	&"Axe_Horizontal": ["mx:ax standing melee attack horizontal", "", &"Sword_Attack", 2.4],
	&"Axe_Down": ["mx:ax standing melee attack downward", "", &"Sword_Regular_C", 2.27],
	&"Axe_Backhand": ["mx:ax standing melee attack backhand", "", &"Sword_Regular_A", 3.17],
	&"Axe_Spin": ["mx:ax standing melee attack 360 high", "", &"Sword_Attack", 3.17],
	&"Axe_Spin_Low": ["mx:ax standing melee attack 360 low", "", &"Sword_Attack", 2.5],
	&"Axe_Jump": ["mx:ax standing melee run jump attack", "ground", &"Sword_Regular_A", 3.67],
	&"Axe_Ork": ["ork:ork@atack3", "", &"Sword_Heavy_Combo", 4.96],
	# Кинжал — удары ножом Mixamo, стойка из «Free Animation Pack».
	&"Dagger_Idle": ["idl:A_Dagger_holding_idle", "loop", &"Sword_Idle", 0.0],
	&"Dagger_Stab": ["mx:Stabbing rear hand fore grip", "", &"Punch_Cross", 2.13],
	&"Dagger_Jab": ["mx:Stabbing lead hand (with skin)", "mirror", &"Punch_Jab", 2.37],
	&"Dagger_Lunge": ["mx:Bayonet Stab", "", &"Sword_Dash", 3.27],
	&"Dagger_Double": ["mx:Double Dagger Stab", "", &"Punch_Cross", 3.07],
	# Мокап кинжалов (GEM-X по видео, нарезка и выбор автора 2026-11-30; лицензия видео-источника не проверена).
	&"Dagger_M02_01": ["mc:dagger_picked#Character_02_01", "", &"Punch_Jab", 1.47],
	&"Dagger_M03_03": ["mc:dagger_picked#Character_03_03", "", &"Punch_Cross", 1.47],
	&"Dagger_M05_04": ["mc:dagger_picked#Character_05_04", "", &"Melee_Hook", 2.43],
	&"Dagger_M05_02": ["mc:dagger_picked#Character_05_02", "", &"Sword_Dash", 2.43],
	&"Dagger_M02_10": ["mc:dagger_picked#Character_02_10", "", &"Punch_Cross", 1.47],
	&"Dagger_M03_09": ["mc:dagger_picked#Character_03_09", "", &"Sword_Regular_A", 1.47],
	# Факел-дубина — Mixamo Torch Melee (бьёт левой → зеркало).
	&"Torch_Attack1": ["mx:Standing Torch Melee Attack 01", "mirror", &"Sword_Regular_B", 2.0],
	&"Torch_Attack2": ["mx:Standing Torch Melee Attack 02", "mirror", &"Sword_Regular_A", 2.33],
	&"Torch_Attack3": ["mx:Standing Torch Melee Attack 03", "mirror", &"Sword_Regular_C", 3.5],
	&"Torch_Attack4": ["mx:Standing Torch Melee Attack 04", "mirror", &"Sword_Attack", 3.83],
	&"Torch_Attack5": ["mx:Standing Torch Melee Attack 05", "mirror", &"Sword_Attack", 3.2],
	&"Torch_Stab": ["mx:Standing Torch Melee Attack Stab", "mirror", &"Sword_Dash", 2.43],
}
## Кости, которые в зеркале меняются местами: Left* ↔ Right*.
const SIDES := ["Left", "Right"]


## Клипы оружия — в библиотеку плеера модели (все удары, их продолжения и стойки). Возвращает имена, которых нет
## ни в библиотеке, ни в таблице (опечатка в .tres — для теста).
static func prepare(anim: AnimationPlayer, weapon: WeaponData) -> Array[StringName]:
	var unknown: Array[StringName] = []
	if anim == null or weapon == null:
		return unknown
	var lib := anim.get_animation_library(&"")
	for name in names_of(weapon):
		if lib.has_animation(name):
			continue
		if not CLIPS.has(name):
			unknown.append(name)
			continue
		var clip := build(name, lib)
		if clip:
			lib.add_animation(name, clip)
		else:
			unknown.append(name)
	return unknown


## Блок, общий на тип оружия: одна поза на все одноручные мечи и брусок (автор, 2026-12-27) — клинок вверх, наискосок к телу.
## Собрана tools/characters/video2rig/hero_block/build_start.py под крепление HeroModel.GRIP_*. Файл — HeroModel.GUARD_CLIPS.
const TYPE_BLOCKS := {&"sword": [&"Sword_Guard", 0.0]}


## Все клипы оружия: удары всех слотов (с follow_up) и стойки.
static func names_of(weapon: WeaponData) -> Array[StringName]:
	var out: Array[StringName] = []
	var steps: Array = weapon.combo.duplicate()
	steps.append_array([weapon.extra_hit, weapon.charged, weapon.slide_attack, weapon.roll_attack, weapon.riposte,
		weapon.backstab, weapon.lethal_riposte, weapon.lethal_backstab, weapon.ground_finisher, weapon.air_attack,
		weapon.counter])
	for step: AttackStep in steps:
		var s := step
		var guard := 0
		while s and guard < 8:
			if s.anim != &"" and not s.anim in out:
				out.append(s.anim)
			s = s.follow_up
			guard += 1
	for stance in [weapon.idle_anim, weapon.block_anim, weapon.charge_anim]:
		if stance != &"" and not stance in out:
			out.append(stance)
	return out


## Клип по таблице: файл (с обработкой) или запасной клип UAL из библиотеки.
static func build(name: StringName, lib: AnimationLibrary) -> Animation:
	var entry: Array = CLIPS[name]
	var source: String = entry[0]
	var modes: PackedStringArray = (entry[1] as String).split("+", false)
	var folder := source.get_slice(":", 0)
	var file := source.substr(folder.length() + 1)
	var path: String = FOLDERS.get(folder, "%s") % file.get_slice("#", 0)
	var clip: Animation = null
	if "#" in file:
		# Клип из библиотеки (.res): как есть, без снятия шага корня.
		var clips := load(path) as AnimationLibrary if ResourceLoader.exists(path) else null
		var name_in := file.get_slice("#", 1)
		if clips and clips.has_animation(name_in):
			clip = clips.get_animation(name_in).duplicate(true) as Animation
			clip.loop_mode = Animation.LOOP_LINEAR if "loop" in modes else Animation.LOOP_NONE
			return clip
	elif ResourceLoader.exists(path):
		clip = EnemyModel._own_clip(path, "ground" if "ground" in modes else ("loop" if "loop" in modes else ""))
	if clip:
		_skeleton_only(clip)
		if "mirror" in modes:
			mirror(clip)
		return clip
	var fallback: StringName = entry[2]
	if not lib.has_animation(fallback):
		return null
	clip = lib.get_animation(fallback).duplicate(true) as Animation
	var length: float = entry[3]
	if length > 0.0 and clip.length > 0.0:
		var k := length / clip.length
		for track in clip.get_track_count():
			for key in range(clip.track_get_key_count(track) - 1, -1, -1):
				clip.track_set_key_time(track, key, clip.track_get_key_time(track, key) * k)
		clip.length = length
	clip.loop_mode = Animation.LOOP_LINEAR if "loop" in modes else Animation.LOOP_NONE
	return clip


## Только дорожки костей скелета: у клипов орка есть ещё контроллеры HumanIK из Maya.
static func _skeleton_only(clip: Animation) -> void:
	for track in range(clip.get_track_count() - 1, -1, -1):
		if not String(clip.track_get_path(track)).begins_with("%GeneralSkeleton:"):
			clip.remove_track(track)


## Зеркало слева направо: кости Left* и Right* меняются дорожками, поворот отражается (x, −y, −z, w),
## сдвиг — по X. Оси костей профиля нормализованы при импорте, так что левая и правая — отражения друг друга.
static func mirror(clip: Animation) -> void:
	for track in clip.get_track_count():
		var path := String(clip.track_get_path(track))
		var bone := path.get_slice(":", 1)
		for i in 2:
			if bone.begins_with(SIDES[i]):
				clip.track_set_path(track, NodePath("%GeneralSkeleton:" + SIDES[1 - i] + bone.substr(SIDES[i].length())))
				break
		var kind := clip.track_get_type(track)
		for key in clip.track_get_key_count(track):
			var v: Variant = clip.track_get_key_value(track, key)
			if kind == Animation.TYPE_ROTATION_3D:
				var q := v as Quaternion
				clip.track_set_key_value(track, key, Quaternion(q.x, -q.y, -q.z, q.w))
			elif kind == Animation.TYPE_POSITION_3D:
				var p := v as Vector3
				clip.track_set_key_value(track, key, Vector3(-p.x, p.y, p.z))


## Стойка оружия (свой клип или как было).
static func idle(weapon: WeaponData, fallback: StringName) -> StringName:
	return weapon.idle_anim if weapon and weapon.idle_anim != &"" else fallback


## Блок: [клип, кадр]. Свой у оружия, потом общий на тип, иначе как было.
static func block(weapon: WeaponData, fallback: Array) -> Array:
	if weapon and weapon.block_anim != &"":
		return [weapon.block_anim, weapon.block_at]
	return TYPE_BLOCKS.get(weapon.type, fallback) if weapon else fallback


## Поза заряда: [клип, кадр].
static func charge(weapon: WeaponData, fallback: Array) -> Array:
	return [weapon.charge_anim, weapon.charge_at] if weapon and weapon.charge_anim != &"" else fallback
