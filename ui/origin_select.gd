class_name OriginSelect
extends Control
## Выбор героя при новой игре (§1.3, 2026-11-29): карточки происхождений (HeroOrigin) — живая фигура,
## имя, возраст, описание и с чем герой начинает. «Выбрать» — сигнал chosen с происхождением,
## «Назад» — chosen(null): вернуться к StartMenu (кнопка есть, только если пришли оттуда).

signal chosen(origin: HeroOrigin)

## Поворот фигуры в выбранной карточке, рад/с.
const SPIN := 0.5

## Показывать ли «Назад»: без сохранения возвращаться некуда.
var allow_back := false
var _figures: Array[HeroFigure] = []
var _buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.03, 0.04, 0.94)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.add_theme_constant_override("separation", 18)
	add_child(column)
	var title := Label.new()
	title.text = "Кто ты?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	column.add_child(title)
	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 36)
	column.add_child(cards)
	var origins := HeroOrigin.all()
	for origin in origins:
		cards.add_child(_card(origin))
	# Модель готова (кости, рука) только в дереве сцены — одеваем фигуры после того, как карточки встали.
	for i in origins.size():
		_pose(_figures[i], origins[i])
	if allow_back:
		var back_button := Button.new()
		back_button.text = "Назад"
		back_button.custom_minimum_size = Vector2(200, 40)
		back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		back_button.pressed.connect(func() -> void: chosen.emit(null))
		column.add_child(back_button)
	if not _buttons.is_empty():
		_buttons[0].grab_focus()
		_spin(0)


func _card(origin: HeroOrigin) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(400, 0)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var figure := HeroFigure.new(Vector2(360, 320))
	figure.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(figure)
	_figures.append(figure)
	var name_label := Label.new()
	name_label.text = origin.title
	name_label.add_theme_font_size_override("font_size", 26)
	box.add_child(name_label)
	var age_label := Label.new()
	age_label.text = age_text(origin.age)
	age_label.modulate = Color(0.75, 0.72, 0.66)
	box.add_child(age_label)
	var about := Label.new()
	about.text = origin.description
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(360, 0)
	box.add_child(about)
	var gear := Label.new()
	gear.text = "\n".join(details(origin))
	gear.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gear.custom_minimum_size = Vector2(360, 0)
	gear.add_theme_font_size_override("font_size", 14)
	gear.modulate = Color(0.8, 0.82, 0.86)
	box.add_child(gear)
	# Кнопки обеих карточек — на одной линии внизу, как бы ни было длинно описание.
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	var button := Button.new()
	button.text = "Выбрать"
	button.custom_minimum_size.y = 44
	var index := _buttons.size()
	button.pressed.connect(func() -> void: chosen.emit(origin))
	button.focus_entered.connect(func() -> void: _spin(index))
	button.mouse_entered.connect(func() -> void: button.grab_focus())
	box.add_child(button)
	_buttons.append(button)
	return panel


func _unhandled_input(event: InputEvent) -> void:
	if allow_back and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		chosen.emit(null)


## Фигура героя этого происхождения: возраст, оружие в руке, живая стойка.
func _pose(figure: HeroFigure, origin: HeroOrigin) -> void:
	figure.show_age(origin.age, origin.build)
	figure.dress(origin.armor)
	var weapon := WeaponData.by_id(origin.weapon_id) if origin.weapon_id != &"" else null
	figure.hold(weapon)
	figure.model.play(&"Sword_Idle" if weapon else &"Idle")


## Выбранная карточка медленно поворачивает героя, остальные стоят в три четверти.
func _spin(index: int) -> void:
	for i in _figures.size():
		_figures[i].spin_speed = SPIN if i == index else 0.0


## «16 лет», «22 года», «21 год».
static func age_text(age: int) -> String:
	var tail := age % 10
	var word := "лет"
	if age % 100 < 11 or age % 100 > 14:
		if tail == 1:
			word = "год"
		elif tail >= 2 and tail <= 4:
			word = "года"
	return "%d %s" % [age, word]


## С чем герой начинает: строки для карточки.
static func details(origin: HeroOrigin) -> Array[String]:
	var lines: Array[String] = []
	lines.append("Оружие: %s" % (ItemCatalog.display_name(origin.weapon_id) if origin.weapon_id != &"" else "нет"))
	var skills: Array[String] = []
	for type: StringName in origin.mastery:
		var step := _step_of(float(origin.mastery[type]))
		if step > 0:
			skills.append("%s — %d-я ступень%s" % [LevelMenu.TYPE_NAMES.get(type, String(type)), step,
				" (парирование)" if step >= WeaponData.STEP_PARRY else ""])
	lines.append("Мастерство: %s" % (", ".join(skills) if not skills.is_empty() else "нет"))
	var worn: Array[String] = []
	for slot: StringName in origin.armor:
		worn.append(ItemCatalog.display_name(origin.armor[slot]))
	lines.append("Одежда: %s" % (", ".join(worn) if not worn.is_empty() else "ничего"))
	if not origin.items.is_empty():
		var carried: Array[String] = []
		for id: StringName in origin.items:
			carried.append("%s ×%d" % [ItemCatalog.display_name(id), int(origin.items[id])])
		lines.append("С собой: %s" % ", ".join(carried))
	var stats: Array[String] = []
	for param: PlayerStats.Param in PlayerStats.PARAM_ORDER:
		var count := int(origin.stat_points.get(PlayerStats.PARAM_IDS[param], 0))
		if count > 0:
			stats.append("%s +%d" % [LevelMenu.PARAMS[param][0], count])
	if not stats.is_empty():
		lines.append("Характеристики: %s" % ", ".join(stats))
	return lines


## Ступень мастерства по опыту (как GameState.mastery_step, без самого GameState).
static func _step_of(xp: float) -> int:
	var left := xp
	for i in GameState.MASTERY_NEEDS.size():
		if left < GameState.MASTERY_NEEDS[i]:
			return i
		left -= GameState.MASTERY_NEEDS[i]
	return GameState.MASTERY_NEEDS.size()
