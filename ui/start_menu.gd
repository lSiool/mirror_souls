class_name StartMenu
extends Control
## Главное меню (§8.12) — первый экран игры: логотип, продолжить последним персонажем (что в сохранении — строкой
## ниже), загрузить другого (SlotsScreen), новая игра, настройки, титры, выход. Фон — MenuBackdrop.
## chosen(true) — продолжить место GameState.slot, chosen(false) — начать на нём новую игру.

signal chosen(resume: bool)

const LOGO := Rect2(84, 34, 400, 380)
const LIST_AT := Vector2(104, 426)
const ROW := Vector2(430, 58)

## Сохранение читается: без этого кнопки «Продолжить» нет (§8.9).
var can_resume := true
## Что сказать о сохранении: восстановлено из копии, повреждено и отложено…
var note := ""
## Что в сохранении: место, возраст, время в игре (GameState.save_info).
var info := {}
## Пять мест сохранения (GameState.slots_info); все пустые — «Загрузить» нет.
var slots: Array[Dictionary] = []

var settings: SettingsScreen
var credits: CreditsScreen
var slots_screen: SlotsScreen
var buttons: Array[Button] = []
var _front: Control
var _strip: Control
var _hints: HBoxContainer
var _info: Label
var _last: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(MenuBackdrop.new())
	_front = Control.new()
	_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_front)
	MenuKit.image(_front, "logo_mirror_souls", LOGO.position, LOGO.size)
	_strip = MenuKit.strip(_front)
	_strip.size = Vector2(ROW.x, 50)
	_info = MenuKit.label(_front, "", 19, MenuKit.EMBER, 0.94)
	_info.name = "Info"
	_info.size = Vector2(560, 60)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fill()
	_hints = HBoxContainer.new()
	_hints.position = Vector2(LIST_AT.x + 42, 838)
	_front.add_child(_hints)
	Events.input_hints_changed.connect(_refresh_hints)
	_refresh_hints()
	settings = SettingsScreen.new()
	add_child(settings)
	settings.closed.connect(_back_to_list)
	credits = CreditsScreen.new()
	add_child(credits)
	credits.closed.connect(_back_to_list)
	slots_screen = SlotsScreen.new()
	add_child(slots_screen)
	slots_screen.closed.connect(_back_from_slots)
	slots_screen.picked.connect(func(resume: bool) -> void: chosen.emit(resume))
	buttons[0].grab_focus()


## Пункты: «Продолжить» и «Загрузить» — только если есть кого.
func _fill() -> void:
	for button in buttons:
		button.queue_free()
	buttons.clear()
	if can_resume:
		_button("Продолжить", func() -> void: chosen.emit(true))
	if slots.any(func(place: Dictionary) -> bool: return place["status"] != SaveStore.Status.NONE):
		_button("Загрузить", open_slots.bind(false))
	_button("Новая игра", new_game)
	_button("Настройки", open_settings)
	_button("Титры", open_credits)
	_button("Выйти из игры", func() -> void: get_tree().quit())
	_info.text = note if note != "" else (info_line(info) if can_resume else "")
	_info.position = LIST_AT + Vector2(42, buttons.size() * ROW.y + 6)


## Новый персонаж садится на пустое место; все заняты — выбрать, кого заменить.
func new_game() -> void:
	var free := GameState.free_slot()
	if free == 0:
		open_slots(true)
		return
	GameState.slot = free
	chosen.emit(false)


func open_slots(replace: bool) -> void:
	_front.visible = false
	slots_screen.open(replace)


## Кого-то удалили — «Продолжить» может быть уже про другого.
func _back_from_slots() -> void:
	if slots_screen.changed:
		GameState.pick_last_slot()
		can_resume = GameState.can_resume()
		note = GameState.load_note
		info = GameState.save_info
		slots = GameState.slots_info()
		_fill()
		_last = buttons[0]
	_back_to_list()


func open_settings() -> void:
	_front.visible = false
	settings.open()


func open_credits() -> void:
	_front.visible = false
	credits.open()


func _back_to_list() -> void:
	_front.visible = true
	_last.grab_focus()


func _refresh_hints() -> void:
	MenuKit.hints(_hints, [[&"accept", "выбрать"]])


func _button(text: String, on_pressed: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.position = LIST_AT + Vector2(0, buttons.size() * ROW.y)
	button.size = Vector2(ROW.x, 50)
	button.add_theme_font_override("font", MenuKit.font())
	button.add_theme_font_size_override("font_size", 31)
	button.add_theme_color_override("font_color", MenuKit.INK)
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, MenuKit.LIT)
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var plain := StyleBoxEmpty.new()
		plain.content_margin_left = 42
		button.add_theme_stylebox_override(state, plain)
	button.pressed.connect(on_pressed)
	button.mouse_entered.connect(button.grab_focus)
	button.focus_entered.connect(func() -> void:
		_last = button
		_strip.position = button.position)
	_front.add_child(button)
	buttons.append(button)


## «Двор часовни · 17 лет · 3 ч 12 мин».
static func info_line(about: Dictionary) -> String:
	if about.is_empty():
		return ""
	var parts := PackedStringArray([LevelMenu.place_name(about.get("room", &"")), OriginSelect.age_text(int(about.get("age", 0)))])
	if time_text(about) != "":
		parts.append(time_text(about))
	return " · ".join(parts)


## «3 ч 12 мин»; меньше минуты — пусто.
static func time_text(about: Dictionary) -> String:
	var minutes := int(float(about.get("seconds", 0.0)) / 60.0)
	if minutes < 1:
		return ""
	return "%d ч %d мин" % [minutes / 60, minutes % 60] if minutes >= 60 else "%d мин" % minutes
