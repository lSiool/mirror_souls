class_name DialogueBox
extends CanvasLayer
## Разговор (§9): субтитры без окна, как в Dark Souls (вариант A, автор, 2026-12-27) — низ кадра темнеет,
## на нём имя и реплика по центру. Редкий выбор («да / нет») встаёт НАД репликой: её всегда видно целиком.
## Сам текст ведёт Dialogic 2 — здесь только его узлы (DialogicNode_*), собранные кодом, как остальной
## интерфейс игры. Открывает и закрывает разговор Story (talk — таймлайн, tell — реплики жителя).
## Всё появляется и гаснет плавно (автор, 2026-12-28): реплика — FadingText, ушедшее — след _fade_out().
## Ввод: «взаимодействие» или Enter торопит появление и листает; варианты — стрелки / стик / крестовина и та же кнопка;
## «перекат», «пауза» или Esc — уйти, не дослушав. Подсказки нет, как в Souls (автор, 2026-12-27): нажал не то —
## под репликой на миг загорается нужная клавиша.

const MAX_CHOICES := 5
## Столько букв на странице: при обычном размере — не больше трёх строк. Длиннее — делится по предложениям (pages).
const PAGE := 165
const WIDTH := 960.0
const INK := Color(0.92, 0.88, 0.8)
## Насколько выше текста начинается затемнение.
const SHADE_OVER := 170.0
## Сколько горит подсказка, когда игрок нажимает не то.
const KEY_TIME := 1.6

var name_label: DialogicNode_NameLabel
var text_label: FadingText
var choices: Array[DialogicNode_ChoiceButton] = []

var _root: Control
var _shade: TextureRect
var _column: VBoxContainer
## О чём выбор — строка над вариантами (Story.ask).
var _ask: Label
var _list: BoxContainer
var _key: Label
var _key_tween: Tween
## Следы ушедшего текста: узел уже занят новым или спрятан, а копия на его месте догорает.
var _traces: Control
var _shade_tween: Tween
var _name_tween: Tween
## Варианты, которые сейчас на экране, и последний под курсором.
var _offered: Array[DialogicNode_ChoiceButton] = []
var _picked: DialogicNode_ChoiceButton


func _ready() -> void:
	layer = 20
	_shade = TextureRect.new()
	_shade.texture = _dusk()
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_shade.modulate.a = 0.0
	_traces = _full_rect()
	_root = _full_rect()
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 8)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_column)
	_column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 18)
	_column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_column.resized.connect(_fit_shade)
	_ask = _centred(MenuKit.label(_column, "", 23, MenuKit.EMBER))
	# Пустой список места не занимает; прятать его нельзя: Dialogic не найдёт кнопок в скрытом родителе.
	_list = BoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_list.add_theme_constant_override("separation", 6)
	_column.add_child(_list)
	for i in MAX_CHOICES:
		choices.append(_choice())
	name_label = DialogicNode_NameLabel.new()
	name_label.use_character_color = false
	name_label.hide_when_empty = false
	name_label.add_theme_font_override("font", MenuKit.font())
	name_label.add_theme_color_override("font_color", MenuKit.GOLD)
	_shadowed(_centred(name_label))
	_column.add_child(name_label)
	text_label = FadingText.new()
	text_label.textbox_root = _root
	text_label.alignment = DialogicNode_DialogText.Alignment.CENTER
	text_label.fit_content = true
	text_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_line_look(text_label)
	_column.add_child(text_label)
	_key = MenuKit.key_cap(_column, "E")
	_key.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_key.add_theme_color_override("font_color", MenuKit.LIT)
	_key.add_theme_font_size_override("font_size", 20)
	var lit := _key.get_theme_stylebox("normal") as StyleBoxFlat
	lit.border_color = MenuKit.GOLD
	lit.shadow_color = Color(MenuKit.EMBER, 0.55)
	lit.shadow_size = 9
	_key.modulate.a = 0.0
	text_label.started_revealing_text.connect(_balance)
	text_label.leaving.connect(_fade_line)
	# Поторопили: прежнее уже не нужно.
	text_label.finished_revealing_text.connect(_clear_traces)
	Dialogic.Text.speaker_updated.connect(_on_speaker)
	Dialogic.Choices.question_shown.connect(_on_question)
	Dialogic.Choices.choice_selected.connect(func(_info: Dictionary) -> void: _end_question())
	Events.input_hints_changed.connect(_fit_text)
	_fit_text()
	_end_question()
	_root.hide()
	_root.visibility_changed.connect(_on_shown)


func _full_rect() -> Control:
	var made := Control.new()
	made.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(made)
	return made


# --- Появление и исчезание -------------------------------------------------

## Разговор начался — затемнение и имя проступают; кончился — всё гаснет, а герой уже свободен.
func _on_shown() -> void:
	var open := _root.visible
	if _shade_tween:
		_shade_tween.kill()
	_shade_tween = create_tween()
	_shade_tween.tween_property(_shade, "modulate:a", 1.0 if open else 0.0, FadingText.APPEAR)
	if open:
		_clear_traces()
		_appear_name(0.0)
		return
	_fade_label(name_label, MenuKit.GOLD)
	_fade_line()
	text_label.text = ""


## Заговорил другой: прежнее имя гаснет вместе с репликой. Сигнал приходит до смены имени на плашке.
func _on_speaker(_who: DialogicCharacter) -> void:
	if is_open():
		_fade_label(name_label, MenuKit.GOLD)
		_appear_name(FadingText.LEAVE)


func _appear_name(wait: float) -> void:
	if _name_tween:
		_name_tween.kill()
	name_label.modulate.a = 0.0
	_name_tween = create_tween()
	_name_tween.tween_property(name_label, "modulate:a", 1.0, FadingText.APPEAR).set_delay(wait)


## Затемнение подстраивается под высоту текста; пока оно на экране — плавно.
func _fit_shade() -> void:
	var top := -_column.size.y - SHADE_OVER
	if _shade.modulate.a < 0.05:
		_shade.offset_top = top
	else:
		create_tween().tween_property(_shade, "offset_top", top, FadingText.LEAVE)


func _fade_line() -> void:
	var trace := RichTextLabel.new()
	trace.bbcode_enabled = true
	_line_look(trace)
	trace.add_theme_font_size_override("normal_font_size", text_label.get_theme_font_size("normal_font_size"))
	trace.text = text_label.text
	_fade_out(trace, text_label, text_label.modulate.a)


## Имя, вопрос или вариант ответа — копией с тем же шрифтом и на том же месте.
func _fade_label(source: Control, color: Color, alpha := 1.0) -> Label:
	var trace := _centred(MenuKit.label(_traces, source.get("text"), source.get_theme_font_size("font_size"), color))
	trace.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shadowed(trace)
	_fade_out(trace, source, source.modulate.a * alpha)
	return trace


func _fade_out(trace: Control, source: Control, alpha: float) -> void:
	if trace.get_parent() == null:
		_traces.add_child(trace)
	trace.position = source.global_position
	trace.size = source.size
	trace.modulate.a = alpha
	var tween := trace.create_tween()
	tween.tween_property(trace, "modulate:a", 0.0, FadingText.LEAVE)
	tween.tween_callback(trace.queue_free)


func _clear_traces() -> void:
	for trace in _traces.get_children():
		trace.queue_free()


## Вариант ответа показался или спрятан (сам или вместе с разговором).
func _on_offer(button: DialogicNode_ChoiceButton) -> void:
	if button.is_visible_in_tree():
		if button not in _offered:
			_offered.append(button)
	elif button in _offered:
		_offered.erase(button)
		var trace := _fade_label(button, MenuKit.LIT if button == _picked else MenuKit.INK, _list.modulate.a)
		if button == _picked:
			_lay_strip(trace)


# --- Текст -----------------------------------------------------------------

## Реплика жителя — на страницы: не длиннее PAGE букв, целыми предложениями; «\n» в тексте — всегда новая страница.
static func pages(text: String) -> PackedStringArray:
	var result := PackedStringArray()
	for part in text.split("\n", false):
		var page := ""
		for sentence in _sentences(part):
			if page != "" and page.length() + 1 + sentence.length() > PAGE:
				result.append(page)
				page = ""
			page += (" " if page != "" else "") + sentence
		if page != "":
			result.append(page)
	return result


## Предложение кончается точкой, «!», «?» или «…», за которыми пробел и не строчная буква.
static func _sentences(text: String) -> PackedStringArray:
	var result := PackedStringArray()
	var from := 0
	for i in range(1, text.length() - 1):
		var next := text[i + 1]
		if text[i] == " " and text[i - 1] in ".!?…»" and next == next.to_upper() and next not in "—–-":
			if text[i - 1] == "»" and text[i - 2] not in ".!?…":
				continue
			result.append(text.substr(from, i - from))
			from = i + 1
	result.append(text.substr(from))
	return result


## Размер реплик — из настроек игрока (§8.12).
func _fit_text() -> void:
	var size := Settings.text_size(28)
	name_label.add_theme_font_size_override("font_size", Settings.text_size(23))
	_ask.add_theme_font_size_override("font_size", Settings.text_size(23))
	text_label.add_theme_font_size_override("normal_font_size", size)
	# Место под три строки держится всегда: имя не прыгает от страницы к странице.
	text_label.custom_minimum_size.y = ceilf(MenuKit.font().get_height(size) + 4.0) * 3.0 + 12.0
	_balance()
	for button in choices:
		button.add_theme_font_size_override("font_size", Settings.text_size(27))


## О чём спрашивают (Story.ask): строка появится над вариантами вместе с ними.
func ask(text: String) -> void:
	_ask.text = text


## Строки примерно равной длины: последнее слово не остаётся одно.
func _balance() -> void:
	var font := MenuKit.font()
	var size := Settings.text_size(28)
	var text := text_label.get_parsed_text()
	var height := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, size).y
	var width := WIDTH
	while width > WIDTH * 0.4 and font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width - 20.0, size).y <= height:
		width -= 20.0
	text_label.custom_minimum_size.x = minf(width + 16.0, WIDTH)


## Enter (и A на геймпаде) — то же, что «взаимодействие»; остальные клавиши зажигают подсказку.
func _input(event: InputEvent) -> void:
	if not is_open() or not _is_press(event) or event.is_action("interact"):
		return
	var choosing := not shown_choices().is_empty()
	var space: bool = event is InputEventKey and event.physical_keycode == KEY_SPACE
	if event.is_action("ui_accept") and not space:
		# Выбор подтверждает сама кнопка под курсором.
		if not choosing:
			Dialogic.Inputs.handle_input()
			get_viewport().set_input_as_handled()
		return
	for action: StringName in [&"roll", &"pause", &"ui_cancel"]:
		if event.is_action(action) and Story.cutscene == null:
			return
	if choosing:
		if event is InputEventMouseButton:
			return
		for action: StringName in [&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"move_up", &"move_down", &"move_left", &"move_right"]:
			if event.is_action(action):
				return
		# Пробел для кнопок Godot — тоже «да»; здесь ответ только на своей клавише.
		if space:
			get_viewport().set_input_as_handled()
	light_key()


static func _is_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and event.physical_keycode not in KeyBindings.RESERVED_KEYS
	if event is InputEventMouseButton:
		return event.pressed and event.button_index <= MOUSE_BUTTON_MIDDLE
	return event is InputEventJoypadButton and event.pressed


## Загорается одна клавиша — та, что листает.
func light_key() -> void:
	_key.text = KeyBindings.hint(&"interact")
	if _key_tween:
		_key_tween.kill()
	_key_tween = create_tween()
	_key_tween.tween_property(_key, "modulate:a", 1.0, 0.12)
	_key_tween.tween_interval(KEY_TIME)
	_key_tween.tween_property(_key, "modulate:a", 0.0, 0.5)


func _on_question(info: Dictionary) -> void:
	var count: int = info.choices.size()
	# Два коротких ответа — рядом, списком — если их больше.
	_list.vertical = count > 2
	for button in choices:
		button.custom_minimum_size.x = 420.0 if _list.vertical else 190.0
	_ask.visible = _ask.text != ""
	_list.modulate.a = 0.0
	create_tween().tween_property(_list, "modulate:a", 1.0, 0.3)


func _end_question() -> void:
	if _ask.is_visible_in_tree():
		_fade_label(_ask, MenuKit.EMBER)
	_ask.text = ""
	_ask.hide()


## W / S и стик листают варианты так же, как стрелки (у стрелок это делает сам фокус кнопок).
func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("roll") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if Story.leave():
			get_viewport().set_input_as_handled()
		return
	var step := 0
	for move: Array in [["move_down", "ui_down", 1], ["move_right", "ui_right", 1], ["move_up", "ui_up", -1], ["move_left", "ui_left", -1]]:
		if event.is_action_pressed(move[0]) and not event.is_action(move[1]):
			step = move[2]
	if step == 0:
		return
	var shown: Array[DialogicNode_ChoiceButton] = []
	for button in choices:
		if button.is_visible_in_tree():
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
		if button.is_visible_in_tree():
			shown.append(button.text)
	return shown


func _choice() -> DialogicNode_ChoiceButton:
	var button := DialogicNode_ChoiceButton.new()
	button.custom_minimum_size.y = 42
	button.add_theme_font_override("font", MenuKit.font())
	button.add_theme_color_override("font_color", MenuKit.INK)
	for state in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, MenuKit.LIT)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_list.add_child(button)
	var strip := _lay_strip(button)
	strip.hide()
	button.focus_entered.connect(func() -> void:
		strip.show()
		_picked = button)
	button.focus_exited.connect(strip.hide)
	button.visibility_changed.connect(_on_offer.bind(button))
	return button


func _lay_strip(under: Control) -> Control:
	var strip := MenuKit.strip(under)
	strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	strip.show_behind_parent = true
	return strip


## Вид реплики — общий у самой строки и её следа.
func _line_look(label: RichTextLabel) -> void:
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("normal_font", MenuKit.font())
	label.add_theme_color_override("default_color", INK)
	label.add_theme_constant_override("line_separation", 4)
	_shadowed(label)


func _centred(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


## Тень под буквами: реплика читается и там, где затемнение ещё прозрачно.
func _shadowed(control: Control) -> void:
	control.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	control.add_theme_constant_override("shadow_outline_size", 6)
	control.add_theme_constant_override("shadow_offset_x", 0)
	control.add_theme_constant_override("shadow_offset_y", 1)


static func _dusk() -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.88)])
	ramp.offsets = PackedFloat32Array([0.0, 0.55])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	return texture
