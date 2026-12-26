class_name WallLantern
extends Node3D
## Фонарь на железном крюке: начало узла — у столба, крюк идёт вдоль +X, лампа (tools/props/smith/cut_lantern.py) висит на его конце.
## Стекло светится, свет мерцает.

const LAMP := preload("res://assets/props/smith/prop_smith_lantern.glb")
const COLOR := Color(1.0, 0.62, 0.3)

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
	var lamp := LAMP.instantiate() as Node3D
	lamp.position = Vector3(reach - 0.018, 0.012, 0.0)
	add_child(lamp)
	for part: MeshInstance3D in lamp.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(i) as StandardMaterial3D
			if material.resource_name == "glass":
				_glass = material.duplicate()
				_glass.emission_enabled = true
				_glass.emission = COLOR
				_glass.emission_texture = _glass.albedo_texture
				_glass.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				part.set_surface_override_material(i, _glass)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.omni_range = light_range
	_light.position = lamp.position + Vector3(0.0, -0.3, 0.12)
	add_child(_light)
	_process(0.0)


func _process(delta: float) -> void:
	_t += delta
	var flicker := 1.0 + 0.06 * sin(_t * 9.0 + position.x) + 0.05 * sin(_t * 3.7)
	_light.light_energy = light_energy * flicker
	if _glass:
		_glass.emission_energy_multiplier = 3.0 * flicker


func _bar(size: Vector3, at: Vector3, tilt: float, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation.z = tilt
	add_child(node)
