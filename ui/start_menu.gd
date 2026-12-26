class_name StartMenu
extends Control
## Главное меню (§8.12) — первый экран игры: логотип, продолжить (что в сохранении — строкой ниже), новая игра,
## настройки, титры, выход. Фон — MenuBackdrop.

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

var settings: SettingsScreen
var credits: CreditsScreen
var buttons: Array[Button] = []
var _front: Control
var _strip: Control
var _hints: HBoxContainer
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
	if can_resume:
		_button("Продолжить", func() -> void: chosen.emit(true))
	_button("Новая игра", func() -> void: chosen.emit(false))
	_button("Настройки", open_settings)
	_button("Титры", open_credits)
	_button("Выйти из игры", func() -> void: get_tree().quit())
	var about := note if note != "" else (info_line(info) if can_resume else "")
	if about != "":
		var line := MenuKit.label(_front, about, 19, MenuKit.EMBER, 0.94)
		line.name = "Info"
		line.position = LIST_AT + Vector2(42, buttons.size() * ROW.y + 10)
		line.size = Vector2(560, 60)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	buttons[0].grab_focus()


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
	var minutes := int(float(about.get("seconds", 0.0)) / 60.0)
	var parts := PackedStringArray([LevelMenu.place_name(about.get("room", &"")), OriginSelect.age_text(int(about.get("age", 0)))])
	if minutes > 0:
		parts.append("%d ч %d мин" % [minutes / 60, minutes % 60] if minutes >= 60 else "%d мин" % minutes)
	return " · ".join(parts)
