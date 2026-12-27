class_name OriginGear
extends Interactable
## Вещи героя в хижине (§8.9): он просыпается в одной рубахе, а его одежда и оружие ждут у очага — у каждого
## происхождения свои (HeroOrigin.gear). Есть доспех на тело — висят на стойке, иначе сохнут на перекладине.
## Взял — вещи в сумке, оружие в пустых руках (иначе тоже в сумке), и игра учит надеть остальное (Lessons.WEAR). Комната без происхождения (тесты,
## сохранения до этого правила) — пусто. Стойка остаётся и потом.

const WOOD := Color(0.19, 0.125, 0.075)
## Перекладина стойки — на высоте рук вещей в T-позе; перекладина для штанов — выше, они висят за пояс.
const ARMS_Y := 1.36
const RAIL_Y := 1.74
const WAIST_Y := 0.95

## Где вещи стоят в глубину: сам узел — на дорожке героя.
@export var depth := -1.05
## Где герой вспомнит о вещах, если прошёл мимо: x в комнате, у двери.
@export var remind_x := 3.4
@export_multiline var remind_line := "«В одной рубахе — в огонь?.. Вещи у очага.»"

var _origin: HeroOrigin
var _hung: Node3D
var _light: OmniLight3D
var _sheen: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	super()
	_origin = HeroOrigin.by_id(GameState.hero_origin)
	enabled = _origin != null and GameState.has_flag(GameState.GEAR_WAITS)
	set_process(enabled)
	if _origin == null:
		queue_free()
		return
	var on_stand := _origin.gear().any(func(id: StringName) -> bool: return ArmorData.by_id(id).slot == &"body")
	_stand(on_stand)
	if not enabled:
		return
	prompt = "Взять снаряжение" if _origin.weapon_id != &"" else "Взять одежду"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 2.0, 2.0)
	shape.shape = box
	shape.position.y = 1.0
	add_child(shape)
	_hang(on_stand)
	var line := SayLine.new()
	line.text = remind_line
	line.until_flag = GameState.GEAR_TAKEN
	line.position.x = remind_x - position.x
	add_child(line)


func _stand(on_stand: bool) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = WOOD
	wood.roughness = 0.9
	if on_stand:
		_bar(wood, Vector3(0, 0, depth - 0.02), Vector3(0, 1.62, depth - 0.02), 0.035)
		_bar(wood, Vector3(-0.70, ARMS_Y, depth - 0.02), Vector3(0.70, ARMS_Y, depth - 0.02), 0.026)
		_bar(wood, Vector3(-0.34, 0.03, depth), Vector3(0.34, 0.03, depth), 0.035)
		_bar(wood, Vector3(0, 0.03, depth - 0.3), Vector3(0, 0.03, depth + 0.3), 0.035)
	else:
		for x: float in [-0.52, 0.52]:
			_bar(wood, Vector3(x, 0, depth - 0.14), Vector3(x, RAIL_Y + 0.12, depth), 0.03)
			_bar(wood, Vector3(x, 0, depth + 0.16), Vector3(x, RAIL_Y + 0.12, depth), 0.03)
		_bar(wood, Vector3(-0.66, RAIL_Y, depth), Vector3(0.66, RAIL_Y, depth), 0.026)


func _bar(wood: Material, from: Vector3, to: Vector3, radius: float) -> void:
	var made := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from.distance_to(to)
	mesh.radial_segments = 8
	mesh.material = wood
	made.mesh = mesh
	add_child(made)
	var along := (to - from).normalized()
	made.position = (from + to) * 0.5
	made.basis = Basis(Quaternion(Vector3.UP, along)) if absf(along.y) < 0.999 else Basis.IDENTITY


## Вещи — те же модели, что сядут на героя: в покое они стоят в T-позе, как на вешалке.
func _hang(on_stand: bool) -> void:
	_hung = Node3D.new()
	add_child(_hung)
	_hung.position = Vector3(0, 0.0 if on_stand else RAIL_Y - WAIST_Y, depth + 0.02)
	_sheen = StandardMaterial3D.new()
	_sheen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sheen.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for id in _origin.gear():
		var look := ArmorData.by_id(id).look
		if look != "" and ResourceLoader.exists(look):
			_hung.add_child((load(look) as PackedScene).instantiate())
	var weapon := WeaponData.by_id(_origin.weapon_id) if _origin.weapon_id != &"" else null
	if weapon and weapon.model:
		# Остриём в пол, прислонено к стойке.
		var lean := Node3D.new()
		_hung.add_child(lean)
		lean.position = Vector3(0.50, 0.93, 0.16)
		lean.rotation = Vector3(-0.10, 0.5, 0.16)
		var blade := weapon.model.instantiate() as Node3D
		lean.add_child(blade)
		blade.transform = Transform3D(Basis(Vector3.RIGHT, PI), Vector3.ZERO) * weapon.model_transform
	for node in _hung.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_overlay = _sheen
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.8, 0.55)
	_light.omni_range = 2.4
	_light.position = Vector3(0.0, 1.25, depth + 0.95)
	add_child(_light)
	_process(0.0)


## Тот же блик, что у находок (ItemPickup): «это можно взять».
func _process(delta: float) -> void:
	_t += delta
	var k := 0.5 + 0.5 * sin(_t * TAU / ItemPickup.GLINT_PERIOD)
	_sheen.albedo_color = ItemPickup.GLINT_COLOR * (0.02 + 0.13 * k)
	_light.light_energy = 0.7 + 0.9 * k


func interact(by: Player) -> void:
	enabled = false
	set_process(false)
	var taken := GameState.take_gear()
	if _origin.weapon_id != &"" and GameState.weapon_id == &"":
		by.equip(_origin.weapon_id)
	Events.pack_found.emit("Снаряжение" if _origin.weapon_id != &"" else "Одежда", taken)
	_hung.queue_free()
	_light.queue_free()
	by.remove_interactable(self)
