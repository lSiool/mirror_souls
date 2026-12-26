class_name SettingsScreen
extends Control
## Экран настроек (§8.12): окно в кованой раме, четыре раздела — Звук, Экран, Управление, Игра. Один и тот же в
## главном меню и в паузе. Всё меняется сразу, кнопки «Применить» нет (числа и файл — Settings, клавиши — KeyBindings).
## Ввод: вверх-вниз — строка, влево-вправо — значение, Tab / LB и RB — раздел, R / Y — раздел к началу (дважды),
## Esc / B — назад; мышью — навести, щёлкнуть, тянуть ползунок. На «Управлении»: выбрать место и нажать новую клавишу.

signal closed

const PANEL := Rect2(150, 12, 1300, 831)
const LIST := Rect2(228, 284, 1150, 418)
const TAB_X := 286.0
const TAB_STEP := 270.0
const TAB_WIDTH := 240.0
const ON_OFF: Array[String] = ["Выключены", "Включены"]
const SECTIONS: Array[String] = ["ЗВУК", "ЭКРАН", "УПРАВЛЕНИЕ", "ИГРА"]
enum Section { SOUND, SCREEN, CONTROLS, GAME }
## Что относится к разделу — для «по умолчанию».
const SECTION_FIELDS := {
	Section.SOUND: [&"volume", &"music", &"world", &"ambience", &"voice", &"ui"],
	Section.SCREEN: [&"window", &"resolution", &"quality", &"vsync", &"fps", &"brightness"],
	Section.CONTROLS: [&"vibration", &"deadzone"],
	Section.GAME: [&"shake", &"text", &"hints"],
}
const HINTS := [[&"left", ""], [&"right", "изменить"], [&"next", "раздел"], [&"reset", "по умолчанию"], [&"back", "назад"]]
const BIND_HINTS := [[&"accept", "назначить"], [&"clear", "убрать"], [&"next", "раздел"], [&"reset", "по умолчанию"], [&"back", "назад"]]
const WINDOW_NAMES: Array[String] = ["В окне", "Без рамки", "Полный экран"]
const QUALITY_NAMES: Array[String] = ["Низкое", "Среднее", "Высокое", "Наивысшее"]
const TEXT_NAMES: Array[String] = ["Обычный", "Крупный", "Очень крупный"]
## Звук-проба при сдвиге ползунка: слышно именно ту громкость, которую крутишь.
const SAMPLES := {&"world": &"sword_block", &"voice": &"player_jump_voice"}
const SAMPLE_PAUSE := 0.18

var section := Section.SOUND
## Ждёт клавишу: место, которое назначают (null — не ждёт).
var waiting: BindCell
var note: Label
var _tabs: Array[Button] = []
var _tab_line: TextureRect
var _pages: Array[ScrollContainer] = []
var _hints: HBoxContainer
var _tab_key: Label
var _sparks: GPUParticles2D
var _spark_t := 0.0
var _sample_t := 0.0
## «По умолчанию» нажато один раз — ждёт второго.
var _reset_asked := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	MenuKit.image(self, "panel", PANEL.position, PANEL.size)
	var ember := MenuKit.image(self, "panel_ember", PANEL.position, PANEL.size)
	var smoulder := ShaderMaterial.new()
	smoulder.shader = preload("res://effects/ui/smoulder.gdshader")
	smoulder.set_shader_parameter(&"noise", MenuKit.smoke_noise())
	ember.material = smoulder
	MenuKit.image(self, "title_settings", Vector2(540, 62), Vector2(520, 112))
	MenuKit.image(self, "divider", Vector2(470, 160), Vector2(660, 42))
	var line := ColorRect.new()
	line.color = Color(0.45, 0.36, 0.24, 0.35)
	line.position = Vector2(250, 260)
	line.size = Vector2(1100, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	_tab_line = MenuKit.image(self, "tabline", Vector2.ZERO, Vector2(230, 34))
	_tab_key = MenuKit.key_cap(self, "")
	_tab_key.position = Vector2(214, 215)
	for i in SECTIONS.size():
		_tabs.append(_tab(i))
		_pages.append(_page())
	_build_sound(_list(Section.SOUND))
	_build_screen(_list(Section.SCREEN))
	_build_controls(_list(Section.CONTROLS))
	_build_game(_list(Section.GAME))
	note = MenuKit.label(self, "", 21, MenuKit.EMBER, 0.94)
	note.position = Vector2(230, 710)
	note.size = Vector2(1140, 34)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hints = HBoxContainer.new()
	_hints.position = Vector2(0, 848)
	_hints.size = Vector2(1600, 34)
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hints)
	_sparks = MenuKit.burst()
	add_child(_sparks)
	Events.input_hints_changed.connect(_refresh_hints)


func open(at := Section.SOUND) -> void:
	visible = true
	waiting = null
	show_section(at)


func close() -> void:
	if not visible:
		return
	_stop_waiting()
	visible = false
	closed.emit()


func show_section(to: Section) -> void:
	_stop_waiting()
	section = to
	_reset_asked = false
	for i in SECTIONS.size():
		_tabs[i].add_theme_color_override("font_color", MenuKit.GOLD if i == section else MenuKit.DIM)
		_pages[i].visible = i == section
	_tab_line.position = Vector2(TAB_X + section * TAB_STEP + 5.0, 244.0)
	_pages[section].scroll_vertical = 0
	refresh()
	for row in rows():
		var first := row.first_focus()
		if first:
			first.grab_focus()
			return


## Строки открытого раздела.
func rows() -> Array[Row]:
	var result: Array[Row] = []
	for child in _list(section).get_children():
		if child is Row:
			result.append(child)
	return result


func refresh() -> void:
	for row in rows():
		row.refresh()
	_refresh_hints()


func _refresh_hints() -> void:
	if not visible:
		return
	MenuKit.hints(_hints, BIND_HINTS if _focused_cell() else HINTS)
	_tab_key.text = KeyBindings.menu_hint(&"next")


# ---------------------------------------------------------------- Разделы

func _build_sound(list: VBoxContainer) -> void:
	_slider(list, &"volume", "Общая громкость", "Всё сразу.")
	_slider(list, &"music", "Музыка", "Темы мест и боссов.")
	_slider(list, &"world", "Бой и мир", "Удары, шаги, стекло, двери и ловушки.")
	_slider(list, &"ambience", "Окружение", "Ветер, дождь, костры, молот кузнеца — всё, чем звучит место.")
	_slider(list, &"voice", "Голоса", "Крики людей, рёв и вой зверей.")
	_slider(list, &"ui", "Интерфейс", "Звуки меню и надписей.")


func _build_screen(list: VBoxContainer) -> void:
	_choice(list, &"window", "Режим окна", "Полный экран берёт монитор целиком, «без рамки» легче сворачивать.",
		[Settings.WindowMode.WINDOW, Settings.WindowMode.BORDERLESS, Settings.WindowMode.FULLSCREEN], WINDOW_NAMES)
	_choice(list, &"resolution", "Разрешение", "В окне — размер окна, на весь экран — чёткость мира. Меню чёткие всегда.",
		Settings.resolutions(), Settings.resolutions().map(_size_name))
	_choice(list, &"quality", "Качество", "Тени, сглаживание и размытие дали. Меняется сразу, без перезапуска.",
		[Settings.Quality.LOW, Settings.Quality.MEDIUM, Settings.Quality.HIGH, Settings.Quality.MAX], QUALITY_NAMES)
	_choice(list, &"vsync", "Вертикальная синхронизация", "Убирает разрывы картинки. Без неё отклик чуть быстрее.",
		[false, true], ["Выключена", "Включена"])
	_choice(list, &"fps", "Предел кадров", "Меньше кадров — тише вентиляторы и дольше батарея.",
		Settings.FPS_LIMITS, Settings.FPS_LIMITS.map(func(n: int) -> String: return "Без предела" if n == 0 else str(n)))
	_slider(list, &"brightness", "Яркость", "Середина — как задумано.")


func _build_controls(list: VBoxContainer) -> void:
	_slider(list, &"vibration", "Вибрация геймпада", "Толчок в руках вместе с тряской камеры. Ноль — выключена.")
	_slider(list, &"deadzone", "Мёртвая зона стика", "Герой идёт сам — прибавь. Стик отвечает поздно — убавь.", 0.1, 0.7)
	list.add_child(BindHead.new())
	for action in KeyBindings.ACTIONS:
		var row := BindRow.new()
		row.action = action
		_add_row(list, row, KeyBindings.NAMES[action], "Занятая клавиша поменяется местами с этой. Пауза — всегда Esc и Start.")
		for cell in row.cells:
			cell.pressed.connect(wait_for.bind(cell))
			cell.focus_entered.connect(_refresh_hints)


func _build_game(list: VBoxContainer) -> void:
	_slider(list, &"shake", "Тряска камеры", "Насколько сильно кадр вздрагивает от ударов. Ноль — стоит ровно.")
	_choice(list, &"text", "Размер текста", "Реплики, подсказки и надписи в игре. Меню остаются прежними.", [0, 1, 2], TEXT_NAMES)
	_choice(list, &"hints", "Подсказки управления", "Строки с клавишами внизу экрана.", [false, true], ON_OFF)


static func _size_name(size: Vector2i) -> String:
	return "%d × %d" % [size.x, size.y] if size != Vector2i.ZERO else "Авто"


func _slider(list: VBoxContainer, id: StringName, title: String, about: String, from := 0.0, to := 1.0) -> void:
	var row := SliderRow.new()
	row.id = id
	row.from = from
	row.to = to
	row.changed.connect(_on_slid.bind(row))
	_add_row(list, row, title, about)


func _choice(list: VBoxContainer, id: StringName, title: String, about: String, options: Array, names: Array) -> void:
	var row := ChoiceRow.new()
	row.id = id
	row.options = options
	row.names.assign(names)
	row.changed.connect(func() -> void: Sfx.play_ui(&"glass_glint", -12.0))
	_add_row(list, row, title, about)


func _add_row(list: VBoxContainer, row: Row, title: String, about: String) -> void:
	row.title = title
	list.add_child(row)
	row.picked.connect(func() -> void:
		_reset_asked = false
		if waiting == null:
			note.text = about
		_refresh_hints())


func _tab(index: int) -> Button:
	var tab := Button.new()
	tab.text = SECTIONS[index]
	tab.flat = true
	tab.focus_mode = Control.FOCUS_NONE
	tab.position = Vector2(TAB_X + index * TAB_STEP, 206)
	tab.size = Vector2(TAB_WIDTH, 46)
	tab.add_theme_font_override("font", MenuKit.font())
	tab.add_theme_font_size_override("font_size", 26)
	tab.add_theme_color_override("font_hover_color", MenuKit.LIT)
	for state in ["normal", "hover", "pressed", "focus"]:
		tab.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	tab.pressed.connect(show_section.bind(index))
	add_child(tab)
	return tab


func _page() -> ScrollContainer:
	var page := ScrollContainer.new()
	page.position = LIST.position
	page.size = LIST.size
	page.follow_focus = true
	page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := page.get_v_scroll_bar()
	bar.custom_minimum_size.x = 6
	for part: Array in [["scroll", Color(0.3, 0.24, 0.16, 0.25)], ["grabber", Color(0.62, 0.48, 0.28, 0.8)],
			["grabber_highlight", MenuKit.GOLD], ["grabber_pressed", MenuKit.GOLD]]:
		var style := StyleBoxFlat.new()
		style.bg_color = part[1]
		style.content_margin_left = 3
		style.content_margin_right = 3
		bar.add_theme_stylebox_override(part[0], style)
	add_child(page)
	var list := VBoxContainer.new()
	list.name = "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 0)
	page.add_child(list)
	return page


func _list(at: Section) -> VBoxContainer:
	return _pages[at].get_node(^"List") as VBoxContainer


# ---------------------------------------------------------------- Ввод

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if waiting:
		if not event is InputEventMouseMotion:
			get_viewport().set_input_as_handled()
			_catch(event)
		return
	if not event.is_pressed() or event.is_echo():
		return
	var key: Key = (event as InputEventKey).physical_keycode if event is InputEventKey else KEY_NONE
	var button: int = (event as InputEventJoypadButton).button_index if event is InputEventJoypadButton else -1
	if event is InputEventMouseButton:
		return
	if key == KEY_R or button == JOY_BUTTON_Y:
		ask_reset()
	elif event.is_action_pressed("ui_cancel"):
		close()
	elif key == KEY_TAB or button == JOY_BUTTON_RIGHT_SHOULDER or button == JOY_BUTTON_LEFT_SHOULDER:
		var back: bool = button == JOY_BUTTON_LEFT_SHOULDER or (event is InputEventKey and event.shift_pressed)
		show_section(posmod(section + (-1 if back else 1), SECTIONS.size()) as Section)
		Sfx.play_ui(&"glass_glint", -16.0)
	elif (key == KEY_DELETE or button == JOY_BUTTON_X) and _focused_cell():
		_clear(_focused_cell())
	else:
		return
	get_viewport().set_input_as_handled()


## «По умолчанию» спрашивает второй раз: одно случайное нажатие не должно стирать раскладку.
func ask_reset() -> void:
	if not _reset_asked:
		_reset_asked = true
		note.text = "Вернуть раздел «%s» к началу? Ещё раз %s — вернуть." % [SECTIONS[section].capitalize(), KeyBindings.menu_hint(&"reset")]
		return
	_reset_asked = false
	Settings.reset(SECTION_FIELDS[section], section == Section.CONTROLS)
	note.text = "Раздел — как в начале."
	Sfx.play_ui(&"glass_glint", -12.0)
	refresh()


func _focused_cell() -> BindCell:
	return get_viewport().gui_get_focus_owner() as BindCell if is_inside_tree() else null


## Ждать новую клавишу для этого места.
func wait_for(cell: BindCell) -> void:
	waiting = cell
	_reset_asked = false
	cell.text = "…"
	note.text = "Нажми кнопку геймпада. Start или Esc — отмена." if cell.slot == KeyBindings.Slot.PAD \
		else "Нажми клавишу или кнопку мыши. Esc — отмена."


func _stop_waiting() -> void:
	if waiting:
		waiting.refresh()
	waiting = null


func _catch(event: InputEvent) -> void:
	var cell := waiting
	var for_pad := cell.slot == KeyBindings.Slot.PAD
	if event.is_echo() or not (event.is_pressed() or event is InputEventJoypadMotion):
		return
	var pad_cancel := event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index \
		== (JOY_BUTTON_START if for_pad else JOY_BUTTON_B)
	if pad_cancel or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE):
		_stop_waiting()
		note.text = "Оставлено как было."
		return
	var made := KeyBindings.clean(event)
	if made == null:
		if event is InputEventKey:
			note.text = "Эта клавиша занята игрой — выбери другую."
		return
	if not KeyBindings.fits(cell.slot, made):
		return
	var taken := KeyBindings.bind(cell.action, cell.slot, made)
	waiting = null
	_keep_keys()
	note.text = "«%s»: %s" % [KeyBindings.NAMES[cell.action], KeyBindings.event_name(made)]
	if taken != &"":
		note.text += ". У «%s» теперь %s" % [KeyBindings.NAMES[taken], cell_name(taken, cell.slot)]
	Sfx.play_ui(&"glass_glint", -12.0)


static func cell_name(action: StringName, slot: KeyBindings.Slot) -> String:
	var places := KeyBindings.slots(action)
	if slot == KeyBindings.Slot.PAD:
		return KeyBindings.event_name(places[slot])
	return KeyBindings.keys_hint(action) if not KeyBindings.pad else KeyBindings.event_name(places[KeyBindings.Slot.KEY])


func _clear(cell: BindCell) -> void:
	if KeyBindings.clear(cell.action, cell.slot):
		_keep_keys()
		note.text = "Убрано."
	else:
		note.text = "Последнюю клавишу действия убрать нельзя."


func _keep_keys() -> void:
	Settings.write()
	Events.input_hints_changed.emit()
	refresh()


func _on_slid(row: SliderRow) -> void:
	_sparks.position = row.knob_center() - global_position
	_sparks.emitting = true
	_spark_t = 0.18
	if row.id in SECTION_FIELDS[Section.SOUND] and _sample_t <= 0.0:
		_sample_t = SAMPLE_PAUSE
		Sfx.play_ui(SAMPLES.get(row.id, &"glass_glint"), -10.0, Settings.LEVELS.get(row.id, AudioBuses.UI))


func _process(delta: float) -> void:
	_sample_t -= delta
	_spark_t -= delta
	if _spark_t <= 0.0:
		_sparks.emitting = false


# ---------------------------------------------------------------- Строки

## Строка списка: название слева, полоса под выбранной.
class Row extends Control:
	signal picked
	signal changed

	const HEIGHT := 64.0
	const NAME_X := 48.0

	var title := ""
	var name_label: Label
	var _strip: Control

	func _ready() -> void:
		custom_minimum_size = Vector2(0, HEIGHT)
		mouse_filter = Control.MOUSE_FILTER_PASS
		_strip = MenuKit.strip(self)
		_strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_strip.offset_top = 5
		_strip.offset_bottom = -5
		name_label = MenuKit.label(self, title, 27, MenuKit.INK)
		name_label.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		name_label.offset_left = NAME_X
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_build()
		light(false)
		refresh()

	func _build() -> void:
		focus_mode = Control.FOCUS_ALL
		focus_entered.connect(func() -> void:
			light(true)
			picked.emit())
		focus_exited.connect(light.bind(false))
		mouse_entered.connect(grab_focus)

	func first_focus() -> Control:
		return self

	func light(on: bool) -> void:
		_strip.visible = on
		name_label.add_theme_color_override("font_color", MenuKit.LIT if on else MenuKit.INK)

	func refresh() -> void:
		pass


## Строка со значением: влево-вправо меняют его; зажато — меняют и дальше (у клавиш повторяет система, у геймпада — мы).
class ValueRow extends Row:
	const REPEAT_AFTER := 0.4
	const REPEAT_EVERY := 0.09

	var id: StringName
	var _held := 0
	var _repeat := 0.0

	func step(_dir: int) -> void:
		pass

	func _gui_input(event: InputEvent) -> void:
		for dir: int in [-1, 1]:
			var action := "ui_left" if dir < 0 else "ui_right"
			if not event.is_action(action):
				continue
			accept_event()
			var from_pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
			# Стик шлёт события на каждое шевеление: шаг — только когда его толкнули.
			if from_pad and not Input.is_action_just_pressed(action):
				return
			if event.is_action_pressed(action, true):
				step(dir)
				if from_pad:
					_held = dir
					_repeat = REPEAT_AFTER

	func _process(delta: float) -> void:
		if _held == 0:
			return
		if not has_focus() or not Input.is_action_pressed("ui_left" if _held < 0 else "ui_right"):
			_held = 0
			return
		_repeat -= delta
		if _repeat <= 0.0:
			_repeat = REPEAT_EVERY
			step(_held)


class SliderRow extends ValueRow:
	const TRACK := Rect2(432, 25, 560, 14)
	const STEP := 0.05

	var from := 0.0
	var to := 1.0
	var _fill: TextureRect
	var _knob: TextureRect
	var _number: Label
	var _dragging := false

	func _build() -> void:
		super()
		var edge := ColorRect.new()
		edge.color = Color(0.36, 0.28, 0.18, 0.8)
		edge.position = TRACK.position
		edge.size = TRACK.size
		var hole := ColorRect.new()
		hole.color = Color(0.015, 0.015, 0.02)
		hole.position = TRACK.position + Vector2.ONE
		hole.size = TRACK.size - Vector2(2, 2)
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(0.14, 0.11, 0.09), Color(0.86, 0.66, 0.36)])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.width = 256
		texture.height = 1
		_fill = TextureRect.new()
		_fill.texture = texture
		_fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_fill.position = hole.position
		for part: Control in [edge, hole, _fill]:
			part.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(part)
		_knob = MenuKit.image(self, "knob", Vector2.ZERO, Vector2(42, 45))
		_number = MenuKit.label(self, "", 27, MenuKit.INK)
		_number.position = Vector2(1012, 0)
		_number.size = Vector2(80, HEIGHT)
		_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	func light(on: bool) -> void:
		super(on)
		_number.add_theme_color_override("font_color", MenuKit.LIT if on else MenuKit.INK)
		_knob.self_modulate = Color(1.7, 1.4, 1.1) if on else Color.WHITE
		_fill.self_modulate = Color(1.35, 1.12, 0.88) if on else Color(0.85, 0.85, 0.85)

	func share() -> float:
		return inverse_lerp(from, to, Settings.value(id))

	func refresh() -> void:
		var at := share() * (TRACK.size.x - 2.0)
		_fill.size = Vector2(at, TRACK.size.y - 2.0)
		_knob.position = Vector2(TRACK.position.x + 1.0 + at - 21.0, TRACK.get_center().y - 22.5)
		_number.text = str(roundi(Settings.value(id) * 100.0))

	func knob_center() -> Vector2:
		return _knob.global_position + _knob.size * 0.5

	func put(level: float) -> void:
		var was: float = Settings.value(id)
		Settings.set_value(id, clampf(snappedf(level, STEP), from, to))
		if Settings.value(id) != was:
			refresh()
			changed.emit()

	func step(dir: int) -> void:
		put(Settings.value(id) + dir * STEP)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed and event.position.x > TRACK.position.x - 24.0 and event.position.x < TRACK.end.x + 24.0
		if (event is InputEventMouseButton or event is InputEventMouseMotion) and _dragging:
			put(lerpf(from, to, clampf((event.position.x - TRACK.position.x) / TRACK.size.x, 0.0, 1.0)))
			accept_event()
			return
		super(event)


class ChoiceRow extends ValueRow:
	const BOX := Rect2(632, 0, 460, 64)

	var options: Array = []
	var names: Array[String] = []
	var _text: Label
	var _arrows: Array[Button] = []

	func _build() -> void:
		super()
		_text = MenuKit.label(self, "", 27, MenuKit.INK)
		_text.position = BOX.position
		_text.size = BOX.size
		_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		for dir: int in [-1, 1]:
			var arrow := Button.new()
			arrow.text = "◂" if dir < 0 else "▸"
			arrow.flat = true
			arrow.focus_mode = Control.FOCUS_NONE
			arrow.add_theme_font_size_override("font_size", 30)
			arrow.add_theme_color_override("font_hover_color", MenuKit.LIT)
			arrow.position = Vector2(BOX.position.x if dir < 0 else BOX.end.x - 44.0, 10)
			arrow.size = Vector2(44, 44)
			arrow.pressed.connect(step.bind(dir))
			arrow.mouse_entered.connect(grab_focus)
			add_child(arrow)
			_arrows.append(arrow)

	func light(on: bool) -> void:
		super(on)
		_text.add_theme_color_override("font_color", MenuKit.LIT if on else MenuKit.INK)
		for arrow in _arrows:
			arrow.add_theme_color_override("font_color", MenuKit.GOLD if on else Color(0.4, 0.34, 0.26))

	func refresh() -> void:
		_text.text = names[maxi(options.find(Settings.value(id)), 0)]

	func step(dir: int) -> void:
		Settings.set_value(id, options[posmod(options.find(Settings.value(id)) + dir, options.size())])
		refresh()
		changed.emit()

	func _gui_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_accept"):
			accept_event()
			step(1)
			return
		super(event)


## Шапка над раскладкой: что в каком столбце.
class BindHead extends Control:
	func _ready() -> void:
		custom_minimum_size = Vector2(0, 40)
		var names: Array[String] = ["Клавиша", "Вторая", "Геймпад"]
		for i in names.size():
			var head := MenuKit.label(self, names[i], 19, MenuKit.DIM)
			head.position = Vector2(BindRow.CELL_X + i * BindRow.CELL_STEP, 8)
			head.size = Vector2(BindRow.CELL_WIDTH, 28)
			head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Действие и три его места: клавиша, вторая, геймпад.
class BindRow extends Row:
	const CELL_X := 470.0
	const CELL_STEP := 212.0
	const CELL_WIDTH := 196.0
	const LOW := 50.0

	var action: StringName
	var cells: Array[BindCell] = []

	func _build() -> void:
		custom_minimum_size.y = LOW
		name_label.add_theme_font_size_override("font_size", 24)
		_strip.offset_top = 2
		_strip.offset_bottom = -2
		for i in KeyBindings.SLOTS:
			var cell := BindCell.new()
			cell.action = action
			cell.slot = i as KeyBindings.Slot
			cell.position = Vector2(CELL_X + i * CELL_STEP, 6)
			cell.size = Vector2(CELL_WIDTH, LOW - 12.0)
			add_child(cell)
			cells.append(cell)
			cell.focus_entered.connect(func() -> void:
				light(true)
				picked.emit())
			cell.focus_exited.connect(light.bind(false))

	func first_focus() -> Control:
		return cells[0]

	func refresh() -> void:
		for cell in cells:
			cell.refresh()


class BindCell extends Button:
	var action: StringName
	var slot: KeyBindings.Slot

	func _ready() -> void:
		add_theme_font_override("font", MenuKit.font())
		add_theme_font_size_override("font_size", 21)
		add_theme_color_override("font_color", MenuKit.INK)
		for state in ["font_hover_color", "font_focus_color", "font_pressed_color"]:
			add_theme_color_override(state, MenuKit.LIT)
		for part: Array in [["normal", Color(0.35, 0.3, 0.22, 0.45)], ["hover", MenuKit.GOLD], ["focus", MenuKit.GOLD], ["pressed", MenuKit.LIT]]:
			var plate := StyleBoxFlat.new()
			plate.bg_color = Color(0.02, 0.02, 0.025, 0.75)
			plate.border_color = part[1]
			plate.set_border_width_all(1)
			plate.set_corner_radius_all(3)
			add_theme_stylebox_override(part[0], plate)
		mouse_entered.connect(grab_focus)

	func refresh() -> void:
		text = KeyBindings.event_name(KeyBindings.slots(action)[slot])
