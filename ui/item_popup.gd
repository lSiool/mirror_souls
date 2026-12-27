class_name ItemPopup
extends Control
## Окно находки (§8.12): витая рамка с эмблемой, значок, название, сколько, «[E] ОК».
## Героя не останавливает: закрывается взаимодействием или само через SHOW_TIME. Несколько находок
## подряд — по очереди, одинаковые — одним окном «×5». Нажатие, закрывшее окно, ничего не подбирает (Player._try_interact).
## Каждая находка видна (автор, 2026-12-27): в разговоре и лавке окно ждёт их конца, в меню время не идёт.

const SHOW_TIME := 5.0
const FADE_TIME := 0.18
const FRAME := preload("res://assets/ui/hud/popup_frame.svg")
const FRAME_SIZE := Vector2(900, 220)

## Окно на экране: Player спрашивает его, чьё нажатие «взаимодействие».
static var current: ItemPopup

## Тесты выключают перехват нажатия, чтобы окно не съедало их «взаимодействие».
var blocks_interact := true
## Кто подбирает: в меню окно не закрывается (ставит Hud).
var player: Player
## Находки по очереди: {id, title, icons, count, note, frame}. note — строка под названием, frame — кадр находки.
var queue: Array[Dictionary] = []
var shown: StringName
var _entry := {}
var _left := 0.0
var _closed_at := -1
## Кадр, когда показана находка (или закрылось меню): нажатие, которым её подобрали, окно не закрывает.
var _shown_at := -1
var _icon: TextureRect
var _name: Label
var _count: Label
var _note: Label
var _ok: Label
## Значки остальных вещей, когда в окне их несколько.
var _more: Array[TextureRect] = []


## Это нажатие «взаимодействия» закрыло окно (или закроет): герою его не отдавать.
static func takes_interact() -> bool:
	if current == null or not current.blocks_interact:
		return false
	return current.visible or Engine.get_physics_frames() - current._closed_at <= 1


func _ready() -> void:
	current = self
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var frame := TextureRect.new()
	frame.texture = FRAME
	frame.anchor_left = 0.5
	frame.anchor_right = 0.5
	frame.anchor_top = 0.3
	frame.anchor_bottom = 0.3
	frame.offset_left = -FRAME_SIZE.x * 0.5
	frame.offset_right = FRAME_SIZE.x * 0.5
	frame.offset_top = -FRAME_SIZE.y * 0.5
	frame.offset_bottom = FRAME_SIZE.y * 0.5
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	var row := HBoxContainer.new()
	row.position = Vector2(0, 64)
	row.size = Vector2(FRAME_SIZE.x, 92)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(row)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(72, 72)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_icon)
	_name = Label.new()
	_name.add_theme_font_size_override("font_size", 36)
	_name.add_theme_color_override("font_color", Color(0.93, 0.9, 0.86))
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", -4)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	text.add_child(_name)
	_note = Label.new()
	_note.add_theme_font_size_override("font_size", 20)
	_note.add_theme_color_override("font_color", Color(0.73, 0.69, 0.65))
	text.add_child(_note)
	_count = Label.new()
	_count.custom_minimum_size.x = 60
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.add_theme_font_size_override("font_size", 28)
	_count.add_theme_color_override("font_color", Color(0.73, 0.69, 0.65))
	row.add_child(_count)
	var ok := Label.new()
	_ok = ok
	ok.text = "[E]  ОК"
	ok.position = Vector2(0, 222)
	ok.size = Vector2(FRAME_SIZE.x, 30)
	ok.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ok.add_theme_font_size_override("font_size", 21)
	ok.add_theme_color_override("font_color", Color(0.89, 0.88, 0.85))
	frame.add_child(ok)


## Несколько вещей сразу — одно окно: значки в ряд и общее название.
func show_pack(title: String, ids: Array[StringName]) -> void:
	if ids.size() == 1:
		show_item(ids[0], GameState.item_count(ids[0]))
	elif not ids.is_empty():
		_put({"id": StringName("pack_%s" % title), "title": title, "icons": ids, "count": 1, "note": ""})


## Находка: в очередь; окно показывает по одной. Неизвестное интерфейсу (флаги) не показываем.
func show_item(id: StringName, count := 1) -> void:
	if not _known(id):
		return
	_put({"id": id, "title": ItemCatalog.display_name(id), "icons": [id], "count": count, "note": _where(id)})


## Отзвуки из находки: вместе с вещью — строкой под ней, одни — своим окном.
func show_echoes(amount: int) -> void:
	var line := "Отзвуки +%d" % amount
	var together: Array[Dictionary] = [_entry]
	together.append_array(queue)
	for entry in together:
		if entry.get("frame", -1) == Engine.get_physics_frames():
			entry.note = line if entry.note == "" else "%s · %s" % [entry.note, line]
			_fill()
			return
	_put({"id": &"echoes", "title": "Отзвуки", "icons": [&"echoes"], "count": amount, "note": "", "plus": true})


## Оружие взято не всегда в руку (GameState.take_weapon): окно говорит, где оно.
func _where(id: StringName) -> String:
	if GameState.WEAPONS.has(id):
		return "в руке" if GameState.weapon_id == id else "в сумке"
	if GameState.BOWS.has(id):
		return "за спиной" if GameState.bow_id == id else "в сумке"
	return ""


func _known(id: StringName) -> bool:
	return ItemCatalog.ITEMS.has(id) or Facet.by_id(id) != null \
		or ResourceLoader.exists("res://data/weapons/%s.tres" % id)


func _put(entry: Dictionary) -> void:
	entry.frame = Engine.get_physics_frames()
	# То же самое ещё раз, пока окно не закрыли, — прибавить, а не показывать снова.
	if _entry.get("id", &"") == entry.id:
		_entry.count += entry.count
		_left = SHOW_TIME
		_fill()
		return
	for waiting in queue:
		if waiting.id == entry.id:
			waiting.count += entry.count
			return
	queue.append(entry)
	if shown == &"" and not Story.busy:
		_next()


func _next() -> void:
	if queue.is_empty():
		visible = false
		shown = &""
		_entry = {}
		return
	_entry = queue.pop_front()
	shown = _entry.id
	_fill()
	_left = SHOW_TIME
	_shown_at = Engine.get_physics_frames()
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, FADE_TIME)


func _fill() -> void:
	for old in _more:
		old.queue_free()
	_more.clear()
	if _entry.is_empty():
		return
	var icons: Array = _entry.icons
	_icon.texture = ItemCatalog.icon(icons[0])
	for i in range(1, icons.size()):
		var next := _icon.duplicate() as TextureRect
		next.texture = ItemCatalog.icon(icons[i])
		_icon.get_parent().add_child(next)
		_icon.get_parent().move_child(next, _icon.get_index() + i)
		_more.append(next)
	_name.text = _entry.title
	_note.text = _entry.note
	_note.visible = _entry.note != ""
	var plus: bool = _entry.get("plus", false)
	_count.text = "+%d" % _entry.count if plus else "×%d" % _entry.count if _entry.count > 1 else ""
	_count.visible = _count.text != ""
	_ok.text = "[%s]  ОК" % KeyBindings.hint(&"interact")


## Закрыть показанную находку; в очереди есть ещё — показать следующую.
func dismiss() -> void:
	if not visible:
		return
	_closed_at = Engine.get_physics_frames()
	_next()


func _physics_process(delta: float) -> void:
	# Разговор, сцена или лавка: их кнопки — не наши, окно уходит и вернётся после.
	if Story.busy:
		visible = false
		_shown_at = Engine.get_physics_frames()
		return
	if shown == &"":
		if not queue.is_empty():
			_next()
		return
	visible = true
	if player != null and (player.in_menu or player.frozen):
		_shown_at = Engine.get_physics_frames()
		return
	_left -= delta
	var pressed := Input.is_action_just_pressed("interact") and Engine.get_physics_frames() > _shown_at + 1
	if _left <= 0.0 or (blocks_interact and pressed):
		dismiss()
