extends Node3D
## Просмотр клипов video2rig на модели из игры: Кузнец с молотом под ровным светом, слева — вид игры (сбоку),
## справа — три четверти. Молот ведёт дорожка клипа (узел HammerGrip, tools/characters/video2rig/export_clip.py).
##
##   "/c/Program Files/Godot/Godot.exe" --path . res://tools/characters/video2rig/clip_view.tscn
##   … --write-movie out.avi --fixed-fps 30 … -- once      (видео: каждый клип по одному разу, потом выход)

const MODEL := "res://assets/characters/silent_smith/silent_smith.glb"
const HAMMER := "res://assets/props/hammer_smith/prop_hammer_smith.glb"
const CLIPS := "res://assets/characters/silent_smith/clips/"
## Длина молота в мире при росте модели 1 (build_stance.py: 2.674 м боя / рост 1.6).
const HAMMER_SCALE := 2.674 / 1.6

var _once := false
var _queue: Array[StringName] = []
var _anim: AnimationPlayer


func _ready() -> void:
	GameState.saves_enabled = false
	_once = "once" in OS.get_cmdline_user_args()
	_stage()
	var model := (load(MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	var grip := Node3D.new()
	grip.name = &"HammerGrip"
	# Сглаживание физики держит предметы на кадр позади, а кости — нет: на ударе молот отходил от рук.
	grip.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model.add_child(grip)
	var hammer := (load(HAMMER) as PackedScene).instantiate() as Node3D
	hammer.scale = Vector3.ONE * HAMMER_SCALE
	grip.add_child(hammer)
	_anim = model.find_child("AnimationPlayer", false, false) as AnimationPlayer
	if _anim == null:
		_anim = AnimationPlayer.new()
		model.add_child(_anim)
	var lib := AnimationLibrary.new()
	for file in ResourceLoader.list_directory(CLIPS):
		if file.ends_with(".glb"):
			var clip := _clip(CLIPS + file)
			lib.add_animation(clip.resource_name, clip)
			_queue.append(StringName(clip.resource_name))
	_anim.add_animation_library(&"v2r", lib)
	_anim.animation_finished.connect(func(_name: StringName) -> void: _next())
	_next()


func _next() -> void:
	if _queue.is_empty():
		get_tree().quit()
		return
	var clip: StringName = _queue.pop_front()
	if not _once:
		_queue.append(clip)
	_anim.play("v2r/" + clip)


## Кости и молот в файле — отдельные клипы, но импорт кладёт в каждый все дорожки (чужие — неподвижные): молот
## берём только из клипа молота, кости — только из клипа скелета. Дважды одна дорожка складывается с собой.
static func _clip(path: String) -> Animation:
	var scene := (load(path) as PackedScene).instantiate()
	var from := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var out := Animation.new()
	out.resource_name = path.get_file().get_basename()
	for name in from.get_animation_list():
		var part := from.get_animation(name)
		out.length = maxf(out.length if out.get_track_count() else 0.0, part.length)
		for t in part.get_track_count():
			if String(part.track_get_path(t)).ends_with("Grip") == String(name).ends_with("Grip"):
				part.copy_track(t, out)
	scene.free()
	return out


## Серый пол, свет и две камеры рядом: сбоку, как в игре, и три четверти.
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
		cam.fov = 32.0
		port.add_child(cam)
		var at := Vector3(0.0, 1.15, 0.35)
		cam.look_at_from_position(at + Vector3(sin(deg_to_rad(yaw)), 0.12, cos(deg_to_rad(yaw))) * 6.2, at)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30.0, 30.0)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.42, 0.42, 0.43)
	plane.material = grey
	floor_mesh.mesh = plane
	add_child(floor_mesh)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -50.0, 0.0)
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.56, 0.58)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 1.2
	add_child(env)
