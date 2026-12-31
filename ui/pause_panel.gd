class_name PausePanel
extends Control
## Меню паузы (§8.12): ряд значков слева вверху, как в Dark Souls 3, — мир за ним виден и не останавливается. Рамы нет
## (автор, 2026-12-31): винная полоса заголовка, кованая линия, шесть значков, имя выбранного. Выбранный — в «Углях в
## зеркале»: каждый раз другое место; открыл страницу — от значка по экрану катится волна осколков.
## «Выход» раскрывает два пункта: в главное меню или вернуться.

signal page_chosen(page: LevelMenu.Page)
signal exit_to_title
signal resume

## Набор значков: папка assets/ui/menu/pause_<набор>/. «Железо» (iron) лежит рядом про запас.
const ICONS := "res://assets/ui/menu/pause_relic/%s.png"
const TABS := [
	["equipment", "Снаряжение", LevelMenu.Page.EQUIP],
	["items", "Предметы", LevelMenu.Page.ITEMS],
	["status", "Статус", LevelMenu.Page.LEVEL],
	["map", "Карта", LevelMenu.Page.MAP],
	["settings", "Настройки", LevelMenu.Page.SETTINGS],
	["exit", "Выход", -1],
]
const TAB_SIZE := 92.0
## Темнота сверху: до середины экрана сходит на нет.
const DUSK := 0.46

var tabs: Array[Button] = []
## С какого значка начать: вернулся со страницы — на том же.
var last := 0
var _place: Label
var _tab_name: Label
var _exit_box: VBoxContainer
var _to_title: Button
var _hints: HBoxContainer
var _lesson: LessonCard


func setup() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dusk()
	_place = MenuKit.header(self, "Пауза")[1]
	var column := VBoxContainer.new()
	column.position = Vector2(MenuKit.LEFT, MenuKit.TOP)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(row)
	for i in TABS.size():
		var tab: Array = TABS[i]
		var button := ItemCell.new(TAB_SIZE, false, CellGlow.Look.MIRROR)
		button.name = (tab[0] as String).capitalize()
		button.put(load(ICONS % tab[0]))
		row.add_child(button)
		button.focus_entered.connect(func() -> void:
			last = i
			_tab_name.text = tab[1])
		if tab[2] >= 0:
			button.pressed.connect(func() -> void:
				CellGlow.burst(get_parent(), button)
				page_chosen.emit(tab[2]))
		else:
			button.pressed.connect(_toggle_exit)
		tabs.append(button)
	_tab_name = MenuKit.label(column, "", 27, MenuKit.GOLD)
	_exit_box = VBoxContainer.new()
	_exit_box.visible = false
	_exit_box.add_theme_constant_override("separation", 2)
	column.add_child(_exit_box)
	_to_title = _choice("Выйти в главное меню")
	_to_title.pressed.connect(func() -> void: exit_to_title.emit())
	_choice("Вернуться в игру").pressed.connect(func() -> void: resume.emit())
	_lesson = LessonCard.new()
	_lesson.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(_lesson)
	_hints = HBoxContainer.new()
	column.add_child(_hints)
	Events.input_hints_changed.connect(_refresh_hint)
	_refresh_hint()


func open(place: String) -> void:
	_place.text = "Мир не ждёт · %s" % place
	_exit_box.visible = false
	# Урок «надень вещи» (§8.12): вкладка «Снаряжение» светится.
	var teach := Lessons.guiding() and not Lessons.to_wear().is_empty()
	LessonCard.glow(tabs[0], teach)
	_lesson.visible = teach
	_lesson.say("{accept} открыть «Снаряжение»" if teach else "")
	tabs[0 if teach else last].grab_focus()


func _refresh_hint() -> void:
	MenuKit.hints(_hints, [[&"accept", "выбрать"], [&"back", "вернуться"]])


## Раскрыт ли «Выход» — «Назад» сперва сворачивает его.
func exit_open() -> bool:
	return _exit_box.visible


func close_exit() -> void:
	_exit_box.visible = false
	tabs[tabs.size() - 1].grab_focus()


func _toggle_exit() -> void:
	_exit_box.visible = not _exit_box.visible
	if _exit_box.visible:
		_to_title.grab_focus()


func _choice(text: String) -> Button:
	var button := MenuKit.item(_exit_box, text, 27, CellGlow.Look.MIRROR)
	button.custom_minimum_size.x = 430
	return button


func _dusk() -> void:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	ramp.colors = PackedColorArray([Color(MenuKit.SHADE, 0.92), Color(MenuKit.SHADE, 0.62), Color(MenuKit.SHADE, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.fill_to = Vector2(0, 1)
	texture.width = 1
	texture.height = 128
	var shade := TextureRect.new()
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.anchor_right = 1.0
	shade.anchor_bottom = DUSK
