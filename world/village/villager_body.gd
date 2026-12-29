class_name VillagerBody
extends Node3D
## Облик крестьянина-заглушка: капсула, голова, козырёк (куда смотрит), ноша или инструмент ящиком, над головой —
## имя клипа, который здесь должен играть. Моделей и анимаций пока нет: когда появятся, меняется только этот файл —
## play() включит клип, hold() вложит вещь в руку, sit() станет частью клипа.

const TURN := 6.0
const SEAT_DROP := 0.42
const SAY_FADE := 0.35
const SAY_COLOR := Color(0.93, 0.89, 0.8)
const CLIP_COLOR := Color(0.62, 0.74, 0.85, 0.75)

## Имена клипов над головами: видны в отладочной сборке, F6 — показать или спрятать.
static var show_clips := OS.is_debug_build()

var clip := &""
var held := &""
## Куда смотрит (рад, 0 — к камере): поворачивается плавно.
var yaw := 0.0

var _figure: Node3D
var _prop: MeshInstance3D
var _clip_label: Label3D
var _speech: Label3D
var _speech_tween: Tween
var _seat := 0.0


func setup(data: VillagerData) -> void:
	name = &"Body"
	_figure = Node3D.new()
	add_child(_figure)
	var cloth := _paint(data.color)
	var head_size := 0.19 if data.height > 1.4 else 0.17
	var trunk := CapsuleMesh.new()
	trunk.radius = data.girth
	trunk.height = data.height - head_size * 1.6
	trunk.material = cloth
	_part(trunk, Vector3(0.0, trunk.height * 0.5, 0.0))
	var skin := _paint(data.color.lerp(Color(0.62, 0.48, 0.38), 0.6))
	var head := SphereMesh.new()
	head.radius = head_size
	head.height = head_size * 2.0
	head.material = skin
	_part(head, Vector3(0.0, data.height - head_size, 0.0))
	var brim := BoxMesh.new()
	brim.size = Vector3(head_size * 1.5, 0.05, 0.2)
	brim.material = cloth
	_part(brim, Vector3(0.0, data.height - head_size * 0.6, head_size + 0.04))
	_prop = _part(BoxMesh.new(), Vector3.ZERO)
	_prop.visible = false
	if data.lantern:
		var lamp := _part(_box(&"lantern", true), VillagerActs.PROPS[&"lantern"][2])
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.66, 0.34)
		light.light_energy = 1.1
		light.omni_range = 5.0
		lamp.add_child(light)
	_clip_label = _label(34, CLIP_COLOR, data.height + 0.22)
	_speech = _label(52, SAY_COLOR, data.height + 0.42)
	_speech.modulate.a = 0.0
	# Реплика — поверх имён клипов соседей.
	_speech.render_priority = 4
	_speech.outline_render_priority = 3


## Включить клип: пока — только его имя над головой.
func play(id: StringName) -> void:
	if id == clip:
		return
	clip = id
	_clip_label.text = "%s · %s" % [id, VillagerActs.title(id)]


## Вещь в руках (VillagerActs.PROPS); пусто — руки свободны.
func hold(prop: StringName) -> void:
	if prop == held:
		return
	held = prop
	_prop.visible = prop != &""
	if prop != &"":
		_prop.mesh = _box(prop)
		_prop.position = VillagerActs.PROPS[prop][2]
		_prop.rotation = VillagerActs.PROPS[prop][3]


func sit(down: bool) -> void:
	_seat = SEAT_DROP if down else 0.0


## Повернуться к направлению в плане; delta = 0 — сразу.
func face(angle: float, delta := 0.0) -> void:
	yaw = angle if delta <= 0.0 else lerp_angle(yaw, angle, 1.0 - exp(-TURN * delta))
	_figure.rotation.y = yaw


## Реплика над головой: проявляется, держится по длине текста и гаснет.
func say(text: String) -> void:
	_speech.text = text
	if _speech_tween:
		_speech_tween.kill()
	_speech_tween = create_tween()
	_speech_tween.tween_property(_speech, "modulate:a", 1.0, SAY_FADE)
	_speech_tween.tween_interval(say_time(text) - SAY_FADE * 2.0)
	_speech_tween.tween_property(_speech, "modulate:a", 0.0, SAY_FADE)


func hush() -> void:
	if _speech_tween:
		_speech_tween.kill()
	_speech.modulate.a = 0.0


func is_saying() -> bool:
	return _speech_tween != null and _speech_tween.is_running()


static func say_time(text: String) -> float:
	return clampf(1.4 + text.length() * 0.055, 1.8, 5.5)


func _process(delta: float) -> void:
	_figure.position.y = move_toward(_figure.position.y, -_seat, delta * 1.6)
	_clip_label.visible = show_clips and not is_saying()
	# Контур Label3D гаснет отдельно от букв.
	_speech.outline_modulate.a = _speech.modulate.a


func _part(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	_figure.add_child(part)
	return part


func _box(prop: StringName, glows := false) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = VillagerActs.PROPS[prop][0]
	box.material = _paint(VillagerActs.PROPS[prop][1])
	if glows:
		box.material.emission_enabled = true
		box.material.emission = VillagerActs.PROPS[prop][1]
		box.material.emission_energy_multiplier = 2.0
	return box


func _paint(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	return material


func _label(size: int, color: Color, at: float) -> Label3D:
	var label := Label3D.new()
	label.font_size = size
	label.pixel_size = 0.006
	label.modulate = color
	label.outline_size = 12
	label.outline_modulate = Color(0.0, 0.0, 0.02, color.a)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.shaded = false
	label.width = 780.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.position.y = at
	add_child(label)
	return label
