class_name GrindSparks
extends Node3D
## Искры из-под клинка на точиле (docs/ART_PIPELINE.md «Эффекты»): короткие раскалённые чёрточки по ходу камня,
## пятнышко накала в месте касания и дрожащий свет без тени. Без картинок — частицы и цвет.
## Стоит ровно в точке касания, ось X — куда летят; двигает и включает Grindstone.

## Сколько искр живёт разом (не больше 40), как далеко летят, насколько ярок свет.
@export var amount := 24
@export var reach := 1.0
@export var glow := 0.8

const HOT := Color(1.0, 0.55, 0.18)

var lit := false
var _streaks: CPUParticles3D
var _spot: MeshInstance3D
var _light: OmniLight3D
var _heat := 0.0
var _time := 0.0
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.frequency = 1.0
	_streaks = _make_streaks()
	add_child(_streaks)
	_spot = _make_spot()
	add_child(_spot)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.28)
	_light.omni_range = 1.4
	_light.light_energy = 0.0
	_light.position = Vector3(0.08, 0.1, 0.1)
	add_child(_light)
	_show()


func _process(delta: float) -> void:
	_time += delta
	# искры идут порывами: нажал сильнее — сыплются, ослабил — почти нет
	var gust := clampf(0.65 + _noise.get_noise_1d(_time * 7.0) * 1.1, 0.0, 1.0) if lit else 0.0
	_heat = move_toward(_heat, gust, delta * (12.0 if gust > _heat else 7.0))
	_streaks.emitting = lit and gust > 0.3
	_show()


func _show() -> void:
	_spot.visible = _heat > 0.01
	_spot.scale = Vector3.ONE * (0.6 + 0.6 * _heat)
	(_spot.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color = Color(HOT, _heat * 0.8)
	_light.visible = _heat > 0.01
	_light.light_energy = glow * _heat


func _make_streaks() -> CPUParticles3D:
	# веретёнце: тонкое, с острыми концами
	var streak := SphereMesh.new()
	streak.radius = 0.0045
	streak.height = 0.075
	streak.radial_segments = 4
	streak.rings = 1
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.vertex_color_use_as_albedo = true
	streak.material = material
	var particles := CPUParticles3D.new()
	particles.mesh = streak
	particles.emitting = false
	particles.local_coords = false
	particles.amount = mini(amount, 40)
	particles.lifetime = 0.45
	particles.lifetime_randomness = 0.6
	particles.randomness = 1.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(0.01, 0.005, 0.03)
	particles.particle_flag_align_y = true
	particles.direction = Vector3(1.0, 0.12, 0.0)
	particles.spread = 16.0
	particles.gravity = Vector3(0.0, -7.0, 0.0)
	particles.initial_velocity_min = 1.3 * reach
	particles.initial_velocity_max = 3.4 * reach
	particles.damping_min = 0.5
	particles.damping_max = 2.0
	particles.scale_amount_min = 0.35
	particles.scale_amount_max = 1.25
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.6, 0.8))
	shrink.add_point(Vector2(1.0, 0.25))
	particles.scale_amount_curve = shrink
	# ярче единицы — чтобы подхватило общее свечение кадра
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.6, 1.0])
	ramp.colors = PackedColorArray([Color(3.6, 2.7, 1.3), Color(3.0, 1.35, 0.3), Color(1.7, 0.38, 0.06), Color(0.5, 0.05, 0.01, 0.0)])
	particles.color_ramp = ramp
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


func _make_spot() -> MeshInstance3D:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	var disc := GradientTexture2D.new()
	disc.gradient = fade
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	disc.width = 32
	disc.height = 32
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_texture = disc
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	quad.material = material
	var spot := MeshInstance3D.new()
	spot.mesh = quad
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return spot
