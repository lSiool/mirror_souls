class_name WeaponData
extends Resource
## Оружие и его набор атак (§6.2). У каждого оружия свой набор стадий комбо.
## Базовое комбо, заряженный удар и блок есть сразу; мастерство типа оружия (ступени 1–5)
## открывает остальное, закалённое стекло качает урон (GameState).

## Ступени мастерства (§8.6). Парирование на первой ступени — у любого оружия.
const STEP_PARRY := 1
const STEP_EXTRA_HIT := 2
const STEP_AIR := 3
const STEP_COUNTER := 4
## Последняя ступень — спецэффект вида оружия: у меча и копья кровотечение, у топора раскол брони,
## у молота оглушение.
const STEP_SPECIAL := 5
## Скалирование (§8.6): оценка → доля прибавки характеристики, которая идёт в урон.
const GRADES := {"S": 1.0, "A": 0.85, "B": 0.7, "C": 0.55, "D": 0.4, "E": 0.25}

@export var display_name := "Меч"
## Этот предмет: закалённое стекло вложено в него.
@export var id: StringName = &"sword"
## Тип оружия: мастерство общее на все мечи.
@export var type: StringName = &"sword"
## Что открывают ступени 1–5: для меню и сообщений.
@export var step_names: Array[String] = []
## Множитель урона предмета: палка слабее меча при том же наборе ударов.
@export var damage_mult := 1.0
## Скалирование: id характеристики (PlayerStats.PARAM_IDS) → оценка S…E.
@export var scaling := {}
## Вес для веса снаряжения (крепость, §8.6).
@export var weight := 2.0
## Набор ударов взять у другого оружия: палка бьёт как меч.
@export var moves_from: WeaponData
## Вид заглушки: цвет (прозрачный — как у меша) и масштаб клинка.
@export var look_color := Color(0.0, 0.0, 0.0, 0.0)
@export var look_scale := Vector3.ONE
## Навершие на конце древка (головка молота); нулевой размер — нет.
@export var head_size := Vector3.ZERO
## Модель оружия (.glb из конвейера ComfyUI → TRELLIS.2, docs/ART_PIPELINE.md). Есть — в руке модель вместо
## коробки-клинка; сама коробка остаётся для поз и тестов, но невидима.
@export var model: PackedScene
## Как модель лежит в руке: начало координат — хват, остриё вдоль +Y.
@export var model_transform := Transform3D.IDENTITY
## Двуручное: щит висит за спиной (§6.2).
@export var two_handed := false
## Ломает щит врага (§6.1, 2026-11-12): топор, двуручный топор, двуручный тяжёлый меч, двуручный
## молот. Одноручный меч и кинжал щит только пробивают, не ломают.
@export var breaks_shields := false
## Катализатор стеклянной магии (посох, §6.2): удар колдует заклинание из активной ячейки.
## Нет заклинания или маны — бьёт своими ударами (combo), как палка.
@export var catalyst := false

@export_group("Позы")
## Стойка, блок и заряд: угол и сдвиг рукояти, как в AttackStep. Молот лежит на плече.
@export var rest_blade := 0.5
@export var rest_grip := Vector2.ZERO
@export var guard_blade := -0.75
@export var guard_grip := Vector2(0.2, 0.05)
@export var charge_blade := 1.9
@export var charge_grip := Vector2(-0.35, 0.05)
@export_group("Клипы модели")
## Свои стойка, блок и поза заряда модели героя (клипы WeaponClips.CLIPS или UAL); пусто — общие
## (Sword_Idle, Sword_Block@0.35, Sword_Dash@0.25). Блок и заряд — кадр клипа на времени *_at (с).
@export var idle_anim: StringName = &""
@export var block_anim: StringName = &""
@export var block_at := 0.35
@export var charge_anim: StringName = &""
@export var charge_at := 0.25
@export_group("Огонь")
## Горит (факел, 2026-11-29): пламя и свет на конце (WeaponFlame), открытый огонь для рудничного газа.
@export var flame := false
@export var flame_energy := 2.2
@export var flame_range := 7.0
## Эффект на враге от каждого попадания (Statuses: &"burning" и т. п.) и его время, с.
@export var hit_status: StringName = &""
@export var hit_status_time := 0.0
@export_group("")
@export var combo: Array[AttackStep] = []
## Удар во время скольжения или сразу на выходе из него.
@export var slide_attack: AttackStep
## Удар сразу после кувырка.
@export var roll_attack: AttackStep
## Добивание после парирования.
@export var riposte: AttackStep
## Удар в спину.
@export var backstab: AttackStep
## Смертельные варианты (§6.1): если добивание или удар в спину убьёт — играют они, длиннее
## и жёстче. Пусто — обычный удар со смертельной подачей (камера, кровь, волна).
@export var lethal_riposte: AttackStep
@export var lethal_backstab: AttackStep
## Добить лежачего: враг сбит с ног тяжёлым ударом по сломанной стойкости (Dummy.KNOCKDOWN).
@export var ground_finisher: AttackStep
## Заряженный удар: есть сразу, держать удар после взмаха и отпустить.
@export var charged: AttackStep
## Продолжение серии: ступень 2.
@export var extra_hit: AttackStep
## Удар в прыжке: ступень 3. Контрудар сразу после принятого на блок удара: ступень 4.
@export var air_attack: AttackStep
@export var counter: AttackStep
## Спецэффект последней ступени: сколько кровотечения копит обычный удар; сильнее удар — больше.
@export var bleed_buildup := 0.0


static func grade_mult(grade: String) -> float:
	return GRADES.get(grade, 0.0)


## Оружие по id: файл data/weapons/<id>.tres, с ударами родителя, если свои не заданы.
static func by_id(wanted: StringName) -> WeaponData:
	var weapon := load("res://data/weapons/%s.tres" % wanted) as WeaponData
	if weapon and weapon.moves_from and weapon.combo.is_empty():
		var base := weapon.moves_from
		weapon.combo = base.combo
		weapon.slide_attack = base.slide_attack
		weapon.roll_attack = base.roll_attack
		weapon.riposte = base.riposte
		weapon.backstab = base.backstab
		weapon.lethal_riposte = base.lethal_riposte
		weapon.lethal_backstab = base.lethal_backstab
		weapon.ground_finisher = base.ground_finisher
		weapon.charged = base.charged
		weapon.extra_hit = base.extra_hit
		weapon.air_attack = base.air_attack
		weapon.counter = base.counter
		weapon.bleed_buildup = base.bleed_buildup
		if weapon.step_names.is_empty():
			weapon.step_names = base.step_names
	return weapon


## Серия на этой ступени мастерства.
func combo_at(step: int) -> Array[AttackStep]:
	var list: Array[AttackStep] = combo.duplicate()
	if extra_hit and step >= STEP_EXTRA_HIT:
		list.append(extra_hit)
	return list
