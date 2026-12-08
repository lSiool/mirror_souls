extends Node
## Снимает свойства типа со всех сцен врагов (actors/enemies/*.tscn) — как их увидит игра.
## godot --headless --path . res://tools/enemies/dump_enemies.tscn -- out=<файл> [make]
## out — куда писать список «сцена: поле = значение» (сверка «до» и «после» правки данных);
## make — создать data/enemies/<сцена>.tres из чисел сцены (перенос врага в EnemyData).

const SCENES := "res://actors/enemies"


func _ready() -> void:
	var out := ""
	var make := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.trim_prefix("out=")
		make = make or arg == "make"
	var lines: Array[String] = []
	var files := Array(DirAccess.get_files_at(SCENES))
	files.sort()
	for file: String in files:
		if not file.ends_with(".tscn"):
			continue
		var enemy := (load(SCENES.path_join(file)) as PackedScene).instantiate() as Dummy
		if enemy == null:
			continue
		var id := file.get_basename()
		for field in EnemyData.FIELDS:
			var value: Variant = enemy.get(field)
			lines.append("%s: %s = %s" % [id, field, value.resource_path if value is Resource else var_to_str(value)])
		if make:
			var data := EnemyData.new()
			data.id = id
			for field in EnemyData.FIELDS:
				data.set(field, enemy.get(field))
			ResourceSaver.save(data, "%s/%s.tres" % [EnemyData.DIRECTORY, id])
		enemy.free()
	if out != "":
		var file := FileAccess.open(out, FileAccess.WRITE)
		file.store_string("\n".join(lines) + "\n")
		file.close()
	print("ENEMIES DUMPED: %d строк" % lines.size())
	get_tree().quit()
