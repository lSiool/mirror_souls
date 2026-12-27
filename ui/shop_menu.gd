class_name ShopMenu
extends CanvasLayer
## Окно торговца (§8.3, §8.12) в той же кованой раме, что настройки. Две страницы: «Товары» и работа мастера —
## «Чертежи» у кузнеца, «Рецепты» у травницы (ShopData.craft); вторая есть, только если у него есть что делать.
## Слева товары списком, а чертежи — картинками, по три в ряд (BlueprintSheet); справа — что это, чего стоит и что
## нужно. Чертёж в сумке героя яркий; использованный остаётся у мастера тусклым; чего у героя нет — без имени.
## Правила — Shop, открывает Story.shop().
## Ввод: стрелки — строка или лист, «взаимодействие» — взять или сделать, Tab / RB — страница (влево и вправо
## тоже, если дальше листов нет), «пауза», «перекат» или Esc — уйти.

signal closed

enum Page { GOODS, WORKS }

const LIST := Rect2(228, 272, 660, 424)
const ABOUT := Rect2(930, 278, 440, 418)
## Листы чертежей: сетка и крупный лист справа. Сверху сетки — запас: дым над листом не режется краем.
const COLUMNS := 3
const CARD := Vector2(212, 212)
const CARD_TOP := 20
const BIG_SHEET := 286.0
const TAB_X := 548.0
const TAB_STEP := 262.0
const TAB_WIDTH := 240.0
const WARN := Color(0.88, 0.47, 0.42)

var shop: ShopData
## Что на открытой странице, по порядку строк: товары (Shop.offers) или работы (Shop.works).
var offers: Array[Dictionary] = []
var page := Page.GOODS
var is_open := false

var _root: Control
var _title: Label
var _tabs: Array[Button] = []
var _tab_line: TextureRect
var _tab_key: Label
## Значок мастера у второй вкладки: наковальня, ступка.
var _craft: TextureRect
var _scroll: ScrollContainer
var _list: VBoxContainer
var _about: VBoxContainer
var _purse: Label
var _hints: HBoxContainer
var _rows: Array[Button] = []
var _at := 0


func _ready() -> void:
	layer = 21
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	MenuKit.frame(_root)
	_title = MenuKit.label(_root, "", 46, Color(0.86, 0.82, 0.74))
	_title.position = Vector2(400, 88)
	_title.size = Vector2(800, 60)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tab_line = MenuKit.image(_root, "tabline", Vector2.ZERO, Vector2(230, 34))
	_tab_key = MenuKit.key_cap(_root, "")
	_tab_key.position = Vector2(TAB_X - 40.0, 215)
	for i in Page.size():
		_tabs.append(_tab(i))
	_craft = TextureRect.new()
	_craft.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_craft.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_craft.position.y = 212
	_craft.size = Vector2(34, 34)
	_root.add_child(_craft)
	_scroll = ScrollContainer.new()
	_scroll.position = LIST.position
	_scroll.size = LIST.size
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	_scroll.add_child(_list)
	_about = VBoxContainer.new()
	_about.position = ABOUT.position
	_about.size = ABOUT.size
	_about.add_theme_constant_override("separation", 10)
	_root.add_child(_about)
	_purse = MenuKit.frame_note(_root)
	_hints = MenuKit.frame_hints(_root)
	Events.input_hints_changed.connect(_refresh_hints)
	_root.hide()


func open(data: ShopData) -> void:
	shop = data
	is_open = true
	_title.text = shop.title
	_tabs[Page.WORKS].text = ShopData.CRAFTS[shop.craft].page
	_craft.texture = load("res://assets/ui/icons/craft_%s.svg" % shop.craft)
	_craft.position.x = _tabs[Page.WORKS].position.x + TAB_WIDTH * 0.5 - _tabs[Page.WORKS].get_minimum_size().x * 0.5 - 40.0
	for tab: CanvasItem in _tabs + [_tab_line, _tab_key, _craft]:
		tab.visible = has_works()
	show_page(Page.GOODS)
	_root.show()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_root.hide()
	closed.emit()


## Есть ли у торговца вторая страница.
func has_works() -> bool:
	return not shop.recipes.is_empty()


func show_page(to: Page) -> void:
	page = to
	_at = 0
	for i in _tabs.size():
		_tabs[i].add_theme_color_override("font_color", MenuKit.GOLD if i == page else MenuKit.DIM)
	_craft.modulate = MenuKit.GOLD if page == Page.WORKS else MenuKit.DIM
	_tab_line.position = Vector2(TAB_X + page * TAB_STEP + 5.0, 244.0)
	_scroll.scroll_vertical = 0
	_refresh()


## Взять товар или сделать по чертежу строку index (как нажатие на ней). true — вышло.
func buy(index: int) -> bool:
	if index < 0 or index >= offers.size():
		return false
	if not (Shop.make(offers[index]) if page == Page.WORKS else Shop.buy(shop, offers[index])):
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
		_move(COLUMNS if page == Page.WORKS else 1)
	elif event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"):
		_move(-COLUMNS if page == Page.WORKS else -1)
	elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		buy(_at)
	elif has_works() and _is_next(event):
		_turn_page()
	elif event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"):
		_aside(-1)
	elif event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"):
		_aside(1)
	else:
		return
	get_viewport().set_input_as_handled()


## Tab / RB — как раздел в настройках.
static func _is_next(event: InputEvent) -> bool:
	return (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB) \
		or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_RIGHT_SHOULDER)


func _turn_page() -> void:
	show_page(Page.WORKS if page == Page.GOODS else Page.GOODS)


## Вниз и вверх: по списку — по кругу, по листам — на ряд, пока он есть.
func _move(step: int) -> void:
	if offers.is_empty():
		return
	if page == Page.WORKS:
		if _at + step < 0 or (step > 0 and _at / COLUMNS == (offers.size() - 1) / COLUMNS):
			return
		_at = mini(_at + step, offers.size() - 1)
	else:
		_at = posmod(_at + step, offers.size())
	_mark()


## Влево и вправо: соседний лист, а с края — другая страница.
func _aside(step: int) -> void:
	if page == Page.WORKS and _at % COLUMNS + step in range(COLUMNS) and _at + step < offers.size():
		_at += step
		_mark()
	elif has_works() and (page == Page.GOODS or step < 0):
		_turn_page()


func _refresh() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	offers = Shop.works(shop) if page == Page.WORKS else Shop.offers(shop)
	_scroll.position.y = LIST.position.y - (CARD_TOP if page == Page.WORKS else 0)
	_scroll.size = Vector2(LIST.size.x, LIST.end.y - _scroll.position.y)
	_about.position.y = ABOUT.position.y - (10.0 if page == Page.WORKS else 0.0)
	_about.add_theme_constant_override("separation", 5 if page == Page.WORKS else 10)
	if page == Page.WORKS:
		_fill_sheets()
	else:
		_fill_goods()
	_at = clampi(_at, 0, maxi(offers.size() - 1, 0))
	_refresh_hints()
	_mark()


func _fill_goods() -> void:
	var section := -1
	for i in offers.size():
		# Разделы подписаны, только если их больше одного: на вкладке и так написано «Товары».
		if offers[i].kind != section and offers[i].kind != Shop.Kind.BUY:
			section = offers[i].kind
			MenuKit.label(_list, Shop.SECTION_NAMES[section], 19, MenuKit.EMBER)
		_rows.append(_row(i))
	if offers.is_empty():
		MenuKit.label(_list, "Прилавок пуст.", 24, MenuKit.DIM)


func _fill_sheets() -> void:
	var top := Control.new()
	top.custom_minimum_size.y = CARD_TOP - 2
	_list.add_child(top)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 0)
	_list.add_child(grid)
	for i in offers.size():
		_rows.append(_card(grid, i))


func _refresh_hints() -> void:
	if not is_open:
		return
	_tab_key.text = KeyBindings.menu_hint(&"next")
	var act: String = ShopData.CRAFTS[shop.craft].verb.to_lower() if page == Page.WORKS else "взять"
	var list := [[&"accept", act], [&"back", "уйти"]]
	if has_works():
		list.insert(1, [&"next", ShopData.CRAFTS[shop.craft].page.to_lower() if page == Page.GOODS else "товары"])
	MenuKit.hints(_hints, list)


func _mark() -> void:
	_purse.text = "Отзвуки: %s" % Hud._grouped(GameState.echoes)
	for i in _rows.size():
		if page == Page.WORKS:
			(_rows[i].get_node("Sheet") as BlueprintSheet).chosen = i == _at
		else:
			(_rows[i].get_node("Strip") as Control).visible = i == _at
		(_rows[i].find_child("Name", true, false) as Label).add_theme_color_override("font_color", _name_color(offers[i], i == _at))
	if not _rows.is_empty():
		_scroll.ensure_control_visible.call_deferred(_rows[_at])
	for child in _about.get_children():
		_about.remove_child(child)
		child.queue_free()
	if not offers.is_empty():
		_tell(offers[_at])


## Ярче то, что можно взять или сделать: у чертежей — те, что в сумке героя.
static func _name_color(offer: Dictionary, lit: bool) -> Color:
	if offer.has("state"):
		if offer.state != Shop.State.READY:
			return MenuKit.INK.darkened(0.25) if lit else MenuKit.DIM.darkened(0.25)
		return MenuKit.LIT if lit else MenuKit.GOLD
	if offer.locked != "":
		return MenuKit.DIM
	return MenuKit.LIT if lit else MenuKit.INK


## Нажимается и наводится мышью — и строка, и лист.
func _pressable(parent: Control, index: int, least: Vector2) -> Button:
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = least
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	parent.add_child(button)
	button.pressed.connect(buy.bind(index))
	button.mouse_entered.connect(func() -> void:
		_at = index
		_mark())
	return button


func _card(grid: GridContainer, index: int) -> Button:
	var offer := offers[index]
	var card := _pressable(grid, index, CARD)
	var sheet := BlueprintSheet.new()
	sheet.name = "Sheet"
	sheet.size = CARD - Vector2(0, 36)
	card.add_child(sheet)
	sheet.setup(offer.recipe, offer.state)
	var title := MenuKit.label(card, offer.title if offer.state != Shop.State.MISSING else "неизвестный", 21, MenuKit.INK)
	title.name = "Name"
	title.position = Vector2(0, CARD.y - 32)
	title.size = Vector2(CARD.x, 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return card


func _row(index: int) -> Button:
	var offer := offers[index]
	var row := _pressable(_list, index, Vector2(0, 50))
	var strip := MenuKit.strip(row)
	strip.name = "Strip"
	strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line := HBoxContainer.new()
	line.name = "Line"
	line.add_theme_constant_override("separation", 14)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 0)
	line.offset_left = 18
	line.offset_right = -24
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(38, 38)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(icon)
	icon.texture = ItemCatalog.icon(offer.item)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var title := MenuKit.label(line, "%s%s" % [offer.title, " ×%d" % offer.count if offer.count > 1 else ""], 27, MenuKit.INK)
	title.name = "Name"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var price := MenuKit.label(line, Hud._grouped(offer.price), 25, MenuKit.DIM if offer.locked != "" else MenuKit.GOLD)
	price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return row


## Справа: что это, что нужно и почему нельзя.
func _tell(offer: Dictionary) -> void:
	if offer.get("state", Shop.State.MISSING) != Shop.State.MISSING:
		var sheet := BlueprintSheet.new()
		sheet.custom_minimum_size = Vector2(ABOUT.size.x, BIG_SHEET)
		_about.add_child(sheet)
		sheet.setup(offer.recipe, offer.state)
	_line(offer.title, 30, MenuKit.GOLD)
	if offer.note != "":
		_line(offer.note, 23, MenuKit.INK)
	var words: Dictionary = ShopData.CRAFTS[shop.craft]
	match offer.get("state", -1):
		Shop.State.MISSING:
			_line(offer.locked, 23, MenuKit.DIM)
		Shop.State.USED:
			_line("%s. Лист остался у мастера." % words.done, 23, MenuKit.EMBER)
		Shop.State.READY:
			var recipe: RecipeData = offer.recipe
			if recipe.price > 0:
				_line("%s за %s отзвуков%s." % [words.verb, Hud._grouped(recipe.price), ", один раз" if recipe.once else ""], 23, MenuKit.INK)
			else:
				_line("За работу уже заплачено.", 23, MenuKit.INK)
			for material: StringName in recipe.materials:
				var need := int(recipe.materials[material])
				var have := GameState.item_count(material)
				_line("%s: %d из %d" % [ItemCatalog.display_name(material), have, need], 23, MenuKit.INK if have >= need else WARN)
			if offer.locked != "":
				_line("Нельзя: %s." % offer.locked, 23, WARN)
		_:
			_line("У тебя: %d" % GameState.item_count(offer.item), 23, MenuKit.DIM)
			if offer.locked != "":
				_line("Нельзя: %s." % offer.locked, 23, WARN)


func _line(text: String, size: int, color: Color) -> void:
	var made := MenuKit.label(_about, text, size, color)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.custom_minimum_size.x = ABOUT.size.x


func _tab(index: int) -> Button:
	var tab := Button.new()
	tab.text = "Товары"
	tab.flat = true
	tab.focus_mode = Control.FOCUS_NONE
	tab.position = Vector2(TAB_X + index * TAB_STEP, 206)
	tab.size = Vector2(TAB_WIDTH, 46)
	tab.add_theme_font_override("font", MenuKit.font())
	tab.add_theme_font_size_override("font_size", 26)
	tab.add_theme_color_override("font_hover_color", MenuKit.LIT)
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		tab.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	tab.pressed.connect(show_page.bind(index))
	_root.add_child(tab)
	return tab
