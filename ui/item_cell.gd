class_name ItemCell
extends Button
## Ячейка предмета в окнах без рамы (§8.12, автор 2026-12-31): вещь лежит на кованом блюдце, выбранная — в углях
## (CellGlow) и чуть крупнее. Пустая — одно бледное блюдце. Число — справа внизу, метка гнезда (I, II, 1…4) — слева вверху.

const PLATE := preload("res://assets/ui/menu/plate.png")
const GROW := 1.07

## Вещь видна вполсилы: не надета, кончилась, сейчас не сменить.
var faded := false:
	set(on):
		faded = on
		_shade()

var _picture: TextureRect
var _plate: TextureRect
var _count: Label
var _tag: Label
var _tween: Tween


func _init(side := 132.0, plate := true, look := CellGlow.Look.EMBERS) -> void:
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MenuKit.bare(self)
	if plate:
		_plate = _image(PLATE)
		_plate.position = Vector2(side * 0.04, side * 0.64)
		_plate.size = Vector2(side * 0.92, side * 0.92 * 129.0 / 420.0)
	_picture = _image(null)
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var room := side * (0.82 if plate else 0.94)
	_picture.size = Vector2(room, room)
	_picture.position = Vector2((side - room) * 0.5, 0.0 if plate else (side - room) * 0.5)
	_picture.pivot_offset = _picture.size * 0.5
	_tag = _mark(17, MenuKit.GOLD.darkened(0.25))
	_tag.position = Vector2(side * 0.08, side * 0.02)
	_count = _mark(int(clampf(side * 0.19, 18.0, 26.0)), MenuKit.LIT)
	_count.size = Vector2(side * 0.94, side * 0.98)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	CellGlow.give(self, look)
	focus_entered.connect(_swell.bind(true))
	focus_exited.connect(_swell.bind(false))


## Что лежит: картинка (нет — пусто), сколько штук.
func put(texture: Texture2D, count := "") -> void:
	_picture.texture = texture
	_count.text = count
	_shade()


func tag(text: String) -> void:
	_tag.text = text


func _shade() -> void:
	if _picture == null:
		return
	_picture.modulate = Color(0.62, 0.61, 0.64, 0.72) if faded else Color.WHITE
	if _plate:
		_plate.modulate.a = 0.3 if _picture.texture == null else (0.6 if faded else 1.0)


func _swell(on: bool) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_picture, "scale", Vector2.ONE * (GROW if on else 1.0), 0.16).set_trans(Tween.TRANS_SINE)


func _image(texture: Texture2D) -> TextureRect:
	var made := TextureRect.new()
	made.texture = texture
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(made)
	return made


## Подпись поверх рисунка: тёмная обводка, чтобы читалась на любом.
func _mark(font_size: int, color: Color) -> Label:
	var made := MenuKit.label(self, "", font_size, color)
	made.add_theme_constant_override("outline_size", 6)
	made.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	return made
