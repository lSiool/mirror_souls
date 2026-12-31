class_name Hud
extends Control
## Интерфейс (§8.12): слева вверху медальон с зельем, полосы здоровья и выносливости в металлической
## раме, под ними баффы и дебаффы; слева внизу крестовина расходников из четырёх ромбов;
## справа вверху отзвуки, справа внизу оружие обоих наборов.
## Стекло и металл тускнеют в тёмной комнате и бликуют на светлой. Ещё — подсказка взаимодействия,
## окно находки (ItemPopup), экран смерти и затемнение.
## Отладка возраста (§1.3): F1/F2 меняют стартовый возраст на лету, F3 показывает числа тела.

## Через сколько секунд после смерти появляется «ТЫ ПОГИБ»: тело успевает упасть.
## Шире реплика и записка внизу экрана не бывают — дальше перенос.
const LINE_WIDTH := 860.0
const DEATH_LABEL_DELAY := 0.95
## Тон под надписью звучит без места в мире — убавлен до уровня звуков комнаты.
const DEATH_STING_DB := -9.0
const CARD_TIME := 1.9
## Полоса босса: ширина проёма рамы и где она над нижним краем.
const BOSS_WIDTH := 860.0
const BOSS_BOTTOM := 118.0
const DEATH_COLOR := Color(0.62, 0.075, 0.06)
## Высота чёрных полос катсцены.
const CINEMA_BAR := 90.0
## Как часто HUD смотрит на свет комнаты и оружие в руках.
const POLL_TIME := 0.25
## Свет комнаты → яркость HUD: тёмная комната не гасит интерфейс совсем.
const LIGHT_GAIN := 3.0
const DIM_MIN := 0.62
const MARK := preload("res://assets/ui/hud/mark.svg")
const MARK_EMPTY := preload("res://assets/ui/hud/mark_empty.svg")
## Рамка медальона — картинка автора; дыра кольца: центр (241, 235), поперечник ~200 px.
const MEDALLION := preload("res://assets/ui/hud/painted/medallion_v2.png")
## Нарисованные рамка значка эффекта и треугольники бафф/дебафф (лист автора, tools/ui/cut_hud_sheet.py).
const BUFF_FRAME := preload("res://assets/ui/hud/painted/buff_frame.png")
const BUFF_UP := preload("res://assets/ui/hud/painted/tri_up_green.png")
const DEBUFF_DOWN := preload("res://assets/ui/hud/painted/tri_down_red.png")
## Длина полос растёт с максимумом, как в Souls (§8.12): с начала короче, с уровнем длиннее.
## Ширина проёма на экране: в начале, за единицу сверх начального максимума и потолок (дальше рамы
## упёрлись бы в отзвуки справа). Здоровье 70 → ~284 (все ступени) — 420 → 1000.
const HP_WIDTH_START := 420.0
const HP_WIDTH_PER_POINT := 2.7
const HP_WIDTH_MAX := 1000.0
const STAMINA_WIDTH_START := 280.0
const STAMINA_WIDTH_PER_POINT := 2.7
const STAMINA_WIDTH_MAX := 700.0
## Мана (§6.2) — третья полоса под выносливостью: та же рама, синяя заливка, ниже на MANA_DROP.
const MANA_WIDTH_START := 200.0
const MANA_WIDTH_PER_POINT := 2.7
const MANA_WIDTH_MAX := 700.0
const MANA_DROP := 30.0
const MANA_TINT := Color(0.45, 0.62, 1.0)
## Ромб ячейки расходника (заглушка из референса автора, tools/ui/cut_quick_cross.py).
const QUICK_CELL := preload("res://assets/ui/hud/painted/quick_cell.png")
## Крестовина: размер ромба и сдвиг ячеек от середины — по референсу ромбы заходят друг на друга.
const QUICK_SIZE := 96.0
const QUICK_STEP := Vector2(55.0, 47.0)
## Ячейки по порядку GameState.quick_slots: верх, лево, право, низ. Рисуются снизу вверх.
const QUICK_AT: Array[Vector2] = [Vector2(0, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1)]
const QUICK_DRAW_ORDER: Array[int] = [3, 1, 2, 0]
## Кончились — значок тускнеет, ячейка остаётся на месте.
const QUICK_EMPTY_ALPHA := 0.32
const QUICK_CHOSEN := Color(1.25, 1.12, 0.85)
const QUICK_OTHER := Color(0.72, 0.72, 0.75)

## Строки с клавишами внизу экрана: действия, что они делают и чем соединить (сами клавиши — из раскладки игрока).
const CONTROLS := [
	[[&"move_left", &"move_right"], "бег"], [[&"jump"], "прыжок"], [[&"roll"], "перекат"], [[&"attack"], "удар"],
	[[&"move_down", &"attack"], "удар вниз в воздухе", " + "], [[&"block"], "блок, перед ударом — парирование"],
	[[&"shoot"], "лук, держать — натянуть"], [[&"heal"], "зелье"], [[&"quick_1", &"quick_2", &"quick_3", &"quick_4"], "расходник"],
	[[&"quick_use"], "бросить, держать — дальше"], [[&"weapon_swap"], "сменить оружие"], [[&"arrow_swap"], "стрелы"],
	[[&"spell_swap"], "заклинание"], [[&"move_up"], "лезть по стеклянной стене"],
	[[&"move_down", &"jump"], "провалиться на скате с трещинами", " + "], [[&"interact"], "взаимодействие"],
]
const LINE_SIZE := 16
const NEXT_COLOR := Color(0.72, 0.74, 0.78, 0.72)
const NEXT_FLASH := Color(1.9, 1.5, 0.9)

@export var player_path: NodePath

var _player: Player
var _prompt := ""
## Что ещё можно сделать здесь: бледная строка под подсказкой и стрелки по её бокам (PlayerReach.flip).
var _next := ""
var _next_row: HBoxContainer
var _next_key: Label
var _next_text: Label
var _flip_arrows: Array[Label] = []
var _next_tween: Tween
var _gameplay_shown := true
var _echoes_shown := 0
var boss_bar: TextureProgressBar
var _boss_box: Control
## Кинополосы катсцены (вступление босса).
var _cards_running := false
var _cards_skipped := false
var _say_label: Label
var _say_tween: Tween
var _notice_label: Label
var _notice_tween: Tween
var _bars: Array[ColorRect] = []
var popup: ItemPopup
## Свет комнаты 0…1: от него тускнеют медальоны и бежит блик по зелью.
var light := 0.5
var _poll := 0.0
var _weapon_key := ""
var _weapon_icon: TextureRect
var _weapon_name: Label
var _weapon_glass: Label
var _weapon_marks: HBoxContainer
var _bow_line: Label
var _bow_icon: TextureRect
## Стрелы у лука (§6.2): значок и число активного гнезда, рядом тусклый значок другого.
var _arrow_icon: TextureRect
var _arrow_count: Label
var _arrow_other: TextureRect
var _second_line: Label
var _metal: Array[CanvasItem] = []
var _quick_icons: Array[TextureRect] = []
## Максимумы, под которые сейчас подогнана длина полос; -1 — ещё не подгоняли.
var _health_max_shown := -1.0
var _stamina_max_shown := -1.0
var _quick_counts: Array[Label] = []
var _quick_cells: Array[Control] = []
var mana_bar: TextureProgressBar
var mana_frame: BarFrame
var _mana_max_shown := -1.0
## Заклинание в активной ячейке (§6.2) — строка в панели оружия.
var spell_line: Label

@onready var health_bar: TextureProgressBar = %HealthBar
@onready var stamina_bar: TextureProgressBar = %StaminaBar
@onready var health_frame: BarFrame = $TopLeft/HealthFrame
@onready var stamina_frame: BarFrame = $TopLeft/StaminaFrame
@onready var currency_label: Label = %Currency
@onready var flasks_label: Label = %Flasks
@onready var flask_icon: TextureRect = %Flask
@onready var effects_row: HBoxContainer = %Effects
@onready var reality_label: Label = %Reality
@onready var age_label: Label = %AgeInfo
@onready var prompt_label: Label = %Prompt
@onready var death_label: Label = %DeathLabel
@onready var fade: ColorRect = %Fade


func _ready() -> void:
	_player = get_node(player_path)
	_player.health_changed.connect(_on_health_changed)
	_player.stamina_changed.connect(_on_stamina_changed)
	_player.stats.changed.connect(_refresh_age)
	Events.echoes_changed.connect(_on_echoes_changed)
	_player.flasks_changed.connect(_on_flasks_changed)
	Events.reality_changed.connect(_on_reality_changed)
	Events.interact_prompt_changed.connect(_on_prompt_changed)
	Events.interact_next_changed.connect(_on_next_changed)
	_build_next()
	Events.input_hints_changed.connect(_refresh_input_hints)
	Events.player_died.connect(_on_player_died)
	popup = ItemPopup.new()
	popup.player = _player
	add_child(popup)
	Events.item_found.connect(func(id: StringName) -> void: popup.show_item(id, GameState.found_count))
	Events.echoes_found.connect(popup.show_echoes)
	Events.pack_found.connect(popup.show_pack)
	var lesson := LessonCard.new()
	lesson.name = &"LessonCard"
	add_child(lesson)
	lesson.follow(_player)
	add_to_group(&"hud")
	Events.cinematic_bars.connect(_on_cinematic_bars)
	Events.prompt_hidden.connect(func(on: bool) -> void: prompt_label.visible = not on)
	_player.effects_changed.connect(_refresh_effects)
	Events.message.connect(toast)
	Events.boss_engaged.connect(_on_boss_engaged)
	Events.mastery_step_reached.connect(_on_mastery_step)
	_say_label = _make_line(Control.PRESET_CENTER_BOTTOM, 170, Control.GROW_DIRECTION_BEGIN)
	_notice_label = _make_line(Control.PRESET_CENTER_TOP, 110, Control.GROW_DIRECTION_END)
	death_label.visible = false
	_dress_death()
	prompt_label.text = ""
	fade.color.a = 1.0
	_on_echoes_changed(GameState.echoes)
	_on_flasks_changed(_player.flasks, _player.max_flasks())
	_on_health_changed(_player.health.current, _player.health.max_health)
	_on_stamina_changed(_player.stamina, _player.stats.max_stamina)
	_player.stamina_short.connect(_flash_stamina)
	currency_label.pivot_offset = Vector2(320.0, 18.0)
	_build_weapon_panel()
	_build_quick_cross()
	_build_mana_bar()
	Events.spells_changed.connect(_refresh_spell)
	_refresh_spell()
	Events.quick_items_changed.connect(_refresh_quick)
	for path in ["TopLeft/Medallion", "TopLeft/Badge", "TopLeft/HealthFrame", "TopLeft/StaminaFrame"]:
		_metal.append(get_node(path))
	_refresh_age()
	_refresh_effects()
	_refresh_input_hints()


func _process(delta: float) -> void:
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = POLL_TIME
	_refresh_light()
	_refresh_weapon()


func _unhandled_input(event: InputEvent) -> void:
	if _cards_running and event.is_pressed() and not event.is_echo():
		_cards_skipped = true
		return
	if event.is_action_pressed("debug_age_down"):
		_player.stats.age -= 1
	elif event.is_action_pressed("debug_age_up"):
		_player.stats.age += 1
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		age_label.visible = not age_label.visible
	elif event.is_action_pressed("debug_hook"):
		# Пока идёт разработка (§8.13): крюк на цепи по кнопке — выдать или забрать.
		if _player.has_hook():
			GameState.items.erase(Player.HOOK_ITEM)
		else:
			GameState.add_item(Player.HOOK_ITEM)


func fade_to(alpha: float, duration: float) -> Signal:
	var tween := create_tween()
	tween.tween_property(fade, "color:a", alpha, duration)
	return tween.finished


## «ТЫ ПОГИБ»: тёмная полоса через весь экран, буквы проступают и чуть растут.
func show_death() -> void:
	death_label.visible = true
	death_label.modulate.a = 0.0
	death_label.scale = Vector2.ONE * 0.96
	var tween := create_tween().set_parallel(true)
	tween.tween_property(death_label, "modulate:a", 1.0, 0.7)
	tween.tween_property(death_label, "scale", Vector2.ONE, 2.4).set_trans(Tween.TRANS_SINE)


func _dress_death() -> void:
	death_label.label_settings = null
	death_label.add_theme_font_override("font", MenuKit.font(1.0))
	death_label.add_theme_font_size_override("font_size", 104)
	death_label.add_theme_color_override("font_color", DEATH_COLOR)
	death_label.add_theme_color_override("font_shadow_color", Color(0.35, 0.0, 0.0, 0.5))
	death_label.add_theme_constant_override("shadow_outline_size", 22)
	death_label.add_theme_constant_override("shadow_offset_x", 0)
	death_label.add_theme_constant_override("shadow_offset_y", 0)
	death_label.pivot_offset = death_label.size * 0.5
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.86), Color(0, 0, 0, 0.86), Color(0, 0, 0, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.fill_to = Vector2(0, 1)
	texture.width = 1
	texture.height = 128
	var band := TextureRect.new()
	band.texture = texture
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.show_behind_parent = true
	death_label.add_child(band)
	band.position = Vector2(-1700, -95)
	band.size = Vector2(4000, 290)


func hide_death() -> void:
	death_label.visible = false


func _on_health_changed(current: float, maximum: float) -> void:
	if maximum != _health_max_shown:
		_health_max_shown = maximum
		var extra := maximum - _player.stats.base_health
		_fit_bar(health_frame, health_bar, minf(HP_WIDTH_START + extra * HP_WIDTH_PER_POINT, HP_WIDTH_MAX))
	health_bar.max_value = maximum
	health_bar.value = current


func _on_stamina_changed(current: float, maximum: float) -> void:
	if maximum != _stamina_max_shown:
		_stamina_max_shown = maximum
		var extra := maximum - _player.stats.base_stamina
		_fit_bar(stamina_frame, stamina_bar, minf(STAMINA_WIDTH_START + extra * STAMINA_WIDTH_PER_POINT, STAMINA_WIDTH_MAX))
	stamina_bar.max_value = maximum
	stamina_bar.value = current


## Рама вытягивается под проём, полоса ложится в проём целиком — от торца до острия наконечника:
## полная полоса заполняет раму до конца.
func _fit_bar(frame: BarFrame, bar: TextureProgressBar, width: float) -> void:
	frame.opening_width = width
	var opening := frame.opening_rect()
	bar.position.x = frame.position.x + opening.x
	bar.size.x = opening.y


## Отзвуки: прибавились — счётчик коротко вспыхивает.
func _on_echoes_changed(total: int) -> void:
	var grew := total > _echoes_shown
	_echoes_shown = total
	currency_label.text = _grouped(total)
	if grew:
		var tween := create_tween()
		tween.tween_property(currency_label, "scale", Vector2(1.25, 1.25), 0.08)
		tween.tween_property(currency_label, "scale", Vector2.ONE, 0.2)


## Новая ступень мастерства оружия в руке.
func _on_mastery_step(type: StringName, step: int) -> void:
	var weapon := _player.weapon
	if weapon and weapon.type == type and step <= weapon.step_names.size():
		notice("Мастерство: %s" % weapon.step_names[step - 1])


## Свет комнаты: окружение и солнце текущего мира; комната может задать его сама (Room.hud_light).
func _refresh_light() -> void:
	var room := get_tree().get_first_node_in_group(&"room") as Room
	light = room.hud_brightness(LIGHT_GAIN) if room else 0.5
	var dim := lerpf(DIM_MIN, 1.0, light)
	for item in _metal:
		item.self_modulate = Color(dim, dim, dim)
	(flask_icon.material as ShaderMaterial).set_shader_parameter(&"light", light)


## Баффы и дебаффы под полосами: значок и треугольник — вверх зелёный, вниз красный.
func _refresh_effects() -> void:
	for child in effects_row.get_children():
		effects_row.remove_child(child)
		child.queue_free()
	for id: StringName in _player.effects:
		var effect := StatusEffect.by_id(id)
		var column := VBoxContainer.new()
		column.name = String(id)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", 0)
		var cell := Control.new()
		cell.custom_minimum_size = Vector2(52, 52)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.tooltip_text = effect.display_name if effect else String(id)
		column.add_child(cell)
		var icon := TextureRect.new()
		icon.texture = ItemCatalog.icon(id)
		# Сначала режим растяжения, потом размер: иначе TextureRect берёт размер текстуры.
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.position = Vector2(7, 7)
		icon.size = Vector2(38, 38)
		cell.add_child(icon)
		var frame := TextureRect.new()
		frame.texture = BUFF_FRAME
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.size = Vector2(52, 52)
		cell.add_child(frame)
		var good := effect != null and effect.positive
		var arrow := TextureRect.new()
		arrow.texture = BUFF_UP if good else DEBUFF_DOWN
		arrow.custom_minimum_size = Vector2(18, 14)
		arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		column.add_child(arrow)
		effects_row.add_child(column)


## Оружие справа внизу: медальон со значком, имя, закалка, ступени мастерства; лук; набор II.
func _build_weapon_panel() -> void:
	var panel := HBoxContainer.new()
	panel.name = "WeaponPanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 36)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.alignment = BoxContainer.ALIGNMENT_END
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_constant_override("separation", 14)
	add_child(panel)
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_END
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(text)
	spell_line = _panel_label(text, 18, Color(0.78, 0.86, 1.0))
	spell_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_second_line = _panel_label(text, 16, Color(0.72, 0.74, 0.76, 0.75))
	_second_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var bow_row := HBoxContainer.new()
	bow_row.alignment = BoxContainer.ALIGNMENT_END
	text.add_child(bow_row)
	_arrow_other = TextureRect.new()
	_arrow_other.custom_minimum_size = Vector2(22, 22)
	_arrow_other.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_arrow_other.size_flags_vertical = Control.SIZE_SHRINK_END
	_arrow_other.modulate = Color(1, 1, 1, 0.45)
	bow_row.add_child(_arrow_other)
	_arrow_icon = TextureRect.new()
	_arrow_icon.custom_minimum_size = Vector2(32, 32)
	_arrow_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bow_row.add_child(_arrow_icon)
	_arrow_count = _panel_label(bow_row, 16, Color(0.85, 0.82, 0.74))
	_bow_icon = TextureRect.new()
	_bow_icon.custom_minimum_size = Vector2(38, 38)
	_bow_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bow_row.add_child(_bow_icon)
	_bow_line = _panel_label(bow_row, 17, Color(0.73, 0.76, 0.8))
	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_END
	text.add_child(name_row)
	_weapon_name = _panel_label(name_row, 28, Color(0.93, 0.95, 0.97))
	_weapon_glass = _panel_label(name_row, 22, Color(0.79, 0.73, 0.61))
	_weapon_marks = HBoxContainer.new()
	_weapon_marks.alignment = BoxContainer.ALIGNMENT_END
	_weapon_marks.add_theme_constant_override("separation", 4)
	text.add_child(_weapon_marks)
	var medal := Control.new()
	medal.custom_minimum_size = Vector2(128, 128)
	medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(medal)
	# Рамка шире ячейки (шипы, потёки) — кладём так, чтобы дыра кольца легла на значок.
	var ring := TextureRect.new()
	ring.texture = MEDALLION
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.position = Vector2(-19, -17)
	ring.size = Vector2(164, 185)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medal.add_child(ring)
	_metal.append(ring)
	_weapon_icon = TextureRect.new()
	_weapon_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weapon_icon.position = Vector2(36, 37)
	_weapon_icon.size = Vector2(56, 56)
	_weapon_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medal.add_child(_weapon_icon)


func _panel_label(parent: Control, size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	parent.add_child(label)
	return label


func _refresh_weapon() -> void:
	var weapon := _player.weapon
	var key := "%s|%d|%d|%s|%s|%s" % [weapon.id if weapon else &"", GameState.glass_level(weapon.id) if weapon else 0,
		GameState.mastery_step(weapon.type) if weapon else 0, GameState.bow_id if GameState.has_flag(&"has_bow") else &"",
		GameState.second_weapon_id, _arrows_key()]
	if key == _weapon_key:
		return
	_weapon_key = key
	(_weapon_icon.get_parent() as Control).visible = weapon != null
	_weapon_name.text = weapon.display_name if weapon else ""
	var glass := GameState.glass_level(weapon.id) if weapon else 0
	_weapon_glass.text = "+%d" % glass if glass > 0 else ""
	_weapon_icon.texture = ItemCatalog.icon(weapon.id) if weapon else null
	for child in _weapon_marks.get_children():
		_weapon_marks.remove_child(child)
		child.queue_free()
	if weapon:
		var step := GameState.mastery_step(weapon.type)
		for i in weapon.step_names.size():
			var mark := TextureRect.new()
			mark.texture = MARK if i < step else MARK_EMPTY
			mark.custom_minimum_size = Vector2(11, 15)
			mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_weapon_marks.add_child(mark)
	var bow_id := GameState.bow_id if GameState.bow_id != &"" else &"has_bow"
	var has_bow := GameState.has_flag(&"has_bow")
	_bow_icon.visible = has_bow
	_bow_line.visible = has_bow
	_bow_icon.texture = ItemCatalog.icon(bow_id)
	_bow_line.text = ItemCatalog.display_name(bow_id).to_lower()
	_refresh_arrows(has_bow)
	var second := GameState.second_weapon_id
	_second_line.visible = second != &""
	_second_line.text = "II  %s" % ItemCatalog.display_name(second) if second != &"" else ""


## Что сейчас в гнёздах стрел: панель перерисовывается, когда это меняется.
func _arrows_key() -> String:
	var counts := []
	for id: StringName in GameState.arrow_slots:
		counts.append("%s:%d" % [id, GameState.item_count(id)])
	return "%d|%s" % [GameState.active_arrow, ",".join(counts)]


## Значок активных стрел с числом (обычные — без числа) и тусклый значок другого гнезда.
func _refresh_arrows(has_bow: bool) -> void:
	var active := GameState.current_arrow()
	var slot_other: StringName = GameState.arrow_slots[(GameState.active_arrow + 1) % GameState.ARROW_SLOTS]
	var other := slot_other if GameState.item_count(slot_other) > 0 else &""
	_arrow_icon.visible = has_bow
	_arrow_count.visible = has_bow and active != &""
	_arrow_other.visible = has_bow and other != active
	_arrow_icon.texture = ItemCatalog.icon(active if active != &"" else ItemCatalog.ARROW)
	_arrow_count.text = str(GameState.item_count(active)) if active != &"" else ""
	_arrow_other.texture = ItemCatalog.icon(other if other != &"" else ItemCatalog.ARROW)


## Крестовина расходников (§8.12) слева внизу: четыре ромба, в каждом значок и число.
## Клавиши 1–4 выбирают ячейку (верх, лево, право, низ), G бросает выбранное; на геймпаде —
## правый курок + крестовина выбирают, тап курка бросает.
func _build_quick_cross() -> void:
	var cross := Control.new()
	cross.name = "QuickCross"
	var area := Vector2(QUICK_SIZE, QUICK_SIZE) + QUICK_STEP * 2.0
	cross.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	cross.offset_left = 30.0
	cross.offset_right = 30.0 + area.x
	cross.offset_bottom = -64.0
	cross.offset_top = -64.0 - area.y
	cross.grow_vertical = Control.GROW_DIRECTION_BEGIN
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cross)
	_quick_icons.resize(GameState.QUICK_SLOTS)
	_quick_counts.resize(GameState.QUICK_SLOTS)
	_quick_cells.resize(GameState.QUICK_SLOTS)
	for slot in QUICK_DRAW_ORDER:
		var cell := Control.new()
		cell.name = "Slot%d" % (slot + 1)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.position = area * 0.5 + QUICK_AT[slot] * QUICK_STEP - Vector2(QUICK_SIZE, QUICK_SIZE) * 0.5
		cell.size = Vector2(QUICK_SIZE, QUICK_SIZE)
		cell.pivot_offset = cell.size * 0.5
		cross.add_child(cell)
		_quick_cells[slot] = cell
		var frame := TextureRect.new()
		frame.texture = QUICK_CELL
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.size = cell.size
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(frame)
		_metal.append(frame)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = cell.size * 0.5
		icon.position = cell.size * 0.25
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)
		_quick_icons[slot] = icon
		var count := _panel_label(cell, 22, Color(0.93, 0.92, 0.88))
		count.position = cell.size * Vector2(0.56, 0.5)
		_quick_counts[slot] = count
	_refresh_quick()


func _refresh_quick() -> void:
	for slot in GameState.QUICK_SLOTS:
		var id := GameState.quick_item(slot)
		var icon := _quick_icons[slot]
		var count := _quick_counts[slot]
		icon.texture = ItemCatalog.icon(id) if id != &"" else null
		var left := GameState.item_count(id) if id != &"" else 0
		icon.modulate.a = 1.0 if left > 0 else QUICK_EMPTY_ALPHA
		count.text = str(left) if id != &"" else ""
		count.modulate.a = 1.0 if left > 0 else 0.5
		# Выбранная ячейка — крупнее и светлее, остальные притушены (её бросает G).
		var chosen := slot == GameState.active_quick
		_quick_cells[slot].scale = Vector2.ONE * (1.12 if chosen else 1.0)
		_quick_cells[slot].modulate = QUICK_CHOSEN if chosen else QUICK_OTHER
		# Выбранная рисуется поверх соседей — порядком в дереве, а не z_index: с z_index ромб
		# вылезал поверх заставки, затемнения и меню.
		if chosen:
			_quick_cells[slot].get_parent().move_child(_quick_cells[slot], -1)


## У осколка меню закрывает экран: полосы, оружие и подсказки управления прячутся.
func show_gameplay(on: bool) -> void:
	for path in ["TopLeft", "TopRight", "WeaponPanel", "QuickCross", "Controls"]:
		(get_node(path) as CanvasItem).visible = on
	_gameplay_shown = on
	_refresh_input_hints()


## 1240 → «1 240».
static func _grouped(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = " " + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out


## Здоровье босса внизу экрана, пока он жив и комната та же.
## Полосы выезжают из-за края экрана и уходят обратно.
## Кинополосы по сигналу (старый путь) — те же, что у катсцен: одна реализация, Hud.cinematic.
func _on_cinematic_bars(on: bool) -> void:
	cinematic(on)


func _on_boss_engaged(boss: Dummy) -> void:
	# Та же рама с шипами, что у здоровья героя: длиннее и по середине; имя — над ней.
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	var frame := health_frame.duplicate() as BarFrame
	var bar := health_bar.duplicate() as TextureProgressBar
	bar.unique_name_in_owner = false
	box.add_child(bar)
	box.add_child(frame)
	_fit_bar(frame, bar, BOSS_WIDTH)
	var opening := frame.opening_rect()
	frame.self_modulate = Color.WHITE
	frame.position = Vector2(-opening.x - opening.y * 0.5, -BOSS_BOTTOM)
	bar.position = Vector2(-opening.y * 0.5, -BOSS_BOTTOM + health_bar.position.y - health_frame.position.y)
	bar.max_value = boss.health.max_health
	bar.value = boss.health.current
	var title := MenuKit.label(box, boss.boss_name, 27, MenuKit.LIT)
	title.position = Vector2(-BOSS_WIDTH * 0.5, -BOSS_BOTTOM - 22.0)
	title.size.x = BOSS_WIDTH
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_bar = bar
	_boss_box = box
	boss.health.changed.connect(_on_boss_health)
	boss.health.died.connect(_close_boss_bar)
	boss.tree_exiting.connect(_close_boss_bar)


func _on_boss_health(current: float, _maximum: float) -> void:
	if is_instance_valid(boss_bar):
		boss_bar.value = current


func _close_boss_bar() -> void:
	if is_instance_valid(_boss_box):
		_boss_box.queue_free()
	_boss_box = null


## Заставка: чёрный экран, строки по очереди. Любая кнопка её пропускает.
func play_cards(lines: PackedStringArray, each := CARD_TIME) -> void:
	var veil := ColorRect.new()
	veil.color = Color.BLACK
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 30)
	veil.add_child(label)
	_cards_skipped = false
	_cards_running = true
	for line in lines:
		label.text = line
		label.modulate.a = 0.0
		create_tween().tween_property(label, "modulate:a", 1.0, 0.35)
		var left := each
		while left > 0.0 and not _cards_skipped:
			left -= get_process_delta_time()
			await get_tree().process_frame
		if _cards_skipped:
			break
	_cards_running = false
	var tween := create_tween()
	tween.tween_property(veil, "modulate:a", 0.0, 0.8)
	tween.tween_callback(veil.queue_free)
	await tween.finished


## Реплика, записка или событие внизу экрана. Одна строка: новая сменяет прежнюю, а не ложится поверх.
func toast(text: String) -> void:
	_say_tween = _show_line(_say_label, _say_tween, text)


## Находка или новая ступень мастерства — своя строка вверху, чтобы реплика её не стёрла.
func notice(text: String) -> void:
	_notice_tween = _show_line(_notice_label, _notice_tween, text)


func _make_line(preset: Control.LayoutPreset, margin: int, grow: Control.GrowDirection) -> Label:
	var label := Label.new()
	label.modulate = Color(0.72, 0.86, 1.0, 0.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, margin)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = grow
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


## Показать текст в строке: прежний гаснет мгновенно, новый держится тем дольше, чем он длиннее.
func _show_line(label: Label, old: Tween, text: String) -> Tween:
	if old:
		old.kill()
	# Длинная реплика (слухи стекольщика — больше 200 знаков) переносится, а не уходит за край экрана.
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.custom_minimum_size.x = 0.0
	label.text = text
	if label.get_minimum_size().x > LINE_WIDTH:
		label.custom_minimum_size.x = LINE_WIDTH
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(clampf(1.6 + text.length() * 0.045, 2.5, 16.0))
	tween.tween_property(label, "modulate:a", 0.0, 0.6)
	return tween


## Катсцена: сверху и снизу наезжают чёрные полосы, полоса босса и подсказка прячутся.
func cinematic(on: bool, time := 0.5) -> void:
	if _bars.is_empty():
		for preset in [Control.PRESET_TOP_WIDE, Control.PRESET_BOTTOM_WIDE]:
			var bar := ColorRect.new()
			bar.color = Color.BLACK
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.set_anchors_and_offsets_preset(preset)
			bar.grow_vertical = Control.GROW_DIRECTION_END if preset == Control.PRESET_TOP_WIDE else Control.GROW_DIRECTION_BEGIN
			add_child(bar)
			_bars.append(bar)
	if is_instance_valid(_boss_box):
		_boss_box.visible = not on
	prompt_label.visible = not on
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	for bar: ColorRect in _bars:
		tween.tween_property(bar, "custom_minimum_size:y", CINEMA_BAR if on else 0.0, time)


## Не хватило выносливости: полоса коротко вспыхивает красным.
## Полоса маны — копия полосы выносливости ниже неё; ряд эффектов опускается под неё.
func _build_mana_bar() -> void:
	mana_frame = stamina_frame.duplicate() as BarFrame
	mana_frame.name = &"ManaFrame"
	mana_bar = stamina_bar.duplicate() as TextureProgressBar
	mana_bar.name = &"ManaBar"
	mana_bar.unique_name_in_owner = false
	mana_bar.tint_progress = MANA_TINT
	var top := stamina_frame.get_parent()
	top.add_child(mana_bar)
	top.add_child(mana_frame)
	top.move_child(mana_bar, stamina_frame.get_index())
	mana_frame.position.y += MANA_DROP
	mana_bar.position.y += MANA_DROP
	effects_row.position.y += MANA_DROP
	_metal.append(mana_frame)
	_player.mana_changed.connect(_on_mana_changed)
	_player.mana_short.connect(_flash_mana)
	_on_mana_changed(_player.mana, _player.stats.max_mana)


func _on_mana_changed(current: float, maximum: float) -> void:
	if maximum != _mana_max_shown:
		_mana_max_shown = maximum
		var extra := maximum - _player.stats.base_mana
		_fit_bar(mana_frame, mana_bar, minf(MANA_WIDTH_START + extra * MANA_WIDTH_PER_POINT, MANA_WIDTH_MAX))
	mana_bar.max_value = maximum
	mana_bar.value = current


func _flash_mana() -> void:
	var tween := create_tween()
	tween.tween_property(mana_bar, "modulate", Color(1.0, 0.3, 0.25), 0.06)
	tween.tween_property(mana_bar, "modulate", Color.WHITE, 0.35)


## Активное заклинание: значок и имя над оружием; нечего колдовать — строки нет.
func _refresh_spell() -> void:
	var id := GameState.current_spell(_player.stats.spell_slots)
	spell_line.visible = id != &""
	spell_line.text = "✦ %s" % ItemCatalog.display_name(id) if id != &"" else ""


func _flash_stamina() -> void:
	var tween := create_tween()
	tween.tween_property(stamina_bar, "modulate", Color(1.0, 0.3, 0.25), 0.06)
	tween.tween_property(stamina_bar, "modulate", Color.WHITE, 0.35)


func _on_flasks_changed(current: int, maximum: int) -> void:
	flasks_label.text = str(current)
	flask_icon.modulate = Color(1, 1, 1, 1.0 if current > 0 else 0.35)


func _on_reality_changed(reality: StringName) -> void:
	reality_label.text = "Реальность: обычная" if reality == &"normal" else "Реальность: отражение"


func _on_prompt_changed(text: String) -> void:
	_prompt = text
	prompt_label.text = "[%s]  %s" % [KeyBindings.hint(&"interact"), text] if text != "" else ""


func _build_next() -> void:
	_next_row = HBoxContainer.new()
	_next_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_row.add_theme_constant_override("separation", 8)
	prompt_label.add_child(_next_row)
	_next_key = MenuKit.key_cap(_next_row, "")
	_next_text = MenuKit.label(_next_row, "", LINE_SIZE, NEXT_COLOR)
	for sign: String in ["‹", "›"]:
		_flip_arrows.append(MenuKit.label(prompt_label, sign, LINE_SIZE, MenuKit.GOLD))
	_next_row.hide()


## Появилось второе действие или игрок пролистал: строка проступает, а клавиша на миг вспыхивает.
func _on_next_changed(text: String) -> void:
	_next = text
	_place_next()
	if text == "":
		return
	if _next_tween:
		_next_tween.kill()
	_next_row.modulate = Color(NEXT_FLASH, 0.0)
	_next_tween = create_tween()
	_next_tween.tween_property(_next_row, "modulate:a", 1.0, 0.15)
	_next_tween.tween_property(_next_row, "modulate", Color.WHITE, 0.6)


## Подсказка растёт от середины, поэтому стрелки и вторая строка встают по её ширине.
func _place_next() -> void:
	var shown := _next != ""
	_next_row.visible = shown
	for arrow in _flip_arrows:
		arrow.visible = shown
	if not shown:
		return
	_next_key.text = KeyBindings.keys_hint(KeyBindings.flip_action())
	_next_text.text = _next
	var size := Settings.text_size(LINE_SIZE)
	_next_key.add_theme_font_size_override("font_size", size - 2)
	_next_text.add_theme_font_size_override("font_size", size)
	var words := prompt_label.get_minimum_size()
	var width := maxf(words.x, 400.0)
	_next_row.reset_size()
	_next_row.position = Vector2((width - _next_row.get_combined_minimum_size().x) * 0.5, words.y + 8.0)
	for i in 2:
		var arrow := _flip_arrows[i]
		arrow.add_theme_font_size_override("font_size", size + 10)
		arrow.reset_size()
		var side := words.x * 0.5 + 12.0
		var mine := arrow.get_minimum_size()
		arrow.position = Vector2(width * 0.5 + (side if i == 1 else -side - mine.x), (words.y - mine.y) * 0.5 - 2.0)


## Клавиши и размер надписей — из настроек игрока (§8.12).
func _refresh_input_hints() -> void:
	_on_prompt_changed(_prompt)
	for label: Label in [prompt_label, _say_label, _notice_label]:
		label.add_theme_font_size_override("font_size", Settings.text_size(LINE_SIZE))
	_place_next()
	var controls := $Controls as Label
	controls.visible = _gameplay_shown and Settings.value(&"hints")
	var parts := PackedStringArray()
	for part: Array in CONTROLS:
		var keys := PackedStringArray()
		for action: StringName in part[0]:
			keys.append(KeyBindings.keys_hint(action) if part[0].size() == 1 else KeyBindings.hint(action))
		parts.append("%s — %s" % [(part[2] if part.size() > 2 else "/").join(keys), part[1]])
	parts.append("%s — меню" % ("Start" if KeyBindings.pad else "Esc"))
	controls.text = " · ".join(parts)


## Надпись — когда тело уже упало; под ней — приглушённый стеклянный тон.
func _on_player_died() -> void:
	await get_tree().create_timer(DEATH_LABEL_DELAY).timeout
	if _player.is_dead():
		show_death()
		Sfx.play_ui(&"death_sting", DEATH_STING_DB)


func _refresh_age() -> void:
	var s := _player.stats
	age_label.text = "\n".join([
		"Возраст: %.2f · уровень %d   (F1 −  /  F2 + — стартовый)" % [s.current_age, s.level],
		"Скорость %.2f · прыжок %.2f" % [s.move_speed, s.jump_velocity],
		"Перекат: неуязвимость %.2f с · урон меча %.1f" % [s.roll_iframes, s.sword_damage],
	])
