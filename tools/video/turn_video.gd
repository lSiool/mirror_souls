extends "res://tools/video/bow_video.gd"
## Видео разворота: герой с разной скоростью (BodyTurn.hero_time) и враги, вокруг которых он переходит.
##
##   "/c/Program Files/Godot/Godot.exe" --path . --write-movie out.avi --fixed-fps 60 res://tools/video/turn_video.tscn -- room=room_001 at=-9,0.1 act=hero [times=0,0.1,0.15,0.2]
##   … act=foe foes=bandit_knife,bandit_heavy — враг догоняет героя, герой оказывается у него за спиной; hits — и бьёт.

var _watched: Node3D
var _home := Vector3.ZERO
var _hits := false


func _play(args: Dictionary) -> void:
	_home = _player.global_position
	_hits = "hits" in args
	if args.get("act") == "foe":
		for id: String in String(args.get("foes", "bandit_knife")).split(","):
			await _foe(id)
		return
	var home := _player.global_position
	for time: String in String(args.get("times", "0,0.1,0.15,0.2")).split(","):
		BodyTurn.hero_time = float(time)
		_player.teleport(home)
		await _hero("сейчас: сразу" if float(time) < 0.01 else "%s с" % time.replace(".", ","))


func _hero(title: String) -> void:
	await _act(title, "", 0.6)
	for key: String in ["move_left", "move_right"]:
		await _act("%s: на месте" % title, key, 0.06)
		await _wait(0.7)
	for key: String in ["move_left", "move_right", "move_left", "move_right"]:
		await _act("%s: на бегу" % title, key, 0.4)
	await _wait(0.4)
	for key: String in ["move_left", "move_right"]:
		Input.action_press(key)
		await _wait(0.05)
		await _act("%s: повернулся и ударил" % title, "attack", 0.08)
		Input.action_release(key)
		await _wait(0.9)


func _foe(id: String) -> void:
	var foe := (load("res://actors/enemies/%s.tscn" % id) as PackedScene).instantiate() as Dummy
	foe.dormant = false
	if not _hits:
		foe.attack_range = 0.2      # не бьёт: виден сам разворот
	add_child(foe)
	var smith := foe as Blacksmith
	if smith:
		smith._engaged = true
		for blow: Blacksmith.Blow in smith._cooldowns if not _hits else {}:
			smith._cooldowns[blow] = 1000.0
	foe.global_position = _home
	_player.teleport(_home - Vector3(2.8, 0.0, 0.0))
	_watched = foe
	_player.health.max_health = 100000.0
	_player.health.current = 100000.0
	for i in 6:
		_keys.text = "%s: разворот %.2f с" % [id, foe.turn_time]
		var side := signf(_player.global_position.x - foe.global_position.x)
		_player.teleport(Vector3(foe.global_position.x - side * (4.0 if smith else 2.8), 0.1, 0.0))
		_player.health.current = _player.health.max_health
		await _wait((3.2 if _hits else 2.0) if smith else 0.75)
	foe.queue_free()
	_watched = null


func _process(delta: float) -> void:
	super(delta)
	if _cam and is_instance_valid(_watched):
		_cam.global_position = _watched.global_position + (Vector3(0.0, 1.5, 8.0) if _watched is Blacksmith else Vector3(0.0, 0.95, 5.2))
