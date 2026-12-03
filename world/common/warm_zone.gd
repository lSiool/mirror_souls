class_name WarmZone
extends Area3D
## Тепло у огня (§8.2): в холодной комнате (Room.climate = cold) герой рядом с костром согревается —
## холод не действует, пока он здесь и ещё Player.WARM_TIME секунд после. Перебежки от огня к огню.
## Костёр зона строит сама (campfire); выключить — если огонь рядом уже есть (жаровня, очаг).

const LAYER_PLAYER := 1 << 1

@export var size := Vector3(5.0, 3.0, 4.4)
## Сложить костёр посреди зоны.
@export var campfire := true


func _ready() -> void:
	collision_layer = 0
	collision_mask = LAYER_PLAYER
	monitorable = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	add_child(shape)
	if campfire:
		_build_campfire()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		body.warm_zones += 1


func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		body.warm_zones = maxi(body.warm_zones - 1, 0)
		body.warmth = Player.WARM_TIME


## Поленья крест-накрест и огонь над ними — в глубине кадра, чтобы не стоять в нём.
func _build_campfire() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.16, 0.1, 0.06)
	wood.roughness = 0.9
	for i in 3:
		var log_mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.9, 0.14, 0.14)
		box.material = wood
		log_mesh.mesh = box
		log_mesh.position = Vector3(0.0, 0.08 + 0.05 * i, -1.2)
		log_mesh.rotation = Vector3(0.0, i * 1.05, 0.12 * (i - 1))
		add_child(log_mesh)
	var fire := FireSpot.new()
	fire.size = Vector3(0.9, 1.3, 0.5)
	fire.light_energy = 1.8
	fire.light_range = 7.0
	fire.position = Vector3(0.0, 0.1, -1.2)
	add_child(fire)
