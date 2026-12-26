extends Node3D
## Сборщик фона главного меню (§8.12): герой на обрыве над своей деревней, вдали — замок конца игры. Строит неподвижный
## мир и запекает его в assets/ui/menu_scene/ — игра (MenuScene) только загружает готовое. После правки чисел — bake.
## Ткань считает build_cloth.py (точки скелета для неё пишет bones); порядок: bones → build_cloth.py → bake.
## timeout 90 "/c/Program Files/Godot/Godot.exe" --path . res://tools/ui/menu_scene/build_menu_scene.tscn -- bake
## Посмотреть, снять кадр или ролик — show_menu_scene.tscn.

const HERE := "res://tools/ui/menu_scene/"
const SHADERS := "res://effects/ui/menu_scene/"
const OUT := "res://assets/ui/menu_scene/"
## Модели, у которых пока могут стоять простые формы вместо них.
const CASTLE_MODEL := "res://assets/props/mirror_castle/prop_mirror_castle.glb"
const CHAPEL_MODEL := "res://assets/props/chapel/prop_chapel.glb"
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
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _soft: Texture2D
var _bumps: Texture2D
var _rock: ShaderMaterial
var _world: Node3D


func _ready() -> void:
	if OS.get_cmdline_user_args().has("bones"):
		_hero()
		await get_tree().create_timer(0.5).timeout
		_save_bones()
		return
	_rng.seed = 7
	_noise.seed = 11
	_noise.fractal_octaves = 5
	_world = Node3D.new()
	_world.name = &"MenuWorld"
	add_child(_world)
	_soft = await _bake_noise("noise", _texture(0.012, FastNoiseLite.TYPE_SIMPLEX_SMOOTH))
	_bumps = await _bake_noise("rock_normal", _texture(0.011, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, true, true))
	_materials()
	_sky()
	_cliff()
	var near := _world.get_child_count()
	_valley()
	_village()
	# Дальше — от своих чисел: правка деревни не должна перекладывать траву и осколки.
	_rng.seed = 21
	_castle()
	_far_marks()
	# Даль — своим слоем: просвет светит на неё слабее, иначе лес и крыши будто в снегу. Слой ставит MenuScene.
	for i in range(near, _world.get_child_count()):
		_world.get_child(i).add_to_group(&"menu_far", true)
	_mist()
	_banner()
	_rng.seed = 5
	_near()
	_birds()
	for file: String in ["cloak", "hood", "banner"]:
		_bake_cloth(file)
	_own(_world)
	var packed := PackedScene.new()
	packed.pack(_world)
	var error := ResourceSaver.save(packed, OUT + "menu_world.scn", ResourceSaver.FLAG_COMPRESS)
	print("СЦЕНА %s, узлов %d" % ["записана" if error == OK else "НЕ ЗАПИСАНА: %d" % error, _world.find_children("*", "", true, false).size()])
	get_tree().quit(error)


## Хозяин — корень сцены: без него узел в файл не попадёт. Внутрь моделей не лезем, они остаются ссылками.
func _own(node: Node) -> void:
	for child in node.get_children():
		child.owner = _world
		if child.scene_file_path == "":
			_own(child)


## Шум — готовой картинкой: NoiseTexture2D считала бы его при каждом запуске.
func _bake_noise(file: String, from: NoiseTexture2D) -> Texture2D:
	await from.changed
	var made := ImageTexture.create_from_image(from.get_image())
	ResourceSaver.save(made, OUT + file + ".res", ResourceSaver.FLAG_COMPRESS)
	made.take_over_path(OUT + file + ".res")
	return made


## Кадры ткани — текстурой, размер сетки — в meta: саму сетку MenuScene собирает по нему.
func _bake_cloth(file: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(HERE + file + ".cloth")
	var image := Image.create_from_data(bytes.decode_s32(4) * bytes.decode_s32(8), bytes.decode_s32(0), false, Image.FORMAT_RGBAH, bytes.slice(12))
	var made := ImageTexture.create_from_image(image)
	made.set_meta(&"grid", Vector2i(bytes.decode_s32(4), bytes.decode_s32(8)))
	ResourceSaver.save(made, OUT + file + ".res", ResourceSaver.FLAG_COMPRESS)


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
	made.shader = load(SHADERS + file)
	return made


func _materials() -> void:
	_rock = _shader("rock.gdshader")
	_rock.set_shader_parameter(&"grain", _soft)
	_rock.set_shader_parameter(&"bumps", _bumps)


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


func _mesh(mesh: Mesh, material: Material, at: Vector3, parent: Node3D = _world) -> MeshInstance3D:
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
	_world.add_child(world)
	# Свет из просвета: сзади-справа, обводит героя, камни и знамя.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.86, 0.87, 1.0)
	moon.light_energy = 1.5
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	_world.add_child(moon)
	moon.light_cull_mask = 1
	moon.look_at_from_position(Vector3(0.75, 0.62, -1.0), Vector3.ZERO)
	var far := DirectionalLight3D.new()
	far.light_color = Color(0.78, 0.80, 1.0)
	far.light_energy = 0.42
	far.light_specular = 0.0
	far.light_cull_mask = 2
	_world.add_child(far)
	far.look_at_from_position(Vector3(0.75, 0.75, -1.0), Vector3.ZERO)
	# Контровой — только герою и ткани: плечи и складки отделяются от тёмного леса.
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.80, 0.84, 1.0)
	rim.light_energy = 0.95
	rim.light_specular = 0.2
	rim.light_cull_mask = 4
	_world.add_child(rim)
	rim.look_at_from_position(Vector3(1.0, 0.55, -0.35), Vector3.ZERO)
	# Слабый холодный отсвет от камеры: спина героя не чёрная дыра.
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.5, 0.56, 0.78)
	fill.light_energy = 0.34
	_world.add_child(fill)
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
	soil.set_shader_parameter(&"bumps", _bumps)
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
	_world.add_child(made)


# ---------------------------------------------------------------- Деревня

func _village() -> void:
	var warm := _shader("window.gdshader")
	var flame := _glow(Color(1.0, 0.52, 0.17), 7.0)
	var busy: Array[Vector3] = [Vector3(28.0, 11.0, -140.0)]
	# вид, место, высота, поворот к камере; ближе к часовне теснее
	for spot: Array in [[&"tall", -12.0, -104.0, 9.6, 0.35], [&"hut", 1.0, -92.0, 7.4, -0.25], [&"narrow", 11.0, -106.0, 9.0, 0.15],
			[&"tall", 37.0, -98.0, 9.8, -0.4], [&"hut", 50.0, -110.0, 7.6, 0.3], [&"narrow", 60.0, -124.0, 9.2, -0.2], [&"glass", 21.0, -128.0, 9.8, -0.1],
			[&"smith", 40.0, -127.0, 7.6, -0.15], [&"hut", -4.0, -128.0, 7.4, 0.5], [&"narrow", -22.0, -124.0, 9.0, -0.5], [&"tall", 6.0, -146.0, 9.4, 0.2],
			[&"hut", 52.0, -150.0, 7.8, -0.35], [&"tall", 72.0, -146.0, 9.4, 0.25], [&"narrow", 26.0, -166.0, 9.2, 0.1], [&"hut", -16.0, -152.0, 7.4, 0.2]]:
		busy.append(Vector3(spot[1], 6.5, spot[2]))
		_house(spot[0], Vector3(spot[1], _land(spot[1], spot[2]), spot[2]), spot[3], spot[4], warm)
	_chapel(Vector3(28.0, _land(28.0, -140.0), -140.0), warm)
	for i in 9:
		# фонарь на столбе — между домами, не в стене (y у занятых мест — радиус)
		var at := Vector3.ZERO
		for try in 40:
			at = Vector3(_rng.randf_range(-14.0, 64.0), 0.0, _rng.randf_range(-146.0, -90.0))
			if not busy.any(func(taken: Vector3) -> bool: return Vector2(at.x - taken.x, at.z - taken.z).length() < taken.y):
				break
		busy.append(Vector3(at.x, 5.0, at.z))
		var foot := _land(at.x, at.z)
		at.y = foot + 3.0
		_beam(Vector3(at.x, foot - 0.5, at.z - 0.3), Vector3(at.x, foot + 3.5, at.z - 0.3), 0.14, _plain(Color(0.07, 0.06, 0.055)), _world)
		_mesh(BoxMesh.new(), flame, at).scale = Vector3(0.24, 0.36, 0.24)
		_lamp(at, 9.0, 2.2)


func _lamp(at: Vector3, reach: float, power: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.56, 0.22)
	lamp.light_energy = power
	lamp.omni_range = reach
	lamp.position = at
	_world.add_child(lamp)


func _house(kind: StringName, at: Vector3, height: float, turn: float, warm: Material) -> void:
	var about: Array = HOUSES[kind]
	var model := (load(about[0]) as PackedScene).instantiate() as Node3D
	var k: float = height / about[3]
	var root := Node3D.new()
	_world.add_child(root)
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
	var panes: Array[Vector3] = []
	for try in 40:
		if lit >= 3:
			break
		var from: Vector3 = at + side * _rng.randf_range(-0.26, 0.26) * height + Vector3.UP * height * [0.22, 0.5][try % 2] + out * height
		var hit := hull.intersect_ray(to_mesh * from, (to_mesh.basis * -out).normalized())
		if hit.is_empty():
			continue
		var place: Vector3 = body.global_transform * (hit["position"] as Vector3)
		var size := Vector3(0.62, 0.86, 1.0) * _rng.randf_range(0.85, 1.2)
		# стена под окном ровная: углы ложатся на ту же глубину, иначе балка режет окно
		var deep := (place - from).dot(-out)
		var flat := panes.all(func(other: Vector3) -> bool: return other.distance_to(place) > 1.3)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var near := from + side * corner.x * size.x * 0.55 + Vector3.UP * corner.y * size.y * 0.55
			var other := hull.intersect_ray(to_mesh * near, (to_mesh.basis * -out).normalized())
			flat = flat and not other.is_empty() and absf((body.global_transform * (other["position"] as Vector3) - near).dot(-out) - deep) < 0.22
		if not flat:
			continue
		panes.append(place)
		var pane := _mesh(QuadMesh.new(), warm, place + out * 0.24)
		pane.scale = size
		pane.rotation.y = turn
		lit += 1
		if lit == 1:
			_lamp(place + out * 1.6, 8.0, 2.6)


## Часовня: модели ещё нет — простые формы по концепту chapel_glassworks.
func _chapel(at: Vector3, warm: Material) -> void:
	if _model(CHAPEL_MODEL, at, 24.0, -0.35):
		return
	var stone := _plain(Color(0.13, 0.125, 0.135))
	var slate := _plain(Color(0.04, 0.04, 0.05), 0.95)
	var root := Node3D.new()
	_world.add_child(root)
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


## Готовая модель вместо простых форм; нет файла — false. height — высота в сцене, низ — на at.
func _model(path: String, at: Vector3, height: float, turn: float) -> bool:
	if not ResourceLoader.exists(path):
		return false
	place(_world, (load(path) as PackedScene).instantiate() as Node3D, at, height, turn)
	return true


static func place(world: Node3D, model: Node3D, at: Vector3, height: float, turn: float) -> void:
	world.add_child(model)
	var box := AABB()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := (node as MeshInstance3D).global_transform * (node as MeshInstance3D).get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	var k := height / box.size.y
	model.scale = Vector3.ONE * k
	model.rotation.y = turn
	model.position = at - Vector3.UP * box.position.y * k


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
	if _model(CASTLE_MODEL, CASTLE, 190.0, -0.25):
		return
	var glass := _shader("shard.gdshader")
	glass.set_shader_parameter(&"power", 0.02)
	glass.set_shader_parameter(&"metal", 0.0)
	glass.set_shader_parameter(&"rough", 0.6)
	glass.set_shader_parameter(&"body", Color(0.05, 0.055, 0.085))
	var root := Node3D.new()
	root.name = &"Castle"
	_world.add_child(root)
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

## Балка между двумя точками; чуть кривая — рубили топором.
func _beam(from: Vector3, to: Vector3, thick: float, wood: Material, parent: Node3D) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(thick, thick * _rng.randf_range(0.85, 1.15), from.distance_to(to))
	var made := _mesh(box, wood, (from + to) * 0.5, parent)
	var along := (to - from).normalized()
	made.basis = Basis.looking_at(along, Vector3.RIGHT if absf(along.y) > 0.95 else Vector3.UP).rotated(along, _rng.randf_range(-0.06, 0.06))


func _far_marks() -> void:
	var wood := _plain(Color(0.15, 0.125, 0.115))
	var dark := _plain(Color(0.10, 0.09, 0.09))
	var warm := _glow(Color(1.0, 0.5, 0.18), 7.0)
	_headframe(wood, dark, warm)
	_mill(wood, dark, _shader("window.gdshader"))


## Копёр Железных копей — по концепту mines_yard: две рамы, колесо внутри, клеть на цепях, навес наверху.
func _headframe(wood: Material, dark: Material, warm: Material) -> void:
	var root := Node3D.new()
	_world.add_child(root)
	root.position = Vector3(-31.0, _land(-31.0, -196.0) - 0.6, -196.0)
	root.rotation.y = 0.42
	var wide := func(y: float) -> float: return lerpf(7.6, 3.9, y / 25.0)
	for z: float in [-2.6, 2.6]:
		for x: float in [-1.0, 1.0]:
			_beam(Vector3(x * wide.call(0.0), 0, z * 1.35), Vector3(x * wide.call(25.0), 25, z), 0.85, wood, root)
			_beam(Vector3(x * 4.4, 0, z * 1.35), Vector3(x * wide.call(12.0) * 0.98, 12, z * 1.15), 0.6, wood, root)
			# раскосы крест-накрест
			for y: float in [1.5, 6.5, 13.5, 19.0]:
				var up: float = minf(y + 5.0, 25.0)
				_beam(Vector3(x * wide.call(y), y, z * 1.2), Vector3(x * wide.call(up) * 0.45, up, z * 1.1), 0.34, wood, root)
		for y: float in [6.5, 12.0, 13.2, 23.4, 25.0]:
			var w: float = wide.call(y) + (1.2 if y > 11.0 else 0.4)
			_beam(Vector3(-w, y, z * 1.12), Vector3(w, y, z * 1.12), 0.6, wood, root)
	for y: float in [6.5, 12.0, 25.0]:
		for x: float in [-1.0, 1.0]:
			_beam(Vector3(x * wide.call(y), y, -4.0), Vector3(x * wide.call(y), y, 4.0), 0.5, wood, root)
	# настил и хлам наверху
	for i in 9:
		_beam(Vector3(-4.8 + i * 1.2, 25.5, -3.8), Vector3(-4.8 + i * 1.2, 25.5, 3.8), 0.75, dark, root)
	for crate: Array in [[-3.0, 1.5, 1.6], [-1.6, -0.8, 1.0], [3.4, 0.6, 1.1]]:
		var box := BoxMesh.new()
		box.size = Vector3(crate[2], crate[2] * 0.8, crate[2])
		_mesh(box, dark, Vector3(crate[0], 25.9 + float(crate[2]) * 0.4, crate[1]), root)
	_beam(Vector3(1.4, 25.6, 0), Vector3(1.6, 29.0, 0), 0.22, dark, root)
	# колесо крутится еле-еле
	var wheel := Node3D.new()
	root.add_child(wheel)
	wheel.position = Vector3(0, 18.4, 0)
	wheel.add_to_group(&"menu_sails", true)
	var ring := TorusMesh.new()
	ring.inner_radius = 3.55
	ring.outer_radius = 4.15
	ring.rings = 40
	_mesh(ring, dark, Vector3.ZERO, wheel).rotation.x = PI * 0.5
	for i in 8:
		var a := PI * i / 8.0
		_beam(Vector3(cos(a), sin(a), 0) * 3.8, -Vector3(cos(a), sin(a), 0) * 3.8, 0.2, dark, wheel)
	var hub := CylinderMesh.new()
	hub.top_radius = 0.75
	hub.bottom_radius = 0.75
	hub.height = 6.2
	_mesh(hub, dark, Vector3.ZERO, wheel).rotation.x = PI * 0.5
	# клеть на двух цепях
	for x: float in [-0.9, 0.9]:
		_beam(Vector3(x, 14.4, 0), Vector3(x, 5.2, 0), 0.13, dark, root)
	for y: float in [2.6, 3.4, 5.2]:
		for z: float in [-1.0, 1.0]:
			_beam(Vector3(-1.4, y, z), Vector3(1.4, y, z), 0.3, wood, root)
	for x: float in [-1.4, 1.4]:
		for z: float in [-1.0, 1.0]:
			_beam(Vector3(x, 2.5, z), Vector3(x, 5.3, z), 0.26, wood, root)
	# фонарь на столбе и барак с окном
	_beam(Vector3(-9.0, 0, 5.0), Vector3(-9.0, 4.2, 5.0), 0.25, dark, root)
	_mesh(BoxMesh.new(), warm, Vector3(-9.0, 4.4, 5.0), root).scale = Vector3(0.55, 0.8, 0.55)
	_lamp(root.to_global(Vector3(-8.2, 4.4, 6.0)), 13.0, 3.0)
	var shed := BoxMesh.new()
	shed.size = Vector3(9, 4.4, 5)
	_mesh(shed, wood, Vector3(15.0, 2.2, -3.0), root)
	var roof := PrismMesh.new()
	roof.size = Vector3(5.8, 2.4, 10.2)
	_mesh(roof, dark, Vector3(15.0, 5.5, -3.0), root).rotation.y = PI * 0.5
	_mesh(QuadMesh.new(), warm, Vector3(13.6, 2.5, -0.46), root).scale = Vector3(1.0, 1.2, 1.0)


## Мельница Полей: сруб на восемь граней, балкон, крылья с рваной парусиной.
func _mill(wood: Material, dark: Material, warm: Material) -> void:
	var root := Node3D.new()
	_world.add_child(root)
	root.position = Vector3(119.0, _land(119.0, -205.0) - 0.8, -205.0)
	root.rotation.y = -0.62
	root.scale = Vector3.ONE * 1.25
	# венцы досок: каждый чуть уже и чуть сбит
	for i in 15:
		var ring := CylinderMesh.new()
		ring.bottom_radius = lerpf(5.0, 3.0, i / 15.0) + 0.12
		ring.top_radius = lerpf(5.0, 3.0, (i + 1) / 15.0) - 0.05
		ring.height = 1.06
		ring.radial_segments = 8
		ring.rings = 1
		_mesh(ring, wood, Vector3(_rng.randf_range(-0.04, 0.04), i + 0.5, 0), root).rotation.y = PI / 8.0 + _rng.randf_range(-0.012, 0.012)
	for i in 4:
		_mesh(_cone(4.1 - i * 0.85, 2.5, 8), dark, Vector3(0, 14.7 + i * 1.15, 0), root).rotation.y = PI / 8.0
	# балкон
	var deck := CylinderMesh.new()
	deck.top_radius = 6.2
	deck.bottom_radius = 6.2
	deck.height = 0.3
	deck.radial_segments = 8
	_mesh(deck, dark, Vector3(0, 5.6, 0), root).rotation.y = PI / 8.0
	for i in 16:
		var a := TAU * i / 16.0
		var foot := Vector3(cos(a), 0, sin(a))
		_beam(foot * 6.0 + Vector3.UP * 5.7, foot * 6.0 + Vector3.UP * 7.0, 0.16, wood, root)
		var next := Vector3(cos(a + TAU / 16.0), 0, sin(a + TAU / 16.0))
		_beam(foot * 6.0 + Vector3.UP * 6.9, next * 6.0 + Vector3.UP * 6.9, 0.14, wood, root)
		if i % 2 == 0:
			_beam(foot * 4.5 + Vector3.UP * 3.2, foot * 6.0 + Vector3.UP * 5.5, 0.2, wood, root)
	for window: Array in [[0.55, 9.2, 0.75, 1.1], [-0.7, 2.0, 1.1, 1.9]]:
		var pane := _mesh(QuadMesh.new(), warm, Vector3(sin(window[0]), 0, cos(window[0])) * (lerpf(5.0, 3.0, float(window[1]) / 15.0) + 0.2) + Vector3.UP * window[1], root)
		pane.scale = Vector3(window[2], window[3], 1.0)
		pane.rotation.y = window[0]
	_lamp(root.to_global(Vector3(-3.6, 2.4, 6.0)), 12.0, 2.4)
	var shaft := Node3D.new()
	root.add_child(shaft)
	shaft.position = Vector3(0, 15.6, 0)
	_beam(Vector3(0, 0, 0), Vector3(0, 0.4, 5.2), 0.6, dark, shaft)
	var sails := Node3D.new()
	shaft.add_child(sails)
	sails.position = Vector3(0, 0.4, 5.0)
	sails.add_to_group(&"menu_sails", true)
	var linen := _plain(Color(0.36, 0.33, 0.30))
	linen.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 4:
		var arm := Node3D.new()
		sails.add_child(arm)
		arm.rotation.z = TAU * i / 4.0 + 0.4
		_beam(Vector3.ZERO, Vector3(0, 12.6, 0), 0.34, dark, arm)
		_beam(Vector3(2.1, 2.6, 0), Vector3(2.1, 12.2, 0), 0.13, dark, arm)
		for r in 11:
			if _rng.randf() > 0.12:
				_beam(Vector3(-0.35, 2.6 + r * 0.96, 0), Vector3(2.1 + _rng.randf_range(-0.25, 0.1), 2.6 + r * 0.96, 0), 0.11, dark, arm)
			# парусина уцелела клочьями
			if r < 10 and _rng.randf() > 0.42:
				var tool := SurfaceTool.new()
				tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				var y := 2.6 + r * 0.96
				var cut := _rng.randf_range(0.3, 1.0)
				for p: Vector3 in [Vector3(0.1, y, 0.05), Vector3(0.1, y + 0.96, 0.05), Vector3(2.0, y + 0.96 * cut, 0.05), Vector3(0.1, y, 0.05), Vector3(2.0, y + 0.96 * cut, 0.05), Vector3(2.0 * cut, y, 0.05)]:
					tool.add_vertex(p)
				tool.generate_normals()
				_mesh(tool.commit(), linen, Vector3.ZERO, arm)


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
	_world.add_child(smoke)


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

## Герой нужен только ради точек скелета: в игре его ставит MenuScene.
func _hero() -> void:
	hero = MenuScene.make_hero(self)


func _banner() -> void:
	var wood := _plain(Color(0.09, 0.07, 0.058))
	var iron := _plain(Color(0.09, 0.09, 0.1), 0.45)
	iron.metallic = 0.8
	var root := Node3D.new()
	_world.add_child(root)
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


# ---------------------------------------------------------------- У ног

func _near() -> void:
	# Осколки в земле: редкие, в каждом — чужой рассвет. Место, размер, поворот к камере, наклон.
	var glass := _shader("glass.gdshader")
	glass.set_shader_parameter(&"noise", _soft)
	glass.set_shader_parameter(&"power", 0.8)
	for spot: Array in [[1.66, 1.12, 0.30, 0.5, 0.32], [1.86, 1.02, 0.17, -0.5, -0.35], [1.50, 1.30, 0.11, 0.9, 0.6], [2.32, 0.20, 0.30, -0.35, -0.22], [2.52, 0.12, 0.20, 0.6, 0.42], [2.18, 0.34, 0.12, 0.2, -0.6],
			[0.74, 0.35, 0.11, -0.6, 0.5], [0.58, -0.82, 0.17, 0.3, -0.25], [-0.62, -0.90, 0.14, -0.7, 0.4]]:
		var size: float = spot[2]
		var shard := _mesh(_shard(size), glass, Vector3(spot[0], _ground(spot[0], spot[1]) + size * 0.28, spot[1]))
		shard.rotation = Vector3(-0.28 + _rng.randf_range(-0.15, 0.15), spot[3], spot[4])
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
	_world.add_child(made)


## Осколок: плоское битое стекло — грань, узкая фаска по краю (UV.x = 1), скол толщины.
func _shard(size: float) -> ArrayMesh:
	var rim: Array[Vector2] = []
	var count := _rng.randi_range(4, 6)
	for i in count:
		var a := TAU * (i + _rng.randf_range(-0.28, 0.28)) / count + PI * 0.5
		rim.append(Vector2(cos(a) * _rng.randf_range(0.22, 0.42), sin(a) * _rng.randf_range(0.55, 1.0)) * size)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var thick := 0.006 + size * 0.018
	var bevel := 0.003 + size * 0.017
	var inner: Array[Vector2] = []
	for p in rim:
		inner.append(p - p.normalized() * bevel * 1.6)
	for s: float in [1.0, -1.0]:
		for i in count:
			var j := (i + 1) % count
			var face := [Vector3(0, 0, thick * s), Vector3(inner[j].x, inner[j].y, thick * s), Vector3(inner[i].x, inner[i].y, thick * s)]
			var slope := [Vector3(inner[i].x, inner[i].y, thick * s), Vector3(inner[j].x, inner[j].y, thick * s), Vector3(rim[j].x, rim[j].y, 0.0),
				Vector3(inner[i].x, inner[i].y, thick * s), Vector3(rim[j].x, rim[j].y, 0.0), Vector3(rim[i].x, rim[i].y, 0.0)]
			if s < 0.0:
				face.reverse()
				slope.reverse()
			for p: Vector3 in face:
				tool.set_uv(Vector2.ZERO)
				tool.add_vertex(p)
			for p: Vector3 in slope:
				tool.set_uv(Vector2.RIGHT)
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
	var look := _shader("birds.gdshader")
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
	_world.add_child(made)


func _save_bones() -> void:
	var bones := {}
	var skeleton := hero.skeleton
	for name: String in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder", "LeftUpperArm", "RightUpperArm", "LeftLowerArm",
			"RightLowerArm", "LeftHand", "RightHand", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"]:
		var at := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(name))).origin
		bones[name] = [at.x, at.y, at.z]
	var file := FileAccess.open(HERE + "bones.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(bones, "\t"))
	file.close()
	print("КОСТИ ", bones)
	get_tree().quit()
