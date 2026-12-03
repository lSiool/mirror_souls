extends SceneTree
## Лист кадров основы тела героя (assets/characters/hero/hero.glb) с клипами UAL: строки — возраст и телосложение,
## столбцы — стойка, бег, удар. Проверка, что скелет MPFB стал GeneralSkeleton и клипы манекена на нём не ломаются.
## Нужен рендер — запускать без --headless:
##   "/c/Program Files/Godot/Godot.exe" --path . -s res://tools/characters/hero/hero_sheet.gd
## С «-- front» — анфас (по умолчанию ¾). С «-- info» — только сводка (скелет, ключи формы, поверхности), можно и --headless. Картинка — user://hero_sheet.png.
## Ключи формы выставляются руками (age_16, build_thin…), рост — как AgeLook.body_scale относительно 22 лет.

const HERO := "res://assets/characters/hero/hero.glb"
const UAL := ["res://assets/characters/mannequin/ual1.glb", "res://assets/characters/mannequin/ual2.glb"]
const OUT := "user://hero_sheet.png"
const CELL := Vector2i(320, 440)
## Столбцы: клип и доля длины.
const SHOTS := [[&"Idle", 0.0], [&"Sword_Idle", 0.0], [&"Jog_Fwd", 0.25], [&"Jog_Fwd", 0.75],
		[&"Sword_Regular_A", 0.2], [&"Sword_Regular_A", 0.45], [&"Sword_Regular_A", 0.7]]
## Строки: возраст и ключ телосложения ("" — среднее).
const ROWS := [[16, &"build_thin"], [16, &""], [16, &"build_heavy"], [22, &"build_thin"], [22, &""], [22, &"build_heavy"]]
const AGE_KEYS := {14: &"age_14", 16: &"age_16", 18: &"age_18", 26: &"age_26", 35: &"age_35", 55: &"age_55"}
const GRIP_ROTATION := Vector3(0.0, 0.0, -PI * 0.5)
const GRIP_OFFSET := Vector3(0.0, 0.08, 0.02)

var _viewport: SubViewport
var _model: Node3D
var _player: AnimationPlayer
var _meshes: Array[MeshInstance3D] = []


func _initialize() -> void:
	_run.call_deferred()


## «-- model=res://…glb» — другая модель героя; «-- mannequin» — тот же лист на манекене UAL (сверка: виноват клип или модель); «-- rot=<радианы>» — поворот
## фигуры к камере (0 — анфас, по умолчанию ¾ = -0.6, 2.5 — со спины); «-- one» — одна строка: 22 года, среднее.
func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == name:
			return "1"
		if a.begins_with(name + "="):
			return a.trim_prefix(name + "=")
	return fallback


func _run() -> void:
	var mannequin := _arg("mannequin", "") != ""
	_model = (load(UAL[0] if mannequin else _arg("model", HERO)) as PackedScene).instantiate() as Node3D
	var skeleton := _model.find_child("GeneralSkeleton", true, false) as Skeleton3D
	print("skeleton: ", skeleton.name if skeleton else "НЕТ GeneralSkeleton", "  bones: ", skeleton.get_bone_count() if skeleton else 0)
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		_meshes.append(mi)
		var mesh := mi.mesh as ArrayMesh
		var keys := []
		for i in mesh.get_blend_shape_count():
			keys.append(mesh.get_blend_shape_name(i))
		var mats := []
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			mats.append(m.resource_name if m else "-")
		print("mesh ", mi.name, ": surfaces ", mats, "  keys ", keys)
	if "info" in OS.get_cmdline_user_args():
		_model.free()
		quit()
		return

	_viewport = SubViewport.new()
	_viewport.size = CELL
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	_viewport.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.6, 0.0)
	_viewport.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.1
	cam.position = Vector3(0.0, 0.95, 6.0)
	_viewport.add_child(cam)
	_model.rotation.y = float(_arg("rot", "0.0" if _arg("front", "") != "" else "-0.6"))  # «-- front» — анфас, иначе ¾
	_viewport.add_child(_model)
	_hold_blade(skeleton)

	_player = AnimationPlayer.new()
	_model.add_child(_player)
	var lib := AnimationLibrary.new()
	for path in UAL:
		var ual := (load(path) as PackedScene).instantiate()
		var from := (ual.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_library(&"")
		for anim_name in from.get_animation_list():
			if not lib.has_animation(anim_name):
				lib.add_animation(anim_name, from.get_animation(anim_name))
		ual.free()
	_player.add_animation_library(&"", lib)

	var rows: Array = [[22, &""]] if _arg("one", "") != "" else ROWS
	var sheet := Image.create(CELL.x * SHOTS.size(), CELL.y * rows.size(), false, Image.FORMAT_RGBA8)
	for r in rows.size():
		_set_body(rows[r][0], rows[r][1])
		for c in SHOTS.size():
			var clip: StringName = SHOTS[c][0]
			if not _player.has_animation(clip):
				print("нет клипа ", clip)
				continue
			_player.play(clip)
			_player.seek(_player.get_animation(clip).length * SHOTS[c][1], true)
			await process_frame
			await process_frame
			var img := _viewport.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(c * CELL.x, r * CELL.y))
		print("row ", rows[r])
	sheet.save_png(OUT)
	print("sheet ", ProjectSettings.globalize_path(OUT))
	quit()


## Ключи формы на всех сетках (тело и слои) и рост по AgeLook.body_scale относительно базы 22 лет.
func _set_body(age: int, build: StringName) -> void:
	for mi in _meshes:
		var mesh := mi.mesh as ArrayMesh
		for i in mesh.get_blend_shape_count():
			var key := mesh.get_blend_shape_name(i)
			mi.set_blend_shape_value(i, 1.0 if key == build or key == AGE_KEYS.get(age, &"-") else 0.0)
	_model.scale = _body_scale(float(age)) / _body_scale(22.0)


## Как AgeLook.body_scale (инструмент без автозагрузок — класс не тянем).
static func _body_scale(age: float) -> Vector3:
	var height := lerpf(0.95, 1.03, clampf((age - 14.0) / 10.0, 0.0, 1.0))
	var width := lerpf(0.92, 1.12, clampf((age - 14.0) / 26.0, 0.0, 1.0))
	return Vector3(width, height, width)


func _hold_blade(skeleton: Skeleton3D) -> void:
	var hand := BoneAttachment3D.new()
	hand.bone_name = &"RightHand"
	skeleton.add_child(hand)
	var grip := Node3D.new()
	grip.rotation = GRIP_ROTATION
	grip.position = GRIP_OFFSET
	hand.add_child(grip)
	var blade := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 1.0, 0.015)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.85, 0.88, 0.92)
	box.material = material
	blade.mesh = box
	blade.position = Vector3(0.0, 0.42, 0.0)
	grip.add_child(blade)
