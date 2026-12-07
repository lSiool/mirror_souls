extends Node
## Снимки осколка (§8.4) сбоку, как в игре: спящий; пробуждение по кадрам после первого касания;
## герой стоит смирно, ладонь на кристалле (с обеих сторон, без мигания); горящий осколок без героя.
## Нужен рендер — запускать без --headless (в облаке — через xvfb-run). Картинки — в user://shard_snapshots/.
## Крупнее — с окном побольше: `--resolution 2560x1440` (рамки снимков растут вместе с окном).

const OUT := "user://shard_snapshots"

var _main: Node
var _player: Player
var _rooms: RoomManager


func _ready() -> void:
	GameState.saves_enabled = false
	GameState.weapon_id = &"sword"
	GameState.set_flag(&"got_sword")
	_main = load("res://main.tscn").instantiate()
	_main.get_node("RoomManager").start_room = &"room_001"
	get_tree().root.add_child.call_deferred(_main)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await get_tree().create_timer(2.5).timeout
	_rooms = _main.get_node("RoomManager") as RoomManager
	_player = _main.get_node("Player") as Player
	_rooms.hud.popup.queue.clear()
	_rooms.hud.popup.dismiss()
	_rooms.hud.popup.blocks_interact = false
	_hide_ghosts()
	# Спящий осколок — герой поодаль.
	await _step_aside()
	await _shot("dormant", _shard_crop())
	await _close_up(true)
	await _shot("dormant_close", _full())
	await _close_up(false)
	for side: float in [1.0, -1.0]:
		# Отдых пересоздаёт комнату — осколок каждый раз новый.
		var shard := _shard()
		_player.teleport(shard.global_position + Vector3(-side * 0.7, 0.1, 0.0))
		_player.facing = side
		_rooms.camera_rig.snap_to_target()
		await get_tree().create_timer(0.3).timeout
		Input.action_press("interact")
		await get_tree().create_timer(0.1).timeout
		Input.action_release("interact")
		if side > 0.0:
			# Первое касание: пробуждение доигрывает новый осколок после затемнения.
			await get_tree().create_timer(0.75).timeout
			await _close_up(true, false)
			for i in 5:
				await _shot("awaken_%d" % i, _full())
				await get_tree().create_timer(0.4).timeout
			await _close_up(false)
		else:
			await get_tree().create_timer(1.6).timeout
		for i in 3:
			await _shot("touch_%s_%d" % ["right" if side > 0.0 else "left", i], _player_crop())
			await get_tree().create_timer(0.07).timeout
		_rooms.level_menu.close()
		await get_tree().create_timer(0.5).timeout
	await _step_aside()
	await _shot("active", _shard_crop())
	await _close_up(true)
	await _shot("active_close", _full())
	await get_tree().create_timer(1.3).timeout
	await _shot("active_close_1", _full())
	get_tree().quit()


func _shard() -> MirrorShard:
	return _rooms.current_room.get_node("Objects/MirrorShard") as MirrorShard


## Программный рендер не знает прозрачности узла: капсулу и клинок-призрак убираем со слоёв.
func _hide_ghosts() -> void:
	for node in _player.find_children("*", "GeometryInstance3D", true, false):
		if (node as GeometryInstance3D).transparency >= 0.99:
			(node as GeometryInstance3D).layers = 0


func _step_aside() -> void:
	_player.teleport(_shard().global_position + Vector3(-1.8, 0.1, 0.0))
	_player.facing = 1.0
	_rooms.camera_rig.snap_to_target()
	await get_tree().create_timer(0.8).timeout


## Крупно: камера под тем же углом, что в игре, только ближе, и смотрит на осколок.
func _close_up(on: bool, wait := true) -> void:
	# Вблизи всё попадает в ближнее размытие глубины (RoomManager._setup_picture) — выключаем его.
	(_rooms.world_environment.camera_attributes as CameraAttributesPractical).dof_blur_near_enabled = not on
	if on:
		_rooms.camera_rig.hold(_shard().global_position + Vector3(0.0, 0.85, -0.6), 0.0)
		_rooms.camera_rig.zoom(0.3, 0.0)
	else:
		_rooms.camera_rig.release_hold(0.0)
		_rooms.camera_rig.zoom(1.0, 0.0)
	if wait:
		await get_tree().create_timer(0.6).timeout


func _full() -> Rect2i:
	return Rect2i(Vector2i.ZERO, Vector2i(get_viewport().get_visible_rect().size))


func _shard_crop() -> Rect2i:
	var cam := get_viewport().get_camera_3d()
	var at := cam.unproject_position(_shard().global_position + Vector3(0.0, 0.95, -0.6))
	return _rect(at, Vector2(520, 520))


func _player_crop() -> Rect2i:
	var cam := get_viewport().get_camera_3d()
	var at := cam.unproject_position(_player.global_position + Vector3(0.0, 1.0, 0.0))
	return _rect(at, Vector2(400, 300))


## Рамка в пикселях окна 1152×648 — в окне побольше растёт с ним.
func _rect(center: Vector2, size: Vector2) -> Rect2i:
	var k := get_viewport().get_visible_rect().size.y / 648.0
	return Rect2i(Vector2i(center - size * k * 0.5), Vector2i(size * k))


func _shot(shot_name: String, rect: Rect2i) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.get_region(rect.intersection(Rect2i(Vector2i.ZERO, img.get_size()))).save_png("%s/%s.png" % [OUT, shot_name])
