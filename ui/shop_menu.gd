class_name ShopMenu
extends CanvasLayer
## Окно лавки (§8.3, §8.12): список по разделам (товары, ковка, упущенное), справа — что это и
## сколько у героя, внизу — отзвуки. Оформление — как меню осколка. Открывает Story.shop().
## Ввод: вверх / вниз — строка, «взаимодействие» или Enter — купить, «пауза», «перекат» или Esc — уйти.

signal closed

const TEXT := Color(0.93, 0.94, 0.95)
const MUTED := Color(0.6, 0.63, 0.67)
const ACCENT := Color(0.72, 0.86, 1.0)
const BRONZE := Color(0.79, 0.73, 0.61)
const WARN := Color(0.88, 0.47, 0.42)
const VEIL := Color(0.02, 0.025, 0.035, 0.78)
const PANEL := Color(0.05, 0.055, 0.07, 0.94)
const EDGE := Color(0.42, 0.36, 0.28)

var shop: ShopData
## Предложения на экране, по порядку строк.
var offers: Array[Dictionary] = []
var is_open := false

var _root: Control
var _title: Label
var _list: VBoxContainer
var _note: Label
var _purse: Label
var _rows: Array[Button] = []
var _at := 0


func _ready() -> void:
	layer = 21
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var veil := ColorRect.new()
	veil.color = VEIL
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(veil)
	var frame := PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	frame.grow_horizontal = Control.GROW_DIRECTION_BOTH
	frame.grow_vertical = Control.GROW_DIRECTION_BOTH
	frame.custom_minimum_size = Vector2(980, 560)
	frame.add_theme_stylebox_override("panel", _box(PANEL, EDGE, 22))
	_root.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	frame.add_child(column)
	_title = _label("", 30, BRONZE)
	column.add_child(_title)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 24)
	column.add_child(split)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	_note = _label("", 20, TEXT)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(340, 0)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	split.add_child(_note)
	var foot := HBoxContainer.new()
	column.add_child(foot)
	_purse = _label("", 22, ACCENT)
	_purse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_purse)
	foot.add_child(_label("Взаимодействие — взять · Перекат — уйти", 18, MUTED))
	_root.hide()


func open(data: ShopData) -> void:
	shop = data
	is_open = true
	_at = 0
	_title.text = shop.title
	_refresh()
	_root.show()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_root.hide()
	closed.emit()


## Купить строку index (как нажатие на ней). true — куплено.
func buy(index: int) -> bool:
	if index < 0 or index >= offers.size() or not Shop.buy(shop, offers[index]):
		return false
	Sfx.play_ui(&"glass_glint", -12.0)
	_at = index
	_refresh()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("roll") or event.is_action_pressed("ui_cancel"):
		close()
	elif event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"):
		_move(1)
	elif event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"):
		_move(-1)
	elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		buy(_at)
	else:
		return
	get_viewport().set_input_as_handled()


func _move(step: int) -> void:
	if offers.is_empty():
		return
	_at = posmod(_at + step, offers.size())
	_mark()


func _refresh() -> void:
	for child in _list.get_children():
		child.queue_free()
	_rows.clear()
	offers = Shop.offers(shop)
	var section := -1
	for i in offers.size():
		var offer := offers[i]
		if offer.kind != section:
			section = offer.kind
			_list.add_child(_label(Shop.SECTION_NAMES[section], 18, MUTED))
		var row := Button.new()
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.focus_mode = Control.FOCUS_NONE
		row.custom_minimum_size.y = 40
		var count := " ×%d" % offer.count if offer.count > 1 else ""
		row.text = "%s%s — %d" % [offer.title, count, offer.price]
		row.icon = ItemCatalog.icon(offer.item)
		row.expand_icon = true
		row.add_theme_constant_override("icon_max_width", 30)
		row.add_theme_font_size_override("font_size", 22)
		row.add_theme_color_override("font_color", TEXT if offer.locked == "" else MUTED)
		row.add_theme_stylebox_override("normal", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 8))
		row.add_theme_stylebox_override("hover", _box(Color(0.12, 0.13, 0.16, 0.9), EDGE, 8))
		row.pressed.connect(buy.bind(i))
		row.mouse_entered.connect(func() -> void:
			_at = i
			_mark())
		_list.add_child(row)
		_rows.append(row)
	if offers.is_empty():
		_list.add_child(_label("Прилавок пуст.", 22, MUTED))
	_at = clampi(_at, 0, maxi(offers.size() - 1, 0))
	_mark()


func _mark() -> void:
	_purse.text = "Отзвуки: %d" % GameState.echoes
	for i in _rows.size():
		var lit := i == _at
		_rows[i].add_theme_stylebox_override("normal",
			_box(Color(0.14, 0.15, 0.19, 0.95) if lit else Color(0, 0, 0, 0), BRONZE if lit else Color(0, 0, 0, 0), 8))
	if offers.is_empty():
		_note.text = ""
		return
	var offer := offers[_at]
	var have := GameState.item_count(offer.item)
	var lines := PackedStringArray([offer.title, "", offer.note, "", "У тебя: %d" % have])
	if offer.locked != "":
		lines.append("Нельзя: %s." % offer.locked)
	_note.text = "\n".join(lines)
	_note.add_theme_color_override("font_color", TEXT if offer.locked == "" else MUTED)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _box(fill: Color, edge: Color, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_content_margin_all(margin)
	return style
