class_name Player
extends CharacterBody3D
## Герой: движение в плоскости XY, перекат, меч, удар вниз, скольжение и лазание по стеклу,
## блок и парирование, добивание и удар в спину, лук, броски расходников из крестовины (§8.12).
## Все числа скорости и урона берутся из PlayerStats, который зависит от возраста (§1.3).

signal died
signal health_changed(current: float, maximum: float)
signal stamina_changed(current: float, maximum: float)
signal attack_step_started(step: AttackStep, index: int, total: int)
signal arrow_fired(arrow: Arrow)
signal item_thrown(thrown: Thrown)
signal flasks_changed(current: int, maximum: int)
## Мана стеклянной магии (§6.2): сколько есть и сколько всего; не хватило на заклинание.
signal mana_changed(current: float, maximum: float)
signal mana_short
## Заклинание сработало: само заклинание и его след в мире (вспышка Блика).
signal spell_cast(spell: SpellData, effect: Node3D)
## Кувырку не хватило выносливости.
signal stamina_short
## Баффы и дебаффы изменились (§8.12): HUD перерисовывает значки.
signal effects_changed

enum State {
	MOVE, ROLL, ATTACK, PLUNGE, SLIDE, CLIMB, HURT, DEAD, BLOCK, GUARD_BROKEN, CRITICAL, BOW,
	LEDGE_HANG, LEDGE_CLIMB, DRINK, CHARGE, LADDER, THROW, CAST, HOOK,
}

## Здесь тело держится за опору или за жертву — вид поворачивается сразу.
const SNAP_STATES := [State.LADDER, State.LEDGE_HANG, State.LEDGE_CLIMB, State.CRITICAL]
## С какой скоростью выдавливает из босса, если перекат сорвали внутри него.
const THROUGH_PUSH := 4.0
const KILL_Y := -15.0
## Бой: враг ближе этого (по X) в боевом состоянии, или героя били / он бил недавно.
const COMBAT_RANGE := 16.0
const COMBAT_LINGER := 3.0
const COMBAT_STATES: Array[Dummy.State] = [Dummy.State.CHASE, Dummy.State.WINDUP, Dummy.State.ATTACK,
	Dummy.State.RECOVER, Dummy.State.STAGGER, Dummy.State.OFF_BALANCE, Dummy.State.KNOCKDOWN]
## Грязь (MudZone): медленнее ходит, ниже прыгает, кувырок короче и в бою дороже.
const MUD_SPEED := 0.55
const MUD_JUMP := 0.68
const MUD_ROLL_SPEED := 0.6
const MUD_ROLL_COST := 1.8
## Вышел из грязи — она ещё столько секунд держит: налипла на ноги.
const MUD_STICKS := 1.2
## Скат: держать назад — только придержать, не остановиться. Быстрее этой доли предельной скорости тормозит до неё,
## медленнее — стекло всё равно разгоняет, но слабее (доля тяги, которую съедает торможение).
const SLIDE_BRAKE_TO := 0.5
const SLIDE_BRAKE_PULL := 0.6
## Климат комнаты (§8.2, числа — черновик): в холоде выносливость восстанавливается медленнее,
## в жару глоток зелья лечит слабее. Броня с сопротивлением cold / heat возвращает часть.
const CLIMATE_COLD: StringName = &"cold"
const CLIMATE_HEAT: StringName = &"heat"
const COLD_STAMINA_REGEN := 0.6
const HEAT_FLASK_HEAL := 0.75
## Отошёл от огня — тепло держится столько секунд.
const WARM_TIME := 30.0
## Смола (§6.2) держит сильнее грязи; у врагов — ещё сильнее (Statuses.TAR_SPEED).
const TAR_SPEED := 0.35
const TAR_JUMP := 0.6
const TAR_ROLL_SPEED := 0.45
const TAR_ROLL_COST := 2.2
## Бросок с задержкой (§6.2): держишь ячейку — рука отводится дальше, заряд копится столько секунд.
const THROW_CHARGE_TIME := 0.3
## Смена набора оружия I/II (§8.12): сколько секунд после неё нельзя ударить — оружие ещё в пути.
const SWAP_TIME := 0.35
## Сколько добавляет к лечению одно улучшение зелья (Травница).
const FLASK_POTENCY_STEP := 0.15
const PLUNGE_LAND_TIME := 0.15
## Бег (§3, 2026-11-11): перекат зажат дольше SPRINT_AFTER и герой идёт — бежит быстрее в
## SPRINT_SPEED раз. В бою стоит выносливости в секунду (вне боя, как и кувырок, — бесплатно);
## выдохся — бежать снова можно, отпустив и зажав кнопку.
const SPRINT_AFTER := 0.25
const SPRINT_SPEED := 1.35
const SPRINT_COST := 14.0
## Таран плечом: блок на бегу или в прыжке на скорости. Тонкое стекло впереди разбивается само,
## скорость не теряется. Дотягивается на столько от тела; в бою стоит выносливости за стекло.
const RAM_REACH := 0.55
const RAM_COST := 8.0
## В прыжке таран держится, пока скорость не ниже этой доли обычного бега.
const RAM_AIR_SPEED := 0.6
## Стоя наверху, лестницу внизу находит в пределах стольких метров по горизонтали.
const LADDER_TOP_REACH := 1.1
## На столько ниже верха лестницы должны быть ноги, чтобы за неё схватиться.
const LADDER_TOP_FREE := 0.3
## Съезд по стойкам («вниз» и зажатый перекат): разгон и торможение, м/с².
const LADDER_SLIDE_ACCEL := 16.0
const LADDER_SLIDE_BRAKE := 26.0
## Ниже этого над полом съезжать уже не начинает: ехать некуда, проще ступить.
const LADDER_SLIDE_FROM := 1.7
## На этой высоте отпускает лестницу и спрыгивает; падает не быстрее LADDER_DROP_SPEED.
const LADDER_LET_GO := 0.8
const LADDER_DROP_SPEED := 3.0
## Прыжок ниже этой высоты без стороны — спрыгнуть на месте: отлетает от лестницы (LADDER_HOP, м/с), приседает, встаёт.
const LADDER_DROP_FROM := 1.7
## Через край наверху: время клипа Ladder_Over и сколько герой проходит вперёд; с LADDER_OVER_FREE доли можно уже бежать.
const LADDER_OVER_TIME := 1.2
const LADDER_OVER_AHEAD := 1.28
const LADDER_OVER_FREE := 0.8
const LADDER_OVER_GRIP := 0.38
## Берётся за лестницу: клип Ladder_Mount с ходу, Ladder_Mount_Calm — если стоял у неё вплотную не меньше LADDER_CALM_AFTER.
## Пойманная в прыжке — конец клипа с ходу: с доли LADDER_CATCH_AT, руки уже держат, тело подтягивается.
const LADDER_MOUNT_TIME := 0.5
const LADDER_CALM_TIME := 0.95
const LADDER_CALM_AFTER := 0.4
const LADDER_CALM_NEAR := 0.45
const LADDER_CATCH_AT := 0.55
const LADDER_HOP := 1.7
const LADDER_LAND_TIME := 1.05
## Блок щитом дешевле блока оружием (§6.2).
const SHIELD_BLOCK_MULT := 0.6
## Вес щита и лука для веса снаряжения (§8.6).
const SHIELD_WEIGHT := 3.0
const BOW_WEIGHT := 1.5
## Удар выдержан стойкостью: короткая неуязвимость, чтобы тот же замах не бил дважды.
const POISE_IFRAMES := 0.2
const HURT_TIME := 0.3
const SLIDE_LEAN := 0.35
## С какой скоростью герой соскальзывает с головы врага: на врагах не стоят.
const HEAD_SLIDE_SPEED := 5.0
## На каком расстоянии герой встаёт к врагу для добивания и удара в спину.
const CRITICAL_DISTANCE := 1.0
## Лежачего добивают с такого расстояния (дальше обычного добивания на столько).
const GROUND_REACH := 0.4
## Смертельное добивание (§6.1): камера ближе (доля расстояния) за столько секунд; неуязвим всю
## анимацию и ещё столько; волна в миг рывка — радиус, на сколько отбросить, сколько вздрагивают;
## кровь — вслед выдернутому клинку (X — вперёд, Y — вверх, герой смотрит вправо).
const LETHAL_ZOOM := 0.75
const LETHAL_ZOOM_TIME := 0.3
const LETHAL_AFTER := 0.4
const LETHAL_WAVE_RADIUS := 3.0
const LETHAL_WAVE_PUSH := 1.5
const LETHAL_WAVE_STUN := 0.5
const LETHAL_BLOOD := Vector2(-0.6, 0.8)
## Серебряный кол (§6.1, §6.3): добивание вампира — свой удар, кол тратится.
const STAKE_ITEM := &"silver_stake"
const STAKE_STEP := preload("res://data/finishers/silver_stake.tres")
## Кнопка добивания (§6.1, 2026-11-15): над врагом, которого убьёт следующий удар, и над сбитым
## с ног горит знак; можно добить обычным ударом или кнопкой — смертельным добиванием.
const FINISHER_MARK := preload("res://assets/ui/hud/finisher_mark.svg")
## Знак над головой врага, метров; над лежачим — на этой высоте от земли.
const FINISHER_MARK_UP := 0.35
const FINISHER_MARK_LYING := 0.9
## На какое натяжение подогнан банк bow_draw (tools/sound/make_candidates.py, BOW_DRAW_TIME).
## Лук натягивается быстрее или медленнее — звук ускоряется или замедляется (в пределах ±25 %).
const BOW_DRAW_SOUND_TIME := 0.6
## Прыжок с усилием — с голосом: с разгона быстрее бега (доля move_speed) или когда выносливости
## меньше этой доли. Ещё — сразу после кувырка и от стрелы-колышка. Обычный прыжок — только толчок.
const EFFORT_SPEED := 1.15
const EFFORT_STAMINA := 0.3
## Лук — на высоте плеча; стрела появляется на этом расстоянии от плеча по линии прицела.
const BOW_HEIGHT := 1.3
const BOW_REACH := 0.55
## Бросок (§6.2): с плеча, на ходу медленнее; с «вверх» — круче на столько градусов.
const THROW_HEIGHT := 1.35
const THROW_REACH := 0.45
const THROW_MOVE_MULT := 0.5
const THROW_UP_ANGLE := 20.0
## Геймпад: держать кнопку расходников и нажать крестовину — кнопка крестовины → ячейка
## (верх, лево, право, низ — как клавиши 1–4).
## Короче — тап правого курка: бросок без заряда.
const PAD_TAP := 0.2
## Крюк на цепи (§5, §8.13): предмет, кольца — HookPoint. Пока идёт разработка, крюк выдаёт F5.
const HOOK_ITEM := &"chain_hook"
## Фонарь фонарщика (§8.13, катакомбы): предмет; флаг — фонарь достан (в левой руке вместо щита).
const LANTERN_ITEM := &"lantern"
const LANTERN_OUT := &"lantern_out"
## Здесь герой сам поднимается на низкий выступ (StepUp).
const STEP_STATES: Array[State] = [State.MOVE, State.ROLL, State.BLOCK, State.BOW, State.DRINK]
## Ниже за один кадр — уже ступень, а не скат, м.
const STEP_DROP := 0.1
## Где руке не до фонаря — он висит на поясе.
const LANTERN_BELT_STATES: Array[State] = [State.BOW, State.LADDER, State.LEDGE_HANG, State.LEDGE_CLIMB, State.CLIMB, State.HOOK]
## Докуда достаёт цепь, м (от груди до кольца).
const HOOK_RANGE := 9.0
## Цепь летит к кольцу, с.
const HOOK_THROW_TIME := 0.14
## Скорость, с которой цепь тянет героя к кольцу, м/с.
const HOOK_PULL_SPEED := 17.0
## Где ноги героя, когда он висит на кольце.
const HOOK_HANG := Vector3(0.0, -1.7, 0.0)
## Притянуло к кольцу «через пропасть»: бросок дальше по ходу и вверх.
const HOOK_FLING := 7.5
const HOOK_FLING_UP := 7.0
## Кольцо на кромке стены: подбрасывает наверх и чуть вперёд.
const HOOK_VAULT_UP := 11.5
const HOOK_VAULT_FORWARD := 3.0
## Раскачивание: ускорение от ввода вдоль дуги, м/с²; отпустил — вверх добавляется толчок.
const HOOK_SWING_DRIVE := 10.0
const HOOK_SWING_KICK := 3.0
const HOOK_COST := 6.0
const HOOK_COOLDOWN := 0.3
## Где кисть, держащая цепь, — от ног героя, смотрящего вправо.
const HOOK_HAND := Vector3(0.2, 1.5, 0.15)
const QUICK_PAD := {JOY_BUTTON_DPAD_UP: 0, JOY_BUTTON_DPAD_LEFT: 1, JOY_BUTTON_DPAD_RIGHT: 2, JOY_BUTTON_DPAD_DOWN: 3}

@export var stats: PlayerStats
## Оружие и его набор атак (§6.2).
@export var weapon: WeaponData

var state := State.MOVE
var facing := 1.0
var stamina := 0.0
## Мана (§6.2): от Памяти и Интеллекта; восстанавливается медленно, только от Памяти, и у осколка.
var mana := 0.0
var _mana_delay := 0.0
var _cast_spell: SpellData
var _cast_done := false
## Пока true — игрок не управляется (переход через зеркало, затемнение).
var frozen := false
## Позы меча и лук.
var arms: PlayerArms
## Капсула: вспышки и поза смерти. С моделью невидима камере, но считает позы для логики.
var body: PlayerBody
## Манекен-гуманоид с анимациями (§3.3): только показывает.
var model: HeroModel
## Фонарь фонарщика (§8.13): висит на костях модели — в левой руке или на поясе.
var lantern: HandLantern

var _state_time := 0.0
var _coyote := 0.0
var _jump_buffer := 0.0
var _attack_buffer := 0.0
var _roll_buffer := 0.0
var _iframes := 0.0
var _stamina_delay := 0.0
var _input_lock := 0.0
var _combo := 0
var _step: AttackStep
var _fast_attack := false
## Удар о пол этой стадии уже прозвучал.
var _impact_done := false
var _roll_dir := 1.0
var _roll_speed := 0.0
var _plunge_landed_at := -1.0
## Окно парирования: сколько ещё секунд после нажатия блока удар будет парирован.
var _parry_t := 0.0
## Сколько секунд прошло после выхода из скольжения и после кувырка (для особых ударов).
var _since_slide := 99.0
var _since_roll := 99.0
var _roll_attack_queued := false
## Враги, сквозь которых сейчас катимся (Dummy.roll_through). Твёрдыми становятся, когда вышли из них.
var _rolled_through := []
var _critical_target: Dummy
var _critical_done := false
var _critical_pierced := false
var _critical_holding := false
## Это добивание убивает — смертельная подача (§6.1); камера сейчас приближена ради него.
var _critical_lethal := false
var _lethal_zoomed := false
## Кол в руке на время добивания вампира (вместо оружия).
var _stake_prop: Node3D
var _finisher_buffer := 0.0
## Знак добивания над врагом (Sprite3D вне иерархии героя: top_level).
var finisher_mark: Sprite3D
var _death_landed := false
var _death_dir := 1.0
var _shoot_buffer := 0.0
var _heal_buffer := 0.0
## Нажата ячейка крестовины: буфер и номер ячейки 0…3.
var _quick_buffer := 0.0
var _quick_slot := -1
## Что бросаем сейчас, вылетело ли уже и заглушка в руке.
var _throw_item: ConsumableData
var _thrown := false
var _throw_hand: MeshInstance3D
## Заряд броска 0…1 и закончен ли он (отпустили ячейку или заряд полный).
var throw_charge := 0.0
var _charge_done := false
## Яд, огонь, кислота, смола на герое (§6.2); значки — в ряду эффектов HUD.
var statuses: Statuses
## Открыто меню паузы (§8.12): мир идёт, как в Dark Souls, но ввод — меню; герой стоит и уязвим.
var in_menu := false
var _swap_buffer := 0.0
## Правый курок геймпада (§8.12): с крестовиной — выбор ячейки, без неё — бросок на отпускании;
## чем дольше держал, тем сильнее заряд.
var _pad_hold := 0.0
var _pad_picked := false
var _preset_charge := 0.0
var _swap_t := 0.0
## Сколько ещё можно ответить контрударом после блока.
var _counter_t := 0.0
var _charge_ready := false
## Лестница, у которой стоит герой (её выставляет сама Ladder).
var ladder: Ladder
## Съезжает по стойкам, а не переступает (и пока тормозит).
var ladder_sliding := false
## Лежит и спит: вступление в хижине.
var lying := false
## Сидит (сцена): очнулся у осколка после гибели на уровне-забеге (§8.11).
var sitting := false
## Бежит (зажат перекат) и идёт на таран плечом (блок на бегу или в прыжке) — ведёт _move_state.
var sprinting := false
var ramming := false
## В нестабильном отражении бег и таран не стоят выносливости (ставит RunLevel.free_run).
var free_run := false
var _roll_held := 0.0
var _sprint_spent := false
## Только что вылез наверх: «вверх» не хватает лестницу снова, пока его не отпустят (иначе
## зажатые «вверх» и «к лестнице» уносили обратно в проём — петля, 2026-11-12).
var _ladder_up_wait := false
## Спрыгнул с лестницы внизу: зажатое «вниз» не хватает её снова, пока он не на полу.
var _ladder_let_go := false
## Спрыгивает у пола лестницы: сколько ещё осталось до «встал» (отсчёт — с касания пола). Любое действие обрывает.
var ladder_drop := 0.0
var _drop_side := 0.0
## Хватается за лестницу в воздухе: летит до ближайшей снизу перекладины и повисает на ней.
var _catching := false
## Перелезает через край: доля пути 0…1 (−1 — нет), вверх или обратно, на лестницу.
var ladder_over := -1.0
var _over_up := true
## Берётся за лестницу: доля клипа 0…1 (−1 — нет); calm — спокойно.
var ladder_mount := -1.0
var ladder_mount_calm := false
## Ноги у чётной ступени: клип начинается с другой ноги.
var ladder_mount_other := false
var _mount_low := 0.0
var _stood := 0.0
var _over_ladder: Ladder
var _over_edge := 0.0
var _over_slip := 0.0
## Чего касается ладонь (кристалл осколка, пока открыто меню прокачки) — ведёт HeroModel.
var touching: Node3D
## Сколько зон грязи сейчас под героем.
var mud_zones := 0
## Сколько ещё липнет грязь после выхода.
var mud_left := 0.0
## Прыгнул со ската: по инерции летит туда же (±1), назад в воздухе не повернуть. 0 — обычный прыжок.
var _slide_jump := 0.0
## Климат комнаты (ставит RoomManager при загрузке): пусто, cold или heat.
var climate: StringName
## Сколько зон тепла (WarmZone) вокруг героя и сколько секунд он ещё согрет после них.
var warm_zones := 0
var warmth := 0.0
var _combat_t := 99.0
## Глотки лечебного зелья; пополняются при отдыхе у осколка.
var flasks := 0
var _sipped := false
## Натяжение лука 0…1.
var _draw_t := 0.0
var _draw_sound: AudioStreamPlayer3D
## Верхняя точка текущего полёта — от неё считается высота падения.
var _air_top := 0.0
## Кольцо, за которое крюк зацепится по кнопке (ближайшее в досягаемости, на виду).
var hook_target: HookPoint
var _hook: HookPoint
var _hook_len := 0.0
var _hook_caught := false
## Кольцо на кромке стены: подтянуло — герой перелезает через кромку.
var _hook_vault := false
var _hook_buffer := 0.0
var _hook_cool := 0.0
var _hook_from := Vector3.ZERO
var _chain: MeshInstance3D
## Брошен крюком: до верхней точки полёта отпущенный прыжок подъём не срезает.
var _hook_launch := false
var _airborne := false
## Где герой последний раз стоял на полу: там остаётся его отзвук, даже если он погиб в яме.
var last_ground := Vector3.ZERO
## Последнее место на земле вне ловушек: здесь остаётся отзвук героя и сюда пишет сохранение.
var safe_ground := Vector3.ZERO
## Кровотечение героя: сколько секунд ещё течёт, сколько в секунду, может ли убить.
var wound_t := 0.0
var _wound_rate := 0.0
var _wound_soft := false
var _wound_drip := 0.0
## С каким оружием погиб — оно угадывается в отзвуке героя.
var death_weapon: StringName = &"sword"
## Чем целится лук: кнопками (прямо / вверх / вниз), мышью — на курсор, правым стиком — куда
## он указывает. Источник меняется сам: двинул мышь, наклонил стик или нажал «вверх»/«вниз».
enum Aim { BUTTONS, MOUSE, STICK }
var aim_source := Aim.BUTTONS
var _aim_point := Vector3.ZERO
var _stick_dir := Vector2.RIGHT
## Колышек-стрела, которого сейчас касается герой.
var _peg: ArrowPeg
var _floor_glass_normal := Vector3.ZERO
var _floor_glass: GlassSurface
## Стоим на голове врага: направление, куда соскальзываем (0 — не стоим).
var _head_slide := 0.0
## Скорость вдоль ската. Храним сами: move_and_slide() на склоне срезает вертикаль у velocity.
var _slide_speed := 0.0
var _slide_dir := Vector3.RIGHT
var _reach := PlayerReach.new()
var _step_up := StepUp.new()
var _foley := PlayerFoley.new()
var _sword_shape: BoxShape3D
## Уступ: в какую сторону край, точка виса и точка, куда встаём.
var _ledge_dir := 1.0
var _ledge_hang := Vector3.ZERO
var _ledge_stand := Vector3.ZERO
var _ledge_cooldown := 0.0

@onready var health: Health = $Health
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var visual: Node3D = $Visual
@onready var body_mesh: MeshInstance3D = $Visual/Body
@onready var sword_pivot: Node3D = $Visual/SwordPivot
@onready var sword_hitbox: Hitbox = $Visual/SwordHitbox
## Плавный разворот вида: `facing` меняется сразу, тело доворачивается за `BodyTurn.hero_time`.
@onready var body_turn := BodyTurn.new(visual, sword_hitbox)
@onready var sword_hitbox_shape: CollisionShape3D = $Visual/SwordHitbox/Shape
@onready var plunge_hitbox: Hitbox = $PlungeHitbox
@onready var body_shape: CollisionShape3D = $Collision


func _ready() -> void:
	add_to_group("player")
	health.max_health = stats.max_health
	flasks = max_flasks()
	health.heal_full()
	stamina = stats.max_stamina
	mana = stats.max_mana
	health.changed.connect(health_changed.emit)
	health.died.connect(_on_died)
	hurtbox.hurt.connect(_on_hurt)
	statuses = Statuses.new(health, 1.7)
	# Слепота героя (ловушки, склянки врагов) решена на потом (§6.2): пока не слепнет.
	statuses.resist = func(id: StringName, time: float) -> float: return 0.0 if id == Statuses.BLIND else time
	# Доспех с сопротивлением огню снимает часть урона горения (ArmorData, §8.6).
	statuses.fire_guard = func() -> float: return GameState.armor_resist(&"fire")
	add_child(statuses)
	statuses.started.connect(add_effect)
	statuses.ended.connect(remove_effect)
	sword_hitbox.hit_landed.connect(_on_hit_landed)
	plunge_hitbox.hit_landed.connect(_on_hit_landed)
	# Хитбокс меча меняет форму от стадии к стадии — делаем свою копию формы.
	_sword_shape = sword_hitbox_shape.shape.duplicate()
	sword_hitbox_shape.shape = _sword_shape
	arms = PlayerArms.new(visual, sword_pivot)
	body = PlayerBody.new(body_mesh, body_shape.shape as CapsuleShape3D)
	model = HeroModel.new()
	model.hero_body = true
	visual.add_child(model)
	arms.attach_model(model)
	lantern = HandLantern.new()
	PlayerArms.ghost(body_mesh, true)
	attack_step_started.connect(func(step: AttackStep, index: int, _total: int) -> void: model.attack(step, index, not is_on_floor()))
	stats.changed.connect(_on_stats_changed)
	_on_stats_changed()
	# Купленный щит сразу в руке; найденный фонарь — тоже (§8.13).
	Events.item_found.connect(_on_item_found)
	finisher_mark = Sprite3D.new()
	finisher_mark.texture = FINISHER_MARK
	finisher_mark.pixel_size = 0.006
	finisher_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	finisher_mark.no_depth_test = true
	finisher_mark.shaded = false
	finisher_mark.top_level = true
	finisher_mark.visible = false
	add_child(finisher_mark)


func _physics_process(delta: float) -> void:
	if frozen:
		# Стоит у осколка или в переходе: ввода и физики нет, но вид меняется (взросление).
		finisher_mark.visible = false
		_update_visual(delta)
		return
	_state_time += delta
	_tick(delta)
	match state:
		State.MOVE: _move_state(delta)
		State.ROLL: _roll_state(delta)
		State.ATTACK: _attack_state(delta)
		State.PLUNGE: _plunge_state(delta)
		State.SLIDE: _slide_state(delta)
		State.CLIMB: _climb_state(delta)
		State.HURT: _hurt_state(delta)
		State.DEAD: _dead_state(delta)
		State.BLOCK: _block_state(delta)
		State.GUARD_BROKEN: _guard_broken_state(delta)
		State.CRITICAL: _critical_state(delta)
		State.BOW: _bow_state(delta)
		State.LEDGE_HANG: _ledge_hang_state(delta)
		State.LEDGE_CLIMB: _ledge_climb_state(delta)
		State.DRINK: _drink_state(delta)
		State.CHARGE: _charge_state(delta)
		State.LADDER: _ladder_state(delta)
		State.THROW: _throw_state(delta)
		State.CAST: _cast_state(delta)
		State.HOOK: _hook_state(delta)
	if _head_slide != 0.0:
		velocity.x = _head_slide * HEAD_SLIDE_SPEED
	velocity.z = 0.0
	var from := global_position.y
	var stepped := 0.0
	if state not in STEP_STATES or _head_slide != 0.0:
		_step_up.stop()
		move_and_slide()
	elif not _step_up.move(self, delta):
		var grounded := is_on_floor()
		move_and_slide()
		# Сошёл с низкого выступа: тело прижато к земле сразу, а модель опускается плавно.
		if grounded and is_on_floor() and from - global_position.y > STEP_DROP:
			stepped = global_position.y - from
	else:
		stepped = global_position.y - from
	model.step(self, stepped, delta)
	global_position.z = 0.0
	_limit_blocked_slide()
	_update_finisher_mark()
	_update_rolled_through(delta)
	_after_move()
	_check_enemy_head()
	_foley.update(is_on_floor(), velocity, global_position, delta, state == State.MOVE)
	_track_fall()
	_update_visual(delta)
	_reach.update_prompt(global_position, state != State.DEAD)
	if global_position.y < KILL_Y and state != State.DEAD:
		health.take_damage(INF)


# --- Таймеры и ввод ---------------------------------------------------------

func _tick(delta: float) -> void:
	_tick_wound(delta)
	_coyote = maxf(_coyote - delta, 0.0)
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_attack_buffer = maxf(_attack_buffer - delta, 0.0)
	_finisher_buffer = maxf(_finisher_buffer - delta, 0.0)
	_roll_buffer = maxf(_roll_buffer - delta, 0.0)
	_iframes = maxf(_iframes - delta, 0.0)
	_input_lock = maxf(_input_lock - delta, 0.0)
	# Перекат зажат: считается и во время кувырка — зажал, кувыркнулся и сразу побежал.
	_roll_held = _roll_held + delta if Input.is_action_pressed("roll") else 0.0
	if not Input.is_action_pressed("move_up"):
		_ladder_up_wait = false
	_swap_buffer = maxf(_swap_buffer - delta, 0.0)
	_swap_t = maxf(_swap_t - delta, 0.0)
	_parry_t = maxf(_parry_t - delta, 0.0)
	_ledge_cooldown = maxf(_ledge_cooldown - delta, 0.0)
	_shoot_buffer = maxf(_shoot_buffer - delta, 0.0)
	_heal_buffer = maxf(_heal_buffer - delta, 0.0)
	_quick_buffer = maxf(_quick_buffer - delta, 0.0)
	_counter_t = maxf(_counter_t - delta, 0.0)
	_hook_buffer = maxf(_hook_buffer - delta, 0.0)
	_hook_cool = maxf(_hook_cool - delta, 0.0)
	_since_slide += delta
	_tick_mud(delta)
	_since_roll += delta
	_combat_t += delta
	hurtbox.invulnerable = _iframes > 0.0 or state == State.DEAD

	if state != State.DEAD and not in_menu:
		if Input.is_action_just_pressed("jump"):
			_jump_buffer = stats.jump_buffer
		if Input.is_action_just_pressed("attack"):
			_attack_buffer = stats.attack_buffer
		if Input.is_action_just_pressed("finisher"):
			_finisher_buffer = stats.attack_buffer
		if Input.is_action_just_pressed("roll"):
			_roll_buffer = stats.input_buffer + _roll_wait()
		if Input.is_action_just_pressed("block") and can_parry() and not sprinting:
			_parry_t = stats.parry_window
			if state in [State.MOVE, State.BLOCK]:
				model.parry(shield_in_hand(), stats.parry_window, weapon)
		if Input.is_action_just_pressed("shoot"):
			_shoot_buffer = stats.input_buffer
		if Input.is_action_just_pressed("heal"):
			_heal_buffer = stats.input_buffer
		# 1–4 только выбирают ячейку; бросок — G (держать — дальше) или тап правого курка.
		for slot in GameState.QUICK_SLOTS:
			if Input.is_action_just_pressed("quick_%d" % (slot + 1)):
				_select_quick(slot)
		if Input.is_action_just_pressed("quick_use"):
			_queue_quick(GameState.active_quick)
		if Input.is_action_pressed("quick_hold"):
			_pad_hold += delta
		elif _pad_hold > 0.0:
			if not _pad_picked:
				_queue_quick(GameState.active_quick)
				_preset_charge = clampf((_pad_hold - PAD_TAP) / THROW_CHARGE_TIME, 0.0, 1.0)
			_pad_hold = 0.0
			_pad_picked = false
		if Input.is_action_just_pressed("interact"):
			_try_interact()
		if Input.is_action_just_pressed("interact_next") and _reach.flip(global_position):
			Sfx.play(&"glass_glint", global_position, -20.0)
		# Крюк: своя кнопка или, как у Mandragora, перекат в воздухе.
		if has_hook() and (Input.is_action_just_pressed("hook") or (Input.is_action_just_pressed("roll") and not is_on_floor())):
			_hook_buffer = stats.input_buffer
		# Крестовина геймпада — снаряжение, как в Souls; с правым курком она — расходники.
		var quick_held := Input.is_action_pressed("quick_hold")
		# Рядом несколько действий — «вправо» на крестовине листает их: свободной кнопки на геймпаде нет.
		if KeyBindings.flip_action() == &"arrow_swap" and Input.is_action_just_pressed("arrow_swap") and not quick_held \
				and _reach.flip(global_position):
			Sfx.play(&"glass_glint", global_position, -20.0)
		elif Input.is_action_just_pressed("arrow_swap") and not quick_held and GameState.has_flag(&"has_bow"):
			# Как в Dark Souls: гнёзда стрел I и II переключаются в бою, выбираются у осколка.
			GameState.swap_arrows()
			Sfx.play(&"glass_glint", global_position, -14.0)
		if Input.is_action_just_pressed("weapon_swap") and not quick_held:
			_swap_buffer = stats.input_buffer
		if Input.is_action_just_pressed("spell_swap") and not quick_held:
			# Как стрелы: ячейки магии листаются в бою, раскладываются у осколка.
			GameState.swap_spell(stats.spell_slots)
			Sfx.play(&"glass_glint", global_position, -14.0)
		if Input.is_action_just_pressed("lantern") and not quick_held and has_lantern():
			# Как смена левой руки в Dark Souls: щит ↔ фонарь на ходу (§8.13).
			show_lantern(not lantern_out())
			Sfx.play(&"glass_glint", global_position, -16.0)

	_update_hook_target()
	_update_climate(delta)
	_regen_mana(delta)
	if _stamina_delay > 0.0:
		_stamina_delay -= delta
	elif stamina < stats.max_stamina:
		var regen := stats.mod(&"stamina_regen", stats.stamina_regen) * (stats.block_regen_mult if state == State.BLOCK else 1.0) \
			* climate_mult(CLIMATE_COLD, COLD_STAMINA_REGEN)
		stamina = minf(stamina + regen * delta, stats.max_stamina)
		stamina_changed.emit(stamina, stats.max_stamina)


## Бег и таран: считаются в обычном движении каждый кадр.
func _update_sprint(x: float, on_floor: bool, delta: float) -> void:
	var held := Input.is_action_pressed("roll")
	if not held:
		_sprint_spent = false
	var fighting := in_combat() and not free_run
	if sprinting and on_floor and fighting:
		stamina = maxf(stamina - SPRINT_COST * delta, 0.0)
		_stamina_delay = stats.stamina_regen_delay
		stamina_changed.emit(stamina, stats.max_stamina)
		if stamina <= 0.0:
			_sprint_spent = true
			stamina_short.emit()
	# В воздухе бег не начинается, но и не кончается: разбег уносит в прыжок.
	var can_run := held and x != 0.0 and _roll_held >= SPRINT_AFTER and not _sprint_spent and not in_mud() and not in_tar()
	sprinting = can_run and (on_floor or sprinting)
	var fast := absf(velocity.x) >= stats.move_speed * RAM_AIR_SPEED
	ramming = Input.is_action_pressed("block") and (sprinting or (not on_floor and fast))


## Таран: тонкое стекло прямо по ходу разбивается раньше, чем герой в него упрётся, — скорость цела.
func _ram_glass(delta: float) -> void:
	var dir := signf(velocity.x) if velocity.x != 0.0 else facing
	var reach := RAM_REACH + absf(velocity.x) * delta * 3.0
	for node in get_tree().get_nodes_in_group(&"glass_thin"):
		var glass := node as GlassSurface
		if glass == null or glass.is_broken():
			continue
		var gap := (glass.global_position.x - global_position.x) * dir - glass.size.x * 0.5
		var low := glass.global_position.y - glass.size.y * 0.5
		if gap < -0.4 or gap > reach or global_position.y + 1.8 < low or global_position.y > low + glass.size.y:
			continue
		if in_combat() and not free_run:
			_spend_stamina(RAM_COST)
		Sfx.play(&"sword_hit_glass", glass.global_position, -4.0)
		glass.shatter()
		Events.camera_shake_requested.emit(0.15, 0.12)


func _input_x() -> float:
	if _input_lock > 0.0:
		return 0.0
	if Input.is_action_pressed("quick_hold"):
		# Держит кнопку расходников: крестовина выбирает ячейку, идти можно только стиком.
		var stick := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
		return stick if absf(stick) > 0.3 else 0.0
	return Input.get_axis("move_left", "move_right")


func _queue_quick(slot: int) -> void:
	_quick_slot = slot
	_quick_buffer = stats.input_buffer
	_preset_charge = 0.0


func _select_quick(slot: int) -> void:
	if slot == GameState.active_quick:
		return
	GameState.select_quick(slot)
	Sfx.play(&"glass_glint", global_position, -18.0)


func _spend_stamina(amount: float) -> void:
	stamina = maxf(stamina - amount, 0.0)
	_stamina_delay = stats.stamina_regen_delay
	stamina_changed.emit(stamina, stats.max_stamina)


func _set_state(new_state: State) -> void:
	if new_state != State.MOVE:
		sprinting = false
		ramming = false
	if state == State.ATTACK:
		sword_hitbox.active = false
		if new_state != State.ATTACK:
			arms.rest()
	if state in [State.PLUNGE, State.BLOCK, State.GUARD_BROKEN, State.CRITICAL, State.LEDGE_HANG, State.CHARGE]:
		plunge_hitbox.active = false
		arms.rest()
	if state == State.CRITICAL and new_state != State.CRITICAL:
		_end_finisher()
	if state == State.BOW:
		arms.show_bow(false)
		# Выстрел или перекат до полного натяжения — скрип тетивы обрывается. После полного
		# натяжения звук уже кончился, а плеер мог уйти другому событию — его не трогаем.
		if _draw_t < 1.0:
			Sfx.stop(_draw_sound)
		_draw_sound = null
	if state == State.LADDER:
		ladder_sliding = false
	if new_state != State.MOVE:
		ladder_drop = 0.0
	if new_state != State.LADDER:
		ladder_over = -1.0
		ladder_mount = -1.0
	_catching = false
	if state == State.SLIDE:
		_since_slide = 0.0
	if new_state in [State.CLIMB, State.LEDGE_HANG, State.LADDER, State.HOOK, State.HURT]:
		_slide_jump = 0.0                      # за что-то схватился или сбит — инерция кончилась
	if state == State.ROLL:
		_since_roll = 0.0
	if state == State.THROW and is_instance_valid(_throw_hand):
		_throw_hand.queue_free()
		_throw_hand = null
	if state == State.HOOK and new_state != State.HOOK:
		_hook = null
		_hook_cool = HOOK_COOLDOWN
		if _chain:
			_chain.visible = false
	state = new_state
	_state_time = 0.0
	if state == State.BLOCK:
		arms.guard()
	elif state == State.GUARD_BROKEN:
		arms.guard_broken()
	elif state == State.LEDGE_HANG:
		# Руки заняты краем — меч прижат клинком вниз.
		arms.point_down()
	_refresh_shield()


func _apply_gravity(delta: float) -> void:
	var g := stats.gravity
	if velocity.y <= 0.0 or is_on_floor():
		_hook_launch = false
	if velocity.y < 0.0:
		g *= stats.fall_multiplier
	elif not Input.is_action_pressed("jump") and not _hook_launch:
		g *= stats.jump_cut_multiplier
	velocity.y = maxf(velocity.y - g * delta, -stats.max_fall_speed)


# --- Состояния --------------------------------------------------------------

func _move_state(delta: float) -> void:
	if in_menu:
		_menu_state(delta)
		return
	var on_floor := is_on_floor()
	if on_floor:
		_coyote = stats.coyote_time
		_slide_jump = 0.0
	var x := _input_x()
	if _slide_jump != 0.0 and signf(x) == -_slide_jump:
		x = 0.0                                # инерция ската: в воздухе назад не повернуть
	if x != 0.0:
		facing = signf(x)

	_update_sprint(x, on_floor, delta)
	var target := x * stats.move_speed * _slow(MUD_SPEED, TAR_SPEED) * (SPRINT_SPEED if sprinting else 1.0)
	var accel := stats.acceleration if on_floor else stats.air_acceleration
	if x == 0.0:
		accel = stats.friction if on_floor else stats.air_drag
	# Импульс: скорость выше обычной (после ската или подката) гаснет медленно.
	if absf(velocity.x) > stats.move_speed and signf(velocity.x) == signf(target):
		accel = stats.momentum_decay
	velocity.x = move_toward(velocity.x, target, accel * delta)
	_stood = _stood + delta if on_floor and absf(velocity.x) < 0.1 else 0.0
	if ladder_drop > 0.0:
		_ladder_drop_step(x, on_floor, delta)
	if _catching and _catch_ladder(on_floor, delta):
		return
	_apply_gravity(delta)
	if ramming:
		_ram_glass(delta)

	if _hook_buffer > 0.0 and hook_target and _hook_cool <= 0.0:
		_start_hook(hook_target)
	elif _jump_buffer > 0.0 and _coyote > 0.0:
		_jump()
	elif _jump_buffer > 0.0 and not on_floor and is_instance_valid(_peg):
		_peg_jump()
	elif _roll_buffer > 0.0 and not roll_cooling() and (on_floor or _coyote > 0.0):
		_start_roll()
	elif _finisher_buffer > 0.0 and _swap_t <= 0.0 and stamina > 0.0 and _try_critical(true):
		pass
	elif _attack_buffer > 0.0 and _swap_t <= 0.0:
		if not on_floor and weapon and Input.is_action_pressed("move_down"):
			_start_plunge()
		elif weapon and weapon.catalyst and stamina > 0.0 and _try_critical():
			# Посох: добивание и удар в спину важнее заклинания, как в Souls.
			pass
		else:
			# Посох колдует заклинание из активной ячейки; нечем или нет маны — бьёт сам.
			var spell := _ready_spell() if weapon and weapon.catalyst else null
			if spell:
				_start_cast(spell)
			else:
				_start_attack()
	elif _quick_buffer > 0.0:
		_start_throw()
	elif _shoot_buffer > 0.0:
		_start_draw()
	elif _heal_buffer > 0.0 and on_floor:
		_start_drink()
	elif _swap_buffer > 0.0:
		swap_sets()
	elif on_floor and weapon and Input.is_action_pressed("block") and not sprinting:
		_set_state(State.BLOCK)
	elif ladder and global_position.y < ladder.top_y() - LADDER_TOP_FREE \
			and ((Input.is_action_pressed("move_up") and not _ladder_up_wait) or (not on_floor and not _ladder_let_go and Input.is_action_pressed("move_down"))):
		# Выше верха лестницы за неё не хватаются: над настилом, под которым стоит лестница,
		# «вниз» в прыжке — это удар вниз, а не лазание (тайник часовни, 2026-11-11).
		if on_floor:
			var near := absf(global_position.x - ladder.global_position.x) < LADDER_CALM_NEAR
			_start_ladder_mount(global_position.y, 0.0, _stood > LADDER_CALM_AFTER and near and ladder.hurry <= 1.0)
		else:
			_catching = true
	elif on_floor and Input.is_action_just_pressed("move_down") and _ladder_below() != null:
		# Стоит наверху у проёма: «вниз» — встать над лестницей и спуститься по ней.
		var below := _ladder_below()
		ladder = below
		_start_ladder_over(below, false)
	elif _wants_climb(x, on_floor):
		_set_state(State.CLIMB)
	elif not on_floor and x != 0.0:
		_try_grab_ledge(signf(x))


# --- Крюк на цепи (§5, §8.13) ------------------------------------------------

func has_hook() -> bool:
	return GameState.item_count(HOOK_ITEM) > 0


## Кисть с цепью в мире.
func hook_hand() -> Vector3:
	return global_position + Vector3(HOOK_HAND.x * facing, HOOK_HAND.y, HOOK_HAND.z)


## Ближайшее кольцо в досягаемости: впереди или над головой, не ниже пояса, без стены на пути.
## Кольца в досягаемости слабо светятся, выбранное — ярче.
func _update_hook_target() -> void:
	var best: HookPoint = null
	var best_d := INF
	var free := has_hook() and state in [State.MOVE, State.ROLL, State.SLIDE, State.CLIMB] and not frozen and not in_menu
	var chest := global_position + Vector3(0.0, 1.2, 0.0)
	var space := get_world_3d().direct_space_state
	for node in get_tree().get_nodes_in_group(&"hook_point"):
		var point := node as HookPoint
		var d := point.global_position - chest
		var reach := free and d.length() <= HOOK_RANGE and d.y > -1.0 and (signf(d.x) == facing or absf(d.x) < 0.8)
		if reach:
			var ray := PhysicsRayQueryParameters3D.create(chest, point.global_position, 1, [get_rid()])
			var hit := space.intersect_ray(ray)
			reach = hit.is_empty() or (hit["position"] as Vector3).distance_to(point.global_position) < 0.7
		point.set_shine(1 if reach else 0)
		if reach and d.length() < best_d:
			best_d = d.length()
			best = point
	hook_target = best
	if best:
		best.set_shine(2)


func _start_hook(point: HookPoint) -> void:
	_hook = point
	_hook_caught = false
	_hook_vault = false
	_hook_buffer = 0.0
	_jump_buffer = 0.0
	_hook_from = global_position
	facing = signf(point.global_position.x - global_position.x) if absf(point.global_position.x - global_position.x) > 0.1 else facing
	_spend_stamina(HOOK_COST)
	Sfx.play(&"hook_throw", global_position)
	_set_state(State.HOOK)


## Бросок (цепь летит), затем по виду кольца: притянуть и бросить дальше, раскачать или перебросить через стену.
func _hook_state(delta: float) -> void:
	if not is_instance_valid(_hook):
		_set_state(State.MOVE)
		return
	var anchor := _hook.global_position
	if not _hook_caught:
		# Пока цепь летит, герой почти зависает: прыжок не обрывается, падение медленное.
		velocity.x = move_toward(velocity.x, 0.0, stats.air_drag * delta)
		velocity.y = maxf(velocity.y - stats.gravity * 0.3 * delta, -2.0)
		_draw_chain(clampf(_state_time / HOOK_THROW_TIME, 0.0, 1.0))
		if _state_time >= HOOK_THROW_TIME:
			_hook_caught = true
			_hook_len = maxf((hook_hand() - anchor).length(), 1.5)
			Sfx.play(&"hook_catch", anchor)
		return
	if _hook_vault:
		_vault(anchor, delta)
		return
	_draw_chain(1.0)
	if _hook.kind == HookPoint.Kind.SWING:
		_swing(anchor, delta)
		return
	var goal := anchor + HOOK_HANG
	var to := goal - global_position
	var stuck := _state_time > 0.25 and get_real_velocity().length() < 1.0
	if to.length() < 0.45 or stuck or _state_time > 1.8:
		if _hook.kind == HookPoint.Kind.WALL:
			_hook_vault = true
			_chain.visible = false
			velocity = Vector3(facing * HOOK_VAULT_FORWARD, HOOK_VAULT_UP, 0.0)
		else:
			var dir := signf(anchor.x - _hook_from.x)
			_release_hook(Vector3((dir if dir != 0.0 else facing) * HOOK_FLING, HOOK_FLING_UP, 0.0))
		return
	velocity = to.normalized() * minf(HOOK_PULL_SPEED, to.length() / delta)


## Перелаз через кромку: подъём вдоль стены и шаг вперёд, пока ноги не встанут на верх стены.
func _vault(anchor: Vector3, delta: float) -> void:
	velocity.x = facing * HOOK_VAULT_FORWARD
	velocity.y -= stats.gravity * delta
	var over := global_position.y > anchor.y + HOOK_HANG.y + 1.0
	if (is_on_floor() and over) or _state_time > 2.5 or (velocity.y < 0.0 and not over and global_position.y < anchor.y - 3.0):
		_release_hook(Vector3(velocity.x, maxf(velocity.y, 0.0), 0.0))


## Маятник: цепь держит кисть на расстоянии _hook_len от кольца; ввод раскачивает вдоль дуги.
## Отпустил кнопку или прыгнул — летит с набранной скоростью и толчком вверх.
func _swing(anchor: Vector3, delta: float) -> void:
	velocity.y = maxf(velocity.y - stats.gravity * delta, -stats.max_fall_speed)
	var x := _input_x()
	if x != 0.0:
		facing = signf(x)
	var radial := hook_hand() - anchor
	if radial.length() > 0.01:
		var tangent := Vector3(-radial.y, radial.x, 0.0).normalized()
		if tangent.x * x < 0.0:
			tangent = -tangent
		velocity += tangent * HOOK_SWING_DRIVE * absf(x) * delta
	var next := hook_hand() + velocity * delta - anchor
	if next.length() > _hook_len:
		# Цепь натянута: убираем скорость «наружу» и ставим кисть на дугу.
		var out := next.normalized()
		var along := velocity.dot(out)
		if along > 0.0:
			velocity -= out * along
		global_position += out * (_hook_len - next.length()) * 0.5
	var held := Input.is_action_pressed("hook") or Input.is_action_pressed("roll")
	if not held or _jump_buffer > 0.0 or (is_on_floor() and _state_time > 0.3):
		_release_hook(velocity + Vector3(0.0, HOOK_SWING_KICK, 0.0))


func _release_hook(exit: Vector3) -> void:
	velocity = exit
	_hook_launch = true
	_jump_buffer = 0.0
	_coyote = 0.0
	_set_state(State.MOVE)


## Цепь от кисти к кольцу; t — какая часть уже долетела.
func _draw_chain(t: float) -> void:
	if _chain == null:
		_chain = MeshInstance3D.new()
		_chain.top_level = true
		var links := CylinderMesh.new()
		links.top_radius = 0.03
		links.bottom_radius = 0.03
		links.height = 1.0
		links.radial_segments = 6
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color(0.2, 0.19, 0.18)
		iron.metallic = 0.8
		iron.roughness = 0.4
		links.material = iron
		_chain.mesh = links
		add_child(_chain)
	var from := hook_hand()
	var to := from.lerp(_hook.global_position, t)
	var along := to - from
	_chain.visible = along.length() > 0.05
	if not _chain.visible:
		return
	var up := along.normalized()
	var side := up.cross(Vector3.FORWARD).normalized()
	if side.length() < 0.5:
		side = Vector3.RIGHT
	# Ось Y цилиндра — вдоль цепи, длина — масштабом по ней.
	var basis := Basis(side, up * along.length(), side.cross(up).normalized())
	_chain.global_transform = Transform3D(basis, from + along * 0.5)


func _jump() -> void:
	velocity.y = stats.jump_velocity * _slow(MUD_JUMP, TAR_JUMP)
	if _since_slide < stats.coyote_time:
		_slide_jump = signf(_slide_dir.x)      # с самого края ската — тоже по инерции
	Sfx.play(&"player_jump", global_position)
	if jump_is_effort():
		Sfx.play(&"player_jump_voice", global_position)
	_jump_buffer = 0.0
	_coyote = 0.0


## Прыжок с усилием: с разгона (скольжение, подкат), сразу после кувырка или когда герой выдохся.
func jump_is_effort() -> bool:
	return absf(velocity.x) > stats.move_speed * EFFORT_SPEED \
		or _since_roll < stats.roll_attack_window \
		or stamina < stats.max_stamina * EFFORT_STAMINA


## Уровень или перераспределение: запас здоровья и выносливости растёт, вид догоняет возраст.
func _on_stats_changed() -> void:
	var gained := stats.max_health - health.max_health
	health.max_health = stats.max_health
	if gained != 0.0:
		health.current = clampf(health.current + maxf(gained, 0.0), 0.0, health.max_health)
		health.changed.emit(health.current, health.max_health)
	stamina = minf(stamina, stats.max_stamina)
	stamina_changed.emit(stamina, stats.max_stamina)
	mana = minf(mana, stats.max_mana)
	mana_changed.emit(mana, stats.max_mana)
	body.set_hair_color(AgeLook.hair_color(stats.current_age))


func _start_roll() -> void:
	# Пауза после прошлого кувырка: нажатие ждёт в буфере, пока она не кончится.
	if roll_cooling():
		return
	# Вне боя кувырок бесплатный; в бою — по цене, и без выносливости его нет.
	var cost := roll_cost_now()
	if cost > 0.0 and stamina < cost:
		_roll_buffer = 0.0
		stamina_short.emit()
		return
	_roll_buffer = 0.0
	if cost > 0.0:
		_spend_stamina(cost)
	var x := _input_x()
	_roll_dir = signf(x) if x != 0.0 else facing
	facing = _roll_dir
	# Подкат сохраняет скорость, если она больше обычной скорости переката.
	var carried := absf(velocity.x) if signf(velocity.x) == _roll_dir else 0.0
	_roll_speed = maxf(stats.roll_speed, carried) * _slow(MUD_ROLL_SPEED, TAR_ROLL_SPEED)
	_iframes = maxf(_iframes, stats.roll_iframes)
	_roll_attack_queued = false
	_pass_through_bosses()
	_set_state(State.ROLL)
	Sfx.play(&"player_roll", global_position)


func _roll_state(delta: float) -> void:
	var t := minf(_state_time / stats.roll_duration, 1.0)
	velocity.x = _roll_dir * _roll_speed * (1.0 - 0.4 * t)
	_apply_gravity(delta)
	# Удар, нажатый в кувырке, выходит сразу после него — «по инерции».
	if _attack_buffer > 0.0:
		_attack_buffer = 0.0
		_roll_attack_queued = true
	if _state_time >= stats.roll_duration:
		# Внутри врага перекат не заканчивается; упёрлись в стену — выходим обратно.
		if _boss_around():
			_iframes = maxf(_iframes, delta * 2.0)
			if is_on_wall() and get_wall_normal().x * _roll_dir < 0.0:
				_roll_dir = -_roll_dir
				facing = _roll_dir
			return
		var queued := _roll_attack_queued
		_set_state(State.MOVE)
		if queued:
			_start_attack()


## Кувырок ещё нельзя: не прошла пауза после прошлого.
func roll_cooling() -> bool:
	return state != State.ROLL and _since_roll < stats.roll_cooldown


## Сколько ещё ждать кувырка: остаток этого кувырка (если нажали под его конец) и пауза.
func _roll_wait() -> float:
	if state == State.ROLL:
		var left := stats.roll_duration - _state_time
		return left + stats.roll_cooldown if left < stats.input_buffer else 0.0
	return maxf(stats.roll_cooldown - _since_roll, 0.0)


func _pass_through_bosses() -> void:
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Dummy
		if enemy and enemy.roll_through and enemy not in _rolled_through:
			add_collision_exception_with(enemy)
			enemy.add_collision_exception_with(self)
			_rolled_through.append(enemy)


## Враг, внутри которого стоит герой, или null.
func _boss_around() -> Dummy:
	var radius := (body_shape.shape as CapsuleShape3D).radius
	for enemy in _rolled_through:
		if is_instance_valid(enemy) and enemy.is_inside_tree() \
				and absf(global_position.x - enemy.global_position.x) < enemy.body_half_width() + radius:
			return enemy
	return null


## После переката враг снова твёрдый. Если перекат сорвали внутри него — выдавливает наружу.
func _update_rolled_through(delta: float) -> void:
	if state == State.ROLL or _rolled_through.is_empty():
		return
	var inside := _boss_around()
	if inside:
		var side := signf(global_position.x - inside.global_position.x)
		move_and_collide(Vector3((side if side != 0.0 else facing) * THROUGH_PUSH * delta, 0.0, 0.0))
		return
	for enemy in _rolled_through:
		if is_instance_valid(enemy):
			remove_collision_exception_with(enemy)
			enemy.remove_collision_exception_with(self)
	_rolled_through.clear()


## Идёт ли бой: враг рядом бьётся с героем, или удары были только что.
func in_combat() -> bool:
	if _combat_t < COMBAT_LINGER:
		return true
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Dummy
		if enemy and enemy.state in COMBAT_STATES \
				and absf(enemy.global_position.x - global_position.x) < COMBAT_RANGE \
				and absf(enemy.global_position.y - global_position.y) < 6.0:
			return true
	return false


## Новая комната — новый климат; тепло от прежнего огня с собой не уносится.
func set_climate(kind: StringName) -> void:
	climate = kind
	warm_zones = 0
	warmth = 0.0
	_update_climate(0.0)


## Согрет: стоит у огня или недавно от него отошёл. Холод на согретого не действует.
func is_warm() -> bool:
	return warm_zones > 0 or warmth > 0.0


## Во сколько раз климат kind режет то, что он режет (mult — в полную силу, без брони).
## Не тот климат или герой согрет — 1. Сопротивление брони возвращает свою долю потери.
func climate_mult(kind: StringName, mult: float) -> float:
	if climate != kind or (kind == CLIMATE_COLD and is_warm()):
		return 1.0
	return lerpf(mult, 1.0, GameState.armor_resist(kind))


## Значки климата под полосами HUD и остывание после огня.
func _update_climate(delta: float) -> void:
	if warm_zones <= 0 and warmth > 0.0:
		warmth = maxf(warmth - delta, 0.0)
	var cold := climate == CLIMATE_COLD
	_show_effect(&"cold", cold and not is_warm())
	_show_effect(&"warm", cold and is_warm())
	_show_effect(&"heat", climate == CLIMATE_HEAT)


func _show_effect(id: StringName, on: bool) -> void:
	if on and not has_effect(id):
		add_effect(id)
	elif not on and has_effect(id):
		effects.erase(id)
		effects_changed.emit()


func in_mud() -> bool:
	return mud_zones > 0 or mud_left > 0.0


## Грязь (MudZone) липнет к ногам: штраф и значок держатся ещё немного после выхода.
func _tick_mud(delta: float) -> void:
	var was := has_effect(&"mud")
	mud_left = MUD_STICKS if mud_zones > 0 else maxf(mud_left - delta, 0.0)
	if in_mud() != was:
		if was:
			remove_effect(&"mud")
		else:
			add_effect(&"mud")


func in_tar() -> bool:
	return statuses.has(Statuses.TAR)


## Вязкость под ногами: грязь и смола, берётся сильнейшая.
func _slow(mud: float, tar: float) -> float:
	return minf(mud if in_mud() else 1.0, tar if in_tar() else 1.0)


func roll_cost_now() -> float:
	if not in_combat():
		return 0.0
	return stats.roll_cost * maxf(MUD_ROLL_COST if in_mud() else 1.0, TAR_ROLL_COST if in_tar() else 1.0)


## Глотков зелья: стартовые и найденные сосуды.
func max_flasks() -> int:
	return stats.flask_charges + GameState.item_count(&"flask_vessel")


## Выбор удара: добивание или удар в спину → продолжение комбо → удар из скольжения
## → удар после кувырка → первая стадия комбо.
func _start_attack() -> void:
	if stamina <= 0.0 or weapon == null or weapon.combo.is_empty():
		return
	var series := _series()
	var x := _input_x()
	if x != 0.0 and state != State.SLIDE:
		facing = signf(x)
	if _try_critical():
		return
	if _counter_t > 0.0 and weapon.counter:
		_counter_t = 0.0
		_begin_attack(weapon.counter, 0)
	elif state == State.ATTACK:
		var chaining := _combo > 0 and _combo < series.size()
		var index := _combo + 1 if chaining else 1
		_begin_attack(series[index - 1], index)
	elif weapon.slide_attack and (state == State.SLIDE or _since_slide < stats.slide_attack_window):
		_begin_attack(weapon.slide_attack, 0)
	elif weapon.roll_attack and _since_roll < stats.roll_attack_window:
		_begin_attack(weapon.roll_attack, 0)
	elif weapon.air_attack and not is_on_floor() and _mastery_step() >= WeaponData.STEP_AIR:
		_begin_attack(weapon.air_attack, 0)
	else:
		_begin_attack(series[0], 1)


## index — номер стадии комбо; 0 — особый удар, после него комбо начинается заново.
func _begin_attack(step: AttackStep, index: int) -> void:
	_attack_buffer = 0.0
	_spend_stamina(stats.attack_cost * step.stamina_mult)
	_combo = index
	_step = step
	_impact_done = false
	# Импульс переходит в удар: первый удар на высокой скорости тяжелее.
	_fast_attack = index <= 1 and absf(velocity.x) > stats.move_speed * 1.2
	var bonus := 1.3 if _fast_attack else 1.0
	sword_hitbox.damage = _blade_damage() * step.damage_multiplier * bonus
	sword_hitbox.weapon_type = weapon.type
	sword_hitbox.breaks_shield = weapon.breaks_shields
	sword_hitbox.bleed = _bleed_of(step.damage_multiplier)
	sword_hitbox.poise_damage = step.poise_damage * bonus
	sword_hitbox.heavy = step.heavy or _fast_attack
	sword_hitbox.knockback = maxf(step.knockback, 8.0 if _fast_attack else 0.0)
	_sword_shape.size = Vector3(step.hitbox_size.x, step.hitbox_size.y, 1.8)
	sword_hitbox_shape.position = Vector3(step.hitbox_offset.x, step.hitbox_offset.y, 0.0)
	_set_state(State.ATTACK)
	arms.swing(step)
	Sfx.play(step.swing_sound, global_position)
	attack_step_started.emit(step, index, _series().size())


func _attack_state(delta: float) -> void:
	var t := _state_time
	sword_hitbox.active = t >= _step.active_from and t <= _step.active_to
	var on_floor := is_on_floor()
	if _floor_glass_normal != Vector3.ZERO:
		# Удар в скольжении: скат продолжает нести героя.
		_slide_physics(delta)
	else:
		# Шаг в удар — со второй половины замаха, а не с первого кадра (§6.1).
		var lunge := facing * _step.lunge_speed if t >= _step.active_from * 0.5 and t < _step.active_to else 0.0
		var decel := stats.momentum_decay * 2.0 if on_floor else stats.air_acceleration * 0.5
		velocity.x = move_toward(velocity.x, lunge, decel * delta)
		_apply_gravity(delta)
		if t < _step.air_hover and velocity.y < 0.0:
			velocity.y = 0.0
	if _step.ground_impact and not _impact_done and t >= _step.active_to and on_floor:
		_impact_done = true
		_ground_impact()
	if t >= _step.chain_from:
		if _roll_buffer > 0.0 and on_floor:
			_start_roll()
			return
		if _finisher_buffer > 0.0 and _try_critical(true):
			return
		if _attack_buffer > 0.0 and _combo < _series().size():
			_start_attack()
			return
	if t >= _step.duration:
		if _step.follow_up:
			_begin_attack(_step.follow_up, 0)
			return
		# Удар всё ещё держат — заряд. Лёгкий удар не ждёт: сначала взмах, заряд после него.
		if on_floor and weapon.charged and _step != weapon.charged and Input.is_action_pressed("attack"):
			_start_charge()
			return
		_set_state(State.SLIDE if _floor_glass_normal != Vector3.ZERO else State.MOVE)


func _start_plunge() -> void:
	if stamina <= 0.0:
		return
	_attack_buffer = 0.0
	_spend_stamina(stats.attack_cost)
	plunge_hitbox.damage = _blade_damage() * 1.5
	plunge_hitbox.weapon_type = weapon.type if weapon else &""
	plunge_hitbox.breaks_shield = weapon != null and weapon.breaks_shields
	plunge_hitbox.bleed = _bleed_of(1.5)
	plunge_hitbox.poise_damage = 45.0
	plunge_hitbox.heavy = true
	_plunge_landed_at = -1.0
	_set_state(State.PLUNGE)
	plunge_hitbox.active = true
	arms.point_down()


func _plunge_state(_delta: float) -> void:
	velocity.x = 0.0
	if _plunge_landed_at < 0.0:
		velocity.y = -stats.plunge_speed
		if is_on_floor():
			_plunge_landed_at = _state_time
			Events.camera_shake_requested.emit(0.2, 0.15)
	elif _state_time - _plunge_landed_at >= PLUNGE_LAND_TIME:
		_set_state(State.MOVE)
	elif not is_on_floor():
		# Пол под ногами разбит — продолжаем падать.
		_plunge_landed_at = -1.0


func _slide_state(delta: float) -> void:
	var down := _slide_physics(delta)
	apply_floor_snap()
	if _jump_buffer > 0.0:
		_jump_buffer = 0.0
		if Input.is_action_pressed("move_down"):
			# Вниз + прыжок: разбиваемое стекло проваливается, неразбиваемое держит.
			if _floor_glass and _floor_glass.breakable:
				_floor_glass.shatter()
				_set_state(State.MOVE)
			return
		# Скорость со ската переносится в прыжок.
		velocity = Vector3(down.x * maxf(_slide_speed, 0.0), stats.jump_velocity, 0.0)
		_slide_jump = signf(down.x)
		_set_state(State.MOVE)
	elif _roll_buffer > 0.0:
		_start_roll()
	elif _attack_buffer > 0.0:
		_start_attack()


## Разгон вдоль ската. Возвращает направление вниз по скату.
func _slide_physics(delta: float) -> Vector3:
	var down := _slope_down(_floor_glass_normal)
	_slide_dir = down
	facing = signf(down.x)
	var pull := stats.gravity * stats.slide_gravity_scale * -down.y
	var steer := _input_x() * signf(down.x) * stats.slide_steer
	var fastest: float = stats.mod(&"max_slide_speed", stats.max_slide_speed)
	if steer >= 0.0:
		_slide_speed += (pull + steer) * delta
	elif _slide_speed > fastest * SLIDE_BRAKE_TO:
		_slide_speed = maxf(_slide_speed + minf(pull + steer, 0.0) * delta, fastest * SLIDE_BRAKE_TO)
	else:
		_slide_speed += pull * (1.0 - SLIDE_BRAKE_PULL) * delta
	_slide_speed = clampf(_slide_speed, -stats.move_speed, fastest)
	velocity = down * _slide_speed
	return down


func _climb_state(_delta: float) -> void:
	if in_menu:
		_menu_state(_delta)
		return
	var wall := _probe_glass_wall(facing)
	var v := 0.0 if _input_lock > 0.0 else Input.get_axis("move_down", "move_up")
	if wall == Vector3.ZERO:
		if v > 0.0:
			# Добрались до верха стены — подтягиваемся на уступ.
			velocity = Vector3(facing * 3.5, stats.mantle_velocity, 0.0)
		_set_state(State.MOVE)
		return
	facing = -signf(wall.x)
	velocity.x = -wall.x
	velocity.y = v * stats.mod(&"climb_speed", stats.climb_speed) if v != 0.0 else -stats.climb_slip
	var x := _input_x()
	if _jump_buffer > 0.0:
		_jump_buffer = 0.0
		velocity = Vector3(wall.x * stats.wall_jump_push, stats.jump_velocity * 0.95, 0.0)
		facing = signf(wall.x)
		_input_lock = 0.15
		_set_state(State.MOVE)
	elif x * wall.x > 0.5 or (is_on_floor() and v < 0.0):
		_set_state(State.MOVE)


# --- Уступы -------------------------------------------------------------------

## Зацеп за край (§5): в воздухе, держа направление к уступу. Край на уровне груди
## или головы — повисает на руках, край по пояс — сразу подтягивается.
func _try_grab_ledge(dir: float) -> bool:
	if _ledge_cooldown > 0.0 or velocity.y > stats.ledge_max_rise:
		return false
	var ledge := LedgeProbe.find(self, body_shape, dir, stats)
	if ledge == null:
		return false
	facing = dir
	_ledge_dir = dir
	_ledge_stand = ledge.stand
	velocity = Vector3.ZERO
	if ledge.vault:
		_ledge_hang = global_position
		_set_state(State.LEDGE_CLIMB)
	else:
		_ledge_hang = ledge.hang
		global_position = _ledge_hang
		_set_state(State.LEDGE_HANG)
	return true


## Стекло под ногами разбилось: летит вниз, не успевая схватиться за край.
func fall_through() -> void:
	_ledge_cooldown = maxf(_ledge_cooldown, stats.ledge_fall_through_block)


func _ledge_hang_state(_delta: float) -> void:
	velocity = Vector3.ZERO
	global_position = _ledge_hang
	var x := _input_x()
	var up := Input.is_action_pressed("move_up") or _jump_buffer > 0.0
	var toward := x * _ledge_dir > 0.5 and _state_time >= stats.ledge_auto_climb_delay
	if up or toward:
		_jump_buffer = 0.0
		_set_state(State.LEDGE_CLIMB)
	elif Input.is_action_pressed("move_down") or x * _ledge_dir < -0.5:
		_ledge_cooldown = stats.ledge_regrab_cooldown
		_set_state(State.MOVE)


## Подтягивание: сначала вверх вдоль стены, потом через край на уступ.
func _ledge_climb_state(_delta: float) -> void:
	velocity = Vector3.ZERO
	var t := clampf(_state_time / stats.ledge_climb_time, 0.0, 1.0)
	var rise := clampf(t / 0.6, 0.0, 1.0)
	var over := clampf((t - 0.6) / 0.4, 0.0, 1.0)
	global_position = Vector3(
		lerpf(_ledge_hang.x, _ledge_stand.x, over),
		lerpf(_ledge_hang.y, _ledge_stand.y, rise),
		0.0)
	if t >= 1.0:
		_coyote = stats.coyote_time
		_set_state(State.MOVE)


func _hurt_state(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	_apply_gravity(delta)
	if _state_time >= HURT_TIME:
		_set_state(State.MOVE)


func _dead_state(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	_apply_gravity(delta)
	# Рука разжимается, когда тело начинает падать.
	if weapon and arms.dropped_weapon() == null and _state_time >= PlayerBody.SLUMP_TIME:
		arms.drop_weapon(get_parent(), facing)
	if not _death_landed and body.landed(_state_time):
		_death_landed = true
		Sfx.play(&"player_body_fall", global_position)


func _block_state(delta: float) -> void:
	if in_menu:
		_menu_state(delta)
		return
	var on_floor := is_on_floor()
	var x := _input_x()
	if x != 0.0:
		facing = signf(x)
	var target := x * stats.move_speed * stats.block_move_mult
	velocity.x = move_toward(velocity.x, target, stats.acceleration * delta)
	_apply_gravity(delta)
	if not on_floor or not Input.is_action_pressed("block"):
		_set_state(State.MOVE)
	elif _roll_buffer > 0.0:
		_start_roll()
	elif _jump_buffer > 0.0:
		_jump()
		_set_state(State.MOVE)
	elif _attack_buffer > 0.0:
		_start_attack()


func _guard_broken_state(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
	_apply_gravity(delta)
	if _state_time >= stats.guard_break_time:
		_set_state(State.MOVE)


## Добивание и удар в спину: герой встаёт к врагу вплотную и наносит один тяжёлый удар.
## button — нажата кнопка добивания: ей же лежачий и казнь (finisher_target).
func _try_critical(button := false) -> bool:
	var found := finisher_target(button)
	if found.is_empty():
		return false
	_start_finisher(found["enemy"], found["step"], found["lethal_step"], found["execute"])
	return true


## Кого и чем добивать (§6.1): {enemy, step, lethal_step, execute, mark} или пусто. Удар и кнопка
## добивания: добивание после парирования и удар в спину. Только кнопка: лежачего, сбитого тяжёлым
## ударом, — сверху; казнь (execute) — врага, которого убьёт следующий удар. mark — над врагом горит
## знак (только то, что делает одна кнопка).
func finisher_target(button := true) -> Dictionary:
	if weapon == null or not is_on_floor():
		return {}
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Dummy
		if enemy == null or not enemy.is_inside_tree():
			continue
		var d := enemy.global_position - global_position
		if absf(d.y) > 1.0 or signf(d.x) != facing:
			continue
		# У врага может быть своё особое добивание (§6.3) — оно главнее смертельного варианта.
		var riposte := enemy.riposte_step if enemy.riposte_step else weapon.riposte
		var lethal_riposte := null if enemy.riposte_step else weapon.lethal_riposte
		if riposte and enemy.can_be_riposted() and absf(d.x) <= stats.riposte_range:
			return _finisher(enemy, riposte, lethal_riposte, false, false)
		if weapon.backstab and enemy.can_be_backstabbed(global_position.x) \
				and absf(d.x) <= stats.backstab_range:
			return _finisher(enemy, weapon.backstab, weapon.lethal_backstab, false, false)
		if not button:
			continue
		if weapon.ground_finisher and enemy.can_be_finished_on_ground() \
				and absf(d.x) <= stats.riposte_range + GROUND_REACH:
			return _finisher(enemy, weapon.ground_finisher, null, false, true)
		if riposte and enemy.can_be_executed() and absf(d.x) <= stats.riposte_range \
				and _next_hit_damage() >= enemy.health.current:
			return _finisher(enemy, riposte, lethal_riposte, true, true)
	return {}


func _finisher(enemy: Dummy, step: AttackStep, lethal_step: AttackStep, execute: bool, mark: bool) -> Dictionary:
	return {"enemy": enemy, "step": step, "lethal_step": lethal_step, "execute": execute, "mark": mark}


## Урон следующего обычного удара (продолжение серии или первый удар, без бонуса разгона):
## по нему решается, убьёт ли он, — горит ли знак казни.
func _next_hit_damage() -> float:
	var series := _series()
	if series.is_empty():
		return 0.0
	var index := _combo if state == State.ATTACK and _combo > 0 and _combo < series.size() else 0
	return _blade_damage() * series[index].damage_multiplier


## Знак добивания над врагом, пока герой может ударить: в покое, на ходу и в серии.
func _update_finisher_mark() -> void:
	var found := finisher_target(true) if state in [State.MOVE, State.ATTACK] else {}
	if found.is_empty() or not found["mark"]:
		finisher_mark.visible = false
		return
	var enemy: Dummy = found["enemy"]
	var lying := enemy.state == Dummy.State.KNOCKDOWN
	var up := FINISHER_MARK_LYING if lying else enemy.body_height() + FINISHER_MARK_UP
	finisher_mark.global_position = enemy.global_position + Vector3(0.0, up, 0.0)
	finisher_mark.modulate.a = 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.008)
	finisher_mark.visible = true


## Урон добивания step по врагу (без защиты врага: добивание бьёт напрямую).
func _critical_damage(step: AttackStep) -> float:
	return _blade_damage() * step.damage_multiplier * stats.critical_mult


## Какой удар добивания играть (§6.1). Вампира, пока есть серебряный кол, — колом (тратится).
## Убьёт — смертельный вариант оружия, если он есть (иначе тот же удар со смертельной подачей).
## execute — казнь по кнопке: смертельное, даже если урона добивания по расчёту мало.
func _start_finisher(enemy: Dummy, step: AttackStep, lethal_step: AttackStep, execute := false) -> void:
	var stake := enemy.creature == CreatureKind.Kind.VAMPIRE and enemy.riposte_step == null \
		and GameState.item_count(STAKE_ITEM) > 0
	if stake:
		GameState.take_item(STAKE_ITEM)
		step = STAKE_STEP
		lethal_step = null
	var lethal := execute or _critical_damage(step) >= enemy.health.current
	if lethal and lethal_step:
		step = lethal_step
	_start_critical(enemy, step, lethal)
	if stake:
		_hold_stake()


func _start_critical(enemy: Dummy, step: AttackStep, lethal := false) -> void:
	_attack_buffer = 0.0
	_finisher_buffer = 0.0
	_critical_target = enemy
	_critical_done = false
	_critical_pierced = false
	_critical_holding = false
	_critical_lethal = lethal
	_step = step
	_combo = 0
	facing = signf(enemy.global_position.x - global_position.x)
	var stand := enemy.global_position.x - facing * CRITICAL_DISTANCE
	move_and_collide(Vector3(stand - global_position.x, 0.0, 0.0))
	velocity = Vector3.ZERO
	enemy.begin_critical(step.victim_anim)
	_set_state(State.CRITICAL)
	if step.invulnerable:
		_iframes = maxf(_iframes, step.duration)
	if lethal:
		# Неуязвим всю анимацию и ещё немного после; камера ближе.
		_iframes = maxf(_iframes, step.duration + LETHAL_AFTER)
		var rig := _camera_rig()
		if rig:
			rig.zoom(step.camera_zoom if step.camera_zoom > 0.0 else LETHAL_ZOOM, LETHAL_ZOOM_TIME)
			_lethal_zoomed = true
	arms.swing(step)
	attack_step_started.emit(step, 0, weapon.combo.size())


## Три фазы: клинок входит → враг висит на клинке → рывок, урон, врага сбрасывают.
func _critical_state(delta: float) -> void:
	velocity.x = 0.0
	_apply_gravity(delta)
	var held := _step.release_at > _step.active_to
	if not _critical_pierced and _state_time >= _step.active_from:
		_critical_pierced = true
		_critical_spark(0.6 if held else 1.0)
		Sfx.play(&"critical_pierce", global_position)
		if held and is_instance_valid(_critical_target):
			_critical_target.impale(_step.victim_lift, _step.release_at - _step.active_to)
	if held and not _critical_holding and _state_time >= _step.active_to:
		_critical_holding = true
		var hold := _step.release_at - _step.active_to
		arms.tween_blade(_step.blade_hold, _step.grip_hold, hold, Tween.TRANS_SINE)
	var release := _step.release_at if held else _step.active_from
	if not _critical_done and _state_time >= release:
		_critical_done = true
		if held:
			arms.tween_blade(_step.blade_release, _step.grip_release, 0.14, Tween.TRANS_QUAD)
			_critical_spark(1.0)
			Sfx.play(&"critical_release", global_position)
		if is_instance_valid(_critical_target):
			_critical_target.last_weapon = weapon.type
			var damage := _critical_damage(_step)
			if _critical_lethal:
				# Решено, что убьёт, — убивает, даже если что-то подлечило врага за удар.
				damage = maxf(damage, _critical_target.health.current)
				_lethal_release()
			# Убитый добиванием даёт больше отзвуков (RoomManager.echo_reward).
			if damage >= _critical_target.health.current:
				_critical_target.finished_off = true
			_critical_target.apply_critical(damage, _step.victim_throw, global_position.x)
	if _state_time >= _step.duration:
		_set_state(State.MOVE)


## Миг рывка смертельного добивания (§6.1): фонтан крови вслед клинку, волна отбрасывает соседей
## и сбивает их замахи (боссов только толкает).
func _lethal_release() -> void:
	var target := _critical_target
	if target.can_bleed:
		var dir := _step.blood_dir if _step.blood_dir != Vector2.ZERO else LETHAL_BLOOD
		var at := target.global_position + Vector3(0.0, 1.1 + _step.victim_lift, 0.3)
		BloodFountain.spawn(get_parent(), at, Vector3(dir.x * facing, dir.y, 0.0))
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Dummy
		if enemy == null or enemy == target or not enemy.is_inside_tree():
			continue
		if enemy.global_position.distance_to(global_position) <= LETHAL_WAVE_RADIUS:
			enemy.shove(global_position.x, LETHAL_WAVE_PUSH, LETHAL_WAVE_STUN)


## Добивание кончилось или прервано: камера на место, кол убран, оружие снова видно.
func _end_finisher() -> void:
	if _lethal_zoomed:
		_lethal_zoomed = false
		var rig := _camera_rig()
		if rig:
			rig.zoom(1.0, LETHAL_ZOOM_TIME)
	if is_instance_valid(_stake_prop):
		_stake_prop.queue_free()
		_stake_prop = null
		if model and model.hand:
			PlayerArms.ghost(model.hand, false)
	_critical_lethal = false


func _camera_rig() -> CameraRig:
	return get_tree().get_first_node_in_group(&"camera_rig") as CameraRig


## Кол в правой руке вместо оружия (на время добивания вампира).
func _hold_stake() -> void:
	if model == null or model.hand == null:
		return
	PlayerArms.ghost(model.hand, true)
	_stake_prop = Node3D.new()
	_stake_prop.name = &"Stake"
	model.hand.get_parent().add_child(_stake_prop)
	_stake_prop.transform = model.hand.transform
	var silver := StandardMaterial3D.new()
	silver.albedo_color = Color(0.78, 0.8, 0.84)
	silver.metallic = 0.85
	silver.roughness = 0.3
	var shaft := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.004
	cone.bottom_radius = 0.028
	cone.height = 0.5
	cone.radial_segments = 6
	cone.material = silver
	shaft.mesh = cone
	shaft.position = Vector3(0.0, 0.18, 0.0)
	_stake_prop.add_child(shaft)


func _critical_spark(strength: float) -> void:
	HitStop.stop(_step.hitstop * strength)
	Events.camera_shake_requested.emit(0.45 * strength, 0.3)
	if is_instance_valid(_critical_target):
		var at := _critical_target.global_position + Vector3(0.0, 1.1 + _step.victim_lift, 0.3)
		HitSpark.spawn(get_parent(), at, Color(1.0, 0.45, 0.3), int(32 * strength))


# --- Оружие: мастерство и заряд ---------------------------------------------

## Взять оружие по id; пусто — руки пусты.
func equip(id: StringName) -> void:
	weapon = WeaponData.by_id(id) if id != &"" else null
	GameState.weapon_id = id
	GameState.own_weapon(id)
	arms.set_weapon(weapon)
	_refresh_shield()


## Сменить набор оружия: II в руку, I — в запас (§8.12). Набора II нет — ничего.
## Пока оружие в пути (SWAP_TIME), удара нет; ходить и прыгать можно.
func swap_sets() -> void:
	_swap_buffer = 0.0
	var other := GameState.second_weapon_id
	if other == &"" or other == GameState.weapon_id:
		return
	GameState.second_weapon_id = GameState.weapon_id
	equip(other)
	_swap_t = SWAP_TIME
	_attack_buffer = 0.0
	Sfx.play(&"weapon_drop", global_position, -10.0)


## Меню паузы: герой стоит, но живёт — падает, его бьют; на лестнице и стене держится.
func _menu_state(delta: float) -> void:
	if state in [State.LADDER, State.CLIMB]:
		velocity = Vector3.ZERO
		return
	if state == State.BLOCK:
		_set_state(State.MOVE)
	var accel := stats.friction if is_on_floor() else stats.air_drag
	velocity.x = move_toward(velocity.x, 0.0, accel * delta)
	_apply_gravity(delta)


func has_shield() -> bool:
	return GameState.worn_shield() != &""


## Щит надели или сняли в «Снаряжении».
func refresh_shield() -> void:
	_refresh_shield()


## Щит в руке: есть, оружие не двуручное, лук не натянут и в левой руке не фонарь.
func shield_in_hand() -> bool:
	return has_shield() and not (weapon and weapon.two_handed) and state != State.BOW and not lantern_out()


func has_lantern() -> bool:
	return GameState.item_count(LANTERN_ITEM) > 0


## Фонарь достан: светит — в руке или на поясе.
func lantern_out() -> bool:
	return has_lantern() and GameState.has_flag(LANTERN_OUT)


## Фонарь в левой руке: достан, рука свободна (не двуручное, не лестница, не уступ, не лук, не крюк).
func lantern_in_hand() -> bool:
	return lantern_out() and not (weapon and weapon.two_handed) and state not in LANTERN_BELT_STATES


## Достать фонарь (щит — за спину) или убрать его (щит — в руку).
func show_lantern(on: bool) -> void:
	GameState.set_flag(LANTERN_OUT, on and has_lantern())
	_refresh_shield()


func _on_item_found(id: StringName) -> void:
	# Найденный фонарь сразу в руке: дальше по катакомбам — с огнём.
	if id == LANTERN_ITEM:
		show_lantern(true)
	_refresh_shield()


## Щит в руке, выставлен в блоке или висит за спиной; фонарь — в руке, на поясе или убран.
func _refresh_shield() -> void:
	if arms == null:
		return
	if lantern and model:
		var at := HandLantern.At.NONE
		if lantern_out():
			at = HandLantern.At.HAND if lantern_in_hand() else HandLantern.At.BELT
		lantern.place(at, model.lantern_grip, model.belt_mount)
	if not has_shield():
		arms.place_shield(PlayerArms.ShieldAt.NONE)
	elif not shield_in_hand():
		arms.place_shield(PlayerArms.ShieldAt.BACK)
	elif state == State.BLOCK:
		arms.place_shield(PlayerArms.ShieldAt.GUARD)
	else:
		arms.place_shield(PlayerArms.ShieldAt.HAND)


## Молот ударил в пол: тряска, крошка и звук камня — и без попадания по врагу.
func _ground_impact() -> void:
	var at := global_position + Vector3(facing * (_step.hitbox_offset.x + 0.3), 0.1, 0.3)
	Events.camera_shake_requested.emit(0.4 if _step.heavy else 0.25, 0.25)
	Sfx.play(&"sword_block", at, 2.0 if _step.heavy else -2.0)
	HitSpark.spawn(get_parent(), at, Color(0.5, 0.48, 0.45), 24 if _step.heavy else 12)


## Лестница: вверх-вниз без гравитации. Наверху — подтягивается на этаж; прыжок — соскочил.
## «Вниз» с зажатым перекатом — съезд по стойкам. Отпустил перекат или «вниз», нажал «вверх» — тормозит
## и дальше переступает; чем бы ни кончился съезд, поза перетекает сама (LadderLimbs).
func _ladder_state(_delta: float) -> void:
	if in_menu:
		ladder_sliding = false
		_menu_state(_delta)
		return
	if ladder_over >= 0.0 and _over_up and ladder_over < LADDER_OVER_GRIP and _jump_buffer > 0.0:
		# Ещё не опёрся о край — прыжок отпускает лестницу, как и ниже по ней.
		ladder_over = -1.0
	if ladder_over >= 0.0:
		_ladder_over_step(_delta)
		return
	if ladder == null:
		_set_state(State.MOVE)
		return
	if ladder_mount >= 0.0:
		if _jump_buffer <= 0.0:
			_ladder_mount_step(_delta)
			return
		ladder_mount = -1.0
	var v := Input.get_axis("move_down", "move_up")
	var step := v * stats.mod(&"climb_speed", stats.ladder_speed) * ladder.hurry
	var above := global_position.y - ladder.global_position.y
	var wants_slide := v < 0.0 and Input.is_action_pressed("roll")
	if wants_slide and (ladder_sliding or above > LADDER_SLIDE_FROM):
		ladder_sliding = true
		velocity = Vector3(0.0, move_toward(minf(velocity.y, 0.0), -stats.ladder_slide_speed, LADDER_SLIDE_ACCEL * _delta), 0.0)
		if above <= LADDER_LET_GO:
			_drop_off_ladder(maxf(velocity.y, -LADDER_DROP_SPEED))
			return
	elif ladder_sliding:
		velocity = Vector3(0.0, move_toward(velocity.y, minf(step, 0.0), LADDER_SLIDE_BRAKE * _delta), 0.0)
		ladder_sliding = velocity.y < minf(step, 0.0) - 0.01
	else:
		velocity = Vector3(0.0, step, 0.0)
	global_position.x = move_toward(global_position.x, ladder.global_position.x, 6.0 * _delta)
	if ladder.side() != 0.0:
		facing = ladder.side()
	if _jump_buffer > 0.0:
		# Спрыгнул с любой высоты: зажатые «вверх» и «вниз» не хватают лестницу снова.
		_jump_buffer = 0.0
		_ladder_up_wait = true
		_ladder_let_go = true
		if above < LADDER_DROP_FROM and _input_x() == 0.0:
			_drop_off_ladder(0.0)
			return
		velocity = Vector3(_input_x() * stats.move_speed, stats.jump_velocity * 0.7, 0.0)
		_set_state(State.MOVE)
	elif above >= ladder.over_from() and v > 0.0:
		_start_ladder_over(ladder, true)
	elif v < 0.0 and is_on_floor():
		_set_state(State.MOVE)


## Наверху — перелезть через край (up), с этажа на лестницу — то же движение назад.
func _start_ladder_over(over: Ladder, up: bool) -> void:
	_over_ladder = over
	_over_up = up
	_over_edge = over.edge_x()
	ladder_sliding = false
	velocity = Vector3.ZERO
	var above := global_position.y - over.global_position.y - over.over_from()
	ladder_over = clampf(above / Ladder.OVER_RISE, 0.0, 1.0) * 0.5 if up else 1.0
	_over_slip = 0.0
	_over_slip = global_position.x - _over_point(ladder_over).x
	_set_state(State.LADDER)


## Путь героя через край. Те же кривые вычтены из клипа (once_clip.py, path), поэтому тело идёт ровно за ним.
func _over_point(p: float) -> Vector3:
	var dir := _over_ladder.exit_dir
	var foot := _over_ladder.global_position
	var low := foot.y + _over_ladder.over_from()
	var near := lerpf(foot.x, _over_edge - dir * Ladder.EDGE, smoothstep(0.0, 0.35, p))
	return Vector3(near + dir * LADDER_OVER_AHEAD * smoothstep(0.4, 0.95, p),
		lerpf(low, foot.y + _over_ladder.height + 0.02, smoothstep(0.0, 0.6, p)), 0.0)


func _ladder_over_step(delta: float) -> void:
	var was := ladder_over
	ladder = _over_ladder
	facing = ladder.exit_dir
	velocity = Vector3.ZERO
	ladder_over = clampf(was + (delta if _over_up else -delta) * ladder.hurry / LADDER_OVER_TIME, 0.0, 1.0)
	_over_slip = move_toward(_over_slip, 0.0, 4.0 * delta)
	global_position = _over_point(ladder_over) + Vector3(_over_slip, 0.0, 0.0)
	var hasty := ladder_over > LADDER_OVER_FREE and (_input_x() != 0.0 or _jump_buffer > 0.0 or _roll_buffer > 0.0)
	if _over_up and (ladder_over >= 1.0 or hasty):
		_ladder_up_wait = true
		if not ladder.overlaps_body(self):
			ladder = null
		_set_state(State.MOVE)
	elif not _over_up and ladder_over <= 0.0:
		ladder_over = -1.0


## Летит к перекладине: вверх к ней не тянется, а в прыжке хватается, только когда уже падает. true — повис.
func _catch_ladder(on_floor: bool, delta: float) -> bool:
	if ladder == null or on_floor or not (Input.is_action_pressed("move_up") or Input.is_action_pressed("move_down")):
		_catching = false
		return false
	velocity.x = 0.0
	global_position.x = move_toward(global_position.x, ladder.global_position.x, 5.0 * delta)
	if velocity.y > 0.0:
		return false
	# Повиснув, просаживается и подтягивается к своей ступени: ловится чуть ниже неё.
	var sag := Ladder.HANG * (1.0 - _mount_rise(LADDER_CATCH_AT))
	var rung := ladder.hang_below(global_position.y + sag)
	if is_inf(rung) or global_position.y + sag + velocity.y * delta > rung:
		return false
	_catching = false
	_start_ladder_mount(rung - Ladder.HANG, LADDER_CATCH_AT, false)
	return true


## low — высота ног, с которой клип начинается (у пола — пол), from — с какой доли клипа.
func _start_ladder_mount(low: float, from: float, calm: bool) -> void:
	_set_state(State.LADDER)
	ladder_mount = from
	ladder_mount_calm = calm
	ladder_mount_other = posmod(roundi((low - ladder.global_position.y) / Ladder.RUNG), 2) == 1
	_mount_low = low
	velocity = Vector3.ZERO
	global_position.y = low + Ladder.HANG * _mount_rise(from)


## Подъём героя по доле клипа; та же кривая вычтена из клипа (once_clip.py, rise).
func _mount_rise(p: float) -> float:
	return smoothstep(0.25, 1.0, p)


func _ladder_mount_step(delta: float) -> void:
	if ladder.side() != 0.0:
		facing = ladder.side()
	ladder_mount += delta * ladder.hurry / (LADDER_CALM_TIME if ladder_mount_calm else LADDER_MOUNT_TIME)
	global_position.x = move_toward(global_position.x, ladder.global_position.x, 6.0 * delta)
	# Скоростью, а не местом: стоящего без скорости move_and_slide прижимает обратно к полу.
	var to := _mount_low + Ladder.HANG * _mount_rise(minf(ladder_mount, 1.0))
	velocity = Vector3(0.0, maxf(to - global_position.y, 0.0) / delta, 0.0)
	if ladder_mount >= 1.0:
		ladder_mount = -1.0


## Отпустил лестницу у пола: спрыгивает на месте, спиной от неё.
func _drop_off_ladder(fall: float) -> void:
	_ladder_let_go = true
	_ladder_up_wait = true
	_drop_side = -ladder.side()
	velocity = Vector3(_drop_side * LADDER_HOP, fall, 0.0)
	_set_state(State.MOVE)
	ladder_drop = LADDER_LAND_TIME


func _ladder_drop_step(x: float, on_floor: bool, delta: float) -> void:
	if x != 0.0 or Input.is_action_pressed("move_up") and on_floor:
		ladder_drop = 0.0
	elif on_floor:
		velocity.x = 0.0
		ladder_drop = maxf(ladder_drop - delta, 0.0)
	else:
		velocity.x = _drop_side * LADDER_HOP


## Лестница, на верху которой стоит герой: её проём рядом, верх — у ног.
func _ladder_below() -> Ladder:
	for node in get_tree().get_nodes_in_group(&"ladder"):
		var each := node as Ladder
		if absf(each.top_y() - global_position.y) > 0.35:
			continue
		# Сойдя наверху, герой стоит в LADDER_OVER_AHEAD за краем: оттуда «вниз» тоже ведёт на лестницу.
		var along := (global_position.x - each.global_position.x) * each.exit_dir
		var end := (each.edge_x() - each.global_position.x) * each.exit_dir - Ladder.EDGE + LADDER_OVER_AHEAD
		if along > -LADDER_TOP_REACH and along < end + 0.3 and each.is_open():
			return each
	return null


func _mastery_step() -> int:
	return GameState.mastery_step(weapon.type) if weapon else 0


## Щит парирует сразу (§6.2). Без него — только оружие, которым герой овладел до первой
## ступени; до этого — блок.
func can_parry() -> bool:
	return shield_in_hand() or _mastery_step() >= WeaponData.STEP_PARRY


func _series() -> Array[AttackStep]:
	return weapon.combo_at(_mastery_step())


## Урон клинка: возраст и грани (PlayerStats), характеристики по скалированию оружия
## и закалённое стекло в нём.
func _blade_damage() -> float:
	if weapon == null:
		return stats.sword_damage
	return weapon_damage(weapon, GameState.glass_level(weapon.id))


## Урон оружия с таким шагом закалки и набранными очками (extra): для меню «было → станет».
func weapon_damage(of: WeaponData, glass_level: int, extra := {}) -> float:
	var glass := 1.0 + glass_level * GameState.GLASS_DAMAGE_STEP
	return stats.sword_damage * (1.0 + stats.attribute_bonus(of.scaling, extra)) * of.damage_mult * glass


## Эффекты на герое: id → сколько источников держат его (две лужи грязи — один эффект).
var effects := {}


func add_effect(id: StringName) -> void:
	effects[id] = effects.get(id, 0) + 1
	if effects[id] == 1:
		effects_changed.emit()


func remove_effect(id: StringName) -> void:
	if not effects.has(id):
		return
	effects[id] -= 1
	if effects[id] <= 0:
		effects.erase(id)
		effects_changed.emit()


func has_effect(id: StringName) -> bool:
	return effects.has(id)


## Вес снаряжения: оружие обоих наборов, щит и лук (§8.6).
func equip_weight() -> float:
	var total := 0.0
	for id: StringName in [GameState.weapon_id, GameState.second_weapon_id]:
		if id != &"":
			total += WeaponData.by_id(id).weight
	if has_shield():
		total += SHIELD_WEIGHT
	if GameState.has_flag(&"has_bow"):
		total += BOW_WEIGHT
	return total


## Кровотечение удара: только у мастера, сильнее удар — больше.
func _bleed_of(power: float) -> float:
	if weapon == null or _mastery_step() < WeaponData.STEP_SPECIAL:
		return 0.0
	return weapon.bleed_buildup * power * stats.bleed_mult


func _start_charge() -> void:
	_charge_ready = false
	_set_state(State.CHARGE)
	arms.charge_pose()


## Заряд: герой идёт шагом, клинок отведён. Полный — вспышка; отпустил полный — заряженный удар,
## раньше — просто опустил клинок.
func _charge_state(delta: float) -> void:
	var x := _input_x()
	if x != 0.0:
		facing = signf(x)
	var accel := stats.acceleration if is_on_floor() else stats.air_acceleration
	velocity.x = move_toward(velocity.x, x * stats.move_speed * stats.charge_move_mult, accel * delta)
	_apply_gravity(delta)
	if not _charge_ready and _state_time >= stats.charge_time:
		_charge_ready = true
		body.flash(Color(1.0, 0.85, 0.5))
		Sfx.play(&"glass_glint", global_position, -8.0)
	if _roll_buffer > 0.0 and is_on_floor():
		_start_roll()
	elif not Input.is_action_pressed("attack"):
		if _charge_ready and stamina > 0.0:
			_begin_attack(weapon.charged, 0)
		else:
			_set_state(State.MOVE)


# --- Зелье ------------------------------------------------------------------

## Глоток зелья: глоток тратится сразу, лечит в момент глотка (flask_sip_at). Ударили раньше —
## зелье пролито, как в Souls. Пока пьёт — идёт шагом, оружие опущено.
func _start_drink() -> void:
	_heal_buffer = 0.0
	if flasks <= 0:
		return
	flasks -= 1
	flasks_changed.emit(flasks, max_flasks())
	_sipped = false
	_set_state(State.DRINK)


func _drink_state(delta: float) -> void:
	var x := _input_x()
	if x != 0.0:
		facing = signf(x)
	var accel := stats.acceleration if is_on_floor() else stats.air_acceleration
	velocity.x = move_toward(velocity.x, x * stats.move_speed * stats.flask_move_mult, accel * delta)
	_apply_gravity(delta)
	if not _sipped and _state_time >= stats.flask_drink_time * stats.flask_sip_at:
		_sipped = true
		var potency := stats.flask_heal + FLASK_POTENCY_STEP * GameState.item_count(&"flask_potency")
		health.heal(stats.max_health * stats.mod(&"flask_heal", potency) * climate_mult(CLIMATE_HEAT, HEAT_FLASK_HEAL))
		body.flash(Color(0.45, 1.0, 0.6))
		HitSpark.spawn(get_parent(), global_position + Vector3(0.0, 1.2, 0.3), Color(0.5, 1.0, 0.65), 14)
	if _state_time >= stats.flask_drink_time:
		_set_state(State.MOVE)


# --- Броски расходников ----------------------------------------------------

## Ячейка крестовины нажата: в ней расходник и он ещё есть — бросок. Пустая или кончилась — ничего.
func _start_throw() -> void:
	_quick_buffer = 0.0
	var id := GameState.quick_item(_quick_slot)
	var item := ConsumableData.by_id(id)
	if item == null or GameState.item_count(id) <= 0:
		return
	if stamina <= 0.0:
		stamina_short.emit()
		return
	_throw_item = item
	_thrown = false
	throw_charge = 0.0
	_charge_done = item.charge_speed_mult <= 1.0
	# Геймпад: заряд набран, пока держали курок, — бросок сразу с ним.
	if _preset_charge > 0.0 and not _charge_done:
		throw_charge = _preset_charge
		_charge_done = true
	_preset_charge = 0.0
	_set_state(State.THROW)
	# Заглушка в руке: отведена за плечо и идёт вперёд до выпуска.
	_throw_hand = Thrown.make_look(item)
	visual.add_child(_throw_hand)
	_throw_hand.position = Vector3(-0.25, 1.6, 0.25)


## Держит ли герой кнопку броска (G). С геймпада заряд приходит готовым — _preset_charge.
func _quick_held(_slot: int) -> bool:
	return Input.is_action_pressed("quick_use")


## Замах и выпуск: на ходу медленнее, в воздухе — по инерции. После выпуска кувырок отменяет бросок.
func _throw_state(delta: float) -> void:
	var x := _input_x()
	var accel := stats.acceleration if is_on_floor() else stats.air_acceleration
	velocity.x = move_toward(velocity.x, x * stats.move_speed * THROW_MOVE_MULT, accel * delta)
	_apply_gravity(delta)
	var item := _throw_item
	if not _thrown:
		# Рука сначала почти стоит за плечом, потом резко идёт вперёд. Держит ячейку в момент
		# «взвода» — замирает и отводится дальше, пока не отпустит или заряд не станет полным.
		var cock := item.release_at * 0.55
		if not _charge_done and _state_time >= cock:
			if _quick_held(_quick_slot) and throw_charge < 1.0:
				throw_charge = minf(throw_charge + delta / THROW_CHARGE_TIME, 1.0)
				_state_time = cock
			else:
				_charge_done = true
		var k := pow(clampf(_state_time / item.release_at, 0.0, 1.0), 2.5)
		if is_instance_valid(_throw_hand):
			var back := Vector3(-0.3, 0.12, 0.0) * throw_charge * (1.0 if not _charge_done else 1.0 - k)
			_throw_hand.position = Vector3(-0.25, 1.6, 0.25).lerp(Vector3(0.5, 1.4, 0.25), k) + back
			_throw_hand.rotation.z = lerpf(1.2 + 0.5 * throw_charge, -0.3, k)
		if _state_time >= item.release_at:
			_release_throw(item)
	elif _roll_buffer > 0.0 and is_on_floor() and not roll_cooling():
		_start_roll()
		return
	if _state_time >= item.duration:
		_set_state(State.MOVE)


func _release_throw(item: ConsumableData) -> void:
	_thrown = true
	if is_instance_valid(_throw_hand):
		_throw_hand.queue_free()
		_throw_hand = null
	# Предмет тратится на выпуске: сбили на замахе — нож остался.
	if not GameState.take_item(item.id):
		return
	# «Вверх» — круче; на геймпаде верх крестовины выбирает ячейку, а не угол.
	var up := Input.is_action_pressed("move_up") and not Input.is_action_pressed("quick_hold")
	var angle := deg_to_rad(item.angle + (THROW_UP_ANGLE if up else 0.0))
	var dir := Vector3(cos(angle) * facing, sin(angle), 0.0)
	var at := global_position + Vector3(0.0, THROW_HEIGHT, 0.0) + Vector3(facing * THROW_REACH, 0.0, 0.0)
	var speed := item.speed * lerpf(1.0, item.charge_speed_mult, throw_charge)
	var thrown := Thrown.spawn(get_parent(), at, dir * speed, item, stats.throw_damage_mult)
	_spend_stamina(item.stamina_cost)
	Sfx.play(&"sword_swing", at, -6.0)
	item_thrown.emit(thrown)


# --- Стеклянная магия (§6.2) -----------------------------------------------

## Заклинание из активной ячейки, если его можно сотворить; не хватает маны — HUD мигает,
## а посох бьёт своими ударами.
func _ready_spell() -> SpellData:
	var spell := SpellData.by_id(GameState.current_spell(stats.spell_slots))
	if spell == null:
		return null
	if mana < spell.mana_cost:
		mana_short.emit()
		return null
	return spell


func _start_cast(spell: SpellData) -> void:
	_attack_buffer = 0.0
	_cast_spell = spell
	_cast_done = false
	_set_state(State.CAST)


## Посох поднят — заклинание срабатывает на cast_time; после этого кувырок отменяет каст.
func _cast_state(delta: float) -> void:
	var x := _input_x()
	var accel := stats.acceleration if is_on_floor() else stats.air_acceleration
	velocity.x = move_toward(velocity.x, x * stats.move_speed * _cast_spell.move_mult, accel * delta)
	_apply_gravity(delta)
	if not _cast_done and _state_time >= _cast_spell.cast_time:
		_release_cast(_cast_spell)
	elif _cast_done and _roll_buffer > 0.0 and is_on_floor() and not roll_cooling():
		_start_roll()
		return
	if _state_time >= _cast_spell.duration:
		_set_state(State.MOVE)


## Мана тратится в момент заклинания: сбили на замахе — мана осталась.
func _release_cast(spell: SpellData) -> void:
	_cast_done = true
	if mana < spell.mana_cost:
		mana_short.emit()
		return
	mana -= spell.mana_cost
	_mana_delay = stats.mana_regen_delay
	mana_changed.emit(mana, stats.max_mana)
	var effect: Node3D = null
	match spell.effect:
		SpellData.Effect.GLINT:
			effect = GlintFlash.flash(get_parent(), spell_tip(), facing, spell, stats.spell_damage_mult)
	spell_cast.emit(spell, effect)


## Навершие посоха — откуда идёт заклинание: кисть модели и вперёд по древку.
func spell_tip() -> Vector3:
	var hand := model.hand.global_position if model and model.hand else global_position + Vector3(0.0, 1.2, 0.0)
	return Vector3(hand.x + facing * 0.45, hand.y + 0.45, 0.0)


func _regen_mana(delta: float) -> void:
	if _mana_delay > 0.0:
		_mana_delay -= delta
		return
	var top := stats.max_mana
	if mana < top and stats.mana_regen > 0.0:
		mana = minf(mana + stats.mana_regen * delta, top)
		mana_changed.emit(mana, top)


# --- Лук --------------------------------------------------------------------

func _start_draw() -> void:
	_shoot_buffer = 0.0
	if stamina <= 0.0 or not GameState.has_flag(&"has_bow"):
		return
	_draw_t = 0.0
	_set_state(State.BOW)
	arms.show_bow(true)
	_draw_sound = Sfx.play(&"bow_draw", global_position)
	if _draw_sound:
		_draw_sound.pitch_scale *= clampf(BOW_DRAW_SOUND_TIME / _bow_draw_time(), 0.8, 1.25)


## Натяжение: держим кнопку — лук натягивается, герой идёт медленно. Отпустили — выстрел.
## Мышью лук смотрит на курсор, правым стиком — куда наклонён стик (отпустил — направление
## остаётся); герой разворачивается к цели и может пятиться. Кнопками — прямо, вверх или вниз.
func _bow_state(delta: float) -> void:
	_draw_t = minf(_draw_t + delta / _bow_draw_time(), 1.0)
	var x := _input_x()
	var stick := Input.get_vector("aim_left", "aim_right", "aim_down", "aim_up")
	if stick != Vector2.ZERO:
		aim_source = Aim.STICK
		_stick_dir = stick.normalized()
	if aim_source == Aim.MOUSE:
		_mouse_aim_point()
	elif aim_source == Aim.BUTTONS and x != 0.0:
		facing = signf(x)
	var accel := stats.acceleration if is_on_floor() else stats.air_acceleration
	velocity.x = move_toward(velocity.x, x * stats.move_speed * stats.bow_move_mult, accel * delta)
	_apply_gravity(delta)
	arms.draw_bow(_draw_t, _aim_angle())
	if _roll_buffer > 0.0 and is_on_floor():
		_start_roll()
	elif not Input.is_action_pressed("shoot"):
		_fire()


func _fire() -> void:
	var angle := _aim_angle()
	var dir := Vector3(cos(angle) * facing, sin(angle), 0.0)
	var speed := lerpf(stats.bow_speed_min, stats.bow_speed_max, _draw_t)
	var damage := lerpf(stats.bow_damage_min, stats.bow_damage_max, _draw_t) * stats.bow_damage_mult * GameState.bow_damage_mult()
	var poise_dmg := lerpf(stats.bow_poise_min, stats.bow_poise_max, _draw_t)
	# Особые стрелы активного гнезда тратятся на выпуске; кончились — летит обычная.
	var kind := ArrowData.by_id(GameState.current_arrow())
	if kind and GameState.take_item(kind.id):
		damage *= kind.damage_mult
	else:
		kind = null
	# Стрела вылетает из лука — по линии прицела от плеча.
	var at := global_position + Vector3(0.0, BOW_HEIGHT, 0.0) + dir * BOW_REACH
	var arrow := Arrow.spawn(get_parent(), at, dir * speed, damage, poise_dmg, kind)
	Sfx.play(&"bow_release", at)
	_spend_stamina(stats.bow_cost)
	_set_state(State.MOVE)
	arrow_fired.emit(arrow)


## Прицел — угол от горизонтали вперёд по взгляду: −90° — вниз, +90° — вверх.
## Мышью — на курсор, стиком — по стику; кнопками — прямо, с «вверх» круто вверх,
## с «вниз» в воздухе вниз.
func _aim_angle() -> float:
	if aim_source == Aim.MOUSE:
		return aim_toward(_aim_point)
	if aim_source == Aim.STICK:
		var origin := global_position + Vector3(0.0, BOW_HEIGHT, 0.0)
		return aim_toward(origin + Vector3(_stick_dir.x, _stick_dir.y, 0.0))
	if Input.is_action_pressed("move_up"):
		return deg_to_rad(stats.aim_up_angle)
	if Input.is_action_pressed("move_down") and not is_on_floor():
		return -deg_to_rad(stats.aim_down_angle)
	return 0.0


## Повернуться к точке мира и вернуть угол прицела на неё (от лука на высоте плеча).
## Курсор почти над головой или под ногами — взгляд не дёргается туда-сюда.
func aim_toward(point: Vector3) -> float:
	var d := point - (global_position + Vector3(0.0, BOW_HEIGHT, 0.0))
	if absf(d.x) > 0.15:
		facing = signf(d.x)
	return atan2(d.y, maxf(absf(d.x), 0.001))


## Куда смотрит курсор в плоскости боя (z = 0): луч камеры через указатель.
func _mouse_aim_point() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var mouse := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mouse)
	var normal := camera.project_ray_normal(mouse)
	if absf(normal.z) < 0.001:
		return
	_aim_point = from + normal * (-from.z / normal.z)


## Мышь двинулась — целимся ею; нажали «вверх»/«вниз» с клавиатуры или крестовины — по-старому.
## Стик включается сам в _bow_state, когда его наклоняют.
func _unhandled_input(event: InputEvent) -> void:
	var pad := event as InputEventJoypadButton
	if pad and pad.pressed and QUICK_PAD.has(pad.button_index) and Input.is_action_pressed("quick_hold") \
			and state != State.DEAD and not frozen:
		_select_quick(QUICK_PAD[pad.button_index])
		_pad_picked = true
		return
	if event is InputEventMouseMotion:
		aim_source = Aim.MOUSE
	elif event.is_action_pressed("move_up") or event.is_action_pressed("move_down"):
		aim_source = Aim.BUTTONS


func set_peg(peg: ArrowPeg) -> void:
	_peg = peg


func clear_peg(peg: ArrowPeg) -> void:
	if _peg == peg:
		_peg = null


## Прыжок от воткнутой стрелы: вверх и от стены. Колышек ломается — только один раз.
func _peg_jump() -> void:
	_jump_buffer = 0.0
	_slide_jump = 0.0
	velocity = Vector3(_peg.normal.x * stats.wall_jump_push, stats.jump_velocity, 0.0)
	if _peg.normal.x != 0.0:
		facing = signf(_peg.normal.x)
	_input_lock = 0.15
	_peg.break_off()
	Sfx.play(&"player_jump", global_position)
	Sfx.play(&"player_jump_voice", global_position)
	_peg = null


# --- Стекло -----------------------------------------------------------------

func _after_move() -> void:
	_floor_glass = null
	_floor_glass_normal = _probe_glass_floor() if is_on_floor() else Vector3.ZERO
	# Сбежали с края прямо на скат — садимся на него, а не перелетаем (иначе рывок на стыке).
	# Окно — то же coyote time: пока капсула сходит с угла уступа, проба вниз упирается в угол.
	if state == State.MOVE and _coyote > 0.0 and not is_on_floor() and velocity.y <= 0.0:
		_snap_onto_slope()
	if state == State.MOVE and _floor_glass_normal != Vector3.ZERO:
		_slide_speed = velocity.dot(_slope_down(_floor_glass_normal))
		_set_state(State.SLIDE)
	elif state == State.SLIDE and _floor_glass_normal == Vector3.ZERO:
		# Сошли со стекла: скорость остаётся — импульс уходит в бег или полёт.
		velocity = _slide_dir * _slide_speed
		_set_state(State.MOVE)


## Упёрлись во врага на скате — скорость не копится, пока стоим.
func _limit_blocked_slide() -> void:
	var on_slope := _floor_glass_normal != Vector3.ZERO
	if not (state == State.SLIDE or (state == State.ATTACK and on_slope)):
		return
	var real := get_real_velocity().dot(_slide_dir)
	if real < _slide_speed * 0.5:
		_slide_speed = maxf(real, 0.0)


## Тела сталкиваются, но на врагах не стоят: с головы врага соскальзываем в сторону.
func _check_enemy_head() -> void:
	_head_slide = 0.0
	if not is_on_floor():
		return
	# Пробный сдвиг вниз: прилипание к опоре не всегда оставляет slide-коллизии.
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, Vector3(0.0, -0.1, 0.0), hit):
		return
	var enemy := hit.get_collider() as Dummy
	if enemy and hit.get_normal().y > 0.5:
		# Почти по центру — соскальзываем туда, куда смотрим (через врага, а не назад).
		var offset := global_position.x - enemy.global_position.x
		_head_slide = signf(offset) if absf(offset) > 0.25 else facing


func _slope_down(normal: Vector3) -> Vector3:
	var down := Vector3(normal.y, -normal.x, 0.0).normalized()
	return -down if down.y > 0.0 else down


func _wants_climb(x: float, on_floor: bool) -> bool:
	var up := Input.is_action_pressed("move_up")
	if not up and (on_floor or x == 0.0):
		return false
	var dir := signf(x) if x != 0.0 else facing
	var wall := _probe_glass_wall(dir)
	if wall == Vector3.ZERO:
		return false
	facing = dir
	return true


func _snap_onto_slope() -> void:
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, Vector3(0.0, -0.7, 0.0), hit):
		return
	var collider := hit.get_collider() as Node
	if collider and collider.is_in_group("glass_slide") and hit.get_normal().y > 0.3:
		global_position += hit.get_travel()
		_floor_glass = collider as GlassSurface
		_floor_glass_normal = hit.get_normal()


## Нормаль наклонного стекла под ногами или ZERO. Проверяем пробным сдвигом вниз:
## прилипание к полу не всегда оставляет slide-коллизии.
func _probe_glass_floor() -> Vector3:
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, Vector3(0.0, -0.2, 0.0), hit):
		return Vector3.ZERO
	var collider := hit.get_collider() as Node
	if collider and collider.is_in_group("glass_slide") and hit.get_normal().y > 0.3:
		_floor_glass = collider as GlassSurface
		return hit.get_normal()
	return Vector3.ZERO


## Нормаль стеклянной стены сбоку от игрока или ZERO, если стены нет.
func _probe_glass_wall(dir: float) -> Vector3:
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, Vector3(dir * 0.12, 0.0, 0.0), hit):
		return Vector3.ZERO
	var collider := hit.get_collider() as Node
	if collider and collider.is_in_group("glass_climb") and absf(hit.get_normal().y) < 0.3:
		return hit.get_normal()
	return Vector3.ZERO


# --- Бой --------------------------------------------------------------------

func _on_hit_landed(hurtbox_hit: Hurtbox) -> void:
	_combat_t = 0.0
	var hitbox := sword_hitbox if state == State.ATTACK else plunge_hitbox
	var stop := _step.hitstop if state == State.ATTACK and _step else 0.1
	HitStop.stop(maxf(stop, 0.1) if hitbox.heavy else stop)
	if hitbox.heavy:
		Events.camera_shake_requested.emit(0.25, 0.18)
	var at := hurtbox_hit.global_position + Vector3(0.0, 1.0, 0.3)
	HitSpark.spawn(get_parent(), at, Color(1.0, 0.85, 0.6))
	# Стекло звучит само (GlassSurface), здесь — только удар по врагу; звук задаёт стадия.
	if hurtbox_hit.owner is Dummy:
		Sfx.play(_step.hit_sound if state == State.ATTACK and _step else &"sword_hit", at)
		# Оружие с эффектом (факел поджигает, WeaponData.hit_status); сопротивление — у врага (Statuses.resist).
		if weapon and weapon.hit_status != &"" and state == State.ATTACK:
			(hurtbox_hit.owner as Dummy).statuses.apply(weapon.hit_status, weapon.hit_status_time)


func _on_hurt(hitbox: Hitbox) -> void:
	if state == State.DEAD:
		return
	# Блок и парирование работают только против ударов врагов спереди.
	var attacker := hitbox.owner as Dummy
	if attacker and state not in [State.ROLL, State.GUARD_BROKEN, State.CRITICAL, State.HURT]:
		var from_front := signf(attacker.global_position.x - global_position.x) == facing
		if from_front and _parry_t > 0.0 and attacker.on_parried():
			_on_parry(attacker)
			return
		if from_front and state == State.BLOCK:
			_on_block(hitbox)
			return
	health.take_damage(hitbox.damage, hitbox.non_lethal)
	_combat_t = 0.0
	if hitbox.wound_chance > 0.0 and randf() < hitbox.wound_chance:
		start_wound(hitbox.wound_total, hitbox.wound_time, hitbox.non_lethal)
	body.flash(Color(1.0, 0.25, 0.2))
	Sfx.play(&"player_hurt", global_position)
	Events.camera_shake_requested.emit(0.3, 0.2)
	if health.is_dead():
		return
	# Стойкость (§8.6): удар слабее порога ранит, но не сбивает; тяжёлый сбивает всегда.
	if not hitbox.heavy and hitbox.poise_damage < stats.poise:
		_iframes = POISE_IFRAMES
		return
	HitStop.stop(0.07)
	var dir := hitbox.knockback_direction(self)
	velocity = Vector3(dir.x * hitbox.knockback, 5.0, 0.0)
	_iframes = stats.hurt_iframes
	_set_state(State.HURT)


func _bow_draw_time() -> float:
	return stats.mod(&"bow_draw_time", stats.bow_draw_time) * GameState.bow_draw_mult()


## Стоит ли герой на ловушке (шипы и т. п. в группе "hazard").
func _on_hazard() -> bool:
	for node in get_tree().get_nodes_in_group("hazard"):
		if node.has_method("covers") and node.covers(global_position):
			return true
	return false


## Рана кровоточит: здоровье капает wound_time секунд. Новая рана не складывается, а продлевает.
func start_wound(total: float, time: float, soft := false) -> void:
	if time <= 0.0 or is_dead():
		return
	_wound_rate = maxf(_wound_rate if wound_t > 0.0 else 0.0, total / time)
	wound_t = maxf(wound_t, time)
	_wound_soft = soft
	body.flash(Color(0.75, 0.05, 0.05))
	HitSpark.spawn(get_parent(), global_position + Vector3(0.0, 1.1, 0.3), Color(0.6, 0.02, 0.02), 14)


func _tick_wound(delta: float) -> void:
	if wound_t <= 0.0:
		return
	if is_dead():
		wound_t = 0.0
		return
	wound_t -= delta
	health.take_damage(_wound_rate * delta, _wound_soft)
	_wound_drip -= delta
	if _wound_drip <= 0.0:
		_wound_drip = 0.3
		HitSpark.spawn(get_parent(), global_position + Vector3(randf_range(-0.2, 0.2), 0.9, 0.3), Color(0.55, 0.02, 0.02), 4)


func _on_parry(attacker: Dummy) -> void:
	_parry_t = 0.0
	model.parry_hit(shield_in_hand())
	Sfx.play(&"sword_parry", global_position + Vector3(facing * 0.6, 1.2, 0.0))
	HitStop.stop(0.12)
	Events.camera_shake_requested.emit(0.3, 0.2)
	var at := (global_position + attacker.global_position) * 0.5 + Vector3(0.0, 1.2, 0.3)
	HitSpark.spawn(get_parent(), at, Color(1.0, 0.95, 0.6), 26)


## Удар принят на блок: урона нет, но он стоит выносливости. Не хватило — блок пробит.
func _on_block(hitbox: Hitbox) -> void:
	var cost := hitbox.damage * stats.block_stamina_mult * (SHIELD_BLOCK_MULT if shield_in_hand() else 1.0)
	var at := global_position + Vector3(facing * 0.6, 1.2, 0.3)
	# Пробитый блок звенит громче: клинок отбит.
	Sfx.play(&"sword_block", at, 0.0 if stamina >= cost else 4.0)
	if stamina >= cost:
		_spend_stamina(cost)
		if _mastery_step() >= WeaponData.STEP_COUNTER:
			_counter_t = stats.counter_window
		velocity.x = -facing * 3.0
		HitStop.stop(0.05)
		body.flash(Color(0.6, 0.8, 1.0))
		HitSpark.spawn(get_parent(), at, Color(0.8, 0.9, 1.0), 12)
	else:
		_spend_stamina(stamina)
		velocity.x = -facing * 4.0
		Events.camera_shake_requested.emit(0.3, 0.2)
		HitSpark.spawn(get_parent(), at, Color(1.0, 0.6, 0.3), 18)
		_set_state(State.GUARD_BROKEN)


func _on_died() -> void:
	death_weapon = held_weapon()
	_set_state(State.DEAD)
	_death_landed = false
	_death_dir = body.fall_direction(self, facing)
	Sfx.play(&"player_knee", global_position)
	died.emit()
	Events.player_died.emit()


## Возрождение у осколка: полное здоровье и выносливость, короткая неуязвимость.
## Сбит с ног и лежит: сцена ведёт героя сама, ввода нет.
## Сцена берёт героя: замер на земле; lie — ещё и лежит.
func knock_down(lie := true, sit := false) -> void:
	_set_state(State.MOVE)
	velocity = Vector3.ZERO
	global_position.y = last_ground.y if not is_on_floor() else global_position.y
	frozen = true
	lying = lie and not sit
	sitting = sit


func stand_up() -> void:
	lying = false
	sitting = false
	frozen = false


## guard — короткая неуязвимость с миганием (после смерти); отдых у осколка — без неё.
func respawn(at: Vector3, guard := true) -> void:
	wound_t = 0.0
	teleport(at)
	restore()
	_iframes = 1.0 if guard else 0.0
	body_mesh.rotation = Vector3.ZERO
	arms.restore_weapon()
	_set_state(State.MOVE)


func teleport(at: Vector3) -> void:
	# Перенесли посреди входа или схода — лестница не тянет обратно.
	if state == State.LADDER:
		_set_state(State.MOVE)
	_catching = false
	global_position = Vector3(at.x, at.y, 0.0)
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	_peg = null
	_reach.prune()
	_jump_buffer = 0.0
	_attack_buffer = 0.0
	_roll_buffer = 0.0
	_airborne = false
	_air_top = global_position.y
	last_ground = global_position
	safe_ground = global_position


## Высота падения: от верхней точки полёта до пола. Лазание, скольжение по скату и вис
## на краю полёт прерывают — с них высота считается заново.
func _track_fall() -> void:
	if state == State.DEAD:
		_airborne = false
		return
	var y := global_position.y
	var grounded := is_on_floor()
	if grounded:
		_ladder_let_go = false
	if grounded or state in [State.CLIMB, State.SLIDE, State.LEDGE_HANG, State.LEDGE_CLIMB, State.LADDER]:
		if _airborne and grounded:
			_land_from(_air_top - y)
		if grounded:
			last_ground = global_position
			if not _on_hazard():
				safe_ground = global_position
		_airborne = false
		_air_top = y
	else:
		_airborne = true
		_air_top = maxf(_air_top, y)


## Урон от падения с высоты drop (м): кувырок и неуязвимость не спасают.
func _land_from(drop: float) -> void:
	if drop <= stats.fall_safe_height:
		return
	var t := (drop - stats.fall_safe_height) / maxf(stats.fall_lethal_height - stats.fall_safe_height, 0.01)
	Sfx.play(&"player_fall_hurt", global_position)
	body.flash(Color(1.0, 0.25, 0.2))
	Events.camera_shake_requested.emit(lerpf(0.2, 0.7, minf(t, 1.0)), 0.25)
	health.take_damage(stats.max_health * pow(t, stats.fall_damage_power) if t < 1.0 else INF)


func restore() -> void:
	statuses.clear()
	wound_t = 0.0
	health.heal_full()
	stamina = stats.max_stamina
	stamina_changed.emit(stamina, stats.max_stamina)
	mana = stats.max_mana
	mana_changed.emit(mana, stats.max_mana)
	flasks = max_flasks()
	flasks_changed.emit(flasks, max_flasks())


func is_dead() -> bool:
	return state == State.DEAD


## Копия облика для отзвука героя и отражения: фигура и оружие (лук — в руке, меч — в покое),
## без хитбоксов; лицо — только у отражения. Материал задаёт тот, кто просит копию.
func make_silhouette(weapon: StringName, keep_face := false) -> Node3D:
	var copy := ($Visual as Node3D).duplicate() as Node3D
	copy.transform = Transform3D.IDENTITY
	for node in copy.find_children("*", "Area3D", true, false):
		node.free()
	var face := copy.find_child("Face", true, false)
	if face and not keep_face:
		face.free()
	var bow := copy.find_child("Bow", true, false) as Node3D
	var sword := copy.find_child(arms.sword_pivot.name, true, false) as Node3D
	if bow:
		bow.visible = weapon == &"bow"
	if sword:
		sword.visible = weapon == &"sword"
	var grip := copy.find_child("Grip", true, false) as Node3D
	if grip:
		grip.visible = weapon == &"sword"
	return copy


## С каким оружием в руках герой сейчас: для отзвука героя и отражения.
func held_weapon() -> StringName:
	if state == State.BOW:
		return &"bow"
	return &"sword" if weapon else &""


# --- Взаимодействие ---------------------------------------------------------

func add_interactable(target: Interactable) -> void:
	_reach.add(target)


func remove_interactable(target: Interactable) -> void:
	_reach.remove(target)


func _try_interact() -> void:
	if state != State.MOVE or not is_on_floor():
		return
	# Это нажатие — «ОК» окна находки: соседний предмет им не берём.
	if ItemPopup.takes_interact():
		return
	var target := _reach.current(global_position)
	if target:
		_reach.forget()
		target.interact(self)


# --- Визуал -----------------------------------------------------------------

func _update_visual(delta: float) -> void:
	body_turn.update(facing, 0.0 if state in SNAP_STATES else BodyTurn.hero_time, delta)
	model.update(self)
	if lying:
		body_mesh.rotation = Vector3(0.0, 0.0, PI * 0.5)
		body_mesh.position = Vector3(0.0, 0.72, 0.0)
		return
	if sitting:
		body_mesh.rotation = Vector3.ZERO
		body_mesh.scale = Vector3(1.0, 0.62, 1.0)
		return
	var k := 1.0 - exp(-18.0 * delta)
	var target_scale := Vector3.ONE
	var target_tilt := -AgeLook.stoop(stats.current_age)
	match state:
		State.ROLL:
			target_scale = Vector3(1.1, 0.6, 1.1)
		State.SLIDE:
			# Пригнулся и подался вперёд, удерживая равновесие.
			target_scale = Vector3(1.1, 0.75, 1.1)
			target_tilt = -SLIDE_LEAN
		State.CLIMB:
			target_scale = Vector3(0.9, 1.05, 0.9)
		State.BLOCK:
			target_scale = Vector3(1.05, 0.92, 1.05)
		State.GUARD_BROKEN:
			target_tilt = 0.3
		State.LEDGE_HANG:
			# Висит на вытянутых руках.
			target_scale = Vector3(0.88, 1.08, 0.88)
		State.LEDGE_CLIMB:
			target_scale = Vector3(1.05, 0.8, 1.05)
			target_tilt = -0.3
		State.HOOK:
			# Висит на вытянутой руке, тянется к кольцу.
			target_scale = Vector3(0.9, 1.08, 0.9)
	if state == State.DEAD:
		body.death_pose(_state_time, _death_dir)
		return
	body_mesh.scale = body_mesh.scale.lerp(target_scale * AgeLook.body_scale(stats.current_age), k)
	body_mesh.position = Vector3(0.0, 0.9 * body_mesh.scale.y, 0.0)
	if state == State.ROLL:
		# Кувырок вперёд: полный оборот за время переката.
		body_mesh.rotation.z = -TAU * _state_time / stats.roll_duration
	else:
		body_mesh.rotation.z = lerpf(wrapf(body_mesh.rotation.z, -PI, PI), target_tilt, k)
	# Мигание в неуязвимости после удара (перекат и особые удары не мигают).
	var blink := _iframes > 0.0 and state not in [State.ROLL, State.CRITICAL] \
		and fmod(_iframes, 0.12) < 0.06
	body_mesh.visible = not blink
	model.visible = not blink
