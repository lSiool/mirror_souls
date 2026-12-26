extends Node
## Запускает один набор тестов: godot --headless --path . res://tests/run_suite.tscn -- suite=<имя>
## Набор — tests/suites/<имя>_suite.gd, интерфейс — tests/suites/ui/ (наследники tests/suite_base.gd). Все наборы разом —
## python tools/run_tests.py.


func _ready() -> void:
	var suite := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("suite="):
			suite = arg.trim_prefix("suite=")
	var path := "res://tests/suites/%s_suite.gd" % suite
	if not ResourceLoader.exists(path):
		path = "res://tests/suites/ui/%s_suite.gd" % suite
	if suite == "" or not ResourceLoader.exists(path):
		print("Нет набора: ", path)
		print("RESULT: ERROR (нет набора)")
		get_tree().quit(2)
		return
	var script := load(path) as GDScript
	if script == null or not script.can_instantiate():
		print("Набор не разобран: ", path)
		print("RESULT: ERROR (ошибка разбора)")
		get_tree().quit(2)
		return
	var node: Node = script.new()
	node.name = suite
	add_child(node)
