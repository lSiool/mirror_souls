extends "res://tests/suite_base.gd"
## Каркас наборов сам: игра поднимается, помощники работают, инварианты и детектор зависания
## видят героя и врагов, fresh() начинает чистую игру.


func _init() -> void:
	time_limit = 120.0


func body() -> void:
	check(rooms.current_room_id == &"room_001", "набор начинает в комнате-прототипе")
	check(player.weapon != null and GameState.weapon_id == &"sword", "герой с мечом")
	var x := player.global_position.x
	press("move_right")
	await seconds(0.5)
	release("move_right")
	check(player.global_position.x > x + 1.0, "герой идёт от ввода")
	await tap("attack")
	await seconds(0.2)
	check(steps_seen.size() > 0, "удар начался: подписки каркаса на месте")
	await seconds(1.0)
	check(_since.has(player), "детектор зависания следит за героем")
	var enemies := get_tree().get_nodes_in_group("enemy")
	check(enemies.size() > 0 and _since.has(enemies[0]), "и за врагами комнаты")

	_violate("проба")
	check(violations.has("проба"), "нарушение инварианта записано")
	violations.clear()

	GameState.add_echoes(77)
	GameState.set_flag(&"harness_probe")
	await fresh(&"village_hut", &"")
	check(rooms.current_room_id == &"village_hut", "fresh() начинает в другой комнате")
	check(GameState.echoes == 0 and not GameState.has_flag(&"harness_probe"), "мир после fresh() — как в начале")
	check(GameState.weapon_id == &"", "герой безоружен, если так задано")
	check(is_instance_valid(player) and not player.is_dead(), "герой жив и на месте")
