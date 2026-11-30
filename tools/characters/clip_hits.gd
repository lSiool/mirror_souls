extends SceneTree
## Замер клипов ударов на манекене героя (2026-11-29): длина клипа и моменты удара — для отрезков и таймингов
## AttackStep (anim_from/anim_to, active_from/to). Кисть (по умолчанию правая) в системе модели героя: вперёд — +Z.
##   "/c/Program Files/Godot/Godot.exe" --headless --path . -s res://tools/characters/clip_hits.gd -- \
##       [hand=Left] [mirror] "res://…/клип.fbx" (или "res://…/библиотека.res#клип") ["res://…/другой.fbx" …]
## На каждый клип: длина; пики «кисть дальше всего вперёд» (время, см вперёд, высота) и «быстрее всего» (м/с);
## перед каждым пиком — самая задняя точка замаха. В серии из нескольких ударов пиков несколько.

const MODEL := "res://assets/characters/mannequin/ual1.glb"
const STEP := 1.0 / 30.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var hand := "RightHand"
	var paths: Array[String] = []
	var flip := false
	for a in args:
		if a.begins_with("hand="):
			hand = a.substr(5) + "Hand"
		elif a == "mirror":
			flip = true
		else:
			paths.append(a)
	var model := (load(MODEL) as PackedScene).instantiate()
	var skeleton := model.find_child("GeneralSkeleton", true, false) as Skeleton3D
	var bone := skeleton.find_bone(hand)
	var hips := skeleton.find_bone("Hips")
	# Цепочка от таза до кисти: поза считается по дорожкам клипа (FK от позы покоя манекена) — в фоновом
	# режиме плеер скелет не обновляет.
	var chain: Array[int] = []
	var b := bone
	while b >= 0:
		chain.push_front(b)
		b = skeleton.get_bone_parent(b)
	for path in paths:
		var clip := _clip(path)
		if clip == null:
			print("NO CLIP ", path)
			continue
		if flip:
			_mirror(clip)
		var samples: Array = []
		var t := 0.0
		while t <= clip.length + 0.0001:
			var g := Transform3D.IDENTITY
			var hips_at := Vector3.ZERO
			for c in chain:
				var name := skeleton.get_bone_name(c)
				var rest := skeleton.get_bone_rest(c)
				var rot := rest.basis.get_rotation_quaternion()
				var pos := rest.origin
				var rt := clip.find_track(NodePath("%GeneralSkeleton:" + name), Animation.TYPE_ROTATION_3D)
				if rt >= 0:
					rot = clip.rotation_track_interpolate(rt, t)
				var pt := clip.find_track(NodePath("%GeneralSkeleton:" + name), Animation.TYPE_POSITION_3D)
				if pt >= 0:
					pos = clip.position_track_interpolate(pt, t)
				g = g * Transform3D(Basis(rot), pos)
				if c == hips:
					hips_at = g.origin
			samples.append([t, g.origin - hips_at * Vector3(1, 0, 1)])
			t += STEP
		_report(path.get_file(), clip.length, samples)
	model.free()
	quit()


static func _clip(path: String) -> Animation:
	if "#" in path:
		# Клип из библиотеки: «res://…/библиотека.res#имя».
		var lib := load(path.get_slice("#", 0)) as AnimationLibrary
		var name := path.get_slice("#", 1)
		return lib.get_animation(name).duplicate(true) as Animation if lib and lib.has_animation(name) else null
	if not ResourceLoader.exists(path):
		return null
	var scene := (load(path) as PackedScene).instantiate()
	var from := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clip: Animation = null
	if from and not from.get_animation_list().is_empty():
		clip = from.get_animation(from.get_animation_list()[-1]).duplicate(true) as Animation
	scene.free()
	return clip


func _report(name: String, length: float, s: Array) -> void:
	var n := s.size()
	var zs: Array[float] = []
	var speed: Array[float] = []
	for i in n:
		zs.append((s[i][1] as Vector3).z)
		speed.append(0.0 if i == 0 else ((s[i][1] as Vector3) - (s[i - 1][1] as Vector3)).length() / STEP)
	var zmin: float = zs.min()
	var zmax: float = zs.max()
	var line := "%s  len %.2f с  кисть вперёд %.2f..%.2f м" % [name, length, zmin, zmax]
	print(line)
	if zmax - zmin < 0.05:
		print("   кисть почти не движется вперёд-назад")
		return
	# Пики вперёд: локальный максимум в окне ±0.25 с, выше середины размаха.
	var win := int(0.25 / STEP)
	var last_peak := 0
	for i in range(1, n - 1):
		var is_peak := zs[i] >= zmin + (zmax - zmin) * 0.55
		for j in range(maxi(0, i - win), mini(n, i + win + 1)):
			if zs[j] > zs[i]:
				is_peak = false
				break
		if not is_peak:
			continue
		# Замах: самая задняя точка между прошлым пиком и этим.
		var back := last_peak
		for j in range(last_peak, i):
			if zs[j] < zs[back]:
				back = j
		var fast := back
		for j in range(back, i + 1):
			if speed[j] > speed[fast]:
				fast = j
		print("   удар: замах %.2f с → быстрее всего %.2f с (%.1f м/с) → дальше всего %.2f с (%.2f м вперёд, высота %.2f)" % [
			s[back][0], s[fast][0], speed[fast], s[i][0], zs[i], (s[i][1] as Vector3).y])
		last_peak = i


## То же зеркало, что WeaponClips.mirror (копия: скрипт запускается без автозагрузок проекта).
static func _mirror(clip: Animation) -> void:
	for track in clip.get_track_count():
		var bone := String(clip.track_get_path(track)).get_slice(":", 1)
		for side in [["Left", "Right"], ["Right", "Left"]]:
			if bone.begins_with(side[0]):
				clip.track_set_path(track, NodePath("%GeneralSkeleton:" + side[1] + bone.substr(side[0].length())))
				break
		for key in clip.track_get_key_count(track):
			var v: Variant = clip.track_get_key_value(track, key)
			if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
				var q := v as Quaternion
				clip.track_set_key_value(track, key, Quaternion(q.x, -q.y, -q.z, q.w))
			elif clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
				var p := v as Vector3
				clip.track_set_key_value(track, key, Vector3(-p.x, p.y, p.z))
