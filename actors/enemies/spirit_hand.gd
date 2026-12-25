class_name SpiritHand
extends Node3D
## Рука духа из-под земли (§6.3, вторая фаза Кузнеца): чёрная кость в корнях, внутри фиолетовый огонь. Под героем
## разгорается круг и ползут трещины, потом земля взлетает и рука бьёт. Три удара (ролики H3, 2026-12-25):
## PALM — в бою (выбор автора): встаёт за героем раскрытой ладонью к камере и обрушивается сверху, когти входят в землю.
## Запас для других приёмов: SIDE — встаёт сбоку от круга и накрывает его взмахом вбок или внутрь;
## UP — снизу вверх, прямо под героем, и когти захлопываются.
## Модель и скелет — tools/characters/spirit_hand/rig_hand.py; движение — таблицы поз ниже, клипов нет.

enum Strike { UP, PALM, SIDE }

const MODEL := "res://assets/characters/spirit_hand/spirit_hand.glb"
const COLOR := Color(0.55, 0.3, 0.95)
## Кость темнее, чем на модели: в ролике она почти чёрная.
const BONE_TINT := Color(0.5, 0.43, 0.45)
## Высота руки от корней до когтей, м. Ладонь к камере крупнее: она должна накрыть весь круг.
const SIZE := {Strike.UP: 3.5, Strike.PALM: 4.5, Strike.SIDE: 3.5}
## Сколько горит круг до удара (UP) и до того, как рука покажется (PALM, SIDE), с.
const WARN := {Strike.UP: 0.9, Strike.PALM: 0.55, Strike.SIDE: 0.55}
## Когда удар достаёт после того, как земля взлетела, и сколько он опасен.
const HIT_AT := {Strike.UP: 0.03, Strike.PALM: 0.7, Strike.SIDE: 0.62}
const HIT_TIME := 0.22
const HIT_BOX := {Strike.UP: Vector3(1.8, 2.6, 3.0), Strike.PALM: Vector3(2.2, 1.6, 3.0), Strike.SIDE: Vector3(2.5, 1.5, 3.0)}
## Где рука выходит из земли, от круга, м: x — в сторону, откуда бьёт, z — в глубину.
const BASE := {Strike.UP: Vector3(-0.25, 0.0, 0.0), Strike.PALM: Vector3(-0.4, 0.0, -2.2), Strike.SIDE: Vector3(-2.1, 0.0, 0.0)}
## Разворот: 0 — ладонь к камере; вбок — видны и сгиб, и растопыренные пальцы.
const YAW := {Strike.UP: 1.05, Strike.PALM: 0.18, Strike.SIDE: 1.05}
const LIES := {Strike.UP: 1.4, Strike.PALM: 2.0, Strike.SIDE: 1.9}

## Позы: секунда, высота (доля SIZE), сгиб трёх звеньев предплечья, кисти, пальцев (три сустава), большого пальца, рад;
## «+» — в сторону удара. Последнее — как приходит в эту позу: степень (больше 1 — разгоняется, меньше — с рывка).
const POSES := {
	Strike.UP: [
		[0.0, -1.02, 0.0, 0.0, 0.0, 0.0, 0.1, 0.1, 0.1, 0.2, 1.0],
		[0.1, 0.03, -0.05, -0.06, -0.08, -0.25, -0.12, 0.05, 0.1, -0.25, 0.7],
		[0.17, 0.05, 0.0, 0.02, 0.05, -0.1, 0.1, 0.15, 0.2, 0.0, 1.0],
		[0.26, 0.0, 0.06, 0.12, 0.16, 0.45, 1.05, 1.2, 0.75, 1.05, 2.0],
		[0.8, -0.03, 0.05, 0.1, 0.14, 0.4, 1.15, 1.3, 0.85, 1.15, 1.0],
		[1.35, -1.05, 0.02, 0.04, 0.06, 0.25, 1.2, 1.35, 0.9, 1.2, 2.2],
	],
	Strike.PALM: [
		[0.0, -1.02, 0.0, 0.0, 0.0, 0.3, 0.7, 0.8, 0.5, 0.5, 1.0],
		[0.15, 0.0, -0.04, -0.04, -0.04, 0.1, 0.4, 0.5, 0.35, 0.2, 0.7],
		[0.52, 0.03, -0.1, -0.12, -0.14, -0.2, -0.1, 0.05, 0.1, -0.35, 0.7],
		[0.7, -0.12, 0.4, 0.5, 0.48, -0.05, 0.45, 0.85, 0.5, 0.35, 2.4],
		[0.8, -0.1, 0.4, 0.5, 0.48, -0.1, 0.52, 0.9, 0.55, 0.45, 0.8],
		[1.35, -0.12, 0.38, 0.5, 0.5, -0.08, 0.7, 1.05, 0.65, 0.6, 1.0],
		[1.95, -0.8, 0.3, 0.46, 0.5, 0.2, 0.8, 1.15, 0.75, 0.7, 2.0],
	],
	Strike.SIDE: [
		[0.0, -1.02, 0.0, 0.0, 0.0, 0.3, 0.7, 0.8, 0.5, 0.5, 1.0],
		[0.15, 0.0, -0.05, -0.05, -0.05, 0.1, 0.35, 0.4, 0.3, 0.2, 0.7],
		[0.46, 0.02, -0.12, -0.16, -0.2, -0.45, -0.12, 0.1, 0.15, -0.25, 0.8],
		[0.62, -0.17, 0.4, 0.48, 0.44, 0.02, 0.6, 0.72, 0.55, 0.45, 2.4],
		[0.72, -0.15, 0.4, 0.48, 0.44, -0.02, 0.68, 0.8, 0.6, 0.55, 0.8],
		[1.25, -0.16, 0.38, 0.48, 0.46, 0.0, 0.82, 0.95, 0.7, 0.75, 1.0],
		[1.8, -0.8, 0.3, 0.46, 0.5, 0.2, 0.9, 1.05, 0.8, 0.85, 2.0],
	],
}
## Звук — одна запись на всю руку: земля рвётся, скрипит кость, на этой секунде — удар ладони. Ложится на удар любого вида.
const STRIKE_HEARD := 1.25
const HEARD_DB := 2.0
const FINGERS := ["Index", "Middle", "Ring", "Little"]
## Ладонь к камере: пальцы веером, рад, и согнуты по-разному — иначе когти стоят ровной вилкой.
const SPLAY := [-0.2, -0.05, 0.1, 0.28]
const CURL := [0.92, 1.08, 0.98, 1.15]
## Огонь на костях: кость, докуда по ней (0 — начало, 1 — конец), размер пламени, м. Горит вся рука: от предплечья
## до кончиков пальцев; кость стоит посреди пламени и закрывает его часть, поэтому огонь идёт изнутри.
const FIRES := [["Arm2", 0.2, Vector2(0.55, 0.7)], ["Arm3", 0.2, Vector2(0.6, 0.85)], ["Hand", 0.1, Vector2(0.85, 0.8)], ["Hand", 0.75, Vector2(0.75, 1.15)],
	["Index2", 0.3, Vector2(0.3, 0.5)], ["Middle2", 0.4, Vector2(0.32, 0.58)], ["Ring2", 0.3, Vector2(0.3, 0.5)], ["Little2", 0.3, Vector2(0.26, 0.42)],
	["Thumb2", 0.2, Vector2(0.28, 0.45)]]

var strike := Strike.UP
var damage := 18.0
## Куда гнётся и бьёт: 1 — вправо.
var side := 1.0

var _skeleton: Skeleton3D
var _body: Node3D
var _bones := {}
var _mark: StandardMaterial3D
var _heave: GroundHeave
var _hit: Hitbox
var _light: OmniLight3D
var _fires: Array[Flame] = []
var _time := 0.0
var _burst := false
var _struck := false


## Круг загорается сразу; at — точка на земле, куда придётся удар.
static func rise(parent: Node, at: Vector3, how: Strike, toward: float, hurts: float) -> SpiritHand:
	var hand := SpiritHand.new()
	hand.strike = how
	hand.side = toward
	hand.damage = hurts
	hand.position = (parent as Node3D).to_local(at) if parent is Node3D else at
	parent.add_child(hand)
	return hand


func _ready() -> void:
	add_to_group(&"spirit_hands")
	Sfx.play(&"smith_hand", global_position, HEARD_DB, maxf(STRIKE_HEARD - WARN[strike] - HIT_AT[strike], 0.0))
	# Рука движется кадрами, а не тактами: со сглаживанием физики она мелькала над землёй до удара, а огонь отставал.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mark = StandardMaterial3D.new()
	_mark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mark.albedo_color = Color(COLOR, 0.0)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.material = _mark
	var mark := MeshInstance3D.new()
	mark.mesh = disc
	mark.position.y = 0.03
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	create_tween().tween_property(_mark, "albedo_color:a", 0.45, WARN[strike]).set_trans(Tween.TRANS_SINE)
	_body = (load(MODEL) as PackedScene).instantiate() as Node3D
	_body.scale = Vector3.ONE * SIZE[strike]
	_body.rotation.y = YAW[strike] * side
	_body.position = _base()
	_body.visible = false
	add_child(_body)
	_skeleton = _body.find_child("Skeleton3D", true, false) as Skeleton3D
	for i in _skeleton.get_bone_count():
		_bones[_skeleton.get_bone_name(i)] = i
	for mesh: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var bone := mesh.mesh.surface_get_material(i).duplicate() as StandardMaterial3D
			bone.albedo_color = BONE_TINT
			bone.metallic = 0.0
			bone.metallic_texture = null
			bone.roughness_texture = null
			bone.roughness = 0.75
			bone.metallic_specular = 0.3
			mesh.set_surface_override_material(i, bone)
	_heave = GroundHeave.spawn(get_parent(), global_position + _base(), 0.8, WARN[strike], COLOR)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.omni_range = 5.0
	_light.light_energy = 0.0
	add_child(_light)
	create_tween().tween_property(_light, "light_energy", 1.4, WARN[strike])
	_hit = Hitbox.new()
	_hit.collision_layer = 0
	_hit.collision_mask = 1 << 1
	_hit.damage = damage
	_hit.knockback = 6.0
	var box := BoxShape3D.new()
	box.size = HIT_BOX[strike]
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = box.size.y * 0.5
	_hit.add_child(shape)
	add_child(_hit)


## Где рука выходит из земли, от круга.
func _base() -> Vector3:
	return BASE[strike] * Vector3(side, 1.0, 1.0)


func _physics_process(delta: float) -> void:
	_time += delta
	var t: float = _time - WARN[strike]
	if t < 0.0:
		return
	if not _burst:
		_burst = true
		_break_out()
	if not _struck and t >= HIT_AT[strike]:
		_struck = true
		_hit.active = true
		Events.camera_shake_requested.emit(0.3 if strike == Strike.UP else 0.5, 0.25)
		if strike != Strike.UP:
			var dent := GroundHeave.spawn(get_parent(), global_position, 0.55, 0.05, COLOR)
			dent.burst()
	if _hit.active and t >= HIT_AT[strike] + HIT_TIME:
		_hit.active = false
	if t >= LIES[strike]:
		queue_free()


func _process(_delta: float) -> void:
	if not _burst:
		return
	_pose(_time - WARN[strike])
	for i in _fires.size():
		var bone: Transform3D = _skeleton.global_transform * _skeleton.get_bone_global_pose(_bones[FIRES[i][0]])
		_fires[i].global_position = bone * Vector3(0.0, FIRES[i][1] * _long(FIRES[i][0]), 0.0)
		_fires[i].fade = clampf((_fires[i].global_position.y - global_position.y) * 4.0, 0.0, 1.0)
	if not _fires.is_empty():
		_light.global_position = _fires[2].global_position + (Vector3(0.0, 0.5, 1.7) if strike == Strike.PALM else Vector3(0.0, 0.3, 0.8))


func _break_out() -> void:
	_body.visible = true
	_heave.burst()
	for fire: Array in FIRES:
		var flame := Flame.make(fire[2], &"spirit")
		flame.fade = 0.0
		flame.trails = true
		add_child(flame)
		_fires.append(flame)
	_pose(0.0)
	var glow := create_tween()
	glow.tween_property(_light, "light_energy", 3.0, 0.08)
	glow.tween_interval(LIES[strike] - 0.6)
	glow.tween_property(_light, "light_energy", 0.0, 0.5)
	create_tween().tween_property(_mark, "albedo_color:a", 0.0, 0.35)


func _pose(t: float) -> void:
	var table: Array = POSES[strike]
	var i := 1
	while i < table.size() - 1 and t > table[i][0]:
		i += 1
	var was: Array = table[i - 1]
	var to: Array = table[i]
	var share := pow(clampf((t - was[0]) / (to[0] - was[0]), 0.0, 1.0), to[10])
	var at := func(k: int) -> float: return lerpf(was[k], to[k], share)
	_body.position.y = at.call(1) * SIZE[strike]
	for k in 3:
		_bend("Arm%d" % (k + 1), at.call(2 + k))
	_bend("Hand", at.call(5))
	for f in FINGERS.size():
		# Пальцы сжимаются не разом: мизинец чуть позже и дрожит каждый по-своему.
		var late := 1.0 - 0.06 * f
		var shiver := sin(t * (23.0 + 3.0 * f) + f * 1.7) * 0.025
		if strike == Strike.PALM:
			late = CURL[f]
		for k in 3:
			_bend("%s%d" % [FINGERS[f], k + 1], at.call(6 + k) * late + shiver, SPLAY[f] if k == 0 and strike == Strike.PALM else 0.0)
	_bend("Thumb1", at.call(9) * 0.6)
	_bend("Thumb2", at.call(9))


## Длина кости в осях скелета: до начала следующей.
func _long(bone: String) -> float:
	for next: int in _skeleton.get_bone_children(_bones[bone]):
		return _skeleton.get_bone_rest(next).origin.length()
	return 0.0


## Сгиб — вокруг своей оси X кости, к ладони; aside — в сторону, веером.
func _bend(bone: String, angle: float, aside := 0.0) -> void:
	var index: int = _bones[bone]
	_skeleton.set_bone_pose_rotation(index, _skeleton.get_bone_rest(index).basis.get_rotation_quaternion() * Quaternion(Vector3.BACK, aside) * Quaternion(Vector3.RIGHT, angle))
