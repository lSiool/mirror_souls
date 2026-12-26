class_name TableCandle
extends Node3D
## Свеча на столе: оплывший воск на железном блюдце, живой огонь (Flame) и мерцающий тёплый свет. Начало узла — на столешнице.

@export var height := 0.15
@export var light_energy := 0.75
@export var light_range := 3.2

var _light: OmniLight3D
var _t := 0.0


func _ready() -> void:
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.09, 0.08, 0.075)
	iron.roughness = 0.6
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color(0.78, 0.68, 0.5)
	wax.emission_enabled = true
	wax.emission = Color(0.9, 0.45, 0.16)
	wax.emission_energy_multiplier = 0.25
	_piece(0.062, 0.05, 0.014, 0.007, iron)
	_piece(0.027, 0.036, 0.02, 0.022, wax)
	_piece(0.02, 0.024, height, 0.012 + height * 0.5, wax)
	var flame := Flame.make(Vector2(0.045, 0.1), &"fire", Vector3.ZERO, &"torch")
	flame.position.y = height + 0.008
	add_child(flame)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.66, 0.34)
	_light.light_energy = light_energy
	_light.omni_range = light_range
	_light.position = Vector3(0.0, height + 0.32, 0.12)
	add_child(_light)


func _process(delta: float) -> void:
	_t += delta
	_light.light_energy = light_energy * (1.0 + 0.07 * sin(_t * 11.0 + position.x) + 0.05 * sin(_t * 4.1))


func _piece(top: float, bottom: float, tall: float, y: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = tall
	mesh.radial_segments = 14
	mesh.rings = 1
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position.y = y
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
