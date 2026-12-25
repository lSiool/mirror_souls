class_name GroundHeave
extends Node3D
## Прыжок великана (§6.3): пока он собирает силу, от стоп ползут трещины и дрожат камешки; в отрыве земля вздымается
## волной от него — пласты встают дыбом, комья и пыль тянет вверх следом. Потом пласты оседают, трещины гаснут.

const EARTH := Color(0.13, 0.09, 0.06)
const TOP := Color(0.23, 0.18, 0.14)
const DUST := Color(0.3, 0.26, 0.235)
const CRACKS := 11
const REACH := 2.7
## Полоса земли узкая: к камере и вглубь всё короче, чтобы не вылезло за край.
const DEPTH := 0.55
## Кольца пластов: радиус, сколько, размер, насколько встают.
const RINGS := [[0.6, 9, 0.27, 0.3], [1.15, 13, 0.32, 0.46], [1.75, 16, 0.26, 0.28], [2.3, 14, 0.17, 0.14]]
## Волна идёт от стоп: столько секунд на метр.
const WAVE := 0.045
const LIES := 2.4

var _power := 1.0
var _cracks: Node3D
var _crack_material: StandardMaterial3D
var _pebbles: CPUParticles3D


## Трещины растут time секунд; glow — свет изнутри (дух второй фазы).
static func spawn(parent: Node, at: Vector3, power: float, time: float, glow := Color.BLACK) -> GroundHeave:
	var heave := GroundHeave.new()
	heave._power = power
	parent.add_child(heave)
	heave.global_position = at
	heave._crack(time, glow)
	return heave


func _crack(time: float, glow: Color) -> void:
	_crack_material = StandardMaterial3D.new()
	_crack_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_crack_material.albedo_color = Color(0.015, 0.012, 0.01)
	_crack_material.roughness = 1.0
	_crack_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_crack_material.emission_enabled = glow != Color.BLACK
	_crack_material.emission = glow
	_crack_material.emission_energy_multiplier = 0.0
	_cracks = Node3D.new()
	_cracks.position.y = 0.025
	_cracks.scale = Vector3(0.12, 1.0, 0.12)
	add_child(_cracks)
	for i in CRACKS:
		var line := MeshInstance3D.new()
		line.mesh = _crack_mesh(TAU * (i + randf_range(-0.3, 0.3)) / CRACKS, randf_range(0.65, 1.0) * REACH * _power)
		line.material_override = _crack_material
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cracks.add_child(line)
	# Ползут рывками: земля держит и сдаётся.
	var grow := create_tween()
	for step: Array in [[0.3, 0.3], [0.38, 0.3], [0.62, 0.4]]:
		grow.tween_property(_cracks, "scale", Vector3(step[0], 1.0, step[0]), time * step[1]).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	create_tween().tween_property(_crack_material, "emission_energy_multiplier", 1.6, time)
	_pebbles = _clods(14, 0.35, 0.5, 1.4, 30.0)
	_pebbles.one_shot = false
	_pebbles.explosiveness = 0.0
	_pebbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_pebbles.emission_box_extents = Vector3(1.1, 0.0, 0.7) * _power
	_pebbles.scale_amount_max = 0.6
	_pebbles.emitting = true


## Отрыв.
func burst() -> void:
	_pebbles.emitting = false
	var spread := create_tween()
	spread.tween_property(_cracks, "scale", Vector3.ONE, 0.09).set_ease(Tween.EASE_OUT)
	for ring: Array in RINGS:
		for i: int in ring[1]:
			_slab(TAU * (i + randf_range(-0.35, 0.35)) / ring[1], ring[0] * randf_range(0.88, 1.12) * _power, ring[2] * randf_range(0.75, 1.3) * _power, ring[3] * randf_range(0.7, 1.25) * _power)
	_clods(70, 1.1, 4.0, 10.5, 24.0).emitting = true
	_clods(46, 0.8, 2.5, 6.0, 62.0).emitting = true
	_dust(44, 1.5, Vector3(0.7, 0.1, 0.5), 2.0, 7.5, 14.0, 3.5).emitting = true
	_dust(60, 1.4, Vector3(1.3, 0.05, 0.6), 1.5, 4.0, 85.0, 5.0).emitting = true
	_fade(LIES)


## Сбили в присесте: прыжка не будет.
func settle() -> void:
	_pebbles.emitting = false
	_fade(0.4)


## Только трещины: погаснут сами через wait секунд.
func settle_after(wait: float) -> void:
	create_tween().tween_callback(settle).set_delay(wait)


func _fade(wait: float) -> void:
	var fade := create_tween()
	fade.tween_property(_crack_material, "emission_energy_multiplier", 0.0, minf(wait, 0.9))
	fade.tween_interval(maxf(wait - 0.9, 0.0))
	fade.tween_property(_crack_material, "albedo_color:a", 0.0, 1.0)
	fade.tween_callback(queue_free)


## Пласт: лежит вровень с землёй, волна доходит — край встаёт дыбом, потом оседает.
func _slab(ang: float, far: float, size: float, height: float) -> void:
	var slab := MeshInstance3D.new()
	slab.mesh = _slab_mesh(size)
	add_child(slab)
	var out := Vector3(sin(ang), 0.0, cos(ang) * DEPTH)
	slab.position = out * far + Vector3(0.0, -0.3 * _power, 0.0)
	slab.rotation = Vector3(0.0, ang, 0.0)
	slab.visible = false
	var tilt := -randf_range(0.5, 1.15)
	var rise := slab.create_tween()
	rise.tween_interval(maxf(far - 0.75 * _power, 0.0) * WAVE)
	rise.tween_callback(slab.show)
	rise.tween_property(slab, "position", out * (far + 0.12 * _power) + Vector3(0.0, height, 0.0), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rise.parallel().tween_property(slab, "rotation:x", tilt, 0.12)
	rise.parallel().tween_property(slab, "rotation:z", randf_range(-0.35, 0.35), 0.12)
	rise.tween_property(slab, "position:y", height * 0.22, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	rise.parallel().tween_property(slab, "rotation:x", tilt * 0.55, 0.28)
	rise.tween_interval(LIES - 0.9)
	rise.tween_property(slab, "position:y", -0.35 * _power, 1.1).set_trans(Tween.TRANS_SINE)


## Рваный многоугольник толщиной в ладонь-две: верх — утоптанная земля, бока темнее.
func _slab_mesh(size: float) -> ArrayMesh:
	var points: Array[Vector3] = []
	var count := randi_range(5, 7)
	for i in count:
		var a := TAU * (i + randf_range(-0.25, 0.25)) / count
		points.append(Vector3(cos(a) * randf_range(0.75, 1.15), 0.0, sin(a) * randf_range(0.6, 0.95)) * size)
	var down := Vector3(0.0, -size * randf_range(0.4, 0.6), 0.0)
	var shade := randf_range(0.75, 1.15)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Рёбра резкие: это ком земли, а не миска.
	tool.set_smooth_group(-1)
	for i in count:
		var a := points[i]
		var b := points[(i + 1) % count]
		for v: Array in [[Vector3.ZERO, TOP], [a, TOP], [b, TOP], [a, EARTH], [a * 0.92 + down, EARTH], [b, EARTH], [b, EARTH], [a * 0.92 + down, EARTH], [b * 0.92 + down, EARTH]]:
			tool.set_color((v[1] as Color) * shade)
			tool.add_vertex(v[0])
	tool.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	return tool.commit()


## Ломаная полоса от стоп наружу, к концу сходит на нет.
func _crack_mesh(ang: float, length: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	tool.set_normal(Vector3.UP)
	var steps := 9
	for i in steps + 1:
		var t := float(i) / steps
		var bend := ang + (randf_range(-0.16, 0.16) if i > 0 else 0.0)
		var at := Vector3(sin(bend), 0.0, cos(bend) * DEPTH) * length * t
		var side := Vector3(cos(ang), 0.0, -sin(ang)) * lerpf(0.09, 0.0, t) * _power * randf_range(0.6, 1.3)
		tool.add_vertex(at - side)
		tool.add_vertex(at + side)
	return tool.commit()


func _clods(count: int, life: float, slow: float, fast: float, spread: float) -> CPUParticles3D:
	var clods := HitSpark.new()
	# Живут вместе с узлом: HitSpark сам себя убирает только в разовой вспышке.
	clods.amount = count
	clods.lifetime = life
	clods.direction = Vector3.UP
	clods.spread = spread
	clods.gravity = Vector3(0.0, -15.0, 0.0)
	clods.initial_velocity_min = slow * _power
	clods.initial_velocity_max = fast * _power
	clods.scale_amount_min = 0.4
	clods.scale_amount_max = 2.0 * _power
	clods.angular_velocity_min = -400.0
	clods.angular_velocity_max = 400.0
	clods.color = TOP.srgb_to_linear()
	clods.position.y = 0.05
	add_child(clods)
	return clods


## Пыль: столбом вверх за великаном (узкий разлёт) или низом в стороны (широкий).
func _dust(count: int, life: float, box: Vector3, slow: float, fast: float, spread: float, drag: float) -> CPUParticles3D:
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.emitting = false
	dust.explosiveness = 0.85
	dust.amount = count
	dust.lifetime = life
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = box * _power
	dust.direction = Vector3.UP
	dust.spread = spread
	dust.gravity = Vector3(0.0, -0.6, 0.0)
	dust.initial_velocity_min = slow * _power
	dust.initial_velocity_max = fast * _power
	dust.damping_min = drag
	dust.damping_max = drag * 1.6
	dust.angle_max = 360.0
	dust.scale_amount_min = 0.9 * _power
	dust.scale_amount_max = 2.3 * _power
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	dust.scale_amount_curve = grow
	var ramp := Gradient.new()
	ramp.set_color(0, Color(DUST, 0.26))
	ramp.set_color(1, Color(DUST, 0.0))
	dust.color_ramp = ramp
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var edge := Gradient.new()
	edge.set_color(0, Color.WHITE)
	edge.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	soft.gradient = edge
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.albedo_texture = soft
	material.roughness = 1.0
	var quad := QuadMesh.new()
	quad.material = material
	dust.mesh = quad
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)
	# Первый кадр частицы рисуются ещё без своего цвета — тёмным шаром в одной точке.
	dust.transparency = 1.0
	dust.create_tween().tween_property(dust, "transparency", 0.0, 0.1).set_delay(0.05)
	return dust
