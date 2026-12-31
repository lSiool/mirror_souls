class_name MenuKit
## Общий вид меню (§8.12): шрифт, полоса выбранной строки, плашка клавиши, искры. Главное меню, настройки и лавка — в
## кованой раме (frame), остальные окна — без рамы (автор, 2026-12-31): дымка поверх мира (veil), заголовок на винной
## полосе над кованой линией (header), пункты (item), разделы (section). Подсветка выбранного — CellGlow.
## Картинки — assets/ui/menu/ (tools/ui/build_menu_art.py и build_window_art.py).

const INK := Color(0.72, 0.70, 0.66)
const LIT := Color(1.0, 0.93, 0.82)
const EMBER := Color(0.85, 0.54, 0.32)
const GOLD := Color(0.95, 0.80, 0.52)
const DIM := Color(0.5, 0.48, 0.45)
const STRIP := Color(0.50, 0.17, 0.05, 0.34)
const STRIP_LINE := Color(1.0, 0.62, 0.32, 0.85)
const ART := "res://assets/ui/menu/%s.png"
const FRAME := Rect2(150, 12, 1300, 831)
## Окна без рамы: левый край текста, верх страницы под заголовком и строка подсказок внизу.
const LEFT := 90.0
const TOP := 142.0
const FOOT := 846.0
const WINE := Color(0.29, 0.055, 0.075, 0.82)
const SHADE := Color(0.016, 0.018, 0.028)

static var _fonts := {}
static var _strip_texture: GradientTexture2D
static var _spark: ImageTexture


## Шрифт меню: узкая антиква системы — временный, до своего шрифта с кириллицей. narrow — ширина букв.
static func font(narrow := 0.92) -> FontVariation:
	if not _fonts.has(narrow):
		var base := SystemFont.new()
		base.font_names = PackedStringArray(["Constantia", "EB Garamond", "Georgia", "Times New Roman", "serif"])
		base.generate_mipmaps = true
		var made := FontVariation.new()
		made.base_font = base
		made.variation_transform = Transform2D(Vector2(narrow, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
		# Цифры в рост букв, а не старинные: числа ползунков стоят ровным столбцом.
		made.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("lnum"): 1}
		_fonts[narrow] = made
	return _fonts[narrow]


static func label(parent: Node, text: String, size: int, color: Color, narrow := 0.92) -> Label:
	var made := Label.new()
	made.text = text
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_font_override("font", font(narrow))
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", color)
	made.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	made.add_theme_constant_override("shadow_outline_size", 6)
	made.add_theme_constant_override("shadow_offset_x", 0)
	made.add_theme_constant_override("shadow_offset_y", 1)
	parent.add_child(made)
	return made


static func image(parent: Node, file: String, at: Vector2, size: Vector2) -> TextureRect:
	var made := TextureRect.new()
	made.texture = load(ART % file)
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.position = at
	made.size = size
	parent.add_child(made)
	return made


## Полоса под выбранным ответом в разговоре: тёмный жар и две светлые линии, к краям гаснут. В списках — embers_strip().
static func strip(parent: Node) -> Control:
	if _strip_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
		_strip_texture = GradientTexture2D.new()
		_strip_texture.gradient = gradient
		_strip_texture.width = 256
		_strip_texture.height = 1
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	for part: Array in [[Control.PRESET_FULL_RECT, STRIP], [Control.PRESET_TOP_WIDE, STRIP_LINE], [Control.PRESET_BOTTOM_WIDE, STRIP_LINE]]:
		var line := TextureRect.new()
		line.texture = _strip_texture
		line.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.self_modulate = part[1]
		box.add_child(line)
		line.set_anchors_and_offsets_preset(part[0])
		if part[0] == Control.PRESET_TOP_WIDE:
			line.offset_bottom = 1.5
		elif part[0] == Control.PRESET_BOTTOM_WIDE:
			line.offset_top = -1.5
	return box


## Полоса углей под строкой списка (CellGlow); показать и спрятать — visible.
static func embers_strip(parent: Node) -> Control:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	CellGlow.light(box, CellGlow.Look.EMBERS, CellGlow.Shape.ROW)
	return box


# ---------------------------------------------------------------- Окна без рамы

## Дымка поверх мира: мир размыт и темнее; dark — насколько. Слева темнее, если left_only: справа мир виден.
static func veil(parent: Node, dark := 0.84, left_only := false) -> ColorRect:
	var made := ColorRect.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = preload("res://effects/ui/veil.gdshader")
	look.set_shader_parameter(&"dark", dark)
	look.set_shader_parameter(&"left_only", float(left_only))
	look.set_shader_parameter(&"tint", SHADE)
	made.material = look
	parent.add_child(made)
	made.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return made


## Заголовок окна: винная полоса, кованая линия с шипами, крупные буквы; за остриём линии — тихая подпись. Возвращает
## [заголовок, подпись].
static func header(parent: Node, title := "", note := "") -> Array[Label]:
	var band := TextureRect.new()
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	ramp.colors = PackedColorArray([WINE, Color(WINE.r * 0.6, WINE.g * 0.6, WINE.b * 0.8, 0.6), Color(0.0, 0.0, 0.0, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = 256
	texture.height = 1
	band.texture = texture
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.position = Vector2(0, 26)
	band.size = Vector2(980, 64)
	parent.add_child(band)
	image(parent, "rule", Vector2(-60, 58), Vector2(1180, 82))
	var big := label(parent, title, 42, Color(0.94, 0.86, 0.75))
	big.position = Vector2(LEFT, 36)
	# Подпись — за остриём линии: рядом с заголовком её задевал бы шип.
	var small := label(parent, note, 20, DIM.lightened(0.16))
	small.position = Vector2(1138, 85)
	return [big, small]


## Вопрос или находка поверх мира: тёмная полоса, гаснущая к краям, между двумя коваными линиями.
static func plank(parent: Node, area: Rect2, dark := 0.94) -> void:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	ramp.colors = PackedColorArray([Color(SHADE, 0.0), Color(SHADE, dark), Color(SHADE, dark), Color(SHADE, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = 256
	texture.height = 1
	var band := TextureRect.new()
	band.texture = texture
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.position = area.position
	band.size = area.size
	parent.add_child(band)
	var high := area.size.x * 88.0 / 1258.0
	for y: float in [area.position.y, area.end.y]:
		image(parent, "rule", Vector2(area.position.x, y - high * 0.5), Vector2(area.size.x, high))


## Подсказки клавиш внизу окна без рамы.
static func foot(parent: Node, at := Vector2(LEFT, FOOT)) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.position = at
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	return row


## Пункт списка — слова без плашки; выбранный подсвечен (CellGlow).
static func item(parent: Node, text: String, size: int, look := CellGlow.Look.EMBERS, shape := CellGlow.Shape.ROW, indent := 0.0) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = roundf(size * 1.75)
	button.add_theme_font_override("font", font())
	button.add_theme_font_size_override("font_size", size)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_disabled_color", Color(DIM, 0.6))
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, LIT)
	button.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	button.add_theme_constant_override("shadow_outline_size", 6)
	button.add_theme_constant_override("shadow_offset_x", 0)
	bare(button, indent if indent > 0.0 else roundf(size * 0.9), 18.0)
	parent.add_child(button)
	CellGlow.give(button, look, shape)
	return button


## Кнопка без своих плашек: только отступы текста.
static func bare(button: Button, left := 0.0, right := 0.0) -> void:
	var plain := StyleBoxEmpty.new()
	plain.content_margin_left = left
	plain.content_margin_right = right
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(state, plain)


## Название раздела: золотые буквы, под ними тонкая линия, гаснущая вправо.
static func section(parent: Node, text: String, size := 22) -> Label:
	var made := label(parent, text, size, GOLD)
	var line := TextureRect.new()
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.55, 0.42, 0.26, 0.9), Color(0.55, 0.42, 0.26, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = 128
	texture.height = 1
	line.texture = texture
	line.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.custom_minimum_size.y = roundf(size * 1.7)
	made.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	line.offset_top = -4.0
	line.offset_bottom = -2.5
	return made


## Окно в кованой раме (§8.12): затемнение, тлеющая рама, заголовок-картинка (если есть) и линия под ним.
static func frame(parent: Node, title := "") -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.55)
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	image(parent, "panel", FRAME.position, FRAME.size)
	var ember := image(parent, "panel_ember", FRAME.position, FRAME.size)
	var smoulder := ShaderMaterial.new()
	smoulder.shader = preload("res://effects/ui/smoulder.gdshader")
	smoulder.set_shader_parameter(&"noise", smoke_noise())
	ember.material = smoulder
	if title != "":
		image(parent, title, Vector2(540, 62), Vector2(520, 112))
	image(parent, "divider", Vector2(470, 160), Vector2(660, 42))


## Строка пояснения внизу окна и ряд подсказок под рамой.
static func frame_note(parent: Node) -> Label:
	var note := label(parent, "", 21, EMBER, 0.94)
	note.position = Vector2(230, 710)
	note.size = Vector2(1140, 34)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return note


static func frame_hints(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.position = Vector2(0, 848)
	row.size = Vector2(1600, 34)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	return row


static func key_cap(parent: Node, text: String) -> Label:
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.03, 0.03, 0.04, 0.7)
	plate.border_color = Color(0.55, 0.5, 0.42)
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(3)
	plate.content_margin_left = 8
	plate.content_margin_right = 8
	plate.content_margin_top = 1
	plate.content_margin_bottom = 2
	var cap := label(parent, text, 17, Color(0.85, 0.8, 0.7))
	cap.add_theme_stylebox_override("normal", plate)
	cap.add_theme_constant_override("shadow_outline_size", 0)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return cap


## Ряд подсказок: [[команда KeyBindings.MENU_HINTS, что делает], …]. Пустое действие — плашка вплотную к следующей.
static func hints(row: HBoxContainer, list: Array) -> void:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	row.add_theme_constant_override("separation", 8)
	for hint: Array in list:
		key_cap(row, KeyBindings.menu_hint(hint[0]))
		if hint[1] != "":
			var text := label(row, hint[1] + "    ", 19, Color(0.62, 0.6, 0.57))
			text.size_flags_vertical = Control.SIZE_SHRINK_CENTER


# ---------------------------------------------------------------- Искры

## Искры: count — сколько в воздухе, life — сколько живут, rise — скорость подъёма.
static func embers(count: int, size: float, rise: float, bright: float, life: float, area: Vector2) -> GPUParticles2D:
	var made := GPUParticles2D.new()
	made.amount = count
	made.lifetime = life
	made.preprocess = life
	made.randomness = 1.0
	made.fixed_fps = 60
	made.texture = _spark_texture()
	made.visibility_rect = Rect2(-1600, -1600, 3200, 3200)
	var look := ShaderMaterial.new()
	look.shader = preload("res://effects/ui/ember.gdshader")
	for value: Array in [[&"area", area], [&"rise", rise], [&"wind", rise * 0.45], [&"swirl", rise * 0.6], [&"size", size], [&"bright", bright]]:
		look.set_shader_parameter(value[0], value[1])
	made.process_material = look
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	made.material = add
	return made


## Сноп искр из-под ползунка: летит, пока emitting.
static func burst() -> GPUParticles2D:
	var made := embers(60, 0.17, 40.0, 1.6, 0.6, Vector2(6, 8))
	made.preprocess = 0.0
	made.emitting = false
	var look := made.process_material as ShaderMaterial
	look.set_shader_parameter(&"fan", 170.0)
	look.set_shader_parameter(&"wind", 10.0)
	look.set_shader_parameter(&"swirl", 30.0)
	return made


static func _spark_texture() -> ImageTexture:
	if _spark == null:
		var picture := Image.create(48, 48, false, Image.FORMAT_RGBA8)
		for y in 48:
			for x in 48:
				var at := Vector2((x - 23.5) / 23.5 * 4.2, (y - 23.5) / 23.5)
				picture.set_pixel(x, y, Color(1, 1, 1, pow(clampf(1.0 - at.length(), 0.0, 1.0), 1.1)))
		_spark = ImageTexture.create_from_image(picture)
	return _spark


static func smoke_noise() -> NoiseTexture2D:
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	var noise := FastNoiseLite.new()
	noise.frequency = 0.016
	noise.fractal_octaves = 4
	texture.noise = noise
	return texture
