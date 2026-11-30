class_name WeaponRack
extends Interactable
## Стойка с оружием (тест-комната, 2026-11-30): всё оружие со стойки — в инвентарь, в руку — следующее по кругу
## после того, что сейчас в руке. «Найдено» — только в первый раз для каждого. Места нового оружия в мире
## (сундуки, торговцы, враги) — позже, вместе с историей.

## Оружие на стойке (id — data/weapons/<id>.tres, GameState.WEAPONS).
@export var weapons: Array[StringName] = [&"greatsword", &"axe", &"dagger", &"torch"]


func _ready() -> void:
	super()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 2.2, 2.0)
	shape.shape = box
	shape.position.y = 1.1
	add_child(shape)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.32, 0.22, 0.14)
	# Рама: две стойки и две перекладины, оружие стоит у нижней перекладины, прислонено к верхней.
	for x in [-0.95, 0.95]:
		_box(Vector3(0.1, 1.6, 0.1), Vector3(x, 0.8, -0.3), wood)
	_box(Vector3(2.0, 0.08, 0.1), Vector3(0.0, 1.45, -0.3), wood)
	_box(Vector3(2.0, 0.08, 0.3), Vector3(0.0, 0.12, -0.2), wood)
	for i in weapons.size():
		var weapon := WeaponData.by_id(weapons[i])
		if weapon == null:
			continue
		var mat := StandardMaterial3D.new()
		mat.albedo_color = weapon.look_color if weapon.look_color.a > 0.0 else Color(0.6, 0.6, 0.62)
		var length := 1.1 * weapon.look_scale.y
		var x := -0.7 + 1.4 * i / maxf(weapons.size() - 1, 1)
		var blade := _box(Vector3(0.08 * weapon.look_scale.x, length, 0.05), Vector3(x, 0.16 + length * 0.5, -0.2), mat)
		blade.rotation.x = -0.12
	_update_prompt()


func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mesh.mesh = box
	mesh.position = at
	add_child(mesh)
	return mesh


## Следующее оружие после того, что в руке (или первое).
func next_weapon() -> StringName:
	if weapons.is_empty():
		return &""
	var at := weapons.find(GameState.weapon_id)
	return weapons[(at + 1) % weapons.size()]


func interact(by: Player) -> void:
	for id in weapons:
		if GameState.item_count(id) == 0:
			GameState.own_weapon(id)
			Events.item_found.emit(id)
	by.equip(next_weapon())
	_update_prompt()


func _update_prompt() -> void:
	var id := next_weapon()
	prompt = "Взять со стойки: %s" % ItemCatalog.display_name(id) if id != &"" else "Стойка пуста"
