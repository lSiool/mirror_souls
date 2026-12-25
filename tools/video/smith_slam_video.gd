extends Node
## Видео приёмов Кузнеца в его комнате (§6.3), герой неуязвимый. Печатает замеры по кадрам: угол молота, высота навершия,
## разрыв хвата. moves — какие приёмы (MOVES), по умолчанию удары сверху; таран: первый — в героя, второй — мимо, в стену;
## phase2 — в темпе второй фазы, с горящим молотом; near — крупно и светло, камера едет за ним (материал, ноги).
##
##   "/c/Program Files/Godot/Godot.exe" --path . --write-movie out.avi --fixed-fps 60 res://tools/video/smith_slam_video.tscn -- moves=sweep,ram,knee

## Приём → серии ударов; ram, ram_low (молот поперёк груди), leap, knee, walk и phase (переход во вторую
## фазу с музыкой) — свои постановки (_ram, _leap, _knee, _walk, _phase).
const MOVES := {
	"slam": [[Blacksmith.Blow.SLAM, Blacksmith.Blow.SLAM], [Blacksmith.Blow.SLAM_HELD]],
	"sweep": [[Blacksmith.Blow.SWEEP], [Blacksmith.Blow.SWEEP, Blacksmith.Blow.SWEEP, Blacksmith.Blow.SLAM_HELD]],
	"hands": [],
	"palm": [],
	"side": [],
	"ram": [],
	"ram_low": [],
	"leap": [],
	"knee": [],
	"walk": [],
	"phase": [],
}

var _smith: Blacksmith
var _player: Player
var _cam: Camera3D
## Камера едет за Кузнецом (таран).
var _follow := false
var _near := false


func _ready() -> void:
	GameState.saves_enabled = false
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("RoomManager").start_room = &"cursed_village"
	get_tree().root.add_child.call_deferred(main)
	await _wait(1.5)
	var rooms := main.get_node("RoomManager") as RoomManager
	var player := main.get_node("Player") as Player
	rooms.hud.popup.queue.clear()
	rooms.hud.popup.dismiss()
	player.hurtbox.invulnerable = true
	var smith := rooms.current_room.get_node("Objects/Blacksmith") as Blacksmith
	player.teleport(Vector3(smith.global_position.x - 5.0, smith.global_position.y + 0.1, 0.0))
	while not smith._engaged:
		await get_tree().physics_frame
	smith.chase_speed = 0.0
	# Сам не прыгает, не таранит и рук не зовёт — только то, что просит съёмка.
	for blow: Blacksmith.Blow in smith._cooldowns:
		smith._cooldowns[blow] = 999.0
	# В сторону от камня, на котором сидел: ноги видны.
	smith.global_position.x = 0.0
	player.teleport(Vector3(smith.global_position.x - 3.6, smith.global_position.y + 0.1, 0.0))
	rooms.hud.visible = false
	_film(smith)
	await _wait(1.5)
	print("SLAM START frame ", Engine.get_frames_drawn())
	_player = player
	_smith = smith
	if "phase2" in OS.get_cmdline_user_args():
		smith.phase = 2
		smith._ignite()
	for name: String in _wanted():
		print("SLAM MOVE ", name)
		if name.begins_with("ram"):
			await _ram(name == "ram_low")
		elif name == "leap":
			await _leap()
		elif name in ["hands", "palm", "side"]:
			await _hands({"hands": SpiritHand.Strike.UP, "palm": SpiritHand.Strike.PALM, "side": SpiritHand.Strike.SIDE}[name])
		elif name == "knee":
			await _knee()
		elif name == "walk":
			await _walk()
		elif name == "phase":
			await _phase()
		for move: Array in MOVES[name]:
			var chain: Array[Blacksmith.Blow] = []
			chain.assign(move)
			_places()
			await _wait(0.5)
			await _do(chain, -1.0)
	await _wait(0.3)
	get_tree().quit()


func _wanted() -> PackedStringArray:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("moves="):
			return arg.trim_prefix("moves=").split(",")
	return ["slam"]


## Каждая серия — с одного места: боковые теснят героя к краю арены, а там дверь в соседнюю комнату.
func _places() -> void:
	_cam.global_position.x = -0.8
	_cam.fov = 32.0
	_smith.global_position.x = 0.0
	_player.teleport(Vector3(-3.6, _smith.global_position.y + 0.1, 0.0))


func _do(chain: Array[Blacksmith.Blow], side: float) -> void:
	# Кузнец мог уже начать приём сам: второй раз поверх него — анимация обрывается и идёт заново.
	while _smith.state != Dummy.State.CHASE:
		await get_tree().physics_frame
	_smith._begin(chain, side)
	while _smith.state != Dummy.State.CHASE:
		await get_tree().physics_frame


## Сначала по герою, потом мимо (героя убрали с пути после удара ногой) — в туманную стену.
func _ram(low: bool) -> void:
	_follow = true
	# Сам пусть не разбегается, пока расставляем.
	_smith._cooldowns[Blacksmith.Blow.RAM] = 99.0
	var chain: Array[Blacksmith.Blow] = [Blacksmith.Blow.RAM]
	var y := _smith.global_position.y + 0.1
	_smith.global_position.x = 8.0
	_player.teleport(Vector3(1.5, y, 0.0))
	_player.hurtbox.invulnerable = false
	await _wait(0.6)
	_next_ram(low)
	await _do(chain, -1.0)
	_player.health.current = _player.health.max_health
	_player.hurtbox.invulnerable = true
	_smith.global_position.x = -1.0
	_player.teleport(Vector3(-7.5, y, 0.0))
	await _wait(0.8)
	_next_ram(low)
	_smith._begin(chain, -1.0)
	while not _smith._ram_stamped:
		await get_tree().physics_frame
	await _wait(0.25)
	_player.teleport(Vector3(3.0, y, 0.0))
	while _smith.state != Dummy.State.CHASE:
		await get_tree().physics_frame
	_follow = false


## Следующий таран — этого вида: прежний уже шёл дважды подряд.
func _next_ram(low: bool) -> void:
	_smith._ram_low = not low
	_smith._ram_same = 2


## Прыжок второй фазы: с 7,5 м на героя, перед камнем — ноги видны.
func _leap() -> void:
	_follow = true
	_smith.global_position.x = 1.5
	_player.teleport(Vector3(-6.0, _smith.global_position.y + 0.1, 0.0))
	await _wait(0.6)
	var chain: Array[Blacksmith.Blow] = [Blacksmith.Blow.LEAP]
	await _do(chain, -1.0)
	_follow = false


## Руки духа: снизу вверх (hands), ладонью сверху (palm) или взмахом вбок (side). Герой стоит дальше: видны оба.
func _hands(how: SpiritHand.Strike) -> void:
	_places()
	_cam.global_position.x = -2.4
	_cam.fov = 38.0
	_player.teleport(Vector3(-5.0, _smith.global_position.y + 0.1, 0.0))
	await _wait(0.5)
	_smith.hand_strike = how
	var chain: Array[Blacksmith.Blow] = [Blacksmith.Blow.HANDS]
	await _do(chain, -1.0)
	_smith.set_physics_process(false)
	await _wait(1.0)
	_smith.set_physics_process(true)


## Стойка сбита: отшатнулся и на колено.
func _knee() -> void:
	_places()
	await _wait(0.5)
	_smith._set_state(Dummy.State.OFF_BALANCE)
	while _smith.state != Dummy.State.CHASE:
		await get_tree().physics_frame


## Переход: удар, на колено, дух выходит и возвращается, молот горит — и дальше бой второй фазы.
func _phase() -> void:
	_places()
	_cam.fov = 44.0
	var chain: Array[Blacksmith.Blow] = [Blacksmith.Blow.SLAM]
	await _do(chain, -1.0)
	_smith._transition()
	while _smith._scene_running:
		await get_tree().physics_frame
	for i in 3:
		_smith.global_position.x = 0.0
		_player.teleport(Vector3(-3.6, _smith.global_position.y + 0.1, 0.0))
		chain.assign([Blacksmith.Blow.SLAM, Blacksmith.Blow.SWEEP])
		await _do(chain, -1.0)


## Крупно и светло: комната тёмная, а смотрим на руки и молот.
func _film(smith: Blacksmith) -> void:
	var at := smith.global_position + Vector3(-0.8, 1.9, 0.0)
	var cam := Camera3D.new()
	cam.fov = 32.0
	add_child(cam)
	cam.look_at_from_position(at + Vector3(0.0, 0.4, 11.5), at)
	cam.make_current()
	_cam = cam
	_near = "near" in OS.get_cmdline_user_args()
	if _near:
		# Своя оптика — без размытия дальнего плана комнаты.
		cam.attributes = CameraAttributesPractical.new()
	for x: float in [-4.0, 5.0]:
		var lamp := OmniLight3D.new()
		lamp.light_energy = 22.0 if _near else 7.0
		lamp.omni_range = 16.0
		cam.add_child(lamp)
		lamp.global_position = at + Vector3(x, 2.5, 5.0)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _process(_delta: float) -> void:
	if _smith == null:
		return
	# Неуязвимость герой сбрасывает сам каждый кадр; погибнет — комната перезагрузится посреди съёмки.
	_player.health.current = _player.health.max_health
	if _follow:
		_cam.global_position.x = _smith.global_position.x - 1.5
		_cam.fov = 46.0
	if _near:
		_cam.global_position = _smith.global_position + Vector3(0.0, 1.5, 6.5)
		_cam.rotation = Vector3(-0.06, 0.0, 0.0)
		_cam.fov = 32.0
	var model := _smith.model
	print("SLAM %d %s x=%.2f y=%.2f hx=%.2f t=%.2f clip=%s/%s/%.1f angle=%.2f roll=%.2f head=%.2f gap=%.3f right=%.2f left=%.2f" % [Engine.get_frames_drawn(),
		Dummy.State.keys()[_smith.state], _smith.global_position.x, _smith.global_position.y, _smith.hammer_head.global_position.x, _smith._state_time, "%.2f" % model.hero.anim.current_animation_position if model.clip_leads else "-", model.hero.anim.is_playing(), model.hero.anim.speed_scale,
		_smith.hammer.rotation.z, _smith.hammer.rotation.y, _smith.hammer_head.global_position.y - _smith.global_position.y,
		_smith.weapon_gap(), model.grip_at.y, model._clip_gap])


## Стоит, идёт на героя и сам бьёт; потом герой отошёл — снова идёт.
func _walk() -> void:
	_follow = true
	for blow: Blacksmith.Blow in _smith._cooldowns:
		_smith._cooldowns[blow] = 99.0
	_smith.global_position.x = 8.0
	_player.teleport(Vector3(-2.0, _smith.global_position.y + 0.1, 0.0))
	await _wait(2.0)
	_smith.chase_speed = 2.2
	while _smith.state == Dummy.State.CHASE:
		await get_tree().physics_frame
	while _smith.state != Dummy.State.CHASE:
		await get_tree().physics_frame
	_player.teleport(Vector3(_smith.global_position.x - 7.0, _smith.global_position.y + 0.1, 0.0))
	await _wait(2.2)
	_smith.chase_speed = 0.0
	await _wait(1.2)
	_follow = false
