class_name ItemPopup
extends Control
## Окно находки (§8.12): тёмная полоса между двумя коваными линиями, вещь в углях на блюдце, название, сколько, «E ОК».
## Героя не останавливает: закрывается взаимодействием или само через SHOW_TIME, и то и другое — плавно (автор,
## 2027-01-02). Несколько находок подряд — по очереди, одинаковые — одним окном «×5». Нажатие, закрывшее окно, ничего
## не подбирает (Player._try_interact); пока окно гаснет, кнопка снова у героя.
## Каждая находка видна (автор, 2026-12-27): в разговоре и лавке окно ждёт их конца, в меню время не идёт.

const SHOW_TIME := 5.0
const FADE_IN := 0.18
## Гаснет само — медленно, по кнопке — быстрее.
const FADE_OUT := 0.7
const FADE_OUT_KEY := 0.3
const AREA := Rect2(320, 190, 960, 158)
const THING := 118.0

## Окно на экране: Player спрашивает его, чьё нажатие «взаимодействие».
static var current: ItemPopup

## Тесты выключают перехват нажатия, чтобы окно не съедало их «взаимодействие».
var blocks_interact := true
## Кто подбирает: в меню окно не закрывается (ставит Hud).
var player: Player
## Находки по очереди: {id, title, icons, count, note, frame}. note — строка под названием, frame — кадр находки.
var queue: Array[Dictionary] = []
## Что показано; пусто — закрыто (на экране может ещё гаснуть).
var shown: StringName
var _entry := {}
## Насколько окно видно, 0…1, и за сколько гаснет.
var _seen := 0.0
var _fade_out := FADE_OUT
var _left := 0.0
var _closed_at := -1
## Кадр, когда показана находка (или закрылось меню): нажатие, которым её подобрали, окно не закрывает.
var _shown_at := -1
## Вещи находки: обычно одна, у связки — несколько.
var _things: HBoxContainer
var _name: Label
var _count: Label
var _note: Label
var _ok: Label


## Это нажатие «взаимодействия» закрыло окно (или закроет): герою его не отдавать.
static func takes_interact() -> bool:
	if current == null or not current.blocks_interact:
		return false
	var open := current.visible and current.shown != &"" and not Story.busy
	return open or Engine.get_physics_frames() - current._closed_at <= 1


func _ready() -> void:
	current = self
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	MenuKit.plank(self, AREA, 0.9)
	var row := HBoxContainer.new()
	row.position = AREA.position + Vector2(0, 14)
	row.size = Vector2(AREA.size.x, AREA.size.y - 28.0)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_things = HBoxContainer.new()
	_things.add_theme_constant_override("separation", 4)
	_things.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_things)
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", -4)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	_name = MenuKit.label(text, "", 36, MenuKit.LIT)
	_note = MenuKit.label(text, "", 21, MenuKit.INK)
	_count = MenuKit.label(row, "", 30, MenuKit.GOLD)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var keys := HBoxContainer.new()
	keys.position = Vector2(AREA.position.x, AREA.end.y + 34.0)
	keys.size = Vector2(AREA.size.x, 30)
	keys.alignment = BoxContainer.ALIGNMENT_CENTER
	keys.add_theme_constant_override("separation", 8)
	keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(keys)
	_ok = MenuKit.key_cap(keys, "")
	MenuKit.label(keys, "ОК", 21, MenuKit.INK)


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
	_entry = queue.pop_front()
	shown = _entry.id
	_fill()
	_left = SHOW_TIME
	_shown_at = Engine.get_physics_frames()
	visible = true


## Проявить или погасить: видно, пока есть что показать и не идёт разговор (лавка, сцена).
func _process(delta: float) -> void:
	var wanted := shown != &"" and not Story.busy
	_seen = move_toward(_seen, 1.0 if wanted else 0.0, delta / (FADE_IN if wanted else _fade_out))
	_show_as_seen()


func _show_as_seen() -> void:
	visible = _seen > 0.0
	modulate.a = smoothstep(0.0, 1.0, _seen)


func _fill() -> void:
	for old in _things.get_children():
		_things.remove_child(old)
		old.queue_free()
	if _entry.is_empty():
		return
	for id: StringName in _entry.icons:
		var cell := ItemCell.new(THING)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.focus_mode = Control.FOCUS_NONE
		_things.add_child(cell)
		cell.put(ItemCatalog.icon(id))
		CellGlow.light(cell, CellGlow.Look.EMBERS, CellGlow.Shape.CELL)
	_name.text = _entry.title
	_note.text = _entry.note
	_note.visible = _entry.note != ""
	var plus: bool = _entry.get("plus", false)
	_count.text = "+%d" % _entry.count if plus else "×%d" % _entry.count if _entry.count > 1 else ""
	_count.visible = _count.text != ""
	_ok.text = KeyBindings.hint(&"interact")


## Закрыть показанную находку: окно гаснет, следующая из очереди — когда погаснет.
func _leave(time: float) -> void:
	_closed_at = Engine.get_physics_frames()
	_fade_out = time
	shown = &""
	_entry = {}


## Убрать сразу, без затухания (тесты и снимки); в очереди есть ещё — показать следующую.
func dismiss() -> void:
	if not visible:
		return
	_leave(FADE_OUT)
	_seen = 0.0
	_show_as_seen()
	if not queue.is_empty() and not Story.busy:
		_next()


func _physics_process(delta: float) -> void:
	# Разговор, сцена или лавка: их кнопки — не наши, окно уходит и вернётся после.
	if Story.busy:
		_fade_out = FADE_OUT_KEY
		_shown_at = Engine.get_physics_frames()
		return
	if shown == &"":
		if not queue.is_empty() and not visible:
			_next()
		return
	if player != null and (player.in_menu or player.frozen):
		_shown_at = Engine.get_physics_frames()
		return
	_left -= delta
	var pressed := Input.is_action_just_pressed("interact") and Engine.get_physics_frames() > _shown_at + 1
	if _left <= 0.0:
		_leave(FADE_OUT)
	elif blocks_interact and pressed:
		_leave(FADE_OUT_KEY)
