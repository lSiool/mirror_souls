extends "res://tests/suite_base.gd"
## Мимик (§8.14) на полигоне combat_range: притворяется сундуком, кусает открывшего,
## пойманный ударом — оглушён; убит — отдаёт содержимое и с флагом не возвращается.

const MIMIC := preload("res://actors/enemies/mimic.tscn")


func _init() -> void:
	start_room = &"combat_range"
	time_limit = 120.0
	watch_stuck = false


func body() -> void:
	var mimic := room_node("Objects/Mimic") as Mimic
	var chest := room_node("Objects/HonestChest") as Chest
	var lid := mimic.get_node("Visual/Lid") as Node3D

	print("== Притворяется")
	check(mimic.disguised and mimic.state == Dummy.State.DORMANT and mimic.non_lethal, "мимик спит под видом сундука; первый — не добивает")
	check(not (mimic.get_node("Visual/Lid/Teeth") as Node3D).visible and mimic.collision_layer == 0, "зубов не видно, пройти мимо можно")
	var low := 0.0
	var high := -1.0
	for i in 120:
		await frames(2)
		low = minf(low, lid.rotation.x)
		high = maxf(high, lid.rotation.x)
	check(high - low > 0.02 and low > -0.06, "крышка дышит — едва заметно (%.3f…%.3f рад)" % [low, high])
	check((chest.get_node("Lid") as Node3D).rotation.x == 0.0, "у настоящего сундука крышка неподвижна")
	await put(mimic.global_position + Vector3(0.9, 0.1, 0.0), -1.0)
	await seconds(0.3)
	check(mimic.disguised and mimic.state == Dummy.State.DORMANT, "герой рядом — мимик терпит")

	print("== Открыл — укус")
	player.restore()
	var hp := player.health.current
	await tap("interact")
	await frames(3)
	check(not mimic.disguised and player.health.current <= hp - Mimic.BITE_DAMAGE + 0.5, "укус: −%d здоровья" % roundi(hp - player.health.current))
	check(mimic.state == Dummy.State.RECOVER and (mimic.get_node("Visual/Lid/Teeth") as Node3D).visible
		and mimic.collision_layer == Mimic.WOKEN_LAYER, "мимик раскрылся: зубы, тело, отдёргивается после укуса")
	player.health.take_damage(player.health.current - 5.0)
	mimic.disguised = true
	mimic.opened_by(player)
	check(not player.is_dead() and player.health.current >= 1.0, "первый мимик не добивает (осталось %.0f)" % player.health.current)
	player.restore()
	player.hurtbox.invulnerable = true
	await seconds(2.5)
	check(mimic.state in [Dummy.State.CHASE, Dummy.State.WINDUP, Dummy.State.ATTACK, Dummy.State.RECOVER], "дальше дерётся как враг (%s)" % Dummy.State.keys()[mimic.state])

	print("== Убит — отдаёт содержимое")
	var glass := GameState.item_count(&"tempered_glass")
	var echoes := GameState.echoes
	await put(mimic.global_position + Vector3(-1.2, 0.1, 0.0), 1.0)
	mimic.health.take_damage(99999.0)
	await seconds(2.5)
	check(GameState.item_count(&"tempered_glass") == glass + 1, "предмет из мимика — у героя")
	check(GameState.echoes >= echoes + 120, "отзвуки из мимика долетели (+%d)" % (GameState.echoes - echoes))

	print("== Ударил заранее — пойман")
	var objects := rooms.current_room.get_node("Objects")
	var second := _spawn(objects, "Second", 45.0, &"")
	await put(Vector3(43.6, 0.1, 0.0), 1.0)
	await frames(5)
	await tap("attack")
	var caught := false
	for i in 90:
		await frames(1)
		caught = caught or second.state == Dummy.State.OFF_BALANCE
	check(not second.disguised and caught, "удар по «сундуку» будит мимика оглушённым")
	check(second.health.current < second.health.max_health, "и ранит его")
	second.free()

	print("== Стрела издали — тоже")
	var third := _spawn(objects, "Third", 52.0, &"suite_mimic_dead")
	await frames(3)
	var hit := Hitbox.new()
	hit.damage = 10.0
	hit.poise_damage = 5.0
	objects.add_child(hit)
	hit.global_position = third.global_position + Vector3(-1.0, 0.5, 0.0)
	third._on_hurt(hit)
	hit.free()
	check(not third.disguised and third.state == Dummy.State.OFF_BALANCE, "любой удар до открытия — мимик раскрыт и шатается")

	print("== С флагом не возвращается")
	third.health.take_damage(99999.0)
	await frames(3)
	check(GameState.has_flag(&"suite_mimic_dead"), "убит — флаг поставлен")
	var again := _spawn(objects, "Again", 56.0, &"suite_mimic_dead")
	await frames(3)
	check(not is_instance_valid(again) or again.is_queued_for_deletion(), "с флагом мимика в комнате больше нет")
	var honest := GameState.echoes
	chest.interact(player)
	check(chest.opened and GameState.echoes == honest + 40, "а честный сундук просто открывается")


func _spawn(objects: Node, mimic_name: String, x: float, flag: StringName) -> Mimic:
	var mimic := MIMIC.instantiate() as Mimic
	mimic.name = mimic_name
	mimic.position = Vector3(x, 0.0, 0.0)
	mimic.flag_id = flag
	objects.add_child(mimic)
	return mimic
