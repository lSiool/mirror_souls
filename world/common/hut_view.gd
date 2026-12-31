class_name HutView
extends Interactable
## «Рассмотреть хижину» (§8.3, автор, 2026-12-31): камера подходит вплотную, герой растворяется, интерфейс прячется —
## остаётся маленькая подсказка, как отойти. Взгляд водят «влево»/«вправо»; отпустил — он сам останавливается на ближайшей
## вещи (HutThing). Задержал взгляд — у вещи плавно проступает кнопка: по ней мимоходом говорит хозяин или думает герой.
## Мир не стоит, хозяин занят своим делом; ударили — просмотр кончается.
## Действие побочное (aside): рядом с хозяином до него листают той же подсказкой, в стороне от него оно одно.

## Во сколько раз ближе обычного камера и ещё ближе — пока звучит фраза.
const ZOOM := 0.35
const LEAN := 0.29
const APPROACH := 1.1
const RETREAT := 0.7
const FADE := 0.45
## Скорость взгляда, м/с; ближе MAGNET к вещи он к ней доводится сам; ближе NEAR — смотрит на неё.
const GAZE_SPEED := 2.6
const MAGNET := 0.75
const NEAR := 0.45
## Сколько смотреть на вещь, чтобы проступила кнопка, и за сколько она проступает.
const DWELL := 1.3
const APPEAR := 0.7
## Обычно всё ближе 10 м размыто (передний план); вблизи хижина оказалась бы в этом размытии.
const SHARP_FROM := 1.0
const HINT_SIZE := 15

## Полоса перед хижиной, где видна подсказка: ширина, м; середина — сам узел.
@export var zone_width := 7.0
## Докуда ходит взгляд влево и вправо от узла и где он сначала, м.
@export var gaze := Vector2(-3.0, 3.0)
@export var gaze_from := 0.0
@export var gaze_height := 1.5
## Хозяин (Npc): его слова звучат, пока он здесь.
@export var master: NodePath

var is_open := false
## Вещь, на которую сейчас смотрят, и сколько уже.
var thing: HutThing
var dwell := 0.0
var talking := false
## Куда смотрит (x в мире).
var at := 0.0

var _hero: Player
var _rig: CameraRig
var _near := 0.0
var _faded: Array[Array] = []
var _tween: Tween
var _layer: CanvasLayer
var _button: HBoxContainer
var _button_key: Label
var _button_text: Label
var _hint: HBoxContainer
var _pan_hint: HBoxContainer


func _ready() -> void:
	super()
	aside = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(zone_width, 2.4, 3.0)
	shape.shape = box
	shape.position.y = 1.2
	add_child(shape)
	set_process(false)
	tree_exiting.connect(func() -> void: close(true))


func things() -> Array[HutThing]:
	var found: Array[HutThing] = []
	for child in get_children():
		if child is HutThing:
			found.append(child)
	return found


func interact(by: Player) -> void:
	_rig = get_tree().get_first_node_in_group(&"camera_rig") as CameraRig
	if is_open or _rig == null or not Story.can_talk():
		return
	_hero = by
	is_open = true
	Story.begin_view(self)
	at = global_position.x + gaze_from
	thing = null
	dwell = 0.0
	_rig.hold(_aim(), APPROACH)
	_rig.zoom(ZOOM, APPROACH)
	_fade_hero(true)
	_build_ui()
	set_process(true)


## Отойти: камера и герой возвращаются. at_once — комнату выгружают или героя ударили: без плавности.
func close(at_once := false) -> void:
	if not is_open:
		return
	is_open = false
	set_process(false)
	if talking:
		Story.stop_talk()
	_fade_hero(false, 0.0 if at_once else FADE)
	_rig.release_hold(0.0 if at_once else RETREAT)
	_rig.zoom(1.0, 0.0 if at_once else RETREAT)
	var layer := _layer
	if at_once:
		layer.queue_free()
	else:
		var tween := layer.create_tween()
		for part: Control in layer.get_children():
			tween.parallel().tween_property(part, "modulate:a", 0.0, 0.25)
		tween.tween_callback(layer.queue_free)
	Story.end_view(at_once)


func _process(delta: float) -> void:
	if _hero == null or _hero.is_dead():
		close(true)
		return
	if talking:
		_show_button(delta)
		return
	var push := Input.get_axis("move_left", "move_right")
	var close_to := _closest()
	if push != 0.0:
		at = clampf(at + push * GAZE_SPEED * delta, global_position.x + gaze.x, global_position.x + gaze.y)
		_fade_part(_pan_hint, false)
	elif close_to and absf(close_to.global_position.x - at) < MAGNET:
		at = lerpf(at, close_to.global_position.x, 1.0 - exp(-3.0 * delta))
	var now := close_to if close_to and absf(close_to.global_position.x - at) < NEAR else null
	if now != thing:
		thing = now
		dwell = 0.0
	elif thing and push == 0.0:
		dwell += delta
	_rig.move_hold(_aim())
	_show_button(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or talking:
		return
	if event.is_action_pressed("roll") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("interact") and offers():
		get_viewport().set_input_as_handled()
		_speak()


## Кнопка у вещи уже проступила.
func offers() -> bool:
	return thing != null and dwell >= DWELL and not talking


func master_here() -> bool:
	var who := get_node_or_null(master) as Npc
	return who != null and not who.gone and (who.model == null or who.model.state != NpcModel.State.HOME)


func _speak() -> void:
	var told := thing
	var line := told.line(master_here())
	talking = true
	_rig.hold(_aim(), 0.8)
	_rig.zoom(LEAN, 0.8)
	var heard: bool
	if line.get("by", "") == "master":
		heard = await Story.tell(get_node(master) as Npc, line.text)
	else:
		heard = await Story.think(line.text)
	talking = false
	if heard and told.noticed_flag != &"":
		GameState.set_flag(told.noticed_flag)
	if is_open:
		dwell = 0.0
		_rig.zoom(ZOOM, 0.8)


## Ближайшая к взгляду вещь, о которой сейчас есть что сказать.
func _closest() -> HutThing:
	var best: HutThing = null
	var here := master_here()
	for one in things():
		if one.line(here).is_empty():
			continue
		if best == null or absf(one.global_position.x - at) < absf(best.global_position.x - at):
			best = one
	return best


## Точка, которую держит камера: по высоте взгляд чуть тянется к вещи.
func _aim() -> Vector3:
	var height := global_position.y + gaze_height
	if thing:
		height = lerpf(height, thing.gaze_height(_rig.pitch_deg), 0.9 if talking else 0.6)
	return Vector3(at, height, 0.0)


# --- Герой -------------------------------------------------------------------

## Герой закрывал бы хижину: растворяется, а потом проступает. Заодно отходит ближнее размытие.
func _fade_hero(out: bool, time := FADE) -> void:
	if _tween:
		_tween.kill()
	if out:
		_faded.clear()
		for part: GeometryInstance3D in _hero.visual.find_children("*", "GeometryInstance3D", true, false):
			if part.transparency < 1.0:
				_faded.append([part, part.transparency])
		_near = _rig.near_blur()
	elif is_instance_valid(_hero):
		_hero.visual.visible = true
	var step := func(k: float) -> void:
		for one: Array in _faded:
			if is_instance_valid(one[0]):
				one[0].transparency = lerpf(one[1], 1.0, k)
	if time <= 0.0 or not is_inside_tree():
		step.call(1.0 if out else 0.0)
		_rig.set_near_blur(SHARP_FROM if out else _near)
		return
	# Держит камера: просмотр мог кончиться вместе с узлом.
	_tween = _rig.create_tween().set_parallel()
	_tween.tween_method(step, 0.0 if out else 1.0, 1.0 if out else 0.0, time)
	_tween.tween_method(_rig.set_near_blur, _rig.near_blur(), SHARP_FROM if out else _near, APPROACH if out else RETREAT)
	if out:
		_tween.tween_callback(func() -> void: _hero.visual.visible = false).set_delay(time)


# --- Надписи -----------------------------------------------------------------

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 15
	_rig.add_child(_layer)
	_button = _row()
	_button_key = MenuKit.key_cap(_button, KeyBindings.hint(&"interact"))
	_button_text = MenuKit.label(_button, "", Settings.text_size(20), MenuKit.LIT)
	var bottom := VBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 6)
	_layer.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 22)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_pan_hint = _row(bottom)
	for action: StringName in [&"move_left", &"move_right"]:
		MenuKit.key_cap(_pan_hint, KeyBindings.hint(action))
	MenuKit.label(_pan_hint, "вести взгляд", Settings.text_size(HINT_SIZE), MenuKit.INK)
	_hint = _row(bottom)
	MenuKit.key_cap(_hint, KeyBindings.hint(&"roll"))
	MenuKit.label(_hint, "отойти", Settings.text_size(HINT_SIZE), MenuKit.INK)
	for part: HBoxContainer in [_pan_hint, _hint]:
		_fade_part(part, true, 0.8)


func _row(parent: Node = null) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.modulate.a = 0.0
	(parent if parent else _layer).add_child(row)
	return row


## Кнопка — над самой вещью; уводят взгляд — гаснет быстрее, чем проступает.
func _show_button(delta: float) -> void:
	var on := offers()
	if on:
		_button_text.text = thing.title
		_button.reset_size()
	if thing:
		var spot := _rig.camera.unproject_position(thing.global_position)
		_button.position = spot - Vector2(_button.size.x * 0.5, _button.size.y + 46.0)
	_button.modulate.a = move_toward(_button.modulate.a, 1.0 if on else 0.0, delta / (APPEAR if on else 0.25))


func _fade_part(part: Control, on: bool, time := 0.4) -> void:
	if part.has_meta(&"on") and part.get_meta(&"on") == on:
		return
	part.set_meta(&"on", on)
	part.create_tween().tween_property(part, "modulate:a", 1.0 if on else 0.0, time)
