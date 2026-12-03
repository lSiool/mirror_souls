class_name HeroFigure
extends SubViewportContainer
## Герой на витрине интерфейса (§8.12): своя маленькая сцена с моделью, светом и камерой. Её показывают
## экран снаряжения (EquipmentScreen) и выбор происхождения (OriginSelect). Модель живая — играет клип,
## возраст меняет фигуру так же, как в игре (AgeLook).

## Медленный поворот на витрине выбора, рад/с; 0 — стоит в три четверти.
@export var spin_speed := 0.0

var model: HeroModel
var viewport: SubViewport
var _turn: Node3D
var _start_yaw := 0.0


func _init(figure_size := Vector2(380, 560)) -> void:
	stretch = true
	custom_minimum_size = figure_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.5, 0.6)
	env.environment.ambient_light_energy = 0.6
	viewport.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.6, 0.7, 0.0)
	key.light_energy = 1.3
	key.light_color = Color(1.0, 0.92, 0.82)
	viewport.add_child(key)
	# Холодный контровой свет сзади — силуэт читается на тёмном фоне.
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.3, PI + 0.6, 0.0)
	rim.light_energy = 1.6
	rim.light_color = Color(0.6, 0.75, 1.0)
	viewport.add_child(rim)
	var camera := Camera3D.new()
	camera.fov = 30.0
	camera.position = Vector3(0.0, 1.0, 4.2)
	camera.rotation.x = -0.04
	viewport.add_child(camera)
	# Модель смотрит вправо (+X); разворачиваем её к камере в три четверти.
	_turn = Node3D.new()
	_start_yaw = -PI * 0.5 + 0.55
	_turn.rotation.y = _start_yaw
	viewport.add_child(_turn)
	model = HeroModel.new()
	model.hero_body = true
	_turn.add_child(model)


func _process(delta: float) -> void:
	if spin_speed != 0.0:
		_turn.rotation.y += spin_speed * delta
	elif _turn.rotation.y != _start_yaw:
		_turn.rotation.y = _start_yaw


## Фигура по возрасту и телосложению, как у героя в игре (HeroModel.update).
func show_age(age: float, build := &"medium") -> void:
	model.show_age(age, build)


## Надетое на витрине: ячейка → id брони (GameState.armor_slots или HeroOrigin.armor).
func dress(slots: Dictionary) -> void:
	model.dress(slots)


## Оружие в руке витрины без героя: модель оружия или коробка-клинок, как у PlayerArms.set_weapon.
func hold(weapon: WeaponData) -> void:
	if model.hand == null:
		return
	for old in model.hand.get_children():
		old.free()
	model.hand.visible = weapon != null
	if weapon == null:
		return
	if weapon.model:
		var look := weapon.model.instantiate() as Node3D
		look.transform = weapon.model_transform
		model.hand.add_child(look)
		return
	var blade := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 1.1, 0.05)
	blade.mesh = box
	blade.scale = weapon.look_scale
	blade.position.y = 0.6 * weapon.look_scale.y
	if weapon.look_color.a > 0.0:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = weapon.look_color
		blade.material_override = mat
	model.hand.add_child(blade)
