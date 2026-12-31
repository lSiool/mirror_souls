class_name OriginSelect
extends Control
## Выбор героя при новой игре (§1.3, 2026-11-29): карточки происхождений (HeroOrigin) — живая фигура,
## имя, возраст, описание и с чем герой начинает. «Выбрать» — сигнал chosen с происхождением,
## «Назад» — chosen(null): вернуться к StartMenu (есть, только если пришли оттуда).
## Вид — как у окон без рамы (§8.12): герой стоит на углях, рядом кто он и с чем; невыбранный — в тени.

signal chosen(origin: HeroOrigin)

## Поворот фигуры в выбранной карточке, рад/с.
const SPIN := 0.5
const CARD := Vector2(690, 640)
const FIGURE := Vector2(300, 600)
const SHADOWED := Color(0.42, 0.42, 0.47)

## Показывать ли «Назад»: без сохранения возвращаться некуда.
var allow_back := false
var _figures: Array[HeroFigure] = []
var _buttons: Array[Button] = []
var _cards: Array[Control] = []
var _hints: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = MenuKit.SHADE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	MenuKit.header(self, "Кто ты?", "Новая игра")
	var cards := HBoxContainer.new()
	cards.position = Vector2(MenuKit.LEFT, MenuKit.TOP + 14.0)
	cards.add_theme_constant_override("separation", 40)
	add_child(cards)
	var origins := HeroOrigin.all()
	for origin in origins:
		cards.add_child(_card(origin))
	# Модель готова (кости, рука) только в дереве сцены — одеваем фигуры после того, как карточки встали.
	for i in origins.size():
		_pose(_figures[i], origins[i])
	_hints = MenuKit.foot(self)
	Events.input_hints_changed.connect(_refresh_hints)
	_refresh_hints()
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


func _refresh_hints() -> void:
	MenuKit.hints(_hints, [[&"accept", "выбрать"], [&"back", "назад"]] if allow_back else [[&"accept", "выбрать"]])


func _card(origin: HeroOrigin) -> Control:
	var card := Control.new()
	card.custom_minimum_size = CARD
	var figure := HeroFigure.new(FIGURE)
	figure.size = FIGURE
	card.add_child(figure)
	_figures.append(figure)
	var box := VBoxContainer.new()
	box.position = Vector2(FIGURE.x + 20.0, 40)
	box.size = Vector2(CARD.x - FIGURE.x - 20.0, CARD.y - 60.0)
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	MenuKit.label(box, origin.title, 36, MenuKit.GOLD)
	MenuKit.label(box, age_text(origin.age), 22, MenuKit.EMBER)
	_words(box, origin.description, 21, LevelMenu.BODY)
	MenuKit.section(box, "С чем начинает", 20)
	for line in details(origin):
		_words(box, line, 19, MenuKit.INK)
	var index := _buttons.size()
	var button := MenuKit.item(card, "Выбрать", 30, CellGlow.Look.MIRROR)
	button.position = Vector2(FIGURE.x, CARD.y - 58.0)
	button.size = Vector2(CARD.x - FIGURE.x, 52)
	button.pressed.connect(func() -> void: chosen.emit(origin))
	button.focus_entered.connect(func() -> void: _spin(index))
	_buttons.append(button)
	_cards.append(card)
	return card


func _words(box: Control, text: String, size: int, color: Color) -> void:
	var made := MenuKit.label(box, text, size, color)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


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
		create_tween().tween_property(_cards[i], "modulate", Color.WHITE if i == index else SHADOWED, 0.2)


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
