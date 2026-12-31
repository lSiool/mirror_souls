class_name CellGlow
extends ColorRect
## Живая подсветка выбранного пункта меню (§8.12, автор 2026-12-31). Два вида: «Угли» — во всех окнах; «Угли в зеркале» —
## пауза и главное меню: слева стекло треснуло, в осколках — чужое место, каждый раз другое (зеркало уводит неизвестно
## куда), справа угли. Трещины всегда у левого края: внизу, посередине или вверху.
## Повесить на кнопку — give(): зажигается, пока она выбрана, наведение мыши тоже выбирает.

enum Look { EMBERS, MIRROR }
## Ячейка с дымным краем; строка списка, которая тает вправо; строка без верхней границы, бледнее («Осколок», «Уровень»).
enum Shape { CELL, ROW, FAINT }

const SHADER := preload("res://effects/ui/cell.gdshader")
const BURST := preload("res://effects/ui/mirror_burst.gdshader")
const PLACES_DIR := "res://assets/ui/menu/places/"
const PLACES: Array[String] = ["inferno_river", "forest_02_hut_abyss", "crypts_belltower", "mines_drift", "inferno_obsidian",
	"chapel_glassworks", "mines_wheel", "crypts_quarter", "forest_05_swamp_knight"]
const FAINT_STRENGTH := 0.62
const FADE := 0.14
const BURST_TIME := 0.6
## Где удар: внизу, посередине, вверху.
const CHIPS: Array[float] = [-1.0, 0.0, 1.0]

static var _last_place := -1

var _look: ShaderMaterial
var _pad := 0.0
var _hover := 0.0
var _press := -1.0
var _leaving := false
var _full := 1.0
var _strength := 1.0


## Подсвечивать under (сам control, если не задан), пока выбран control. under — не контейнер: подсветка — его ребёнок.
static func give(control: Control, look := Look.EMBERS, shape := Shape.CELL, under: Control = null) -> void:
	var base := under if under else control
	control.focus_entered.connect(func() -> void: light(base, look, shape))
	control.focus_exited.connect(func() -> void: put_out(base))
	control.mouse_entered.connect(func() -> void:
		if control.focus_mode == Control.FOCUS_ALL and not (control is BaseButton and (control as BaseButton).disabled):
			control.grab_focus())
	if control is BaseButton:
		(control as BaseButton).pressed.connect(func() -> void:
			var lit := _on(base)
			if lit:
				lit._press = 0.0)


static func light(base: Control, look: Look, shape: Shape) -> CellGlow:
	put_out(base)
	var made := CellGlow.new()
	made.name = &"CellGlow"
	made.show_behind_parent = true
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made._look = ShaderMaterial.new()
	made._look.shader = SHADER
	made.material = made._look
	var row := shape != Shape.CELL
	made._pad = 26.0 if row else maxf(26.0, base.size.x * 0.24)
	made._full = FAINT_STRENGTH if shape == Shape.FAINT else 1.0
	made._strength = made._full
	for value: Array in [[&"mirror", float(look == Look.MIRROR)], [&"row", float(row)], [&"open_top", float(shape == Shape.FAINT)],
			[&"strength", made._full], [&"seed", float(randi_range(1, 50))], [&"pad", made._pad],
			[&"chip", CHIPS.pick_random()], [&"hover", 0.0]]:
		made._look.set_shader_parameter(value[0], value[1])
	if look == Look.MIRROR:
		made._look.set_shader_parameter(&"place", another_place())
	base.add_child(made)
	base.move_child(made, 0)
	made._fit()
	base.resized.connect(made._fit)
	return made


static func put_out(base: Control) -> void:
	var lit := _on(base)
	if lit:
		lit._leaving = true
		lit.name = &"CellGlowOut"


## Место в зеркале — не то же, что в прошлый раз.
static func another_place() -> Texture2D:
	var next := randi_range(0, PLACES.size() - 1)
	if next == _last_place:
		next = (next + 1) % PLACES.size()
	_last_place = next
	return load(PLACES_DIR + PLACES[next] + ".jpg")


## Волна осколков от нажатого пункта по всему экрану; host — окно, которое остаётся на месте.
static func burst(host: Control, from: Control) -> void:
	var wave := ColorRect.new()
	wave.name = &"MirrorBurst"
	wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = BURST
	wave.material = look
	host.add_child(wave)
	wave.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	look.set_shader_parameter(&"screen", host.size)
	look.set_shader_parameter(&"centre", from.global_position + from.size * Vector2(0.5 if from.size.x < 200.0 else 0.2, 0.5) - host.global_position)
	look.set_shader_parameter(&"seed", float(randi_range(1, 40)))
	look.set_shader_parameter(&"place", another_place())
	look.set_shader_parameter(&"age", 0.0)
	var tween := wave.create_tween()
	tween.tween_method(func(age: float) -> void: look.set_shader_parameter(&"age", age), 0.0, BURST_TIME, BURST_TIME)
	tween.tween_callback(wave.queue_free)


static func _on(base: Control) -> CellGlow:
	return base.get_node_or_null(^"CellGlow") as CellGlow


func _fit() -> void:
	var base := get_parent() as Control
	position = Vector2(-_pad, -_pad)
	size = base.size + Vector2(_pad, _pad) * 2.0
	_look.set_shader_parameter(&"room", base.size)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_hover = 0.0
		return
	_hover += delta
	_look.set_shader_parameter(&"hover", _hover)
	if _press >= 0.0:
		_press = _press + delta if _press < 1.5 else -1.0
		_look.set_shader_parameter(&"press", _press)
	if _leaving:
		# Гасим в шейдере: цвет там уже умножен на прозрачность, modulate оставил бы вспышку.
		_strength -= delta / FADE * _full
		_look.set_shader_parameter(&"strength", maxf(_strength, 0.0))
		if _strength <= 0.0:
			queue_free()
