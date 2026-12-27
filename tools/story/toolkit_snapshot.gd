extends Node
## Снимки сюжетного инструментария и экономики хаба (§8.3, §9): диалог с выбором, лавка, двор часовни
## до и после восстановления, комната-западня, мимик. Полный кадр с интерфейсом.
## Нужен рендер — без --headless (в облаке — xvfb-run -a … --rendering-driver opengl3):
##   godot --path . res://tools/story/toolkit_snapshot.tscn
## Результат — user://toolkit_snapshots/*.png.

const OUT := "user://toolkit_snapshots"

var _main: Node
var _rooms: RoomManager
var _player: Player


func _ready() -> void:
	GameState.saves_enabled = false
	GameState.weapon_id = &"sword"
	GameState.own_weapon(&"sword")
	GameState.set_flag(&"got_sword")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_main = load("res://main.tscn").instantiate()
	_main.get_node("RoomManager").start_room = &"story_range"
	get_tree().root.add_child.call_deferred(_main)
	await _wait(2.5)
	_rooms = _main.get_node("RoomManager") as RoomManager
	_player = _main.get_node("Player") as Player
	_rooms.hud.popup.blocks_interact = false
	for node in _player.find_children("*", "GeometryInstance3D", true, false):
		if (node as GeometryInstance3D).transparency >= 0.99:
			(node as GeometryInstance3D).layers = 0

	# Диалог с выбором.
	_stand(-15.0)
	Story.talk(&"range_stranger")
	await _wait(2.2)
	await _shot("1_dialogue_choice")
	Dialogic.Choices.select_choice(1)
	await _wait(1.6)
	await _shot("2_dialogue_answer")
	Story.stop_talk()
	await _wait(0.6)

	# Катсцена без кода: полосы, камера на статую, реплика.
	_stand(11.0)
	await _wait(6.4)
	await _shot("3_cutscene_statue")
	Story.interrupt()
	await _wait(0.8)

	# Двор часовни: пепелище, лавка с ковкой, отстроенный.
	await _go(&"chapel_yard", -6.0)
	await _shot("4_yard_stage0")
	GameState.add_item(&"recipe_heavy_hammer")
	_rooms.hud.popup.queue.clear()
	_rooms.hud.popup.dismiss()
	GameState.echoes = 1450
	GameState.village_fund = 300
	_stand(-21.6)
	Story.shop(&"smith")
	await _wait(1.0)
	Story.shop_menu.show_page(ShopMenu.Page.WORKS)
	await _shot("5_shop_forge")
	Story.stop_talk()
	await _wait(0.5)
	_stand(1.6)
	GameState.village_fund = 0
	Story.talk(&"donation_box")
	await _wait(2.4)
	await _shot("6_donation_box")
	Story.stop_talk()
	await _wait(0.5)
	GameState.echoes = 9000
	GameState.donate(9000)
	_rooms.refresh_room()
	_stand(-6.0)
	await _wait(1.0)
	await _shot("7_yard_stage4")
	_stand(-19.0)
	await _wait(0.8)
	await _shot("8_yard_forge")

	# Западня и мимик.
	await _go(&"combat_range", -1.5)
	var trap := _rooms.current_room.get_node("Objects/TrapRoom") as TrapRoom
	trap.spring()
	await _wait(2.4)
	await _shot("9_trap_room")
	await _go(&"combat_range", 32.6)
	await _wait(0.6)
	await _shot("10_mimic_and_chest")
	get_tree().quit()


func _go(room: StringName, x: float) -> void:
	_rooms._load_room(RoomManager.NORMAL, room)
	for foe in get_tree().get_nodes_in_group("enemy"):
		if room != &"combat_range":
			foe.process_mode = Node.PROCESS_MODE_DISABLED
	_stand(x)
	await _wait(1.0)


func _stand(x: float) -> void:
	_player.teleport(Vector3(x, 0.1, 0.0))
	_player.facing = 1.0
	_rooms.camera_rig.snap_to_target()


func _wait(time: float) -> void:
	await get_tree().create_timer(time).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, shot_name])
