extends Node
## Проверка данных врагов (§6.3): у каждой сцены actors/enemies/*.tscn есть свой EnemyData
## (data/enemies/<имя сцены>.tres) с ответами на пять обязательных вопросов, и сцена не спорит с ним.
## timeout 120 "/c/Program Files/Godot/Godot.exe" --headless --path . res://tools/check_enemies.tscn
## В конце — «ENEMIES: OK (N)» или список замечаний и код выхода 1.

const SCENES := "res://actors/enemies"


func _ready() -> void:
	var problems: Array[String] = []
	var used := {}
	var count := 0
	for file in DirAccess.get_files_at(SCENES):
		if not file.ends_with(".tscn"):
			continue
		var enemy := (load(SCENES.path_join(file)) as PackedScene).instantiate() as Dummy
		if enemy == null:
			continue
		count += 1
		var id := file.get_basename()
		var data := enemy.data
		if data == null:
			problems.append("%s: нет data (EnemyData) — свойства типа размазаны по сцене" % id)
			enemy.free()
			continue
		used[data.resource_path] = true
		if data.id != StringName(id) or data.resource_path != "%s/%s.tres" % [EnemyData.DIRECTORY, id]:
			problems.append("%s: data — чужой ресурс (%s, id «%s»)" % [id, data.resource_path, data.id])
		if data.title == "":
			problems.append("%s: у врага нет названия (title)" % id)
		if data.max_poise <= 0.0:
			problems.append("%s: стойкость не задана (max_poise)" % id)
		if data.turn_time <= 0.0:
			problems.append("%s: разворот не задан (turn_time)" % id)
		if data.rank == Dummy.Rank.BOSS and data.attack_weight != 0:
			problems.append("%s: босс не должен спрашивать жетоны атаки (attack_weight = 0)" % id)
		# Один источник правды: корень сцены врага не переопределяет то, что лежит в ресурсе.
		for field in EnemyData.FIELDS:
			if enemy.get(field) != data.get(field):
				problems.append("%s: сцена задаёт %s поверх ресурса — перенести число в %s" % [id, field, data.resource_path])
		enemy.free()
	for file in DirAccess.get_files_at(EnemyData.DIRECTORY):
		var path := EnemyData.DIRECTORY.path_join(file)
		if file.ends_with(".tres") and load(path) is EnemyData and not used.has(path):
			problems.append("%s: ресурс врага без сцены" % path)
	if problems.is_empty():
		print("ENEMIES: OK (%d)" % count)
	else:
		for text in problems:
			print("BROKEN: ", text)
		print("ENEMIES: FAIL (%d замечаний, врагов %d)" % [problems.size(), count])
	get_tree().quit(1 if problems.size() > 0 else 0)
