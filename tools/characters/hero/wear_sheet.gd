extends SceneTree
## Лист кадров героя в одежде (этап D): вещи из assets/characters/hero/wear/ надеты на hero.glb — сетки вещи
## под скелетом героя, спрятанные поверхности кожи — из tools/characters/hero/wear_hides.json, ключи формы
## (возраст, телосложение) — на всех сетках. Строки — 16 и 22 года, среднее и плотное; столбцы — клипы UAL.
## Ищем кожу сквозь ткань и ткань сквозь ткань. Нужен рендер — запускать без --headless:
##   "/c/Program Files/Godot/Godot.exe" --path . -s res://tools/characters/hero/wear_sheet.gd -- village
## Набор: village (рубаха + штаны с обмотками), militia (стёганка + наручи + штаны с сапогами), knight (торс).
## «-- rot=<радианы>» — поворот к камере (по умолчанию ¾). Картинка — user://wear_sheet_<набор>.png.

const HERO := "res://assets/characters/hero/hero.glb"
const WEAR := "res://assets/characters/hero/wear/%s.glb"
const HIDES := "res://tools/characters/hero/wear_hides.json"
const UAL := ["res://assets/characters/mannequin/ual1.glb", "res://assets/characters/mannequin/ual2.glb"]
const SETS := {
	"village": ["armor_village_clothes", "armor_village_trousers"],
	"militia": ["armor_militia_leather", "armor_militia_bracers", "armor_militia_boots"],
	"knight": ["armor_knight_cuirass"],
}
const CELL := Vector2i(300, 420)
const SHOTS := [[&"Idle", 0.0], [&"Walk", 0.3], [&"Jog_Fwd", 0.25], [&"Sprint", 0.3], [&"Roll", 0.35],
		[&"Sword_Regular_A", 0.45], [&"Sword_Regular_B", 0.45], [&"Sword_Block", 0.5], [&"Jump", 0.4], [&"ClimbUp_1m", 0.5]]
const ROWS := [[16, &""], [16, &"build_heavy"], [22, &""], [22, &"build_heavy"]]
const AGE_KEYS := {14: &"age_14", 16: &"age_16", 18: &"age_18", 26: &"age_26", 35: &"age_35", 55: &"age_55"}

var _viewport: SubViewport
var _model: Node3D
var _player: AnimationPlayer
var _meshes: Array[MeshInstance3D] = []


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == name:
			return "1"
		if a.begins_with(name + "="):
			return a.trim_prefix(name + "=")
	return fallback


func _run() -> void:
	var set_name := "village"
	for a in OS.get_cmdline_user_args():
		if SETS.has(a):
			set_name = a
	var hides_all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HIDES))
	_model = (load(HERO) as PackedScene).instantiate() as Node3D
	var skeleton := _model.find_child("GeneralSkeleton", true, false) as Skeleton3D
	var hidden := {}
	for item: String in SETS[set_name]:
		var wear := (load(WEAR % item) as PackedScene).instantiate()
		for node in wear.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			mi.get_parent().remove_child(mi)
			skeleton.add_child(mi)
			mi.skeleton = NodePath("..")
			mi.transform = Transform3D.IDENTITY
		wear.free()
		for s: String in hides_all.get(item, {}).get("hides", []):
			hidden[s] = true
	print("set ", set_name, " hides ", hidden.keys())
	var invisible := StandardMaterial3D.new()
	invisible.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	invisible.albedo_color = Color(0, 0, 0, 0)
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		_meshes.append(mi)
		if mi.name == "hero_body":
			for s in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(s)
				if m and hidden.has(m.resource_name):
					mi.set_surface_override_material(s, invisible)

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
	cam.size = 2.2
	cam.position = Vector3(0.0, 0.95, 6.0)
	_viewport.add_child(cam)
	_model.rotation.y = float(_arg("rot", "-0.6"))
	_viewport.add_child(_model)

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

	var sheet := Image.create(CELL.x * SHOTS.size(), CELL.y * ROWS.size(), false, Image.FORMAT_RGBA8)
	for r in ROWS.size():
		_set_body(ROWS[r][0], ROWS[r][1])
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
		print("row ", ROWS[r])
	var out := "user://wear_sheet_%s.png" % set_name
	sheet.save_png(out)
	print("sheet ", ProjectSettings.globalize_path(out))
	quit()


## Ключи формы на всех сетках (тело и вещи) и рост по AgeLook.body_scale относительно 22 лет.
func _set_body(age: int, build: StringName) -> void:
	for mi in _meshes:
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			continue
		for i in mesh.get_blend_shape_count():
			var key := mesh.get_blend_shape_name(i)
			mi.set_blend_shape_value(i, 1.0 if key == build or key == AGE_KEYS.get(age, &"-") else 0.0)
	_model.scale = _body_scale(float(age)) / _body_scale(22.0)


static func _body_scale(age: float) -> Vector3:
	var height := lerpf(0.95, 1.03, clampf((age - 14.0) / 10.0, 0.0, 1.0))
	var width := lerpf(0.92, 1.12, clampf((age - 14.0) / 26.0, 0.0, 1.0))
	return Vector3(width, height, width)
