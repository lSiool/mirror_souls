class_name CreditsScreen
extends Control
## Титры (§8.12): список едет сам, «вниз» — быстрее, «вверх» — назад. Кто и под какой лицензией — data/credits.json,
## его собирает tools/ui/build_credits.py из audio/_source/manifest.csv и docs/LICENSES.md.

signal closed

const DATA := "res://data/credits.json"
const SPEED := 46.0
const FAST := 420.0

var list: VBoxContainer
var _hints: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	clip_contents = true
	list = VBoxContainer.new()
	list.position = Vector2(300, 0)
	list.size = Vector2(1000, 0)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_theme_constant_override("separation", 6)
	add_child(list)
	var logo := TextureRect.new()
	logo.texture = load(MenuKit.ART % "logo_mirror_souls")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	logo.custom_minimum_size.y = 400
	list.add_child(logo)
	for part: Dictionary in (load(DATA) as JSON).data:
		_line(part["title"], 30, MenuKit.GOLD, 56)
		for text: String in part["lines"]:
			_line(text, 22, MenuKit.INK, 0)
	_hints = HBoxContainer.new()
	_hints.position = Vector2(146, 838)
	add_child(_hints)
	Events.input_hints_changed.connect(_refresh_hints)


func open() -> void:
	visible = true
	get_viewport().gui_release_focus()
	list.position.y = 620.0
	_refresh_hints()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _refresh_hints() -> void:
	MenuKit.hints(_hints, [[&"back", "назад"]])


func _line(text: String, size: int, color: Color, above: int) -> void:
	var label := MenuKit.label(list, text, size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.y = above + size * 1.3


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var speed := SPEED
	if Input.is_action_pressed("ui_down"):
		speed = FAST
	elif Input.is_action_pressed("ui_up"):
		speed = -FAST
	list.position.y = minf(list.position.y - speed * delta, 620.0)
	if list.position.y + list.size.y < 0.0:
		close()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event is InputEventMouseMotion:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		close()
