extends Node3D
## Таран Кузнеца (§6.3) под звук: серая студия, слева — сбоку, справа — три четверти. Замах и бег — кадры и скорость как в игре
## (Blacksmith.RAM_CLIP, RAM_PACE), камера едет за ним, под шагами бега вздыбливается земля. Ничего в игре не меняет.
## Звук накладывается потом (ffmpeg): в логе — «STOMP WINDUP|RUN|STEP <секунда ролика>».
##
##   "/c/Program Files/Godot/Godot.exe" --path . --write-movie out.avi --fixed-fps 30 res://tools/characters/video2rig/stomp_view.tscn [-- low]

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

var _model: Node3D
var _bones: Skeleton3D
var _anim: AnimationPlayer
var _cams: Array[Camera3D] = []
var _low := false
var _t := -BEFORE
var _turn := 0
var _step := 0
var _way := 0.0


func _ready() -> void:
	GameState.saves_enabled = false
	_low = "low" in OS.get_cmdline_user_args()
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
	_anim.add_animation_library(&"v", lib)
	_anim.play(&"v/ram")
	_anim.pause()
	_bones = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


func _process(delta: float) -> void:
	var was := _t
	_t += delta
	var windup := Blacksmith.RAM_WINDUP
	_mark("WINDUP", was, 0.0, delta)
	_mark("RUN", was, windup, delta)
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
			var foot := _bones.global_transform * _bones.get_bone_global_pose(_bones.find_bone("RightFoot" if _step % 2 == 0 else "LeftFoot")).origin
			_burst(Vector3(foot.x, 0.0, foot.z), 0.8 + 0.12 * _step)
			_step += 1
	if run > RUN:
		_turn += 1
		if _turn == 2:
			get_tree().quit()
		_t = -BEFORE
		_step = 0
		_way = 0.0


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
