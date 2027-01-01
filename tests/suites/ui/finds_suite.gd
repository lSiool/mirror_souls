extends "res://tests/suite_base.gd"
## Окно находки (§8.12) и правило оружия (§6.2, автор 2026-12-27): видно всё, что герой подобрал, и по одному разу;
## в разговоре окно ждёт. Новое оружие идёт в руку, только пока руки пусты.


func _init() -> void:
	time_limit = 60.0


func body() -> void:
	var popup := rooms.hud.popup
	print("== Находка из одних отзвуков")
	await fresh(&"forest_wall")
	popup = rooms.hud.popup
	await _take("Objects/ScoutSupplies")
	check(popup.visible and popup.shown == &"echoes" and popup._count.text == "+80", "припасы разведчика: «Отзвуки +80»")
	_close(popup)

	print("== Предмет — одно окно")
	Story.give(&"throwing_knife", 5)
	check(popup.shown == &"throwing_knife" and popup._count.text == "×5" and popup.queue.is_empty(), "ножи: одно окно, «×5»")
	GameState.add_item(&"throwing_knife", 2)
	check(popup._count.text == "×7" and popup.queue.is_empty(), "ещё два, пока окно открыто, — «×7», а не второе окно")
	_close(popup)

	print("== Разговор и меню окно не съедают")
	Story.busy = true
	GameState.add_item(&"tempered_glass")
	await frames(3)
	check(not popup.visible, "идёт разговор — окно ждёт")
	Story.busy = false
	await frames(3)
	check(popup.visible and popup.shown == &"tempered_glass", "разговор кончился — окно на экране")
	popup.blocks_interact = true
	player.in_menu = true
	await tap("interact")
	await frames(2)
	check(popup.visible, "кнопка в меню окно не закрывает")
	player.in_menu = false
	await frames(3)
	await tap("interact")
	await frames(3)
	check(popup.shown == &"" and popup.visible and not ItemPopup.takes_interact(),
		"в игре та же кнопка закрывает: окно гаснет плавно, кнопка уже у героя")
	await seconds(ItemPopup.FADE_OUT_KEY + 0.1)
	check(not popup.visible, "погасло совсем")
	popup.blocks_interact = false

	print("== Оружие: в руку — только в пустую")
	GameState.items.erase(&"sword")
	GameState.items.erase(&"stick")
	player.equip(&"")
	GameState.take_weapon(&"stick", player)
	check(player.weapon != null and player.weapon.id == &"stick" and popup._note.text == "в руке", "руки пусты — брусок в руке")
	_close(popup)
	GameState.take_weapon(&"sword", player)
	check(player.weapon.id == &"stick" and GameState.item_count(&"sword") == 1 and popup._note.text == "в сумке",
		"брусок в руке — меч в сумку")
	_close(popup)

	print("== Длинная реплика не уходит за край (автор, 2026-12-27)")
	Events.message.emit("Стекольщик: " + Rumors.INTRO + " " + Rumors.LINES[&"village_house"])
	await frames(3)
	var line: Rect2 = rooms.hud._say_label.get_global_rect()
	check(line.position.x > 0.0 and line.end.x < rooms.hud._say_label.get_viewport_rect().size.x and rooms.hud._say_label.get_line_count() > 1,
		"слух стекольщика — в несколько строк, на экране (%d…%d)" % [line.position.x, line.end.x])


func _take(path: String) -> void:
	await put(room_node(path).global_position + Vector3(0.0, 0.1, 0.0))
	await seconds(0.2)
	await tap("interact")
	await frames(3)


func _close(popup: ItemPopup) -> void:
	popup.queue.clear()
	popup.dismiss()
