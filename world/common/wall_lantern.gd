class_name WallLantern
extends Node3D
## Фонарь на железном крюке: начало узла — у столба, крюк идёт вдоль +X, лампа висит на его конце.
## Две модели автора: квадратная со свечой и круглая масляная (tools/props/smith/fix_lanterns.py). Внутри живой огонёк, свет мерцает.

enum Kind { SQUARE, ROUND }

const LAMPS: Array[PackedScene] = [preload("res://assets/props/smith/prop_lantern_square.glb"), preload("res://assets/props/smith/prop_lantern_round.glb")]
const FLAME := preload("res://effects/fire/candle_flame.gdshader")
const COLOR := Color(1.0, 0.62, 0.3)

@export var kind := Kind.SQUARE
@export var reach := 0.3
@export var light_energy := 1.5
@export var light_range := 4.5

var _light: OmniLight3D
var _glass: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.09, 0.08, 0.075)
	iron.roughness = 0.6
	_bar(Vector3(0.012, 0.16, 0.035), Vector3(0.006, -0.03, 0.0), 0.0, iron)
	_bar(Vector3(reach + 0.02, 0.018, 0.018), Vector3(reach * 0.5, 0.0, 0.0), 0.0, iron)
	_bar(Vector3(reach * 0.62, 0.014, 0.014), Vector3(reach * 0.27, -0.055, 0.0), 0.42, iron)
	_bar(Vector3(0.014, 0.05, 0.014), Vector3(reach, 0.016, 0.0), 0.0, iron)
	var lamp := LAMPS[kind].instantiate() as Node3D
	lamp.position = Vector3(reach - 0.018, 0.012, 0.0)
	add_child(lamp)
	for part: MeshInstance3D in lamp.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(i) as StandardMaterial3D
			if material.resource_name == "glass":
				_glass = material.duplicate()
				_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
				_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED      # свой свет в ладони от стекла выжигал его добела
				part.set_surface_override_material(i, _glass)
	var wick := (lamp.find_child("Flame") as Node3D).position
	var fire := ShaderMaterial.new()
	fire.shader = FLAME
	fire.set_shader_parameter("seed", position.x * 3.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.03, 0.055)
	quad.center_offset = Vector3(0.0, 0.026, 0.0)
	quad.material = fire
	var flame := MeshInstance3D.new()
	flame.mesh = quad
	flame.position = lamp.position + wick
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.omni_range = light_range
	_light.position = lamp.position + wick + basis.inverse() * Vector3(0.0, 0.03, 0.12)      # к камере, куда бы ни смотрел крюк
	add_child(_light)
	_process(0.0)


func _process(delta: float) -> void:
	_t += delta
	var flicker := 1.0 + 0.06 * sin(_t * 9.0 + position.x) + 0.05 * sin(_t * 3.7)
	_light.light_energy = light_energy * flicker
	if _glass:
		_glass.albedo_color = Color(COLOR * 0.75 * flicker, 1.0)


func _bar(size: Vector3, at: Vector3, tilt: float, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation.z = tilt
	add_child(node)
