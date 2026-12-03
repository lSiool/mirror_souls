class_name StartMenu
extends Control
## Первый экран, когда есть сохранение: продолжить или начать заново.

signal chosen(resume: bool)

## Сохранение читается: без этого кнопки «Продолжить» нет (§10.2).
var can_resume := true
## Что сказать о сохранении: восстановлено из копии, повреждено и отложено…
var note := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(320, 0)
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	if note != "":
		var label := Label.new()
		label.text = note
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color(0.9, 0.78, 0.55))
		box.add_child(label)
	var resume := _button(box, "Продолжить", true) if can_resume else null
	var fresh := _button(box, "Новая игра", false)
	(resume if resume else fresh).grab_focus()


func _button(parent: Control, text: String, resume: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 44
	button.pressed.connect(func() -> void: chosen.emit(resume))
	parent.add_child(button)
	return button
