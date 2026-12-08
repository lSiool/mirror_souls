extends "res://tests/suite_base.gd"
## Климат (§8.2) на полигоне frost_range: холод режет восстановление выносливости, костёр греет и
## тепло держится после него; жара ослабляет зелье; броня возвращает часть; обычная комната — без климата.

const TICKS := 90


func _init() -> void:
	start_room = &"frost_range"
	time_limit = 150.0
	watch_stuck = false


func body() -> void:
	(room_node("Objects/FrostRat") as Node).free()
	player.hurtbox.invulnerable = true

	print("== Холод")
	check(rooms.current_room.climate == &"cold" and player.climate == &"cold", "комната холодная, герой это знает")
	await put(Vector3(-2.0, 0.1, 0.0))
	await seconds(0.3)
	check(player.has_effect(&"cold") and not player.has_effect(&"warm") and not player.is_warm(), "значок холода под полосами")
	check(StatusEffect.by_id(&"cold") != null and StatusEffect.by_id(&"heat") != null and StatusEffect.by_id(&"warm").positive,
		"у эффектов есть описания, «согрелся» — бафф")
	var cold := await _regen()
	check(is_equal_approx(player.climate_mult(&"cold", Player.COLD_STAMINA_REGEN), Player.COLD_STAMINA_REGEN), "множитель холода — в полную силу")

	print("== Костёр")
	var camp := room_node("Objects/CampNear") as WarmZone
	await put(camp.global_position + Vector3(0.5, 0.1, 0.0))
	await seconds(0.3)
	check(player.warm_zones == 1 and player.is_warm() and player.has_effect(&"warm") and not player.has_effect(&"cold"),
		"у костра согрелся: значок тепла вместо холода")
	var warm := await _regen()
	check(cold > 0.0 and warm > 0.0 and absf(cold / warm - Player.COLD_STAMINA_REGEN) < 0.05,
		"на холоде выносливость возвращается в %.2f раза медленнее (ждали %.2f)" % [warm / cold, 1.0 / Player.COLD_STAMINA_REGEN])
	await put(Vector3(-2.0, 0.1, 0.0))
	await seconds(0.3)
	check(player.warm_zones == 0 and player.is_warm() and player.warmth > Player.WARM_TIME - 1.0, "отошёл — тепло ещё с ним (%.0f с)" % player.warmth)
	var carried := await _regen()
	check(absf(carried / warm - 1.0) < 0.05, "согретому холод не мешает")
	player.warmth = 0.4
	await seconds(0.7)
	check(not player.is_warm() and player.has_effect(&"cold") and not player.has_effect(&"warm"), "тепло вышло — снова холод")

	print("== Броня")
	GameState.add_item(&"armor_felt_hood")
	GameState.set_armor(&"head", &"armor_felt_hood")
	var hood := ArmorData.by_id(&"armor_felt_hood")
	var kept: Dictionary = hood.resist.duplicate()
	hood.resist[&"cold"] = 0.5
	var want := lerpf(Player.COLD_STAMINA_REGEN, 1.0, 0.5)
	check(is_equal_approx(player.climate_mult(&"cold", Player.COLD_STAMINA_REGEN), want), "тёплая шапка возвращает половину потери (×%.2f)" % want)
	hood.resist = kept
	check(is_equal_approx(player.climate_mult(&"cold", Player.COLD_STAMINA_REGEN), lerpf(Player.COLD_STAMINA_REGEN, 1.0, kept.get(&"cold", 0.0))),
		"капюшон в своём сопротивлении холоду (%.0f %%)" % (kept.get(&"cold", 0.0) * 100.0))
	GameState.set_armor(&"head", &"")
	check(is_equal_approx(player.climate_mult(&"cold", Player.COLD_STAMINA_REGEN), Player.COLD_STAMINA_REGEN), "без брони — снова в полную силу")

	print("== Жара")
	rooms.current_room.climate = &"heat"
	player.set_climate(&"heat")
	await seconds(0.2)
	check(player.has_effect(&"heat") and not player.has_effect(&"cold"), "значок жары")
	var hot := await _sip()
	check(absf(await _regen() / warm - 1.0) < 0.05, "жара выносливость не трогает")
	player.set_climate(&"")
	await seconds(0.2)
	check(not player.has_effect(&"heat") and not player.has_effect(&"cold") and not player.has_effect(&"warm"), "без климата значков нет")
	var mild := await _sip()
	check(mild > 0.0 and absf(hot / mild - Player.HEAT_FLASK_HEAL) < 0.03, "в жару глоток лечит ×%.2f (ждали %.2f)" % [hot / mild, Player.HEAT_FLASK_HEAL])

	print("== Другая комната — другой климат")
	await rooms.travel(&"combat_range", ^"Spawns/PlayerStart")
	await seconds(0.3)
	check(player.climate == &"" and not player.has_effect(&"cold") and not player.is_warm(), "в обычной комнате холода нет, тепло с собой не унести")
	await rooms.travel(&"frost_range", ^"Spawns/PlayerStart")
	await seconds(0.3)
	check(player.climate == &"cold" and player.has_effect(&"cold"), "вернулся — снова холод")


## Сколько выносливости возвращается за TICKS кадров с нуля.
func _regen() -> float:
	player.stamina = 0.0
	player._stamina_delay = 0.0
	await frames(TICKS)
	return player.stamina


## Сколько здоровья даёт один глоток.
func _sip() -> float:
	player.health.heal_full()
	player.health.take_damage(player.health.max_health * 0.8)
	player.flasks = 1
	var before := player.health.current
	player._start_drink()
	await seconds(player.stats.flask_drink_time + 0.3)
	return player.health.current - before
