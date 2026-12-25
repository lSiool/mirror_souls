class_name FogGate
extends StaticBody3D
## Стена у арены босса: зеркальные осколки в дыму, сквозь которые не пройти, пока бой не кончен (§6.3).
## Осколки поднимаются с земли, от удара вздрагивают, а когда босс повержен — осыпаются. Рисунок у всех арен один,
## цвет дыма — свой. Крупные осколки показывают того, кто ближе к стене. Фильм — tools/fx/wall_video.tscn,
## сколько стоит видеокарте — tools/fx/wall_cost.tscn.

const RISE_TIME := 0.8
const FADE_TIME := 1.6
const SMOKE := preload("res://effects/arena_wall/arena_wall.gdshader")
const SHARDS := preload("res://effects/arena_wall/wall_shards.gdshader")
const TEXTURES := "res://effects/arena_wall/%s.webp"
## Цвет, если арена не задала своего.
const TINT := Color(0.5, 0.42, 0.9)
## Яркость дыма и стекла (выбор автора 2026-12-25): мрачная, но край стены виден на бегу.
const BRIGHT := 0.6
## Стена повёрнута к середине арены: видно её внутреннее лицо, а герой у стены стоит перед ней.
const YAW := 0.7
## Слои дыма: место по нормали стены, доля ширины и высоты, числа шейдера. Задний, между осколками, у земли.
const LAYERS: Array[Dictionary] = [
	{"at": -0.75, "wide": 1.15, "flow": 0.02, "warp": 0.16, "body": 0.8, "glow": 0.17, "soft": 0.42, "mirrored": 1.0},
	{"at": 0.1, "wide": 0.95, "flow": 0.03, "warp": 0.14, "body": 0.45, "glow": 0.17, "soft": 0.4},
	{"at": 0.75, "wide": 1.2, "tall": 0.22, "flow": 0.03, "warp": 0.22, "body": 0.3, "glow": 0.15, "soft": 0.45, "top_fade": 0.9}]
## Густота дыма (число шейдера): дым затягивает прорехи, видно, что не пройти.
const SMOKE_DENSITY := 1.6
## Осколки (выбор автора 2026-12-25): густая мелочь — сетка мест, сбитая случайно; крупные — внизу у краёв.
## Рост в метрах, глубина от лица стены (м), клеток в листе.
const SMALL_PLACES := Vector2i(17, 24)
const SMALL := Vector2(0.28, 0.95)
const BIG_COUNT := 10
const BIG := Vector2(1.3, 2.1)
const SHARD_DEEP := 1.0
## Зеркало — самый большой осколок с тёмным лицом, стоит внизу: в нём видно того, кто ближе к стене.
const MIRROR_TALL := 2.6
const MIRROR_CELL := 7
## Дальше стольких метров от стены никто не отражается; смена того, кто виден, — через погасший осколок.
const SEEN_FROM := 7.0
const SEEN_SPEED := 4.0
const CELLS := 24

@export var height := 8.0
@export var width := 4.4
## Цвет стены — по боссу или месту (BossArena.wall_tint); рисунок у всех один.
@export var tint := TINT
## Яркость дыма и стекла: меньше — мрачнее.
@export var bright := BRIGHT
## Куда смотрит стена: 1 — вправо, -1 — влево (внутрь арены).
@export var inward := 1.0

var _materials: Array[ShaderMaterial] = []
var _glass: ShaderMaterial
var _shape: CollisionShape3D
var _wisps: CPUParticles3D
## Кто сейчас виден в осколках и насколько проступил.
var _seen: Node3D
var _seen_much := 0.0
var _light: OmniLight3D
## Густота тумана. Tween ведёт её, а не «shader_parameter/strength»: в режиме совместимости
## такого свойства у материала нет, пока его не задали, и tween оставался пустым.
var strength := 0.0:
	set(value):
		strength = value
		for material in _materials:
			material.set_shader_parameter(&"strength", value)


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, height, 4.4)
	_shape = CollisionShape3D.new()
	_shape.shape = box
	_shape.position.y = height * 0.5
	_shape.disabled = true
	add_child(_shape)
	var face := Node3D.new()
	face.rotation.y = YAW * inward
	add_child(face)
	for layer in LAYERS:
		_layer(face, layer)
	_hang_shards(face)
	_wisps = CPUParticles3D.new()
	var puff := QuadMesh.new()
	puff.size = Vector2(0.5, 0.5)
	var puff_material := StandardMaterial3D.new()
	puff_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	puff_material.albedo_texture = _soft_spot()
	puff_material.disable_fog = true
	puff_material.render_priority = 10
	puff_material.albedo_color = Color(tint.darkened(0.3), 0.04 * bright)
	puff.material = puff_material
	_wisps.mesh = puff
	_wisps.amount = 26
	_wisps.lifetime = 3.0
	_wisps.emitting = false
	_wisps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_wisps.emission_box_extents = Vector3(width * 0.3, 0.5, 0.8)
	_wisps.direction = Vector3.UP
	_wisps.spread = 15.0
	_wisps.gravity = Vector3(0.0, 0.9, 0.0)
	_wisps.initial_velocity_min = 0.6
	_wisps.initial_velocity_max = 1.4
	_wisps.scale_amount_min = 1.0
	_wisps.scale_amount_max = 4.0
	# Выше пола: пятно, срезанное землёй, видно ровной чертой.
	_wisps.position.y = 1.0
	add_child(_wisps)
	_light = OmniLight3D.new()
	_light.light_color = tint.lightened(0.15)
	_light.light_energy = 0.0
	_light.omni_range = 7.0
	_light.position = Vector3(0.0, 2.0, 1.0)
	add_child(_light)


## Осколки показывают того, кто ближе к стене, — героя или врага. Сам кадр берёт шейдер, здесь — только кого.
func _process(delta: float) -> void:
	if not is_up():
		return
	var nearest: Node3D = null
	var best := SEEN_FROM
	for group: StringName in [&"player", &"enemy"]:
		for node in get_tree().get_nodes_in_group(group):
			var who := node as Node3D
			if who == null or not who.is_visible_in_tree():
				continue
			var away := absf(who.global_position.x - global_position.x)
			if away < best:
				best = away
				nearest = who
	if nearest != _seen:
		_seen_much = move_toward(_seen_much, 0.0, delta * SEEN_SPEED)
		if _seen_much <= 0.0:
			_seen = nearest
	elif _seen != null:
		_seen_much = move_toward(_seen_much, 1.0, delta * SEEN_SPEED)
	if is_instance_valid(_seen):
		_glass.set_shader_parameter(&"seen_at", _seen.global_position)
	_glass.set_shader_parameter(&"seen_much", _seen_much)


func _layer(face: Node3D, layer: Dictionary) -> void:
	var material := ShaderMaterial.new()
	material.shader = SMOKE
	material.set_shader_parameter(&"pattern", load(TEXTURES % "fog"))
	material.set_shader_parameter(&"tint", tint)
	material.set_shader_parameter(&"strength", strength)
	material.set_shader_parameter(&"density", SMOKE_DENSITY)
	material.set_shader_parameter(&"bright", bright)
	for key: String in layer:
		if key not in ["at", "wide", "tall"]:
			material.set_shader_parameter(key, layer[key])
	material.render_priority = _materials.size() + 1
	_materials.append(material)
	var quad := QuadMesh.new()
	var tall: float = height * layer.get("tall", 1.0)
	quad.size = Vector2(width * layer["wide"], tall)
	var curtain := MeshInstance3D.new()
	curtain.mesh = quad
	curtain.material_override = material
	curtain.position = Vector3(0.0, tall * 0.5, layer["at"])
	face.add_child(curtain)


## Осколки на своих местах: ближние крупнее, дальние мельче и тонут в дыму.
func _hang_shards(face: Node3D) -> void:
	_glass = ShaderMaterial.new()
	_glass.shader = SHARDS
	_glass.set_shader_parameter(&"sheet", load(TEXTURES % "shards"))
	_glass.set_shader_parameter(&"tint", tint)
	_glass.set_shader_parameter(&"strength", strength)
	_glass.set_shader_parameter(&"bright", bright)
	_materials.append(_glass)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 if inward > 0.0 else 19
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0 / 3.0, 1.0)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = quad
	var few := SMALL_PLACES.x * SMALL_PLACES.y
	many.instance_count = few + BIG_COUNT + 1
	for i in many.instance_count:
		var deep := rng.randf()
		var tall: float
		var at: Vector2
		var cell := rng.randi() % CELLS
		if i < few:
			var row := i / SMALL_PLACES.x
			# Квадрат случайного: мелочи много, средних немного.
			tall = lerpf(SMALL.x, SMALL.y, pow(rng.randf(), 2.0)) * lerpf(1.15, 0.8, deep)
			at.x = (i % SMALL_PLACES.x + 0.5 + rng.randf_range(-0.45, 0.45) + 0.5 * (row % 2) - 0.25) / SMALL_PLACES.x - 0.5
			at.y = (row + rng.randf()) / SMALL_PLACES.y
		elif i < few + BIG_COUNT:
			tall = rng.randf_range(BIG.x, BIG.y)
			deep = rng.randf_range(0.0, 0.45)
			at = _big_place(i - few, rng)
			cell = (i - few) * 7 % CELLS
		else:
			tall = MIRROR_TALL
			deep = 0.0
			# Со стороны камеры и чуть снаружи: герой у стены его не заслоняет.
			at = Vector2(-0.24 * inward, 0.0)
			cell = MIRROR_CELL
		var y := maxf(at.y * height, tall * 0.42)
		var flip := Vector3(-tall if rng.randf() < 0.5 else tall, -tall if rng.randf() < 0.5 and cell != MIRROR_CELL else tall, tall)
		many.set_instance_transform(i, Transform3D(Basis.from_scale(flip), Vector3(at.x * width * 0.86, y, (0.5 - deep) * SHARD_DEEP)))
		many.set_instance_custom_data(i, Color(float(cell), rng.randf(), y / height, deep))
	var shards := MultiMeshInstance3D.new()
	shards.multimesh = many
	shards.material_override = _glass
	# Осыпаясь, осколки уходят далеко от своих мест.
	shards.custom_aabb = AABB(Vector3(-width, -4.0, -width), Vector3(width * 2.0, height + 8.0, width * 2.0))
	face.add_child(shards)


## Место крупного осколка в долях стены (x — от середины, y — от земли): внизу по краям, чем выше, тем ближе
## к самому краю — крупные обнимают стену, а не стоят столбом.
func _big_place(number: int, rng: RandomNumberGenerator) -> Vector2:
	var side := -1.0 if number % 2 == 0 else 1.0
	var away := rng.randf()
	var x := side * lerpf(rng.randf_range(0.2, 0.52), rng.randf_range(0.42, 0.54), away)
	return Vector2(x, away * 0.26 + 0.04)


## Мягкое пятно для клубов: без него частицы — квадраты.
static func _soft_spot() -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var spot := GradientTexture2D.new()
	spot.gradient = ramp
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(0.5, 0.0)
	return spot


func is_up() -> bool:
	return not _shape.disabled


func rise() -> void:
	_shape.disabled = false
	_wisps.emitting = true
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "strength", 1.0, RISE_TIME)
	tween.tween_property(_light, "light_energy", 0.45 * bright, RISE_TIME)


## Вспышка (переход фазы босса): стена на миг густеет.
func flare() -> void:
	var tween := create_tween()
	tween.tween_property(self, "strength", 2.2, 0.15)
	tween.tween_property(self, "strength", 1.0, 0.8)


## Дым редеет сам, осколки в это время падают, а не гаснут.
func _thin_smoke(value: float) -> void:
	for material in _materials:
		if material != _glass:
			material.set_shader_parameter(&"strength", value)


func dissolve() -> void:
	_shape.set_deferred("disabled", true)
	_wisps.emitting = false
	var tween := create_tween().set_parallel(true)
	tween.tween_method(func(value: float) -> void: _glass.set_shader_parameter(&"fall", value), 0.0, 1.0, FADE_TIME)
	tween.tween_method(_thin_smoke, 1.0, 0.0, FADE_TIME)
	tween.tween_property(_light, "light_energy", 0.0, FADE_TIME)
