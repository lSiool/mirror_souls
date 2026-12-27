class_name Lessons
## Обучение по ходу игры (§8.12): чему герой уже научился. Память — флаги GameState, показывают — LessonCard (в мире),
## PausePanel и EquipmentScreen (в меню). Урок идёт один раз: сделал — больше не подсказываем.

## Надеть взятые вещи: Esc → «Снаряжение» → ячейка → вещь. Начинается, когда герой взял вещи в хижине (OriginGear).
const WEAR: StringName = &"lesson_wear"
## Лезть по лестнице.
const LADDER: StringName = &"lesson_ladder"


static func known(id: StringName) -> bool:
	# Кто дошёл до площади раньше, чем появился урок, лестницу уже прошёл: другой дороги туда нет.
	return GameState.has_flag(id) or (id == LADDER and GameState.visited_rooms.has(&"village_square"))


static func learn(id: StringName) -> void:
	GameState.set_flag(id)


## Вещи взяты, но ещё не надеты, — урок идёт.
static func wearing() -> bool:
	return GameState.has_flag(GameState.GEAR_TAKEN) and not known(WEAR)


## Вести ли по меню: урок идёт и подсказки включены в настройках.
static func guiding() -> bool:
	return wearing() and Settings.value(&"hints")


## Ячейки брони, для которых в сумке лежит вещь героя: {ячейка: вещь}. Пусто — всё надето.
static func to_wear() -> Dictionary:
	var left := {}
	var origin := HeroOrigin.by_id(GameState.hero_origin)
	if origin == null:
		return left
	for id in origin.gear():
		var armor := ArmorData.by_id(id)
		if GameState.item_count(id) > 0 and GameState.armor_slots[armor.slot] != id:
			left[armor.slot] = id
	return left
