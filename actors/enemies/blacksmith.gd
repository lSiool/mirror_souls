class_name Blacksmith
extends Dummy
## Босс: Безмолвный Кузнец (§6.3). Проклятый старый знакомый кузнеца из часовни: в полтора раза выше
## человека, изуродован, не издаёт ни звука. Медленный и неумолимый: долго разворачивается, идёт
## тяжело, молот перед собой. Вес молота — в ритме: долгий замах, пауза наверху, резкое падение,
## и молот застревает в камне (окно для ответа). Сбитая стойкость ставит его на колено — добивание.
##
## Вступление (seated): сидит на камне среди черепов; герой подходит — из воздуха закручивается
## дух и входит в тело, загораются глаза, он встаёт. На 55 % здоровья — вторая фаза: падает
## на колено, дух вырывается и возвращается, молот горит фиолетовым, кольцо отбрасывает героя.
##
## Фаза 1: боковой; крест — два удара сверху наискосок (с правого плеча в пол слева, пауза у пола,
## из-за левого плеча в пол справа), каждый с волной; серия «боковой, боковой, сверху с задержкой»;
## таран — пятится, опускает шлем и бьёт ногой в землю, потом бежит плечом вперёд; от переката уходит в туманную
## стену и оглушён. Перед первым ударом сверху кладёт молот на плечо.
## Фаза 2 добавляет: прыжок на героя с кольцом волн, три удара сверху подряд, руки духа из земли.
## Побеждён один раз за игру (boss_flag).

const WAVE_SPEED := 9.0
const WAVE_TIME := 0.8
const WAVE_DAMAGE := 14.0
const PHASE_AT := 0.55
const PHASE_SPEEDUP := 0.8
## Переход: сколько дух летит прочь и обратно. Вместе — вступление песни второй фазы до риффа (RoomMusic.SECOND_PHASE).
const SPIRIT_OUT := 2.6
const SPIRIT_IN := 3.0
## Полёт духа — одна запись на весь путь: удар в ней — на SPIRIT_OUT + SPIRIT_IN, когда он входит в грудь.
const SPIRIT_DB := 6.0
## Огонь на навершии во второй фазе: место, размер пламени, м.
const HAMMER_FIRE := [[Vector3(-0.28, -0.1, 0.0), Vector2(0.5, 0.7)], [Vector3(0.05, -0.05, 0.05), Vector2(0.8, 1.25)],
	[Vector3(0.32, -0.1, -0.05), Vector2(0.5, 0.75)]]
const INTRO_RANGE := 7.0
const SPIRIT_COLOR := Color(0.55, 0.3, 0.95)
const SMOKE_SHADER := preload("res://effects/spirit/spirit_smoke.gdshader")
## Своя модель: свечение глаз (сферы в модели — Smith_Eyes); дым духа — над шлемом.
const EYE_GLOW := 0.6
const SMOKE_UP := 0.2
const SMOKE_COLOR := Color(0.38, 0.27, 0.62)
const SMOKE_ALPHA := 0.85
const HUMAN_COLOR := Color(0.42, 0.33, 0.28)
const LEAP_UP := 13.0
const LEAP_AIR := 0.85
const LEAP_MAX_X := 12.0
const LEAP_WINDUP := 0.75
## Прыжок своим клипом (дубль 5, выбор автора): отвёл молот назад к земле, замер, мах тянет вверх; в воздухе молот за
## спиной, стопы касаются пола — и через LEAP_SLAM секунд бьёт навершие, волны — от него. Замах длиннее: его видно.
## Приземляется не на героя, а на LEAP_REACH ближе — бьёт молот. Высоты в клипе нет, вверх поднимает физика.
const LEAP_CLIP_WINDUP := 1.2
const LEAP_REACH := 1.8
const LEAP_SLAM := 0.17
const LEAP_CLIP := [[0.0, 0.3], [0.38, 0.92], [0.76, 1.85], [1.0, 2.1]]
const LEAP_FLIGHT := [[0.0, 2.1], [0.2, 2.25], [0.7, 2.6], [0.87, 2.75]]
const LEAP_LANDED := 2.75
const LEAP_HIT := 2.94
const LEAP_AFTER := [[0.0, 2.94], [0.4, 3.85], [1.0, 4.7]]
## Руки духа своим клипом (2026-12-25, стойка 1 — выбор автора): поднял молот, вбил конец рукояти в землю — ровно к концу
## замаха — и стоит над ним, склонив голову, пока руки бьют (CAST_HOLD). Молот отвесный. Без клипа — прежние тайминги.
const CAST_WINDUP := 1.1
const CAST_HOLD := 1.7
const CAST_RECOVER := 1.4
const CAST_CLIP := [[0.0, 0.3], [0.45, 0.85], [0.8, 1.22], [1.0, 1.42]]
const CAST_PLANTED := 1.42
## Рукоять входит в землю: тише ладони, но поверх рвущейся земли — она начинается в тот же миг (на −9 автор её не слышал).
const PLANT_DB := -2.0
## Пока руки бьют: дышит над молотом и снова налегает — к концу он там же, откуда выдёргивает рукоять.
const CAST_LEAN := [[0.0, CAST_PLANTED], [0.5, 2.2], [1.0, 1.44]]
## Молот обратно в стойку — те же кадры назад: выдёргивает рукоять из земли, поднимает и опускает на руки.
## Секунды клипа разложены по пути молота: снятый удар быстрый, и просто назад молот взлетал рывком.
const CAST_BACK := [[0.00, 1.431], [0.08, 1.372], [0.17, 1.341], [0.25, 1.306], [0.33, 1.258], [0.42, 1.127], [0.50, 0.829],
		[0.58, 0.715], [0.67, 0.630], [0.75, 0.557], [0.83, 0.479], [0.92, 0.395], [1.0, 0.3]]
## Таран (§6.3, 2026-12-22). Замах читается по шагам: отставил ногу назад и врезал её в землю (RAM_PLANT, звук-предупреждение),
## осел; до RAM_STAMP ещё доворачивается за героем, после направление и длина разбега решены. Бежит чуть дальше того места,
## где герой стоял; быстрее бега героя, поэтому уходить — перекатом сквозь него. Пробежал мимо и упёрся в стену — оглушён.
const RAM_WINDUP := 1.25
## Удар молотом о землю: звук низкий, под музыкой его надо поднять.
const SLAM_DB := 6.0
## Боковой: секунда файла smith_sweep, на которой воздух громче всего, — навершие в этот миг проходит перед ним (через
## SWEEP_PASS после начала удара); нога в шаге встаёт за SWEEP_FOOT до удара.
const SWEEP_LOUD := 0.35
const SWEEP_PASS := 0.07
const SWEEP_FOOT := 0.17
const SWEEP_DB := 4.0
const SWEEP_STEP_DB := -4.0
## Прыжок: за столько секунд до отрыва земля под ним начинает трещать; сила вздымания.
const HEAVE_BEFORE := 0.6
const HEAVE_POWER := 1.25
## Толчок: секунда файла smith_launch, на которой земля раскалывается, — ровно в миг отрыва.
const LAUNCH_LOUD := 0.12
const LAUNCH_DB := 6.0
const RAM_STAMP := 0.6
## Доля замаха, когда отставленная нога встала в упор, и секунда этого удара в файле smith_stamp.
const RAM_PLANT := 0.368
const RAM_PLANT_HEARD := 0.46
const RAM_BACK := 0.9
const RAM_FROM := 4.0
const RAM_SPEED := 11.0
const RAM_ACCEL := 0.3
const RAM_PAST := 4.0
const RAM_MIN := 6.0
const RAM_MAX := 13.0
## Предел разбега по времени — на случай, если не бежится (смола, толпа).
const RAM_LIMIT := 2.0
## Попал — ещё столько метров и тормозит.
const RAM_AFTER_HIT := 0.8
const RAM_STUN := 2.0
## Отскок от стены (м/с): из тумана его должно быть видно.
const RAM_REBOUND := 7.5
## Шаги бега — секунды клипа, когда стопа встаёт (замер): [молот на плече, поперёк груди]; дальше — через RAM_TREAD.
## Первой встаёт правая. Каждый шаг громче прежнего.
const RAM_FALLS := [[2.43, 2.83, 3.2, 3.6, 3.97], [0.9, 1.3, 1.7, 2.07, 2.42]]
const RAM_TREAD := 0.385
const RAM_STEP_DB := [-6.0, -4.0, -2.5, -1.0, 0.0]
## Бьёт плечом, а не молотом: область удара узкая и вплотную к телу.
const RAM_BOX := Vector3(1.4, 2.6, 4.0)
const RAM_BOX_X := 0.75
## Его рост к росту модели: размер вздыбленной земли.
const RAM_SIZE := 1.6
## Пауза между двумя руками.
const HAND_GAP := {SpiritHand.Strike.UP: 0.55, SpiritHand.Strike.PALM: 0.8, SpiritHand.Strike.SIDE: 0.75}
const HAND_DAMAGE := 18.0
const RING_DAMAGE := 8.0
## Наклон молота (радианы от вертикали, вперёд — минус): волочится по земле за спиной, заведён
## над головой или назад, пришёл в пол или вперёд на уровень груди.
const POSE_DRAG := 2.15
const POSE_OVERHEAD := 0.35
const POSE_BACK := 1.7
const POSE_FLOOR := -2.1
## На колене (сбитая стойка, переход фазы) молот круче — навершием в землю у колена.
const POSE_KNEEL := -2.5
const POSE_SWEPT := -1.9
## Молот на правом плече — первая часть замаха сверху (рукоять лежит на плече, кисти у груди).
const POSE_SHOULDER := 1.0
## Удар сверху наискосок (крест): плоскость удара наклонена — верх у одного плеча, низ у другой
## ноги; следующий удар серии — с другого плеча. Доля замаха, пока молот лежит на плече.
const SLAM_TILT := 0.55
const SHOULDER_SHARE := 0.5
## Между ударами — своими клипами (EnemyModel.SMITH_GUARD, SMITH_WALK): молот перед собой. Шаг клипа — 0,9 м/с при росте 1,
## здесь идёт в темп настоящей скорости, чтобы стопы не скользили; начинается с кадра, где стопы рядом. Пошёл и встал — м/с.
const GUARD_CYCLE := 2.0
const WALK_CYCLE := 1.75
const WALK_STRIDE := 1.44
const WALK_START := 0.42
const WALK_FROM := 0.3
const WALK_UNTIL := 0.15
## Обычный шаг слышен (выбор автора — тот же «Топот 8», тише тарана): секунды клипа, когда на землю ложится правая
## и левая стопа (замер); пятится — клип идёт назад, и стопа ложится там, где вперёд отрывалась.
const WALK_FALLS := [0.83, 1.7]
const WALK_LIFTS := [0.06, 0.92]
const WALK_STEP_DB := -13.0
## Разворот своим клипом (EnemyModel.SMITH_TURN, 2026-12-27, дубль 2 — выбор автора «за напор»), за `turn_time`. Всегда через
## левое плечо: вправо — лицом к камере, влево — спиной. Кости в клипе — без поворота тела, он в таблице: [доля, доля полуоборота].
## Весь клип длиннее разворота: после TURN_CLIP (с клипа) он ставит ногу в стойку, если дали постоять.
const TURN_YAW := [[0.0, 0.0], [0.05, 0.0], [0.1, 0.0], [0.15, 0.01], [0.2, 0.029], [0.25, 0.071], [0.3, 0.129], [0.35, 0.18],
	[0.4, 0.253], [0.45, 0.312], [0.5, 0.402], [0.55, 0.503], [0.6, 0.579], [0.65, 0.67], [0.7, 0.729], [0.75, 0.8], [0.8, 0.864],
	[0.85, 0.907], [0.9, 0.954], [0.95, 0.979], [1.0, 1.0]]
const TURN_CLIP := 1.0
## Доворот в серии ударов и когда разворот сбили на полпути, с.
const TURN_CATCH := 0.35
## Доли, когда на землю ложатся стопы, — [доля, правая ли].
const TURN_FALLS := [[0.46, false], [0.8, true]]
## Удар сверху своим клипом (EnemyModel.SMITH_SLAM, 2026-12-22), отметки в секундах клипа: из стойки, верх замаха,
## навершие в полу, последний кадр «лежит», снова в стойке. В серии молот поднимается от пола тем же путём, каким упал.
const CLIP_FROM := 0.4
const CLIP_TOP := 1.38
const CLIP_HIT := 1.97
const CLIP_LIES := 3.4
const CLIP_UP := 4.25
## Падение молота — почти в темпе клипа (с), но не дольше половины замаха; остальное время — подъём.
const CLIP_FALL := 0.6
## Насколько задержан удар «с паузой наверху»; наверху молот не замирает, а доходит ещё чуть-чуть (с клипа).
const HELD_EXTRA := 0.6
const HELD_DRIFT := 0.14
## Доля отхода, пока молот лежит, где упал.
const LIES_SHARE := 0.6
## Боковой своим клипом (второй съёмки, дубль 1): доля состояния → секунда клипа. Замах из стойки, замах следующего в
## серии (назад тем же путём, подтянув ногу), отход в стойку.
const SWEEP_WINDUP := [[0.0, 0.5], [0.45, 1.1], [0.58, 2.2], [1.0, 2.75]]
const SWEEP_QUICK := [[0.0, 3.1], [0.55, 2.3], [1.0, 2.75]]
const SWEEP_HIT := 2.75
const SWEEP_PAST := 2.98
const SWEEP_AFTER := [[0.0, 2.98], [0.2, 3.2], [0.45, 3.95], [1.0, 4.7]]
const SWEEP_HOLD := 3.1
## Шаг бокового — не рывок в момент удара, а настоящий: [секунда клипа, на сколько ушёл вперёд, м при росте 1]
## (step_cut.py). Вперёд — в SWEEP_REACH раз дальше снятого: столько же, сколько давал рывок (1,3 м); назад — как снято.
const SWEEP_STEP := [[0.0, 0.0], [2.3, 0.0], [2.43, 0.05], [2.53, 0.136], [2.62, 0.239], [2.72, 0.318], [2.82, 0.371], [2.92, 0.419],
		[3.1, 0.48], [4.0, 0.48], [4.18, 0.398], [4.28, 0.324], [4.38, 0.252], [4.47, 0.185], [4.57, 0.128], [4.76, 0.052], [5.06, 0.0]]
const SWEEP_REACH := 1.65
const SWEEP_LUNGE := 2.0
const SWEEP_SIZE := 1.6
## Таран своим клипом (дубль 2, выбор автора): отступил, осел с молотом на плече к RAM_STAMP, сжался и ждёт, к концу
## замаха — толчок. Стопа в клипе идёт по земле со скоростью 7,3 м/с, разбег — 11, поэтому бег быстрее снятого в RAM_PACE
## раз, иначе ноги скользят. Дольше снятого (упёрся в толпу) — назад на целый цикл шага.
const RAM_CLIP := [[0.0, 0.15], [0.6, 0.72], [0.85, 1.85], [1.0, 2.12]]
const RAM_RUN := 2.12
const RAM_PACE := 1.5
const RAM_RUN_END := 4.35
const RAM_STRIDE := 0.77
const RAM_AFTER := [[0.0, 4.46], [0.35, 4.67], [1.0, 5.1]]
## Второй таран: молот поперёк груди, сам — в низком приседе. Удар, скорость и замах те же, другой только вид. Своего
## торможения не снято: оседает в тот же присед и выпрямляется — начало клипа назад.
const LOW_CLIP := [[0.0, 0.2], [0.36, 0.44], [0.6, 0.56], [0.85, 0.6], [1.0, 0.66]]
const LOW_RUN := 0.66
const LOW_AFTER := [[0.0, 0.56], [0.4, 0.47], [1.0, 0.2]]
## Пошатывание своим клипом: удар, ниже всего, выпрямился. Сбитая стойкость — до низа за STUMBLE_TIME, дальше колено.
const REEL_FROM := 0.78
const REEL_LOW := 1.6
const REEL_UP := 3.3
const STUMBLE_TIME := 0.6
## Сидит на камне: молот стоит навершием в землю перед ним, кисть — на конце рукояти.
const POSE_SEATED := -2.75
## Верх камня, на котором он сидит до боя (SeatStone в build_forest.py), над его ногами.
const SEAT_TOP := 0.9
## Поза на коленях после смерти: в ней он застывает.
const KNEEL_Y := -0.8
const KNEEL_TILT := -0.45
## Стеклянная статуя: цвет, отсвет; сколько после смерти он человек, сколько стекленеет,
## через сколько после этого летят отзвуки.
const STATUE_COLOR := Color(0.7, 0.85, 1.0, 0.62)
const STATUE_GLOW := Color(0.45, 0.7, 1.0)
const STATUE_DELAY := 2.0
const STATUE_TIME := 1.8
const STATUE_LOOT_DELAY := 0.5
## Насколько впереди статуи ложится отзвук босса.
const LOOT_AHEAD := 1.3

enum Blow { SWEEP, SLAM, SLAM_HELD, SLAM_BIG, RAM, LEAP, HANDS }

const SLAMS := [Blow.SLAM, Blow.SLAM_HELD, Blow.SLAM_BIG]

const COOLDOWNS := {Blow.RAM: 7.0, Blow.LEAP: 7.0, Blow.HANDS: 9.0}

## Флаг мира «побеждён»: открывает Главное Зеркало, отдых его не воскрешает.
@export var boss_flag: StringName = &"boss_smith"
## Отзвуки и мастерство отданы — после того как он застыл статуей. Не стоит при новом заходе —
## отдать сразу (герой ушёл, пока тело стекленело).
@export var loot_flag: StringName = &"boss_smith_loot"
@export var boss_name := "Безмолвный Кузнец"
@export var sweep_windup := 0.85
@export var slam_windup := 1.35
## Сколько молот сидит в камне после удара сверху и сколько возвращается после бокового.
@export var slam_stuck := 1.5
@export var sweep_recover := 0.9
## Сидит на камне, пока герой не подойдёт (кадр 6).
@export var seated := false

## Дух, пока он вне тела.
var _ghost: SmithSpirit
var phase := 1
var _blow := Blow.SWEEP
var _chain: Array[Blow] = []
var _engaged := false
var _scene_running := false
var _cooldowns := {}
var _leap_x := 0.0
## Когда приземлился (по _state_time); −1 — ещё в воздухе.
var _leap_down := -1.0
var _ram_left := 0.0
var _ram_stamped := false
var _ram_planted := false
var _ram_warned := false
var _ram_voice: AudioStreamPlayer3D
## Воздух бокового: сбили в замахе — обрывается. И встала ли уже нога.
var _sweep_voice: AudioStreamPlayer3D
var _sweep_stepped := false
## Земля под прыжком: трещины в присесте, в отрыве — дыбом.
var _heave: GroundHeave
## Каким ударом бьют руки духа.
var hand_strike := SpiritHand.Strike.PALM
var _launch_voice: AudioStreamPlayer3D
var _ram_steps := 0
var _ram_hit := false
## Каким клипом этот таран (true — молот поперёк груди) и сколько раз подряд уже был такой.
var _ram_low := false
var _ram_same := 0
## Область удара молота из сцены — таран её сужает.
var _hammer_box := Vector3.ZERO
var _hammer_box_x := 0.0
var _trail_t := 0.0
## Между ударами: идёт ли, где он в шаге и в дыхании стойки (с клипа).
var _walking := false
var _walk_t := WALK_START
var _guard_t := 0.0
## Сколько идёт хвост клипа разворота (−1 — не идёт) и куда смотрел до разворота.
var _turn_tail := -1.0
var _turn_from := 0.0
var _pattern := 0
## Наклон плоскости удара сверху (крест): плюс — с правого плеча, минус — с левого, 0 — прямо.
var _tilt := 0.0
## Удар идёт следом в серии — замах короче и сразу от пола.
var _quick := false
## Застыл стеклом.
var statue := false
## Встаёт с камня (вступление): манекен уходит из сидячего клипа.
var _rising := false

@onready var hammer: Node3D = $Visual/Hammer
@onready var hammer_head: MeshInstance3D = $Visual/Hammer/Head
@onready var eyes: Array[Node3D] = [$Visual/Head/EyeA, $Visual/Head/EyeB]
## Дым духа над шлемом своей модели (_dress_model).
var _smoke: GPUParticles3D
@onready var _attack_shape: CollisionShape3D = attack_hitbox.find_children("*", "CollisionShape3D")[0]


func _ready() -> void:
	super()
	leaves_statue = true
	# Форма общая на все экземпляры сцены — своя копия.
	_attack_shape.shape = _attack_shape.shape.duplicate()
	_hammer_box = (_attack_shape.shape as BoxShape3D).size
	_hammer_box_x = _attack_shape.position.x
	attack_hitbox.hit_landed.connect(_on_ram_landed)
	if model:
		_dress_model()
		_spirit_glow(true)
	if GameState.has_flag(boss_flag):
		_stand_as_statue()
		return
	for blow: Blow in COOLDOWNS:
		_cooldowns[blow] = 2.0
	if seated:
		_spirit_glow(false)
		visual.position.y = -0.95
		body_mesh.rotation.z = -0.35
		hammer.rotation.z = POSE_SEATED
		# Сидит с молотом в руках.
		_update_arms(0.0)


## Манекен (§3.3): примитивы тела прячем, горящие глаза — на кость головы.
## Своя модель (2026-11-17): глаза — сферы в глазницах самой модели, тускло светятся; над шлемом — дым духа.
func _dress_model() -> void:
	for part: NodePath in [^"Visual/Shoulders", ^"Visual/Head"]:
		(get_node(part) as Node3D).visible = false
	var own: bool = EnemyModel.OWN_MODELS.has(model.look)
	var model_eyes := model.hero.find_child("Smith_Eyes*", true, false) as MeshInstance3D if own else null
	if model_eyes:
		# Глаза — в самой модели (tools/characters/rig/add_eyes.py): сферы в глазницах на кости головы.
		var violet := StandardMaterial3D.new()
		violet.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		violet.albedo_color = SPIRIT_COLOR
		violet.emission_enabled = true
		violet.emission = SPIRIT_COLOR
		violet.emission_energy_multiplier = EYE_GLOW
		model_eyes.material_override = violet
		eyes.assign([model_eyes])
	else:
		var glow := (eyes[0] as MeshInstance3D).mesh.surface_get_material(0)
		var head := model.head_attachment()
		var fresh: Array[Node3D] = []
		for x: float in [-0.04, 0.04]:
			var eye := MeshInstance3D.new()
			var slit := BoxMesh.new()
			slit.size = Vector3(0.05, 0.02, 0.02)
			slit.material = glow
			eye.mesh = slit
			eye.position = Vector3(x, 0.08, 0.1)
			head.add_child(eye)
			fresh.append(eye)
		eyes.assign(fresh)
	if own:
		_smoke = _spirit_smoke()
		model.head_attachment().add_child(_smoke)


## Дым проклятого духа над шлемом: лиловые струйки поднимаются, закручиваются (турбулентность) и тают;
## отстают при движении (мировые координаты).
func _spirit_smoke() -> GPUParticles3D:
	var smoke := GPUParticles3D.new()
	smoke.name = &"SpiritSmoke"
	smoke.position = Vector3(0.0, SMOKE_UP, 0.0)
	smoke.amount = 56
	smoke.lifetime = 1.7
	smoke.local_coords = false
	smoke.visibility_aabb = AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3.0, 3.5, 3.0))
	var p := ParticleProcessMaterial.new()
	# Кольцо вокруг макушки: клубы поднимаются и сходятся к середине (радиальная скорость внутрь).
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.13
	p.emission_ring_inner_radius = 0.04
	p.emission_ring_height = 0.06
	p.direction = Vector3.UP
	p.spread = 10.0
	p.gravity = Vector3(0.0, 0.15, 0.0)
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.3
	p.radial_velocity_min = -0.12
	p.radial_velocity_max = -0.05
	p.damping_min = 0.2
	p.damping_max = 0.5
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -30.0
	p.angular_velocity_max = 30.0
	p.scale_min = 0.5
	p.scale_max = 1.1
	p.turbulence_enabled = true
	p.turbulence_noise_strength = 2.0
	p.turbulence_noise_scale = 1.2
	p.turbulence_noise_speed_random = 0.4
	p.turbulence_influence_min = 0.15
	p.turbulence_influence_max = 0.35
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	p.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(SMOKE_COLOR, 0.0))
	fade.set_color(1, Color(SMOKE_COLOR.darkened(0.4), 0.0))
	fade.add_point(0.15, Color(SMOKE_COLOR, SMOKE_ALPHA))
	fade.add_point(0.55, Color(SMOKE_COLOR.darkened(0.2), SMOKE_ALPHA * 0.55))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	p.color_ramp = fade_tex
	smoke.process_material = p
	var puff := QuadMesh.new()
	puff.size = Vector2(0.34, 0.42)
	var mat := ShaderMaterial.new()
	mat.shader = SMOKE_SHADER
	puff.material = mat
	smoke.draw_pass_1 = puff
	smoke.emitting = false
	return smoke


## Дух в теле: горят глаза, над шлемом дым. Без духа (сидит до вступления, умер, статуя) — гаснет.
func _spirit_glow(on: bool) -> void:
	for eye in eyes:
		eye.visible = on
	if _smoke:
		_smoke.emitting = on


## Сцена для манекена: сидит на камне, стоит на колене (вторая фаза, сбитая стойкость, смерть).
func _model_pose() -> StringName:
	if statue or state == State.DEAD or (state == State.OFF_BALANCE and clip_name() == &""):
		return &"Fixing_Kneeling"
	if seated and not _engaged and not _rising:
		return &"Sitting_Idle"
	if state == State.DORMANT and phase == 2 and _scene_running:
		return &"Fixing_Kneeling"
	return &""


## Молот двумя руками за рукоять; ослепнув, Кузнец придерживает его одной рукой навершием
## в землю, а другой трёт глаза (§6.2).
func _grip_node() -> Node3D:
	return get_node_or_null(^"Visual/Hammer") as Node3D


## Правая кисть — у навершия рукояти, левая — выше по древку.
func _grip_points() -> Array[Vector3]:
	return [Vector3(0.0, 0.1, 0.0), Vector3(0.0, 0.6, 0.0)]


## Ослеп: молот в одной руке, навершием вперёд и вниз — в землю.
func _blind_weapon_angle() -> float:
	return -2.5


## Дальний край головы молота.
func _weapon_tip() -> Vector3:
	return Vector3(0.0, 2.38, 0.0)


## Камень, на котором он сидит до боя (SeatStone в build_forest.py).
func _seat_height() -> float:
	return SEAT_TOP


# --- Вступление и вторая фаза --------------------------------------------------

func _wake_check(_delta: float) -> void:
	if _scene_running or _engaged:
		return
	_find_player()
	if _player and absf(_player.global_position.x - global_position.x) < INTRO_RANGE:
		_play_intro()


func _play_intro() -> void:
	_scene_running = true
	Events.boss_intro.emit(self)
	facing = signf(_player.global_position.x - global_position.x)
	body_turn.snap(facing)
	await _spirit(true)
	_spirit_glow(true)
	_rising = true
	var rise := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	rise.tween_property(visual, "position:y", 0.0, 0.9)
	rise.tween_property(body_mesh, "rotation:z", 0.0, 0.9)
	await rise.finished
	Events.camera_shake_requested.emit(0.6, 0.6)
	_engaged = true
	Events.boss_engaged.emit(self)
	_scene_running = false
	_set_state(State.CHASE)


## Вторая фаза: на колено, дух вырывается и возвращается, молот загорается, кольцо отбрасывает.
func _transition() -> void:
	phase = 2
	_scene_running = true
	_chain.clear()
	attack_hitbox.active = false
	hurtbox.invulnerable = true
	_set_state(State.DORMANT)
	# Молот крутим в физическом такте — руки на кадре отрисовки ложатся уже на повёрнутую рукоять.
	var kneel := create_tween().set_parallel(true).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	kneel.tween_property(visual, "position:y", -0.6, 0.35)
	kneel.tween_property(body_mesh, "rotation:z", -0.4, 0.35)
	kneel.tween_property(hammer, "rotation:z", POSE_KNEEL, 0.35)
	await kneel.finished
	Events.boss_phase_changing.emit(self)
	# Без духа тело пустое: глаза гаснут, дым не идёт.
	_spirit_glow(false)
	var cry := Sfx.play(&"smith_spirit", global_position + Vector3(0.0, 2.0, 0.0), SPIRIT_DB)
	if cry:
		# Без случайной высоты: иначе удар в записи не совпадёт с возвращением.
		cry.pitch_scale = 1.0
	await _spirit(false, SPIRIT_OUT, true)
	await _spirit(true, SPIRIT_IN)
	_spirit_glow(true)
	for arena in get_tree().get_nodes_in_group("boss_arena"):
		arena.flare()
	_ignite()
	_ring(global_position + Vector3(0.0, 0.2, -0.3), SPIRIT_COLOR, 7.0)
	_burst_hitbox(Vector3(14.0, 3.0, 4.0), RING_DAMAGE, 13.0)
	Events.camera_shake_requested.emit(0.9, 0.6)
	HitStop.stop(0.08)
	var stand := create_tween().set_parallel(true)
	stand.tween_property(visual, "position:y", 0.0, 0.5)
	stand.tween_property(body_mesh, "rotation:z", 0.0, 0.5)
	await stand.finished
	hurtbox.invulnerable = false
	poise = max_poise
	_scene_running = false
	_set_state(State.CHASE)


## Дух (SmithSpirit): в тело (into) — кругами сверху и с разгона в грудь; из тела — вытягивается из груди, кричит и
## уносится над ареной. stay — остаётся лететь: сейчас вернётся.
func _spirit(into: bool, time := 2.0, stay := false) -> void:
	var chest := global_position + Vector3(0.0, 1.6, -0.6)
	if into:
		if not is_instance_valid(_ghost):
			_ghost = SmithSpirit.spawn(get_parent(), chest + Vector3(-4.5, 6.5, -1.0))
		_ghost.cry(0.0, 0.4)
		await _ghost.fly(_path(chest, [Vector3(3.6, 2.6, 1.0), Vector3(1.2, 1.2, 1.8), Vector3(-2.6, 1.6, 0.8), Vector3(-1.6, 3.6, -0.4)]), time * 0.8, Tween.EASE_IN_OUT)
		_ghost.cry(1.0, 0.2)
		await _ghost.fly(_path(chest, [Vector3(-0.3, 3.0, 0.0), Vector3.ZERO]), time * 0.2, Tween.EASE_IN, Tween.TRANS_QUAD)
		HitSpark.spawn(get_parent(), chest, SPIRIT_COLOR, 30)
		Events.camera_shake_requested.emit(0.35, 0.3)
		_ghost.dissolve(0.15)
		_ghost = null
		return
	_ghost = SmithSpirit.spawn(get_parent(), chest)
	var ghost := _ghost
	# Упирается: медленно вытягивается из груди, потом срывается.
	await ghost.fly(_path(chest, [Vector3(0.1, 0.5, 0.3), Vector3(-0.1, 1.3, 0.4)]), time * 0.3, Tween.EASE_IN)
	HitSpark.spawn(get_parent(), chest, SPIRIT_COLOR, 40)
	Events.camera_shake_requested.emit(0.3, 0.25)
	ghost.cry(1.0, 0.25)
	await ghost.fly(_path(chest, [Vector3(0.3, 3.0, 0.5), Vector3(0.0, 3.3, 0.6)]), time * 0.3, Tween.EASE_OUT, Tween.TRANS_CUBIC)
	ghost.cry(0.25, 0.5)
	await ghost.fly(_path(chest, [Vector3(-1.8, 2.4, 1.2), Vector3(-3.4, 0.9, 1.4), Vector3(-4.6, 2.2, 0.4), Vector3(-3.0, 3.5, -0.8)]), time * 0.4, Tween.EASE_IN_OUT)
	if not stay:
		_ghost = null
		ghost.dissolve(0.6)


func _path(from: Vector3, steps: Array[Vector3]) -> Array[Vector3]:
	var points: Array[Vector3] = []
	points.assign(steps.map(func(step: Vector3) -> Vector3: return from + step))
	return points


## Молот загорается фиолетовым огнём духа.
func _ignite() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.35, 0.25, 0.5)
	material.emission_enabled = true
	material.emission = SPIRIT_COLOR
	material.emission_energy_multiplier = 2.2
	hammer_head.material_override = material
	var glow := OmniLight3D.new()
	glow.light_color = SPIRIT_COLOR
	glow.light_energy = 1.6
	glow.omni_range = 4.5
	hammer_head.add_child(glow)
	# Навершие горит по всей длине: огонь (Flame) стоит вертикально, как ни держи молот, и тянется за взмахом.
	for fire: Array in HAMMER_FIRE:
		var flame := Flame.make(fire[1], &"spirit")
		flame.position = fire[0]
		flame.trails = true
		hammer_head.add_child(flame)


# --- Выбор ударов ----------------------------------------------------------------

func _chase(delta: float) -> void:
	for blow: Blow in _cooldowns:
		_cooldowns[blow] -= delta
	if _player and not _player.is_dead():
		var dx := _player.global_position.x - global_position.x
		var distance := absf(dx)
		if _turn_clip() and dx != 0.0 and signf(dx) != facing:
			# Герой за спиной: сначала развернулся, потом бьёт.
			super(delta)
			return
		if phase == 2 and distance > 6.5 and _cooldowns[Blow.LEAP] <= 0.0:
			_begin([Blow.LEAP], dx)
			return
		if phase == 2 and distance > 3.5 and _cooldowns[Blow.HANDS] <= 0.0:
			_begin([Blow.HANDS], dx)
			return
		if distance > 4.0 and distance < 10.0 and _cooldowns[Blow.RAM] <= 0.0:
			_begin([Blow.RAM], dx)
			return
		if distance <= attack_range and _chain.is_empty():
			_chain = _close_pattern()
	super(delta)


func _begin(blows: Array[Blow], dx: float) -> void:
	_chain = blows.duplicate()
	if COOLDOWNS.has(blows[0]):
		_cooldowns[blows[0]] = COOLDOWNS[blows[0]]
	facing = signf(dx)
	_turn_t = -1.0
	_set_state(State.WINDUP)


## Вблизи — по кругу, чтобы ритм не читался заучиванием одного удара.
func _close_pattern() -> Array[Blow]:
	var patterns: Array = [[Blow.SWEEP], [Blow.SWEEP, Blow.SWEEP, Blow.SLAM_HELD], [Blow.SLAM, Blow.SLAM]]
	if phase == 2:
		patterns = [[Blow.SWEEP, Blow.SLAM], [Blow.SLAM, Blow.SLAM, Blow.SLAM_BIG], [Blow.SWEEP, Blow.SWEEP, Blow.SLAM_HELD], [Blow.SLAM, Blow.SLAM]]
	_pattern = (_pattern + 1) % patterns.size()
	var result: Array[Blow] = []
	result.assign(patterns[_pattern])
	return result


func _set_state(new_state: State) -> void:
	if state == State.WINDUP and _blow == Blow.RAM and not _ram_planted:
		# Сбили до упора — нога не встала, и звука удара нет.
		Sfx.stop(_ram_voice)
	if is_instance_valid(_heave) and state == State.WINDUP and new_state != State.ATTACK:
		_heave.settle()
		_heave = null
		Sfx.stop(_launch_voice)
	if state == State.WINDUP and _blow == Blow.SWEEP and new_state != State.ATTACK:
		Sfx.stop(_sweep_voice)
	var next := new_state
	var quick := false
	if next == State.RECOVER and _chain.size() > 1:
		_chain.pop_front()
		next = State.WINDUP
		quick = true
		if _player:
			facing = signf(_player.global_position.x - global_position.x)
	if next == State.WINDUP:
		if _chain.is_empty():
			_chain = [Blow.SWEEP]
		_configure(_chain[0], quick)
	elif next == State.CHASE or next == State.OFF_BALANCE or next == State.STAGGER:
		_chain.clear()
	super(next)


func _configure(blow: Blow, quick: bool) -> void:
	_blow = blow
	_quick = quick
	var k := PHASE_SPEEDUP if phase == 2 else 1.0
	# Крест: первый удар сверху — с правого плеча, следующий в серии — с другого.
	# Своим клипом — прямо сверху: навершие не гуляет вбок.
	if blow in SLAMS and not (model and model.own_clips.has(EnemyModel.SMITH_SLAM)):
		_tilt = -_tilt if quick and _tilt != 0.0 else SLAM_TILT
	else:
		_tilt = 0.0
	var more := _chain.size() > 1
	attack_time = 0.18
	attack_hitbox.knockback = 8.0
	(_attack_shape.shape as BoxShape3D).size = RAM_BOX if blow == Blow.RAM else _hammer_box
	_attack_shape.position.x = RAM_BOX_X if blow == Blow.RAM else _hammer_box_x
	match blow:
		Blow.SWEEP:
			_sweep_voice = null
			_sweep_stepped = false
			windup_time = (0.6 if quick else sweep_windup) * k
			attack_lunge = SWEEP_LUNGE if _sweep_clip() else 7.5
			recover_time = (0.3 if more else sweep_recover) * k
			attack_hitbox.damage = 22.0
		Blow.SLAM, Blow.SLAM_HELD, Blow.SLAM_BIG:
			windup_time = (0.9 if quick else slam_windup) * k
			if blow == Blow.SLAM_HELD:
				# Задержка наверху: ранний перекат уходит в пустоту.
				windup_time += HELD_EXTRA
			attack_lunge = 1.5 if quick else 0.5
			# Молот тяжёл: и между ударами серии он лежит у пола.
			recover_time = (0.6 if more else slam_stuck) * k
			attack_hitbox.damage = 40.0 if blow == Blow.SLAM_BIG else 34.0
		Blow.RAM:
			windup_time = RAM_WINDUP * k
			attack_time = RAM_LIMIT
			attack_lunge = RAM_FROM
			recover_time = 1.3
			attack_hitbox.damage = 26.0
			attack_hitbox.knockback = 12.0
			_ram_stamped = false
			_ram_planted = false
			_ram_warned = false
			_ram_voice = null
			_ram_steps = 0
			_ram_hit = false
			_pick_ram()
		Blow.LEAP:
			windup_time = (LEAP_CLIP_WINDUP if _leap_clip() else LEAP_WINDUP) * k
			attack_time = 1.6
			_leap_down = -1.0
			_launch_voice = null
			attack_lunge = 0.0
			recover_time = 1.2
			attack_hitbox.damage = 38.0
		Blow.HANDS:
			windup_time = CAST_WINDUP if _cast_clip() else 0.6
			attack_time = CAST_HOLD if _cast_clip() else 0.3
			attack_lunge = 0.0
			recover_time = CAST_RECOVER if _cast_clip() else 1.4
			attack_hitbox.damage = 0.0


func _on_attack_started() -> void:
	match _blow:
		Blow.SLAM, Blow.SLAM_HELD, Blow.SLAM_BIG:
			_impact(_blow == Blow.SLAM_BIG or phase == 2)
		Blow.LEAP:
			velocity.y = LEAP_UP
			if is_instance_valid(_heave):
				_heave.burst()
				_heave = null
				Events.camera_shake_requested.emit(0.55, 0.45)
			if _player:
				var path := _player.global_position.x - global_position.x
				if _leap_clip():
					path = signf(path) * maxf(absf(path) - LEAP_REACH, 0.0)
				_leap_x = clampf(path / LEAP_AIR, -LEAP_MAX_X, LEAP_MAX_X)
		Blow.HANDS:
			attack_hitbox.active = false
			if _cast_clip():
				_plant()
			_cast_hands()
		Blow.RAM:
			pass
		Blow.SWEEP, Blow.SLAM, Blow.SLAM_HELD, Blow.SLAM_BIG:
			# Боковой звучит ещё с замаха (_sweep_sound), а удар сверху в этот миг уже бьёт в землю (_impact).
			pass


func _leap_clip() -> bool:
	return model != null and model.own_clips.has(EnemyModel.SMITH_LEAP)


func _cast_clip() -> bool:
	return model != null and model.own_clips.has(EnemyModel.SMITH_CAST)


## Конец рукояти вошёл в землю: от него ползут фиолетовые трещины — дух уходит вниз по рукояти.
func _plant() -> void:
	var at := Vector3(hammer.global_position.x, global_position.y, hammer.global_position.z)
	GroundHeave.spawn(get_parent(), at, 0.45, 0.5, SPIRIT_COLOR).settle_after(CAST_HOLD)
	HitSpark.spawn(get_parent(), at, Color(0.5, 0.48, 0.45), 16)
	Sfx.play(&"smith_plant", at, PLANT_DB)
	Events.camera_shake_requested.emit(0.3, 0.2)


## Полёт и приземление. Клипом: сперва стопы, потом навершие — удар и волны от него; без клипа — сразу.
func _leap_run() -> void:
	if _leap_down < 0.0:
		velocity.x = _leap_x
		if is_on_floor() and _state_time > 0.2:
			_leap_down = _state_time
	if _leap_down < 0.0:
		return
	velocity.x = 0.0
	if not _leap_clip() or _state_time >= _leap_down + LEAP_SLAM:
		_impact(true)
		_set_state(State.RECOVER)


## Удар о камень: заметно и без попадания по герою.
func _impact(both_ways: bool) -> void:
	Events.camera_shake_requested.emit(0.75 if not both_ways else 0.95, 0.4)
	HitStop.stop(0.07)
	Sfx.play(&"smith_slam", global_position, SLAM_DB)
	var at := global_position + Vector3(facing * 2.0, 0.1, -0.3)
	HitSpark.spawn(get_parent(), at, Color(0.5, 0.48, 0.45), 40)
	_ring(at, Color(0.45, 0.4, 0.35) if phase == 1 else SPIRIT_COLOR, 3.5)
	_leave_crack(at)
	_spawn_wave(facing)
	if both_ways:
		_spawn_wave(-facing)


func _on_died() -> void:
	GameState.set_flag(boss_flag)
	_chain.clear()
	attack_hitbox.active = false
	_set_state(State.DEAD)
	Sfx.play(&"enemy_death", global_position)
	collision_layer = 0
	# Тело больше не толкают: сталкивается только с миром — долетит до земли и замрёт.
	collision_mask = 1
	hurtbox.set_deferred("monitorable", false)
	_slow_motion()
	_death_scene()


## Последний удар — время на миг замирает.
func _slow_motion() -> void:
	Engine.time_scale = 0.3
	await get_tree().create_timer(0.7, true, false, true).timeout
	Engine.time_scale = 1.0


## Дух уходит, Кузнец опускается на колени и роняет молот — снова человек. Потом застывает
## стеклянной статуей, и только тогда с него летят отзвуки.
func _death_scene() -> void:
	_spirit_glow(false)
	_spirit(false)
	_douse_hammer()
	# Из любой позы — замаха, удара, прыжка — плавно на колени: в этой позе он и застынет.
	var kneel := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	kneel.tween_property(visual, "position:y", KNEEL_Y, 1.4)
	kneel.tween_property(body_mesh, "rotation:z", KNEEL_TILT, 1.4)
	kneel.tween_property(hammer, "rotation:z", POSE_KNEEL - 0.4, 1.1)
	kneel.tween_method(func(c: Color) -> void: body_color = c, body_color, HUMAN_COLOR, STATUE_DELAY)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.6)
	light.light_energy = 0.0
	light.omni_range = 6.0
	light.position = Vector3(0.0, 2.5, 1.0)
	add_child(light)
	var glow := create_tween()
	glow.tween_property(light, "light_energy", 1.2, 2.5)
	glow.tween_property(light, "light_color", STATUE_GLOW, STATUE_TIME)
	var wait := create_tween()
	wait.tween_interval(STATUE_DELAY)
	wait.tween_callback(_turn_to_glass)


## Огонь духа на молоте гаснет.
func _douse_hammer() -> void:
	for child in hammer_head.get_children():
		if child is CPUParticles3D:
			(child as CPUParticles3D).emitting = false
		elif child is OmniLight3D:
			create_tween().tween_property(child, "light_energy", 0.0, 0.8)


## Тело стекленеет снизу вверх: искры инея и треск, в конце блик — статуя готова, отзвуки летят.
func _turn_to_glass() -> void:
	Sfx.play(&"glass_crack", global_position, 2.0)
	var glass := _glass_materials()
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void: _glaze(glass, t), 0.0, 1.0, STATUE_TIME).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		statue = true
		Sfx.play(&"glass_glint", global_position, 2.0)
		HitSpark.spawn(get_parent(), global_position + Vector3(0.0, 1.6, -0.4), STATUE_GLOW, 30))
	tween.tween_interval(STATUE_LOOT_DELAY)
	tween.tween_callback(_drop_loot)
	var frost := create_tween()
	for i in 5:
		frost.tween_interval(STATUE_TIME / 5.0)
		frost.tween_callback(func() -> void:
			HitSpark.spawn(get_parent(), global_position + Vector3(randf_range(-0.8, 0.8), lerpf(0.2, 2.6, i / 4.0), -0.4), STATUE_COLOR, 10))


## Своя копия материала у каждой части тела: [материал, цвет до стекла, шероховатость до стекла].
func _glass_materials() -> Array:
	var result := []
	for node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not mesh.visible or mesh in eyes:
			continue
		var base := mesh.material_override as StandardMaterial3D
		if base == null and mesh.mesh:
			base = mesh.mesh.surface_get_material(0) as StandardMaterial3D
		var glass := base.duplicate() as StandardMaterial3D if base else StandardMaterial3D.new()
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		glass.emission_enabled = true
		glass.rim_enabled = true
		mesh.material_override = glass
		result.append([glass, glass.albedo_color, glass.roughness, glass.emission, glass.emission_energy_multiplier])
	return result


func _glaze(glass: Array, t: float) -> void:
	for part: Array in glass:
		var material: StandardMaterial3D = part[0]
		material.albedo_color = (part[1] as Color).lerp(STATUE_COLOR, t)
		material.roughness = lerpf(part[2], 0.06, t)
		material.metallic = 0.4 * t
		material.rim = t
		material.emission = (part[3] as Color).lerp(STATUE_GLOW, t)
		material.emission_energy_multiplier = lerpf(part[4], 0.35, t)


## Статуя готова: отзвуки летят к герою, мастерство засчитано, у статуи появляется отзвук босса.
func _drop_loot() -> void:
	_place_loot()
	GameState.set_flag(loot_flag)
	Events.enemy_killed.emit(self)


## Отзвук босса — перед статуей, в плоскости героя, со стороны, куда она смотрит: статую
## можно пройти насквозь, но поднимать лут удобнее перед ней.
func _place_loot() -> void:
	for node in get_parent().get_children():
		var pickup := node as ItemPickup
		if pickup and pickup.appear_flag == loot_flag:
			pickup.global_position = Vector3(global_position.x + facing * LOOT_AHEAD, global_position.y, 0.0)


## Побеждён раньше: на его месте стоит на коленях стеклянная статуя.
func _stand_as_statue() -> void:
	state = State.DEAD
	statue = true
	remove_from_group("enemy")
	collision_layer = 0
	collision_mask = 1
	hurtbox.set_deferred("monitorable", false)
	_spirit_glow(false)
	visual.position.y = KNEEL_Y
	body_mesh.rotation.z = KNEEL_TILT
	hammer.rotation.z = POSE_KNEEL - 0.4
	hammer.position.z = 0.75 * facing
	body_color = HUMAN_COLOR
	_material.albedo_color = HUMAN_COLOR
	_material.emission = Color.BLACK
	if model:
		# Манекен — на колене, молот в руке (кадр сцены держится и без физики).
		model.update(0.0)
	_glaze(_glass_materials(), 1.0)
	set_physics_process(false)
	# Ушёл из комнаты, пока стекленел: отзвуки — сейчас.
	if not GameState.has_flag(loot_flag):
		_drop_loot.call_deferred()
	else:
		_place_loot.call_deferred()


func _on_hurt(hitbox: Hitbox) -> void:
	if _scene_running or state == State.DORMANT:
		return
	var reeling := state == State.STAGGER
	super(hitbox)
	if state == State.DEAD or health.is_dead():
		return
	# Сбитая стойкость: Кузнец на колене — время добить. Оглушён стеной (таран) — удары его не роняют, пока не сбили стойку.
	if state == State.STAGGER and (not reeling or _state_time == 0.0):
		_set_state(State.OFF_BALANCE)
	if phase == 1 and health.current <= health.max_health * PHASE_AT:
		_transition()


## Боковой в замахе: нога встаёт, потом нарастает воздух — громче всего, когда навершие проходит перед ним.
func _sweep_sound() -> void:
	var left := windup_time - _state_time
	if not _sweep_stepped and left <= SWEEP_FOOT:
		_sweep_stepped = true
		Sfx.play(&"smith_step", _sole(true), SWEEP_STEP_DB)
	if _sweep_voice == null and left <= SWEEP_LOUD - SWEEP_PASS:
		_sweep_voice = Sfx.play(&"smith_sweep", global_position, SWEEP_DB)


# --- Таран -----------------------------------------------------------------------

## Вид тарана — случайно, но не больше двух одинаковых подряд.
func _pick_ram() -> void:
	var low := randf() < 0.5
	if low == _ram_low and _ram_same >= 2:
		low = not low
	_ram_same = _ram_same + 1 if low == _ram_low else 1
	_ram_low = low


## Замах: пятится и упирается ногой, осев, решает, куда и сколько бежать.
func _ram_windup(delta: float) -> void:
	var plant := windup_time * RAM_PLANT
	if not _ram_warned:
		_ram_warned = true
		# Во второй фазе замах короче: звук начинается позже, чтобы удар ноги в нём совпал с ногой.
		_ram_voice = Sfx.play(&"smith_stamp", global_position, 0.0, maxf(RAM_PLANT_HEARD - plant + _state_time, 0.0))
	if not _ram_planted and _state_time >= plant:
		_ram_planted = true
		Events.camera_shake_requested.emit(0.35, 0.25)
		EarthBurst.spawn(get_parent(), _sole(true), 0.8 * RAM_SIZE)
	if _ram_stamped:
		return
	if _player and absf(_player.global_position.x - global_position.x) > 0.1:
		facing = signf(_player.global_position.x - global_position.x)
	if _state_time < windup_time * RAM_STAMP * 0.6:
		# Плюс то, что за такт съест торможение замаха.
		velocity.x = -facing * (RAM_BACK + 30.0 * delta)
	if _state_time < windup_time * RAM_STAMP:
		return
	_ram_stamped = true
	var ahead := absf(_player.global_position.x - global_position.x) if _player else RAM_MIN
	_ram_left = clampf(ahead + RAM_PAST, RAM_MIN, RAM_MAX)


## Точка на полу под стопой (правая или левая); без модели — под ним самим.
func _sole(right: bool) -> Vector3:
	var at := global_position
	if model and model.hero and model.hero.skeleton:
		var bones: Skeleton3D = model.hero.skeleton
		var bone := bones.find_bone("RightFoot" if right else "LeftFoot")
		if bone >= 0:
			at = bones.global_transform * bones.get_bone_global_pose(bone).origin
	return Vector3(at.x, global_position.y, at.z)


## Секунда клипа, когда в беге встаёт шаг номер n.
func _ram_fall(n: int) -> float:
	var falls: Array = RAM_FALLS[1 if _ram_low else 0]
	return falls[n] if n < falls.size() else falls[-1] + RAM_TREAD * (n - falls.size() + 1)


func _ram_run(delta: float) -> void:
	var speed := lerpf(RAM_FROM, RAM_SPEED, minf(_state_time / RAM_ACCEL, 1.0)) * statuses.time_mult()
	velocity.x = facing * speed
	_ram_left -= speed * delta
	if (LOW_RUN if _ram_low else RAM_RUN) + _state_time * RAM_PACE >= _ram_fall(_ram_steps):
		var foot := _sole(_ram_steps % 2 == 0)
		var heavy := mini(_ram_steps, RAM_STEP_DB.size() - 1)
		Sfx.play(&"smith_step", foot, RAM_STEP_DB[heavy])
		Events.camera_shake_requested.emit(0.14 + 0.03 * heavy, 0.12)
		EarthBurst.spawn(get_parent(), foot, (0.8 + 0.12 * heavy) * RAM_SIZE)
		_ram_steps += 1
	var wall := _state_time > 0.1 and _blocked_by_world()
	if wall and not _ram_hit:
		_ram_crash()
	elif wall or _ram_left <= 0.0:
		_set_state(State.RECOVER)


## Влетел в стену: оглушён и отшатывается — награда за то, что герой заманил его к краю арены.
func _ram_crash() -> void:
	stagger_time = RAM_STUN
	_set_state(State.STAGGER)
	velocity.x = -facing * RAM_REBOUND
	Events.camera_shake_requested.emit(0.8, 0.4)
	HitStop.stop(0.08)
	Sfx.play(&"smith_ram_wall", global_position, 3.0)
	HitSpark.spawn(get_parent(), global_position + Vector3(facing * 0.9, 1.6, 0.0), Color(0.62, 0.56, 0.85), 40)
	for arena in get_tree().get_nodes_in_group("boss_arena"):
		arena.flare()


func _on_ram_landed(_hurtbox: Hurtbox) -> void:
	if state == State.ATTACK and _blow == Blow.RAM:
		_ram_hit = true
		_ram_left = minf(_ram_left, RAM_AFTER_HIT)
		Events.camera_shake_requested.emit(0.5, 0.25)


# --- Приёмы ----------------------------------------------------------------------

## Руки духа: под героем светится круг, потом из земли бьёт костяная рука. Дважды подряд, с разных сторон.
func _cast_hands() -> void:
	for i in 2:
		if _player == null or state == State.DEAD:
			return
		var at := Vector3(_player.global_position.x, global_position.y, 0.0)
		SpiritHand.rise(get_parent(), at, hand_strike, facing if i == 0 else -facing, HAND_DAMAGE)
		await get_tree().create_timer(HAND_GAP[hand_strike]).timeout


## Кольцо пыли (или духа) от удара: растёт и гаснет.
func _ring(at: Vector3, color: Color, radius: float) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, 0.6)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.material = material
	ring.mesh = torus
	get_parent().add_child(ring)
	ring.global_position = at
	ring.scale = Vector3(0.3, 0.3, 0.3)
	var tween := ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(radius, 1.0, radius), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.5)
	tween.chain().tween_callback(ring.queue_free)


## Короткий удар кольцом вокруг (переход фазы): отбрасывает героя.
func _burst_hitbox(size: Vector3, damage: float, knockback: float) -> void:
	var hit := Hitbox.new()
	hit.collision_layer = 0
	hit.collision_mask = 1 << 1
	hit.damage = damage
	hit.knockback = knockback
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	hit.add_child(shape)
	get_parent().add_child(hit)
	hit.global_position = global_position
	hit.active = true
	var tween := hit.create_tween()
	tween.tween_interval(0.15)
	tween.tween_callback(hit.queue_free)


## Трещина в камне остаётся до перезагрузки комнаты.
func _leave_crack(at: Vector3) -> void:
	var crack := MeshInstance3D.new()
	var plate := BoxMesh.new()
	plate.size = Vector3(2.6, 0.03, 1.6)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.02, 0.02, 0.02)
	plate.material = mat
	crack.mesh = plate
	get_parent().add_child(crack)
	crack.global_position = Vector3(at.x, global_position.y + 0.02, -0.4)
	crack.rotation.y = randf_range(-0.4, 0.4)


## Волна по полу: через неё перепрыгивают.
func _spawn_wave(dir: float) -> void:
	var wave := Hitbox.new()
	wave.collision_layer = 0
	wave.collision_mask = 2
	wave.damage = WAVE_DAMAGE
	wave.knockback = 5.0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.9, 0.7, 1.2)
	shape.shape = box
	shape.position.y = 0.35
	wave.add_child(shape)
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3(0.9, 0.5, 1.0)
	var mat := StandardMaterial3D.new()
	var color := Color(1.0, 0.45, 0.15) if phase == 1 else SPIRIT_COLOR
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.5
	cube.material = mat
	mesh.mesh = cube
	mesh.position.y = 0.25
	wave.add_child(mesh)
	get_parent().add_child(wave)
	wave.global_position = Vector3(global_position.x + dir * 1.8, global_position.y, 0.0)
	wave.active = true
	var tween := wave.create_tween()
	tween.tween_property(wave, "global_position:x", wave.global_position.x + dir * WAVE_SPEED * WAVE_TIME, WAVE_TIME)
	tween.tween_callback(wave.queue_free)


## Призрачный след за головой молота в ударе.
func _afterimage() -> void:
	var copy := MeshInstance3D.new()
	copy.mesh = hammer_head.mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(SPIRIT_COLOR if phase == 2 else Color(0.8, 0.75, 0.7), 0.35)
	copy.material_override = material
	get_parent().add_child(copy)
	copy.global_transform = hammer_head.global_transform
	var tween := copy.create_tween()
	tween.tween_property(material, "albedo_color:a", 0.0, 0.22)
	tween.tween_callback(copy.queue_free)


# --- Движения своими клипами --------------------------------------------------------

## Какой клип с молотом ведёт сейчас; пусто — поза под молотом (или файла клипа нет).
func clip_name() -> StringName:
	if _scene_running or statue or model == null:
		return &""
	var clip := &""
	match state:
		State.WINDUP, State.ATTACK, State.RECOVER:
			if _blow in SLAMS:
				clip = EnemyModel.SMITH_SLAM
			elif _blow == Blow.SWEEP:
				clip = EnemyModel.SMITH_SWEEP
			elif _blow == Blow.RAM:
				if _ram_low and model.own_clips.has(EnemyModel.SMITH_RAM_LOW):
					clip = EnemyModel.SMITH_BRAKE_LOW if state == State.RECOVER else EnemyModel.SMITH_RAM_LOW
				else:
					clip = EnemyModel.SMITH_BRAKE if state == State.RECOVER else EnemyModel.SMITH_RAM
			elif _blow == Blow.LEAP:
				clip = EnemyModel.SMITH_LEAP
			elif _blow == Blow.HANDS and _cast_clip():
				clip = EnemyModel.SMITH_CAST
			elif state == State.RECOVER:
				# Руки из земли: молот — обратно в стойку.
				clip = EnemyModel.SMITH_GUARD
		State.CHASE, State.PATROL, State.INVESTIGATE:
			if (_turn_t >= 0.0 or (_turn_tail >= 0.0 and not _walking)) and _turn_clip():
				clip = EnemyModel.SMITH_TURN
			elif not seated or _engaged:
				clip = EnemyModel.SMITH_WALK if _walking else EnemyModel.SMITH_GUARD
		State.STAGGER:
			clip = EnemyModel.SMITH_STAGGER
		State.OFF_BALANCE:
			# Стойка сбита: отшатнулся, потом колено.
			if _state_time < STUMBLE_TIME:
				clip = EnemyModel.SMITH_STAGGER
	return clip if model.own_clips.has(clip) else &""


## Где клип должен быть через after секунд (с клипа); −1 — сейчас ведёт не клип.
func clip_at(after := 0.0) -> float:
	var t := _state_time + after
	match clip_name():
		EnemyModel.SMITH_SLAM:
			return _slam_at(t)
		EnemyModel.SMITH_SWEEP:
			return _sweep_at(t)
		EnemyModel.SMITH_RAM, EnemyModel.SMITH_BRAKE:
			return _ram_at(t)
		EnemyModel.SMITH_RAM_LOW, EnemyModel.SMITH_BRAKE_LOW:
			return _ram_low_at(t)
		EnemyModel.SMITH_LEAP:
			return _leap_at(t)
		EnemyModel.SMITH_CAST:
			if state == State.RECOVER:
				return _along(CAST_BACK, t / recover_time)
			return _along(CAST_CLIP, t / windup_time) if state == State.WINDUP else _along(CAST_LEAN, t / attack_time)
		EnemyModel.SMITH_TURN:
			var at := (_turn_t if _turn_t >= 0.0 else turn_time + _turn_tail) + after
			return minf(at / turn_time * TURN_CLIP, _turn_length())
		EnemyModel.SMITH_WALK:
			return fposmod(_walk_t + after * _walk_pace(), WALK_CYCLE)
		EnemyModel.SMITH_GUARD:
			return fposmod(_guard_t + after, GUARD_CYCLE)
		EnemyModel.SMITH_STAGGER:
			if state == State.OFF_BALANCE:
				return lerpf(REEL_FROM, REEL_LOW, clampf(t / STUMBLE_TIME, 0.0, 1.0))
			return lerpf(REEL_FROM, REEL_UP, clampf(t / stagger_time, 0.0, 1.0))
	return -1.0


func _turn_clip() -> bool:
	return model != null and model.own_clips.has(EnemyModel.SMITH_TURN)


func _turn_length() -> float:
	return model.hero.anim.get_animation(EnemyModel.SMITH_TURN).length


## Разворот клипом: тело поворачивается по таблице из ролика, тяжёлые шаги слышны.
func _turn_body(delta: float) -> void:
	if _turn_t < 0.0 or clip_name() != EnemyModel.SMITH_TURN:
		if _turn_tail >= 0.0:
			_turn_tail += delta
			_guard_t = 0.0
			# Сбили на полпути — или клип доиграл до стойки.
			if facing == _turn_from or (turn_time + _turn_tail) / turn_time * TURN_CLIP >= _turn_length():
				_turn_tail = -1.0
		body_turn.update(facing, TURN_CATCH, delta)
		return
	var x := clampf(_turn_t / turn_time, 0.0, 1.0)
	_turn_from = facing
	_turn_tail = 0.0
	body_turn.lead(facing, PI * _along(TURN_YAW, x))
	for fall: Array in TURN_FALLS:
		if x >= fall[0] and x - delta / turn_time < fall[0]:
			Sfx.play(&"smith_step", _sole(fall[1]), WALK_STEP_DB)


## Темп шага: сколько секунд клипа проходит за секунду. Пятится — клип назад.
func _walk_pace() -> float:
	return velocity.x * facing * statuses.speed_mult() / WALK_STRIDE


func _update_steps(delta: float) -> void:
	var was := _walking
	_walking = absf(velocity.x) > (WALK_UNTIL if was else WALK_FROM)
	if _walking and not was:
		_walk_t = WALK_START
	var way := _walk_pace() * delta
	if _walking:
		_hear_steps(way)
	_walk_t = fposmod(_walk_t + way, WALK_CYCLE)
	_guard_t = fposmod(_guard_t + delta, GUARD_CYCLE)


## Стопа легла на землю за этот такт — шаг слышен. Только в ходьбе: у приёмов шаги свои.
func _hear_steps(way: float) -> void:
	if state not in [State.PATROL, State.CHASE] or not is_on_floor():
		return
	var falls: Array = WALK_FALLS if way >= 0.0 else WALK_LIFTS
	for foot in 2:
		var left := fposmod((falls[foot] - _walk_t) * signf(way), WALK_CYCLE)
		if left > 0.0 and left <= absf(way):
			Sfx.play(&"smith_step", _sole(foot == 0), WALK_STEP_DB)


## Кадр клипа по доле состояния x: table — строки [доля, секунда клипа] по порядку, между ними ровно.
static func _along(table: Array, x: float) -> float:
	for i in range(1, table.size()):
		if x <= table[i][0]:
			return remap(x, table[i - 1][0], table[i][0], table[i - 1][1], table[i][1])
	return table[-1][1]


## Боковой: навершие проходит перед ним, пока включён хитбокс.
func _sweep_at(t: float) -> float:
	match state:
		State.WINDUP:
			return _along(SWEEP_QUICK if _quick else SWEEP_WINDUP, t / windup_time)
		State.ATTACK:
			return lerpf(SWEEP_HIT, SWEEP_PAST, clampf(t / attack_time, 0.0, 1.0))
	if _chain.size() > 1:
		# В серии молот остаётся там, куда его унесло, — следующий удар начинается оттуда.
		return lerpf(SWEEP_PAST, SWEEP_HOLD, clampf(t / recover_time, 0.0, 1.0))
	return _along(SWEEP_AFTER, t / recover_time)


func _sweep_clip() -> bool:
	return model != null and model.own_clips.has(EnemyModel.SMITH_SWEEP)


## Шаг бокового на следующий такт — в темп клипу, чтобы стопы не ехали. Замах следующего в серии назад не двигает.
func _sweep_step(delta: float) -> void:
	var way := _along(SWEEP_STEP, clip_at(delta)) - _along(SWEEP_STEP, clip_at())
	if is_zero_approx(way) or (way < 0.0 and state != State.RECOVER):
		return
	var speed := way * SWEEP_SIZE * (SWEEP_REACH if way > 0.0 else 1.0) / delta
	# Плюс то, что за такт съест торможение.
	velocity.x = facing * (speed + signf(speed) * (20.0 if state == State.ATTACK else 30.0) * delta)


## Таран: удар ногой — на доле RAM_STAMP замаха; бег — в темп земле (RAM_PACE), пока бежит; дальше тормозит.
func _ram_at(t: float) -> float:
	match state:
		State.WINDUP:
			return _along(RAM_CLIP, t / windup_time)
		State.ATTACK:
			var at := RAM_RUN + t * RAM_PACE
			return at if at < RAM_RUN_END else RAM_RUN_END - RAM_STRIDE + fmod(at - RAM_RUN_END, RAM_STRIDE)
	return _along(RAM_AFTER, t / recover_time)


## Второй таран: бега снято 4,4 с — на самый долгий разбег хватает без повтора.
func _ram_low_at(t: float) -> float:
	match state:
		State.WINDUP:
			return _along(LOW_CLIP, t / windup_time)
		State.ATTACK:
			return LOW_RUN + t * RAM_PACE
	return _along(LOW_AFTER, t / recover_time)


## Прыжок: в воздухе — по времени полёта, а нижний кадр ждёт пола (внизу может оказаться яма); дальше — от приземления.
func _leap_at(t: float) -> float:
	match state:
		State.WINDUP:
			return _along(LEAP_CLIP, t / windup_time)
		State.ATTACK:
			if _leap_down < 0.0:
				return _along(LEAP_FLIGHT, t)
			return lerpf(LEAP_LANDED, LEAP_HIT, clampf((t - _leap_down) / LEAP_SLAM, 0.0, 1.0))
	return _along(LEAP_AFTER, t / recover_time)


## Удар сверху: навершие приходит в пол ровно к концу замаха — тогда же включается хитбокс и бьёт волна.
func _slam_at(t: float) -> float:
	match state:
		State.WINDUP:
			var fall := minf(CLIP_FALL, windup_time * 0.5)
			var held := HELD_EXTRA if _blow == Blow.SLAM_HELD else 0.0
			var raise := windup_time - fall - held
			var top := CLIP_TOP - (HELD_DRIFT if held > 0.0 else 0.0)
			if t < raise:
				return lerpf(CLIP_HIT + attack_time, top, smoothstep(0.0, 1.0, t / raise)) if _quick else lerpf(CLIP_FROM, top, t / raise)
			if t < raise + held:
				return lerpf(top, CLIP_TOP, (t - raise) / held)
			return lerpf(CLIP_TOP, CLIP_HIT, clampf((t - (windup_time - fall)) / fall, 0.0, 1.0))
		State.ATTACK:
			return CLIP_HIT + t
		State.RECOVER:
			var lies := recover_time * LIES_SHARE
			var lying := CLIP_HIT + attack_time
			if t < lies:
				# В «лежит» он почти не движется.
				return lerpf(lying, CLIP_LIES, t / lies)
			return lerpf(CLIP_LIES, CLIP_UP, minf((t - lies) / (recover_time - lies), 1.0))
	return -1.0


# --- Каждый кадр -----------------------------------------------------------------

func _update_extra(delta: float) -> void:
	if not seated and not _engaged and _player and state != State.DORMANT and _sees_player(detect_range, false):
		_engaged = true
		Events.boss_engaged.emit(self)
	if state == State.ATTACK:
		match _blow:
			Blow.RAM:
				_ram_run(delta)
			Blow.LEAP:
				_leap_run()
		_trail_t -= delta
		if _trail_t <= 0.0 and _blow not in [Blow.RAM, Blow.HANDS]:
			_trail_t = 0.03
			_afterimage()
	elif state == State.WINDUP and _blow == Blow.RAM:
		_ram_windup(delta)
	elif state == State.WINDUP and _blow == Blow.SWEEP:
		_sweep_sound()
	elif state == State.WINDUP and _blow == Blow.LEAP:
		var left := windup_time - _state_time
		if _heave == null and left <= HEAVE_BEFORE:
			_heave = GroundHeave.spawn(get_parent(), global_position, HEAVE_POWER, HEAVE_BEFORE, SPIRIT_COLOR if phase == 2 else Color.BLACK)
		if _launch_voice == null and left <= LAUNCH_LOUD:
			_launch_voice = Sfx.play(&"smith_launch", global_position, LAUNCH_DB)
	if _blow == Blow.SWEEP and _sweep_clip() and state in [State.WINDUP, State.ATTACK, State.RECOVER]:
		_sweep_step(delta)
	_update_steps(delta)
	# Модель стоит глубже героя (Visual в сцене), молот — между ними, куда бы босс ни смотрел.
	hammer.position.z = 0.75 * facing
	if _scene_running or state == State.DORMANT or state == State.DEAD:
		return
	if model and model.clip_leads:
		# Молот ведёт клип.
		return
	var down := POSE_FLOOR if _blow in [Blow.SLAM, Blow.SLAM_HELD, Blow.SLAM_BIG, Blow.LEAP] else POSE_SWEPT
	# Есть клип стойки — и без него (вздрогнул, добивание) молот не за спиной.
	var rest := POSE_SHOULDER if model and model.own_clips.has(EnemyModel.SMITH_GUARD) else POSE_DRAG
	var pose := rest
	var speed := 5.0
	match state:
		State.WINDUP:
			# Тяжело поднимает и держит наверху.
			match _blow:
				Blow.SWEEP: pose = POSE_BACK
				# Таран без клипа: молот на плечо.
				Blow.RAM: pose = POSE_SHOULDER
				Blow.SLAM, Blow.SLAM_HELD, Blow.SLAM_BIG:
					# Сперва на плечо, потом над головой; следующий в серии — сразу от пола вверх.
					pose = POSE_SHOULDER if not _quick and _state_time < windup_time * SHOULDER_SHARE else POSE_OVERHEAD
				_: pose = POSE_OVERHEAD
			speed = 3.0
		State.ATTACK:
			pose = POSE_SHOULDER if _blow == Blow.RAM else (POSE_OVERHEAD if _blow in [Blow.LEAP, Blow.HANDS] else down)
			speed = 40.0
		State.RECOVER:
			# Молот лежит, где упал, потом его с трудом вытаскивают.
			pose = down if _blow != Blow.RAM and _state_time < recover_time * LIES_SHARE else rest
			speed = 3.0
		State.OFF_BALANCE:
			pose = POSE_KNEEL
			speed = 6.0
	# Наклон плоскости удара (крест): держится, пока молот не потащат обратно за спину.
	var tilt := _tilt if state in [State.WINDUP, State.ATTACK] or (state == State.RECOVER and _state_time < recover_time * LIES_SHARE) else 0.0
	hammer.rotation.x = lerpf(hammer.rotation.x, tilt, 1.0 - exp(-speed * delta))
	hammer.rotation.y = lerpf(hammer.rotation.y, 0.0, 1.0 - exp(-speed * delta))
	# Слепота: молот в одной руке навершием в землю — позу ведёт Dummy._update_arms.
	if state == State.BLINDED:
		return
	hammer.rotation.z = lerpf(hammer.rotation.z, pose, 1.0 - exp(-speed * delta))
