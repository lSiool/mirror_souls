class_name MirrorShard
extends Interactable
## Чекпоинт — осколок Главного Зеркала (§8.4). Касание задаёт точку возрождения
## и восстанавливает героя.
##
## Облик (2026-11-30, концепт — art/concepts/save_shard/): кристалл над пьедесталом-пнём
## с черепами и рунами. Спит, пока его ни разу не коснулись: тёмный, воткнут в чашу, руны погасли.
## Пробуждён (флаг shard_<комната>) — парит над чашей, покачивается, трещины и руны светятся,
## вокруг висят мелкие осколки. Текущий чекпоинт (lit) — в полную силу, с туманом и искрами.
## Всё процедурно: подъём, свечение (шейдеры трещин и рун), свет, частицы.
## Пьедестал — сменный (у каждого биома будет свой), кристалл — общий.

## Пробуждённый, но не текущий чекпоинт светится вполсилы.
const AWAKE_GLOW := 0.45
## Центр кристалла: спит — сидит в чаше, горит — парит над ней. Ладонь героя ложится
## на ближнюю грань кристалла (HeroModel._touch), поэтому центр — это и точка отсчёта касания.
const CRYSTAL_REST := Vector3(0.06, 0.9, -0.6)
const CRYSTAL_HOVER := Vector3(0.06, 1.22, -0.6)
const RISE_TIME := 1.8
const SETTLE_TIME := 0.6
const MOTE_COUNT := 9
const LIGHT_COLOR := Color(0.55, 0.88, 1.0)
const CRYSTAL_SHADER := preload("res://world/checkpoints/save_shard_crystal.gdshader")
const PEDESTAL_SHADER := preload("res://world/checkpoints/save_shard_pedestal.gdshader")

## Осколок, которого коснулись впервые: после отдыха комната новая, и пробуждение
## доигрывает уже новый осколок — тот, что зажжётся первым.
static var _awaken_next := false

var lit := false
## 0 — в чаше, 1 — парит.
var rise := 0.0
## 0 — темно, 1 — горит в полную силу.
var shine := 0.0
var _time := 0.0
var _yaw := 0.0
var _tween: Tween
var _crystal_material: ShaderMaterial
var _mote_material: ShaderMaterial
var _pedestal_materials: Array[ShaderMaterial] = []
var _motes: Array[Node3D] = []
var _sparks: GPUParticles3D
var _mist: GPUParticles3D

@onready var crystal: Node3D = $Crystal
@onready var glow: OmniLight3D = $Glow
@onready var pedestal: Node3D = $Pedestal


func _ready() -> void:
	super()
	prompt = "Коснуться осколка"
	add_to_group("mirror_shard")
	_dress_crystal()
	_dress_pedestal()
	_build_motes()
	_build_particles()
	lit = false
	rise = _target_rise()
	shine = _target_shine()
	_apply()


func interact(by: Player) -> void:
	var first := not is_awake()
	by.restore()
	set_lit(true)
	# Отдых пересоздаёт комнату: пробуждение доиграет новый осколок.
	_awaken_next = first
	Events.checkpoint_activated.emit(self)
	HitSpark.spawn(get_parent(), crystal.global_position, Color(0.7, 0.9, 1.0), 20)


func set_lit(value: bool) -> void:
	lit = value
	if lit and _awaken_next:
		_awaken_next = false
		rise = 0.0
		shine = 0.0
		_animate(RISE_TIME)
		Sfx.play(&"glass_glint", crystal.global_position)
	elif _time == 0.0:
		# Комната только что загрузилась — сразу в нужном виде.
		rise = _target_rise()
		shine = _target_shine()
		_apply()
	else:
		_animate(RISE_TIME if rise < _target_rise() else SETTLE_TIME)


## Пробуждён — его касались хотя бы раз (Главное Зеркало считает такие осколки).
func is_awake() -> bool:
	return lit or GameState.has_flag(StringName("shard_%s" % _room_id()))


func get_spawn_position() -> Vector3:
	return global_position + Vector3(0.0, 0.1, 0.0)


func _process(delta: float) -> void:
	_time += delta
	_apply()


func _target_rise() -> float:
	return 1.0 if is_awake() else 0.0


func _target_shine() -> float:
	return 1.0 if lit else (AWAKE_GLOW if is_awake() else 0.0)


## Подъём: сперва загораются трещины, потом кристалл выходит из чаши (кадры 2–5 концепта);
## засыпание — наоборот.
func _animate(duration: float) -> void:
	if _tween:
		_tween.kill()
	var up := _target_rise() >= rise
	_tween = create_tween().set_parallel()
	_tween.tween_property(self, "shine", _target_shine(), duration * 0.55) \
		.set_delay(0.0 if up else duration * 0.4)
	_tween.tween_property(self, "rise", _target_rise(), duration * 0.75) \
		.set_delay(duration * 0.25 if up else 0.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _apply() -> void:
	# Пока ладонь героя на кристалле, он не качается — ладонь не проваливается в грань.
	var sway := 0.0 if _touched() else 1.0
	var hover := sin(_time * 1.7) * 0.035 * rise
	# Срываясь из чаши, кристалл дрожит.
	var shake := sin(_time * 70.0) * 0.012 * clampf(1.0 - absf(rise - 0.12) * 8.0, 0.0, 1.0)
	_yaw = lerpf(_yaw, sin(_time * 0.6) * 0.3 * rise * sway, minf(1.0, get_process_delta_time() * 3.0))
	crystal.position = CRYSTAL_REST.lerp(CRYSTAL_HOVER, rise) + Vector3(shake, hover, 0.0)
	crystal.rotation = Vector3(0.0, _yaw, shake * 2.0)
	_crystal_material.set_shader_parameter(&"glow", shine)
	_mote_material.set_shader_parameter(&"glow", shine)
	for material in _pedestal_materials:
		material.set_shader_parameter(&"glow", shine)
	glow.position = crystal.position + Vector3(0.0, 0.0, 0.35)
	glow.light_energy = 0.12 + 1.7 * shine
	_sparks.emitting = shine > 0.3
	_sparks.amount_ratio = shine
	_mist.emitting = shine > 0.7
	for i in _motes.size():
		_place_mote(i, _motes[i])


func _place_mote(i: int, mote: Node3D) -> void:
	mote.visible = rise > 0.02
	if not mote.visible:
		return
	# Осколки висят вокруг кристалла и медленно ходят по кругу, каждый на своей высоте.
	var phase := float(i) / MOTE_COUNT * TAU + i * 0.7
	var angle := phase + _time * (0.25 + 0.04 * (i % 3))
	var radius := (0.34 + 0.11 * float((i * 5) % 3)) * (0.4 + 0.6 * rise)
	var height := (float((i * 7) % MOTE_COUNT) / MOTE_COUNT - 0.5) * 0.95 + sin(_time * 1.3 + phase) * 0.04
	var center := CRYSTAL_HOVER + Vector3(0.0, sin(_time * 1.7) * 0.035, 0.0)
	mote.position = center + Vector3(cos(angle) * radius, height * rise - (1.0 - rise) * 0.4, sin(angle) * radius * 0.6)
	mote.rotation = Vector3(0.3 * sin(phase), angle * 1.5, 0.4 + 0.3 * cos(phase))
	mote.scale = Vector3.ONE * (0.7 + 0.3 * float(i % 3)) * clampf(rise * 1.5, 0.0, 1.0)


func _touched() -> bool:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	return player != null and player.touching == crystal


func _room_id() -> StringName:
	var node := get_parent()
	while node != null:
		if node is Room:
			return (node as Room).room_id
		node = node.get_parent()
	return &""


## Стекло кристалла — шейдер трещин вместо материала из .glb.
func _dress_crystal() -> void:
	_crystal_material = ShaderMaterial.new()
	_crystal_material.shader = CRYSTAL_SHADER
	for mesh: MeshInstance3D in crystal.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _crystal_material


## Текстуры пьедестала из .glb — в шейдер рун: голубое в текстуре гаснет и зажигается.
func _dress_pedestal() -> void:
	for mesh: MeshInstance3D in pedestal.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var material := ShaderMaterial.new()
			material.shader = PEDESTAL_SHADER
			material.set_shader_parameter(&"albedo_tex", source.albedo_texture)
			if source.normal_enabled and source.normal_texture:
				material.set_shader_parameter(&"normal_tex", source.normal_texture)
				material.set_shader_parameter(&"has_normal", true)
			if source.roughness_texture:
				material.set_shader_parameter(&"orm_tex", source.roughness_texture)
				material.set_shader_parameter(&"has_orm", true)
			mesh.set_surface_override_material(surface, material)
			_pedestal_materials.append(material)


## Мелкие осколки вокруг — острые двойные пирамидки из того же стекла.
func _build_motes() -> void:
	_mote_material = _crystal_material.duplicate() as ShaderMaterial
	_mote_material.set_shader_parameter(&"crack_scale", 22.0)
	var shape := _shard_mesh()
	for i in MOTE_COUNT:
		var mote := MeshInstance3D.new()
		mote.name = "Mote%d" % i
		mote.mesh = shape
		mote.material_override = _mote_material
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mote)
		_motes.append(mote)


static func _shard_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.006, 0.075, 0.0)
	var bottom := Vector3(-0.004, -0.05, 0.0)
	var ring := [Vector3(-0.024, 0.0, 0.0), Vector3(0.0, 0.006, 0.01), Vector3(0.026, -0.004, 0.0), Vector3(0.0, 0.0, -0.01)]
	for i in ring.size():
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % ring.size()]
		for tri: Array in [[top, b, a], [bottom, a, b]]:
			var normal: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			for v: Vector3 in tri:
				tool.set_normal(normal)
				tool.add_vertex(v)
	return tool.commit()


## Искры, всплывающие от кристалла, и голубой туман над чашей.
func _build_particles() -> void:
	_sparks = _particles(&"Sparks", 28, 2.6, 0.022, Color(0.7, 0.95, 1.0, 1.0), false)
	var process := _sparks.process_material as ParticleProcessMaterial
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.45, 0.6, 0.3)
	process.gravity = Vector3(0.0, 0.12, 0.0)
	process.initial_velocity_min = 0.02
	process.initial_velocity_max = 0.1
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 60.0
	_sparks.position = CRYSTAL_HOVER
	_mist = _particles(&"Mist", 10, 4.5, 0.9, Color(0.45, 0.8, 0.95, 0.1), true)
	process = _mist.process_material as ParticleProcessMaterial
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.35
	process.gravity = Vector3(0.0, 0.05, 0.0)
	process.initial_velocity_min = 0.0
	process.initial_velocity_max = 0.06
	process.spread = 180.0
	process.scale_min = 0.7
	process.scale_max = 1.3
	_mist.position = Vector3(CRYSTAL_HOVER.x, 0.65, CRYSTAL_HOVER.z)


func _particles(node_name: StringName, amount: int, lifetime: float, size: float, color: Color, soft: bool) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = node_name
	particles.amount = amount
	particles.lifetime = lifetime
	particles.emitting = false
	particles.visibility_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3.0, 3.0, 3.0))
	var process := ParticleProcessMaterial.new()
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	fade.add_point(0.25, Color.WHITE)
	fade.add_point(0.7, Color.WHITE)
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	process.color = color
	particles.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.disable_receive_shadows = true
	var disc := GradientTexture2D.new()
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	var falloff := Gradient.new()
	falloff.set_color(0, Color.WHITE)
	falloff.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	if not soft:
		falloff.add_point(0.35, Color(1.0, 1.0, 1.0, 0.8))
	disc.gradient = falloff
	material.albedo_texture = disc
	quad.material = material
	particles.draw_pass_1 = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	return particles
