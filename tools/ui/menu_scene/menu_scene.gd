extends Node3D
## ЧЕРНОВИК фона главного меню (§8.12): герой на обрыве над своей деревней, вдали — замок конца игры. Настоящая сцена:
## глубину даёт расстояние. В игру не подключена — сначала композицию выбирает автор.
## Снимок и ролик (нужен рендер):
## timeout 60 "/c/Program Files/Godot/Godot.exe" --path . res://tools/ui/menu_scene/menu_scene.tscn -- shot=имя [menu]
## … --write-movie out.avi --fixed-fps 30 --path . res://tools/ui/menu_scene/menu_scene.tscn -- seconds=10 menu
## bones — записать точки скелета для build_cloth.py (плащ, знамя).

const HERE := "res://tools/ui/menu_scene/"
const EYE := Vector3(0.0, 1.72, 6.0)
const TILT := -0.023
const FOV := 38.0
const MOON := Vector3(0.262, 0.165, -1.0)
const CASTLE := Vector3(142.0, 16.0, -620.0)
const POLE := Vector3(2.98, 0.0, 0.35)
const BANNER_TURN := 0.5  ## как в build_cloth.py
const HOUSES := {
	&"hut": ["res://assets/props/house_hut/prop_house_hut.glb", PI, -0.427, 0.856],
	&"tall": ["res://assets/props/house_twostorey/prop_house_twostorey.glb", PI * 0.5, -0.496, 0.994],
	&"narrow": ["res://assets/props/house_narrow/prop_house_narrow.glb", PI, -0.492, 0.991],
	&"glass": ["res://assets/props/glassworks_house/prop_glassworks_house.glb", 0.0, -0.466, 0.93],
	&"smith": ["res://assets/props/smith/prop_smith_house.glb", 0.0, 0.0, 0.683],
}

var hero: HeroModel
var camera: Camera3D
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _soft: NoiseTexture2D
var _rock: ShaderMaterial
var _time := 0.0


func _ready() -> void:
	_rng.seed = 7
	_noise.seed = 11
	_noise.fractal_octaves = 5
	_soft = _texture(0.012, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	await _soft.changed
	_materials()
	_sky()
	_cliff()
	var near := get_child_count()
	_valley()
	_village()
	_castle()
	_far_marks()
	# Даль — своим слоем: просвет светит на неё слабее, иначе лес и крыши будто в снегу.
	for i in range(near, get_child_count()):
		for node in [get_child(i)] + get_child(i).find_children("*", "GeometryInstance3D", true, false):
			if node is GeometryInstance3D:
				(node as GeometryInstance3D).layers = 2
	_mist()
	_hero()
	_banner()
	_near()
	_birds()
	_camera()
	_command()


func _process(delta: float) -> void:
	_time += delta
	# Камера дышит: сдвиг в сантиметры, но ближнее едет относительно дальнего — видна глубина.
	if camera:
		camera.position = EYE + Vector3(sin(_time * 0.23) * 0.10, sin(_time * 0.31) * 0.03, sin(_time * 0.17) * 0.06)
		camera.rotation = Vector3(TILT, -sin(_time * 0.23) * 0.004, 0.0)
	for wheel in get_tree().get_nodes_in_group(&"menu_sails"):
		(wheel as Node3D).rotate_object_local(Vector3.FORWARD, delta * 0.22)


# ---------------------------------------------------------------- Материалы

func _texture(frequency: float, type: int, normal := false, ridged := false) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.noise_type = type
	noise.frequency = frequency
	noise.fractal_octaves = 6
	if ridged:
		noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var made := NoiseTexture2D.new()
	made.width = 1024
	made.height = 1024
	made.seamless = true
	made.generate_mipmaps = true
	made.as_normal_map = normal
	made.bump_strength = 10.0
	made.noise = noise
	return made


func _shader(file: String) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = load(HERE + file)
	return made


func _materials() -> void:
	_rock = _shader("rock.gdshader")
	_rock.set_shader_parameter(&"grain", _soft)
	_rock.set_shader_parameter(&"bumps", _texture(0.011, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, true, true))


func _plain(color: Color, rough := 0.9) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.albedo_color = color
	made.roughness = rough
	return made


func _glow(color: Color, power: float) -> StandardMaterial3D:
	var made := _plain(Color.BLACK)
	made.emission_enabled = true
	made.emission = color
	made.emission_energy_multiplier = power
	return made


func _mesh(mesh: Mesh, material: Material, at: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.material_override = material
	made.position = at
	parent.add_child(made)
	return made


# ---------------------------------------------------------------- Свет и небо

func _sky() -> void:
	var look := _shader("sky.gdshader")
	look.set_shader_parameter(&"noise", _soft)
	look.set_shader_parameter(&"moon", MOON)
	var sky := Sky.new()
	sky.sky_material = look
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.47, 0.485, 0.60)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.275, 0.278, 0.335)
	env.fog_density = 0.00175
	env.fog_aerial_perspective = 0.45
	env.fog_sky_affect = 0.12
	env.fog_height = -17.0
	env.fog_height_density = 0.018
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.4
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 0.96
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	# Свет из просвета: сзади-справа, обводит героя, камни и знамя.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.86, 0.87, 1.0)
	moon.light_energy = 1.5
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	add_child(moon)
	moon.light_cull_mask = 1
	moon.look_at_from_position(Vector3(0.75, 0.62, -1.0), Vector3.ZERO)
	var far := DirectionalLight3D.new()
	far.light_color = Color(0.78, 0.80, 1.0)
	far.light_energy = 0.42
	far.light_specular = 0.0
	far.light_cull_mask = 2
	add_child(far)
	far.look_at_from_position(Vector3(0.75, 0.75, -1.0), Vector3.ZERO)
	# Слабый холодный отсвет от камеры: спина героя не чёрная дыра.
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.5, 0.56, 0.78)
	fill.light_energy = 0.34
	add_child(fill)
	fill.look_at_from_position(Vector3(-0.7, 0.7, 1.0), Vector3.ZERO)


# ---------------------------------------------------------------- Обрыв

func _edge(x: float) -> float:
	return -1.25 + _noise.get_noise_2d(x * 26.0, 40.0) * 1.5 - clampf(x - 1.6, 0.0, 4.0) * 0.2 - clampf(-1.5 - x, 0.0, 5.0) * 0.25


func _ground(x: float, z: float) -> float:
	var n := _noise.get_noise_2d(x * 14.0, z * 14.0) * 0.32 + absf(_noise.get_noise_2d(x * 55.0, z * 55.0)) * 0.16
	# под ногами героя ровно, к краям кадра камень поднимается
	var flat := smoothstep(0.45, 1.6, Vector2(x, z * 0.8).length())
	var h := n * flat - 0.02
	h += smoothstep(2.0, 5.5, absf(x)) * 0.55
	h -= smoothstep(1.4, 4.5, z) * 0.35
	var over := _edge(x) - z
	if over > 0.0:
		h -= over * 1.6 + over * over * 5.0
	return h


## Сетка высот: size — сколько клеток, height — высота по месту. Нормали общие, склон не гранёный.
func _field(from: Vector2, to: Vector2, cells: Vector2i, height: Callable) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	var step := (to - from) / Vector2(cells)
	for j in cells.y + 1:
		for i in cells.x + 1:
			var x := from.x + step.x * i
			var z := from.y + step.y * j
			points.append(Vector3(x, height.call(x, z), z))
	var row := cells.x + 1
	for j in cells.y + 1:
		for i in row:
			var l := points[j * row + maxi(i - 1, 0)]
			var r := points[j * row + mini(i + 1, cells.x)]
			var u := points[maxi(j - 1, 0) * row + i]
			var d := points[mini(j + 1, cells.y) * row + i]
			normals.append((d - u).cross(r - l).normalized())
			if i < cells.x and j < cells.y:
				var a := j * row + i
				index.append_array([a, a + 1, a + row, a + 1, a + row + 1, a + row])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made


## Глыба: шар, изломанный шумом; грани — от ступенчатого шума.
func _boulder(size: Vector3, seed_at: float) -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radial_segments = 36
	ball.rings = 20
	var data := ball.get_mesh_arrays()
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p := points[i] * 2.0
		var push := 0.78 + 0.5 * _noise.get_noise_3d(p.x * 45.0 + seed_at, p.y * 45.0, p.z * 45.0)
		push = lerpf(push, snappedf(push, 0.16), 0.65) + 0.08 * _noise.get_noise_3d(p.x * 160.0, p.y * 160.0 + seed_at, p.z * 160.0)
		points[i] = p * push * size * 0.5
	data[Mesh.ARRAY_VERTEX] = points
	var tool := SurfaceTool.new()
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	tool.create_from(raw, 0)
	tool.generate_normals()
	return tool.commit()


func _cliff() -> void:
	_mesh(_field(Vector2(-8, -5), Vector2(8, 5), Vector2i(260, 170), _ground), _rock, Vector3.ZERO)
	# Глыбы по краю и по углам кадра: рама из камня, середина открыта.
	for spot: Array in [[-3.9, -0.6, 1.3], [-3.2, 1.6, 0.8], [-2.3, -1.2, 0.6], [2.2, -1.5, 0.4], [4.3, 0.6, 1.5],
			[-4.7, 0.9, 1.6], [1.55, 1.9, 0.34], [-1.35, 0.9, 0.3], [3.4, 1.7, 0.7], [-1.0, -1.25, 0.28], [0.95, -1.15, 0.32]]:
		var size: float = spot[2]
		var rock := _mesh(_boulder(Vector3(size * _rng.randf_range(1.0, 1.5), size * _rng.randf_range(0.6, 0.95), size), _rng.randf() * 900.0), _rock,
			Vector3(spot[0], _ground(spot[0], spot[1]) + size * 0.12, spot[1]))
		rock.rotation = Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3))


# ---------------------------------------------------------------- Долина

func _land(x: float, z: float) -> float:
	var d := -z
	var h := -24.0 + _noise.get_noise_2d(x * 0.9, z * 0.9) * 6.0 * smoothstep(20.0, 90.0, absf(x - 24.0) + absf(d - 125.0) * 0.6)
	# слева близкий лесистый склон — тёмный фон под строками меню
	h += smoothstep(-18.0, -78.0, x + d * 0.10) * (34.0 + _noise.get_noise_2d(x * 1.4, z * 1.4) * 16.0) * smoothstep(20.0, 70.0, d)
	h += smoothstep(85.0, 230.0, x - d * 0.12) * (30.0 + _noise.get_noise_2d(x, z + 300.0) * 22.0) * smoothstep(60.0, 180.0, d)
	h += smoothstep(170.0, 520.0, d) * (26.0 + _noise.get_noise_2d(x * 0.55, z * 0.55) * 46.0)
	# скала под замком
	var to := Vector2(x - CASTLE.x, z - CASTLE.z).length()
	h = lerpf(h, CASTLE.y + _noise.get_noise_2d(x * 2.0, z * 2.0) * 9.0, smoothstep(170.0, 70.0, to))
	# горы за всем
	var gap := 1.0 - 0.62 * exp(-pow((x / maxf(d, 1.0) - 0.225) / 0.13, 2.0))
	var ridge := 1.0 - absf(_noise.get_noise_2d(x * 0.22, z * 0.22)) * 2.6
	h += smoothstep(700.0, 1150.0, d) * (18.0 + maxf(ridge, 0.0) * 120.0 + _noise.get_noise_2d(x * 1.3, z * 1.3) * 34.0) * gap
	# холм под мельницей
	h += 17.0 * exp(-(pow(x - 119.0, 2.0) + pow(d - 205.0, 2.0)) / 1100.0)
	return h


func _valley() -> void:
	var soil := _shader("rock.gdshader")
	soil.set_shader_parameter(&"grain", _soft)
	soil.set_shader_parameter(&"bumps", _rock.get_shader_parameter(&"bumps"))
	soil.set_shader_parameter(&"tile", 0.02)
	soil.set_shader_parameter(&"depth", 0.7)
	soil.set_shader_parameter(&"shine", 0.02)
	soil.set_shader_parameter(&"dark", Color(0.045, 0.047, 0.05))
	soil.set_shader_parameter(&"light", Color(0.12, 0.115, 0.105))
	soil.set_shader_parameter(&"top", Color(0.10, 0.10, 0.075))
	_mesh(_field(Vector2(-260, -300), Vector2(300, -8), Vector2i(240, 130), _land), soil, Vector3.ZERO)
	_mesh(_field(Vector2(-900, -1500), Vector2(1100, -296), Vector2i(400, 230), _land), soil, Vector3(0, -0.6, 0))
	_firs()


func _fir_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tiers := 11
	for t in tiers:
		var low := 0.10 + 0.86 * t / tiers
		var high := minf(low + 0.17, 1.0)
		var wide := (0.20 * (1.0 - float(t) / tiers) + 0.022) * (1.0 if t % 2 == 0 else 0.84)
		for s in 11:
			var a := TAU * s / 11.0 + t * 0.7
			var b := TAU * (s + 1) / 11.0 + t * 0.7
			var ra := wide * (1.0 + 0.18 * sin(s * 5.0 + t) if s % 2 == 0 else 0.5)
			var rb := wide * (1.0 + 0.18 * sin((s + 1) % 11 * 5.0 + t) if (s + 1) % 11 % 2 == 0 else 0.5)
			tool.add_vertex(Vector3(0, high, 0))
			tool.add_vertex(Vector3(cos(b) * rb, low - rb * 0.25, sin(b) * rb))
			tool.add_vertex(Vector3(cos(a) * ra, low - ra * 0.25, sin(a) * ra))
	tool.generate_normals()
	return tool.commit()


func _firs() -> void:
	var places: Array[Transform3D] = []
	for i in 26000:
		var d := lerpf(30.0, 720.0, pow(_rng.randf(), 1.5))
		var x := _rng.randf_range(-0.72, 0.86) * d
		if Vector2(x - 24.0, d - 128.0).length() < 62.0 + _noise.get_noise_2d(x * 3.0, d * 3.0) * 26.0:
			continue
		if _noise.get_noise_2d(x * 2.2 + 90.0, d * 2.2) < -0.12 or Vector2(x - CASTLE.x, -d - CASTLE.z).length() < 96.0:
			continue
		if (d < 80.0 and x > -20.0) or (d < 165.0 and x > -34.0 and x < 84.0):
			continue
		var h := _rng.randf_range(7.0, 15.0) * (1.0 if d < 300.0 else 1.25)
		var turn := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(h * _rng.randf_range(0.8, 1.15), h, h * _rng.randf_range(0.8, 1.15)))
		places.append(Transform3D(turn, Vector3(x, _land(x, -d) - 0.5, -d)))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _fir_mesh()
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
	var made := MultiMeshInstance3D.new()
	made.multimesh = many
	var look := _plain(Color(0.034, 0.040, 0.037))
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.metallic_specular = 0.05
	made.material_override = look
	add_child(made)


# ---------------------------------------------------------------- Деревня

func _village() -> void:
	var warm := _glow(Color(1.0, 0.52, 0.17), 7.0)
	# вид, место, высота, поворот к камере; ближе к часовне теснее
	for spot: Array in [[&"tall", -12.0, -104.0, 9.6, 0.35], [&"hut", 1.0, -92.0, 7.4, -0.25], [&"narrow", 11.0, -106.0, 9.0, 0.15],
			[&"tall", 37.0, -98.0, 9.8, -0.4], [&"hut", 50.0, -110.0, 7.6, 0.3], [&"narrow", 60.0, -124.0, 9.2, -0.2], [&"glass", 21.0, -128.0, 9.8, -0.1],
			[&"smith", 40.0, -127.0, 7.6, -0.15], [&"hut", -4.0, -128.0, 7.4, 0.5], [&"narrow", -22.0, -124.0, 9.0, -0.5], [&"tall", 6.0, -146.0, 9.4, 0.2],
			[&"hut", 52.0, -150.0, 7.8, -0.35], [&"tall", 72.0, -146.0, 9.4, 0.25], [&"narrow", 26.0, -166.0, 9.2, 0.1], [&"hut", -16.0, -152.0, 7.4, 0.2]]:
		_house(spot[0], Vector3(spot[1], _land(spot[1], spot[2]), spot[2]), spot[3], spot[4], warm)
	_chapel(Vector3(28.0, _land(28.0, -140.0), -140.0), warm)
	for i in 9:
		var at := Vector3(_rng.randf_range(-8.0, 60.0), 0.0, _rng.randf_range(-140.0, -88.0))
		at.y = _land(at.x, at.z) + 3.0
		_mesh(BoxMesh.new(), warm, at).scale = Vector3(0.26, 0.4, 0.26)
		_lamp(at, 9.0, 2.2)


func _lamp(at: Vector3, reach: float, power: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.56, 0.22)
	lamp.light_energy = power
	lamp.omni_range = reach
	lamp.position = at
	add_child(lamp)


func _house(kind: StringName, at: Vector3, height: float, turn: float, warm: Material) -> void:
	var about: Array = HOUSES[kind]
	var model := (load(about[0]) as PackedScene).instantiate() as Node3D
	var k: float = height / about[3]
	var root := Node3D.new()
	add_child(root)
	root.position = at
	root.rotation.y = about[1] + turn
	root.scale = Vector3.ONE * k
	model.position.y = -about[2]
	root.add_child(model)
	# Окна — по стене: луч со стороны камеры до сетки дома.
	var body := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var hull := body.mesh.generate_triangle_mesh()
	var to_mesh := body.global_transform.affine_inverse()
	var out := Vector3(sin(turn), 0.0, cos(turn))
	var side := Vector3(cos(turn), 0.0, -sin(turn))
	var lit := 0
	for try in 14:
		if lit >= 3:
			break
		var from: Vector3 = at + side * _rng.randf_range(-0.26, 0.26) * height + Vector3.UP * height * [0.22, 0.5][try % 2] + out * height
		var hit := hull.intersect_ray(to_mesh * from, (to_mesh.basis * -out).normalized())
		if hit.is_empty():
			continue
		var place: Vector3 = body.global_transform * (hit["position"] as Vector3)
		var pane := _mesh(QuadMesh.new(), warm, place + out * 0.12)
		pane.scale = Vector3(0.62, 0.86, 1.0) * _rng.randf_range(0.8, 1.2)
		pane.rotation.y = turn
		lit += 1
		if lit == 1:
			_lamp(place + out * 1.6, 8.0, 2.6)


## Часовня: модели ещё нет — простые формы по концепту chapel_glassworks.
func _chapel(at: Vector3, warm: Material) -> void:
	var stone := _plain(Color(0.13, 0.125, 0.135))
	var slate := _plain(Color(0.04, 0.04, 0.05), 0.95)
	var root := Node3D.new()
	add_child(root)
	root.position = at
	root.rotation.y = -0.35
	var nave := BoxMesh.new()
	nave.size = Vector3(8, 9, 15)
	_mesh(nave, stone, Vector3(0, 4.5, -5), root)
	var roof := PrismMesh.new()
	roof.size = Vector3(9.4, 6.5, 15.6)
	_mesh(roof, slate, Vector3(0, 12.2, -5), root)
	var tower := BoxMesh.new()
	tower.size = Vector3(4.4, 18, 4.4)
	_mesh(tower, stone, Vector3(-3.4, 9, 3.2), root)
	_mesh(_cone(3.5, 10.0, 4), slate, Vector3(-3.4, 18, 3.2), root).rotation.y = PI * 0.25
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_mesh(_cone(0.5, 3.2, 4), slate, Vector3(-3.4 + corner.x * 2.0, 18, 3.2 + corner.y * 2.0), root)
	for x: float in [-3.6, 3.6]:
		for z: float in [-1.0, -5.0, -9.0]:
			var rib := BoxMesh.new()
			rib.size = Vector3(1.6, 7.5, 0.9)
			_mesh(rib, stone, Vector3(x * 1.2, 3.7, z), root)
	# витраж — тусклый синий, как в игре; ниже тёплая дверь, на башне — огонёк звонаря
	var pane: QuadMesh
	for i in 3:
		pane = QuadMesh.new()
		pane.size = Vector2(0.62, 4.6 if i == 1 else 3.5)
		_mesh(pane, _glow([Color(0.35, 0.5, 0.85), Color(0.75, 0.6, 0.75), Color(0.3, 0.55, 0.75)][i], 0.5), Vector3(0.2 + i * 0.85, 6.4 if i == 1 else 6.0, 2.56), root)
	pane = QuadMesh.new()
	pane.size = Vector2(1.6, 2.4)
	_mesh(pane, warm, Vector3(1.0, 1.4, 2.56), root)
	pane = QuadMesh.new()
	pane.size = Vector2(1.0, 1.9)
	_mesh(pane, warm, Vector3(-3.4, 15.2, 5.45), root)
	_lamp(at + Vector3(1.0, 2.2, 5.4), 12.0, 3.4)


func _cone(radius: float, height: float, sides: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		tool.add_vertex(Vector3(0, height, 0))
		tool.add_vertex(Vector3(cos(b), 0, sin(b)) * radius)
		tool.add_vertex(Vector3(cos(a), 0, sin(a)) * radius)
	tool.generate_normals()
	return tool.commit()


# ---------------------------------------------------------------- Замок

## Замок: шпили — огромные осколки (LOCATIONS.md §3.6): без окон, один холодный свет в самом высоком.
func _castle() -> void:
	var glass := _shader("shard.gdshader")
	glass.set_shader_parameter(&"power", 0.02)
	glass.set_shader_parameter(&"metal", 0.0)
	glass.set_shader_parameter(&"rough", 0.6)
	glass.set_shader_parameter(&"body", Color(0.05, 0.055, 0.085))
	var root := Node3D.new()
	add_child(root)
	root.position = CASTLE
	root.rotation.y = -0.25
	root.scale = Vector3.ONE * 1.12
	var wall := func(size: Vector3, at: Vector3) -> void:
		var box := BoxMesh.new()
		box.size = size
		_mesh(box, glass, at + Vector3.UP * size.y * 0.5, root)
	var tower := func(x: float, z: float, r: float, h: float, tip: float) -> void:
		var body := CylinderMesh.new()
		body.top_radius = r * 0.86
		body.bottom_radius = r * 1.12
		body.height = h
		body.radial_segments = 7
		body.rings = 1
		_mesh(body, glass, Vector3(x, h * 0.5, z), root).rotation.y = x
		var spike := _mesh(_cone(r * 1.12, tip, 6), glass, Vector3(x, h, z), root)
		spike.rotation = Vector3(_rng.randf_range(-0.03, 0.03), z, _rng.randf_range(-0.03, 0.03))
		for i in 4:
			var a := TAU * i / 4.0 + 0.6
			_mesh(_cone(r * 0.2, tip * 0.42, 5), glass, Vector3(x + cos(a) * r, h * 0.97, z + sin(a) * r), root)
	wall.call(Vector3(150, 24, 60), Vector3(0, -12, 0))
	wall.call(Vector3(128, 26, 10), Vector3(2, 0, -14))
	wall.call(Vector3(76, 50, 10), Vector3(2, 0, -18))
	wall.call(Vector3(64, 46, 34), Vector3(4, 0, -6))
	wall.call(Vector3(34, 62, 26), Vector3(0, 0, -10))
	wall.call(Vector3(40, 30, 28), Vector3(-44, 0, 2))
	wall.call(Vector3(36, 26, 28), Vector3(48, 0, 4))
	for t: Array in [[0, -8, 10, 84, 62], [-17, 2, 6, 66, 42], [18, 0, 6.5, 60, 46], [-33, 6, 5, 46, 36], [35, 6, 5.5, 50, 32], [-56, 4, 6, 40, 30],
			[60, 8, 6, 36, 34], [-72, 10, 4, 22, 24], [76, 12, 4.5, 24, 22], [-8, 14, 3.4, 48, 30], [9, 14, 3.4, 52, 28], [-45, 14, 3, 32, 24], [47, 16, 3, 34, 24], [27, -14, 4, 70, 30], [-26, -14, 4, 58, 34]]:
		tower.call(float(t[0]), float(t[1]), float(t[2]), float(t[3]), float(t[4]))
	# мелкие шпили-осколки между башнями: край стены рваный
	for i in 54:
		var x := _rng.randf_range(-80.0, 82.0)
		var close := 1.0 - absf(x) / 95.0
		var foot := 24.0 + close * _rng.randf_range(0.0, 34.0) * (1.0 if absf(x) < 34.0 else 0.35)
		var needle := _mesh(_cone(_rng.randf_range(0.9, 2.4), _rng.randf_range(9.0, 24.0) * (0.55 + close * 0.6), 4), glass, Vector3(x, foot - 5.0, _rng.randf_range(-12.0, 24.0)), root)
		needle.rotation = Vector3(0.0, _rng.randf() * TAU, _rng.randf_range(-0.09, 0.09))
	# висячие переходы
	for bridge: Array in [[-56, -33, 31], [35, 60, 29], [-33, -17, 42], [18, 35, 44], [-72, -56, 18], [60, 76, 19]]:
		var span: float = bridge[1] - bridge[0]
		wall.call(Vector3(span, 2.4, 3.0), Vector3((bridge[0] + bridge[1]) * 0.5, bridge[2], 5.0))
		wall.call(Vector3(1.4, bridge[2], 2.4), Vector3((bridge[0] + bridge[1]) * 0.5, 0.0, 5.0))
	# контрфорсы — рёбра
	for i in 9:
		var x := -40.0 + i * 10.0
		var rib := BoxMesh.new()
		rib.size = Vector3(1.6, 44, 2.4)
		_mesh(rib, glass, Vector3(x, 16, 22), root).rotation.x = -0.42
		_mesh(_cone(1.5, 14, 4), glass, Vector3(x, 26, 30), root)
	var light := QuadMesh.new()
	light.size = Vector2(1.7, 7.0)
	_mesh(light, _glow(Color(0.62, 0.86, 1.0), 9.0), Vector3(0, 74, 3.2), root)


# ---------------------------------------------------------------- Приметы вдали: копёр копей, мельница Полей

func _far_marks() -> void:
	var wood := _plain(Color(0.04, 0.036, 0.036))
	var beam := func(from: Vector3, to: Vector3, thick: float, parent: Node3D) -> void:
		var box := BoxMesh.new()
		box.size = Vector3(thick, thick, from.distance_to(to))
		var made := _mesh(box, wood, (from + to) * 0.5, parent)
		made.look_at_from_position(parent.to_global((from + to) * 0.5), parent.to_global(to), Vector3.RIGHT)
	# Копёр Железных копей
	var mine := Node3D.new()
	add_child(mine)
	mine.position = Vector3(-31.0, _land(-31.0, -196.0) - 0.5, -196.0)
	mine.rotation.y = 0.5
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam.call(Vector3(x * 6.0, 0, z * 4.0), Vector3(x * 2.0, 24, z * 1.6), 0.8, mine)
	for y: float in [6.0, 12.0, 18.0]:
		var w := lerpf(6.0, 2.0, y / 24.0)
		beam.call(Vector3(-w, y, 3.0), Vector3(w, y, 3.0), 0.55, mine)
		beam.call(Vector3(-w, y - 6.0, 3.4), Vector3(w * 0.8, y, 3.0), 0.4, mine)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 2.5
	wheel.outer_radius = 3.0
	_mesh(wheel, wood, Vector3(0, 26, 0), mine).rotation = Vector3(PI * 0.5, 0, 0)
	_mesh(BoxMesh.new(), _glow(Color(1.0, 0.5, 0.18), 8.0), Vector3(0, 4.0, 4.6), mine).scale = Vector3(0.7, 0.9, 0.7)
	# Мельница Полей: крылья идут медленно
	var mill := Node3D.new()
	add_child(mill)
	mill.position = Vector3(119.0, _land(119.0, -205.0) - 0.5, -205.0)
	mill.scale = Vector3.ONE * 1.25
	mill.rotation.y = -0.65
	var body := CylinderMesh.new()
	body.top_radius = 3.0
	body.bottom_radius = 5.0
	body.height = 15.0
	body.radial_segments = 8
	_mesh(body, wood, Vector3(0, 7.5, 0), mill)
	_mesh(_cone(4.0, 5.0, 8), wood, Vector3(0, 15, 0), mill)
	var sails := Node3D.new()
	mill.add_child(sails)
	sails.position = Vector3(0, 15.4, 4.4)
	sails.add_to_group(&"menu_sails")
	for i in 4:
		var arm := Node3D.new()
		sails.add_child(arm)
		arm.rotation.z = TAU * i / 4.0 + 0.4
		var pole := BoxMesh.new()
		pole.size = Vector3(0.35, 12.0, 0.3)
		_mesh(pole, wood, Vector3(0, 6.0, 0), arm)
		for r in 7:
			var slat := BoxMesh.new()
			slat.size = Vector3(1.9, 0.18, 0.15)
			_mesh(slat, wood, Vector3(0.95, 3.0 + r * 1.35, 0), arm)
	_mesh(BoxMesh.new(), _glow(Color(1.0, 0.5, 0.18), 6.0), Vector3(1.2, 6.0, 4.0), mill).scale = Vector3(0.8, 1.0, 0.6)


# ---------------------------------------------------------------- Туман и дым

func _mist() -> void:
	# глубина, низ, высота, плотность: между слоями — деревня, лес, замок
	for layer: Array in [[-60.0, -28.0, 13.0, 0.34], [-90.0, -27.0, 9.0, 0.30], [-120.0, -27.0, 10.0, 0.32], [-160.0, -27.0, 22.0, 0.55], [-215.0, -26.0, 34.0, 0.6],
			[-300.0, -20.0, 44.0, 0.6], [-420.0, -12.0, 46.0, 0.62], [-560.0, -4.0, 38.0, 0.7]]:
		var z: float = layer[0]
		var wide := -z * 2.6 + 60.0
		var quad := QuadMesh.new()
		quad.size = Vector2(wide, layer[2])
		var look := _shader("mist.gdshader")
		look.set_shader_parameter(&"noise", _soft)
		look.set_shader_parameter(&"alpha", layer[3])
		look.set_shader_parameter(&"seed", z * 0.137)
		look.set_shader_parameter(&"tile", Vector2(wide / 520.0, float(layer[2]) / 210.0))
		look.set_shader_parameter(&"speed", 0.0042 * 120.0 / -z)
		look.set_shader_parameter(&"soft", -z * 0.07)
		var tint := Color(0.24, 0.245, 0.30).lerp(Color(0.46, 0.455, 0.52), clampf(-z / 520.0, 0.0, 1.0))
		look.set_shader_parameter(&"color", tint)
		_mesh(quad, look, Vector3(-z * 0.08, float(layer[1]) + float(layer[2]) * 0.5, z))
	for spot: Vector3 in [Vector3(1.6, 7.0, -92.0), Vector3(37.0, 9.0, -99.0), Vector3(43.0, 8.0, -128.0), Vector3(-12.0, 9.0, -105.0)]:
		_smoke(spot + Vector3.UP * _land(spot.x, spot.z))


func _smoke(at: Vector3) -> void:
	var smoke := GPUParticles3D.new()
	smoke.amount = 90
	smoke.lifetime = 13.0
	smoke.preprocess = 13.0
	smoke.position = at
	var flow := ParticleProcessMaterial.new()
	flow.direction = Vector3(-0.35, 1, 0)
	flow.spread = 7.0
	flow.initial_velocity_min = 0.9
	flow.initial_velocity_max = 1.4
	flow.gravity = Vector3(-0.09, 0.02, 0)
	flow.scale_min = 1.8
	flow.scale_max = 3.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(1, 1.0))
	var grow_map := CurveTexture.new()
	grow_map.curve = grow
	flow.scale_curve = grow_map
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(0.4, 0.42, 0.52, 0.0), Color(0.4, 0.41, 0.47, 0.085), Color(0.36, 0.39, 0.52, 0.0)])
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	var fade_map := GradientTexture1D.new()
	fade_map.gradient = fade
	flow.color_ramp = fade_map
	smoke.process_material = flow
	var puff := QuadMesh.new()
	puff.size = Vector2(2.4, 2.4)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = _dot()
	puff.material = look
	smoke.draw_pass_1 = puff
	add_child(smoke)


func _dot() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var made := GradientTexture2D.new()
	made.gradient = fade
	made.fill = GradientTexture2D.FILL_RADIAL
	made.fill_from = Vector2(0.5, 0.5)
	made.fill_to = Vector2(0.5, 0.0)
	return made


# ---------------------------------------------------------------- Герой, плащ, знамя

func _hero() -> void:
	var turn := Node3D.new()
	add_child(turn)
	turn.position = Vector3(0.0, _ground(0.0, 0.0), 0.0)
	turn.rotation.y = PI * 0.5 - 0.22
	hero = HeroModel.new()
	hero.hero_body = true
	turn.add_child(hero)
	hero.dress({&"body": &"armor_militia_leather", &"hands": &"armor_militia_bracers", &"legs": &"armor_militia_boots"})
	hero.show_age(24.0)
	var sword := WeaponData.by_id(&"sword")
	if sword and sword.model:
		var blade := sword.model.instantiate() as Node3D
		blade.transform = sword.model_transform
		hero.hand.add_child(blade)
	hero.play(&"Idle", 0.7)
	var wool := {&"color": Color(0.375, 0.325, 0.30), &"trim": Color(0.375, 0.325, 0.30), &"torn": 0.04, &"weave": Vector2(230, 150), &"through": Color(0.03, 0.025, 0.025)}
	_cloth("hood", wool)
	_cloth("cloak", {&"color": Color(0.355, 0.30, 0.275), &"trim": Color(0.40, 0.34, 0.30), &"torn": 0.11, &"torn_side": 0.03, &"weave": Vector2(170, 210), &"through": Color(0.05, 0.035, 0.035)})


func _banner() -> void:
	var wood := _plain(Color(0.09, 0.07, 0.058))
	var iron := _plain(Color(0.09, 0.09, 0.1), 0.45)
	iron.metallic = 0.8
	var root := Node3D.new()
	add_child(root)
	root.position = POLE
	root.rotation = Vector3(0.0, BANNER_TURN, 0.0)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.024
	pole.bottom_radius = 0.036
	pole.height = 3.8
	_mesh(pole, wood, Vector3(0, 1.45, 0), root)
	_mesh(_cone(0.05, 0.3, 4), iron, Vector3(0, 3.35, 0), root)
	var arm := CylinderMesh.new()
	arm.top_radius = 0.017
	arm.bottom_radius = 0.02
	arm.height = 1.24
	_mesh(arm, wood, Vector3(-0.5, 3.0, 0), root).rotation.z = PI * 0.5
	_mesh(_cone(0.03, 0.14, 4), iron, Vector3(-1.11, 3.0, 0), root).rotation.z = PI * 0.5
	_cloth("banner", {&"color": Color(0.40, 0.07, 0.062), &"trim": Color(0.56, 0.46, 0.33), &"torn": 0.30, &"torn_side": 0.12, &"weave": Vector2(120, 210), &"through": Color(0.30, 0.035, 0.028), &"emblem": 1.0})


func _cloth(file: String, look: Dictionary) -> void:
	var path := HERE + file + ".cloth"
	if not FileAccess.file_exists(path):
		return
	var bytes := FileAccess.get_file_as_bytes(path)
	var frames := bytes.decode_s32(0)
	var cols := bytes.decode_s32(4)
	var rows := bytes.decode_s32(8)
	var image := Image.create_from_data(cols * rows, frames, false, Image.FORMAT_RGBAH, bytes.slice(12))
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for j in rows:
		for i in cols:
			points.append(Vector3.ZERO)
			uvs.append(Vector2(float(i) / (cols - 1), float(j) / (rows - 1)))
			if i < cols - 1 and j < rows - 1:
				var a := j * cols + i
				index.append_array([a, a + 1, a + cols, a + 1, a + cols + 1, a + cols])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.BACK)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV2] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 6, 8))
	var material := _shader("cloth.gdshader")
	material.set_shader_parameter(&"frames", ImageTexture.create_from_image(image))
	material.set_shader_parameter(&"grid", Vector2i(cols, rows))
	material.set_shader_parameter(&"grain", _soft)
	for key: StringName in look:
		material.set_shader_parameter(key, look[key])
	_mesh(mesh, material, Vector3.ZERO)


# ---------------------------------------------------------------- У ног

func _near() -> void:
	# Осколки в камне: редкие, мелкие, в каждом — чужой рассвет.
	var glass := _shader("shard.gdshader")
	glass.set_shader_parameter(&"power", 1.25)
	glass.set_shader_parameter(&"edge", 0.22)
	for spot: Array in [[1.62, 1.15, 0.30], [1.78, 1.05, 0.19], [1.50, 1.28, 0.13], [2.35, 0.2, 0.22], [2.46, 0.1, 0.34], [0.72, 0.35, 0.10], [-0.95, 1.3, 0.12], [-1.1, 1.22, 0.2],
			[0.55, -0.85, 0.16], [-0.6, -0.95, 0.13], [2.0, 1.9, 0.12], [-2.0, 0.5, 0.22], [-2.15, 0.42, 0.13]]:
		var size: float = spot[2]
		var shard := _mesh(_shard(size), glass, Vector3(spot[0], _ground(spot[0], spot[1]) - size * 0.12, spot[1]))
		shard.rotation = Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf() * TAU, _rng.randf_range(-0.6, 0.6))
	# Сухая трава по краю
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 11:
		var a := _rng.randf() * TAU
		var foot := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.0, 0.05)
		var tip := foot * 2.6 + Vector3(0, _rng.randf_range(0.12, 0.3), 0)
		var wide := Vector3(-sin(a), 0, cos(a)) * 0.0035
		for corner: Array in [[foot - wide, 0.0], [foot + wide, 0.0], [tip, 1.0]]:
			tool.set_uv(Vector2(0, corner[1]))
			tool.add_vertex(corner[0])
	var places: Array[Transform3D] = []
	while places.size() < 900:
		var x := _rng.randf_range(-5.0, 5.0)
		var z := _rng.randf_range(-1.5, 3.4)
		if z < _edge(x) + 0.05 or _noise.get_noise_2d(x * 40.0, z * 40.0) < 0.05 or Vector2(x, z).length() < 0.35:
			continue
		places.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.6, 1.5)), Vector3(x, _ground(x, z) - 0.01, z)))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = tool.commit()
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
	var made := MultiMeshInstance3D.new()
	made.multimesh = many
	made.material_override = _shader("grass.gdshader")
	add_child(made)


## Осколок: плоский неровный клин.
func _shard(size: float) -> ArrayMesh:
	var rim: Array[Vector2] = []
	var count := _rng.randi_range(4, 6)
	for i in count:
		var a := TAU * i / count + _rng.randf_range(-0.25, 0.25)
		rim.append(Vector2(cos(a) * _rng.randf_range(0.14, 0.32), sin(a) * _rng.randf_range(0.45, 1.0)) * size)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var thick := size * 0.07
	for i in count:
		var a := rim[i]
		var b := rim[(i + 1) % count]
		for s: float in [1.0, -1.0]:
			var tri := [Vector3(0, 0, thick * 1.6 * s), Vector3(b.x, b.y, thick * 0.4 * s), Vector3(a.x, a.y, thick * 0.4 * s)]
			if s < 0.0:
				tri.reverse()
			for p: Vector3 in tri:
				tool.set_uv(Vector2(0.0 if p.x == 0.0 and p.y == 0.0 else 1.0, 0.0))
				tool.add_vertex(p)
	tool.generate_normals()
	return tool.commit()


func _birds() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:
		for p: Vector3 in [Vector3(0, 0, -0.16), Vector3(0, 0, 0.18), Vector3(s * 0.62, 0, 0.02)]:
			tool.set_uv(Vector2(absf(p.x), 0))
			tool.add_vertex(p)
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nvarying float id;\nvoid vertex() {\n\tfloat n = float(INSTANCE_ID);\n\tfloat t = TIME * 0.11 + n * 0.13 + sin(n * 7.0) * 0.3;\n\tfloat flap = sin(TIME * (7.0 + sin(n * 3.0)) + n * 2.0) * smoothstep(-0.5, 0.4, sin(TIME * 0.6 + n * 1.7));\n\tvec3 p = VERTEX * 1.5;\n\tp.y += abs(VERTEX.x) * flap * 1.2;\n\tfloat a = t;\n\tp.xz = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * p.xz;\n\tfloat r = 13.0 + 5.0 * sin(n * 2.4);\n\tVERTEX = p + vec3(cos(a) * r * 1.8, sin(n * 5.0) * 3.5 + sin(t * 3.0) * 1.2, sin(a) * r);\n}\nvoid fragment() { ALBEDO = vec3(0.012, 0.013, 0.02); }\n"
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = tool.commit()
	many.instance_count = 11
	many.custom_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 20, 80))
	for i in many.instance_count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var made := MultiMeshInstance3D.new()
	made.multimesh = many
	made.material_override = look
	made.position = Vector3(12.0, 9.0, -100.0)
	add_child(made)


# ---------------------------------------------------------------- Камера и команды

func _camera() -> void:
	camera = Camera3D.new()
	camera.fov = FOV
	camera.far = 2200.0
	camera.near = 0.1
	camera.position = EYE
	camera.rotation.x = TILT
	add_child(camera)
	# Тень под строками меню и по краям кадра.
	var layer := CanvasLayer.new()
	add_child(layer)
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = "shader_type canvas_item;\nvoid fragment() {\n\tfloat left = smoothstep(0.46, 0.0, UV.x) * 0.72;\n\tvec2 c = (UV - vec2(0.56, 0.47)) * vec2(1.0, 0.95);\n\tfloat rim = smoothstep(0.38, 0.82, length(c)) * 0.75;\n\tCOLOR = vec4(0.006, 0.007, 0.014, 1.0 - (1.0 - left) * (1.0 - rim));\n}\n"
	veil.material = look
	layer.add_child(veil)


func _command() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	if args.has("bones"):
		await get_tree().create_timer(0.5).timeout
		_save_bones()
		return
	if args.has("menu"):
		_overlay()
	if args.has("shot"):
		var port := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(port, true)
		await get_tree().create_timer(3.0).timeout
		await RenderingServer.frame_post_draw
		print("ВИДЕОКАРТА %.1f мс на кадр" % RenderingServer.viewport_get_measured_render_time_gpu(port))
		DirAccess.make_dir_recursive_absolute("user://menu_scene")
		get_viewport().get_texture().get_image().save_png("user://menu_scene/%s.png" % args["shot"])
		print("СНИМОК ", ProjectSettings.globalize_path("user://menu_scene/%s.png" % args["shot"]), " кадров/с ", Engine.get_frames_per_second())
		get_tree().quit()
	elif args.has("seconds"):
		print("ПЕРВЫЙ КАДР ", Engine.get_frames_drawn())
		await get_tree().create_timer(float(args["seconds"])).timeout
		get_tree().quit()


## Меню поверх сцены: настоящее, только без своего чёрного фона.
func _overlay() -> void:
	GameState.saves_enabled = false
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var menu := StartMenu.new()
	menu.info = {"room": &"chapel_yard", "age": 17.25, "seconds": 11520.0}
	menu.slots = [{"slot": 1, "status": SaveStore.Status.OK}]
	layer.add_child(menu)
	(menu.get_child(0) as MenuBackdrop).visible = false
	for sparks: GPUParticles2D in [MenuKit.embers(70, 0.13, 62.0, 1.2, 13.0, Vector2(1000, 260)), MenuKit.embers(26, 0.2, 110.0, 2.4, 8.5, Vector2(1000, 260))]:
		sparks.position = Vector2(700, 1000)
		menu.add_child(sparks)
		menu.move_child(sparks, 0)


func _save_bones() -> void:
	var bones := {}
	var skeleton := hero.skeleton
	for name: String in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder", "LeftUpperArm", "RightUpperArm", "LeftLowerArm",
			"RightLowerArm", "LeftHand", "RightHand", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"]:
		var at := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(name))).origin
		bones[name] = [at.x, at.y, at.z]
	var file := FileAccess.open("res://tools/ui/menu_scene/bones.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(bones, "\t"))
	file.close()
	print("КОСТИ ", bones)
	get_tree().quit()
