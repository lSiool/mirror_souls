class_name LevelMenu
extends Control
## Меню у осколка (§8.6, §8.12) — как место благодати Elden Ring: корень — короткий список, каждый
## пункт — свой экран, «Назад» возвращает к списку. Справа в мире — отражение героя в осколке.
## «Поднять уровень»: как в Dark Souls, сначала набрать очки по характеристикам (одно очко — один
## уровень), потом «Подтвердить» и «Повысить уровень?». Рядом всегда видно «было → станет» и что
## возраст заберёт у тела. Чистое стекло освобождает очки, возраст при этом не меняется.
## «Грани» — надеть и снять; «Оружие» — наборы I и II, закалка, мастерство, приёмы; «Предметы».
##
## То же меню — меню паузы (open_pause, §8.12): мир не останавливается, как в Dark Souls и Elden Ring.
## Корень — PausePanel. Что требует отдыха — уровень, грани, закалка, стрелы в гнёздах лука — только у осколка.
##
## Вид (автор, 2026-12-31) — без рамы, как в Souls: мир размыт под дымкой (MenuKit.veil), заголовок на винной полосе
## над кованой линией, выбранное — в углях (CellGlow); у списка осколка и характеристик полоса бледнее и без верха.

signal closed
## Перенестись к главному осколку у часовни (хаб).
signal hub_requested
## «Вернуться к осколку …» у главного осколка (§8.4).
signal return_requested
## «Выйти в главное меню» из меню паузы.
signal title_requested
## Тестовая карта (F4): перенестись к осколку (§8.13).
signal map_travel_requested(room: StringName, path: NodePath)

const CLEAR_GLASS: StringName = &"clear_glass"
const FACET_SLOT: StringName = &"facet_slot"
const TYPE_NAMES := {&"sword": "Меч", &"bow": "Лук", &"spear": "Копьё", &"axe": "Топор", &"hammer": "Молот",
	&"greatsword": "Двуручный меч", &"dagger": "Кинжал", &"staff": "Посох"}

enum Page { ROOT, LEVEL, FACETS, WEAPON, ITEMS, SETTINGS, EQUIP, MAP }
const PAGE_TITLES := {Page.LEVEL: "Поднять уровень", Page.FACETS: "Грани", Page.WEAPON: "Оружие", Page.ITEMS: "Предметы",
	Page.SETTINGS: "Настройки", Page.EQUIP: "Снаряжение", Page.MAP: "Карта"}
## Те же страницы в меню паузы называются по-своему: там уровень не поднять, оружие не закалить.
const PAUSE_TITLES := {Page.LEVEL: "Статус", Page.WEAPON: "Снаряжение"}
const PARAMS := {
	PlayerStats.Param.VIGOR: ["Жизненная сила", "здоровье"],
	PlayerStats.Param.ENDURANCE: ["Стойкость", "выносливость, стойкость к удару"],
	PlayerStats.Param.VITALITY: ["Крепость", "вес снаряжения, защита"],
	PlayerStats.Param.STRENGTH: ["Сила", "силовое оружие"],
	PlayerStats.Param.DEXTERITY: ["Ловкость", "быстрое оружие, лук, добивания"],
	PlayerStats.Param.MEMORY: ["Память", "ячейки магии, мана, её восстановление"],
	PlayerStats.Param.INTELLIGENCE: ["Интеллект", "урон стеклянной магии, мана"],
	PlayerStats.Param.LUCK: ["Удача", "находки, кровотечение"],
}
const DEFENSE_NAMES := {&"physical": "Физическая", &"glass": "От стекла", &"fire": "От огня", &"cold": "От холода"}
const RESIST_NAMES := {&"bleed": "Кровотечение", &"blind": "Слепота", &"cold": "Холод", &"heat": "Жар", &"fire": "Огонь"}
const ROLL_NAMES := ["лёгкий", "средний", "тяжёлый"]
## Название места у осколка в заголовке меню.
const PLACE_NAMES := {&"village_hut": "Хижина", &"village_street": "Улица", &"village_house": "Дом",
	&"village_square": "Площадь", &"chapel_yard": "Двор часовни", &"chapel": "Часовня",
	&"cemetery_gate": "Кладбищенские ворота", &"cemetery": "Кладбище", &"forest_wall": "Стена леса",
	&"fallen_giant": "Поваленный гигант", &"root_maze": "Корневой лабиринт", &"swamp": "Болото",
	&"cursed_village": "Мёртвая деревня", &"room_001": "Комната-прототип", &"castle_gallery": "Галерея замка",
	&"run_village": "Горящая деревня", &"run_exit": "За воротами деревни", &"reflection_run": "Нестабильное отражение",
	&"hook_range": "Полигон крюка", &"trap_range": "Полигон ловушек", &"combat_range": "Полигон боя в группе", &"frost_range": "Полигон холода", &"story_range": "Полигон сюжета", &"farmyard": "Скотный двор", &"rye_field": "Ржаное поле",
	&"execution_hill": "Лобное место", &"mill": "Мельница", &"vegetable_patch": "Огороды", &"threshing_barn": "Гумно",
	&"pass_bridge": "Подвесной перевал", &"ash_peaks": "Пепельные Пики",
	&"mine_yard": "Рудный двор", &"mine_shafts": "Шахты", &"pump_wheel": "Водоотливное колесо", &"flooded_drift": "Затопленный штрек", &"deep_gallery": "Глубокая выработка",
	&"inferno_breach": "Провал", &"lava_river": "Огненная река", &"captive_cells": "Темница", &"obsidian_steps": "Обсидиановые ступени",
	&"catacombs": "Катакомбы", &"ossuary": "Оссуарий", &"gravedigger_quarter": "Квартал могильщика",
	&"bell_tower": "Колокольня мёртвых"}
const SCALING_SHOWN: Array[PlayerStats.Param] = [PlayerStats.Param.STRENGTH, PlayerStats.Param.DEXTERITY,
	PlayerStats.Param.INTELLIGENCE, PlayerStats.Param.LUCK]
const SCALING_SHORT := {PlayerStats.Param.STRENGTH: "Сил", PlayerStats.Param.DEXTERITY: "Лов",
	PlayerStats.Param.INTELLIGENCE: "Инт", PlayerStats.Param.LUCK: "Удч"}

const TEXT := Color(0.94, 0.89, 0.81)
const BODY := Color(0.79, 0.76, 0.70)
const MUTED := Color(0.56, 0.53, 0.49)
## Изменилось, надето, стоит сейчас.
const ACCENT := MenuKit.GOLD
const WARN := Color(0.88, 0.47, 0.42)
## Ячейки крестовины расходников (§8.12) по порядку GameState.quick_slots.
const QUICK_SLOT_NAMES: Array[String] = ["Верх · 1", "Лево · 2", "Право · 3", "Низ · 4"]
const MARK := preload("res://assets/ui/hud/mark.svg")
const MARK_EMPTY := preload("res://assets/ui/hud/mark_empty.svg")
const ITEM_CELL := 132.0
const ITEM_COLUMNS := 6
## Ряды блюдец видны всегда, и пустые.
const ITEM_ROWS := 4
const FACET_CELL := 116.0

var is_open := false
## Открыто у осколка (true) или как меню паузы (false).
var at_shard := true
## Можно ли отсюда перенестись к главному осколку: выставляет RoomManager перед open().
var hub_available := false
## Куда можно вернуться от главного осколка: название места; пусто — некуда.
var return_place := ""
var reflection: ShardReflection
var _player: Player
var _animating := false
var _page := Page.ROOT
## Список у осколка: темно слева, справа видно отражение; на страницах мир размыт и почти закрыт.
var _backdrop: ColorRect
var _veil: ColorRect
## Заголовок и подсказки клавиш — вместе с _margin.
var _head: Control
var _caption: Label
var _title: Label
var _hints: HBoxContainer
var _pages := {}
var _root_buttons: Array[Button] = []
var _hub: Button
var _back: Button
var _leave: Button
## Подпись у осколка, которой в паузе нет.
var _flavor: Label
## Под наборами оружия в паузе: что меняется только у осколка.
var _shard_note: Label
## Пауза — компактная панель слева вверху (§8.12, 2026-11-09); страницы — на весь экран.
var pause_panel: PausePanel
var equipment: EquipmentScreen
## Настройки — тот же экран, что в главном меню: поверх мира, без своей страницы.
var settings: SettingsScreen
## Карта мира (§8.13). Открыта сразу (клавиша карты, F4) — «Назад» закрывает меню, а не ведёт к списку.
var world_map: WorldMapView
var _direct := false
## Кнопку «назад» геймпада нажали уже в меню: закрывает она отпусканием.
var _pad_back := false
var _map_dev := false
var _margin: MarginContainer
var _status: Label
# Поднять уровень.
var _buttons := {}
var _minus := {}
var _values := {}
var _level_label: Label
var _attack_rows: VBoxContainer
var _hero_rows: VBoxContainer
var _defense_rows: VBoxContainer
var _body_rows: VBoxContainer
var _confirm: Button
var _respec: Button
## Набранные, но ещё не подтверждённые очки: характеристика → сколько.
var _pending := {}
var _dialog: Control
var _dialog_label: Label
var _yes: Button
# Грани.
var _slots_row: HBoxContainer
var _facet_grid: GridContainer
var _facet_picture: TextureRect
var _facet_name: Label
var _facet_text: Label
## «Не хватает слотов»: почему грань сейчас не надеть.
var _facet_short: Label
var _facet_picked: Facet
# Оружие.
var _set_rows: VBoxContainer
var _weapon_switch: Button
var _second_switch: Button
var _bow_switch: Button
## Стрелы в гнёздах лука I и II (§6.2): выбираются только здесь, у осколка.
var _arrow_switches: Array[Button] = []
var _card_icon: TextureRect
var _card_name: Label
var _card_info: Label
var _scaling_row: HBoxContainer
var _glass_row: HBoxContainer
var _temper: Button
var _temper_cost: Label
var _mastery_rows: VBoxContainer
var _moves_label: Label
# Предметы.
var _item_kind := ItemCatalog.Kind.WEAPON
var _item_tabs: HBoxContainer
var _item_grid: GridContainer
var _item_picture: TextureRect
var _item_name: Label
var _item_text: Label
## Расходник — в какую ячейку крестовины его положить.
var _slot_row: VBoxContainer
var _slot_buttons: Array[Button] = []
var _item_shown: StringName


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_backdrop = MenuKit.veil(self, 0.95, true)
	_veil = MenuKit.veil(self)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: Array in [["left", MenuKit.LEFT], ["right", MenuKit.LEFT], ["top", MenuKit.TOP], ["bottom", 900.0 - MenuKit.FOOT + 14.0]]:
		_margin.add_theme_constant_override("margin_" + side[0], int(side[1]))
	add_child(_margin)
	var pages := Control.new()
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(pages)
	_head = Control.new()
	_head.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_head)
	var words := MenuKit.header(_head)
	_title = words[0]
	_caption = words[1]
	_hints = MenuKit.foot(_head)
	_build_root(_page_box(pages, Page.ROOT))
	_build_level(_page_box(pages, Page.LEVEL))
	_build_facets(_page_box(pages, Page.FACETS))
	_build_weapon(_page_box(pages, Page.WEAPON))
	_build_items(_page_box(pages, Page.ITEMS))
	_page_box(pages, Page.SETTINGS)
	equipment = EquipmentScreen.new()
	_page_box(pages, Page.EQUIP).add_child(equipment)
	equipment.setup(self)
	world_map = WorldMapView.new()
	_page_box(pages, Page.MAP).add_child(world_map)
	world_map.setup(self)
	world_map.shard_chosen.connect(_on_map_shard)
	# «Подтвердить» — справа внизу; видна только на «Поднять уровень».
	_confirm = MenuKit.item(_head, "Подтвердить", 30)
	_confirm.add_theme_color_override("font_color", MenuKit.GOLD)
	_confirm.position = Vector2(1230, 772)
	_confirm.custom_minimum_size.x = 280
	_confirm.pressed.connect(confirm)
	pause_panel = PausePanel.new()
	add_child(pause_panel)
	pause_panel.setup()
	pause_panel.page_chosen.connect(show_page)
	pause_panel.exit_to_title.connect(leave_to_title)
	pause_panel.resume.connect(close)
	settings = SettingsScreen.new()
	add_child(settings)
	settings.closed.connect(func() -> void:
		if is_open and _page == Page.SETTINGS:
			back())
	Events.input_hints_changed.connect(func() -> void:
		if is_open:
			_refresh_hint())
	_build_dialog()


func _page_box(parent: Control, page: Page) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	_pages[page] = box
	return box


# ---------------------------------------------------------------- Корень

func _build_root(page: VBoxContainer) -> void:
	page.add_theme_constant_override("separation", 0)
	page.add_child(_spacer(26))
	for entry in [[Page.LEVEL, "Поднять уровень"], [Page.FACETS, "Грани"], [Page.WEAPON, "Оружие"], [Page.EQUIP, "Снаряжение"], [Page.ITEMS, "Предметы"], [Page.MAP, "Карта"]]:
		var button := _list_button(page, entry[1], 31)
		button.pressed.connect(show_page.bind(entry[0]))
		_root_buttons.append(button)
	page.add_child(_spacer(14))
	_hub = _list_button(page, "Перенестись к главному осколку", 25)
	_hub.pressed.connect(go_to_hub)
	_back = _list_button(page, "Вернуться к осколку", 25)
	_back.pressed.connect(go_back)
	_leave = _list_button(page, "Отойти", 25)
	_leave.pressed.connect(close)
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(push)
	_flavor = _label(page, "Отзвуки впитываются в отражение: оно станет старше — и ты вместе с ним.", 19, MUTED)
	page.add_child(_spacer(6))
	_status = _label(page, "", 23, BODY)
	page.add_child(_spacer(8))


## Строка списка у осколка: полоса угля бледнее и без верхней границы (автор, 2026-12-31).
func _list_button(parent: Control, text: String, size: int) -> Button:
	var button := MenuKit.item(parent, text, size, CellGlow.Look.EMBERS, CellGlow.Shape.FAINT, 26.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.custom_minimum_size.x = 560
	return button


## Меню паузы: «Выйти в главное меню» — игра сохранится и откроется экран «Продолжить / Новая игра».
func leave_to_title() -> void:
	close()
	title_requested.emit()


# ---------------------------------------------------------------- Настройки

## Закрыть меню и вернуться к осколку, с которого герой перенёсся сюда.
func go_back() -> void:
	if return_place == "" or _animating:
		return
	close()
	return_requested.emit()


## Название места комнаты — для подписей («Вернуться к осколку: Кладбище»).
static func place_name(room_id: StringName) -> String:
	return PLACE_NAMES.get(room_id, String(room_id).capitalize())


## Закрыть меню и перенестись к главному осколку.
func go_to_hub() -> void:
	if not hub_available or _animating:
		return
	close()
	hub_requested.emit()


# ---------------------------------------------------------------- Поднять уровень

func _build_level(page: VBoxContainer) -> void:
	_level_label = _label(page, "", 22, BODY)
	page.add_child(_spacer(4))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 58)
	page.add_child(row)
	var stats := VBoxContainer.new()
	stats.custom_minimum_size.x = 520
	stats.add_theme_constant_override("separation", 0)
	row.add_child(stats)
	_section(stats, "Характеристики")
	stats.add_child(_spacer(6))
	for param: PlayerStats.Param in PlayerStats.PARAM_ORDER:
		_param_row(stats, param)
	stats.add_child(_spacer(8))
	_respec = _menu_button(stats, "", 20)
	_respec.pressed.connect(use_clear_glass)
	# Атака и защита — рядом, на одной высоте, как в Souls; под ними — запасы героя и тело.
	var hero := _column(row)
	_attack_rows = _numbers(hero, "Атака")
	hero.add_child(_spacer(8))
	_hero_rows = _numbers(hero, "Герой")
	var side := _column(row)
	_defense_rows = _numbers(side, "Защита и сопротивления")
	side.add_child(_spacer(8))
	_body_rows = _numbers(side, "Тело и возраст")


func _column(row: HBoxContainer) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 392
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	return column


func _numbers(column: VBoxContainer, title: String) -> VBoxContainer:
	_section(column, title)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	column.add_child(rows)
	return rows


## Характеристика: имя и что она даёт, «−», число, «+». Угли — под всей строкой, а не под одной кнопкой.
func _param_row(parent: Control, param: PlayerStats.Param) -> void:
	var row := Control.new()
	row.custom_minimum_size.y = 58
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 6)
	row.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 12
	line.offset_right = -8
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.add_theme_constant_override("separation", -4)
	line.add_child(names)
	_label(names, PARAMS[param][0], 25, TEXT)
	_label(names, PARAMS[param][1], 15, MUTED)
	var minus := _small_button(line, "−", row)
	minus.pressed.connect(func() -> void: unchoose(param))
	_minus[param] = minus
	var value := _label(line, "", 27, TEXT)
	value.custom_minimum_size.x = 54
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_values[param] = value
	var plus := _small_button(line, "+", row)
	plus.pressed.connect(func() -> void: choose(param))
	_buttons[param] = plus


func pending_total() -> int:
	var total := 0
	for count: int in _pending.values():
		total += count
	return total


## Сколько новых уровней в наборе: свободные очки (после чистого стекла) идут первыми и даром.
func pending_levels() -> int:
	return maxi(pending_total() - _player.stats.unspent, 0)


func pending_cost() -> int:
	return _player.stats.cost_of_levels(pending_levels())


## Набрать очко в характеристику — пока без траты: применится после подтверждения.
func choose(param: PlayerStats.Param) -> void:
	if _animating or not _can_add():
		return
	_pending[param] = _pending.get(param, 0) + 1
	_refresh()


func unchoose(param: PlayerStats.Param) -> void:
	if _animating or _pending.get(param, 0) <= 0:
		return
	_pending[param] -= 1
	if _pending[param] == 0:
		_pending.erase(param)
	_refresh()
	_focus_first()


## Хватит ли отзвуков, чтобы набрать ещё одно очко.
func _can_add() -> bool:
	var stats := _player.stats
	if pending_total() < stats.unspent:
		return true
	return GameState.echoes >= stats.cost_of_levels(pending_levels() + 1)


## «Подтвердить»: открыть окно «Повысить уровень?».
func confirm() -> void:
	if _animating or pending_total() == 0 or GameState.echoes < pending_cost():
		return
	var levels := pending_levels()
	var lines: Array[String] = []
	if levels > 0:
		lines.append("Повысить уровень?")
		lines.append("Уровень %d → %d" % [_player.stats.level, _player.stats.level + levels])
		lines.append("Отзвуки: %s → %s" % [Hud._grouped(GameState.echoes), Hud._grouped(GameState.echoes - pending_cost())])
	else:
		lines.append("Распределить свободные очки?")
	_dialog_label.text = "\n".join(lines)
	_dialog.visible = true
	_yes.grab_focus()


## Ответ в окне: «Да» применяет набранное, «Нет» возвращает к выбору, очки остаются набранными.
func answer(yes: bool) -> void:
	_dialog.visible = false
	if yes:
		await _apply()
	else:
		_focus_first()


## Свободные очки — сразу; новые уровни: отзвуки текут в отражение, оно на миг взрослеет
## на все прожитые годы, потом они переходят на героя.
func _apply() -> void:
	var stats := _player.stats
	var levels := pending_levels()
	var order: Array[PlayerStats.Param] = []
	for param: PlayerStats.Param in PlayerStats.PARAM_ORDER:
		for i in _pending.get(param, 0):
			order.append(param)
	_pending.clear()
	_animating = true
	if levels > 0:
		GameState.add_echoes(-stats.cost_of_levels(levels))
		_refresh()
		var from := _player.global_position + Vector3(0.0, 1.1, 0.0)
		var to := reflection.global_position + Vector3(0.0, 1.1, 0.0)
		for i in 5:
			EchoDrop.stream(reflection.get_parent(), from + Vector3(0.0, randf_range(-0.3, 0.3), 0.0), to, 0.4 + i * 0.05)
		await get_tree().create_timer(0.3).timeout
		Sfx.play(&"glass_glint", to, -6.0)
		await reflection.play_level_up(stats.age_at(stats.level + levels))
		Sfx.play(&"glass_glint", from, -6.0)
		HitSpark.spawn(reflection.get_parent(), from, EchoDrop.COLOR, 16)
		_player.body.flash(EchoDrop.COLOR)
	for param in order:
		if stats.unspent > 0:
			stats.spend_unspent(param)
		else:
			stats.level_up(param)
	_animating = false
	_refresh()
	_focus_first()


## Чистое стекло: очки снова свободны, годы остаются.
func use_clear_glass() -> void:
	if _animating or not GameState.take_item(CLEAR_GLASS):
		return
	_player.stats.respec()
	_refresh()
	_focus_first()


func _refresh_level() -> void:
	var stats := _player.stats
	var free := stats.unspent > pending_total()
	var levels := pending_levels()
	var shown := maxi(levels, 0 if free else 1)
	var next_age := stats.age_at(stats.level + maxi(levels, 0))
	if stats.unspent > 0:
		_level_label.text = "Свободных очков: %d — без отзвуков и без новых лет · отзвуки %s" % [
			stats.unspent - mini(pending_total(), stats.unspent), Hud._grouped(GameState.echoes)]
	else:
		_level_label.text = "Уровень %s · возраст %s · отзвуки %s · цена %d" % [_arrow_int(stats.level, stats.level + levels),
			_arrow_text(_age_text(stats.current_age), _age_text(next_age)), Hud._grouped(GameState.echoes), stats.cost_of_levels(shown)]
	var can_add := _can_add()
	for param: PlayerStats.Param in PlayerStats.PARAM_ORDER:
		var picked: int = _pending.get(param, 0)
		var value: Label = _values[param]
		value.text = str(_base_points(param) + stats.points_in(param) + picked)
		value.add_theme_color_override("font_color", ACCENT if picked > 0 else TEXT)
		(_buttons[param] as Button).disabled = _animating or not can_add
		(_minus[param] as Button).disabled = _animating or picked == 0
	var total := pending_total()
	_confirm.disabled = _animating or total == 0 or GameState.echoes < pending_cost()
	_respec.visible = GameState.item_count(CLEAR_GLASS) > 0
	_respec.text = "Чистое стекло (%d): перераспределить очки" % GameState.item_count(CLEAR_GLASS)
	_respec.disabled = _animating
	_fill_rows(_attack_rows, _attack_values(next_age))
	_fill_rows(_hero_rows, _hero_values())
	_fill_rows(_defense_rows, _defense_values())
	_fill_rows(_body_rows, _body_values(next_age))
	# Статус из меню паузы: только смотреть, уровень поднимают у осколка.
	for param: PlayerStats.Param in PlayerStats.PARAM_ORDER:
		(_buttons[param] as Button).visible = at_shard
		(_minus[param] as Button).visible = at_shard
	_respec.visible = _respec.visible and at_shard
	if not at_shard:
		_level_label.text = "Уровень %d · возраст %s · отзвуки %s — поднять уровень можно у осколка" % [
			stats.level, _age_text(stats.current_age), Hud._grouped(GameState.echoes)]


## Показанное число характеристики: стартовое значение плюс вложенные очки (как в Souls — не с нуля).
func _base_points(_param: PlayerStats.Param) -> int:
	return 10


## Пара «было, станет» для числа: если прибавка меньше единицы, показываются десятые (и сотые) —
## иначе очко Силы «не меняло» урон: 22 → 22 вместо 22.0 → 22.3 (2026-11-11).
## at_least — сколько знаков показывать всегда (множители — с сотыми).
static func _was_now(was: float, now: float, pattern := "%s", at_least := 0) -> Array:
	for digits in range(at_least, 3):
		var a := String.num(was, digits).pad_decimals(digits)
		var b := String.num(now, digits).pad_decimals(digits)
		if a != b or is_equal_approx(was, now) or digits == 2:
			return [pattern % a, pattern % b]
	return []


## Грейды скалирования оружия короткой строкой: «Сил D · Лов C».
static func _scaling_text(weapon: WeaponData) -> String:
	var parts := PackedStringArray()
	for param: PlayerStats.Param in SCALING_SHOWN:
		var grade: String = weapon.scaling.get(PlayerStats.PARAM_IDS[param], "")
		if grade != "":
			parts.append("%s %s" % [SCALING_SHORT[param], grade])
	return " · ".join(parts)


## Атака: [название, было, станет] — было: сейчас, станет: с набранными очками и в новом возрасте.
## Видно, что даёт очко Силы, Ловкости, Интеллекта, Удачи.
func _attack_values(next_age: float) -> Array:
	var stats := _player.stats
	var extra := _pending
	var rows := []
	# Возраст тоже меняет удар (§1.3): старше — сильнее.
	var aged := stats.damage_at(next_age) / stats.damage_at(stats.current_age)
	for set_index in 2:
		var id := GameState.weapon_id if set_index == 0 else GameState.second_weapon_id
		if id == &"":
			continue
		var weapon := WeaponData.by_id(id)
		var glass := GameState.glass_level(id)
		var grades := _scaling_text(weapon)
		rows.append(["Урон %s: %s%s" % ["I" if set_index == 0 else "II", weapon.display_name, " (%s)" % grades if grades != "" else ""]]
			+ _was_now(_player.weapon_damage(weapon, glass), _player.weapon_damage(weapon, glass, extra) * aged))
	if GameState.has_flag(&"has_bow"):
		var dex := stats.bonus_with(PlayerStats.Param.DEXTERITY, extra.get(PlayerStats.Param.DEXTERITY, 0))
		var bow_after := stats.bow_damage_max * (1.0 + dex * WeaponData.grade_mult(PlayerStats.BOW_GRADE)) * stats.facet_mult(&"bow_damage") * GameState.bow_damage_mult()
		rows.append(["Урон лука (Лов %s)" % PlayerStats.BOW_GRADE] + _was_now(stats.bow_damage_max * stats.bow_damage_mult * GameState.bow_damage_mult(), bow_after))
	var intel_more: int = extra.get(PlayerStats.Param.INTELLIGENCE, 0)
	rows.append(["Стеклянная магия (Инт)"] + _was_now(stats.spell_damage_mult, stats.spell_damage_at(intel_more), "×%s", 2))
	rows.append(["Добивание (Лов)"] + _was_now(stats.critical_mult, stats.critical_at(extra.get(PlayerStats.Param.DEXTERITY, 0)), "×%s", 2))
	var luck_after: int = stats.points_in(PlayerStats.Param.LUCK) + extra.get(PlayerStats.Param.LUCK, 0)
	rows.append(["Кровотечение (Удч)", "×%.2f" % stats.bleed_mult, "×%.2f" % (1.0 + stats.bleed_per_point * luck_after)])
	return rows


## Запасы героя: здоровье, выносливость, вес, мана, находчивость.
func _hero_values() -> Array:
	var stats := _player.stats
	var extra := _pending
	var rows := []
	rows.append(["Здоровье", "%.0f" % stats.max_health,
		"%.0f" % ((stats.base_health + stats.bonus_with(PlayerStats.Param.VIGOR, extra.get(PlayerStats.Param.VIGOR, 0))) * stats.facet_mult(&"max_health"))])
	rows.append(["Выносливость", "%.0f" % stats.max_stamina,
		"%.0f" % ((stats.base_stamina + stats.bonus_with(PlayerStats.Param.ENDURANCE, extra.get(PlayerStats.Param.ENDURANCE, 0))) * stats.facet_mult(&"max_stamina"))])
	rows.append(["Стойкость к удару", "%.0f" % stats.poise, "%.0f" % stats.poise_at(extra.get(PlayerStats.Param.ENDURANCE, 0))])
	var weight := _player.equip_weight()
	var load_after := stats.equip_load_at(extra.get(PlayerStats.Param.VITALITY, 0))
	rows.append(["Вес снаряжения", "%.1f / %.1f" % [weight, stats.equip_load], "%.1f / %.1f" % [weight, load_after]])
	rows.append(["Кувырок", ROLL_NAMES[stats.roll_class(weight, stats.equip_load)], ROLL_NAMES[stats.roll_class(weight, load_after)]])
	var memory_more: int = extra.get(PlayerStats.Param.MEMORY, 0)
	var intel_more: int = extra.get(PlayerStats.Param.INTELLIGENCE, 0)
	rows.append(["Мана", "%.0f" % stats.max_mana, "%.0f" % stats.mana_at(memory_more, intel_more)])
	rows.append(["Ячейки магии", str(stats.spell_slots), str(stats.spell_slots_at(memory_more))])
	rows.append(["Восстановление маны", "%.1f/с" % stats.mana_regen, "%.1f/с" % stats.mana_regen_at(memory_more)])
	var luck_after: int = stats.points_in(PlayerStats.Param.LUCK) + extra.get(PlayerStats.Param.LUCK, 0)
	rows.append(["Находчивость", "%.0f" % stats.discovery, "%.0f" % (100.0 + stats.discovery_per_point * luck_after)])
	return rows


func _defense_values() -> Array:
	var stats := _player.stats
	var vit: int = _pending.get(PlayerStats.Param.VITALITY, 0)
	var rows := []
	for kind: StringName in PlayerStats.DEFENSES:
		rows.append([DEFENSE_NAMES[kind], "%.0f" % stats.defense(kind), "%.0f" % stats.defense(kind, vit)])
	for kind: StringName in PlayerStats.RESISTANCES:
		var value := "%.0f" % stats.resistance(kind)
		rows.append(["Сопротивление: %s" % RESIST_NAMES[kind].to_lower(), value, value])
	return rows


func _body_values(next_age: float) -> Array:
	var stats := _player.stats
	var now := stats.current_age
	return [
		["Возраст", _age_text(now), _age_text(next_age)],
		["Скорость бега", "%.2f" % stats.speed_at(now), "%.2f" % stats.speed_at(next_age)],
		["Прыжок", "%.2f м" % _jump_height(stats, now), "%.2f м" % _jump_height(stats, next_age)],
		["Неуязвимость кувырка", "%.3f с" % stats.iframes_at(now), "%.3f с" % stats.iframes_at(next_age)],
		["Подвижность", "%.1f" % stats.mobility_at(now), "%.1f" % stats.mobility_at(next_age)],
	]


## Строки «название · было → станет»: изменившееся — золотом.
func _fill_rows(box: VBoxContainer, rows: Array) -> void:
	while box.get_child_count() < rows.size():
		# Высота строки — своя: стрелка «→» берётся из другого шрифта и раздвигала бы строки.
		var slot := Control.new()
		slot.custom_minimum_size.y = 27
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(slot)
		var line := HBoxContainer.new()
		slot.add_child(line)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.grow_vertical = Control.GROW_DIRECTION_BOTH
		var caption := _label(line, "", 19, BODY)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(line, "", 20, MUTED)
	for i in box.get_child_count():
		var slot := box.get_child(i) as Control
		slot.visible = i < rows.size()
		if not slot.visible:
			continue
		var line := slot.get_child(0) as HBoxContainer
		var row: Array = rows[i]
		(line.get_child(0) as Label).text = row[0]
		var value := line.get_child(1) as Label
		var changed: bool = row[1] != row[2]
		value.text = "%s → %s" % [row[1], row[2]] if changed else row[1]
		value.add_theme_color_override("font_color", ACCENT if changed else TEXT)


## Окно «Повысить уровень?» — тёмная полоса поперёк экрана между двумя коваными линиями, как вопросы в Souls.
func _build_dialog() -> void:
	_dialog = Control.new()
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog.visible = false
	add_child(_dialog)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog.add_child(shade)
	MenuKit.plank(_dialog, Rect2(300, 300, 1000, 290))
	_dialog_label = _label(_dialog, "", 25, TEXT)
	_dialog_label.position = Vector2(300, 338)
	_dialog_label.size = Vector2(1000, 130)
	_dialog_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dialog_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var buttons := HBoxContainer.new()
	buttons.position = Vector2(300, 490)
	buttons.size = Vector2(1000, 50)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	_dialog.add_child(buttons)
	_yes = _menu_button(buttons, "Да", 27)
	_yes.pressed.connect(func() -> void: answer(true))
	var no := _menu_button(buttons, "Нет", 27)
	no.pressed.connect(func() -> void: answer(false))
	for button: Button in [_yes, no]:
		button.custom_minimum_size.x = 170


# ---------------------------------------------------------------- Грани

func _build_facets(page: VBoxContainer) -> void:
	_slots_row = HBoxContainer.new()
	_slots_row.add_theme_constant_override("separation", 8)
	page.add_child(_slots_row)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 64)
	page.add_child(row)
	_facet_grid = _cell_grid(row, 5, 640)
	var text := _about_column(row)
	_facet_picture = _big_picture(text)
	_facet_name = _label(text, "", 32, MenuKit.GOLD)
	_facet_text = _paragraph(text, 21, BODY)
	_facet_short = _paragraph(text, 21, WARN)
	_paragraph(text, 18, MUTED).text = "Пустые места — грани, которых ещё нет. Новые слоты — за стеклом и в тайниках."


## Сетка ячеек; места вокруг — под свечение выбранной.
func _cell_grid(row: HBoxContainer, columns: int, width: float) -> GridContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = width + 60.0
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.follow_focus = true
	# Запас слева — под свечение: сама сетка стоит вровень с заголовком.
	var shift := MarginContainer.new()
	shift.add_theme_constant_override("margin_left", -30)
	row.add_child(shift)
	shift.add_child(scroll)
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		room.add_theme_constant_override("margin_" + side, 30)
	scroll.add_child(room)
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	room.add_child(grid)
	return grid


## Справа от ячеек: крупная картинка, имя, описание.
func _about_column(row: HBoxContainer) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	row.add_child(column)
	column.add_child(_spacer(16))
	return column


func _big_picture(parent: Control, side := 190.0) -> TextureRect:
	var made := TextureRect.new()
	made.custom_minimum_size = Vector2(side, side)
	made.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	made.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(made)
	return made


func _paragraph(parent: Control, size: int, color: Color) -> Label:
	var made := _label(parent, "", size, color)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.custom_minimum_size.x = 420
	return made


## Слотов всего: стартовые и найденные.
func facet_slots() -> int:
	return PlayerStats.BASE_FACET_SLOTS + GameState.item_count(FACET_SLOT)


## Надеть или снять грань. Не помещается — остаётся как есть, почему — сказано справа.
func toggle_facet(facet: Facet) -> void:
	if not _player.stats.toggle_facet(facet, facet_slots()):
		_describe(facet)
		return
	Sfx.play(&"glass_glint", _player.global_position, -12.0)
	_facet_picked = facet
	_refresh()
	_focus_facet(facet)


func _refresh_facets() -> void:
	var stats := _player.stats
	for child in _slots_row.get_children():
		_slots_row.remove_child(child)
		child.queue_free()
	_label(_slots_row, "Слоты", 19, MUTED)
	for i in facet_slots():
		var mark := TextureRect.new()
		mark.texture = MARK if i < stats.facet_slots_used() else MARK_EMPTY
		mark.custom_minimum_size = Vector2(18, 25)
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_slots_row.add_child(mark)
	_label(_slots_row, "%d / %d" % [stats.facet_slots_used(), facet_slots()], 22, TEXT)
	for child in _facet_grid.get_children():
		_facet_grid.remove_child(child)
		child.queue_free()
	var shown := 0
	for facet in Facet.catalog():
		if GameState.item_count(facet.id) <= 0:
			continue
		var worn := facet in stats.facets
		var button := ItemCell.new(FACET_CELL)
		_facet_grid.add_child(button)
		button.put(ItemCatalog.icon(facet.id))
		button.name = String(facet.id)
		# Не хватает слотов — ячейка всё равно живая: выбрать её и прочесть, почему не надеть (§8.12).
		button.faded = not worn
		if worn:
			var mark := TextureRect.new()
			mark.texture = MARK
			mark.position = Vector2(FACET_CELL - 26, 4)
			mark.size = Vector2(18, 25)
			mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.add_child(mark)
		button.pressed.connect(toggle_facet.bind(facet))
		button.focus_entered.connect(_describe.bind(facet))
		button.mouse_entered.connect(_describe.bind(facet))
		shown += 1
	_empty_cells(_facet_grid, 15 - shown, FACET_CELL)
	_describe(_facet_picked if _facet_picked else (Facet.by_id(_facet_grid.get_child(0).name) if shown > 0 else null))


## Пустые блюдца: сколько ещё есть места.
func _empty_cells(grid: GridContainer, count: int, side: float) -> void:
	for i in count:
		var empty := ItemCell.new(side)
		grid.add_child(empty)
		empty.put(null)
		empty.disabled = true
		empty.focus_mode = Control.FOCUS_NONE


## Описание грани; у возрастной — её сила сейчас.
func _describe(facet: Facet) -> void:
	_facet_picture.texture = ItemCatalog.icon(facet.id) if facet else null
	if facet == null:
		_facet_name.text = ""
		_facet_text.text = "Граней пока нет."
		_facet_short.visible = false
		return
	_facet_picked = facet
	var worn := facet in _player.stats.facets
	_facet_name.text = facet.display_name
	var text := "%s\n\nСлотов: %d · %s" % [facet.description, facet.cost, "надета" if worn else "не надета"]
	if facet.age_curve != Facet.AgeCurve.NONE:
		text += "\nСила в %s лет: %d" % [_age_text(_player.stats.current_age), roundi(facet.strength(_player.stats.current_age) * 100.0)]
	_facet_text.text = text
	var free := facet_slots() - _player.stats.facet_slots_used()
	_facet_short.visible = not worn and facet.cost > free
	_facet_short.text = "Не хватает слотов: свободно %d, нужно %d" % [free, facet.cost]


func _focus_facet(facet: Facet) -> void:
	var button := _facet_grid.get_node_or_null(String(facet.id)) as Button
	if button and not button.disabled:
		button.grab_focus()
		_describe(facet)


# ---------------------------------------------------------------- Оружие

func _build_weapon(page: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 52)
	page.add_child(row)
	var sets := VBoxContainer.new()
	sets.custom_minimum_size.x = 300
	sets.add_theme_constant_override("separation", 6)
	row.add_child(sets)
	_section(sets, "С собой")
	_set_rows = VBoxContainer.new()
	sets.add_child(_set_rows)
	sets.add_child(_spacer(6))
	_weapon_switch = _menu_button(sets, "", 20)
	_weapon_switch.pressed.connect(switch_weapon)
	_second_switch = _menu_button(sets, "", 20)
	_second_switch.pressed.connect(switch_second)
	_bow_switch = _menu_button(sets, "", 20)
	_bow_switch.pressed.connect(switch_bow)
	_shard_note = _label(sets, "Закалка и стрелы в гнёздах лука — у осколка.", 16, MUTED)
	_shard_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for slot in GameState.ARROW_SLOTS:
		var arrows := _menu_button(sets, "", 20)
		arrows.pressed.connect(switch_arrows.bind(slot))
		_arrow_switches.append(arrows)
	var card := VBoxContainer.new()
	card.custom_minimum_size.x = 520
	card.add_theme_constant_override("separation", 14)
	row.add_child(card)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 22)
	card.add_child(head)
	_card_icon = TextureRect.new()
	_card_icon.custom_minimum_size = Vector2(150, 150)
	_card_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	head.add_child(_card_icon)
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(names)
	_card_name = _label(names, "", 42, TEXT)
	_card_info = _label(names, "", 19, MUTED)
	_section(card, "Скалирование")
	_scaling_row = HBoxContainer.new()
	_scaling_row.add_theme_constant_override("separation", 10)
	card.add_child(_scaling_row)
	_section(card, "Закалка стеклом")
	_glass_row = HBoxContainer.new()
	_glass_row.add_theme_constant_override("separation", 8)
	card.add_child(_glass_row)
	_temper = _menu_button(card, "", 25)
	_temper.pressed.connect(temper)
	_temper_cost = _label(card, "", 17, MUTED)
	var mastery := VBoxContainer.new()
	mastery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mastery.add_theme_constant_override("separation", 8)
	row.add_child(mastery)
	_mastery_rows = VBoxContainer.new()
	_mastery_rows.add_theme_constant_override("separation", 6)
	mastery.add_child(_mastery_rows)
	mastery.add_child(_spacer(6))
	_section(mastery, "Приёмы")
	_moves_label = _label(mastery, "", 19, BODY)
	_moves_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## Закалить оружие в руке.
func temper() -> void:
	if _player.weapon and GameState.temper(_player.weapon.id):
		Sfx.play(&"glass_glint", _player.global_position, -6.0)
	_refresh()
	_focus_first()


## Взять в руку другой лук, если их два.
func switch_bow() -> void:
	var bows := GameState.owned_bows()
	if bows.size() < 2:
		return
	GameState.bow_id = bows[(bows.find(GameState.bow_id) + 1) % bows.size()]
	Sfx.play(&"glass_glint", _player.global_position, -12.0)
	_refresh()


## Стрелы в гнездо лука: обычные, потом каждые особые, что есть у героя, по кругу.
func switch_arrows(slot: int) -> void:
	var choices: Array[StringName] = [&""]
	choices.append_array(GameState.owned_arrows())
	if choices.size() < 2:
		return
	var now: StringName = GameState.arrow_slots[slot]
	GameState.set_arrow_slot(slot, choices[(choices.find(now) + 1) % choices.size()])
	Sfx.play(&"glass_glint", _player.global_position, -12.0)
	_refresh()


func _arrow_name(id: StringName) -> String:
	if id == &"":
		return "обычные"
	return "%s ×%d" % [ItemCatalog.display_name(id).to_lower(), GameState.item_count(id)]


## Взять в руку (набор I) следующее оружие из того, что герой носит с собой.
func switch_weapon() -> void:
	var owned := GameState.owned_weapons()
	if owned.size() < 2:
		return
	var next: StringName = owned[(owned.find(GameState.weapon_id) + 1) % owned.size()]
	if next == GameState.second_weapon_id:
		GameState.second_weapon_id = GameState.weapon_id
	_player.equip(next)
	Sfx.play(&"glass_glint", _player.global_position, -12.0)
	_refresh()


## Набор II: следующее оружие из носимого (не то, что в наборе I), потом — пусто.
func switch_second() -> void:
	var choices: Array[StringName] = [&""]
	for id in GameState.owned_weapons():
		if id != GameState.weapon_id:
			choices.append(id)
	if choices.size() < 2:
		return
	GameState.second_weapon_id = choices[(choices.find(GameState.second_weapon_id) + 1) % choices.size()]
	Sfx.play(&"glass_glint", _player.global_position, -12.0)
	_refresh()


func _refresh_weapon() -> void:
	for child in _set_rows.get_children():
		_set_rows.remove_child(child)
		child.queue_free()
	var bow := ItemCatalog.display_name(GameState.bow_id) if GameState.bow_id != &"" else "лук"
	_set_line("I", _player.weapon.display_name if _player.weapon else "—", true)
	_set_line("II", ItemCatalog.display_name(GameState.second_weapon_id) if GameState.second_weapon_id != &"" else "пусто", false)
	if GameState.has_flag(&"has_bow"):
		_set_line("Лук", bow.to_lower(), false)
		for slot in GameState.ARROW_SLOTS:
			var id: StringName = GameState.arrow_slots[slot]
			_set_line("Стр. " + ["I", "II"][slot], _arrow_name(id if GameState.item_count(id) > 0 else &""),
				slot == GameState.active_arrow)
	if _player.has_shield():
		_set_line("Щит", "щит-гоплон", false)
	var owned := GameState.owned_weapons()
	_weapon_switch.visible = owned.size() >= 2
	if owned.size() >= 2:
		var next: StringName = owned[(owned.find(GameState.weapon_id) + 1) % owned.size()]
		_weapon_switch.text = "I: взять %s" % WeaponData.by_id(next).display_name.to_lower()
	_second_switch.visible = owned.size() >= 2
	_second_switch.text = "II: положить другое"
	var bows := GameState.owned_bows()
	_bow_switch.visible = bows.size() >= 2
	if bows.size() >= 2:
		var other: StringName = bows[(bows.find(GameState.bow_id) + 1) % bows.size()]
		_bow_switch.text = "Лук: взять %s" % GameState.BOWS[other][0]
	var arrows_owned := at_shard and GameState.has_flag(&"has_bow") and not GameState.owned_arrows().is_empty()
	_shard_note.visible = not at_shard
	for slot in _arrow_switches.size():
		_arrow_switches[slot].visible = arrows_owned
		_arrow_switches[slot].text = "Стрелы %s: положить другие" % ["I", "II"][slot]
	var weapon := _player.weapon
	# Закалка — у осколка; в паузе видно, сколько шагов уже сделано (ряд стекла выше).
	_temper.visible = weapon != null and at_shard
	_temper_cost.visible = at_shard
	for box in [_scaling_row, _glass_row, _mastery_rows]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	if weapon == null:
		_card_icon.texture = null
		_card_name.text = "В руках ничего нет"
		_card_info.text = ""
		_temper_cost.text = ""
		_moves_label.text = ""
		return
	var level := GameState.glass_level(weapon.id)
	_card_icon.texture = ItemCatalog.icon(weapon.id)
	_card_name.text = weapon.display_name + (" +%d" % level if level > 0 else "")
	_card_info.text = "%s · %s · вес %.1f · урон %.0f" % [TYPE_NAMES.get(weapon.type, String(weapon.type)),
		"двуручное" if weapon.two_handed else "одноручное", weapon.weight, _player._blade_damage()]
	for param in SCALING_SHOWN:
		var grade: String = weapon.scaling.get(PlayerStats.PARAM_IDS[param], "")
		var cell := VBoxContainer.new()
		cell.custom_minimum_size.x = 104
		_scaling_row.add_child(cell)
		var param_label := _label(cell, PARAMS[param][0], 15, MUTED)
		param_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var grade_label := _label(cell, grade if grade != "" else "—", 30, TEXT if grade != "" else MUTED)
		grade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in GameState.GLASS_MATERIAL.size():
		var mark := TextureRect.new()
		mark.texture = MARK if i < level else MARK_EMPTY
		mark.custom_minimum_size = Vector2(24, 33)
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_glass_row.add_child(mark)
	# Как в Souls: при улучшении — сколько было и сколько станет, без процентов (§8.12).
	if level >= GameState.GLASS_MATERIAL.size():
		_temper.text = "Закалка завершена"
		_temper.disabled = true
		_temper_cost.text = ""
	else:
		_temper.text = "Закалить до +%d: урон %.0f → %.0f" % [level + 1, _player.weapon_damage(weapon, level), _player.weapon_damage(weapon, level + 1)]
		_temper.disabled = GameState.item_count(GameState.GLASS_ITEM) < GameState.GLASS_MATERIAL[level] or GameState.echoes < GameState.GLASS_ECHOES[level]
		_temper_cost.text = "Стекла %d из %d · отзвуков %d из %s" % [GameState.GLASS_MATERIAL[level], GameState.item_count(GameState.GLASS_ITEM),
			GameState.GLASS_ECHOES[level], Hud._grouped(GameState.echoes)]
	var step := GameState.mastery_step(weapon.type)
	var progress := GameState.mastery_progress(weapon.type)
	_section(_mastery_rows, "Мастерство: %s" % TYPE_NAMES.get(weapon.type, String(weapon.type)).to_lower())
	for i in weapon.step_names.size():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		_mastery_rows.add_child(line)
		var mark := TextureRect.new()
		mark.texture = MARK if i < step else MARK_EMPTY
		mark.custom_minimum_size = Vector2(14, 19)
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		line.add_child(mark)
		var step_label := _label(line, "%d · %s" % [i + 1, weapon.step_names[i]], 19, TEXT if i < step else (BODY if i == step else MUTED))
		step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i == step and progress != Vector2.ZERO:
			_label(line, "%.0f / %.0f" % [progress.x, progress.y], 16, MUTED)
	_moves_label.text = _moves_text(weapon, step)


## Приёмы оружия по его данным; закрытые ступенью — серым словом «ступень N».
func _moves_text(weapon: WeaponData, step: int) -> String:
	var lines: Array[String] = []
	var series: Array[String] = []
	for attack in weapon.combo_at(step):
		series.append(attack.display_name)
	lines.append("Серия: " + " → ".join(series))
	if weapon.charged:
		lines.append("Заряд: " + weapon.charged.display_name)
	if weapon.roll_attack:
		lines.append("После кувырка: " + weapon.roll_attack.display_name)
	if weapon.slide_attack:
		lines.append("Из скольжения: " + weapon.slide_attack.display_name)
	if weapon.air_attack:
		lines.append(("В прыжке: " + weapon.air_attack.display_name) + ("" if step >= WeaponData.STEP_AIR else " — ступень %d" % WeaponData.STEP_AIR))
	if weapon.counter:
		lines.append(("Контрудар: " + weapon.counter.display_name) + ("" if step >= WeaponData.STEP_COUNTER else " — ступень %d" % WeaponData.STEP_COUNTER))
	lines.append("Добивание и удар в спину")
	return "\n".join(lines)


func _set_line(tag: String, text: String, held: bool) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	_set_rows.add_child(line)
	var mark := _label(line, tag, 20, MenuKit.GOLD.darkened(0.2))
	mark.custom_minimum_size.x = 76
	_label(line, text, 24 if held else 21, TEXT if held else BODY)


# ---------------------------------------------------------------- Предметы

func _build_items(page: VBoxContainer) -> void:
	_item_tabs = HBoxContainer.new()
	_item_tabs.add_theme_constant_override("separation", 0)
	page.add_theme_constant_override("separation", 0)
	page.add_child(_item_tabs)
	for kind: ItemCatalog.Kind in ItemCatalog.KIND_NAMES:
		_item_tab(kind)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 50)
	page.add_child(row)
	_item_grid = _cell_grid(row, ITEM_COLUMNS, ITEM_CELL * ITEM_COLUMNS + 50.0)
	var text := _about_column(row)
	_item_picture = _big_picture(text)
	_item_name = _label(text, "", 32, MenuKit.GOLD)
	_item_text = _paragraph(text, 21, BODY)
	_slot_row = VBoxContainer.new()
	_slot_row.add_theme_constant_override("separation", 0)
	text.add_child(_slot_row)
	_section(_slot_row, "В крестовину", 20)
	var places := GridContainer.new()
	places.columns = 2
	_slot_row.add_child(places)
	for slot in GameState.QUICK_SLOTS:
		var button := _menu_button(places, QUICK_SLOT_NAMES[slot], 21)
		button.custom_minimum_size.x = 180
		button.pressed.connect(_put_in_slot.bind(slot))
		_slot_buttons.append(button)


## Раздел «Предметов»: слово, у открытого — золотое, с линией под ним.
func _item_tab(kind: ItemCatalog.Kind) -> void:
	var tab := Button.new()
	tab.text = ItemCatalog.KIND_NAMES[kind]
	tab.custom_minimum_size.y = 44
	tab.add_theme_font_override("font", MenuKit.font())
	tab.add_theme_font_size_override("font_size", 21)
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		tab.add_theme_color_override(state, MenuKit.LIT)
	MenuKit.bare(tab, 0.0 if kind == 0 else 16.0, 16.0)
	_item_tabs.add_child(tab)
	var line := MenuKit.image(tab, "tabline", Vector2.ZERO, Vector2.ZERO)
	line.name = "Line"
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	line.offset_top = -14
	line.offset_bottom = 6
	line.offset_left = -16 if kind == 0 else 0
	tab.pressed.connect(show_kind.bind(kind))


## Открыть раздел «Предметов».
func show_kind(kind: ItemCatalog.Kind) -> void:
	_item_kind = kind
	_refresh()
	_focus_first()


## Что в разделе: оружие — носимое, щит и луки; расходники — зелье; остальное — по каталогу.
func _items_of(kind: ItemCatalog.Kind) -> Array[StringName]:
	var result: Array[StringName] = []
	if kind == ItemCatalog.Kind.WEAPON:
		result.append_array(GameState.owned_weapons())
		if GameState.item_count(GameState.SHIELD_ITEM) > 0:
			result.append(GameState.SHIELD_ITEM)
		result.append_array(GameState.owned_bows())
		return result
	if kind == ItemCatalog.Kind.CONSUMABLE:
		result.append(ItemCatalog.FLASK)
		# Кончившийся расходник виден, пока лежит в крестовине: его ячейку можно переложить.
		for id: StringName in ItemCatalog.ITEMS:
			if ItemCatalog.kind(id) == kind and (GameState.item_count(id) > 0 or GameState.quick_slots.has(id)):
				result.append(id)
		return result
	return ItemCatalog.owned(kind)


func _refresh_items() -> void:
	for i in _item_tabs.get_child_count():
		var tab := _item_tabs.get_child(i) as Button
		tab.add_theme_color_override("font_color", MenuKit.GOLD if i == _item_kind else MUTED)
		(tab.get_node("Line") as Control).visible = i == _item_kind
	for child in _item_grid.get_children():
		_item_grid.remove_child(child)
		child.queue_free()
	var list := _items_of(_item_kind)
	for id in list:
		var button := ItemCell.new(ITEM_CELL)
		_item_grid.add_child(button)
		var count := _player.max_flasks() if id == ItemCatalog.FLASK else GameState.item_count(id)
		button.put(ItemCatalog.icon(id), str(count) if count > 1 else "")
		button.faded = GameState.is_consumable(id) and count == 0
		button.focus_entered.connect(_describe_item.bind(id))
		button.mouse_entered.connect(_describe_item.bind(id))
	var rows := maxi(ITEM_ROWS, ceili(list.size() / float(ITEM_COLUMNS)))
	_empty_cells(_item_grid, rows * ITEM_COLUMNS - list.size(), ITEM_CELL)
	if list.is_empty():
		_item_picture.texture = null
		_item_name.text = ""
		_slot_row.visible = false
		_item_text.text = "Пока пусто. Записки, письма и надписи из мира будут здесь — их можно перечитать." \
			if _item_kind == ItemCatalog.Kind.NOTE else "Пока пусто."
	else:
		_describe_item(list[0])


func _describe_item(id: StringName) -> void:
	_item_shown = id
	_item_picture.texture = ItemCatalog.icon(id)
	_slot_row.visible = GameState.is_consumable(id)
	if _slot_row.visible:
		for slot in GameState.QUICK_SLOTS:
			var here := GameState.quick_item(slot) == id
			_slot_buttons[slot].text = QUICK_SLOT_NAMES[slot] + ("  ✦" if here else "")
			_slot_buttons[slot].add_theme_color_override("font_color", ACCENT if here else MenuKit.INK)
	if id == ItemCatalog.FLASK:
		_item_name.text = "Лечебное зелье"
		_item_text.text = "Глоток лечит часть здоровья. Пополняется при отдыхе у осколка. Ударили, пока пьёшь, — пролил.\n\nГлотков: %d" % _player.max_flasks()
		return
	_item_name.text = ItemCatalog.display_name(id)
	_item_text.text = ItemCatalog.description(id)
	if GameState.is_consumable(id):
		_item_text.text += "\n\nОсталось: %d" % GameState.item_count(id)


## Положить показанный расходник в ячейку; он уже там — вынуть.
func _put_in_slot(slot: int) -> void:
	if not GameState.is_consumable(_item_shown):
		return
	GameState.set_quick_slot(slot, &"" if GameState.quick_item(slot) == _item_shown else _item_shown)
	_describe_item(_item_shown)


# ---------------------------------------------------------------- Открыть, закрыть, страницы

func open(player: Player, parent: Node3D) -> void:
	_player = player
	_direct = false
	_map_dev = false
	at_shard = true
	is_open = true
	visible = true
	player.frozen = true
	player.velocity = Vector3.ZERO
	player.hurtbox.invulnerable = true
	reflection = ShardReflection.spawn(parent, player)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_page = Page.ROOT
	(get_parent() as Hud).prompt_label.visible = false
	(get_parent() as Hud).show_gameplay(false)
	_refresh()
	_focus_first()


## Меню паузы (§8.12): мир не останавливается, герой стоит и уязвим (Player.in_menu).
func open_pause(player: Player) -> void:
	_player = player
	_direct = false
	_map_dev = false
	at_shard = false
	is_open = true
	visible = true
	player.in_menu = true
	pause_panel.last = 0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_page = Page.ROOT
	(get_parent() as Hud).prompt_label.visible = false
	(get_parent() as Hud).show_gameplay(false)
	_refresh()
	_focus_first()


## Карта сразу, без списка паузы (§8.13). dev — тестовая: открыто всё, щелчок по осколку — перенос.
func open_map(player: Player, dev := false) -> void:
	open_pause(player)
	_direct = true
	_map_dev = dev
	show_page(Page.MAP)


func _on_map_shard(room: StringName, path: NodePath) -> void:
	close()
	map_travel_requested.emit(room, path)


func close() -> void:
	if not is_open or _animating:
		return
	# Неподтверждённые очки пропадают: ничего не потрачено.
	_pending.clear()
	_dialog.visible = false
	_pad_back = false
	is_open = false
	settings.close()
	visible = false
	if is_instance_valid(reflection):
		reflection.dismiss()
	reflection = null
	if at_shard:
		_player.frozen = false
	_player.in_menu = false
	(get_parent() as Hud).prompt_label.visible = true
	(get_parent() as Hud).show_gameplay(true)
	closed.emit()


## Tab / RB — следующий раздел «Предметов», LB — прошлый; иначе Tab двигал бы выбор по ячейкам.
func _input(event: InputEvent) -> void:
	if not is_open or _page != Page.ITEMS or not event.is_pressed() or event.is_echo():
		return
	var step := 0
	if event is InputEventKey and event.physical_keycode == KEY_TAB:
		step = -1 if event.shift_pressed else 1
	elif event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER]:
		step = 1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1
	if step != 0:
		get_viewport().set_input_as_handled()
		show_kind(posmod(_item_kind + step, ItemCatalog.KIND_NAMES.size()) as ItemCatalog.Kind)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventJoypadButton and event.is_action("ui_cancel"):
		# B на геймпаде — ещё и перекат: меню закрывается, когда кнопку отпустили, иначе герой кувыркнётся.
		get_viewport().set_input_as_handled()
		if event.is_pressed():
			_pad_back = true
		elif _pad_back:
			_pad_back = false
			back()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()
	elif event.is_action_pressed("pause") and not at_shard:
		# Start на геймпаде закрывает паузу с любой страницы.
		get_viewport().set_input_as_handled()
		close()


## «Назад»: окно — закрыть, страница — к списку, список — отойти от осколка.
func back() -> void:
	if _dialog.visible:
		answer(false)
	elif _page == Page.SETTINGS and settings.visible:
		settings.close()
	elif _page == Page.EQUIP and equipment.list_open():
		equipment.close_list()
	elif _page == Page.ROOT and not at_shard and pause_panel.exit_open():
		pause_panel.close_exit()
	elif _page != Page.ROOT and _direct:
		close()
	elif _page != Page.ROOT:
		if _animating:
			return
		_pending.clear()
		show_page(Page.ROOT)
	else:
		close()


func show_page(page: Page) -> void:
	_page = page
	if page == Page.MAP:
		_open_map()
	_refresh()
	_focus_first()


## Карта открывается на комнате героя, герой — булавкой на своём месте в ней.
func _open_map() -> void:
	var room := get_tree().get_first_node_in_group(&"room") as Room
	var at := Vector2.ZERO
	if room and _player:
		var local := room.to_local(_player.global_position)
		at = Vector2(local.x, local.y)
	world_map.open(room.room_id if room else &"", at, _map_dev)


func _refresh() -> void:
	if _player == null:
		return
	for page: Page in _pages:
		(_pages[page] as Control).visible = page == _page
	# Корень — полупрозрачная полоса слева, чтобы видеть отражение; страницы — почти весь экран.
	# Пауза — только компактная панель: мир виден целиком.
	var compact := not at_shard and _page == Page.ROOT
	pause_panel.visible = compact
	var own_page := not compact and _page != Page.SETTINGS
	if _page != Page.SETTINGS:
		settings.visible = false
	_margin.visible = own_page
	_head.visible = own_page
	_backdrop.visible = own_page and _page == Page.ROOT
	_veil.visible = own_page and _page != Page.ROOT
	_confirm.visible = _page == Page.LEVEL and at_shard
	var room := get_tree().get_first_node_in_group(&"room") as Room
	if at_shard:
		_caption.text = "Осколок Главного Зеркала" if _page == Page.ROOT else "Осколок · %s" % _place_name(room)
		_title.text = _place_name(room) if _page == Page.ROOT else PAGE_TITLES[_page]
	else:
		_caption.text = "Мир не ждёт · %s" % _place_name(room)
		_title.text = "Пауза" if _page == Page.ROOT else PAUSE_TITLES.get(_page, PAGE_TITLES[_page])
	_refresh_hint()
	_hub.visible = hub_available and at_shard
	_hub.disabled = _animating
	_back.visible = return_place != "" and at_shard
	_back.text = "Вернуться к осколку: %s" % return_place
	_back.disabled = _animating
	_leave.visible = at_shard
	_leave.disabled = _animating
	_flavor.visible = at_shard
	for button in _root_buttons:
		button.visible = at_shard
		button.disabled = _animating
	var stats := _player.stats
	_status.text = "Отзвуки %s  ·  Уровень %d  ·  Возраст %s" % [Hud._grouped(GameState.echoes), stats.level, _age_text(stats.current_age)]
	_refresh_level()
	match _page:
		Page.FACETS: _refresh_facets()
		Page.WEAPON: _refresh_weapon()
		Page.ITEMS: _refresh_items()
		Page.EQUIP: equipment.refresh(_player)


func _refresh_hint() -> void:
	var list := [[&"accept", "выбрать"]]
	match _page:
		Page.ROOT: list = [[&"accept", "выбрать"], [&"back", "отойти"]]
		Page.ITEMS: list.append([&"next", "раздел"])
		Page.LEVEL: list = [[&"accept", "прибавить"]] if at_shard else []
		Page.EQUIP: list = [[&"accept", "надеть" if equipment.list_open() else "сменить"]]
		Page.MAP: list = []
	if _page != Page.ROOT:
		list.append([&"back", "назад"])
	MenuKit.hints(_hints, list)


func _place_name(room: Room) -> String:
	if room == null:
		return "Осколок"
	return place_name(room.room_id)


func _focus_first() -> void:
	match _page:
		Page.ROOT:
			if at_shard:
				_root_buttons[0].grab_focus()
			else:
				pause_panel.open(_place_name(get_tree().get_first_node_in_group(&"room") as Room))
		Page.EQUIP:
			equipment.focus_first()
		Page.MAP:
			world_map.focus()
		Page.SETTINGS:
			settings.open()
		Page.LEVEL:
			# «Статус» в паузе только показывает: выбирать нечего.
			if not at_shard:
				get_viewport().gui_release_focus()
				return
			if not _confirm.disabled:
				_confirm.grab_focus()
				return
			for param: PlayerStats.Param in PlayerStats.PARAM_ORDER:
				var button: Button = _buttons[param]
				if not button.disabled:
					button.grab_focus()
					return
		Page.FACETS:
			for child in _facet_grid.get_children():
				var button := child as Button
				if button and not button.disabled:
					button.grab_focus()
					return
		Page.WEAPON:
			if not _temper.disabled and _temper.visible:
				_temper.grab_focus()
			elif _weapon_switch.visible:
				_weapon_switch.grab_focus()
		Page.ITEMS:
			if not _items_of(_item_kind).is_empty():
				(_item_grid.get_child(0) as Control).grab_focus()
			else:
				(_item_tabs.get_child(_item_kind) as Control).grab_focus()


# ---------------------------------------------------------------- Мелочи

func _arrow_int(a: int, b: int) -> String:
	return "%d → %d" % [a, b] if a != b else str(a)


func _arrow_text(a: String, b: String) -> String:
	return "%s → %s" % [a, b] if a != b else a


func _jump_height(stats: PlayerStats, at_age: float) -> float:
	var velocity := stats.jump_at(at_age)
	return velocity * velocity / (2.0 * stats.gravity)


func _age_text(age: float) -> String:
	return ("%.2f" % age).trim_suffix("0").trim_suffix(".0") if fmod(age, 1.0) != 0.0 else "%d" % int(age)


func _label(parent: Control, text: String, size: int, color: Color) -> Label:
	return MenuKit.label(parent, text, size, color)


func _menu_button(parent: Control, text: String, size: int) -> Button:
	return MenuKit.item(parent, text, size)


func _section(parent: Control, text: String, size := 22) -> Label:
	return MenuKit.section(parent, text, size)


## «−» и «+» у характеристики; угли — под всей строкой row.
func _small_button(parent: Control, text: String, row: Control) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(36, 36)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_override("font", MenuKit.font())
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_color_override("font_color", BODY)
	button.add_theme_color_override("font_disabled_color", Color(MUTED, 0.5))
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(state, MenuKit.LIT)
	var looks := {"normal": Color(0.36, 0.29, 0.22), "disabled": Color(0.36, 0.29, 0.22, 0.4), "focus": MenuKit.GOLD,
		"hover": MenuKit.GOLD, "pressed": MenuKit.LIT}
	for state: String in looks:
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color(0.03, 0.03, 0.035, 0.7)
		plate.border_color = looks[state]
		plate.set_border_width_all(1)
		plate.content_margin_bottom = 4
		button.add_theme_stylebox_override(state, plate)
	parent.add_child(button)
	CellGlow.give(button, CellGlow.Look.EMBERS, CellGlow.Shape.FAINT, row)
	return button


func _spacer(height: int) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer
