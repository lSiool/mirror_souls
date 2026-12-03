class_name EnemyData
extends Resource
## Свойства типа врага в одном ресурсе (§6.3): data/enemies/<id>.tres. Здесь ответы на пять
## обязательных вопросов (стойкость, разворот, спина, парирование, казнь) и всё, что у врага
## одно на вид, а не на экземпляр. Раньше эти числа были размазаны по сценам и _init().
##
## Сцена врага задаёт Dummy.data первым свойством: ресурс применяется сразу, и всё, что сцена
## или комната задаёт после него (например, echoes = 0 у стражника в хабе), остаётся поверх.
## Движение и тайминги ударов (скорость, замах, выпад) — по-прежнему в сцене: они про экземпляр и модель.
## Новый враг: .tres здесь + data в его сцене; tools/check_enemies.tscn проверит, что ответы есть.

const DIRECTORY := "res://data/enemies"
## Поля ресурса, которые переносятся на врага один в один (имена совпадают с Dummy).
const FIELDS: Array[StringName] = [&"max_poise", &"poise_regen", &"poise_regen_delay", &"turn_time",
	&"backstab_allowed", &"parry_allowed", &"execution_allowed", &"roll_through", &"off_balance_time",
	&"knockdown_time", &"flinch_threshold", &"flinch_time", &"armored_attack", &"riposte_step",
	&"hurt_voice", &"death_voice", &"echoes", &"climb_height", &"rank", &"weapon_type", &"can_bleed",
	&"unholy", &"creature", &"blind_resistance", &"attack_weight"]

## Имя ресурса: совпадает с именем файла.
@export var id: StringName
## Как враг называется в игре и документах.
@export var title := ""

@export_group("Пять вопросов (§6.3)")
## 1. Запас стойкости: удары его снижают, при нуле — стаггер.
@export var max_poise := 50.0
## 2. Сколько секунд враг разворачивается. Медленный разворот — шанс ударить в спину.
@export var turn_time := 0.4
## 3. Можно ли ударить в спину.
@export var backstab_allowed := true
## 4. Можно ли парировать его удары.
@export var parry_allowed := true
## 5. Казнь по кнопке добивания, когда следующий удар убьёт (§6.1). Боссов не казнят никогда.
@export var execution_allowed := true
## Особое добивание этого врага. Пусто — герой бьёт добиванием своего оружия.
@export var riposte_step: AttackStep

@export_group("Стойкость и реакции")
@export var poise_regen := 25.0
@export var poise_regen_delay := 1.2
## Перекат героя проходит сквозь него; выключать только тому, кто сам как стена.
@export var roll_through := true
@export var off_balance_time := 1.5
@export var knockdown_time := 0.8
## С какой силы удара (по стойкости) враг осекается; 0 — от любого (крыса), 999 — никогда (босс).
@export var flinch_threshold := 15.0
@export var flinch_time := 0.28
## В собственном замахе и ударе не осекается — только вздрагивает: размен ударами.
@export var armored_attack := true

@export_group("Кто он")
## Очки мастерства за него (Dummy.Rank): обычный враг, мини-босс, босс.
@export var rank := Dummy.Rank.COMMON
## Базовый класс (§6.3): как враг переживает общие эффекты — слепоту и будущие.
@export var creature := CreatureKind.Kind.HUMAN
## Сопротивление слепоте 0…1.
@export_range(0.0, 1.0) var blind_resistance := 0.0
## Чем он сражается: герой, побеждая его, понемногу учится этому оружию. Пусто — когти, тело, клыки.
@export var weapon_type: StringName
## Кровоточит ли: у стекла и механизмов крови нет.
@export var can_bleed := true
## Нежить или нечисть: святая склянка бьёт её во много раз сильнее (§6.2).
@export var unholy := false
## Сколько отзвуков остаётся после врага.
@export var echoes := 30
## На какой уступ враг забирается сам, преследуя героя (м).
@export var climb_height := 0.5
## Голос врага (события Sfx). Пусто — безголосый.
@export var hurt_voice: StringName = &"enemy_hurt_voice"
@export var death_voice: StringName = &"enemy_death_voice"

@export_group("Бой в группе")
## Сколько жетонов атаки занимает его удар (AttackTokens, §6): рядовой 1, тяжёлый 2,
## 0 — жетонов не спрашивает (босс, поединок один на один).
@export_range(0, 3) var attack_weight := 1


static func by_id(wanted: StringName) -> EnemyData:
	if wanted == &"":
		return null
	var path := "%s/%s.tres" % [DIRECTORY, wanted]
	return load(path) as EnemyData if ResourceLoader.exists(path) else null


## Перенести свойства типа на врага.
func apply(enemy: Dummy) -> void:
	for field in FIELDS:
		enemy.set(field, get(field))
