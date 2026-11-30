class_name HeroOrigin
extends Resource
## Происхождение героя (§1.3, 2026-11-29): с чем он начинает игру — возраст, оружие, мастерство,
## вложенные очки характеристик, броня, предметы и облик. Выбирается на экране новой игры
## (OriginSelect), применяется GameState.apply_origin. Не класс: дальше герой растёт как угодно.

const DIRECTORY := "res://data/origins"
## Порядок карточек на экране выбора.
const ORDER: Array[StringName] = [&"villager", &"militia"]

@export var id: StringName
@export var title := ""
@export_multiline var description := ""
@export_range(PlayerStats.AGE_MIN, PlayerStats.AGE_MAX) var age := 17
## Оружие в руке; пусто — безоружен.
@export var weapon_id: StringName
## Опыт мастерства по типам оружия: {&"sword": 20.0} — открыта первая ступень (GameState.MASTERY_NEEDS).
@export var mastery := {}
## Очки характеристик с начала, по id из PlayerStats.PARAM_IDS: {&"vigor": 2}. Годы они не прибавляют.
@export var stat_points := {}
## Броня по ячейкам: {&"body": &"armor_militia_leather"} — вещь кладётся в предметы и надевается.
@export var armor := {}
## Предметы с собой: {id: сколько}.
@export var items := {}
## Флаги мира, которые уже стоят: у ополченца свой меч — кузнец часовни не дарит ему свой (got_sword).
@export var flags: Array[StringName] = []
## Облик: телосложение (thin, medium, heavy) и причёска. Пока подписи — модель героя со слоями
## придёт позже (§10.1); тогда по ним соберётся внешность.
@export var build: StringName = &"medium"
@export var hair: StringName = &""


static func by_id(wanted: StringName) -> HeroOrigin:
	if wanted == &"":
		return null
	var path := "%s/%s.tres" % [DIRECTORY, wanted]
	return load(path) as HeroOrigin if ResourceLoader.exists(path) else null


## Все происхождения в порядке экрана выбора.
static func all() -> Array[HeroOrigin]:
	var result: Array[HeroOrigin] = []
	for wanted in ORDER:
		var origin := by_id(wanted)
		if origin:
			result.append(origin)
	return result


## Телосложение героя по id происхождения; нет происхождения (старый сейв, тесты) — среднее.
static func build_of(wanted: StringName) -> StringName:
	var origin := by_id(wanted)
	return origin.build if origin else &"medium"
