extends "res://tests/suite_base.gd"
## Новая игра из главного меню (§1.3): герой ждёт, пока открыто меню, прошлый прогресс сброшен, у каждого происхождения
## свои годы, очки и вещи. Перенесено из сквозного теста.


func _init() -> void:
	time_limit = 60.0


func body() -> void:
	print("== Новая игра при сохранении: герой не пропадает")
	var real_save: String = game_state.save_path
	game_state.save_path = "user://smoke_menu.sav"
	game_state.saves_enabled = true
	rooms.save_now()
	main.queue_free()
	await frames(3)
	var fresh: Node = load("res://main.tscn").instantiate()
	var fresh_rooms := fresh.get_node("RoomManager") as RoomManager
	fresh_rooms.start_room = &"village_hut"
	get_tree().root.add_child(fresh)
	await seconds(2.0)
	var hero := fresh.get_node("Player") as Player
	check(not hero.is_dead() and hero.frozen and fresh_rooms.current_room == null, "меню открыто 2 с — герой жив и ждёт")
	# Прогресс прошлой игры в памяти: ресурс параметров героя общий, «Новая игра» должна его сбросить.
	hero.stats.level = 7
	hero.stats.add_point(PlayerStats.Param.LUCK)
	_hud_child(fresh_rooms, StartMenu).chosen.emit(false)
	await frames(3)
	var select := _hud_child(fresh_rooms, OriginSelect) as OriginSelect
	check(select != null and select._buttons.size() == 2 and select.allow_back, "«Новая игра» — выбор из двух героев, можно назад")
	select.chosen.emit(null)
	await frames(3)
	check(_hud_child(fresh_rooms, StartMenu) != null and _hud_child(fresh_rooms, OriginSelect) == null, "«Назад» — снова меню продолжения")
	_hud_child(fresh_rooms, StartMenu).chosen.emit(false)
	await frames(3)
	(_hud_child(fresh_rooms, OriginSelect) as OriginSelect).chosen.emit(HeroOrigin.by_id(&"militia"))
	await seconds(1.0)
	check(not hero.is_dead() and fresh_rooms.current_room_id == &"village_hut" and absf(hero.global_position.y) < 3.0,
		"«Новая игра»: герой живой, в хижине")
	check(hero.stats.age == 22 and hero.stats.level == 0 and hero.stats.points_in(PlayerStats.Param.LUCK) == 0
		and hero.stats.points_in(PlayerStats.Param.VIGOR) == 2, "ополченец: 22 года, прошлый прогресс сброшен, свои очки")
	# Просыпается в одной рубахе (§8.9): вещи у очага, взял — меч в руке, одежду надевает сам в «Снаряжении».
	check(game_state.weapon_id == &"" and hero.weapon == null and game_state.armor_slots[&"body"] == &"armor_village_clothes"
		and game_state.armor_slots[&"legs"] == &"" and not game_state.has_flag(&"got_sword"), "ополченец проснулся в рубахе, без меча")
	var gear := fresh_rooms.current_room.find_child("Gear", true, false) as OriginGear
	check(gear != null and gear.enabled, "вещи ждут в хижине")
	gear.interact(hero)
	await frames(2)
	check(game_state.weapon_id == &"sword" and hero.weapon != null and hero.weapon.id == &"sword" and hero.can_parry(),
		"ополченец: меч в руке и парирование (1-я ступень мастерства)")
	check(Lessons.wearing() and Lessons.to_wear().size() == 3 and game_state.armor_slots[&"body"] == &"armor_village_clothes",
		"стёганка, наручи и сапоги в сумке, урок «надень» идёт")
	fresh_rooms.level_menu.open_pause(hero)
	fresh_rooms.level_menu.show_page(LevelMenu.Page.EQUIP)
	for slot: EquipmentScreen.Slot in EquipmentScreen.ARMOR:
		var wanted: StringName = Lessons.to_wear().get(EquipmentScreen.ARMOR_KEY[slot], &"")
		if wanted != &"":
			fresh_rooms.level_menu.equipment._put(slot, wanted)
	fresh_rooms.level_menu.back()
	fresh_rooms.level_menu.close()
	await seconds(0.4)
	check(not Lessons.wearing() and game_state.has_flag(Lessons.WEAR), "всё надето — урок пройден")
	check(game_state.armor_slots[&"body"] == &"armor_militia_leather" and game_state.armor_slots[&"hands"] == &"armor_militia_bracers"
		and game_state.armor_slots[&"legs"] == &"armor_militia_boots" and game_state.item_count(&"throwing_knife") == 3
		and game_state.hero_origin == &"militia" and game_state.has_flag(&"got_sword"),
		"ополченец: стёганка, наручи, сапоги, ножи; кузнец меч не дарит")
	# Броня видна на герое (§8.12): вещи на скелете, кожа под плотно закрытым не рисуется (под тканью остаётся — нет дыр у ворота и манжет).
	if ResourceLoader.exists(ArmorData.by_id(&"armor_militia_leather").look):
		check(not hero.model.worn(&"body").is_empty() and not hero.model.worn(&"legs").is_empty()
			and hero.model.is_hidden(&"skin_shins") and not hero.model.is_hidden(&"skin_hands"),
			"на ополченце видны стёганка и сапоги, голени под голенищами спрятаны, кисти открыты")
	game_state.apply_origin(HeroOrigin.by_id(&"villager"), hero.stats)
	check(game_state.armor_slots[&"body"] == &"armor_village_clothes" and game_state.armor_slots[&"legs"] == &"" and not Lessons.wearing(),
		"деревенский проснулся в рубахе")
	game_state.take_gear(true)
	check(hero.stats.age == 16 and hero.stats.points_in(PlayerStats.Param.VIGOR) == 0 and game_state.weapon_id == &""
		and game_state.mastery_step(&"sword") == 0 and game_state.armor_slots[&"body"] == &"armor_village_clothes"
		and game_state.armor_slots[&"legs"] == &"armor_village_trousers" and game_state.armor_slots[&"hands"] == &"",
		"деревенский парень: 16 лет, без оружия и ступеней, в рубахе и штанах")
	if ResourceLoader.exists(ArmorData.by_id(&"armor_village_clothes").look):
		await frames(2)
		check(hero.model.worn(&"hands").is_empty() and not hero.model.worn(&"body").is_empty() and hero.model.is_hidden(&"skin_shins")
			and not hero.model.is_hidden(&"skin_head"), "деревенский переодет: наручей нет, рубаха на месте, голени под штанами спрятаны, голова открыта")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game_state.save_path))
	game_state.saves_enabled = false
	game_state.save_path = real_save
	fresh.queue_free()
	await frames(2)


func _hud_child(room_manager: RoomManager, type: Variant) -> Node:
	for child in room_manager.hud.get_children():
		if is_instance_of(child, type) and not child.is_queued_for_deletion():
			return child
	return null
