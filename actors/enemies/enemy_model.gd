class_name EnemyModel
extends Node3D
## Враг на манекене героя (§3.3, 2026-11-09): тот же гуманоид и те же клипы Quaternius, что у героя
## (HeroModel), — другой цвет и свои черты на костях. Пока так выглядят солдат и вампир.
## Модель только показывает: столкновения, хитбоксы и тайминги — у Dummy.
##
## Облик (look): солдат — шлем и меч в правой руке; вампир — бледный, плащ, высокий воротник,
## красные глаза, без оружия (когти). Тело красится материалом врага (Dummy._material) — оно
## наливается красным в замахе и вспыхивает от удара, как примитив.
##
## Слепота (§6.2): отшатнулся (Hit_Head), дальше обе кисти у глаз — их ведёт TwoBoneIK3D поверх
## клипа; меч ложится вдоль кисти и предплечья. Вампир шатается (Idle_Shield_Break).
##
## Кузнец — проклятый человек в 1.6 раза выше, движется медленнее. Клипов двуручного молота
## в наборах нет — позу он строит сам, по углу молота (его ведёт Blacksmith): SMITH_POSES — где
## правая ладонь, куда смотрят локти, как согнут и развёрнут корпус, насколько присел и широко
## стоит. Тело и ноги ставит SmithBody поверх клипа, кисти ведёт IK, локти — к своим полюсам;
## GripHands разворачивает кулак поперёк рукояти, и молот ложится в ладонь правой кисти
## по итоговой позе скелета — оружие всегда в руке. Тащит молот за спиной — одной рукой,
## поднял — двумя; чем выше молот, тем ближе левая кисть подъезжает к правой по древку.
## Ходит тяжёлым шагом проклятого (Zombie_Walk_Fwd), таран — бегом. Сцены (сидит на камне,
## на колене) — клипами по Dummy._model_pose().
##
## Вампир перед превращением в мышь (Vampire): глаза разгораются (eyes_flare), руки раскинуты, плащ
## раскрыт крыльями (spread) — перепонка от кисти до колена, строится по костям после IK.

const SOLDIER := &"soldier"
const VAMPIRE := &"vampire"
const BLACKSMITH := &"blacksmith"
## Утопленник (§8.9): скелет в ржавом шлеме, меч и заросший щит; ходит шагом проклятого
## (Zombie_Walk_Fwd), щит на подходе поднят — левая рука из клипа щитовой стойки.
const DROWNED := &"drowned"
## Недавно обращённый оборотень: своя модель и свой риг (2027-01-01, tools/characters/werewolf: build_werewolf.py),
## движения из роликов. Что он играет, решает сам Werewolf (_model_pose, _model_span).
const WEREWOLF_YOUNG := &"werewolf_young"
## Ползун (Creep, 2026-11-29): чужая модель (CGTrader, andriichykrii, Royalty Free no AI — docs/LICENSES.md) со своим
## скелетом и клипами автора. Скелет приведён к иерархии человека (tools/characters/rig/creep_prepare.py), кости
## при импорте названы по гуманоидному профилю (creep_bone_map.tres) — недостающие клипы (вздрог от добивания и т. п.)
## берутся у манекена. .glb не в git (лицензия): собирается скриптом из скачанного архива.
const CREEP := &"creep"
## Облики со своей моделью: .glb со скелетом (GeneralSkeleton после импорта с картой костей).
const OWN_MODELS := {
	WEREWOLF_YOUNG: "res://assets/characters/werewolf_young/werewolf_young.glb",
	CREEP: "res://assets/characters/creep/creep.glb",
	# Безмолвный Кузнец (2026-11-17): A-поза по листу автора → TRELLIS → авториг Mixamo; рост модели 1,85 м, ×SIZE.
	BLACKSMITH: "res://assets/characters/silent_smith/silent_smith.glb",
}
## Сила блика у ткани своей модели с размеченными материалами (0,5 — обычная): цвет там почти чёрный, и обычный
## блик красит его в серый. Железа не касается. Из .glb Godot это число не берёт.
## Второе число — кожа (отдельный материал `leather`, body_materials.py): слегка лоснится.
const SPECULAR := {BLACKSMITH: Vector2(0.12, 0.3)}
## Торс своей модели толще манекена — руки из клипов уходят в тело; ArmRoom отводит их на край.
## Полуоси торса вбок и вперёд-назад, доли длины таз → шея (замер по сетке в Blender).
const ARM_ROOM := {}
## Свои клипы облика (2026-11-16): звериные клипы Mixamo вместо человеческих. Имя в библиотеке → файл
## в MIXAMO (папка не в git — лицензия Adobe) и обработка: loop — по кругу; ground — таз не выше начала
## (высоту прыжка даёт физика врага). Шаг корня снят. Файла нет — остаётся клип манекена.
## «@Имя» — клип из самой модели (.glb с анимациями); третьим и четвёртым — отрезок клипа, с и по (с):
## у Creep в одном клипе автора удар повторён несколько раз.
const MIXAMO := "res://assets/characters/anims/mixamo/%s.fbx"
## Движения Кузнеца (video2rig, 2026-12-22: MiniMax H3 → подгонка → tools/characters/video2rig/export_clip.py).
## Режим prop — кости и молот вместе: молот ведёт дорожка узла HammerGrip. Какой клип и какой его кадр — Blacksmith.clip_name/clip_at.
const SMITH_SLAM := &"Smith_Slam"
const SMITH_SWEEP := &"Smith_Sweep"
const SMITH_RAM := &"Smith_Ram"
## Конец того же клипа под своим именем: из бега в торможение — плавный переход, а не перемотка.
const SMITH_BRAKE := &"Smith_Brake"
## Второй таран, молот поперёк груди, и его торможение.
const SMITH_RAM_LOW := &"Smith_Ram_Low"
const SMITH_BRAKE_LOW := &"Smith_Brake_Low"
## Прыжок второй фазы: замах от земли, полёт, удар в выпаде.
const SMITH_LEAP := &"Smith_Leap"
## Зовёт руки духа: вбил конец рукояти в землю и держит молот отвесно.
const SMITH_CAST := &"Smith_Cast"
const SMITH_STAGGER := &"Smith_Stagger"
## Между ударами (2026-12-22): стоит и идёт с молотом перед собой — по кругу (prop_loop), вместо волока за спиной.
const SMITH_GUARD := &"Smith_Guard"
const SMITH_WALK := &"Smith_Walk"
const SMITH_TURN := &"Smith_Turn"
## Движения оборотня (video2rig, 2027-01-01: tools/characters/video2rig/werewolf/moves.sh → tools/characters/werewolf/to_game.py):
## стойка и четвереньки (по кадру), бег и подкрадывание по кругу, разворот, опустился, поднялся, удары, прыжки.
const WOLF_STAND := &"Wolf_Stand"
const WOLF_FOURS := &"Wolf_Fours"
const WOLF_RUN := &"Wolf_Run"
const WOLF_STALK := &"Wolf_Stalk"
const WOLF_TURN := &"Wolf_Turn"
const WOLF_DROP := &"Wolf_Drop"
const WOLF_RISE := &"Wolf_Rise"
const WOLF_SWIPE := &"Wolf_Swipe"
const WOLF_LOW := &"Wolf_Low"
const WOLF_BITE := &"Wolf_Bite"
const WOLF_COMBO := &"Wolf_Combo"
const WOLF_LEAP := &"Wolf_Leap"
const WOLF_POUNCE := &"Wolf_Pounce"
const WOLF_ROAR := &"Wolf_Roar"
const WOLF_DODGE := &"Wolf_Dodge"
const WOLF_HIT := &"Wolf_Hit"
const WOLF_DEATH := &"Wolf_Death"
const WOLF_MAUL := &"Wolf_Maul"
const OWN_CLIPS := {
BLACKSMITH: {
	SMITH_SLAM: ["res://assets/characters/silent_smith/clips/smith_overhead.glb", "prop"],
	SMITH_SWEEP: ["res://assets/characters/silent_smith/clips/smith_sweep.glb", "prop"],
	SMITH_RAM: ["res://assets/characters/silent_smith/clips/smith_ram.glb", "prop"],
	SMITH_BRAKE: ["res://assets/characters/silent_smith/clips/smith_ram.glb", "prop"],
	SMITH_RAM_LOW: ["res://assets/characters/silent_smith/clips/smith_ram_low.glb", "prop"],
	SMITH_BRAKE_LOW: ["res://assets/characters/silent_smith/clips/smith_ram_low.glb", "prop"],
	SMITH_LEAP: ["res://assets/characters/silent_smith/clips/smith_leap.glb", "prop"],
	SMITH_CAST: ["res://assets/characters/silent_smith/clips/smith_cast.glb", "prop"],
	SMITH_STAGGER: ["res://assets/characters/silent_smith/clips/smith_stagger.glb", "prop"],
	SMITH_GUARD: ["res://assets/characters/silent_smith/clips/smith_guard.glb", "prop_loop"],
	SMITH_WALK: ["res://assets/characters/silent_smith/clips/smith_walk.glb", "prop_loop"],
	SMITH_TURN: ["res://assets/characters/silent_smith/clips/smith_turn.glb", "prop"],
},
CREEP: {
	&"Idle": ["@Idle1", "loop"],
	&"Walk": ["@Walk1", "loop"],
	&"Jog_Fwd": ["@Walk2", "loop"],
	&"Death01": ["@Death", ""],
	&"Hit_Chest": ["@Damage", ""],
	&"Creep_Punch": ["@Punch", "", 0.0, 1.2],
	&"Creep_Bite": ["@Bite", "", 0.0, 1.68],
	&"Creep_Roar": ["@Roar", ""],
	&"Creep_Eat": ["@Eating", "loop"],
	&"Creep_Sleep": ["@Sleep", "loop"],
	&"Creep_Wake": ["@Sleep_finish", ""],
	&"Creep_Sniff": ["@Sniff", "loop"],
	&"Creep_Crouch": ["@Crouch", "loop"],
	&"Creep_Drop": ["@JumpIn", ""],
	&"Creep_Leap_Away": ["@JumpOut", ""],
},
WEREWOLF_YOUNG: {
	WOLF_STAND: ["res://assets/characters/werewolf_young/clips/wolf_idle.glb", "prop_loop"],
	WOLF_FOURS: ["res://assets/characters/werewolf_young/clips/wolf_leap_fours.glb", "prop_still"],
	WOLF_RUN: ["res://assets/characters/werewolf_young/clips/wolf_run.glb", "prop_loop"],
	WOLF_STALK: ["res://assets/characters/werewolf_young/clips/wolf_stalk.glb", "prop_loop"],
	WOLF_TURN: ["res://assets/characters/werewolf_young/clips/wolf_turn.glb", "prop"],
	WOLF_DROP: ["res://assets/characters/werewolf_young/clips/wolf_drop.glb", "prop"],
	WOLF_RISE: ["res://assets/characters/werewolf_young/clips/wolf_rise.glb", "prop"],
	WOLF_SWIPE: ["res://assets/characters/werewolf_young/clips/wolf_swipe.glb", "prop"],
	WOLF_LOW: ["res://assets/characters/werewolf_young/clips/wolf_low.glb", "prop"],
	WOLF_BITE: ["res://assets/characters/werewolf_young/clips/wolf_bite.glb", "prop"],
	WOLF_COMBO: ["res://assets/characters/werewolf_young/clips/wolf_combo.glb", "prop"],
	WOLF_LEAP: ["res://assets/characters/werewolf_young/clips/wolf_leap.glb", "prop"],
	WOLF_POUNCE: ["res://assets/characters/werewolf_young/clips/wolf_leap_fours.glb", "prop"],
	WOLF_ROAR: ["res://assets/characters/werewolf_young/clips/wolf_roar.glb", "prop"],
	WOLF_DODGE: ["res://assets/characters/werewolf_young/clips/wolf_dodge.glb", "prop"],
	WOLF_HIT: ["res://assets/characters/werewolf_young/clips/wolf_hit.glb", "prop"],
	WOLF_DEATH: ["res://assets/characters/werewolf_young/clips/wolf_death.glb", "prop"],
	WOLF_MAUL: ["res://assets/characters/werewolf_young/clips/wolf_maul.glb", "prop"],
}}
## Своя ходьба и бег: скорость шага клипа при темпе 1 (м/с, по сдвигу корня) и предел ускорения бега.
## Creep: клипы на месте — скорость опорной стопы (замер в Blender 2026-11-29: 2.11 м/с × рост 0.38 × 0.98).
const OWN_GAIT := {CREEP: Vector3(2.07, 2.07, 2.0)}
## Смерть своим клипом: до какой доли клипа (упал) и за сколько секунд.
const OWN_DEATH := {CREEP: Vector2(0.42, 1.0)}
## Библиотеки обликов со своими клипами — собираются один раз.
static var _own_libraries := {}
## Кости левой руки: в клипах «со щитом» их поза — из Idle_Shield.
const SHIELD_ARM: Array[String] = ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand"]
## Скорость, под которую снят шаг проклятого.
const ZOMBIE_SPEED := 1.1
## Рост облика и темп клипов: крупный — медленнее.
const SIZE := {BLACKSMITH: 1.6, WEREWOLF_YOUNG: 2.0}
const TEMPO := {BLACKSMITH: 0.75}
## Манекен (рост 1.0): высота плеча и груди, сколько от запястья до середины ладони.
const SHOULDER_Y := 1.41
const CHEST_Y := 1.27
const SHOULDER_Z := 0.19
const PALM_FROM_WRIST := 0.09
## Хват оружия — на таком расстоянии от груди в сторону молота (рост 1.0).
const GRIP_RADIUS := 0.38
## Сидит на камне (Dummy._seat_height): таз над сиденьем на столько (рост 1.0).
const SEAT_PELVIS := 0.12
## Из сцены (сидел, стоял на колене) в обычную позу — плавно, как встаёт.
const SCENE_BLEND := 0.8
## Кадр клипа Fixing_Kneeling, где стоит на колене, и переход в него.
const KNEEL_AT := 1.0
const KNEEL_BLEND := 0.3
## Клип удара по облику и доля клипа, где удар попадает (конец замаха); третьим числом — где кончается
## удар и начинается отход (по умолчанию 0.75). Свой выбор по приёму — Dummy._model_attack().
const ATTACKS := {SOLDIER: [&"Sword_Regular_A", 0.42], VAMPIRE: [&"Melee_Hook", 0.45], WEREWOLF_YOUNG: [&"Melee_Hook", 0.45],
	CREEP: [&"Creep_Punch", 0.3, 0.6]}
const JOG_SPEED := 4.0
## Критический удар: кадр клипа Hit_Chest, где грудь выбита назад сильнее всего, и доля наклона тела.
const IMPALED_AT := 0.07
const IMPALED_LEAN := 1.4
const WALK_SPEED := 1.6
## Кисти у глаз: от точки между глаз — вперёд и чуть вниз (запястье, ладонь закрывает глаза).
const PALM_AHEAD := 0.13
const PALM_DROP := 0.1
const PALM_SPREAD := 0.07
## Поза Кузнеца по углу молота (рад от вертикали, вперёд — минус; углы — Blacksmith.POSE_*), между
## строками — плавно. Поля: угол; середина правой ладони, полюс правого и левого локтя (пространство
## модели: x — вперёд, z — вправо, рост 1.0); наклон корпуса вперёд (минус — прогиб назад);
## разворот (плюс — правое плечо назад); присед; ширина шага; на сколько левая кисть выше правой
## по древку (м молота; рукоять за плечом или за спиной — кисти рядом); таз назад.
## Руки не уходят за спину дальше, чем пускает плечо: молот назад заводит разворот корпуса,
## а кисти остаются перед грудью — у правого бедра.
const SMITH_POSES := [
	# Сидит / молот в землю перед собой.
	[-2.75, Vector3(0.32, 0.9, 0.12), Vector3(0.15, 0.9, 0.55), Vector3(0.15, 0.9, -0.55), 0.45, -0.1, 0.16, 1.1, 0.5, 0.06],
	# Удар в пол: глубоко присел, сложился вперёд, руки вытянуты вниз, локти в стороны.
	[-2.1, Vector3(0.26, 0.74, 0.04), Vector3(0.2, 0.9, 0.6), Vector3(0.2, 0.9, -0.6), 0.6, -0.15, 0.26, 1.25, 0.5, 0.1],
	# Молот пронёсся вперёд: правое плечо вышло вперёд.
	[-1.9, Vector3(0.45, 1.1, 0.0), Vector3(0.2, 0.95, 0.6), Vector3(0.2, 0.95, -0.6), 0.3, -0.45, 0.13, 1.15, 0.5, 0.05],
	[-0.6, Vector3(0.3, 1.6, 0.04), Vector3(0.5, 1.45, 0.55), Vector3(0.5, 1.45, -0.55), 0.0, -0.15, 0.08, 1.05, 0.35, 0.0],
	# Над головой: прогнулся назад, локти вперёд и вверх, кисти сошлись.
	[0.35, Vector3(0.0, 1.78, 0.06), Vector3(0.45, 2.0, 0.5), Vector3(0.45, 2.0, -0.5), -0.22, 0.15, 0.06, 1.0, 0.2, -0.02],
	# На плече (Blacksmith.POSE_SHOULDER): рукоять лежит на правом наплечнике (своя модель, 2026-11-17: кисть правее
	# и выше — у манекена рукоять шла у шеи, у модели в латах проходила сквозь шлем), кисти у груди, локти вниз.
	[1.0, Vector3(0.2, 1.42, 0.38), Vector3(0.1, 0.9, 0.8), Vector3(0.35, 1.0, 0.0), 0.1, 0.35, 0.1, 1.05, 0.06, 0.02],
	# Заведён назад для бокового: плечи и таз развёрнуты, кисти у правого бедра, левая рука —
	# поперёк груди, правый локоть вниз и назад; вес на задней ноге.
	[1.7, Vector3(0.08, 0.9, 0.28), Vector3(-0.2, 0.75, 0.6), Vector3(0.4, 1.0, 0.0), 0.2, 1.25, 0.14, 1.15, 0.1, 0.03],
	# Волочит за спиной одной рукой: рука висит чуть назад, локоть сзади.
	[2.15, Vector3(-0.16, 0.84, 0.2), Vector3(-0.3, 1.0, 0.4), Vector3(-0.3, 1.0, -0.4), 0.2, 0.2, 0.06, 0.65, 0.5, 0.02],
]
## Удар наискосок (крест, Blacksmith.SLAM_TILT): от угла TILT_LOW (у пола) до TILT_HIGH (над
## головой) кисти уходят вбок на столько (на sin наклона), плечи доворачиваются на столько.
const TILT_LOW := -1.9
const TILT_HIGH := 0.35
const TILT_PALM_LOW := 0.25
const TILT_PALM_HIGH := 0.3
const TILT_TWIST := 0.7
## Двумя руками молот держат между этими углами; за ними — правой (волочит, оперся в землю).
const TWO_HANDS_FROM := -2.6
const TWO_HANDS_UNTIL := 1.95
## Как быстро тело Кузнеца входит в свою позу и отдаёт её клипу (вздрог, сцены).
const SMITH_BLEND := 5.0
## Вход в клип удара и выход из него (с), руки на выходе — быстрее (доля); начало узла HammerGrip (конец рукояти) — на столько ниже начала молота (м).
const CLIP_BLEND := 0.25
const CLIP_OUT := 0.45
## Из удара в стойку молот возвращается не быстрее стольких радиан в секунду, но не дольше предела (с).
const SETTLE_TURN := 2.4
const SETTLE_MAX := 0.7
## Отстал от удара больше чем на столько (с клипа) — ставится на место сразу.
const CLIP_DRIFT := 0.3
const CLIP_OUT_ARMS := 3.0
const HAMMER_ORIGIN := 0.27
## Дыхание в стойке: размах наклона и частота.
const BREATH := 0.03
const BREATH_RATE := 1.7
## Шаг проклятого (Zombie_Walk_Fwd) сутулит слишком: на ходу спина выпрямлена на столько,
## голова поднята — взгляд на герое.
const WALK_STRAIGHTEN := 0.4
const WALK_HEAD_UP := 0.45

var look := SOLDIER
var hero: HeroModel
## Наклон всей фигуры поверх клипа: вздрог, стойка шатающегося.
var lean: Node3D
var _enemy: Dummy
var _ik: TwoBoneIK3D
var _targets: Array[Node3D] = []
## Полюса локтей IK (под Lean): Кузнец двигает их по позе.
var _poles: Array[Node3D] = []
## Тело Кузнеца поверх клипа и его поза по углу молота в этом кадре.
var _smith: SmithBody
var _smith_pose := []
var _breath := 0.0
var _head := -1
## Кисти на костях: BoneAttachment3D идёт за позой после IK (поза кости из скелета — до неё).
var _hands: Array[Node3D] = []
var _sword: Node3D
## Щит Утопленника на левом предплечье: поднятый смотрит на героя, опущенный висит на руке.
var _shield_plate: Node3D
var _state := -1
var size := 1.0
var tempo := 1.0
## Оружие, которое держат руки модели (молот Кузнеца): узел прямо под Visual.
var _weapon: Node3D
var _grip_hands: GripHands
## Где на оружии лежит правая ладонь (пространство оружия).
var grip_at := Vector3.ZERO
## Движение клипом с молотом: ведёт ли, какой клип, насколько вошёл (_clip_share) и насколько молот довернулся до клипа
## (_clip_turn: клип сменился — снова с нуля), поворот молота на входе и перевёрнут ли он вокруг рукояти (навершие
## симметрично — берём сторону, до которой ближе).
var clip_leads := false
var _prop_clip := &""
var _clip_turn := 0.0
var _clip_share := 0.0
## За сколько входит этот клип (с).
var _clip_blend := CLIP_BLEND
var _clip_grip: Node3D
var _clip_from := Basis.IDENTITY
var _clip_flip := Basis.IDENTITY
var _clip_palm := 0.0
var _clip_gap := 0.0
var _palms: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Скелет уже обновлялся и оружие лежит в ладони (до первого обновления ладоней ещё нет).
var holding := false
var _scene_pose := &""
## Насколько поднят сидящий, чтобы таз лёг на камень, а не ушёл в него.
var _seat_lift := 0.0
## Вампир: насколько раскрыт плащ-крылья (0…1) и разгорелись глаза — ведёт Vampire.
var spread := 0.0
var eyes_flare := 0.0
var _eyes: Array[MeshInstance3D] = []
var _eye_glow: StandardMaterial3D
var _eye_light: OmniLight3D
## Плащ-крылья: перепонка в мире, точки — кости после IK (шея, плечо, локоть, кисть, бедро, колено).
var _wing_mesh: MeshInstance3D
var _wing_bones: Array = []
var _neck: Node3D
## Свои клипы облика, что нашлись на диске (OWN_CLIPS): имя → true.
var own_clips := {}
## Шаг ходьбы и бега клипов (м/с при темпе 1) и предел ускорения бега; смерть — доля клипа (0 — весь) и время.
var _gait := Vector3(WALK_SPEED, JOG_SPEED, 1.8)
var _death := Vector2(0.0, 0.5)
## Отрезок, который играет сейчас (Dummy._model_span).
var _span := []


static func build(enemy: Dummy, visual: Node3D, body_material: Material, model_look: StringName) -> EnemyModel:
	var model := EnemyModel.new()
	model.name = &"Model"
	model.look = model_look
	model._enemy = enemy
	visual.add_child(model)
	model._setup(body_material)
	return model


func _setup(body_material: Material) -> void:
	size = SIZE.get(look, 1.0)
	tempo = TEMPO.get(look, 1.0)
	lean = Node3D.new()
	lean.name = &"Lean"
	lean.scale = Vector3.ONE * size
	add_child(lean)
	hero = HeroModel.new()
	# Файла модели может не быть (Creep — не в git, лицензия): тогда враг остаётся на манекене.
	if OWN_MODELS.has(look) and ResourceLoader.exists(OWN_MODELS[look]):
		# Своя модель вместо манекена: HeroModel берёт первого ребёнка как модель, клипы — общие с манекеном.
		var own := (load(OWN_MODELS[look]) as PackedScene).instantiate() as Node3D
		# Модель с клипами (.glb с анимациями, Creep) — её плеер; клипы модели — источник «@» в OWN_CLIPS.
		var player := own.find_child("AnimationPlayer", false, false) as AnimationPlayer
		var own_lib: AnimationLibrary = null
		if player:
			own_lib = player.get_animation_library(&"")
			player.remove_animation_library(&"")
		else:
			player = AnimationPlayer.new()
			player.name = &"AnimationPlayer"
			own.add_child(player)
		player.add_animation_library(&"", _library(own_lib))
		if look == BLACKSMITH and not own_clips.is_empty():
			_clip_grip = Node3D.new()
			_clip_grip.name = &"HammerGrip"
			own.add_child(_clip_grip)
		if SPECULAR.has(look):
			for part: MeshInstance3D in own.find_children("*", "MeshInstance3D", true, false):
				for i in part.mesh.get_surface_count():
					var material := part.mesh.surface_get_material(i) as BaseMaterial3D
					var shine: Vector2 = SPECULAR[look]
					material.metallic_specular = shine.y if material.resource_name == "leather" else shine.x
		hero.add_child(own)
	lean.add_child(hero)
	var mesh := hero.find_child("Mannequin", true, false) as MeshInstance3D
	if mesh:
		mesh.set_surface_override_material(0, body_material)
		if mesh.mesh.get_surface_count() > 1:
			mesh.set_surface_override_material(1, _flat(Color(0.12, 0.1, 0.1) if look == VAMPIRE else Color(0.22, 0.23, 0.26)))
	_head = hero.skeleton.find_bone("Head")
	_hands = [hero.hand.get_parent() as Node3D, _bone("LeftHand")]
	_dress()
	if ARM_ROOM.has(look):
		# До IK: кисти у глаз (слепота) ведёт IK уже от отведённых плеч.
		var room := ArmRoom.new()
		room.name = &"ArmRoom"
		room.side_radius = ARM_ROOM[look].x
		room.depth_radius = ARM_ROOM[look].y
		hero.skeleton.add_child(room)
	if look == BLACKSMITH:
		# До IK рук: руки тянутся уже от согнутого корпуса.
		_smith = SmithBody.new()
		_smith.name = &"SmithBody"
		_smith.model_space = lean
		hero.skeleton.add_child(_smith)
	_rig_ik()
	if own_clips.has(&"Walk") and OWN_GAIT.has(look):
		_gait = OWN_GAIT[look]
	if own_clips.has(&"Death01") and OWN_DEATH.has(look):
		_death = OWN_DEATH[look]
	_weapon = _enemy._grip
	if _weapon:
		# Кулак поперёк рукояти — после IK; оружие в ладони — по итоговой позе, как скелет обновился.
		_grip_hands = GripHands.new()
		_grip_hands.name = &"GripHands"
		hero.skeleton.add_child(_grip_hands)
		if _clip_grip:
			_grip_hands.before = _clip_hold
		grip_at = _enemy._grip_points()[0]
		# Кости сглаживание физики не ждут, а оружие отставало от рук на кадр.
		_weapon.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		hero.skeleton.skeleton_updated.connect(_weapon_to_hand)


## Библиотека клипов своей модели: клипы манекена, поверх — свои клипы облика (OWN_CLIPS), если есть файлы.
## Своя копия библиотеки: замена Idle и прочих не трогает героя и других врагов.
func _library(own_lib: AnimationLibrary = null) -> AnimationLibrary:
	var base := HeroModel.clip_library()
	if not OWN_CLIPS.has(look):
		return base
	if not _own_libraries.has(look):
		var lib := AnimationLibrary.new()
		for name in base.get_animation_list():
			lib.add_animation(name, base.get_animation(name))
		var found := {}
		for name: StringName in OWN_CLIPS[look]:
			var entry: Array = OWN_CLIPS[look][name]
			var clip: Animation
			var source: String = entry[0]
			if source.begins_with("@"):
				clip = _model_clip(own_lib, source.substr(1), entry[1], entry[2] if entry.size() > 3 else 0.0, entry[3] if entry.size() > 3 else 0.0)
			elif String(entry[1]).begins_with("prop"):
				clip = prop_clip(source)
				if clip and entry[1] == "prop_loop":
					clip.loop_mode = Animation.LOOP_LINEAR
				elif clip and entry[1] == "prop_still":
					clip = _first_frame(clip)
			else:
				clip = _own_clip(MIXAMO % source, entry[1])
			if clip:
				lib.add_animation(name, clip)
				found[name] = true
		_own_libraries[look] = [lib, found]
	own_clips = _own_libraries[look][1]
	return _own_libraries[look][0]


## Клип video2rig с предметом. Кости и предмет в файле — отдельные клипы, но импорт кладёт в каждый все дорожки
## (чужие — неподвижные): предмет берём только из клипа предмета, кости — только из клипа скелета. Дважды одна
## дорожка складывается с собой.
static func prop_clip(path: String) -> Animation:
	if not ResourceLoader.exists(path):
		return null
	var scene := (load(path) as PackedScene).instantiate()
	var from := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var out := Animation.new()
	out.resource_name = path.get_file().get_basename()
	for name in from.get_animation_list():
		var part := from.get_animation(name)
		out.length = maxf(out.length if out.get_track_count() else 0.0, part.length)
		for t in part.get_track_count():
			if String(part.track_get_path(t)).ends_with("Grip") == String(name).ends_with("Grip"):
				part.copy_track(t, out)
	scene.free()
	return out


## Поза из первого кадра клипа, по кругу.
static func _first_frame(clip: Animation) -> Animation:
	var still := Animation.new()
	still.length = 0.2
	still.loop_mode = Animation.LOOP_LINEAR
	for t in clip.get_track_count():
		var to := still.add_track(clip.track_get_type(t))
		still.track_set_path(to, clip.track_get_path(t))
		still.track_insert_key(to, 0.0, clip.track_get_key_value(t, 0))
	return still


## Клип Mixamo с диска: шаг корня по земле снят (враг идёт сам), ground — таз не выше начала.
static func _own_clip(path: String, mode: String) -> Animation:
	if not ResourceLoader.exists(path):
		return null
	var scene := (load(path) as PackedScene).instantiate()
	var from := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clip: Animation = null
	if from and not from.get_animation_list().is_empty():
		clip = from.get_animation(from.get_animation_list()[-1]).duplicate(true) as Animation
	scene.free()
	if clip == null:
		return null
	return _settle(clip, mode)


## Клип из самой модели (.glb с анимациями): копия, по желанию — отрезок [t0, t1] (с), шаг корня снят.
static func _model_clip(lib: AnimationLibrary, name: String, mode: String, t0: float, t1: float) -> Animation:
	if lib == null or not lib.has_animation(name):
		return null
	var clip := lib.get_animation(name).duplicate(true) as Animation
	if t1 > t0:
		var cut := Animation.new()
		cut.length = t1 - t0
		for tr in clip.get_track_count():
			var n := cut.add_track(clip.track_get_type(tr))
			cut.track_set_path(n, clip.track_get_path(tr))
			cut.track_set_interpolation_type(n, clip.track_get_interpolation_type(tr))
			for k in clip.track_get_key_count(tr):
				var t := clip.track_get_key_time(tr, k)
				if t >= t0 - 0.001 and t <= t1 + 0.001:
					cut.track_insert_key(n, t - t0, clip.track_get_key_value(tr, k))
		clip = cut
	return _settle(clip, mode)


## Шаг корня по земле снят (враг идёт сам), ground — таз не выше начала; по кругу или один раз.
static func _settle(clip: Animation, mode: String) -> Animation:
	var track := clip.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
	if track >= 0 and clip.track_get_key_count(track) > 1:
		var count := clip.track_get_key_count(track)
		var first: Vector3 = clip.track_get_key_value(track, 0)
		var drift: Vector3 = clip.track_get_key_value(track, count - 1) - first
		for k in count:
			var t := clip.track_get_key_time(track, k) / maxf(clip.length, 0.001)
			var at: Vector3 = clip.track_get_key_value(track, k)
			var y := minf(at.y, first.y) if mode == "ground" else at.y
			clip.track_set_key_value(track, k, Vector3(at.x - drift.x * t, y, at.z - drift.z * t))
	clip.loop_mode = Animation.LOOP_LINEAR if mode == "loop" else Animation.LOOP_NONE
	return clip


# --- Черты облика ----------------------------------------------------------------

func _dress() -> void:
	if OWN_MODELS.has(look):
		# Своя модель уже одета (фартук, наплечники, шлем) — черты манекена не нужны.
		return
	match look:
		SOLDIER:
			# Шлем-котелок с полями и меч в правой руке.
			var steel := _flat(Color(0.5, 0.52, 0.56), 0.6)
			var head := _bone("Head")
			head.add_child(_part(CylinderMesh, Vector3(0.24, 0.16, 0.24), Vector3(0.0, 0.16, 0.0), steel))
			head.add_child(_part(CylinderMesh, Vector3(0.34, 0.025, 0.34), Vector3(0.0, 0.09, 0.0), steel))
			_sword = Node3D.new()
			_sword.name = &"Sword"
			hero.hand.add_child(_sword)
			_sword.add_child(_part(BoxMesh, Vector3(0.05, 0.75, 0.015), Vector3(0.0, 0.45, 0.0), steel))
			_sword.add_child(_part(BoxMesh, Vector3(0.2, 0.035, 0.04), Vector3(0.0, 0.06, 0.0), _flat(Color(0.3, 0.24, 0.16))))
		DROWNED:
			var rust := _flat(Color(0.3, 0.22, 0.14), 0.3)
			var moss := _flat(Color(0.17, 0.22, 0.1))
			var head := _bone("Head")
			head.add_child(_part(CylinderMesh, Vector3(0.25, 0.17, 0.25), Vector3(0.0, 0.17, 0.0), rust))
			head.add_child(_part(BoxMesh, Vector3(0.03, 0.4, 0.03), Vector3(-0.08, 0.38, -0.04), moss, Vector3(0.0, 0.0, 0.3)))
			head.add_child(_part(BoxMesh, Vector3(0.03, 0.3, 0.03), Vector3(0.05, 0.36, 0.05), moss, Vector3(0.0, 0.0, -0.2)))
			var chest := _bone("UpperChest")
			chest.add_child(_part(BoxMesh, Vector3(0.36, 0.34, 0.24), Vector3(0.0, 0.02, 0.0), rust))
			chest.add_child(_part(BoxMesh, Vector3(0.1, 0.06, 0.1), Vector3(-0.12, 0.2, 0.06), _flat(Color(0.75, 0.6, 0.4))))
			_sword = Node3D.new()
			_sword.name = &"Sword"
			hero.hand.add_child(_sword)
			_sword.add_child(_part(BoxMesh, Vector3(0.06, 1.0, 0.02), Vector3(0.0, 0.58, 0.0), _flat(Color(0.42, 0.4, 0.37), 0.4)))
			_sword.add_child(_part(BoxMesh, Vector3(0.24, 0.04, 0.05), Vector3(0.0, 0.07, 0.0), rust))
			# Щит на левом предплечье — там же, где у героя (лицо щита — ось +X).
			var plate := _part(BoxMesh, Vector3(0.06, 0.95, 0.7), Vector3.ZERO, rust)
			plate.add_child(_part(BoxMesh, Vector3(0.07, 0.4, 0.5), Vector3(0.01, -0.2, 0.05), moss))
			hero.shield_mount.add_child(plate)
			_shield_plate = plate
		BLACKSMITH:
			# Кожаный фартук кузнеца и наплечник из грубого железа.
			var leather := _flat(Color(0.2, 0.12, 0.07))
			var hips := _bone("Hips")
			hips.add_child(_part(BoxMesh, Vector3(0.36, 0.55, 0.03), Vector3(0.0, -0.18, 0.13), leather))
			var shoulder := _bone("RightShoulder")
			shoulder.add_child(_part(BoxMesh, Vector3(0.2, 0.08, 0.2), Vector3(0.0, 0.08, 0.0), _flat(Color(0.28, 0.27, 0.29), 0.5)))
		VAMPIRE:
			# Плащ до колен, высокий воротник, красные глаза.
			var cloth := _flat(Color(0.08, 0.03, 0.05))
			var chest := _bone("UpperChest")
			chest.add_child(_part(BoxMesh, Vector3(0.5, 1.15, 0.03), Vector3(0.0, -0.45, -0.17), cloth, Vector3(-0.12, 0.0, 0.0)))
			chest.add_child(_part(BoxMesh, Vector3(0.42, 0.3, 0.03), Vector3(0.0, 0.32, -0.12), _flat(Color(0.35, 0.02, 0.05)), Vector3(0.25, 0.0, 0.0)))
			var glow := _flat(Color(1.0, 0.1, 0.08))
			glow.emission_enabled = true
			glow.emission = Color(1.0, 0.1, 0.05)
			glow.emission_energy_multiplier = 4.0
			var head := _bone("Head")
			for x: float in [-0.035, 0.035]:
				var eye := _part(SphereMesh, Vector3(0.022, 0.022, 0.022), Vector3(x, 0.07, 0.1), glow)
				head.add_child(eye)
				_eyes.append(eye)
			_eye_glow = glow
			_eye_light = OmniLight3D.new()
			_eye_light.light_color = Color(1.0, 0.1, 0.05)
			_eye_light.light_energy = 0.0
			_eye_light.omni_range = 3.0
			_eye_light.position = Vector3(0.0, 0.07, 0.2)
			head.add_child(_eye_light)
			# Плащ-крылья: раскрытый плащ повёрнут к камере багровой подкладкой (как у Дракулы).
			var wing := _flat(Color(0.42, 0.02, 0.06))
			wing.emission_enabled = true
			wing.emission = Color(0.3, 0.0, 0.03)
			wing.emission_energy_multiplier = 0.6
			wing.cull_mode = BaseMaterial3D.CULL_DISABLED
			_wing_mesh = MeshInstance3D.new()
			_wing_mesh.name = &"CloakWings"
			_wing_mesh.mesh = ImmediateMesh.new()
			_wing_mesh.material_override = wing
			_wing_mesh.top_level = true
			_wing_mesh.visible = false
			add_child(_wing_mesh)
			_wing_mesh.global_transform = Transform3D.IDENTITY
			_neck = chest
			for side: String in ["Right", "Left"]:
				var bones: Array[Node3D] = []
				for part: String in ["UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot"]:
					bones.append(_bone(side + part))
				_wing_bones.append(bones)


func _bone(bone: String) -> Node3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = bone
	attachment.bone_name = bone
	hero.skeleton.add_child(attachment)
	return attachment


func _part(kind: Variant, size: Vector3, at: Vector3, material: Material, tilt := Vector3.ZERO) -> MeshInstance3D:
	var mesh: PrimitiveMesh = kind.new()
	if mesh is BoxMesh:
		(mesh as BoxMesh).size = size
	elif mesh is CylinderMesh:
		(mesh as CylinderMesh).top_radius = size.x * 0.5
		(mesh as CylinderMesh).bottom_radius = size.x * 0.5
		(mesh as CylinderMesh).height = size.y
	elif mesh is SphereMesh:
		(mesh as SphereMesh).radius = size.x
		(mesh as SphereMesh).height = size.x * 2.0
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation = tilt
	return node


static func _flat(color: Color, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.5 if metallic > 0.0 else 0.85
	return material


# --- Руки к глазам: IK поверх клипа ------------------------------------------------

func _rig_ik() -> void:
	_ik = TwoBoneIK3D.new()
	_ik.name = &"PalmsToEyes"
	hero.skeleton.add_child(_ik)
	_ik.set_setting_count(2)
	for i in 2:
		var side := "Right" if i == 0 else "Left"
		_ik.set_root_bone_name(i, side + "UpperArm")
		_ik.set_middle_bone_name(i, side + "LowerArm")
		_ik.set_end_bone_name(i, side + "Hand")
		var target := Node3D.new()
		target.name = side + "Palm"
		add_child(target)
		_targets.append(target)
		_ik.set_target_node(i, _ik.get_path_to(target))
		# Локти вниз: полюс под грудью, чуть вперёд и в свою сторону.
		var pole := Node3D.new()
		pole.name = side + "Elbow"
		lean.add_child(pole)
		pole.position = Vector3(0.35, 0.6, 0.35 if i == 0 else -0.35)
		_ik.set_pole_node(i, _ik.get_path_to(pole))
		_poles.append(pole)
	_ik.influence = 0.0


## Где сейчас глаза (между глаз), в мире.
func eye_point() -> Vector3:
	var pose := hero.skeleton.get_bone_global_pose(_head)
	var forward := global_basis.x.normalized()
	return hero.skeleton.global_transform * pose.origin + Vector3.UP * 0.07 + forward * 0.08


## Где кисть (запястье) руки side (0 — правая), в мире — после IK.
func hand_point(side: int) -> Vector3:
	return _hands[side].global_position


## Меч в руке солдата (для тестов: оружие всегда в руке).
func sword() -> Node3D:
	return _sword


## Голова на кости — туда Кузнец сажает свои горящие глаза.
func head_attachment() -> Node3D:
	return _bone("Head")


## Середина ладони кисти side (0 — правая), в мире: через неё идёт рукоять. Поза кости после IK
## видна только в момент обновления скелета — поэтому ладони запоминаются там (_weapon_to_hand),
## в пространстве Visual: враг переехал (телепорт, сцена) — ладонь едет вместе с ним.
func palm_point(side: int) -> Vector3:
	return get_parent_node_3d().global_transform * _palms[side] if _grip_hands else hand_point(side)


## Скелет обновился: оружие ложится в ладонь правой кисти (первая точка хвата — в ладони).
func _weapon_to_hand() -> void:
	var to_visual := get_parent_node_3d().global_transform.affine_inverse()
	_palms = [to_visual * _grip_hands.palm(0), to_visual * _grip_hands.palm(1)]
	holding = true
	grip_at = _enemy._grip_points()[0]
	grip_at.y = lerpf(grip_at.y, _clip_palm, _clip_share)
	_weapon.position = _palms[0] - _weapon.basis * grip_at


# --- Каждый кадр ---------------------------------------------------------------------

func update(delta: float) -> void:
	if look == VAMPIRE:
		_update_cloak()
	var enemy := _enemy
	var state := enemy.state
	var fresh := state != _state
	_state = state
	var t := enemy._state_time
	var rubbing := state == Dummy.State.BLINDED and enemy.blind_reaction == CreatureKind.Reaction.RUB_EYES
	if _shield_plate:
		_aim_shield(delta)
	# Отрезок своего клипа, который ведёт сам враг (оборотень).
	var span := enemy._model_span()
	if not span.is_empty():
		if span != _span:
			hero.play_span(span[0], span[1], span[2], span[3], span[4])
		_span = span
		if hero.anim.current_animation_position >= hero._clip_end:
			hero.anim.speed_scale = 0.0
		lean.rotation.z = 0.0
		_update_palms(false, t, delta)
		return
	_span = []
	# Сцена (сидит, на колене) — свой клип; таз на месте, хоть Visual и опущен для примитивов.
	var scene_pose := enemy._model_pose()
	if look == BLACKSMITH:
		_update_prop_clip(delta)
		# Примитивы Кузнеца в сценах опускают Visual (сел, встал на колено) — у манекена это делают
		# клипы, поэтому ноги остаются на земле.
		position.y = -enemy.visual.position.y + _seat(scene_pose == &"Sitting_Idle")
	if scene_pose != &"":
		if scene_pose == &"Fixing_Kneeling":
			_kneel(delta)
		else:
			hero.play(scene_pose, enemy._model_pace() * tempo)
		lean.rotation.z = 0.0
		if _smith:
			_smith_weights(0.0, 0.0, delta)
			if holding:
				# Blacksmith повернул молот — рукоять снова в ладони.
				_weapon.position = _palms[0] - _weapon.basis * grip_at
		_scene_pose = scene_pose
		_update_palms(false, t, delta)
		return
	if _scene_pose != &"":
		# Встаёт из сцены: плавный переход в обычную позу.
		_scene_pose = &""
		hero.play(&"Idle", tempo, SCENE_BLEND)
	if look == BLACKSMITH:
		_update_blacksmith(state, delta)
		_update_palms(rubbing, t, delta)
		# Наклон всей фигуры не нужен: корпус гнёт SmithBody, а стопы стоят на земле.
		lean.rotation.z = 0.0
		return
	if enemy.climb_left > 0.0:
		# Забирается на уступ: клип подтягивания на всё время подъёма.
		if hero._clip != &"ClimbUp_1m":
			hero.play_span(&"ClimbUp_1m", 0.0, 0.0, enemy.climb_time, 0.08)
		lean.rotation.z = 0.0
		return
	var attack: Array = enemy._model_attack()
	if attack.is_empty():
		attack = ATTACKS.get(look, ATTACKS[SOLDIER])
		if not hero.anim.has_animation(attack[0]):
			# Клип лежал в файле модели, а его нет (Creep) — бьёт как манекен.
			attack = ATTACKS[SOLDIER]
	var clip: StringName = attack[0]
	var length := hero.anim.get_animation(clip).length
	var hit: float = length * attack[1]
	# Где кончается удар и начинается отход (доля клипа): по умолчанию 0.75.
	var strike_end: float = length * (attack[2] if attack.size() > 2 else 0.75)
	match state:
		Dummy.State.WINDUP:
			if fresh:
				hero.play_span(clip, 0.0, hit, enemy.windup_time, 0.1)
		Dummy.State.ATTACK:
			if fresh:
				hero.play_span(clip, hit, strike_end, enemy.attack_time, 0.03)
		Dummy.State.RECOVER:
			if fresh:
				hero.play_span(clip, strike_end, 0.0, enemy.recover_time, 0.1)
		Dummy.State.STAGGER, Dummy.State.FLINCH:
			if fresh:
				hero.play_span(&"Hit_Chest", 0.0, 0.0, maxf(enemy.stagger_time if state == Dummy.State.STAGGER else enemy.flinch_time, 0.2), 0.05)
		Dummy.State.OFF_BALANCE:
			hero.play(&"Idle_Shield_Break")
		Dummy.State.CRITICAL_HIT:
			if enemy.critical_clip != &"":
				# Свой клип жертвы у этого добивания (AttackStep.victim_anim, §6.1).
				if fresh:
					hero.play(enemy.critical_clip, 1.0, 0.06)
			elif enemy.critical_lying:
				# Добивают лежачего: остаётся на земле, как упал.
				hero.hold(&"Hit_Knockback", hero.anim.get_animation(&"Hit_Knockback").length, 0.06)
			else:
				# На клинке: грудь выбита назад, голова запрокинута, руки и ноги обвисли.
				hero.hold(&"Hit_Chest", IMPALED_AT, 0.06)
		Dummy.State.KNOCKDOWN:
			if fresh:
				hero.play_span(&"Hit_Knockback", 0.0, 0.0, enemy.knockdown_time, 0.05)
		Dummy.State.DEAD:
			if fresh:
				hero.play_span(&"Death01", 0.0, hero.anim.get_animation(&"Death01").length * _death.x, _death.y, 0.05)
		Dummy.State.BLINDED:
			if rubbing:
				if enemy.blind_recoiling():
					if fresh:
						hero.play_span(&"Hit_Head", 0.0, 0.0, enemy._blind_recoil, 0.05)
				else:
					hero.play(&"Idle")
			else:
				# Вампир: потерян, шатается.
				hero.play(&"Idle_Shield_Break", 0.8)
		_:
			var speed := absf(enemy.velocity.x)
			if look == DROWNED:
				var guard: bool = enemy.has_method(&"guarding") and enemy.call(&"guarding")
				if speed < 0.3:
					hero.play(_shielded(&"Zombie_Idle") if guard else &"Zombie_Idle")
				else:
					hero.play(_shielded(&"Zombie_Walk_Fwd") if guard else &"Zombie_Walk_Fwd", clampf(speed / ZOMBIE_SPEED, 0.6, 2.4))
			elif speed < 0.3:
				hero.play(&"Sword_Idle" if _sword else &"Idle")
			elif speed < WALK_SPEED * 1.3:
				hero.play(&"Walk", speed / _gait.x)
			else:
				hero.play(&"Jog_Fwd", clampf(speed / _gait.y, 0.7, _gait.z))
	# Доигранный отрезок держит последний кадр (как у героя).
	if hero._clip_end > 0.0 and hero.anim.current_animation_position >= hero._clip_end:
		hero.anim.speed_scale = 0.0
	_update_palms(rubbing, t, delta)
	# Наклон тела врага (вздрог, стойка) — мягче: позу и так даёт клип. На клинке — в полную силу.
	lean.rotation.z = enemy.body_mesh.rotation.z * (IMPALED_LEAN if state == Dummy.State.CRITICAL_HIT else 0.5)


## Сидит: таз ложится на камень (Dummy._seat_height), а не уходит в него — подъём по позе таза.
func _seat(sitting: bool) -> float:
	if not sitting:
		_seat_lift = 0.0
		return 0.0
	var hips := hero.skeleton.global_transform * hero.skeleton.get_bone_global_pose(hero.skeleton.find_bone("Hips")).origin
	var want := _enemy.global_position.y + _enemy._seat_height() + SEAT_PELVIS * size
	_seat_lift += (want - hips.y) * 0.5
	return _seat_lift


## На колене: кадр клипа стоит, а переход в него идёт. У AnimationPlayer переход идёт со скоростью
## speed_scale — поэтому стоит сам клип (custom_speed 0), а не весь плеер. Без физики (статуя,
## delta 0) — сразу в позу.
func _kneel(delta: float) -> void:
	if hero._clip == &"Fixing_Kneeling":
		return
	hero._clip = &"Fixing_Kneeling"
	hero._clip_end = 0.0
	hero.anim.speed_scale = 1.0
	hero.anim.play(&"Fixing_Kneeling", KNEEL_BLEND if delta > 0.0 else 0.0, 0.0)
	hero.anim.seek(KNEEL_AT, true)


## Кузнец: клип даёт шаг и вздрог, остальное — поза под молотом (SMITH_POSES): корпус и ноги
## ставит SmithBody, руки — _hold_hammer. Удары делает молот (угол — Blacksmith).
func _update_blacksmith(state: Dummy.State, delta: float) -> void:
	var enemy := _enemy
	var speed := absf(enemy.velocity.x)
	var airborne := not enemy.is_on_floor()
	var striking := state in [Dummy.State.WINDUP, Dummy.State.ATTACK, Dummy.State.RECOVER]
	var body := 1.0
	var legs := 1.0
	var walking := false
	if clip_leads:
		_smith_pose = _pose_for(_weapon.rotation.z)
		_smith_weights(0.0, 0.0, delta)
		return
	match state:
		Dummy.State.STAGGER, Dummy.State.FLINCH:
			hero.play(&"Hit_Chest", tempo)
			body = 0.0
			legs = 0.0
		Dummy.State.KNOCKDOWN:
			hero.play(&"Hit_Knockback", tempo)
			body = 0.0
			legs = 0.0
		Dummy.State.BLINDED:
			if enemy.blind_recoiling():
				hero.play(&"Hit_Head", tempo)
				body = 0.0
			else:
				hero.play(&"Idle", tempo)
				body = 0.4
			legs = 0.0
		_:
			if airborne:
				# Прыжок второй фазы: ноги поджаты, молот над головой.
				hero.play(&"NinjaJump_Idle", tempo)
				legs = 0.0
			elif state == Dummy.State.ATTACK and enemy.attack_time > 0.5 and speed > WALK_SPEED:
				# Таран без клипа: бежит, молот на плече, корпус вперёд.
				hero.play(&"Jog_Fwd", clampf(speed / (JOG_SPEED * size), 0.7, 1.4))
				legs = 0.0
				walking = true
			elif speed >= 0.3 and not striking:
				hero.play(&"Zombie_Walk_Fwd", speed / (WALK_SPEED * size))
				legs = 0.0
				walking = true
			elif _prop_clip != &"" and hero._clip == _prop_clip:
				# Клип отпустил: молот уходит за спину не рывком.
				hero.play(&"Idle", tempo, CLIP_OUT)
			else:
				hero.play(&"Idle", tempo)
	if state == Dummy.State.BLINDED and enemy.blind_reaction == CreatureKind.Reaction.RUB_EYES:
		# Придерживает молот одной рукой навершием в землю (Dummy._blind_weapon_angle).
		_weapon.rotation.z = lerp_angle(_weapon.rotation.z, enemy._blind_weapon_angle(), 1.0 - exp(-8.0 * delta))
	_smith_pose = _pose_for(_weapon.rotation.z).duplicate()
	# Удар наискосок (крест): наверху кисти и плечи уходят к плечу замаха, внизу — к другой ноге.
	var tilt := sin(_weapon.rotation.x)
	if absf(tilt) > 0.001:
		var high := clampf((_weapon.rotation.z - TILT_LOW) / (TILT_HIGH - TILT_LOW), 0.0, 1.0)
		_smith_pose[1] = (_smith_pose[1] as Vector3) + Vector3(0.0, 0.0, lerpf(-TILT_PALM_LOW, TILT_PALM_HIGH, high) * tilt)
		_smith_pose[5] = (_smith_pose[5] as float) + lerpf(-TILT_TWIST, TILT_TWIST, high) * tilt
	_breath += delta
	_smith.bend = _smith_pose[4] + (-WALK_STRAIGHTEN if walking else BREATH * sin(_breath * BREATH_RATE))
	_smith.head_up = WALK_HEAD_UP if walking else 0.0
	_smith.twist = _smith_pose[5]
	_smith.crouch = _smith_pose[6]
	_smith.stride = _smith_pose[7]
	_smith.hips_back = _smith_pose[9]
	_smith_weights(body, legs, delta)
	# Blacksmith повернул молот — рукоять снова в ладони.
	if holding:
		_weapon.position = _palms[0] - _weapon.basis * grip_at


## Движение клипом: кадр клипа — по времени удара (Blacksmith.clip_at), поэтому смола и остановки боя его
## не сбивают. Клип отпустил — молот дальше ведёт Blacksmith с того места, где он есть.
func _update_prop_clip(delta: float) -> void:
	if _clip_grip == null:
		# Клипов нет — ведёт поза под молотом.
		clip_leads = false
		_clip_share = 0.0
		return
	var smith := _enemy as Blacksmith
	var at := smith.clip_at()
	if at >= 0.0:
		var clip: StringName = smith.clip_name()
		if not clip_leads or clip != _prop_clip:
			clip_leads = true
			_prop_clip = clip
			_clip_turn = 0.0
			_clip_from = _weapon.basis.orthonormalized()
			hero._clip = clip
			hero._clip_end = 0.0
			_clip_flip = Basis.IDENTITY
			if _clip_basis(at).x.dot(_clip_from.x) < 0.0:
				_clip_flip = Basis(Vector3.UP, PI)
			_clip_blend = CLIP_BLEND
			if clip in [SMITH_GUARD, SMITH_WALK]:
				_clip_blend = clampf(_clip_from.y.angle_to(_clip_basis(at).y) / SETTLE_TURN, CLIP_BLEND, SETTLE_MAX)
			hero.anim.play(clip, _clip_blend)
			hero.anim.seek(at, true)
		elif not hero.anim.is_playing() or absf(_clip_gone(at)) > CLIP_DRIFT:
			# Смена клипа попала на остановку времени (HitStop) — плеер встаёт и дальше сам не идёт.
			hero.anim.play(clip)
			hero.anim.seek(at, true)
		# Назад — подъём молота от пола.
		# Плеер идёт кадрами, а удар считается тактами: кадр длиннее такта (30 к/с) — целиться на кадр вперёд, иначе
		# клип проскакивает и дёргается назад.
		var ahead := maxf(maxf(delta, get_process_delta_time()), 0.001)
		hero.anim.speed_scale = clampf(_clip_gone(smith.clip_at(ahead)) / ahead, -6.0, 6.0)
	elif clip_leads:
		clip_leads = false
		# Из двух одинаковых сторон навершия — та, что без разворота вокруг рукояти.
		if absf(_weapon.rotation.y) > PI * 0.5:
			_weapon.basis = _weapon.basis * Basis(Vector3.UP, PI)
	_clip_turn = minf(_clip_turn + delta / _clip_blend, 1.0)
	_clip_share = move_toward(_clip_share, 1.0 if clip_leads else 0.0, delta / (_clip_blend if clip_leads else CLIP_OUT))


## Сколько плееру до кадра at (с клипа); по кругу — ближним путём, через стык.
func _clip_gone(at: float) -> float:
	var clip := hero.anim.get_animation(_prop_clip)
	var gone := at - hero.anim.current_animation_position
	return wrapf(gone, -clip.length * 0.5, clip.length * 0.5) if clip.loop_mode == Animation.LOOP_LINEAR else gone


## Молот в клипе на времени at, в мире: прямо из дорожек — на узле он в начале удара смешан с прошлым.
func _clip_pose(at: float) -> Transform3D:
	var clip := hero.anim.get_animation(_prop_clip)
	var turn := clip.rotation_track_interpolate(clip.find_track(^"HammerGrip", Animation.TYPE_ROTATION_3D), at)
	var origin := clip.position_track_interpolate(clip.find_track(^"HammerGrip", Animation.TYPE_POSITION_3D), at)
	return (_clip_grip.get_parent() as Node3D).global_transform * Transform3D(Basis(turn), origin)


## Поворот молота из клипа (пространство Visual).
func _clip_basis(at: float) -> Basis:
	return (get_parent_node_3d().global_basis.orthonormalized().inverse() * _clip_pose(at).basis).orthonormalized() * _clip_flip


## Перед работой кулаков, по позе этого кадра: молот — как в клипе, обе ладони — там, где держат его в клипе.
func _clip_hold() -> void:
	if not clip_leads:
		_grip_hands.follow = 1.0
		return
	var at := hero.anim.current_animation_position
	var hammer := _clip_pose(at)
	var along := hammer.basis.y.normalized()
	var skeleton := hero.skeleton
	var spots: Array[float] = []
	for side: String in ["RightHand", "LeftHand"]:
		var palm := skeleton.global_transform * (skeleton.get_bone_global_pose(skeleton.find_bone(side)) * GripHands.PALM)
		spots.append((palm - hammer.origin).dot(along) - HAMMER_ORIGIN)
	_clip_palm = spots[0]
	_clip_gap = spots[1] - spots[0]
	_weapon.basis = _clip_from.slerp(_clip_basis(at), smoothstep(0.0, 1.0, _clip_turn))
	var axis := (get_parent_node_3d().global_basis * _weapon.basis.y).normalized()
	_grip_hands.axes = [axis, axis]
	_grip_hands.follow_gap = _clip_gap
	_grip_hands.follow = _clip_share


## Тело Кузнеца входит в позу и отдаёт её клипу плавно; без физики (статуя) — сразу.
func _smith_weights(body: float, legs: float, delta: float) -> void:
	var step := SMITH_BLEND * delta if delta > 0.0 else 1.0
	_smith.body = move_toward(_smith.body, body, step)
	_smith.legs = move_toward(_smith.legs, legs, step)


## Поза под молотом по его углу — между строками SMITH_POSES плавно.
static func _pose_for(angle: float) -> Array:
	var first: Array = SMITH_POSES[0]
	if angle <= first[0]:
		return first
	for i in range(1, SMITH_POSES.size()):
		var high: Array = SMITH_POSES[i]
		if angle <= high[0]:
			var low: Array = SMITH_POSES[i - 1]
			var t: float = (angle - low[0]) / (high[0] - low[0])
			var pose := []
			for k in low.size():
				pose.append(lerp(low[k], high[k], t))
			return pose
	return SMITH_POSES[SMITH_POSES.size() - 1]


## Кузнец в бою: правая ладонь идёт по дуге своей позы (не ниже, чем позволяет пол под навершием),
## локти — к полюсам позы, левая кисть — выше по древку, а у поднятого молота подъезжает к правой.
func _hold_hammer() -> void:
	_ik.influence = 1.0 - (_clip_share if clip_leads else clampf(1.0 - (1.0 - _clip_share) * CLIP_OUT_ARMS, 0.0, 1.0))
	var visual := get_parent_node_3d()
	var points := _enemy._grip_points()
	var angle := _weapon.rotation.z
	# Вдоль рукояти — с наклоном плоскости удара (крест).
	var along := _weapon.basis.y.normalized()
	var pose := _smith_pose if not _smith_pose.is_empty() else _pose_for(angle)
	var floor_y := -_enemy.visual.position.y
	var reach := _enemy._weapon_tip().y - points[0].y
	var grip := transform * (lean.transform * (pose[1] as Vector3))
	grip.y = maxf(grip.y, floor_y - along.y * reach + 0.04)
	_targets[0].global_position = visual.global_transform * _wrist_for(grip, 1.0)
	_poles[0].position = pose[2]
	_poles[1].position = pose[3]
	var world_axis := (visual.global_basis * along).normalized()
	_grip_hands.axes[0] = world_axis
	var two_hands := angle > TWO_HANDS_FROM and angle < TWO_HANDS_UNTIL and points.size() > 1
	_grip_hands.axes[1] = world_axis if two_hands else Vector3.ZERO
	if two_hands:
		# IK ведёт левую кисть к древку, точно на место её кладёт GripHands (follow_gap).
		var gap := minf(pose[8], points[1].y - points[0].y)
		_targets[1].global_position = visual.global_transform * _wrist_for(grip + along * gap, -1.0)
		_grip_hands.follow_gap = lerpf((visual.global_basis * along * gap).length(), _clip_gap, _clip_share)
	else:
		_grip_hands.follow_gap = 0.0
		# Левая свободна: висит у бедра.
		_targets[1].global_position = visual.global_transform * Vector3(0.08 * size, position.y + 0.78 * size, -SHOULDER_Z * size * 1.2)


## Руки на рукояти (IK, пространство Visual). Хват — от груди в сторону молота, но не ниже, чем
## позволяет пол под навершием: опущенный молот упирается в землю, а не в неё. Молот опущен —
## правая держит одна, левая висит; поднят — обе на древке. В слепоте правая держит его опущенным,
## левая трёт глаза. Кулак поперёк рукояти — GripHands; сам молот кладёт в ладонь _weapon_to_hand.
func _hold_weapon(rubbing: bool, t: float) -> void:
	if _smith and _scene_pose == &"" and not rubbing:
		_hold_hammer()
		return
	_grip_hands.follow_gap = 0.0
	_ik.influence = 1.0
	if _smith:
		# Сцена или слепота: локти снова вниз, как задано в _rig_ik.
		_poles[0].position = Vector3(0.35, 0.6, 0.35)
		_poles[1].position = Vector3(0.35, 0.6, -0.35)
	var visual := get_parent_node_3d()
	var points := _enemy._grip_points()
	var angle := _weapon.rotation.z
	var along := Vector3(-sin(angle), cos(angle), 0.0)
	var floor_y := -_enemy.visual.position.y
	var reach := _enemy._weapon_tip().y - points[0].y
	var grip := Vector3(0.0, position.y + CHEST_Y * size, SHOULDER_Z * size) + along * GRIP_RADIUS * size
	grip.y = maxf(grip.y, floor_y - along.y * reach + 0.04)
	_targets[0].global_position = visual.global_transform * _wrist_for(grip, 1.0)
	var world_axis := (visual.global_basis * along).normalized()
	_grip_hands.axes[0] = world_axis
	var two_hands := along.y > -0.5 and not rubbing and points.size() > 1
	_grip_hands.axes[1] = world_axis if two_hands else Vector3.ZERO
	if two_hands:
		_targets[1].global_position = visual.global_transform * _wrist_for(grip + along * (points[1].y - points[0].y), -1.0)
	elif rubbing:
		var rub := Vector3.UP * sin(t * 9.0) * 0.04
		_targets[1].global_position = eye_point() + global_basis.x.normalized() * PALM_AHEAD * size - Vector3.UP * PALM_DROP + rub
	else:
		# Левая свободна: висит у бедра.
		_targets[1].global_position = visual.global_transform * Vector3(0.08 * size, position.y + 0.78 * size, -SHOULDER_Z * size * 1.2)


## Куда вести запястье, чтобы середина ладони легла в точку palm (пространство Visual).
func _wrist_for(palm: Vector3, side: float) -> Vector3:
	var shoulder := Vector3(0.0, position.y + SHOULDER_Y * size, SHOULDER_Z * size * side)
	return palm - (palm - shoulder).normalized() * PALM_FROM_WRIST * size


## Ладони к глазам и трут; меч в это время — вдоль кисти и предплечья (§6.2).
## У кого руки держат оружие (Кузнец), IK ведёт их к рукояти, а в слепоте одна рука
## держит оружие опущенным, другая трёт глаза.
func _update_palms(rubbing: bool, t: float, delta: float) -> void:
	if _weapon:
		_hold_weapon(rubbing, t)
		return
	if spread > 0.001:
		# Руки раскинуты в стороны и чуть вверх — держат края плаща.
		_ik.influence = spread
		var side := global_basis.z.normalized()
		for i in 2:
			var shoulder: Vector3 = (_wing_bones[i][0] as Node3D).global_position
			_targets[i].global_position = shoulder + side * (0.6 if i == 0 else -0.6) * size + Vector3.UP * 0.25 * size
		return
	var want := 1.0 if rubbing and t > 0.12 else 0.0
	_ik.influence = move_toward(_ik.influence, want, delta * (6.0 if want > 0.0 else 3.0))
	if _ik.influence > 0.0:
		var eyes := eye_point()
		var forward := global_basis.x.normalized()
		var side := global_basis.z.normalized()
		var rub := (Vector3.UP * sin(t * 9.0) * 0.03 + forward * cos(t * 9.0) * 0.015) * _ik.influence
		for i in 2:
			var out := side * (PALM_SPREAD if i == 0 else -PALM_SPREAD)
			_targets[i].global_position = eyes + forward * PALM_AHEAD - Vector3.UP * PALM_DROP + out + (rub if i == 0 else -rub)
	if hero.hand:
		var along := Vector3.ZERO if rubbing else HeroModel.GRIP_ROTATION
		hero.hand.rotation = hero.hand.rotation.lerp(along, 1.0 - exp(-10.0 * delta))


## Глаза и плащ-крылья вампира: перепонка от шеи по руке до кисти и вниз к колену.
func _update_cloak() -> void:
	if _eye_light == null:
		return
	_eye_light.light_energy = eyes_flare * 3.0
	_eye_glow.emission_energy_multiplier = 4.0 + eyes_flare * 16.0
	for eye in _eyes:
		eye.scale = Vector3.ONE * (1.0 + eyes_flare * 1.5)
	_wing_mesh.visible = spread > 0.02 and is_visible_in_tree()
	var mesh := _wing_mesh.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if not _wing_mesh.visible:
		return
	# Чуть за спиной: плащ не режет тело.
	var back := -global_basis.x.normalized() * 0.06 * size
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for bones: Array in _wing_bones:
		var shoulder: Vector3 = (bones[0] as Node3D).global_position
		var elbow: Vector3 = (bones[1] as Node3D).global_position
		var hand: Vector3 = (bones[2] as Node3D).global_position
		var hip: Vector3 = (bones[3] as Node3D).global_position
		var knee: Vector3 = (bones[4] as Node3D).global_position
		var foot: Vector3 = (bones[5] as Node3D).global_position
		# Край плаща дальше кисти; низ — до лодыжек, по краю провисает к телу фестонами.
		var tip := hand + (hand - elbow).normalized() * 0.25 * size
		var ankle := knee.lerp(foot, 0.8)
		var hem := ankle.lerp(tip, 0.5).lerp(hip, 0.15)
		var neck := _neck.global_position
		var ring := [neck, shoulder, elbow, tip, hem, ankle, knee]
		for i in range(ring.size() - 1):
			for p: Vector3 in [hip, ring[i], ring[i + 1]]:
				mesh.surface_set_normal(Vector3.BACK)
				mesh.surface_add_vertex(p + back)
	mesh.surface_end()


## Клип «со щитом»: тот же клип, но левая рука — из щитовой стойки (щит поднят перед телом).
func _shielded(clip: StringName) -> StringName:
	var mixed := StringName(String(clip) + "+Shield")
	var lib := hero.anim.get_animation_library(&"")
	if lib.has_animation(mixed):
		return mixed
	var copy := hero.anim.get_animation(clip).duplicate(true) as Animation
	for track in range(copy.get_track_count() - 1, -1, -1):
		if String(copy.track_get_path(track).get_concatenated_subnames()) in SHIELD_ARM:
			copy.remove_track(track)
	var stance := hero.anim.get_animation(&"Idle_Shield")
	for track in stance.get_track_count():
		if String(stance.track_get_path(track).get_concatenated_subnames()) not in SHIELD_ARM:
			continue
		if stance.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var to := copy.add_track(Animation.TYPE_ROTATION_3D)
		copy.track_set_path(to, stance.track_get_path(track))
		copy.rotation_track_insert_key(to, 0.0, stance.rotation_track_interpolate(track, 0.0))
	lib.add_animation(mixed, copy)
	return mixed


## Щит сломан (Утопленник, §6.1): пластина пропадает.
func drop_shield() -> void:
	if _shield_plate:
		_shield_plate.visible = false
		_shield_plate = null


## Щит Утопленника всегда ребром к камере — не закрывает тело: поднят — стоймя перед ним, чуть
## завален назад; опущен (замах, откат, на клинке) — завален вперёд и вниз. Сбит с ног или мёртв —
## лежит как рука.
func _aim_shield(delta: float) -> void:
	var enemy := _enemy
	var k := 1.0 - exp(-14.0 * delta)
	if enemy.state in [Dummy.State.KNOCKDOWN, Dummy.State.DEAD]:
		_shield_plate.quaternion = _shield_plate.quaternion.slerp(Quaternion.IDENTITY, k)
		return
	var raised: bool = enemy.state == Dummy.State.FLINCH or (enemy.has_method(&"guarding") and enemy.call(&"guarding"))
	var f := enemy.facing
	var want := Basis(Vector3(f, 0.0, 0.0), Vector3.UP, Vector3(0.0, 0.0, f)) * Basis(Vector3.BACK, 0.12 if raised else -0.95)
	var now := _shield_plate.global_basis.orthonormalized().get_rotation_quaternion()
	var scale_of := _shield_plate.get_parent_node_3d().global_basis.get_scale()
	_shield_plate.global_basis = Basis(now.slerp(want.get_rotation_quaternion(), k)).scaled(scale_of)
