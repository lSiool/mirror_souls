class_name MenuScene
extends Node3D
## Живой фон главного меню (§8.12): герой на обрыве над своей деревней, вдали — замок конца игры. Неподвижный мир
## запечён в assets/ui/menu_scene/ (tools/ui/menu_scene/build_menu_scene.gd), здесь — то, что движется: камера, герой,
## ткань, крылья мельницы, колесо копра. Ставит MenuBackdrop в свой SubViewport.

const ART := "res://assets/ui/menu_scene/"
const EYE := Vector3(0.0, 1.72, 6.0)
const TILT := -0.023
const FOV := 38.0
## Герой и ткань: на них светит ещё и контровой свет (слой 3).
const NEAR := 1 | 4
const CLOTHS := {
	&"hood": {&"color": Color(0.35, 0.285, 0.245), &"trim": Color(0.35, 0.285, 0.245), &"torn": 0.04, &"weave": Vector2(230, 150),
		&"through": Color(0.03, 0.025, 0.025), &"fps": 3.0},
	&"cloak": {&"color": Color(0.33, 0.265, 0.225), &"trim": Color(0.38, 0.31, 0.26), &"torn": 0.11, &"torn_side": 0.03,
		&"weave": Vector2(170, 210), &"through": Color(0.05, 0.035, 0.035), &"folds": 5.0},
	&"banner": {&"color": Color(0.40, 0.07, 0.062), &"trim": Color(0.56, 0.46, 0.33), &"torn": 0.30, &"torn_side": 0.12,
		&"weave": Vector2(120, 210), &"through": Color(0.30, 0.035, 0.028), &"emblem": 1.0},
}

var camera: Camera3D
var _time := 0.0
var _wheels: Array[Node] = []


## Что загрузить заранее, в потоке: сцена большая, меню её не ждёт.
static func files() -> PackedStringArray:
	var made := PackedStringArray([ART + "menu_world.scn", ART + "noise.res"])
	for cloth: StringName in CLOTHS:
		made.append(ART + cloth + ".res")
	return made


func _ready() -> void:
	add_child((load(ART + "menu_world.scn") as PackedScene).instantiate())
	# Даль — своим слоем: просвет светит на неё слабее, иначе лес и крыши будто в снегу.
	for root in find_children("*", "Node3D", true, false):
		if root.is_in_group(&"menu_far"):
			for node: Node in [root] + root.find_children("*", "GeometryInstance3D", true, false):
				if node is GeometryInstance3D:
					(node as GeometryInstance3D).layers = 2
		if root.is_in_group(&"menu_sails"):
			_wheels.append(root)
	for part in make_hero(self).find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).layers = NEAR
	for cloth: StringName in CLOTHS:
		_cloth(cloth)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.1
	camera.far = 2200.0
	add_child(camera)
	camera.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ShaderMaterial.new()
	shade.shader = preload("res://effects/ui/menu_scene/veil.gdshader")
	veil.material = shade
	layer.add_child(veil)
	_process(0.0)


func _process(delta: float) -> void:
	_time += delta
	# Камера дышит: сдвиг в сантиметры, но ближнее едет относительно дальнего — видна глубина.
	camera.position = EYE + Vector3(sin(_time * 0.23) * 0.10, sin(_time * 0.31) * 0.03, sin(_time * 0.17) * 0.06)
	camera.rotation = Vector3(TILT, -sin(_time * 0.23) * 0.004, 0.0)
	for wheel in _wheels:
		(wheel as Node3D).rotate_object_local(Vector3.FORWARD, delta * 0.22)


## Безымянный герой спиной к нам. Плащ и капюшон посчитаны по этой позе (build_cloth.py): сменил позу — пересчитать.
static func make_hero(parent: Node3D) -> HeroModel:
	var turn := Node3D.new()
	parent.add_child(turn)
	turn.position.y = -0.02
	turn.rotation.y = PI * 0.5 - 0.22
	var hero := HeroModel.new()
	hero.hero_body = true
	turn.add_child(hero)
	hero.dress({&"body": &"armor_militia_leather", &"hands": &"armor_militia_bracers", &"legs": &"armor_militia_boots"})
	hero.show_age(24.0)
	var sword := WeaponData.by_id(&"sword")
	if sword and sword.model:
		var blade := sword.model.instantiate() as Node3D
		# Клинок опущен: остриём к земле.
		blade.transform = Transform3D(Basis(Vector3.RIGHT, PI), Vector3.ZERO) * sword.model_transform
		hero.hand.add_child(blade)
	hero.play(&"Idle", 0.7)
	return hero


## Ткань: точки двигает шейдер по готовым кадрам, сетка нужна только ради номеров точек.
func _cloth(file: StringName) -> void:
	var frames := load(ART + file + ".res") as Texture2D
	var grid: Vector2i = frames.get_meta(&"grid")
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for j in grid.y:
		for i in grid.x:
			points.append(Vector3.ZERO)
			uvs.append(Vector2(float(i) / (grid.x - 1), float(j) / (grid.y - 1)))
			if i < grid.x - 1 and j < grid.y - 1:
				var a := j * grid.x + i
				index.append_array([a, a + 1, a + grid.x, a + 1, a + grid.x + 1, a + grid.x])
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.BACK)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV2] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 6, 8))
	var look := ShaderMaterial.new()
	look.shader = preload("res://effects/ui/menu_scene/cloth.gdshader")
	look.set_shader_parameter(&"frames", frames)
	look.set_shader_parameter(&"grid", grid)
	look.set_shader_parameter(&"grain", load(ART + "noise.res"))
	for key: StringName in CLOTHS[file]:
		look.set_shader_parameter(key, CLOTHS[file][key])
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.material_override = look
	made.layers = NEAR
	add_child(made)
