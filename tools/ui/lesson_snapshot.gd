extends Node
## Снимки начала игры и уроков (§8.9, §8.12): хижина с вещами героя, окно находки, плашка «надень», пауза и «Снаряжение»
## с подсветкой, герой одетый, лестница в доме. Сохранение автора не трогает. Нужен рендер — без --headless:
## timeout 110 "/c/Program Files/Godot/Godot.exe" --path . res://tools/ui/lesson_snapshot.tscn -- origin=militia [pad] [skip | finds]
## skip — герой прошёл мимо вещей: реплика у двери, вещи ждут после возвращения, лестница сверху.
## finds — окна находки: сундук, одни отзвуки, оружие в сумку.
## Картинки — user://ui_snapshots/lesson_<происхождение>_*.png.

const OUT := "user://ui_snapshots"

var _origin := &"militia"
var _main: Node
var _player: Player
var _rooms: RoomManager


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("origin="):
			_origin = StringName(arg.trim_prefix("origin="))
	GameState.saves_enabled = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var origin := HeroOrigin.by_id(_origin)
	_main = load("res://main.tscn").instantiate()
	GameState.apply_origin(origin, (_main.get_node("Player") as Player).stats)
	GameState.set_flag(&"intro_done")
	_main.get_node("RoomManager").start_room = &"village_hut"
	get_tree().root.add_child.call_deferred(_main)
	await _wait(3.0)
	_rooms = _main.get_node("RoomManager")
	_player = _main.get_node("Player")
	KeyBindings.pad = args.has("pad")
	Events.input_hints_changed.emit()
	if args.has("skip"):
		await _skip_gear()
		return
	if args.has("finds"):
		await _finds()
		return
	await _shot("1_wakes")
	await _walk(-4.6)
	await _wait(0.4)
	await _shot("2_gear")
	await _tap("interact")
	await _wait(0.5)
	await _shot("3_found")
	await _tap("interact")
	await _wait(0.8)
	await _shot("4_card")
	_rooms.level_menu.open_pause(_player)
	await _wait(0.6)
	await _shot("5_pause")
	_rooms.level_menu.show_page(LevelMenu.Page.EQUIP)
	await _wait(0.7)
	await _shot("6_equip")
	var equip := _rooms.level_menu.equipment
	var first := true
	for slot: EquipmentScreen.Slot in EquipmentScreen.ARMOR:
		if Lessons.to_wear().has(EquipmentScreen.ARMOR_KEY[slot]):
			equip._choose(slot)
			await _wait(0.3)
			if first:
				await _shot("7_list")
				first = false
			equip._put(slot, Lessons.to_wear()[EquipmentScreen.ARMOR_KEY[slot]])
	await _wait(0.5)
	await _shot("8_worn")
	_rooms.level_menu.back()
	_rooms.level_menu.close()
	await _wait(0.8)
	await _shot("9_dressed")
	_rooms._load_room(RoomManager.NORMAL, &"village_house")
	await _wait(1.5)
	for foe in _rooms.current_room.find_children("*", "Dummy", true, false):
		foe.queue_free()
	var ladder := get_tree().get_first_node_in_group(&"ladder") as Ladder
	_player.global_position = Vector3(ladder.global_position.x - 2.0, 0.1, 0.0)
	await _wait(0.7)
	await _shot("a_ladder_near")
	_player.global_position.x = ladder.global_position.x - 0.1
	await _wait(0.5)
	await _shot("b_ladder_at")
	Input.action_press("move_up")
	await _wait(0.9)
	await _shot("c_ladder_climb")
	await _wait(1.0)
	Input.action_release("move_up")
	await _wait(0.4)
	print("УРОКИ: вещи %s, лестница %s, взято %s" % [GameState.has_flag(Lessons.WEAR), GameState.has_flag(Lessons.LADDER), GameState.items.keys()])
	await _shot("d_ladder_done")
	get_tree().quit()


func _finds() -> void:
	GameState.take_gear(true)
	_player.equip(&"sword")
	var popup := _rooms.hud.popup
	_rooms._load_room(RoomManager.NORMAL, &"forest_wall")
	await _wait(0.5)
	for path in ["forest_wall:Objects/ScoutSupplies", "root_maze:Objects/RootCache"]:
		var place: PackedStringArray = path.split(":")
		_rooms._load_room(RoomManager.NORMAL, StringName(place[0]))
		var find := _rooms.current_room.get_node(place[1]) as Interactable
		_player.global_position = Vector3(find.global_position.x - 0.8, find.global_position.y + 0.1, 0.0)
		await _wait(1.2)
		find.interact(_player)
		await _wait(0.5)
		await _shot("finds_%s" % place[0])
		popup.queue.clear()
		popup.dismiss()
	GameState.take_weapon(&"candlestick", _player)
	await _wait(0.5)
	await _shot("finds_weapon")
	get_tree().quit()


func _skip_gear() -> void:
	await _walk(4.2)
	await _wait(0.6)
	await _shot("skip_1_door")
	_rooms._load_room(RoomManager.NORMAL, &"village_house")
	await _wait(1.0)
	for foe in _rooms.current_room.find_children("*", "Dummy", true, false):
		foe.queue_free()
	var ladder := get_tree().get_first_node_in_group(&"ladder") as Ladder
	_player.global_position = Vector3(ladder.global_position.x - 1.2, ladder.top_y() + 0.1, 0.0)
	await _wait(0.9)
	await _shot("skip_2_ladder_top")
	_rooms._load_room(RoomManager.NORMAL, &"village_hut")
	_player.global_position = Vector3(-4.6, 0.1, 0.0)
	await _wait(1.0)
	await _shot("skip_3_back")
	await _tap("interact")
	await _wait(0.5)
	print("ВЕРНУЛСЯ: оружие %s, взято %s" % [GameState.weapon_id, GameState.has_flag(GameState.GEAR_TAKEN)])
	get_tree().quit()


func _walk(to: float) -> void:
	var action := "move_right" if to > _player.global_position.x else "move_left"
	Input.action_press(action)
	while absf(_player.global_position.x - to) > 0.15:
		await get_tree().physics_frame
	Input.action_release(action)


func _tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)


func _wait(time: float) -> void:
	await get_tree().create_timer(time).timeout


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/lesson_%s_%s.png" % [OUT, _origin, file])
