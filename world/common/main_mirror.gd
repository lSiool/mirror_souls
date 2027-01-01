class_name MainMirror
extends RoomDoor
## Главное Зеркало в часовне, под витражом с замком (§8.3, §8.4). Разбито на PANES осколков. За стеклом не комната, а замок
## в мареве, к которому ведёт вся игра, и сам герой, но старше. Зеркало показывает путь игрока: чем больше осколков мира
## активировано, тем больше чистых осколков, реже марево в остальных и тем дальше заглядывает отражение (§7.4).
## Откроется, когда стоят все required_flags: победа над боссом и осколки на пути.

const MODEL := preload("res://assets/props/main_mirror/prop_main_mirror.glb")
const SHADER := preload("res://world/common/main_mirror.gdshader")
const VISION := preload("res://assets/props/main_mirror/mirror_vision.jpg")
## Осколков в раме — на всю игру; пока не найдены, они мутные.
const PANES := 20
## Где на картине луна, доли проёма (то же место — в main_mirror.gdshader).
const MOON := Vector2(0.74, 0.27)
## Полное зеркало показывает героя старше на столько лет.
const YEARS_WHOLE := 30.0
const COLD := Color(0.62, 0.76, 1.0)
## Свой свет рамы — на слое, которого нет у стен: рельеф виден, а пятен вокруг нет. Откуда (от низа рамы, м), цвет, сила.
const FRAME_LAYER := 1 << 1
const FRAME_LIGHTS := [[Vector3(-5.5, 7.5, 6.5), Color(1.0, 0.8, 0.58), 3.6], [Vector3(5.0, 10.5, 2.2), COLD, 4.5], [Vector3(-3.5, 11.0, 0.8), COLD, 2.5],
	[Vector3(0.0, 0.4, 3.4), Color(1.0, 0.62, 0.32), 1.6]]
## Камера у зеркала отходит и поднимается: зеркало и витраж целиком (доля обычного расстояния, подъём, м).
const VISTA_ZOOM := 1.22
const VISTA_LIFT := 4.9
## С какого расстояния начинает и где уже отошла, м.
const VISTA_FAR := 9.5
const VISTA_NEAR := 3.5
## Ближе этого герой видит себя.
const SEEN_FROM := 4.2
## Высота картинки фигуры и раз во сколько кадров она обновляется.
const PIXELS := 720
const EVERY := 2

## Осколки мира по порядку: каждый — кусок зеркала.
@export var shard_flags: Array[StringName] = []
## Где стоит рама (низ, середина) и её высота, м.
@export var stand := Vector3(0.0, 0.48, -3.0)
@export var height := 7.6

var _panes: Array[MeshInstance3D] = []
var _glass: Array[ShaderMaterial] = []
var _hole := AABB()
var _light: OmniLight3D
var _view: SubViewport
var _camera: Camera3D
var _reflection: Node3D
var _reflected: HeroModel
var _hero: Player
var _seen := 0.0
var _turn := PI * 0.5
var _still := 0.0
var _frame := 0
var _t := 0.0
var _rig: CameraRig

## Для снимков: сколько осколков найдено; -1 — как в игре.
var preview_count := -1


func _ready() -> void:
	super()
	var body: Node3D = MODEL.instantiate()
	body.position = stand
	body.scale = Vector3.ONE * height
	add_child(body)
	var back := body.find_child("Back", true, false) as MeshInstance3D
	_hole = back.get_aabb()
	back.material_override = _make_glass(1.0)
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glass := _make_glass(0.0)
	for i in PANES:
		var pane := body.find_child("Pane%d" % i, true, false) as MeshInstance3D
		pane.material_override = glass
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_panes.append(pane)
	_panes.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool: return _from_moon(a) < _from_moon(b))
	(body.find_child("Frame", true, false) as MeshInstance3D).layers |= FRAME_LAYER
	for lamp: Array in FRAME_LIGHTS:
		var spot := SpotLight3D.new()
		spot.light_color = lamp[1]
		spot.light_energy = lamp[2]
		spot.light_cull_mask = FRAME_LAYER
		spot.light_volumetric_fog_energy = 0.0
		spot.shadow_enabled = true
		spot.shadow_caster_mask = FRAME_LAYER
		spot.spot_range = 16.0
		spot.spot_attenuation = 0.6
		spot.spot_angle = 38.0
		add_child(spot)
		spot.position = stand + lamp[0]
		spot.basis = Basis.looking_at(Vector3(0.0, height * 0.5, 0.0) - (lamp[0] as Vector3))
	_light = OmniLight3D.new()
	_light.light_color = COLD
	_light.omni_range = 9.0
	_light.omni_attenuation = 1.2
	_light.light_volumetric_fog_energy = 0.8
	_light.position = stand + _hole.get_center() * height + Vector3(0.0, 0.0, 1.1)
	add_child(_light)
	_build_view()
	_process(0.0)


func _exit_tree() -> void:
	if _rig and is_instance_valid(_rig):
		_rig.vista(0.0, 1.0)


## Осколки проясняются от луны — с самого светлого места картины.
func _from_moon(pane: MeshInstance3D) -> float:
	var at := (pane.get_aabb().get_center() - _hole.position) / _hole.size
	return Vector2((at.x - MOON.x) * 0.55, 1.0 - at.y - MOON.y).length()


## Стоит ли на месте i-й кусок.
func is_lit(i: int) -> bool:
	return i < shard_flags.size() and GameState.has_flag(shard_flags[i])


func lit_panes() -> int:
	var lit := 0
	for i in shard_flags.size():
		if is_lit(i):
			lit += 1
	return lit


func _make_glass(hollow: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("vision", VISION)
	material.set_shader_parameter("hollow", hollow)
	material.set_shader_parameter("size", Vector2(_hole.size.x, _hole.size.y) * height)
	material.set_shader_parameter("awake", 0.0 if is_locked() else 1.0)
	_glass.append(material)
	return material


## Фигура в зеркале снимается отдельной камерой: в своём мире, на прозрачном.
func _build_view() -> void:
	var pane := Vector2(_hole.size.x, _hole.size.y) * height
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.size = Vector2i(roundi(PIXELS * pane.x / pane.y), PIXELS)
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_camera = Camera3D.new()
	_camera.environment = Environment.new()
	_camera.environment.background_mode = Environment.BG_COLOR
	_camera.environment.background_color = Color(0, 0, 0, 0)
	_camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_camera.environment.ambient_light_color = Color(0.26, 0.33, 0.46)
	_camera.environment.ambient_light_energy = 0.35
	_view.add_child(_camera)
	# Взгляд — от пояса: фигура занимает нижнюю половину стекла.
	var eye := Vector3(0.0, 1.5, 7.0)
	_camera.position = eye
	_camera.set_frustum(pane.y, Vector2(0.0, pane.y * 0.5 - eye.y), eye.z, 20.0)
	for lamp: Array in [[Vector3(-40.0, 140.0, 0.0), 0.55, COLD], [Vector3(-20.0, -50.0, 0.0), 0.1, Color(1.0, 0.75, 0.5)]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = lamp[0]
		sun.light_energy = lamp[1]
		sun.light_color = lamp[2]
		_view.add_child(sun)
	for material in _glass:
		material.set_shader_parameter("figure", _view.get_texture())


func _process(delta: float) -> void:
	_t += delta
	var count := lit_panes() if preview_count < 0 else preview_count
	var share := float(count) / PANES
	var awake := 0.0 if is_locked() else 1.0
	var breath := 1.0 + 0.14 * sin(_t * 0.7) + 0.06 * sin(_t * 1.9)
	_light.light_energy = (0.5 + 1.6 * share + 1.4 * awake) * breath
	var hero := get_tree().get_first_node_in_group(&"player") as Player
	if hero == null:
		return
	var away := absf(hero.global_position.x - global_position.x)
	_look_up(away)
	var wanted := 1.0 if _reflection and away < SEEN_FROM else 0.0
	_seen = move_toward(_seen, wanted, delta * (0.8 if wanted > 0.0 else 1.6))
	for material in _glass:
		material.set_shader_parameter("seen", smoothstep(0.0, 1.0, _seen))
		material.set_shader_parameter("share", share)
	for i in PANES:
		_panes[i].set_instance_shader_parameter(&"lit", 1.0 if i < count else 0.0)
	if _reflection:
		if _seen <= 0.0 and wanted <= 0.0 and not get_overlapping_bodies().has(_hero):
			_forget()
		else:
			_mimic(delta)


## Камера отходит тем дальше, чем ближе герой: зеркало встаёт во весь рост.
func _look_up(away: float) -> void:
	if _rig == null:
		_rig = get_tree().get_first_node_in_group(&"camera_rig") as CameraRig
		if _rig == null:
			return
	var k := smoothstep(VISTA_FAR, VISTA_NEAR, away)
	_rig.vista(VISTA_LIFT * k, lerpf(1.0, VISTA_ZOOM, k))


## Отражение повторяет героя — позу, шаг, оружие. Герой замер — оно поворачивается и смотрит ему в лицо.
func _mimic(delta: float) -> void:
	_still = 0.0 if absf(_hero.velocity.x) > 0.2 else _still + delta
	var to := PI * 0.5 * _hero.facing
	if _still > 1.1:
		to = 0.0
	_turn = lerp_angle(_turn, to, 1.0 - exp(-delta * (2.2 if _still > 1.1 else 9.0)))
	# Сам герой стоит между зрителем и стеклом, поэтому отражение — чуть в стороне, но всегда в раме.
	var side := 0.42 if _hero.global_position.x < global_position.x else -0.42
	var x := clampf((_hero.global_position.x - global_position.x) * 0.25, -0.35, 0.35) + side
	_reflection.position.x = lerpf(_reflection.position.x, clampf(x, -0.5, 0.5), 1.0 - exp(-delta * 2.5))
	_reflection.rotation.y = _turn - PI * 0.5
	var from := _hero.model.skeleton
	var onto := _reflected.skeleton
	for i in mini(from.get_bone_count(), onto.get_bone_count()):
		onto.set_bone_pose(i, from.get_bone_pose(i))
	_frame += 1
	if _frame % EVERY == 0:
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _forget() -> void:
	_reflection.queue_free()
	_reflection = null
	_reflected = null


func _on_body_entered(body: Node3D) -> void:
	super(body)
	if body is Player and lit_panes() > 0 and _reflection == null:
		_hero = body
		_reflection = _hero.make_silhouette(_hero.held_weapon(), true)
		_view.add_child(_reflection)
		_reflected = _reflection.find_children("*", "HeroModel", true, false).front() as HeroModel
		_reflected.anim.active = false
		_reflected.show_age(_hero.stats.current_age + YEARS_WHOLE * lit_panes() / PANES, HeroOrigin.build_of(GameState.hero_origin))
		_reflection.position = Vector3(0.0, 0.02, 0.0)
