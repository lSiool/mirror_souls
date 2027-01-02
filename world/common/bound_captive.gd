class_name BoundCaptive
extends Interactable
## Связанный пленник: развязать — флаг мира, короткая благодарность, и он уходит своей дорогой
## (Травница возвращается к часовне, §8.9). Развязанного больше не встретить здесь.

@export var flag: StringName
@export var captive_name := "Пленница"
@export var free_prompt := "Развязать"
@export var thanks := PackedStringArray()
## Живой облик (LOOKS). Пусто или нет клипов — капсула.
@export var look: StringName
@export var look_color := Color(0.22, 0.26, 0.2)
## Благодарность делом (пленники Пекла, §8.13): предмет в руки и отзвуки. Пусто и 0 — без награды.
@export var reward_item: StringName
@export var reward_amount := 1
@export var reward_echoes := 0

## Облик: модель, рост, место от узла, клип «связана» по кругу и «развязали — встаёт», витки верёвки на руках,
## верёвка от кольца в стене (ring — где кольцо от узла). Свободная стоит, где встала: уйдёт, когда комната загрузится снова.
const LOOKS := {
	&"herbalist": {
		scene = "res://assets/characters/herbalist/herbalist.glb", height = 1.68, at = Vector3(0.0, 0.0, -0.58), yaw = -0.21,
		tied = "res://assets/characters/herbalist/clips/captive_tied.glb", free = "res://assets/characters/herbalist/clips/captive_free.glb",
		## Потом просто стоит: общая стойка героя — боевая, с кулаками.
		stand = "res://assets/characters/herbalist/clips/captive_stand.glb",
		ropes = "res://assets/characters/herbalist/clips/captive_ropes.glb",
		lead = "res://assets/props/village/prop_captive_rope.glb", ring = Vector3(0.4, 1.01, -1.18), lead_end = Vector3(-0.356, -0.57, 0.42),
		shine = {"cloth": 0.12, "leather": 0.3, "skin": 0.3, "face": 0.3, "hair": 0.15},
	},
}
const BLEND := 0.3

var _anim: AnimationPlayer
var _skirt: Array[SkeletonModifier3D] = []
var _ropes: Array[Node3D] = []
var _lead: Node3D


func _ready() -> void:
	super()
	if GameState.has_flag(flag):
		queue_free()
		return
	prompt = free_prompt
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 2.0, 2.6)
	shape.shape = box
	shape.position.y = 1.0
	add_child(shape)
	if LOOKS.has(look) and ResourceLoader.exists(LOOKS[look].tied) and ResourceLoader.exists(LOOKS[look].free):
		_dress(LOOKS[look])
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = look_color
	# Сидит в углу, сжавшись: тело ниже и наклонено.
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.32
	capsule.height = 1.1
	capsule.material = material
	body.mesh = capsule
	body.position = Vector3(0.0, 0.55, -1.2)
	body.rotation.z = 0.25
	add_child(body)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.18
	sphere.height = 0.36
	sphere.material = material
	head.mesh = sphere
	head.position = Vector3(0.18, 1.12, -1.2)
	add_child(head)
	var rope_material := StandardMaterial3D.new()
	rope_material.albedo_color = Color(0.55, 0.45, 0.3)
	for y in [0.45, 0.7]:
		var rope := MeshInstance3D.new()
		var band := BoxMesh.new()
		band.size = Vector3(0.72, 0.06, 0.72)
		band.material = rope_material
		rope.mesh = band
		rope.position = Vector3(0.0, y, -1.2)
		add_child(rope)


func interact(_by: Player) -> void:
	GameState.set_flag(flag)
	enabled = false
	for i in thanks.size():
		if i > 0 and _anim:
			get_tree().create_timer(_anim.get_animation(&"free").length).timeout.connect(_say.bind(thanks[i]))
		else:
			_say(thanks[i])
	if reward_item != &"":
		GameState.add_item(reward_item, reward_amount)
	if reward_echoes > 0:
		GameState.add_echoes(reward_echoes)
		Events.echoes_found.emit(reward_echoes)
	if _anim:
		_rise()
		return
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3(1.0, 0.0, 1.0), 0.6).set_delay(1.0)
	tween.tween_callback(queue_free)


func _say(line: String) -> void:
	Events.message.emit("%s: %s" % [captive_name, line])


func _dress(data: Dictionary) -> void:
	var body := (load(data.scene) as PackedScene).instantiate() as Node3D
	body.scale = Vector3.ONE * data.height
	body.position = data.at
	body.rotation.y = data.yaw
	add_child(body)
	# Фартук — для грядки; в лесу её взяли без него.
	(body.find_child("Apron*", true, false) as Node3D).hide()
	var skeleton := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	KeepVolume.attach(skeleton)
	_skirt = [SkirtSway.attach(skeleton), skeleton.get_node(^"SkirtSpring")]
	for part in _skirt:
		part.influence = 0.0                   # на коленях подол лежит, как снято
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(i) as BaseMaterial3D
			material.metallic_specular = data.shine.get(material.resource_name, 0.3)
	var clips := AnimationLibrary.new()
	for clip: StringName in [&"tied", &"free", &"stand"]:
		var moves: Animation = NpcModel.read_act(data[clip]).body
		moves.loop_mode = Animation.LOOP_NONE if clip == &"free" else Animation.LOOP_LINEAR
		clips.add_animation(clip, moves)
	_anim = AnimationPlayer.new()
	body.add_child(_anim)
	_anim.add_animation_library(&"", clips)
	_anim.playback_default_blend_time = BLEND
	_anim.play(&"tied", 0.0)
	_anim.seek(0.0, true)
	_tie(data, body, skeleton)


## Витки — на кистях, как они лежат в первом кадре; верёвка — от кольца в стене.
func _tie(data: Dictionary, body: Node3D, skeleton: Skeleton3D) -> void:
	var coils := (load(data.ropes) as PackedScene).instantiate() as Node3D
	for coil: MeshInstance3D in coils.find_children("*", "MeshInstance3D", true, false):
		var hand := BoneAttachment3D.new()
		hand.bone_name = "RightHand" if coil.name.contains("Right") else "LeftHand"
		skeleton.add_child(hand)
		var bone := skeleton.get_bone_global_pose(skeleton.find_bone(hand.bone_name))
		# Витки сняты в метрах, как стоит тело, — без его размера.
		var at := (body.transform * skeleton.transform * bone).affine_inverse() * Transform3D(Basis(Vector3.UP, data.yaw), data.at)
		coil.get_parent().remove_child(coil)
		coil.owner = null
		hand.add_child(coil)
		coil.transform = at * coil.transform
		_ropes.append(coil)
	coils.free()
	_lead = (load(data.lead) as PackedScene).instantiate()
	_lead.position = data.ring
	add_child(_lead)


## Верёвка спадает: витки — на пол, конец от кольца повисает вдоль стены. Она встаёт.
func _rise() -> void:
	var data: Dictionary = LOOKS[look]
	var fall := create_tween().set_parallel()
	for coil in _ropes:
		coil.reparent(self)
		fall.tween_method(_drop.bind(coil, coil.transform), 0.0, 1.0, 0.35)
	var hang := Quaternion((data.lead_end as Vector3).normalized(), Vector3.DOWN)
	fall.tween_property(_lead, "quaternion", hang, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_anim.play(&"free")
	_anim.queue(&"stand")


## Виток падает и ложится плашмя (начало его сетки — не в середине, поэтому считаем от середины).
func _drop(part: float, coil: MeshInstance3D, from: Transform3D) -> void:
	var box := coil.get_aabb()
	var thin := box.size.min_axis_index()
	var up := Vector3.ZERO
	up[thin] = 1.0
	up = (from.basis * up).normalized()
	var flat := Basis(Quaternion(up, Vector3.UP if up.y >= 0.0 else Vector3.DOWN))
	var middle := from * box.get_center()
	middle.y = lerpf(middle.y, box.size[thin] * from.basis.get_scale().y * 0.5, part * part)
	coil.basis = Basis.IDENTITY.slerp(flat, part) * from.basis
	coil.position = middle - coil.basis * box.get_center()


func _process(_delta: float) -> void:
	if _anim == null or _anim.current_animation == &"tied":
		return
	var risen := 1.0
	if _anim.current_animation == &"free":
		# Пока она встаёт и отряхивается, подол лежит, как в клипе (skirt_over.py), потом — снова слушается ног.
		risen = smoothstep(0.88, 0.98, _anim.current_animation_position / _anim.current_animation_length)
	for part in _skirt:
		part.influence = risen
