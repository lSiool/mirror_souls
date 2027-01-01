extends "res://tests/suite_base.gd"
## Меню паузы (§8.12): мир не стоит, герой в меню не ходит, «Снаряжение» надевает и снимает, а то, что требует осколка,
## вне его не сделать. Перенесено из сквозного теста.


func _init() -> void:
	time_limit = 60.0


func body() -> void:
	print("== Меню паузы и снаряжение (§8.12)")
	var pause_menu := rooms.level_menu
	await put(Vector3(-20, 0.1, 0), 1.0)
	await pause_key()
	check(pause_menu.is_open and not pause_menu.at_shard and player.in_menu and not player.frozen,
		"Esc — меню паузы, мир не стоит (герой не заморожен)")
	var paused_x := player.global_position.x
	press("move_right")
	await seconds(0.3)
	release("move_right")
	check(absf(player.global_position.x - paused_x) < 0.05, "в меню герой не ходит")
	check(pause_menu.pause_panel.visible and not pause_menu._margin.visible and pause_menu.pause_panel.tabs.size() == 6,
		"пауза — компактная панель с шестью вкладками, мир виден")
	pause_menu.show_page(LevelMenu.Page.EQUIP)
	var equip := pause_menu.equipment
	check(pause_menu._pages[LevelMenu.Page.EQUIP].visible and pause_menu._title.text == "Снаряжение"
		and not pause_menu.pause_panel.visible, "вкладка «Снаряжение» — экран ячеек на герое")
	# Расходник в ячейку — из списка; стрелы вне осколка не меняются.
	game_state.add_item(&"throwing_knife", 2)
	equip._choose(EquipmentScreen.Slot.ITEM_4)
	check(equip.list_open(), "ячейка расходника — список выбора")
	equip._put(EquipmentScreen.Slot.ITEM_4, &"throwing_knife")
	check(game_state.quick_item(3) == &"throwing_knife" and not equip.list_open(), "нож в нижнюю ячейку из «Снаряжения»")
	equip._choose(EquipmentScreen.Slot.ARROW_1)
	check(not equip.list_open(), "стрелы вне осколка не меняются")
	# Левая рука: щит снимается и надевается в гнездо I.
	var shield_slots_was: Array = game_state.shield_slots.duplicate()
	game_state.add_item(GameState.SHIELD_ITEM)
	game_state.shield_slots = [GameState.SHIELD_ITEM, &""]
	equip._put(EquipmentScreen.Slot.SHIELD, EquipmentScreen.NONE)
	check(not player.has_shield() and player.arms.shield_at == PlayerArms.ShieldAt.NONE, "щит снят в «Снаряжении»")
	equip._put(EquipmentScreen.Slot.SHIELD_2, GameState.SHIELD_ITEM)
	check(not player.has_shield() and game_state.shield_slots[1] == GameState.SHIELD_ITEM, "щит в гнезде II — не в руке")
	equip._put(EquipmentScreen.Slot.SHIELD, GameState.SHIELD_ITEM)
	check(player.has_shield() and game_state.shield_slots == [GameState.SHIELD_ITEM, &""], "щит снова в руке, гнездо II пусто")
	game_state.shield_slots = shield_slots_was
	game_state.items.erase(GameState.SHIELD_ITEM)
	player.refresh_shield()
	# Броня (болванки ArmorData): ячейка тела — список доспехов на тело; надеть и снять.
	var armor_was: Dictionary = game_state.armor_slots.duplicate()
	var apron_was: int = game_state.item_count(&"armor_smith_apron")
	game_state.add_item(&"armor_smith_apron")
	check(equip._choices(EquipmentScreen.Slot.BODY).has(&"armor_smith_apron")
		and not equip._choices(EquipmentScreen.Slot.HEAD).has(&"armor_smith_apron"), "фартук — в списке ячейки тела, не головы")
	equip._put(EquipmentScreen.Slot.BODY, &"armor_smith_apron")
	check(game_state.armor_slots[&"body"] == &"armor_smith_apron" and is_equal_approx(game_state.armor_resist(&"fire"), 0.5),
		"фартук надет в «Снаряжении»: огонь −50 %")
	equip._put(EquipmentScreen.Slot.BODY, EquipmentScreen.NONE)
	check(game_state.armor_slots[&"body"] == &"" and game_state.armor_resist(&"fire") == 0.0, "фартук снят")
	game_state.armor_slots = armor_was
	if apron_was == 0:
		game_state.items.erase(&"armor_smith_apron")
	pause_menu.back()
	check(pause_menu._page == LevelMenu.Page.ROOT and pause_menu.pause_panel.visible, "«Назад» — снова панель паузы")
	game_state.items.erase(&"throwing_knife")
	game_state.quick_slots = [&"", &"", &"", &""]
	game_state.active_quick = 0
	Events.quick_items_changed.emit()
	pause_menu.show_page(LevelMenu.Page.WEAPON)
	check(pause_menu._title.text == "Снаряжение" and not pause_menu._temper.visible and pause_menu._shard_note.visible,
		"«Снаряжение»: закалка — только у осколка")
	pause_menu.show_page(LevelMenu.Page.LEVEL)
	check(pause_menu._title.text == "Статус" and not pause_menu._confirm.visible
		and not (pause_menu._buttons[PlayerStats.Param.VIGOR] as Button).visible, "«Статус»: уровень не поднять")
	await pause_key()
	check(not pause_menu.is_open and not player.in_menu, "Start/Esc — меню закрыто")

	print("== Грань, на которую не хватает слотов, под мышью тоже горит (автор, 2027-01-02)")
	for id: StringName in [&"facet_youth", &"facet_eye", &"facet_breath"]:
		game_state.items[id] = 1
	player.stats.facets.clear()
	player.stats.toggle_facet(Facet.by_id(&"facet_youth"), 3)
	player.stats.toggle_facet(Facet.by_id(&"facet_eye"), 3)
	pause_menu.open(player, rooms.current_room)
	pause_menu.show_page(LevelMenu.Page.FACETS)
	await frames(3)
	var cell := pause_menu._facet_grid.get_node(^"facet_breath") as ItemCell
	(pause_menu._facet_grid.get_node(^"facet_eye") as Control).grab_focus()
	var move := InputEventMouseMotion.new()
	move.position = cell.get_global_rect().get_center()
	move.global_position = move.position
	# Без окна (headless) мышь сама в него не входит.
	get_viewport().notification(NOTIFICATION_VP_MOUSE_ENTER)
	get_viewport().push_input(move, true)
	await frames(2)
	check(cell.has_node(^"CellGlow") and pause_menu._facet_short.visible, "выбрана, справа — «Не хватает слотов»")
	cell.pressed.emit()
	check(player.stats.facets.size() == 2, "нажали — не надета")
	pause_menu.close()
