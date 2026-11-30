extends SceneTree
## Нарезка зацикленной записи мокапа на отдельные повторы — как есть, без обработки (2026-11-30).
##   "/c/Program Files/Godot/Godot.exe" --headless --path . -s res://tools/characters/mocap_split.gd -- \
##       <библиотека.res> <выход.res> <анимация>@<период_с>@<начало_с> …
## Каждый повтор [начало + k·период, начало + (k+1)·период] — отдельный клип «<анимация>_01, _02 …».

const FPS := 30.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var lib := ResourceLoader.load(args[0]) as AnimationLibrary
	var out := AnimationLibrary.new()
	for spec in args.slice(2):
		var parts := spec.split("@")
		var src := lib.get_animation(parts[0])
		var period := float(parts[1])
		var start := float(parts[2])
		var k := 0
		while start + (k + 1) * period <= src.length + 0.001:
			var t0 := start + k * period
			var clip := Animation.new()
			clip.length = period
			for t in src.get_track_count():
				var n := clip.add_track(src.track_get_type(t))
				clip.track_set_path(n, src.track_get_path(t))
				for key in src.track_get_key_count(t):
					var time := src.track_get_key_time(t, key)
					if time >= t0 - 0.001 and time <= t0 + period + 0.001:
						clip.track_insert_key(n, time - t0, src.track_get_key_value(t, key))
			k += 1
			out.add_animation("%s_%02d" % [parts[0], k], clip)
		print(parts[0], ": ", k, " повторов по %.2f с" % period)
	print("SAVE ", ResourceSaver.save(out, args[1]))
	quit()
