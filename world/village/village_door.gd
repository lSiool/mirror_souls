class_name VillageDoor
extends Marker3D
## Откуда крестьяне приходят и куда уходят (§8.3): соседняя комната (leads_to) или свой дом (house).
## Пока в доме кто-то есть, в окне горит свет.

const WARM := Color(1.0, 0.62, 0.3)

## Комната за дверью — та же, что в VillagerData.plan.
@export var leads_to: StringName
## Имя дома — VillagerData.plan.home.
@export var house: StringName
## Окно дома относительно двери: стекло, которое светится. Ноль — светится только щель у двери (часовня).
@export var window := Vector3.ZERO

var inside := 0:
	set(value):
		inside = value
		if _glow:
			_glow.visible = inside > 0

var _glow: Node3D


func _ready() -> void:
	if house == &"":
		return
	_glow = Node3D.new()
	_glow.name = &"Glow"
	_glow.visible = false
	add_child(_glow)
	var light := OmniLight3D.new()
	light.light_color = WARM
	light.light_energy = 1.0
	light.omni_range = 4.0
	light.position = window + Vector3(0.0, 0.0, 0.7) if window != Vector3.ZERO else Vector3(0.0, 1.6, 0.4)
	_glow.add_child(light)
	if window == Vector3.ZERO:
		return
	var glass := StandardMaterial3D.new()
	glass.albedo_color = WARM
	glass.emission_enabled = true
	glass.emission = WARM
	glass.emission_energy_multiplier = 2.2
	var pane := BoxMesh.new()
	pane.size = Vector3(0.6, 0.7, 0.05)
	pane.material = glass
	var look := MeshInstance3D.new()
	look.mesh = pane
	look.position = window
	_glow.add_child(look)
