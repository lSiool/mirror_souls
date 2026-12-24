extends Node3D
## Таран Кузнеца (§6.3) под звук: серая студия, слева — сбоку, справа — три четверти. Замах и бег — кадры и скорость как в игре
## (Blacksmith.RAM_CLIP, RAM_PACE), камера едет за ним, под шагами бега вздыбливается земля. Ничего в игре не меняет.
## Звук накладывается потом (ffmpeg): в логе — «STOMP WINDUP|PLANT|RUN|STEP|CRASH <секунда ролика>».
## wall — таран целиком, один раз: в конце бега влетает в туман арены, отскакивает и шатается (Blacksmith._ram_crash).
##
##   "/c/Program Files/Godot/Godot.exe" --path . --write-movie out.avi --fixed-fps 30 res://tools/characters/video2rig/stomp_view.tscn [-- low wall]

const MODEL := "res://assets/characters/silent_smith/silent_smith.glb"
const HAMMER := "res://assets/props/hammer_smith/prop_hammer_smith.glb"
const CLIPS := "res://assets/characters/silent_smith/clips/"
const HAMMER_SCALE := 2.674 / 1.6
## Рост в бою: скорости и пути игры делятся на него, модель здесь в росте 1.
const SIZE := 1.6
## Секунда клипа, где в беге встаёт нога: правая, левая и дальше по очереди (замер высоты стоп).
const FALLS := {
	false: [2.43, 2.83, 3.2, 3.6, 3.97],
	true: [0.9, 1.3, 1.7, 2.07, 2.42],
}
const BEFORE := 0.6
const RUN := 1.3
## Секунда замаха, когда отставленная нога встала в упор (замер стопы), только у молота на плече.
const PLANT := 0.46
## Удар о стену — сразу за последним шагом; до стены от таза; сколько показывать после удара.
const CRASH := 1.27
const WALL_AHEAD := 0.95
const AFTER := 1.6
const HIT_STOP := 0.08

var _model: Node3D
var _bones: Skeleton3D
var _anim: AnimationPlayer
var _cams: Array[Camera3D] = []
var _low := false
var _t := -BEFORE
var _turn := 0
var _step := 0
var _way := 0.0
var _crash := false
var _crashed := -1.0
var _wall: MeshInstance3D
var _shake := 0.0


func _ready() -> void:
	GameState.saves_enabled = false
	_low = "low" in OS.get_cmdline_user_args()
	_crash = "wall" in OS.get_cmdline_user_args()
	_stage()
	_model = (load(MODEL) as PackedScene).instantiate() as Node3D
	add_child(_model)
	var grip := Node3D.new()
	grip.name = &"HammerGrip"
	_model.add_child(grip)
	var hammer := (load(HAMMER) as PackedScene).instantiate() as Node3D
	hammer.scale = Vector3.ONE * HAMMER_SCALE
	grip.add_child(hammer)
	_anim = _model.find_child("AnimationPlayer", false, false) as AnimationPlayer
	if _anim == null:
		_anim = AnimationPlayer.new()
		_model.add_child(_anim)
	var lib := AnimationLibrary.new()
	lib.add_animation(&"ram", EnemyModel.prop_clip(CLIPS + ("smith_ram_low.glb" if _low else "smith_ram.glb")))
	lib.add_animation(&"reel", EnemyModel.prop_clip(CLIPS + "smith_stagger.glb"))
	_anim.add_animation_library(&"v", lib)
	_anim.play(&"v/ram")
	_anim.pause()
	_bones = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


func _process(delta: float) -> void:
	_shake = move_toward(_shake, 0.0, 1.6 * delta)
	for cam in _cams:
		cam.h_offset = randf_range(-1.0, 1.0) * _shake * 0.12
		cam.v_offset = randf_range(-1.0, 1.0) * _shake * 0.12
	if _crashed >= 0.0:
		_reel(delta)
		return
	var was := _t
	_t += delta
	var windup := Blacksmith.RAM_WINDUP
	_mark("WINDUP", was, 0.0, delta)
	if _crash and _wall == null:
		var full := (Blacksmith.RAM_FROM + Blacksmith.RAM_SPEED) * 0.5 * Blacksmith.RAM_ACCEL + Blacksmith.RAM_SPEED * (CRASH - Blacksmith.RAM_ACCEL)
		_put_wall((full - Blacksmith.RAM_BACK * windup * Blacksmith.RAM_STAMP * 0.6) / SIZE + WALL_AHEAD)
	_mark("RUN", was, windup, delta)
	if not _low and was < PLANT and _t >= PLANT:
		_mark("PLANT", was, PLANT, delta)
		_burst(_foot("RightFoot"), 0.8)
		_shake = 0.35
	var run := _t - windup
	if run < 0.0:
		if _t > 0.0 and _t < windup * Blacksmith.RAM_STAMP * 0.6:
			_way -= Blacksmith.RAM_BACK / SIZE * delta
		_anim.seek(Blacksmith._along(Blacksmith.LOW_CLIP if _low else Blacksmith.RAM_CLIP, maxf(_t, 0.0) / windup), true)
	else:
		_way += lerpf(Blacksmith.RAM_FROM, Blacksmith.RAM_SPEED, minf(run / Blacksmith.RAM_ACCEL, 1.0)) / SIZE * delta
		_anim.seek(_run_from() + run * Blacksmith.RAM_PACE, true)
	_model.position.z = _way
	for cam in _cams:
		cam.position.z = cam.get_meta(&"home") + _way
	var falls: Array = FALLS[_low]
	if _step < falls.size():
		var at: float = windup + (falls[_step] - _run_from()) / Blacksmith.RAM_PACE
		_mark("STEP", was, at, delta)
		if _t >= at:
			_burst(_foot("RightFoot" if _step % 2 == 0 else "LeftFoot"), 0.8 + 0.12 * _step)
			_shake = 0.2
			_step += 1
	if _crash and run >= CRASH:
		_mark("CRASH", was, windup + CRASH, delta)
		_hit_wall()
	elif run > RUN:
		_again()


func _again() -> void:
	_turn += 1
	if _turn == (1 if _crash else 2):
		get_tree().quit()
	_t = -BEFORE
	_step = 0
	_way = 0.0
	_crashed = -1.0
	_anim.play(&"v/ram")
	_anim.pause()
	if _wall:
		_wall.queue_free()
		_wall = null


## Туман арены впереди: где окажется к удару, известно заранее — разбег всегда одинаковый.
func _put_wall(z: float) -> void:
	_wall = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(3.0, 3.4, 0.3)
	var fog := StandardMaterial3D.new()
	fog.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fog.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fog.albedo_color = Color(0.45, 0.38, 0.72, 0.4)
	box.material = fog
	_wall.mesh = box
	add_child(_wall)
	# Сдвинут от камеры: иначе в трёх четвертях всё видно сквозь туман.
	_wall.position = Vector3(1.3, 1.7, z)


func _hit_wall() -> void:
	_crashed = 0.0
	_shake = 0.8
	HitSpark.spawn(self, Vector3(0.0, 1.0, _way + 0.75), Color(0.62, 0.56, 0.85), 40)
	var fog := (_wall.mesh as BoxMesh).material as StandardMaterial3D
	var calm := fog.albedo_color
	fog.albedo_color = Color(0.8, 0.74, 1.0, 0.85)
	_wall.create_tween().tween_property(fog, "albedo_color", calm, 0.5)
	# Клип пошатывания идёт сам, в темпе игры: за RAM_STUN — от удара до «выпрямился».
	_anim.play(&"v/reel", 0.12, (Blacksmith.REEL_UP - Blacksmith.REEL_FROM) / Blacksmith.RAM_STUN)
	_anim.seek(Blacksmith.REEL_FROM)
	_anim.pause()


## Отскок с торможением, как у Dummy в STAGGER (25 м/с²).
func _reel(delta: float) -> void:
	_crashed += delta
	if _crashed < HIT_STOP:
		return
	if not _anim.is_playing():
		_anim.play()
	_way -= maxf(Blacksmith.RAM_REBOUND - 25.0 * (_crashed - HIT_STOP), 0.0) / SIZE * delta
	_model.position.z = _way
	for cam in _cams:
		cam.position.z = lerpf(cam.position.z, cam.get_meta(&"home") + _way, 4.0 * delta)
	if _crashed > AFTER:
		_again()


func _foot(bone: String) -> Vector3:
	var at := _bones.global_transform * _bones.get_bone_global_pose(_bones.find_bone(bone)).origin
	return Vector3(at.x, 0.0, at.z)


func _run_from() -> float:
	return Blacksmith.LOW_RUN if _low else Blacksmith.RAM_RUN


func _mark(what: String, was: float, at: float, delta: float) -> void:
	if was < at and _t >= at:
		print("STOMP %s %.3f" % [what, Engine.get_frames_drawn() * delta - (_t - at)])


# --- Земля -------------------------------------------------------------------------

## Шаг врезался: пласты вокруг ступни встают дыбом и оседают, комья летят.
func _burst(at: Vector3, power: float) -> void:
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color(0.13, 0.09, 0.06)
	earth.roughness = 1.0
	for i in 9:
		var ang := TAU * i / 9.0 + randf() * 0.4
		var slab := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(randf_range(0.1, 0.2), 0.05, randf_range(0.12, 0.2)) * power
		slab.mesh = box
		slab.material_override = earth
		add_child(slab)
		var out := Vector3(sin(ang), 0.0, cos(ang))
		slab.position = at + out * 0.2 * power + Vector3(0.0, -0.08, 0.0)
		slab.rotation.y = ang
		var tween := slab.create_tween()
		tween.set_parallel()
		tween.tween_property(slab, "position", at + out * 0.27 * power + Vector3(0.0, 0.05 * power, 0.0), 0.06)
		tween.tween_property(slab, "rotation:x", -randf_range(0.6, 1.1), 0.06)
		tween.chain().tween_interval(0.25)
		tween.chain().tween_property(slab, "position:y", -0.1, 0.7)
		tween.chain().tween_callback(slab.queue_free)
	var clods := HitSpark.new()
	clods.amount = int(26 * power)
	clods.lifetime = 0.75
	clods.spread = 42.0
	clods.gravity = Vector3(0, -11, 0)
	clods.initial_velocity_min = 1.6 * power
	clods.initial_velocity_max = 4.2 * power
	clods.scale_amount_min = 0.3
	clods.scale_amount_max = 1.2
	clods.color = Color(0.13, 0.09, 0.06)
	add_child(clods)
	clods.global_position = at + Vector3(0.0, 0.05, 0.0)
	clods.emitting = true


func _stage() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override(&"separation", 4)
	add_child(row)
	for yaw: float in [-90.0, -35.0]:
		var box := SubViewportContainer.new()
		box.stretch = true
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(box)
		var port := SubViewport.new()
		port.world_3d = get_world_3d()
		port.msaa_3d = Viewport.MSAA_4X
		box.add_child(port)
		var cam := Camera3D.new()
		cam.fov = 27.0
		port.add_child(cam)
		var at := Vector3(0.0, 1.05, 0.2)
		cam.look_at_from_position(at + Vector3(sin(deg_to_rad(yaw)), 0.12, cos(deg_to_rad(yaw))) * 6.8, at)
		cam.set_meta(&"home", cam.position.z)
		_cams.append(cam)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.3, 0.3, 0.31)
	plane.material = grey
	ground.mesh = plane
	add_child(ground)
	# Полосы поперёк пути через метр: видно, как быстро бежит.
	for i in 24:
		var line := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(30.0, 0.004, 0.03)
		box.material = StandardMaterial3D.new()
		(box.material as StandardMaterial3D).albedo_color = Color(0.2, 0.2, 0.21)
		line.mesh = box
		line.position.z = i - 6.0
		add_child(line)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, -115.0, 0.0)
	sun.light_energy = 3.0
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.56, 0.58)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 1.8
	add_child(env)
