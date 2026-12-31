extends Node
## Снимки меню (§8.12) в настоящей комнате: главное меню, титры, выбор героя, пауза и все её страницы, разделы
## настроек, меню осколка со страницами, прилавок, окно находки, полоса босса, гибель. only=bag — только сумка,
## снаряжение и осколок, без настроек и экранов до игры. Сохранение автора не трогает (saves_enabled = false). Нужен рендер — без --headless:
## tour — вместо снимков пройти по меню, как игрок: для видео (--write-movie файл.avi --fixed-fps 30).
## timeout 180 "/c/Program Files/Godot/Godot.exe" --path . res://tools/ui/menu_snapshot.tscn -- room=chapel_yard
## Картинки — в user://ui_snapshots/menu_*.png.

const OUT := "user://ui_snapshots"

const BAG := {&"fire_flask": 3, &"throwing_knife": 12, &"throwing_axe": 4, &"poison_flask": 2, &"holy_flask": 1, &"tar_flask": 2,
	&"tempered_glass": 7, &"clear_glass": 1, &"fire_arrow": 24, &"recipe_heavy_hammer": 1}

var _room := &"chapel_yard"
var _bag_only := false
var _tour := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("room="):
			_room = StringName(arg.trim_prefix("room="))
		_bag_only = _bag_only or arg == "only=bag"
		_tour = _tour or arg == "tour"
	GameState.saves_enabled = false
	GameState.weapon_id = &"sword"
	GameState.set_flag(&"got_sword")
	GameState.set_flag(&"has_bow")
	GameState.add_item(&"bow_hunter")
	GameState.own_weapon(&"stick")
	GameState.own_weapon(&"candlestick")
	GameState.second_weapon_id = &"candlestick"
	GameState.add_echoes(12480)
	GameState.add_item(GameState.SHIELD_ITEM)
	for id: StringName in BAG:
		GameState.add_item(id, BAG[id])
	for armor: Array in [[&"body", &"armor_militia_leather"], [&"hands", &"armor_militia_bracers"], [&"legs", &"armor_militia_boots"]]:
		GameState.add_item(armor[1])
		GameState.set_armor(armor[0], armor[1])
	GameState.quick_slots.assign([&"throwing_knife", &"fire_flask", &"throwing_axe", &"poison_flask"])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = _room
	get_tree().root.add_child.call_deferred(main)
	await _wait(4.0)
	var rooms := main.get_node("RoomManager") as RoomManager
	var player := main.get_node("Player") as Player
	player.equip(&"sword")
	rooms.hud.popup.queue.clear()
	rooms.hud.popup.dismiss()
	await _wait(0.8)
	if _tour:
		await _walk(rooms, player)
		get_tree().quit()
		return
	await _shot("hud")
	rooms.level_menu.open_pause(player)
	await _wait(0.4)
	await _shot("pause")
	if not _bag_only:
		rooms.level_menu.show_page(LevelMenu.Page.SETTINGS)
		await _wait(0.4)
	for part: SettingsScreen.Section in SettingsScreen.Section.values() if not _bag_only else []:
		rooms.level_menu.settings.show_section(part)
		await _wait(0.3)
		await _shot("settings_%s" % (SettingsScreen.Section.find_key(part) as String).to_lower())
	rooms.level_menu.show_page(LevelMenu.Page.EQUIP)
	await _wait(0.6)
	await _shot("equip")
	await _pages(rooms, player)
	if _bag_only:
		get_tree().quit()
		return
	# Экраны до игры: чёрный экран, как при запуске.
	rooms.hud.show_gameplay(false)
	rooms.hud.fade.color.a = 1.0
	var start := StartMenu.new()
	start.info = {"room": &"chapel_yard", "age": 17.25, "seconds": 11520.0}
	_fake_slots(player.stats)
	start.slots = GameState.slots_info()
	rooms.hud.add_child(start)
	await _wait(0.3)
	await _shot("start")
	start.open_settings()
	await _wait(0.3)
	await _shot("start_settings")
	start.settings.close()
	start.open_slots(false)
	await _wait(0.3)
	await _shot("slots")
	start.slots_screen.delete()
	await _wait(0.1)
	await _shot("slots_delete")
	start.slots_screen.close()
	start.open_credits()
	start.credits.list.position.y = -330.0
	await _wait(0.2)
	await _shot("credits")
	start.queue_free()
	var origin := OriginSelect.new()
	origin.allow_back = true
	rooms.hud.add_child(origin)
	await _wait(0.8)
	await _shot("origin")
	origin.queue_free()
	for number in range(1, GameState.SLOTS + 1):
		SaveStore.remove(GameState.slot_path(number))
	print("snapshots: ", ProjectSettings.globalize_path(OUT))
	get_tree().quit()


## Прогулка по меню нажатиями: пауза, снаряжение, предметы, осколок, уровень, главное меню.
func _walk(rooms: RoomManager, player: Player) -> void:
	var menu := rooms.level_menu
	menu.open_pause(player)
	await _wait(1.6)
	await _keys("ui_right ui_right ui_right ui_right ui_right ui_left ui_left ui_left ui_left ui_left", 0.65)
	await _keys("ui_accept", 1.4)
	await _keys("ui_right ui_down ui_down ui_down ui_right", 0.5)
	await _keys("ui_accept ui_down ui_down", 0.6)
	await _keys("ui_cancel ui_cancel ui_right ui_accept", 0.9)
	menu.show_kind(ItemCatalog.Kind.CONSUMABLE)
	await _wait(0.6)
	await _keys("ui_right ui_right ui_right ui_right", 0.6)
	menu.close()
	menu.hub_available = true
	menu.open(player, rooms.current_room)
	await _wait(1.4)
	await _keys("ui_down ui_down ui_up ui_up ui_accept", 0.6)
	await _keys("ui_down ui_down ui_accept ui_accept", 0.6)
	menu.close()
	rooms.hud.show_gameplay(false)
	rooms.hud.fade.color.a = 1.0
	var start := StartMenu.new()
	start.info = {"room": &"chapel_yard", "age": 17.25, "seconds": 11520.0}
	rooms.hud.add_child(start)
	await _wait(1.6)
	await _keys("ui_down ui_down ui_up", 1.0)
	await _keys("ui_down ui_accept", 1.4)


func _keys(list: String, pause: float) -> void:
	for key in list.split(" "):
		for down: bool in [true, false]:
			var event := InputEventAction.new()
			event.action = key
			event.pressed = down
			Input.parse_input_event(event)
			await get_tree().process_frame
		await _wait(pause)


## Страницы паузы и осколка, прилавок и то, что игра показывает поверх мира.
func _pages(rooms: RoomManager, player: Player) -> void:
	var menu := rooms.level_menu
	menu.equipment._choose(EquipmentScreen.Slot.ITEM_1)
	await _wait(0.2)
	await _shot("equip_list")
	menu.equipment.close_list()
	for kind: ItemCatalog.Kind in [ItemCatalog.Kind.WEAPON, ItemCatalog.Kind.CONSUMABLE, ItemCatalog.Kind.RECIPE]:
		menu._item_kind = kind
		menu.show_page(LevelMenu.Page.ITEMS)
		await _wait(0.2)
		await _shot("items_%s" % (ItemCatalog.Kind.find_key(kind) as String).to_lower())
	menu.show_page(LevelMenu.Page.LEVEL)
	await _wait(0.2)
	await _shot("status")
	for room: StringName in WorldMap.ROOMS:
		if String(room).begins_with("village") or String(room).begins_with("c") or room in [&"forest_wall", &"swamp"]:
			GameState.visited_rooms[room] = true
	menu.show_page(LevelMenu.Page.MAP)
	await _wait(0.4)
	await _shot("map")
	menu.close()
	await _wait(0.4)
	for facet in Facet.catalog().slice(0, 7):
		GameState.items[facet.id] = 1
	menu.hub_available = true
	menu.open(player, rooms.current_room)
	await _wait(0.6)
	await _shot("shard")
	menu.show_page(LevelMenu.Page.LEVEL)
	menu.choose(PlayerStats.Param.STRENGTH)
	menu.choose(PlayerStats.Param.STRENGTH)
	menu.choose(PlayerStats.Param.VIGOR)
	await _wait(0.2)
	await _shot("level")
	menu.confirm()
	await _wait(0.2)
	await _shot("level_confirm")
	menu.answer(false)
	menu.show_page(LevelMenu.Page.FACETS)
	menu.toggle_facet(Facet.catalog()[0])
	await _wait(0.2)
	await _shot("facets")
	menu.show_page(LevelMenu.Page.WEAPON)
	await _wait(0.2)
	await _shot("weapon")
	menu.show_page(LevelMenu.Page.ROOT)
	menu.close()
	await _wait(0.4)
	Story.shop(&"smith")
	await _wait(0.4)
	await _shot("shop")
	Story.shop_menu.close()
	await _wait(0.6)
	rooms.hud.popup.show_item(&"tempered_glass", 2)
	rooms.hud.toast("Колокол звонил сам. Трижды.")
	await _wait(0.6)
	await _shot("found")
	rooms.hud.popup.dismiss()
	rooms.hud.show_death()
	await _wait(1.0)
	await _shot("death")
	rooms.hud.hide_death()
	await _boss(rooms)


## Полоса босса: его самого в этой комнате нет — берём его сцену, только имя и здоровье.
func _boss(rooms: RoomManager) -> void:
	var boss := (load("res://actors/enemies/blacksmith.tscn") as PackedScene).instantiate() as Dummy
	boss.position = Vector3(500, 0, 0)
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	rooms.current_room.add_child(boss)
	rooms.hud._on_boss_engaged(boss)
	rooms.hud._on_boss_health(boss.health.max_health * 0.63, 0.0)
	await _wait(0.3)
	await _shot("boss")
	boss.queue_free()


func _wait(time: float) -> void:
	await get_tree().create_timer(time).timeout


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/menu_%s.png" % [OUT, file])


## Три персонажа для экрана «Загрузить» — в своих файлах, не в сохранении автора.
func _fake_slots(stats: PlayerStats) -> void:
	GameState.save_path = "user://ui_snapshot_save.sav"
	GameState.saves_enabled = true
	const HEROES := [[1, &"militia", 14, &"greatsword", &"chapel_yard", 41520.0, {PlayerStats.Param.STRENGTH: 7, PlayerStats.Param.VIGOR: 5}, 12480],
		[2, &"villager", 9, &"staff", &"swamp", 18900.0, {PlayerStats.Param.MEMORY: 4, PlayerStats.Param.INTELLIGENCE: 5}, 860],
		[4, &"villager", 2, &"dagger", &"village_square", 2640.0, {PlayerStats.Param.DEXTERITY: 2}, 95]]
	for hero: Array in HEROES:
		GameState.slot = hero[0]
		GameState.apply_origin(HeroOrigin.by_id(hero[1]), stats)
		GameState.take_gear(true)
		GameState.weapon_id = hero[3]
		GameState.play_seconds = hero[5]
		GameState.echoes = hero[7]
		stats.level = hero[2]
		stats.points = (hero[6] as Dictionary).duplicate()
		GameState.save_game({"room": hero[4], "position": Vector3.ZERO, "stats": stats.to_dict()})
	GameState.saves_enabled = false
	GameState.slot = 1
