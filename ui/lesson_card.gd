class_name LessonCard
extends PanelContainer
## Плашка обучения (§8.12): клавиша и что она делает. Одна на HUD — у лестницы висит над ней, про вещи — внизу экрана;
## такая же — в паузе и «Снаряжении». Клавиши в тексте — в фигурных скобках: {move_up}, {pause}, {accept}; подпись
## берётся из раскладки игрока. Подсказки выключены в настройках — плашки нет.

const FADE := 0.22
const POLL := 0.1
## С какого расстояния видно подсказку у лестницы, м, и на сколько надо подняться, чтобы урок прошёл.
const LADDER_NEAR := 2.6
const LADDER_CLIMB := 1.5
const LADDER_ABOVE := 2.35
const BOTTOM := 268.0

var text := ""
var _row: HBoxContainer
var _player: Player
var _over := Vector3.INF
var _poll := 0.0
var _climbing := false
var _climb_from := 0.0
var _worn_some := false
var _want := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.025, 0.022, 0.025, 0.86)
	plate.border_color = MenuKit.EMBER
	plate.border_width_top = 1
	plate.border_width_bottom = 1
	plate.content_margin_left = 22
	plate.content_margin_right = 22
	plate.content_margin_top = 9
	plate.content_margin_bottom = 10
	plate.shadow_color = Color(0.9, 0.4, 0.12, 0.10)
	plate.shadow_size = 14
	add_theme_stylebox_override("panel", plate)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 9)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)


func _ready() -> void:
	Events.input_hints_changed.connect(func() -> void: _fill())


## Плашка HUD: сама следит за героем и решает, что показать.
func follow(player: Player) -> void:
	_player = player
	modulate.a = 0.0
	visible = false


## Показать текст с клавишами. Пусто — убрать.
func say(to: String) -> void:
	if to == text:
		return
	text = to
	_fill()


func _fill() -> void:
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	var size := Settings.text_size(24)
	for part in text.replace("{", "\n{").replace("}", "}\n").split("\n", false):
		if part.begins_with("{"):
			var cap := MenuKit.key_cap(_row, key_name(part.trim_prefix("{").trim_suffix("}")))
			cap.add_theme_font_size_override("font_size", size)
			cap.add_theme_color_override("font_color", MenuKit.LIT)
		elif part.strip_edges() != "":
			MenuKit.label(_row, part.strip_edges(), size, MenuKit.LIT).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset_size()


static func key_name(token: String) -> String:
	if KeyBindings.MENU_HINTS.has(StringName(token)):
		return KeyBindings.menu_hint(StringName(token))
	if token == "pause":
		return "Start" if KeyBindings.pad else "Esc"
	return KeyBindings.hint(StringName(token))


func _process(delta: float) -> void:
	if _player == null:
		return
	_poll -= delta
	if _poll <= 0.0:
		_poll = POLL
		_look()
	var to := 1.0 if _want else 0.0
	modulate.a = move_toward(modulate.a, to, delta / FADE)
	visible = modulate.a > 0.0
	if visible:
		_place()


## Что сейчас показать: лестница важнее — она перед глазами.
func _look() -> void:
	_over = Vector3.INF
	var now := _ladder_text()
	if now == "":
		now = _wear_text()
	_want = now != "" and Settings.value(&"hints") and not (_player.in_menu or _player.frozen or _player.is_dead() or Story.busy
			or (ItemPopup.current != null and ItemPopup.current.visible))
	if now != "":
		say(now)


func _place() -> void:
	var area := get_parent_area_size()
	var at := Vector2((area.x - size.x) * 0.5, area.y - BOTTOM)
	if _over != Vector3.INF:
		var camera := _player.get_viewport().get_camera_3d()
		if camera:
			var scale_to := area / Vector2(_player.get_viewport().get_visible_rect().size)
			at = camera.unproject_position(_over) * scale_to - Vector2(size.x * 0.5, size.y)
	position = at.clamp(Vector2(24, 120), area - size - Vector2(24, 150)).round()


# ---------------------------------------------------------------- Уроки

func _wear_text() -> String:
	if not Lessons.wearing():
		_worn_some = false
		return ""
	var left := Lessons.to_wear()
	var origin := HeroOrigin.by_id(GameState.hero_origin)
	_worn_some = _worn_some or (origin != null and left.size() < origin.gear().size())
	# Надел всё — или хоть что-то и вышел из меню: понял, как это делается.
	if left.is_empty() or (_worn_some and not _player.in_menu):
		Lessons.learn(Lessons.WEAR)
		return ""
	return "{pause} Меню — «Снаряжение»: надень вещи"


func _ladder_text() -> String:
	if Lessons.known(Lessons.LADDER):
		return ""
	var feet := _player.global_position
	if _player.state == Player.State.LADDER:
		if not _climbing:
			_climbing = true
			_climb_from = feet.y
		if absf(feet.y - _climb_from) > LADDER_CLIMB:
			Lessons.learn(Lessons.LADDER)
			return ""
		_over = feet + Vector3.UP * LADDER_ABOVE
		return "{move_up} {move_down} лезть   {jump} спрыгнуть"
	_climbing = false
	var best: Ladder
	for node in _player.get_tree().get_nodes_in_group(&"ladder"):
		var ladder := node as Ladder
		if ladder == null or not ladder.is_visible_in_tree() or absf(ladder.global_position.x - feet.x) > LADDER_NEAR:
			continue
		if feet.y < ladder.global_position.y - 0.6 or feet.y > ladder.top_y() + 0.6:
			continue
		if best == null or absf(ladder.global_position.x - feet.x) < absf(best.global_position.x - feet.x):
			best = ladder
	if best == null:
		return ""
	_over = Vector3(best.global_position.x, feet.y + LADDER_ABOVE, 0.0)
	if feet.y > best.top_y() - 0.6:
		return "{move_down} спуститься по лестнице"
	return "Держи {move_up} — лезть вверх" if _player.ladder == best else "Лестница: подойди и держи {move_up}"


# ---------------------------------------------------------------- Подсветка в меню

## Тёплая рамка, которая дышит: «нажми сюда».
static func glow(control: Control, on: bool) -> void:
	var old := control.get_node_or_null(^"LessonGlow") as Panel
	if old:
		if not on:
			control.remove_child(old)
			old.queue_free()
		return
	if not on:
		return
	var rim := Panel.new()
	rim.name = &"LessonGlow"
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, -3)
	var look := StyleBoxFlat.new()
	look.draw_center = false
	look.border_color = MenuKit.STRIP_LINE
	look.set_border_width_all(2)
	look.set_corner_radius_all(4)
	look.shadow_color = Color(1.0, 0.5, 0.18, 0.35)
	look.shadow_size = 9
	rim.add_theme_stylebox_override("panel", look)
	control.add_child(rim)
	var tween := rim.create_tween().set_loops()
	tween.tween_property(rim, "modulate:a", 0.35, 0.7).set_trans(Tween.TRANS_SINE)
	tween.tween_property(rim, "modulate:a", 1.0, 0.7).set_trans(Tween.TRANS_SINE)
