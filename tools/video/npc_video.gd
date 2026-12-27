extends Node
## Видео жителя за делом, в его комнате: крупно, потом разговор с героем, потом обычной камерой игры.
## room=… — комната, npc=… — имя узла в Objects, seconds=… — сколько снимать дело, talk — ещё и разговор, far — и общий план; turn=… — сдвиг крупной камеры вбок, м;
## spot=1 — сначала перейти на другое место (номер в LOOKS.spots): снимается и дорога, и дело; look — камера сразу смотрит на это место;
## once — одно дело: взял инструмент, поработал, положил.
## nomusic — без музыки: слышны только место и дело.
##
##   "/c/Program Files/Godot/Godot.exe" --path . --write-movie out.avi --fixed-fps 60 res://tools/video/npc_video.tscn -- room=chapel_yard npc=Smith

func _ready() -> void:
	GameState.saves_enabled = false
	var args := {}
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = StringName(args.get("room", "chapel_yard"))
	get_tree().root.add_child.call_deferred(main)
	await _wait(1.0)
	var rooms := main.get_node("RoomManager") as RoomManager
	var player := main.get_node("Player") as Player
	rooms.hud.popup.queue.clear()
	rooms.hud.popup.dismiss()
	rooms.hud.visible = false
	var npc := rooms.current_room.get_node("Objects/%s" % args.get("npc", "Smith")) as Npc
	player.teleport(npc.global_position + Vector3(3.4, 0.1, 0.0))
	var usual := get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = 24.0
	cam.attributes = CameraAttributesPractical.new()    # без размытия глубины игровой камеры
	add_child(cam)
	var aim := npc.model.global_position + Vector3(0.0, 1.0, 0.0)
	cam.global_position = aim + Vector3(float(args.get("turn", 0.0)), 0.5, 5.2)
	cam.look_at(aim)
	cam.make_current()
	npc.model._rest()                          # за секунду ожидания он уже успел взяться за инструмент
	npc.model.hands = NpcModel.Hands.EMPTY
	if "spot" in args:
		npc.model._take_spot(int(args.spot))
		npc.model._get_up(false)
		var side := npc.model.place(npc.model.spot) - npc.model.position
		cam.global_position += Vector3(side.x * 0.75, 0.0, 1.2)
		if "look" in args:
			cam.global_position = aim + side + Vector3(float(args.get("turn", 0.0)), 0.3, 4.2)
			cam.look_at(aim + side + Vector3(0.3, -0.2, 0.0))
		player.teleport(npc.global_position + Vector3(side.x - 3.4, 0.1, 0.0))
	# дело — с начала, а не с середины передышки
	npc.model._hold = 0.0
	if "once" in args:
		npc.model._acts_left = 1
	if "nomusic" in args:
		rooms.music.process_mode = Node.PROCESS_MODE_DISABLED
		for tune in rooms.music.find_children("*", "AudioStreamPlayer", true, false):
			(tune as AudioStreamPlayer).stop()
	print("NPC START frame ", Engine.get_frames_drawn())
	await _wait(float(args.get("seconds", 10.0)))
	if "talk" in args:
		npc.model.talk(player, 2.5)
		await _wait(5.0)
	if "far" in args:
		usual.make_current()
		await _wait(5.0)
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout
