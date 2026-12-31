class_name KeyBindings
## Клавиши и кнопки (§8.12 «Управление»): что игрок может переназначить, как это назвать на экране и как хранить.
## У действия три места: клавиша, вторая клавиша (или кнопка мыши) и геймпад. Раскладка по умолчанию — project.godot;
## в настройки пишется только то, что от неё отличается. Esc и Start всегда открывают паузу и не переназначаются.
## Меню ходят по своим действиям ui_* — install_menu_keys() добавляет к ним WASD, E и кнопки геймпада.

enum Slot { KEY, KEY_2, PAD }

const SLOTS := 3
const ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down", &"jump", &"roll", &"attack",
	&"block", &"finisher", &"shoot", &"interact", &"interact_next", &"heal", &"quick_use", &"quick_1", &"quick_2", &"quick_3", &"quick_4",
	&"quick_hold", &"weapon_swap", &"arrow_swap", &"spell_swap", &"hook", &"lantern", &"map"]
const NAMES := {
	&"move_left": "Влево", &"move_right": "Вправо", &"move_up": "Вверх, лезть", &"move_down": "Вниз",
	&"jump": "Прыжок", &"roll": "Перекат, держать — бег", &"attack": "Удар", &"block": "Блок, парирование",
	&"finisher": "Добивание", &"shoot": "Лук", &"interact": "Взаимодействие", &"interact_next": "Другое действие рядом", &"heal": "Зелье",
	&"quick_use": "Бросить расходник", &"quick_1": "Расходник: верх", &"quick_2": "Расходник: лево",
	&"quick_3": "Расходник: право", &"quick_4": "Расходник: низ", &"quick_hold": "Расходники на геймпаде",
	&"weapon_swap": "Сменить оружие", &"arrow_swap": "Сменить стрелы", &"spell_swap": "Сменить заклинание",
	&"hook": "Крюк на цепи", &"lantern": "Фонарь", &"map": "Карта",
}
## Действия стика: у них настраивается мёртвая зона.
const STICK: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]
## Меню → [клавиша, кнопка геймпада] сверх того, что у ui_* уже есть (стрелки, Enter, Esc, крестовина, стик).
const MENU := {
	&"ui_up": [KEY_W, -1], &"ui_down": [KEY_S, -1], &"ui_left": [KEY_A, -1], &"ui_right": [KEY_D, -1],
	&"ui_accept": [KEY_E, JOY_BUTTON_A], &"ui_cancel": [-1, JOY_BUTTON_B],
}
## Подсказки меню: команда → [клавиатура, геймпад].
const MENU_HINTS := {&"accept": ["E", "A"], &"back": ["Esc", "B"], &"next": ["Tab", "RB"], &"reset": ["R", "Y"],
	&"clear": ["Del", "X"], &"left": ["←", "◂"], &"right": ["→", "▸"]}
const PAD_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "Крест ↑", JOY_BUTTON_DPAD_DOWN: "Крест ↓",
	JOY_BUTTON_DPAD_LEFT: "Крест ←", JOY_BUTTON_DPAD_RIGHT: "Крест →",
}
const AXIS_NAMES := {JOY_AXIS_LEFT_X: ["Стик ←", "Стик →"], JOY_AXIS_LEFT_Y: ["Стик ↑", "Стик ↓"],
	JOY_AXIS_RIGHT_X: ["Пр. стик ←", "Пр. стик →"], JOY_AXIS_RIGHT_Y: ["Пр. стик ↑", "Пр. стик ↓"],
	JOY_AXIS_TRIGGER_LEFT: ["LT", "LT"], JOY_AXIS_TRIGGER_RIGHT: ["RT", "RT"]}
const KEY_NAMES := {KEY_LEFT: "←", KEY_RIGHT: "→", KEY_UP: "↑", KEY_DOWN: "↓", KEY_SPACE: "Пробел", KEY_ESCAPE: "Esc",
	KEY_BACKSPACE: "Bksp", KEY_PAGEUP: "PgUp", KEY_PAGEDOWN: "PgDn"}
const MOUSE_NAMES := {MOUSE_BUTTON_LEFT: "ЛКМ", MOUSE_BUTTON_RIGHT: "ПКМ", MOUSE_BUTTON_MIDDLE: "СКМ",
	MOUSE_BUTTON_WHEEL_UP: "Колесо ↑", MOUSE_BUTTON_WHEEL_DOWN: "Колесо ↓", MOUSE_BUTTON_XBUTTON1: "Мышь 4", MOUSE_BUTTON_XBUTTON2: "Мышь 5"}
## Не отдаются действиям: пауза, снимок экрана и отладка (F1–F6).
const RESERVED_KEYS: Array[Key] = [KEY_ESCAPE, KEY_PRINT, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_META]
const STICK_PUSH := 0.6

## Последним играли с геймпада — подсказки показывают его кнопки.
static var pad := false


static func install_menu_keys() -> void:
	for action: StringName in MENU:
		var key: int = MENU[action][0]
		var button: int = MENU[action][1]
		if key >= 0:
			var event := InputEventKey.new()
			event.physical_keycode = key as Key
			_add_once(action, event)
		if button >= 0:
			var event := InputEventJoypadButton.new()
			event.button_index = button as JoyButton
			_add_once(action, event)


static func _add_once(action: StringName, event: InputEvent) -> void:
	event.device = -1
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)


# ---------------------------------------------------------------- Места

## Что стоит на местах действия: [клавиша, вторая, геймпад]; пустое место — null.
static func slots(action: StringName) -> Array:
	return _to_slots(InputMap.action_get_events(action))


static func default_slots(action: StringName) -> Array:
	return _to_slots(ProjectSettings.get_setting("input/%s" % action, {}).get("events", []))


static func _to_slots(events: Array) -> Array:
	var result: Array = [null, null, null]
	for event: InputEvent in events:
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			if result[Slot.PAD] == null:
				result[Slot.PAD] = event
		elif result[Slot.KEY] == null:
			result[Slot.KEY] = event
		elif result[Slot.KEY_2] == null:
			result[Slot.KEY_2] = event
	return result


static func _put(action: StringName, places: Array) -> void:
	InputMap.action_erase_events(action)
	for event: InputEvent in places:
		if event:
			InputMap.action_add_event(action, event)


## Поставить событие на место. Занято другим действием — они меняются местами. Возвращает, у кого забрали.
static func bind(action: StringName, slot: Slot, event: InputEvent) -> StringName:
	event = clean(event)
	if event == null or not fits(slot, event):
		return &""
	var mine := slots(action)
	var old: InputEvent = mine[slot]
	var taken: StringName = &""
	for other in ACTIONS:
		var theirs := slots(other)
		for i in SLOTS:
			if theirs[i] == null or (other == action and i == slot) or not same(theirs[i], event):
				continue
			if other == action:
				mine[i] = old
			else:
				theirs[i] = old
				_put(other, theirs)
				taken = other
	mine[slot] = event
	_put(action, mine)
	return taken


## Убрать назначение. Последнюю клавишу действия убрать нельзя: им станет не воспользоваться.
static func clear(action: StringName, slot: Slot) -> bool:
	var places := slots(action)
	var other: Variant = places[Slot.KEY_2] if slot == Slot.KEY else places[Slot.KEY]
	if places[slot] == null or (slot != Slot.PAD and other == null):
		return false
	places[slot] = null
	_put(action, places)
	return true


static func reset() -> void:
	for action in ACTIONS:
		_put(action, default_slots(action))


# ---------------------------------------------------------------- События

## Событие для хранения: только сама клавиша, кнопка или ось; остальное (мышь ехала, стик чуть тронут) — null.
static func clean(event: InputEvent) -> InputEvent:
	var result: InputEvent = null
	if event is InputEventKey:
		var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if code == KEY_NONE or code in RESERVED_KEYS:
			return null
		result = InputEventKey.new()
		result.physical_keycode = code
	elif event is InputEventMouseButton and MOUSE_NAMES.has(event.button_index):
		result = InputEventMouseButton.new()
		result.button_index = event.button_index
	elif event is InputEventJoypadButton and event.button_index != JOY_BUTTON_START:
		result = InputEventJoypadButton.new()
		result.button_index = event.button_index
	elif event is InputEventJoypadMotion and absf(event.axis_value) >= STICK_PUSH:
		result = InputEventJoypadMotion.new()
		result.axis = event.axis
		result.axis_value = signf(event.axis_value)
	if result:
		result.device = -1
	return result


static func fits(slot: Slot, event: InputEvent) -> bool:
	return (slot == Slot.PAD) == (event is InputEventJoypadButton or event is InputEventJoypadMotion)


static func same(a: InputEvent, b: InputEvent) -> bool:
	return a != null and b != null and to_text(a) == to_text(b)


## Событие строкой для файла настроек: key:69, mouse:1, pad:0, axis:4:1.
static func to_text(event: InputEvent) -> String:
	if event is InputEventKey:
		return "key:%d" % event.physical_keycode
	if event is InputEventMouseButton:
		return "mouse:%d" % event.button_index
	if event is InputEventJoypadButton:
		return "pad:%d" % event.button_index
	if event is InputEventJoypadMotion:
		return "axis:%d:%d" % [event.axis, int(signf(event.axis_value))]
	return ""


static func from_text(text: String) -> InputEvent:
	var parts := text.split(":")
	var event: InputEvent = null
	if parts.size() < 2 or not parts[1].is_valid_int():
		return null
	var code := parts[1].to_int()
	match parts[0]:
		"key":
			event = InputEventKey.new()
			event.physical_keycode = code as Key
		"mouse":
			event = InputEventMouseButton.new()
			event.button_index = code as MouseButton
		"pad":
			event = InputEventJoypadButton.new()
			event.button_index = code as JoyButton
		"axis":
			event = InputEventJoypadMotion.new()
			event.axis = code as JoyAxis
			event.axis_value = -1.0 if parts.size() > 2 and parts[2] == "-1" else 1.0
	return clean(event)


## Что отличается от раскладки по умолчанию: действие → три строки.
static func changed() -> Dictionary:
	var result := {}
	for action in ACTIONS:
		var now := slots(action).map(func(e: InputEvent) -> String: return to_text(e))
		if now != default_slots(action).map(func(e: InputEvent) -> String: return to_text(e)):
			result[action] = now
	return result


## Поставить сохранённое. Испорченная строка — место по умолчанию.
static func restore(saved: Dictionary) -> void:
	reset()
	for action in ACTIONS:
		var texts: Variant = saved.get(action)
		if not texts is Array or (texts as Array).size() != SLOTS:
			continue
		var places := default_slots(action)
		for i in SLOTS:
			var event := from_text(str(texts[i]))
			if str(texts[i]) == "" or (event and fits(i as Slot, event)):
				places[i] = event
		_put(action, places)


# ---------------------------------------------------------------- Названия

static func event_name(event: InputEvent) -> String:
	if event is InputEventKey:
		return KEY_NAMES.get(event.physical_keycode, OS.get_keycode_string(event.physical_keycode))
	if event is InputEventMouseButton:
		return MOUSE_NAMES.get(event.button_index, "Мышь %d" % event.button_index)
	if event is InputEventJoypadButton:
		return PAD_NAMES.get(event.button_index, "Кнопка %d" % event.button_index)
	if event is InputEventJoypadMotion:
		var sides: Array = AXIS_NAMES.get(event.axis, ["Ось", "Ось"])
		return sides[0] if event.axis_value < 0.0 else sides[1]
	return "—"


## Подпись действия для подсказок: клавиша или кнопка того, на чём играют сейчас.
static func hint(action: StringName) -> String:
	var places := slots(action)
	if pad and places[Slot.PAD]:
		return event_name(places[Slot.PAD])
	return event_name(places[Slot.KEY] if places[Slot.KEY] else places[Slot.KEY_2])


## «J/ЛКМ» — обе клавиши действия.
static func keys_hint(action: StringName) -> String:
	if pad:
		return hint(action)
	var names := PackedStringArray()
	for event: InputEvent in slots(action).slice(0, 2):
		if event:
			names.append(event_name(event))
	return "/".join(names)


## Чем листать действия рядом: на геймпаде, пока игрок не назначил своё, — тем же, чем стрелы.
static func flip_action() -> StringName:
	return &"arrow_swap" if pad and slots(&"interact_next")[Slot.PAD] == null else &"interact_next"


static func menu_hint(command: StringName) -> String:
	return MENU_HINTS[command][1 if pad else 0]


## «[E] выбрать    [Esc] назад» — строка внизу меню.
static func menu_line(accept: String, back: String) -> String:
	return "[%s] %s    [%s] %s" % [menu_hint(&"accept"), accept, menu_hint(&"back"), back]
