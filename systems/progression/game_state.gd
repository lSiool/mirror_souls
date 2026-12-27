extends Node
## Состояние, которое переживает смерть и перезагрузку комнаты (§8.5):
## отзвуки, флаги мира, убитые враги, разбитое стекло, отзвук героя и активный осколок-чекпоинт.
## Всё это пишется на диск (save_game): игру можно закрыть и продолжить.

## Очков мастерства на каждую ступень (Dummy.Rank: обычный враг 1, мини-босс 2, босс 5).
## Первая ступень — 20 врагов, вторая — ещё 30, всего 50. Дальше — черновик (100, 175, 275 всего).
const MASTERY_NEEDS: Array[float] = [20.0, 30.0, 50.0, 75.0, 100.0]
## Закалённое стекло: сколько материала и отзвуков стоит каждый шаг, прибавка урона за шаг.
const GLASS_ITEM: StringName = &"tempered_glass"
const GLASS_MATERIAL: Array[int] = [1, 1, 2, 2, 3]
const GLASS_ECHOES: Array[int] = [100, 250, 500, 900, 1500]
const GLASS_DAMAGE_STEP := 0.12
const SAVE_VERSION := 6
## Луки — два простых, разного происхождения: [название, натяжение ×, урон ×]. Подобранный — в руке.
const BOWS := {
	&"bow_hunter": ["охотничий лук", 0.8, 0.85],
	&"bow_guard": ["лук стражи", 1.2, 1.2],
}
## Оружие ближнего боя, которое герой носит с собой: в руке одно, сменить — у осколка.
const WEAPONS: Array[StringName] = [&"stick", &"sword", &"candlestick", &"staff", &"greatsword", &"axe", &"dagger", &"torch", &"hammer", &"vampire_sword"]
## Щит-гоплон: продаётся с прилавка кузнеца часовни (data/shops/smith.tres, §6.2).
const SHIELD_ITEM: StringName = &"shield_hoplon"
## Пороги фонда деревни по стадиям восстановления (§8.3, черновик): леса, кровля, кузня, жители.
const VILLAGE_STAGES: Array[int] = [300, 800, 2000, 5000]

const SAVED_FIELDS: Array[String] = ["echoes", "flags", "weapon_id", "checkpoint_room", "checkpoint_reality",
	"checkpoint_path", "killed", "broken_glass", "broken_forever", "hero_echo", "mastery", "weapon_glass", "items", "bow_id",
	"second_weapon_id", "quick_slots", "arrow_slots", "active_arrow", "active_quick", "shield_slots", "spells", "spell_slots", "active_spell", "run_leftovers", "hub_return", "visited_rooms", "armor_slots", "ring_slots", "hero_origin", "village_fund", "boss_tries", "play_seconds", "absences"]
## Ушедший житель (absences) возвращается, когда случилось любое из трёх: герой отдохнул столько раз у осколков
## других мест, прошёл через столько других мест или победил ещё одного босса (§6.3, автор, 2026-12-27; числа — черновик).
const BACK_RESTS := 3
const BACK_ROOMS := 3

## Отзвуки прошлого (рабочее название; в интерфейсе — «Отзвуки») — валюта и опыт:
## выпадают из врагов, лежат в сундуках; тратятся у зеркала на «прожитые годы».
var echoes := 0
var flags := {}
## Оружие в руке; пусто — герой пока безоружен.
var weapon_id: StringName
## Второй набор оружия «с собой» (§8.12): пока место под него — меняется у осколка,
## смена наборов в бою придёт позже. Пусто — второго набора нет.
var second_weapon_id: StringName
## Лук в руке (BOWS); пусто — обычный, без множителей.
var bow_id: StringName
## Крестовина расходников (§8.12): id в ячейках по порядку верх, лево, право, низ (клавиши 1–4).
## Пусто — ячейка пуста. Предмет лежит не больше чем в одной ячейке; кончился — ячейка его помнит.
const QUICK_SLOTS := 4
var quick_slots := [&"", &"", &"", &""]
## Выбранная ячейка (2026-11-09, как в Dark Souls): 1–4 / правый курок + крестовина только
## выбирают, бросает «использовать» — G / тап правого курка.
var active_quick := 0
## Левая рука, как в Dark Souls: два гнезда щита, I и II; в руке — щит из I. Пусто — снят.
## Купленный щит сразу в I (по умолчанию там гоплон: пока его нет у героя, гнездо пусто).
const SHIELD_SLOTS := 2
var shield_slots := [SHIELD_ITEM, &""]
## Надетая броня по ячейкам (ArmorData.SLOTS): id доспеха или пусто.
var armor_slots := {&"head": &"", &"body": &"", &"hands": &"", &"legs": &""}
## Кольца (2026-12-03, как в Dark Souls): две ячейки, id кольца (ItemCatalog, раздел RING) или пусто.
## Колец в мире пока нет — ячейки ждут; что даёт кольцо, решится вместе с первыми кольцами (§8.6).
const RING_SLOTS := 2
var ring_slots := [&"", &""]
## Происхождение героя (HeroOrigin, §1.3), выбранное в начале игры; пусто — игра начата без выбора (тесты).
var hero_origin: StringName
## Вещи происхождения ждут в хижине — и уже взяты (§8.9). У сохранений до этого правила нет ни того, ни другого: всё на герое.
const GEAR_WAITS: StringName = &"gear_waits"
const GEAR_TAKEN: StringName = &"gear_taken"

## Стрелы (§6.2), как в Dark Souls: два гнезда лука, I и II; в каждом id особых стрел
## (data/arrows) или пусто — обычные, бесконечные. Что в гнёздах — выбирается у осколка,
## в бою «сменить стрелы» переключает active_arrow. Кончились особые — гнездо стреляет обычными.
const ARROW_SLOTS := 2
var arrow_slots := [&"", &""]
var active_arrow := 0
## Стеклянная магия (§6.2): выученные заклинания и ячейки магии. Ячеек открыто столько, сколько
## даёт Память (PlayerStats.spell_slots); здесь — их содержимое по порядку (до MAX_SPELL_SLOTS),
## пусто — ячейка пуста. В бою «сменить заклинание» листает непустые открытые ячейки.
const MAX_SPELL_SLOTS := 5
var spells := []
var spell_slots := [&"", &"", &"", &"", &""]
var active_spell := 0
## Сохранять ли на диск (тесты отключают) и куда.
var saves_enabled := true
## Места сохранения (§8.5): пять персонажей, как в Dark Souls. save_path — файл первого, у остальных рядом
## save_2.sav … save_5.sav; slot — кем играем сейчас.
const SLOTS := 5
var save_path := "user://save.sav"
var slot := 1
## Чем кончилось последнее чтение сохранения (probe_save / load_game) и что сказать игроку.
var load_status := SaveStore.Status.NONE
var load_note := ""
## Что в сохранении — для главного меню (_info_of); пусто — читать нечего.
var save_info := {}
var checkpoint_room: StringName
var checkpoint_reality: StringName = &"normal"
## Путь к узлу точки возрождения относительно корня комнаты.
var checkpoint_path: NodePath = ^"Spawns/PlayerStart"
## Убитые враги по реальностям: {реальность: {путь в комнате: true}}. Переход через зеркало
## их не воскрешает; отдых у осколка и смерть героя — воскрешают, как в Souls.
var killed := {}
## Разбитое стекло по реальностям, так же {реальность: {путь: true}}: до отдыха — как враги,
## навсегда — панели с сундуком или тайником (их отдых не трогает).
var broken_glass := {}
var broken_forever := {}
## Отзвук героя на месте последней гибели: {reality, position, amount, weapon, facing}; пусто — нет.
var hero_echo := {}
## Осколок, с которого герой перенёсся к главному (§8.4): комната, реальность, путь к осколку.
## От главного осколка к нему можно вернуться. Пусто — возвращаться некуда.
var hub_return := {}
## Награды уровней-забегов, которые герой не успел забрать (§8.11): id → сколько.
## Их продаёт стекольщик в хабе (лавка с ShopData.leftovers) по обычной цене предмета.
var run_leftovers := {}
## Сколько отзвуков герой пожертвовал на восстановление деревни (§8.3). При гибели не теряется.
var village_fund := 0
## Комнаты, где герой уже был: карта мира открывается по ним (§8.13). id → true.
var visited_rooms := {}
## Сколько раз герой вступал в бой с боссом: id (EnemyData.id) → число. По нему музыка решает,
## играть ли появление босса (§6.6).
var boss_tries := {}
## Сколько секунд идёт игра (меню её не останавливает — его время тоже считается). По нему жители уходят к себе (NpcModel).
var play_seconds := 0.0
## Кто ушёл со своего места: id → {"home": его комната, "rests", "rooms": пройденные места, "boss": побеждён ли босс}.
var absences := {}
## Опыт мастерства по типам оружия и шаги закалки по предметам.
var mastery := {}
var weapon_glass := {}
## Редкие предметы и грани: {id: сколько}. Смерть их не отнимает. Часть граней есть с начала.
var items := {&"facet_youth": 1, &"facet_experience": 1, &"facet_sole": 1, &"facet_grip": 1,
	&"facet_breath": 1, &"facet_eye": 1, &"facet_sip": 1}


## Начальные значения всего, что пишется в сохранение: «Новая игра» после выхода в главное
## меню начинает с них, а не с мира прошлой игры (автозагрузка живёт, пока открыта игра).
var _defaults := {}


func _ready() -> void:
	for key: String in SAVED_FIELDS:
		var value: Variant = get(key)
		_defaults[key] = value.duplicate(true) if value is Array or value is Dictionary else value


func _process(delta: float) -> void:
	play_seconds += delta


## Новая игра: всё, что пишется в сохранение, — как в начале.
func reset() -> void:
	for key: String in SAVED_FIELDS:
		var value: Variant = _defaults[key]
		set(key, value.duplicate(true) if value is Array or value is Dictionary else value)
	Events.echoes_changed.emit(echoes)
	Events.quick_items_changed.emit()
	Events.arrows_changed.emit()
	Events.spells_changed.emit()


## Новая игра за выбранное происхождение (§1.3): мир — как в начале, герой — с возрастом, очками
## характеристик и мастерством этого происхождения, в одной рубахе: вещи ждут в хижине (take_gear). Прогресс прошлой игры
## сбрасывается и в параметрах героя: ресурс PlayerStats живёт, пока открыта игра.
func apply_origin(origin: HeroOrigin, stats: PlayerStats) -> void:
	reset()
	hero_origin = origin.id
	stats.reset_progress()
	stats.age = origin.age
	for key: StringName in origin.stat_points:
		var param := PlayerStats.param_by_id(key)
		if param < 0:
			push_warning("HeroOrigin %s: нет характеристики %s" % [origin.id, key])
			continue
		for i in int(origin.stat_points[key]):
			stats.add_point(param as PlayerStats.Param)
	for type: StringName in origin.mastery:
		mastery[type] = float(origin.mastery[type])
	for slot: StringName in origin.wakes_in:
		var id: StringName = origin.wakes_in[slot]
		items[id] = maxi(item_count(id), 1)
		set_armor(slot, id)
	set_flag(GEAR_WAITS)


## Герой берёт свои вещи (OriginGear): оружие, одежда и предметы происхождения — в сумку, флаги происхождения — в силу.
## wear — сразу и надеть (снимки, инструменты). Возвращает взятое — для окна находки.
func take_gear(wear := false) -> Array[StringName]:
	var taken: Array[StringName] = []
	var origin := HeroOrigin.by_id(hero_origin)
	if origin == null or not has_flag(GEAR_WAITS):
		return taken
	set_flag(GEAR_WAITS, false)
	set_flag(GEAR_TAKEN)
	for flag in origin.flags:
		set_flag(flag)
	if origin.weapon_id != &"":
		own_weapon(origin.weapon_id)
		taken.append(origin.weapon_id)
	for id in origin.gear():
		items[id] = maxi(item_count(id), 1)
		taken.append(id)
		if wear:
			set_armor(ArmorData.by_id(id).slot, id)
	for id: StringName in origin.items:
		add_item(id, int(origin.items[id]), true)
		taken.append(id)
	if wear:
		weapon_id = origin.weapon_id
	return taken


func has_save() -> bool:
	return SaveStore.exists(slot_path())


## Записать мир; extra — то, что знает менеджер: где стоит герой и его параметры.
## Как именно файл пишется и чем защищён — SaveStore (§8.9).
func save_game(extra: Dictionary) -> void:
	if not saves_enabled:
		return
	var data := {}
	for key: String in SAVED_FIELDS:
		data[key] = get(key)
	data["version"] = SAVE_VERSION
	data["extra"] = extra
	SaveStore.write(slot_path(), data, SAVE_VERSION)


## Посмотреть на сохранение до меню: читается ли оно. Испорченный файл здесь же откладывается,
## прежняя копия встаёт на его место. Итог — в load_status и load_note (их показывает StartMenu).
func probe_save() -> SaveStore.Status:
	var found := SaveStore.read(slot_path(), SAVE_VERSION, _migrate)
	load_status = found.status
	load_note = found.note
	save_info = _info_of(found.data)
	return load_status


## Главное из сохранения, чтобы узнать персонажа, не загружая игру.
func _info_of(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {}
	var extra: Dictionary = data.get("extra", {})
	var stats: Dictionary = extra.get("stats", {})
	var level := int(stats.get("level", 0))
	return {"room": extra.get("room", &""), "seconds": data.get("play_seconds", 0.0), "level": level,
		"age": float(stats.get("age", 0.0)) + mini(level, PlayerStats.AGING_LEVELS) * PlayerStats.YEARS_PER_LEVEL,
		"origin": data.get("hero_origin", &""), "weapon": data.get("weapon_id", &""), "points": stats.get("points", {}),
		"echoes": data.get("echoes", 0)}


# ---------------------------------------------------------------- Места сохранения

## Файл места; без номера — того, кем играем.
func slot_path(number := 0) -> String:
	number = slot if number == 0 else number
	return save_path if number == 1 else "%s_%d.%s" % [save_path.get_basename(), number, save_path.get_extension()]


## Что лежит на месте: сведения о персонаже и status, note, at (когда играли). Только смотрит — файлы не трогает:
## испорченный отложит probe_save, когда место выберут.
func slot_info(number: int) -> Dictionary:
	var found := SaveStore.read(slot_path(number), SAVE_VERSION, _migrate, false)
	var info := _info_of(found.data)
	info.merge({"slot": number, "status": found.status, "note": found.note, "at": found.at})
	return info


func slots_info() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for number in range(1, SLOTS + 1):
		result.append(slot_info(number))
	return result


static func slot_readable(info: Dictionary) -> bool:
	return info["status"] == SaveStore.Status.OK or info["status"] == SaveStore.Status.RESTORED


## Встать на место, где играли последним, и посмотреть на него (probe_save). Читать нечего — на то, что не читается:
## его пометку увидит игрок.
func pick_last_slot() -> void:
	var last := 0
	var last_at := ""
	var failed := 0
	for info in slots_info():
		if slot_readable(info) and (last == 0 or info["at"] > last_at):
			last = info["slot"]
			last_at = info["at"]
		elif info["status"] == SaveStore.Status.FAILED and failed == 0:
			failed = info["slot"]
	slot = last if last > 0 else maxi(failed, 1)
	probe_save()


## Первое пустое место; все заняты — 0.
func free_slot() -> int:
	for number in range(1, SLOTS + 1):
		if not SaveStore.exists(slot_path(number)):
			return number
	return 0


## Удалить персонажа. Копия остаётся рядом файлом <имя>_backup_deleted_<время>.sav.
func delete_slot(number: int) -> void:
	SaveStore.backup(slot_path(number), "deleted")
	SaveStore.remove(slot_path(number))


## Можно ли продолжить игру: сохранение есть и читается.
func can_resume() -> bool:
	return load_status == SaveStore.Status.OK or load_status == SaveStore.Status.RESTORED


## Прочитать мир. Возвращает extra из сохранения; пусто — читать нечего (почему — load_status).
func load_game() -> Dictionary:
	var found := SaveStore.read(slot_path(), SAVE_VERSION, _migrate)
	# Испорченный файл отложен (и копия поднята) раньше, в probe_save: ту пометку не затираем.
	var restored: bool = found.status == SaveStore.Status.OK and load_status == SaveStore.Status.RESTORED
	var set_aside: bool = found.status == SaveStore.Status.NONE and load_status == SaveStore.Status.FAILED
	if not restored and not set_aside:
		load_status = found.status
		load_note = found.note
	if not can_resume():
		if load_status == SaveStore.Status.FAILED:
			push_warning("Сохранение не прочитано: %s (%s)" % [slot_path(), load_note])
		return {}
	var data: Dictionary = found.data
	# Чего в сохранении нет — как в начале игры: иначе осталось бы от персонажа, за которого играли только что.
	for key: String in SAVED_FIELDS:
		var value: Variant = data.get(key, _defaults[key])
		set(key, value.duplicate(true) if value is Array or value is Dictionary else value)
	Events.echoes_changed.emit(echoes)
	Events.quick_items_changed.emit()
	Events.arrows_changed.emit()
	Events.spells_changed.emit()
	return data.get("extra", {})


## Копия сохранения перед тем, как его затрёт новая игра. Возвращает путь копии (пусто — нечего копировать).
func backup_save(reason: String) -> String:
	return SaveStore.backup(slot_path(), reason) if saves_enabled else ""


## Перевод данных сохранения с версии from на from + 1 (зовёт SaveStore). Новое поле в
## SAVED_FIELDS = новая SAVE_VERSION и ветка здесь; без ветки поле просто получит значение по умолчанию.
func _migrate(data: Dictionary, from: int) -> Dictionary:
	match from:
		1:
			# Версия 2: фонд восстановления деревни (§8.3).
			data["village_fund"] = 0
		2:
			# Версия 3: две ячейки колец (§8.12). В сейвах dev до слияния с форком поле уже бывает.
			if not data.has("ring_slots"):
				data["ring_slots"] = [&"", &""]
		3:
			# Версия 4: счёт попыток у боссов (§6.6).
			data["boss_tries"] = {}
		4:
			# Версия 5: игровое время.
			data["play_seconds"] = 0.0
		5:
			# Версия 6: кто ушёл со своего места — кузнец горюет (§6.3).
			data["absences"] = {}
	data["version"] = from + 1
	return data


func add_echoes(amount: int) -> void:
	echoes += amount
	Events.echoes_changed.emit(echoes)


## Смерть: все отзвуки остаются в отзвуке героя на месте гибели.
## Прежний, не подобранный отзвук исчезает вместе со своими отзвуками.
func drop_echoes(reality: StringName, at: Vector3, weapon: StringName, facing: float) -> void:
	var kept := echoes
	hero_echo = {} if kept == 0 else {"reality": reality, "position": at, "amount": kept,
		"weapon": weapon, "facing": facing}
	echoes = 0
	Events.echoes_changed.emit(echoes)


## Герой коснулся своего отзвука: отзвуки возвращаются.
func take_hero_echo() -> void:
	var amount: int = hero_echo.get("amount", 0)
	hero_echo = {}
	add_echoes(amount)


## Мастерство: очки типа оружия.
func add_mastery(type: StringName, xp: float) -> void:
	if type == &"" or xp <= 0.0:
		return
	var before := mastery_step(type)
	if before >= MASTERY_NEEDS.size():
		return
	mastery[type] = mastery_xp(type) + xp
	var after := mastery_step(type)
	if after > before:
		Events.mastery_step_reached.emit(type, after)


func mastery_xp(type: StringName) -> float:
	return mastery.get(type, 0.0)


## Ступень 0…5.
func mastery_step(type: StringName) -> int:
	var left := mastery_xp(type)
	for i in MASTERY_NEEDS.size():
		if left < MASTERY_NEEDS[i]:
			return i
		left -= MASTERY_NEEDS[i]
	return MASTERY_NEEDS.size()


## Опыт внутри текущей ступени: (сколько набрано, сколько нужно); на последней — (0, 0).
func mastery_progress(type: StringName) -> Vector2:
	var step := mastery_step(type)
	if step >= MASTERY_NEEDS.size():
		return Vector2.ZERO
	var left := mastery_xp(type)
	for i in step:
		left -= MASTERY_NEEDS[i]
	return Vector2(left, MASTERY_NEEDS[step])


func glass_level(weapon_id: StringName) -> int:
	return weapon_glass.get(weapon_id, 0)


## Множитель урона от закалённого стекла.
func glass_damage_mult(weapon_id: StringName) -> float:
	return 1.0 + glass_level(weapon_id) * GLASS_DAMAGE_STEP


## Закалить оружие: хватает материала и отзвуков — шаг сделан.
func temper(weapon_id: StringName) -> bool:
	var level := glass_level(weapon_id)
	if level >= GLASS_MATERIAL.size() or item_count(GLASS_ITEM) < GLASS_MATERIAL[level] or echoes < GLASS_ECHOES[level]:
		return false
	items[GLASS_ITEM] = item_count(GLASS_ITEM) - GLASS_MATERIAL[level]
	add_echoes(-GLASS_ECHOES[level])
	weapon_glass[weapon_id] = level + 1
	return true


## Сколько штук в находке, о которой прямо сейчас говорит Events.item_found: окно пишет «×5».
var found_count := 1


## quiet — без окна находки: вещь показывают вместе с другими (Events.pack_found).
func add_item(id: StringName, count := 1, quiet := false) -> void:
	items[id] = item_count(id) + count
	if BOWS.has(id):
		# Как с оружием (take_weapon): лук уже есть — новый в сумку.
		if bow_id == &"":
			bow_id = id
		set_flag(&"has_bow")
	if is_consumable(id):
		# Новый расходник сам ложится в первую пустую ячейку, как в кармане Elden Ring.
		if not quick_slots.has(id) and quick_slots.has(&""):
			var slot := quick_slots.find(&"")
			quick_slots[slot] = id
			# Выбранная ячейка пуста — новинка сразу под рукой.
			if quick_item(active_quick) == &"" or item_count(quick_item(active_quick)) <= 0:
				active_quick = slot
		Events.quick_items_changed.emit()
	if is_arrow(id):
		# Новые стрелы сами ложатся в пустое гнездо — сперва во второе: первое для обычных.
		if not arrow_slots.has(id):
			for slot in [1, 0]:
				if arrow_slots[slot] == &"":
					arrow_slots[slot] = id
					break
		Events.arrows_changed.emit()
	if not quiet:
		found_count = count
		Events.item_found.emit(id)
		found_count = 1


## Боевой расходник (data/consumables): его можно положить в крестовину и бросить.
func is_consumable(id: StringName) -> bool:
	return ConsumableData.by_id(id) != null


## Особые стрелы (data/arrows): ложатся в гнездо лука, а не в крестовину.
func is_arrow(id: StringName) -> bool:
	return ArrowData.by_id(id) != null


## Чем стреляет лук сейчас: особые стрелы активного гнезда или пусто — обычные.
func current_arrow() -> StringName:
	var id: StringName = arrow_slots[active_arrow]
	return id if item_count(id) > 0 else &""


## Кнопка «сменить стрелы»: другое гнездо.
## Выучить заклинание: само ложится в первую пустую ячейку.
func learn_spell(id: StringName) -> void:
	if id in spells:
		return
	spells.append(id)
	var free := spell_slots.find(&"")
	if free >= 0:
		spell_slots[free] = id
	Events.spells_changed.emit()


## Заклинание в активной ячейке из открытых open; пусто — колдовать нечем.
func current_spell(open: int) -> StringName:
	var slot := _active_slot(open)
	return spell_slots[slot] if slot >= 0 else &""


## Следующая непустая открытая ячейка.
func swap_spell(open: int) -> void:
	var count := mini(open, MAX_SPELL_SLOTS)
	for step in range(1, count + 1):
		var slot := (active_spell + step) % count
		if spell_slots[slot] != &"":
			active_spell = slot
			break
	Events.spells_changed.emit()


func _active_slot(open: int) -> int:
	var count := mini(open, MAX_SPELL_SLOTS)
	if count <= 0:
		return -1
	if active_spell < count and spell_slots[active_spell] != &"":
		return active_spell
	for slot in count:
		if spell_slots[slot] != &"":
			return slot
	return -1


func swap_arrows() -> void:
	active_arrow = (active_arrow + 1) % ARROW_SLOTS
	Events.arrows_changed.emit()


## Положить стрелы в гнездо 0…1 (у осколка); из другого гнезда они уходят. Пусто — обычные.
func set_arrow_slot(slot: int, id: StringName) -> void:
	if slot < 0 or slot >= ARROW_SLOTS:
		return
	if id != &"" and arrow_slots.has(id):
		arrow_slots[arrow_slots.find(id)] = &""
	arrow_slots[slot] = id
	Events.arrows_changed.emit()


## Какие особые стрелы есть у героя (для выбора у осколка).
func owned_arrows() -> Array[StringName]:
	var result: Array[StringName] = []
	for id: StringName in items:
		if item_count(id) > 0 and is_arrow(id):
			result.append(id)
	return result


## Положить расходник в ячейку 0…3; из прежней ячейки он уходит. Пустой id — очистить ячейку.
func set_quick_slot(slot: int, id: StringName) -> void:
	if slot < 0 or slot >= QUICK_SLOTS:
		return
	if id != &"":
		var was := quick_slots.find(id)
		if was >= 0:
			quick_slots[was] = &""
	quick_slots[slot] = id
	Events.quick_items_changed.emit()


## Доспех (data/armor): надевается в свою ячейку брони.
func is_armor(id: StringName) -> bool:
	return ArmorData.by_id(id) != null


## Надеть доспех в его ячейку или снять (id пусто — снять из ячейки slot).
func set_armor(slot: StringName, id: StringName) -> void:
	if not armor_slots.has(slot):
		return
	var data := ArmorData.by_id(id)
	if id != &"" and (data == null or data.slot != slot or item_count(id) <= 0):
		return
	armor_slots[slot] = id


## Кольцо — предмет раздела RING (ItemCatalog).
func is_ring(id: StringName) -> bool:
	return ItemCatalog.ITEMS.has(id) and ItemCatalog.ITEMS[id][1] == ItemCatalog.Kind.RING


## Надеть кольцо в ячейку 0…1 или снять (id пусто). Одно кольцо — в одной ячейке: из другой оно уходит.
func set_ring(slot: int, id: StringName) -> void:
	if slot < 0 or slot >= RING_SLOTS:
		return
	if id != &"" and (not is_ring(id) or item_count(id) <= 0):
		return
	if id != &"" and ring_slots.has(id):
		ring_slots[ring_slots.find(id)] = &""
	ring_slots[slot] = id


## Какую долю урона этого вида снимает надетая броня (огонь лавы — &"fire").
func armor_resist(kind: StringName) -> float:
	var total := 0.0
	for slot: StringName in armor_slots:
		var data := ArmorData.by_id(armor_slots[slot])
		if data and item_count(armor_slots[slot]) > 0:
			total += float(data.resist.get(kind, 0.0))
	return minf(total, ArmorData.MAX_RESIST)


## Щит в гнездо 0…1; из другого гнезда он уходит. Пустой id — снять.
func set_shield_slot(slot: int, id: StringName) -> void:
	if slot < 0 or slot >= SHIELD_SLOTS:
		return
	if id != &"" and shield_slots.has(id):
		shield_slots[shield_slots.find(id)] = &""
	shield_slots[slot] = id


## Щит в руке (гнездо I), если он у героя есть.
func worn_shield() -> StringName:
	var id: StringName = shield_slots[0]
	return id if id != &"" and item_count(id) > 0 else &""


## Выбрать ячейку крестовины 0…3 (верх, лево, право, низ).
func select_quick(slot: int) -> void:
	if slot < 0 or slot >= QUICK_SLOTS or slot == active_quick:
		return
	active_quick = slot
	Events.quick_items_changed.emit()


func quick_item(slot: int) -> StringName:
	return quick_slots[slot] if slot >= 0 and slot < QUICK_SLOTS else &""


func item_count(id: StringName) -> int:
	return items.get(id, 0)


func owned_bows() -> Array[StringName]:
	var result: Array[StringName] = []
	for id: StringName in BOWS:
		if item_count(id) > 0:
			result.append(id)
	return result


## Оружие взято в руку — теперь оно у героя с собой. Без надписи: её показывает находка.
## Герой получил оружие — подобрал, подарили (§6.2, автор 2026-12-27): в руку, только пока руки пусты.
## Есть что-то в руке — новое в сумку: сменить его игрок решает сам в «Снаряжении».
func take_weapon(id: StringName, hero: Player) -> void:
	own_weapon(id)
	if weapon_id == &"" and hero != null:
		hero.equip(id)
	Events.item_found.emit(id)


func own_weapon(id: StringName) -> void:
	if WEAPONS.has(id) and item_count(id) == 0:
		items[id] = 1


func owned_weapons() -> Array[StringName]:
	var result: Array[StringName] = []
	for id: StringName in WEAPONS:
		if item_count(id) > 0:
			result.append(id)
	return result


func bow_draw_mult() -> float:
	return BOWS[bow_id][1] if BOWS.has(bow_id) else 1.0


func bow_damage_mult() -> float:
	return BOWS[bow_id][2] if BOWS.has(bow_id) else 1.0


## Потратить один предмет; false — его нет.
func take_item(id: StringName) -> bool:
	if item_count(id) <= 0:
		return false
	items[id] = item_count(id) - 1
	if quick_slots.has(id):
		Events.quick_items_changed.emit()
	if arrow_slots.has(id):
		Events.arrows_changed.emit()
	return true


## Не забранная награда уровня-забега — торговцу (§8.11).
func add_leftover(id: StringName, count := 1) -> void:
	run_leftovers[id] = run_leftovers.get(id, 0) + count


## Купить у торговца упущенное: всю стопку разом. false — нет такого или не хватает отзвуков.
func buy_leftover(id: StringName) -> bool:
	var count: int = run_leftovers.get(id, 0)
	var cost := ItemCatalog.price(id) * count
	if count == 0 or echoes < cost:
		return false
	run_leftovers.erase(id)
	add_echoes(-cost)
	add_item(id, count)
	return true


func visit(room: StringName) -> void:
	visited_rooms[room] = true


func visited(room: StringName) -> bool:
	return visited_rooms.has(room)


func set_flag(id: StringName, value := true) -> void:
	var changed: bool = flags.get(id, false) != value
	flags[id] = value
	if changed:
		Events.flag_changed.emit(id, value)


## Стадия восстановления деревни (§8.3): 0 — пепелище, дальше по порогам фонда VILLAGE_STAGES.
func village_stage() -> int:
	var stage := 0
	for need: int in VILLAGE_STAGES:
		if village_fund >= need:
			stage += 1
	return stage


## Сколько ещё нужно до следующей стадии; 0 — деревня отстроена.
func village_need() -> int:
	var stage := village_stage()
	return 0 if stage >= VILLAGE_STAGES.size() else VILLAGE_STAGES[stage] - village_fund


## Пожертвовать отзвуки на деревню. Возвращает новую стадию, если она наступила, иначе 0.
## Флаги village_stage_N читают комнаты (FlagShown), жители (appear_flag) и лавки (ShopData).
func donate(amount: int) -> int:
	amount = mini(amount, echoes)
	if amount <= 0:
		return 0
	var before := village_stage()
	add_echoes(-amount)
	village_fund += amount
	var after := village_stage()
	for stage in range(before + 1, after + 1):
		set_flag(StringName("village_stage_%d" % stage))
	return after if after > before else 0


## Житель ушёл (кузнец горюет, §6.3); home — его комната: отдых и проход в ней не считаются.
func go_away(id: StringName, home: StringName) -> void:
	absences[id] = {"home": home, "rests": 0, "rooms": [], "boss": false}


func is_away(id: StringName) -> bool:
	if not absences.has(id):
		return false
	var gone: Dictionary = absences[id]
	return not gone.boss and gone.rests < BACK_RESTS and gone.rooms.size() < BACK_ROOMS


## Что герой успел, пока их нет. Зовёт RoomManager: отдых у осколка, дверь в другое место, победа над боссом.
func rested_at(room: StringName) -> void:
	for gone: Dictionary in absences.values():
		if room != StringName(gone.home):
			gone.rests += 1


func entered(room: StringName) -> void:
	for gone: Dictionary in absences.values():
		if room != StringName(gone.home) and not gone.rooms.has(room):
			gone.rooms.append(room)


func beat_boss() -> void:
	for gone: Dictionary in absences.values():
		gone.boss = true


func has_flag(id: StringName) -> bool:
	return flags.get(id, false)


func set_checkpoint(room: StringName, reality: StringName, path: NodePath) -> void:
	checkpoint_room = room
	checkpoint_reality = reality
	checkpoint_path = path


func mark_killed(reality: StringName, path: NodePath) -> void:
	_mark(killed, reality, path)


func killed_in(reality: StringName) -> Array:
	return killed.get(reality, {}).keys()


func mark_glass(reality: StringName, path: NodePath, forever: bool) -> void:
	_mark(broken_forever if forever else broken_glass, reality, path)


func broken_glass_in(reality: StringName) -> Array:
	return broken_glass.get(reality, {}).keys() + broken_forever.get(reality, {}).keys()


## Отдых у осколка или смерть героя: враги оживают, скаты и панели с засадой снова целы.
func restore_world() -> void:
	killed.clear()
	broken_glass.clear()


func _mark(table: Dictionary, reality: StringName, path: NodePath) -> void:
	if not table.has(reality):
		table[reality] = {}
	table[reality][path] = true
