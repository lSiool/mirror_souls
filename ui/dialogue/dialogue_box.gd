class_name DialogueBox
extends CanvasLayer
## Окно диалога (§9): имя, реплика и варианты ответа внизу экрана, в тоне готического HUD.
## Сам текст ведёт Dialogic 2 — здесь только его узлы (DialogicNode_*), собранные кодом, как
## остальной интерфейс игры. Открывает и закрывает окно Story.talk().
## Ввод: «взаимодействие» листает реплики; варианты — стрелки / крестовина и «взаимодействие» или Enter.

const MAX_CHOICES := 5
const INK := Color(0.86, 0.82, 0.74)
const GOLD := Color(0.9, 0.78, 0.55)
const PANEL := Color(0.05, 0.045, 0.05, 0.9)
const EDGE := Color(0.42, 0.34, 0.24)

var name_label: DialogicNode_NameLabel
var text_label: DialogicNode_DialogText
var choices: Array[DialogicNode_ChoiceButton] = []

var _root: Control


func _ready() -> void:
	layer = 20
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var frame := PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 96)
	frame.grow_horizontal = Control.GROW_DIRECTION_BOTH
	frame.grow_vertical = Control.GROW_DIRECTION_BEGIN
	frame.custom_minimum_size = Vector2(880, 150)
	frame.add_theme_stylebox_override("panel", _style(PANEL, EDGE))
	_root.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	frame.add_child(column)
	name_label = DialogicNode_NameLabel.new()
	name_label.use_character_color = false
	name_label.add_theme_color_override("font_color", GOLD)
	column.add_child(name_label)
	text_label = DialogicNode_DialogText.new()
	text_label.textbox_root = _root
	text_label.fit_content = true
	text_label.custom_minimum_size = Vector2(840, 64)
	text_label.add_theme_color_override("default_color", INK)
	column.add_child(text_label)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	column.add_child(list)
	for i in MAX_CHOICES:
		var button := DialogicNode_ChoiceButton.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 36
		button.add_theme_color_override("font_color", INK)
		button.add_theme_color_override("font_focus_color", GOLD)
		button.add_theme_color_override("font_hover_color", GOLD)
		button.add_theme_stylebox_override("normal", _style(Color(0, 0, 0, 0), Color(0, 0, 0, 0)))
		button.add_theme_stylebox_override("focus", _style(Color(0.16, 0.13, 0.1, 0.9), EDGE))
		button.add_theme_stylebox_override("hover", _style(Color(0.16, 0.13, 0.1, 0.9), EDGE))
		button.add_theme_stylebox_override("pressed", _style(Color(0.22, 0.18, 0.13, 0.9), GOLD))
		list.add_child(button)
		choices.append(button)
	Events.input_hints_changed.connect(_fit_text)
	_fit_text()
	_root.hide()


## Размер реплик — из настроек игрока (§8.12).
func _fit_text() -> void:
	name_label.add_theme_font_size_override("font_size", Settings.text_size(22))
	text_label.add_theme_font_size_override("normal_font_size", Settings.text_size(24))
	for button in choices:
		button.add_theme_font_size_override("font_size", Settings.text_size(22))


## W / S и стик листают варианты так же, как стрелки (у стрелок это делает сам фокус кнопок).
func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	var step := 0
	if event.is_action_pressed("move_down") and not event.is_action("ui_down"):
		step = 1
	elif event.is_action_pressed("move_up") and not event.is_action("ui_up"):
		step = -1
	if step == 0:
		return
	var shown: Array[DialogicNode_ChoiceButton] = []
	for button in choices:
		if button.visible:
			shown.append(button)
	if shown.is_empty():
		return
	var at := shown.find(get_viewport().gui_get_focus_owner())
	shown[posmod(at + step, shown.size())].grab_focus()
	get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _root.visible


## Какие варианты сейчас на экране (тексты по порядку) — для тестов и отладки.
func shown_choices() -> PackedStringArray:
	var shown := PackedStringArray()
	for button in choices:
		if button.visible:
			shown.append(button.text)
	return shown


func _style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_content_margin_all(14)
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style
