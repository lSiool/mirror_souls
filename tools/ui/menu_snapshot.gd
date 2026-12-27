extends Node
## Снимки меню (§8.12) в настоящей комнате: главное меню, титры, выбор героя, пауза, разделы настроек, снаряжение,
## меню осколка. Сохранение автора не трогает (saves_enabled = false). Нужен рендер — без --headless:
## timeout 180 "/c/Program Files/Godot/Godot.exe" --path . res://tools/ui/menu_snapshot.tscn -- room=chapel_yard
## Картинки — в user://ui_snapshots/menu_*.png.

const OUT := "user://ui_snapshots"

var _room := &"chapel_yard"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("room="):
			_room = StringName(arg.trim_prefix("room="))
	GameState.saves_enabled = false
	GameState.weapon_id = &"sword"
	GameState.set_flag(&"got_sword")
	GameState.set_flag(&"has_bow")
	GameState.add_item(&"bow_hunter")
	GameState.own_weapon(&"stick")
	GameState.own_weapon(&"candlestick")
	GameState.second_weapon_id = &"candlestick"
	GameState.add_echoes(1240)
	GameState.add_item(&"fire_flask", 3)
	GameState.add_item(&"throwing_knife", 5)
	GameState.add_item(GameState.SHIELD_ITEM)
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
	await _shot("hud")
	rooms.level_menu.open_pause(player)
	await _wait(0.4)
	await _shot("pause")
	rooms.level_menu.show_page(LevelMenu.Page.SETTINGS)
	await _wait(0.4)
	for part: SettingsScreen.Section in SettingsScreen.Section.values():
		rooms.level_menu.settings.show_section(part)
		await _wait(0.3)
		await _shot("settings_%s" % (SettingsScreen.Section.find_key(part) as String).to_lower())
	rooms.level_menu.show_page(LevelMenu.Page.EQUIP)
	await _wait(0.6)
	await _shot("equip")
	rooms.level_menu.close()
	await _wait(0.4)
	rooms.level_menu.open(player, rooms.current_room)
	await _wait(0.6)
	await _shot("shard")
	rooms.level_menu.close()
	await _wait(0.4)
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
