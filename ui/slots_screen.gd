class_name SlotsScreen
extends Control
## «Загрузить» (§8.5, §8.12): пять мест сохранения, как в Dark Souls, — у каждого персонажа свой мир и своё развитие.
## Строка: оружие, кто это и сколько ему лет, где он и сколько сыграно, уровень и когда играли; внизу — во что вложены
## очки. Выбрать занятое — продолжить, пустое — начать на нём новую игру. Удалить — дважды (копия файла остаётся).
## Режим «замена» — новая игра, когда все места заняты: выбрать, кого заменить, тоже дважды.

signal closed
## Место выбрано (оно уже в GameState.slot): true — продолжить, false — новая игра.
signal picked(resume: bool)

const LIST := Rect2(228, 220, 1144, 470)

var replace := false
## Кого-то удалили или отложили: список в главном меню устарел.
var changed := false
var note: Label
var rows: Array[SlotRow] = []
var _hints: HBoxContainer
## Что спрошено и ждёт второго нажатия: "delete" или "replace"; место — выбранная строка.
var _asked := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	MenuKit.frame(self, "title_load")
	var list := VBoxContainer.new()
	list.position = LIST.position
	list.size = LIST.size
	list.add_theme_constant_override("separation", 4)
	add_child(list)
	for number in range(1, GameState.SLOTS + 1):
		var row := SlotRow.new()
		row.number = number
		list.add_child(row)
		row.chosen.connect(choose.bind(number))
		row.picked.connect(_on_picked.bind(row))
		rows.append(row)
	note = MenuKit.frame_note(self)
	_hints = MenuKit.frame_hints(self)
	Events.input_hints_changed.connect(_refresh_hints)


func open(to_replace := false) -> void:
	replace = to_replace
	changed = false
	visible = true
	refresh()
	rows[clampi(GameState.slot, 1, rows.size()) - 1].grab_focus()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func refresh() -> void:
	for row in rows:
		row.show_info(GameState.slot_info(row.number))
	_refresh_hints()


func current() -> SlotRow:
	return get_viewport().gui_get_focus_owner() as SlotRow


func _on_picked(row: SlotRow) -> void:
	_asked = ""
	note.text = "Свободных мест нет. Кого заменить новым героем?" if replace else row.about()
	_refresh_hints()


func _refresh_hints() -> void:
	if not visible:
		return
	var row := current()
	var act := "загрузить"
	if replace:
		act = "заменить"
	elif row == null or row.is_empty():
		act = "новая игра"
	var list := [[&"accept", act]]
	if row and not row.is_empty():
		list.append([&"clear", "удалить"])
	list.append([&"back", "назад"])
	MenuKit.hints(_hints, list)


## Нажали на место.
func choose(number: int) -> void:
	var row := rows[number - 1]
	if replace and not row.is_empty() and not _sure("replace", "Заменить: %s? Ещё раз %s — начать на его месте."):
		return
	GameState.slot = number
	if replace or row.is_empty():
		picked.emit(false)
		return
	GameState.probe_save()
	if GameState.can_resume():
		picked.emit(true)
		return
	# Не читается: файл отложен, место освободилось.
	changed = true
	refresh()
	note.text = GameState.load_note


func delete() -> void:
	var row := current()
	if row == null or row.is_empty() or not _sure("delete", "Удалить: %s? Ещё раз %s — удалить насовсем."):
		return
	GameState.delete_slot(row.number)
	changed = true
	refresh()
	note.text = "Удалено."
	Sfx.play_ui(&"glass_crack", -10.0)


## Первое нажатие спрашивает, второе — соглашается. Перешли на другую строку — вопрос снят.
func _sure(what: String, question: String) -> bool:
	if _asked == what:
		_asked = ""
		return true
	_asked = what
	note.text = question % [current().who(), KeyBindings.menu_hint(&"clear" if what == "delete" else &"accept")]
	return false


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel"):
		close()
	elif event is InputEventKey and event.physical_keycode == KEY_DELETE:
		delete()
	elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_X:
		delete()
	else:
		return
	get_viewport().set_input_as_handled()


## Строка места сохранения.
class SlotRow extends SettingsScreen.Row:
	signal chosen

	const TALL := 90.0
	const TEXT_X := 128.0

	var number := 1
	var info := {}
	var _icon: TextureRect
	var _where: Label
	var _level: Label
	var _when: Label

	func _build() -> void:
		super()
		custom_minimum_size.y = TALL
		var plate := Panel.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.02, 0.02, 0.025, 0.75)
		style.border_color = Color(0.45, 0.38, 0.27, 0.6)
		style.set_border_width_all(1)
		plate.add_theme_stylebox_override("panel", style)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.position = Vector2(NAME_X, 15)
		plate.size = Vector2(60, 60)
		add_child(plate)
		_icon = TextureRect.new()
		_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon.position = Vector2(4, 4)
		_icon.size = Vector2(52, 52)
		plate.add_child(_icon)
		name_label.offset_left = TEXT_X
		name_label.offset_top = 12
		name_label.offset_bottom = -40
		_where = _small(Vector2(TEXT_X, 50), 640, HORIZONTAL_ALIGNMENT_LEFT)
		_level = MenuKit.label(self, "", 24, MenuKit.INK)
		_level.position = Vector2(772, 14)
		_level.size = Vector2(320, 34)
		_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_when = _small(Vector2(772, 50), 320, HORIZONTAL_ALIGNMENT_RIGHT)

	func _small(at: Vector2, width: float, side: HorizontalAlignment) -> Label:
		var made := MenuKit.label(self, "", 19, MenuKit.DIM, 0.94)
		made.position = at
		made.size = Vector2(width, 28)
		made.horizontal_alignment = side
		return made

	func light(on: bool) -> void:
		super(on)
		_level.add_theme_color_override("font_color", MenuKit.LIT if on else MenuKit.INK)
		_where.add_theme_color_override("font_color", MenuKit.EMBER if on else MenuKit.DIM)
		if is_empty() and not on:
			name_label.add_theme_color_override("font_color", MenuKit.DIM)

	func is_empty() -> bool:
		return info.is_empty() or info["status"] == SaveStore.Status.NONE

	func readable() -> bool:
		return not info.is_empty() and GameState.slot_readable(info)

	## Кто это: «Ополченец, 22 года».
	func who() -> String:
		if not readable():
			return "место %d" % number
		var origin := HeroOrigin.by_id(info["origin"])
		return "%s, %s" % [origin.title if origin else "Безымянный", OriginSelect.age_text(int(info["age"]))]

	func show_info(to: Dictionary) -> void:
		info = to
		_icon.texture = null
		_where.text = ""
		_level.text = ""
		_when.text = ""
		if readable():
			name_label.text = who()
			var weapon: StringName = info["weapon"]
			_icon.texture = ItemCatalog.icon(weapon) if weapon != &"" else null
			var parts := PackedStringArray([LevelMenu.place_name(info["room"])])
			if StartMenu.time_text(info) != "":
				parts.append(StartMenu.time_text(info))
			parts.append(ItemCatalog.display_name(weapon) if weapon != &"" else "без оружия")
			_where.text = " · ".join(parts)
			_level.text = "Уровень %d" % info["level"]
			_when.text = when()
		elif is_empty():
			name_label.text = "Пусто"
		else:
			name_label.text = "Не читается"
			_where.text = "загрузить нельзя"
		light(has_focus())

	## «27.12.2026, 02:40» из 2026-12-27T02:40:11.
	func when() -> String:
		var at: String = info["at"]
		if at.length() < 16:
			return ""
		return "%s.%s.%s, %s" % [at.substr(8, 2), at.substr(5, 2), at.substr(0, 4), at.substr(11, 5)]

	## Строка внизу окна: во что вложены очки — по ней узнают развитие.
	func about() -> String:
		if is_empty():
			return "Здесь можно начать новую игру."
		if not readable():
			return info["note"]
		var points: Dictionary = info["points"]
		var params := points.keys().filter(func(param: int) -> bool: return points[param] > 0 and LevelMenu.PARAMS.has(param))
		params.sort_custom(func(a: int, b: int) -> bool: return points[a] > points[b])
		var parts := PackedStringArray()
		for param: int in params.slice(0, 4):
			parts.append("%s +%d" % [LevelMenu.PARAMS[param][0], points[param]])
		parts.append("отзвуки %s" % Hud._grouped(int(info["echoes"])))
		return " · ".join(parts)

	func _gui_input(event: InputEvent) -> void:
		var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
		if click or event.is_action_pressed("ui_accept"):
			accept_event()
			chosen.emit()
