class_name EarthBurst
extends Node3D
## Тяжёлый шаг врезался в землю: пласты вокруг ступни встают дыбом и оседают, комья летят (таран Кузнеца, §6.3).

const EARTH := Color(0.13, 0.09, 0.06)
const SLABS := 9


static func spawn(parent: Node, at: Vector3, power: float) -> void:
	var burst := EarthBurst.new()
	parent.add_child(burst)
	burst.global_position = at
	burst._raise(power)


func _raise(power: float) -> void:
	var earth := StandardMaterial3D.new()
	earth.albedo_color = EARTH
	earth.roughness = 1.0
	for i in SLABS:
		var ang := TAU * i / SLABS + randf() * 0.4
		var slab := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(randf_range(0.1, 0.2), 0.05, randf_range(0.12, 0.2)) * power
		slab.mesh = box
		slab.material_override = earth
		add_child(slab)
		var out := Vector3(sin(ang), 0.0, cos(ang)) * power
		slab.position = out * 0.2 + Vector3(0.0, -0.08 * power, 0.0)
		slab.rotation.y = ang
		var tween := slab.create_tween()
		tween.set_parallel()
		tween.tween_property(slab, "position", out * 0.27 + Vector3(0.0, 0.05 * power, 0.0), 0.06)
		tween.tween_property(slab, "rotation:x", -randf_range(0.6, 1.1), 0.06)
		tween.chain().tween_interval(0.25)
		tween.chain().tween_property(slab, "position:y", -0.12 * power, 0.7)
	var clods := HitSpark.new()
	clods.amount = int(26 * power)
	clods.lifetime = 0.75
	clods.spread = 42.0
	clods.gravity = Vector3(0, -11, 0)
	clods.initial_velocity_min = 1.6 * power
	clods.initial_velocity_max = 4.2 * power
	clods.scale_amount_min = 0.3 * power
	clods.scale_amount_max = 1.2 * power
	clods.color = EARTH
	clods.position.y = 0.05
	add_child(clods)
	clods.emitting = true
	create_tween().tween_callback(queue_free).set_delay(1.2)
