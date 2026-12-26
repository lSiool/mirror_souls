class_name TruthMirror
extends Node3D
## Зеркало правды (§8.14): складень с живым стеклом. Почти всегда — обычное зеркало: комната в нём отражается по-настоящему
## (вторая камера за стеклом). Когда к нему подходит стекольщик (NpcModel, wakes), отражение ненадолго тонет во мгле,
## и в ней проносится душа. Видно слабо: намёк, а не событие.

const MODEL := "res://assets/props/truth_mirror/prop_truth_mirror.glb"
const SOUL := "res://assets/props/truth_mirror/mirror_soul.png"
const GROUP := &"truth_mirror"
## Высота картинки отражения и раз во сколько кадров она обновляется: стекло на экране маленькое.
const PIXELS := 480
const EVERY := 2
## Толщина решётки перед стеклом, м.
const SKIP := 0.06
## Сколько отражения съедает мгла и насколько видна душа.
const MIST := 0.8
const SOUL_SEEN := 0.55
## Через сколько секунд после прихода стекольщика.
const DELAY := Vector2(1.5, 4.0)

## Высота складня, м; дно — в точке узла, лицом к +Z.
@export var height := 2.0

var _glass: MeshInstance3D
var _pane := Vector2.ONE
var _material: ShaderMaterial
var _view: SubViewport
var _camera: Camera3D
var _frame := 0
var _stir: Tween


func _ready() -> void:
	add_to_group(GROUP)
	if not ResourceLoader.exists(MODEL):
		return
	var body: Node3D = (load(MODEL) as PackedScene).instantiate()
	body.scale = Vector3.ONE * height
	add_child(body)
	_glass = body.find_child("Glass", true, false) as MeshInstance3D
	var box := _glass.get_aabb()
	_pane = Vector2(box.size.x, box.size.y) * height
	_material = ShaderMaterial.new()
	_material.shader = preload("res://world/common/truth_mirror.gdshader")
	_material.set_shader_parameter("size", _pane)
	_material.set_shader_parameter("soul", load(SOUL))
	_glass.material_override = _material
	_view = SubViewport.new()
	_view.size = Vector2i(roundi(PIXELS * _pane.x / _pane.y), PIXELS)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.positional_shadow_atlas_size = 0
	add_child(_view)
	_camera = Camera3D.new()
	_camera.attributes = CameraAttributesPractical.new()
	_view.add_child(_camera)
	_material.set_shader_parameter("reflection", _view.get_texture())


func _process(_delta: float) -> void:
	if _view == null:
		return
	_frame += 1
	if _frame % EVERY == 0:
		_reflect()


## Камера отражения: на месте зрителя, перевёрнутого через стекло; окно её взгляда — ровно стекло.
func _reflect() -> void:
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return
	var middle := _glass.to_global(_glass.get_aabb().get_center())
	if not eye.is_position_in_frustum(middle):
		return
	var facing := global_basis.z.normalized()
	var away := (eye.global_position - middle).dot(facing)
	if away < 0.1:
		return
	_camera.global_transform = Transform3D(Basis(-global_basis.x.normalized(), Vector3.UP, -facing), eye.global_position - 2.0 * away * facing)
	var to_pane := middle - _camera.global_position
	# чуть дальше стекла: решётка перед ним в отражение не попадает
	var grow := (away + SKIP) / away
	_camera.set_frustum(_pane.y * grow, Vector2(to_pane.dot(_camera.global_basis.x), to_pane.y) * grow, away + SKIP, away + 40.0)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Подошёл стекольщик: чуть погодя за стеклом кто-то пролетит.
func stir() -> void:
	if _material == null or (_stir and _stir.is_running()):
		return
	var way := 1.0 if randf() < 0.5 else -1.0
	var rise := randf_range(-0.25, 0.25)
	var high := _pane.y * randf_range(-0.05, 0.05)
	var reach := _pane.x * 0.5 + 0.45
	_material.set_shader_parameter("soul_way", way)
	_material.set_shader_parameter("soul_tilt", -rise * way)
	_material.set_shader_parameter("soul_seen", SOUL_SEEN)
	_stir = create_tween()
	_stir.tween_interval(randf_range(DELAY.x, DELAY.y))
	_stir.tween_method(_set_beyond, 0.0, MIST, 1.8).set_trans(Tween.TRANS_SINE)
	_stir.tween_method(func(t: float) -> void:
		_material.set_shader_parameter("soul_at", Vector2(way * reach * t, high - rise * t * reach + 0.05 * sin(t * 3.0))), -1.0, 1.0, 1.9)
	_stir.tween_method(_set_beyond, MIST, 0.0, 2.6).set_trans(Tween.TRANS_SINE)


func _set_beyond(value: float) -> void:
	_material.set_shader_parameter("beyond", value)
