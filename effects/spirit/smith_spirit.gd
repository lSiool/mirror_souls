class_name SmithSpirit
extends Node3D
## Проклятый дух Безмолвного Кузнеца (§6.3, 2026-12-24): голова с лицом, руки и рваное тело-лента, которое тянется по
## следу головы. Пока он выходит, хвост остаётся в груди — дух именно вытягивается из тела. Летит по точкам
## (fly), кричит (scream), уходит дымом (dissolve). Только показывает: урон и сцену ведёт Blacksmith.

const COLOR := Color(0.55, 0.3, 0.95)
const LENGTH := 3.6
const JOINTS := 30
const BODY_WIDTH := 0.62
const FACE_SIZE := 1.35
const BODY := preload("res://effects/spirit/spirit_body.gdshader")
const FACE := preload("res://effects/spirit/spirit_face.gdshader")
const SMOKE := preload("res://effects/spirit/spirit_smoke.gdshader")

## Крик: рот открыт, руки раскинуты.
var scream := 0.0
var _head := Vector3.ZERO
var _track: Array[Vector3] = []
var _hands: Array[Vector3] = []
var _mesh := ImmediateMesh.new()
var _body_look := ShaderMaterial.new()
var _face_look := ShaderMaterial.new()
var _face := MeshInstance3D.new()
var _light := OmniLight3D.new()
var _trail: GPUParticles3D
var _time := 0.0


static func spawn(parent: Node, at: Vector3) -> SmithSpirit:
	var spirit := SmithSpirit.new()
	parent.add_child(spirit)
	spirit._make(at)
	return spirit


func _make(at: Vector3) -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_head = at
	for i in 160:
		_track.append(at)
	_hands = [at, at]
	_body_look.shader = BODY
	var body := MeshInstance3D.new()
	body.mesh = _mesh
	body.extra_cull_margin = 50.0
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	_face_look.shader = FACE
	_face_look.render_priority = 1
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * FACE_SIZE
	quad.material = _face_look
	_face.mesh = quad
	_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_face)
	_light.light_color = COLOR
	_light.light_energy = 2.4
	_light.omni_range = 7.0
	add_child(_light)
	_trail = _smoke()
	add_child(_trail)
	_draw()


## Дым за духом: те же рваные струйки, что идут с самого Кузнеца.
func _smoke() -> GPUParticles3D:
	var look := ShaderMaterial.new()
	look.shader = SMOKE
	look.set_shader_parameter(&"density", 0.5)
	var puff := QuadMesh.new()
	puff.size = Vector2(0.9, 1.3)
	puff.material = look
	var how := ParticleProcessMaterial.new()
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	how.emission_sphere_radius = 0.35
	how.gravity = Vector3(0.0, 0.5, 0.0)
	how.angle_max = 360.0
	how.scale_min = 0.6
	how.scale_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var texture := GradientTexture1D.new()
	texture.gradient = ramp
	how.color_ramp = texture
	var smoke := GPUParticles3D.new()
	smoke.amount = 44
	smoke.lifetime = 1.1
	smoke.local_coords = false
	smoke.process_material = how
	smoke.draw_pass_1 = puff
	smoke.visibility_aabb = AABB(Vector3.ONE * -20.0, Vector3.ONE * 40.0)
	return smoke


## Пролететь по точкам (в мире) за time секунд; ease — как у Tween: разгон или торможение.
func fly(points: Array[Vector3], time: float, ease: Tween.EaseType, trans := Tween.TRANS_SINE) -> void:
	var path := Curve3D.new()
	path.add_point(_head)
	for point in points:
		path.add_point(point)
	for i in range(1, path.point_count - 1):
		var bend := (path.get_point_position(i + 1) - path.get_point_position(i - 1)) / 5.0
		path.set_point_in(i, -bend)
		path.set_point_out(i, bend)
	var move := create_tween()
	move.tween_method(func(t: float) -> void: _head = path.sample_baked(t * path.get_baked_length(), true), 0.0, 1.0, time).set_trans(trans).set_ease(ease)
	await move.finished


func cry(open: float, time: float) -> void:
	create_tween().tween_property(self, ^"scream", open, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Тает: лента и лицо гаснут, дым догорает сам.
func dissolve(time := 0.4) -> void:
	_trail.emitting = false
	var fade := create_tween()
	fade.tween_method(_set_fade, 1.0, 0.0, time)
	fade.tween_interval(_trail.lifetime)
	fade.tween_callback(queue_free)


func _set_fade(amount: float) -> void:
	_body_look.set_shader_parameter(&"fade", amount)
	_face_look.set_shader_parameter(&"fade", amount)
	_light.light_energy = 2.4 * amount


func _process(delta: float) -> void:
	_time += delta
	# След головы — точками через равный путь: длина тела не зависит от скорости.
	var step := LENGTH / _track.size()
	while _track[0].distance_to(_head) > step:
		_track.push_front(_track[0].move_toward(_head, step))
		_track.pop_back()
	_draw(delta)


## Точка тела: 0 — голова, 1 — хвост; хвост ходит волной.
func _spine(along: float, side: Vector3) -> Vector3:
	var at := _track[mini(int(along * (_track.size() - 1)), _track.size() - 1)]
	return at + side * sin(_time * 7.0 - along * 9.0) * 0.32 * along * minf(at.distance_to(_track[-1]), 1.0)


func _draw(delta := 0.0) -> void:
	var camera := get_viewport().get_camera_3d()
	var look := camera.global_basis.z if camera else Vector3.BACK
	var way := _head - _track[24]
	way = way.normalized() if way.length() > 0.05 else Vector3.UP
	var side := way.cross(look).normalized()
	if not side.is_normalized():
		side = Vector3.RIGHT
	_mesh.clear_surfaces()
	var spine: Array[Vector3] = []
	var widths: Array[float] = []
	for i in JOINTS:
		var a := float(i) / (JOINTS - 1)
		spine.append(_spine(a, side))
		# Шея, плечи, дальше сужается в хвост.
		widths.append(BODY_WIDTH * (lerpf(0.45, 1.0, smoothstep(0.02, 0.16, a)) * pow(1.0 - a, 0.7) + 0.03))
	_ribbon(spine, widths, look)
	var shoulder := _spine(0.13, side)
	for i in 2:
		var sign := -1.0 if i == 0 else 1.0
		var hand := shoulder + side * sign * lerpf(0.7, 1.35, scream) + way * lerpf(-0.75, 0.55, scream)
		hand += side * sin(_time * 5.0 + i * 2.0) * 0.1
		_hands[i] = _hands[i].lerp(hand, 1.0 - exp(-9.0 * delta)) if delta > 0.0 else hand
		var elbow := (shoulder + _hands[i]) * 0.5 + side * sign * 0.28 - way * 0.2
		var from := shoulder + side * sign * 0.2
		var arm: Array[Vector3] = []
		var thick: Array[float] = []
		for k in 9:
			var t := k / 8.0
			arm.append(from.lerp(elbow, t).lerp(elbow.lerp(_hands[i], t), t))
			thick.append(lerpf(0.24, 0.13, t))
		_ribbon(arm, thick, look)
		var reach := (_hands[i] - elbow).normalized()
		for finger in [-0.6, -0.2, 0.2, 0.6]:
			var tip: Vector3 = _hands[i] + reach.rotated(look, finger) * 0.5
			_ribbon([_hands[i] - reach * 0.08, _hands[i].lerp(tip, 0.55), tip], [0.075, 0.06, 0.004], look)
	_face.global_basis = camera.global_basis if camera else Basis.IDENTITY
	_face.rotate(look, clampf(-way.x * 0.45, -0.45, 0.45))
	_face.global_position = _head + look * 0.25
	_face_look.set_shader_parameter(&"scream", scream)
	_light.global_position = _head + look * 0.6
	_trail.global_position = _track[30]


func _ribbon(points: Array[Vector3], widths: Array[float], look: Vector3) -> void:
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _body_look)
	var across := Vector3.RIGHT
	for i in points.size():
		var along := points[maxi(i - 1, 0)] - points[mini(i + 1, points.size() - 1)]
		var turn := along.cross(look)
		if turn.length() > 0.001:
			across = turn.normalized()
		var v := float(i) / (points.size() - 1)
		_mesh.surface_set_uv(Vector2(0.0, v))
		_mesh.surface_add_vertex(points[i] - across * widths[i])
		_mesh.surface_set_uv(Vector2(1.0, v))
		_mesh.surface_add_vertex(points[i] + across * widths[i])
	_mesh.surface_end()
