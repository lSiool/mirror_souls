class_name CandleFlames
extends Node3D
## Живые огоньки на свечах подсвечника или люстры: по одному на фитиль, общий мерцающий свет.
## Точки фитилей меряет сборка модели (tools/props/village/build_village_props.py, `flames` в `_materials.json`).

const FLAME := preload("res://effects/fire/candle_flame.gdshader")
const COLOR := Color(1.0, 0.65, 0.35)

## Фитили в пространстве узла, м.
@export var wicks := PackedVector3Array()
## Высота огонька, м.
@export var flame_height := 0.075
@export var light_energy := 1.2
@export var light_range := 5.0

var _light: OmniLight3D
var _t := 0.0


func _ready() -> void:
	var middle := Vector3.ZERO
	for i in wicks.size():
		var fire := ShaderMaterial.new()
		fire.shader = FLAME
		fire.set_shader_parameter("seed", global_position.x * 3.0 + i * 1.7)
		var quad := QuadMesh.new()
		quad.size = Vector2(flame_height * 0.55, flame_height)
		quad.center_offset = Vector3(0.0, flame_height * 0.47, 0.0)
		quad.material = fire
		var flame := MeshInstance3D.new()
		flame.mesh = quad
		flame.position = wicks[i]
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(flame)
		middle += wicks[i] / wicks.size()
	_t = global_position.x
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.omni_range = light_range
	_light.position = middle + global_basis.inverse() * Vector3(0.0, 0.3, 0.7)      # к камере, как бы ни стоял подсвечник
	add_child(_light)
	_process(0.0)


func _process(delta: float) -> void:
	_t += delta
	_light.light_energy = light_energy * (1.0 + 0.06 * sin(_t * 9.0) + 0.05 * sin(_t * 3.7))
