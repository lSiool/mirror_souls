class_name EquipmentScreen
extends Control
## Экран «Снаряжение» (§8.12, 2026-11-09) — в духе Dark Souls 3: слева ряды ячеек (правая рука —
## оружие I и II, левая — щиты I и II, отдельно лук и стрелы), посередине герой в том, что надето, справа — что
## выбрано: картинка, имя, описание, у оружия числа. Нажата ячейка — на месте рядов список того, что можно надеть.
## Меняется где угодно, кроме стрел: их гнёзда выбираются только у осколка (§6.2).

enum Slot { WEAPON_1, WEAPON_2, SHIELD, BOW, ARROW_1, ARROW_2, ITEM_1, ITEM_2, ITEM_3, ITEM_4, HEAD, BODY, HANDS, LEGS, SHIELD_2, RING_1, RING_2 }

## Ряды: подпись и ячейки.
const ROWS := [
	["Правая рука", [Slot.WEAPON_1, Slot.WEAPON_2]],
	["Левая рука", [Slot.SHIELD, Slot.SHIELD_2]],
	["Лук · Стрелы", [Slot.BOW, Slot.ARROW_1, Slot.ARROW_2]],
	["Расходники", [Slot.ITEM_1, Slot.ITEM_2, Slot.ITEM_3, Slot.ITEM_4]],
	["Броня", [Slot.HEAD, Slot.BODY, Slot.HANDS, Slot.LEGS]],
	["Кольца", [Slot.RING_1, Slot.RING_2]],
]
const SLOT_NAMES := {
	Slot.WEAPON_1: "Оружие I", Slot.WEAPON_2: "Оружие II", Slot.SHIELD: "Щит I", Slot.SHIELD_2: "Щит II", Slot.BOW: "Лук",
	Slot.ARROW_1: "Стрелы I", Slot.ARROW_2: "Стрелы II", Slot.ITEM_1: "Расходник · верх",
	Slot.ITEM_2: "Расходник · лево", Slot.ITEM_3: "Расходник · право", Slot.ITEM_4: "Расходник · низ",
	Slot.HEAD: "Голова", Slot.BODY: "Тело", Slot.HANDS: "Руки", Slot.LEGS: "Ноги",
	Slot.RING_1: "Кольцо I", Slot.RING_2: "Кольцо II",
}
## Подпись в углу ячейки.
const SLOT_TAGS := {
	Slot.WEAPON_1: "I", Slot.WEAPON_2: "II", Slot.SHIELD: "I", Slot.SHIELD_2: "II", Slot.ARROW_1: "I", Slot.ARROW_2: "II",
	Slot.ITEM_1: "1", Slot.ITEM_2: "2", Slot.ITEM_3: "3", Slot.ITEM_4: "4", Slot.RING_1: "I", Slot.RING_2: "II",
}
const ARMOR: Array[Slot] = [Slot.HEAD, Slot.BODY, Slot.HANDS, Slot.LEGS]
## Ячейка экрана → ячейка брони героя (GameState.armor_slots).
const ARMOR_KEY := {Slot.HEAD: &"head", Slot.BODY: &"body", Slot.HANDS: &"hands", Slot.LEGS: &"legs"}
## Кольца (GameState.ring_slots); пустые ячейки брони и колец — бледные.
const RINGS: Array[Slot] = [Slot.RING_1, Slot.RING_2]
const CELL := 104.0
## Пусто в списке выбора.
const NONE := &"-"
const ABOUT := Rect2(1110, 24, 330, 640)
const FIGURE := Rect2(560, -36, 580, 724)
## Плашка урока — от угла экрана ячеек.
const LESSON_AT := Vector2(556, -20)

var menu: LevelMenu
var _player: Player
var _cells := {}
var _rows: VBoxContainer
var _picture: TextureRect
var _name: Label
var _text: Label
var _facts: VBoxContainer
var _list_box: VBoxContainer
var _list_title: Label
var _list: VBoxContainer
var _choosing := -1
var _figure: HeroModel
var _viewport: SubViewport
var _holder: HeroFigure
var _lesson: LessonCard


func setup(owner_menu: LevelMenu) -> void:
	menu = owner_menu
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_figure()
	_rows = VBoxContainer.new()
	_rows.position.y = 8
	_rows.add_theme_constant_override("separation", 9)
	add_child(_rows)
	for row: Array in ROWS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		_rows.add_child(line)
		var caption := menu._label(line, row[0], 20, LevelMenu.BODY)
		caption.custom_minimum_size.x = 138
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for slot: Slot in row[1]:
			_cells[slot] = _cell(line, slot)
	_lesson = LessonCard.new()
	# Поверх экрана, над героем: в столбце она выдавила бы описание вещи за край.
	_lesson.top_level = true
	_lesson.visible = false
	add_child(_lesson)
	var about := VBoxContainer.new()
	about.position = ABOUT.position
	about.size = ABOUT.size
	about.add_theme_constant_override("separation", 8)
	add_child(about)
	_picture = menu._big_picture(about, 170.0)
	_name = menu._paragraph(about, 29, MenuKit.GOLD)
	_text = menu._paragraph(about, 20, LevelMenu.BODY)
	for words: Label in [_name, _text]:
		words.custom_minimum_size.x = ABOUT.size.x
	_facts = VBoxContainer.new()
	_facts.add_theme_constant_override("separation", 0)
	about.add_child(_facts)
	# Список выбора — на месте рядов, пока выбирают.
	_list_box = VBoxContainer.new()
	_list_box.position.y = 8
	_list_box.custom_minimum_size.x = 540
	_list_box.add_theme_constant_override("separation", 8)
	_list_box.visible = false
	add_child(_list_box)
	_list_title = menu._section(_list_box, "", 24)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 0)
	_list_box.add_child(_list)


func _cell(parent: Control, slot: Slot) -> ItemCell:
	var button := ItemCell.new(CELL)
	parent.add_child(button)
	button.focus_entered.connect(_describe.bind(slot))
	button.mouse_entered.connect(_describe.bind(slot))
	button.pressed.connect(_choose.bind(slot))
	button.tag(SLOT_TAGS.get(slot, ""))
	return button


## Герой в том, что надето: витрина со своей сценой, светом и камерой (HeroFigure).
func _build_figure() -> void:
	# Тёплый отсвет на полу: герой стоит, а не висит.
	var ground := TextureRect.new()
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.54, 0.23, 0.11, 0.42), Color(0.54, 0.23, 0.11, 0.0)])
	var glow := GradientTexture2D.new()
	glow.gradient = ramp
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	ground.texture = glow
	ground.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.position = Vector2(FIGURE.position.x + 70.0, FIGURE.end.y - 150.0)
	ground.size = Vector2(FIGURE.size.x - 140.0, 150)
	add_child(ground)
	var holder := HeroFigure.new(FIGURE.size)
	holder.position = FIGURE.position
	holder.size = FIGURE.size
	add_child(holder)
	_viewport = holder.viewport
	_holder = holder
	set_process(false)
	_figure = holder.model


func refresh(player: Player) -> void:
	_player = player
	for slot: Slot in _cells:
		var button: ItemCell = _cells[slot]
		var id := _item_in(slot)
		var empty := id == &"" or id == NONE
		button.put(null if empty else ItemCatalog.icon(id), str(GameState.item_count(id)) if not empty and _counts(slot) else "")
		button.faded = _locked(slot)
	_teach()
	_dress_figure()
	if _choosing >= 0:
		_fill_list(_choosing)


func focus_first() -> void:
	var first := Slot.WEAPON_1
	if Lessons.guiding():
		for slot: Slot in ARMOR:
			if Lessons.to_wear().has(ARMOR_KEY[slot]):
				first = slot
				break
	(_cells[first] as Button).grab_focus()


## Плашка держится за экран: в первый кадр он ещё не разложен.
func _process(_delta: float) -> void:
	_lesson.global_position = global_position + LESSON_AT


## Урок «надень вещи» (§8.12): светятся ячейки, для которых в сумке лежит своя вещь, плашка ведёт по шагам.
func _teach() -> void:
	var left := Lessons.to_wear() if Lessons.guiding() else {}
	for slot: Slot in ARMOR:
		LessonCard.glow(_cells[slot], left.has(ARMOR_KEY[slot]))
	_lesson.visible = Lessons.guiding()
	set_process(_lesson.visible)
	if not _lesson.visible:
		return
	if left.is_empty():
		_lesson.say("Всё надето.   {pause} вернуться в игру")
	elif list_open():
		_lesson.say("{accept} надеть")
	else:
		_lesson.say("Ячейка светится — вещь в сумке.   {accept} выбрать")


## Открыт ли список выбора — «Назад» сперва закрывает его.
func list_open() -> bool:
	return _list_box.visible


func close_list() -> void:
	var slot := _choosing
	_choosing = -1
	_list_box.visible = false
	_rows.visible = true
	_teach()
	menu._refresh_hint()
	if slot >= 0:
		(_cells[slot] as Button).grab_focus()


# ---------------------------------------------------------------- Что где лежит

func _item_in(slot: Slot) -> StringName:
	match slot:
		Slot.WEAPON_1: return GameState.weapon_id
		Slot.WEAPON_2: return GameState.second_weapon_id
		Slot.SHIELD, Slot.SHIELD_2:
			var id: StringName = GameState.shield_slots[0 if slot == Slot.SHIELD else 1]
			return id if id != &"" and GameState.item_count(id) > 0 else &""
		Slot.BOW: return GameState.bow_id if GameState.has_flag(&"has_bow") else &""
		Slot.ARROW_1, Slot.ARROW_2:
			if not GameState.has_flag(&"has_bow"):
				return &""
			var id: StringName = GameState.arrow_slots[slot - Slot.ARROW_1]
			return id if id != &"" else ItemCatalog.ARROW
		Slot.ITEM_1, Slot.ITEM_2, Slot.ITEM_3, Slot.ITEM_4:
			return GameState.quick_item(slot - Slot.ITEM_1)
		Slot.HEAD, Slot.BODY, Slot.HANDS, Slot.LEGS:
			var id: StringName = GameState.armor_slots[ARMOR_KEY[slot]]
			return id if id != &"" and GameState.item_count(id) > 0 else &""
		Slot.RING_1, Slot.RING_2:
			var id: StringName = GameState.ring_slots[slot - Slot.RING_1]
			return id if id != &"" and GameState.item_count(id) > 0 else &""
	return &""


func _counts(slot: Slot) -> bool:
	if slot in [Slot.ARROW_1, Slot.ARROW_2]:
		return _item_in(slot) != ItemCatalog.ARROW
	return slot >= Slot.ITEM_1 and slot <= Slot.ITEM_4


## Стрелы меняются только у осколка; броня — пока пустые ячейки.
func _locked(slot: Slot) -> bool:
	return slot in [Slot.ARROW_1, Slot.ARROW_2] and not menu.at_shard


## Что можно положить в ячейку; NONE — снять.
func _choices(slot: Slot) -> Array[StringName]:
	var result: Array[StringName] = []
	match slot:
		Slot.WEAPON_1:
			result.append_array(GameState.owned_weapons())
		Slot.WEAPON_2:
			result.append(NONE)
			for id in GameState.owned_weapons():
				if id != GameState.weapon_id:
					result.append(id)
		Slot.SHIELD, Slot.SHIELD_2:
			result.append(NONE)
			if GameState.item_count(GameState.SHIELD_ITEM) > 0:
				result.append(GameState.SHIELD_ITEM)
		Slot.BOW:
			if GameState.has_flag(&"has_bow"):
				result.append_array(GameState.owned_bows())
		Slot.ARROW_1, Slot.ARROW_2:
			if GameState.has_flag(&"has_bow"):
				result.append(ItemCatalog.ARROW)
				result.append_array(GameState.owned_arrows())
		Slot.ITEM_1, Slot.ITEM_2, Slot.ITEM_3, Slot.ITEM_4:
			result.append(NONE)
			for id: StringName in ItemCatalog.ITEMS:
				if GameState.is_consumable(id) and GameState.item_count(id) > 0:
					result.append(id)
		Slot.HEAD, Slot.BODY, Slot.HANDS, Slot.LEGS:
			result.append(NONE)
			for id: StringName in ItemCatalog.ITEMS:
				var armor := ArmorData.by_id(id)
				if armor and armor.slot == ARMOR_KEY[slot] and GameState.item_count(id) > 0:
					result.append(id)
		Slot.RING_1, Slot.RING_2:
			result.append(NONE)
			for id: StringName in ItemCatalog.ITEMS:
				if GameState.is_ring(id) and GameState.item_count(id) > 0:
					result.append(id)
	return result


# ---------------------------------------------------------------- Описание и выбор

func _describe(slot: Slot) -> void:
	var id := _item_in(slot)
	if id == &"":
		var text := "Пусто."
		if slot in ARMOR:
			text = "Пусто. Найденные доспехи надеваются здесь." if _choices(slot).size() > 1 else "Брони пока нет. Найденные доспехи будут надеваться здесь."
		elif slot in RINGS:
			text = "Пусто. Найденные кольца надеваются здесь." if _choices(slot).size() > 1 else "Колец пока нет. Найденные кольца будут надеваться здесь."
		_tell(&"", SLOT_NAMES[slot], text)
		return
	var note := ""
	if _counts(slot):
		note += "\n\nОсталось: %d" % GameState.item_count(id)
	if _locked(slot):
		note += "\n\nГнёзда стрел выбираются у осколка; в бою — смена I / II (T, крестовина вправо)."
	_tell_item(id, note)


func _tell_item(id: StringName, note := "") -> void:
	if id == ItemCatalog.ARROW:
		_tell(id, "Обычные стрелы", "Бесконечные. Лежат в гнезде, когда в нём нет особых." + note)
	else:
		_tell(id, ItemCatalog.display_name(id), ItemCatalog.description(id) + note)


## Справа: картинка, имя, описание; у оружия — урон, вес, скалирование и закалка.
func _tell(id: StringName, title: String, text: String) -> void:
	_picture.texture = ItemCatalog.icon(id) if id != &"" else null
	_name.text = title
	_text.text = text
	for child in _facts.get_children():
		_facts.remove_child(child)
		child.queue_free()
	if not GameState.WEAPONS.has(id) or _player == null:
		return
	var weapon := WeaponData.by_id(id)
	var level := GameState.glass_level(id)
	_facts.add_child(menu._spacer(6))
	_fact("Урон", "%.0f" % _player.weapon_damage(weapon, level))
	_fact("Вес", "%.1f" % weapon.weight)
	for param: PlayerStats.Param in LevelMenu.SCALING_SHOWN:
		var grade: String = weapon.scaling.get(PlayerStats.PARAM_IDS[param], "")
		if grade != "":
			_fact(LevelMenu.PARAMS[param][0], grade)
	_fact("Закалка", "+%d" % level if level > 0 else "нет")


func _fact(caption: String, value: String) -> void:
	var line := HBoxContainer.new()
	_facts.add_child(line)
	menu._label(line, caption, 20, LevelMenu.MUTED.lightened(0.15)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu._label(line, value, 20, LevelMenu.TEXT)


func _choose(slot: Slot) -> void:
	if _locked(slot):
		return
	var choices := _choices(slot)
	if choices.size() < 2 and not (choices.size() == 1 and choices[0] != _item_in(slot)):
		return
	_choosing = slot
	_list_box.visible = true
	_rows.visible = false
	_fill_list(slot)
	menu._refresh_hint()


func _fill_list(slot: Slot) -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_list_title.text = SLOT_NAMES[slot]
	var now := _item_in(slot)
	var first: Button
	# Урок: сразу на вещи, которую надо надеть, а не на «Снять».
	var wanted: Button
	var lesson: StringName = Lessons.to_wear().get(ARMOR_KEY.get(slot, &""), &"") if Lessons.guiding() else &""
	for id in _choices(slot):
		var title := "Снять" if id == NONE else ("Обычные стрелы" if id == ItemCatalog.ARROW else ItemCatalog.display_name(id))
		if id != NONE and (GameState.is_consumable(id) or GameState.is_arrow(id)):
			title += "  ×%d" % GameState.item_count(id)
		var button := menu._menu_button(_list, title, 24)
		button.custom_minimum_size.y = 56
		MenuKit.bare(button, 76.0)
		if id != NONE:
			var small := menu._big_picture(button, 50.0)
			small.texture = ItemCatalog.icon(id)
			small.position = Vector2(14, 3)
			small.size = Vector2(50, 50)
		button.focus_entered.connect(_tell_item.bind(id) if id != NONE else _tell.bind(&"", SLOT_NAMES[slot], "Оставить пустым."))
		if id == now or (id == NONE and now == &""):
			button.add_theme_color_override("font_color", LevelMenu.ACCENT)
		button.pressed.connect(_put.bind(slot, id))
		# Начинаем с того, что лежит сейчас.
		if first == null or id == now:
			first = button
		if lesson != &"" and id == lesson:
			wanted = button
	if wanted:
		LessonCard.glow(wanted, true)
		first = wanted
	if first:
		first.grab_focus()
	_teach()


func _put(slot: Slot, id: StringName) -> void:
	var item := &"" if id == NONE else id
	match slot:
		Slot.WEAPON_1:
			if item != GameState.weapon_id:
				if item == GameState.second_weapon_id:
					GameState.second_weapon_id = GameState.weapon_id
				_player.equip(item)
		Slot.WEAPON_2:
			GameState.second_weapon_id = item
		Slot.SHIELD, Slot.SHIELD_2:
			GameState.set_shield_slot(0 if slot == Slot.SHIELD else 1, item)
			_player.refresh_shield()
		Slot.BOW:
			GameState.bow_id = item
		Slot.ARROW_1, Slot.ARROW_2:
			GameState.set_arrow_slot(slot - Slot.ARROW_1, &"" if item == ItemCatalog.ARROW else item)
		Slot.ITEM_1, Slot.ITEM_2, Slot.ITEM_3, Slot.ITEM_4:
			GameState.set_quick_slot(slot - Slot.ITEM_1, item)
		Slot.HEAD, Slot.BODY, Slot.HANDS, Slot.LEGS:
			GameState.set_armor(ARMOR_KEY[slot], item)
		Slot.RING_1, Slot.RING_2:
			GameState.set_ring(slot - Slot.RING_1, item)
	Sfx.play(&"glass_glint", _player.global_position, -12.0)
	close_list()
	refresh(_player)
	_describe(slot)


## Манекен на экране держит то же оружие, что герой, и того же возраста.
func _dress_figure() -> void:
	if _figure == null or _figure.hand == null or _player == null or _player.model == null:
		return
	_holder.show_age(_player.stats.current_age, HeroOrigin.build_of(GameState.hero_origin))
	_holder.dress(GameState.armor_slots)
	for old in _figure.hand.get_children():
		old.free()
	for part in _player.model.hand.get_children():
		_figure.hand.add_child(part.duplicate())
	_figure.hand.visible = _player.weapon != null
	# Щит — на предплечье, с двуручным — за спиной.
	for mount in [_figure.shield_mount, _figure.back_mount]:
		for old in mount.get_children():
			old.free()
	var on_arm := _player.shield_in_hand()
	if _player.has_shield():
		var shield := _player.arms.shield_node().duplicate() as Node3D
		(_figure.shield_mount if on_arm else _figure.back_mount).add_child(shield)
		shield.transform = Transform3D.IDENTITY
		shield.visible = true
	# Стойка со щитом закрывает героя целиком — здесь он держит щит опущенным.
	_figure.play(&"Sword_Idle" if _player.weapon else &"Idle")
