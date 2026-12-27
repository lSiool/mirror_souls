class_name BlueprintSheet
extends Control
## Лист чертежа или рецепта (§8.6): картинка предмета-чертежа (ItemCatalog.icon), сделанная tools/ui/blueprint_sheet.py.
## У героя — яркий, с дымом того босса, с которого он (RecipeData.haze); использованный — тусклый; неизвестный —
## пустое место с «?». Выбранный светится. На углу — счётчик одноразового чертежа: 1/1 — в сумке, 0/1 — ушёл в дело.

const SHADER := preload("res://ui/blueprint.gdshader")
const SMOKE := preload("res://assets/ui/blueprints/haze.png")
## Поле вокруг листа под свечение и дым; за пределы самого узла оно выходит.
const PAD := 22.0
const HAZE := 0.55
## Правый край листа в квадрате картинки: счётчик висит на углу и не закрывает знак мастера.
const EDGE := 0.88
const SLOT := Color(0.47, 0.41, 0.33)

var recipe: RecipeData
var state := Shop.State.MISSING
var chosen := false:
	set(value):
		chosen = value
		_refresh()

var _texture: Texture2D


func setup(of: RecipeData, in_state: Shop.State) -> void:
	recipe = of
	state = in_state
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if state != Shop.State.MISSING:
		_texture = ItemCatalog.icon(recipe.recipe_item)
		var paint := ShaderMaterial.new()
		paint.shader = SHADER
		paint.set_shader_parameter("smoke", SMOKE)
		paint.set_shader_parameter("haze", recipe.haze)
		paint.set_shader_parameter("haze_power", HAZE if state == Shop.State.READY else 0.0)
		paint.set_shader_parameter("used", 1.0 if state == Shop.State.USED else 0.0)
		material = paint
	_refresh()


func show_count() -> void:
	if state == Shop.State.MISSING or not recipe.once:
		return
	var ready := state == Shop.State.READY
	var side := minf(size.x, size.y)
	var count := MenuKit.label(self, "%d/1" % int(ready), 24, MenuKit.LIT if ready else MenuKit.DIM)
	count.position = Vector2(size.x * 0.5 + side * (EDGE - 0.5) + 2.0, size.y * 0.5 + side * 0.5 - 28.0)


func _refresh() -> void:
	if material:
		var bright := 0.8 if state == Shop.State.READY else 0.35
		(material as ShaderMaterial).set_shader_parameter("glow", bright if chosen else 0.0)
	queue_redraw()


func _draw() -> void:
	var side := minf(size.x, size.y)
	var box := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
	if state != Shop.State.MISSING:
		(material as ShaderMaterial).set_shader_parameter("pad", PAD / (side + PAD * 2.0))
		draw_texture_rect(_texture, box.grow(PAD), false)
		return
	# Место под лист: по ширине — как лист, а не квадрат.
	box = box.grow_individual(-side * 0.13, -4.0, -side * 0.13, -4.0)
	var ink := Color(SLOT, 0.9 if chosen else 0.42)
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], ink, 2.0, 9.0)
	var font := MenuKit.font()
	var mark := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, 48)
	draw_string(font, box.get_center() + Vector2(-mark.x * 0.5, mark.y * 0.28), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 48, ink)
