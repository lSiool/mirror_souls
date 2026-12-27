class_name GrindSound
extends Node3D
## Звук точила (docs/SOUND_PLAN.md «Точило»): камень глухо катится, пока крутится; педаль скрипит раз за оборот, под ногой;
## сталь шуршит, пока клинок на камне, к острию — выше; сняли клинок — он коротко звенит. Слышно только рядом с кузницей.
## Ничего не решает сам: смотрит на Grindstone. Громкость — по расстоянию до героя, как у RoomSound.

const SILENT_DB := -80.0
const REACH := 13.0
const STONE_DB := -10.0
const STEEL_DB := -7.0
const PEDAL_DB := -14.0
const RING_DB := -16.0
## Обычная скорость колеса, рад/с.
const PACE := 4.6
## Клинок шуршал не меньше стольких секунд — тогда, снятый, он звенит.
const RUBBED := 0.4
## Столько секунд клинок не на камне — значит, сняли, а не качнули.
const OFF := 0.12

var stone: Grindstone
## Сколько раз звенел и скрипел (для тестов).
var rings := 0
var creaks := 0

var _roll: AudioStreamPlayer3D
var _steel: AudioStreamPlayer3D
var _once: AudioStreamPlayer3D
var _bell: AudioStreamPlayer3D
var _roll_level := 0.0
var _steel_level := 0.0
var _rubbed := 0.0
var _off := 0.0
var _round := 0


func _ready() -> void:
	RoomAmbience.ensure_bus()
	_roll = _player(&"grind_stone")
	_steel = _player(&"grind_steel")
	_once = _player()
	_bell = _player()
	_round = floori(stone.turn / TAU)


func _process(delta: float) -> void:
	var hero := get_tree().get_first_node_in_group(&"player") as Node3D
	var near := maxf(0.0, 1.0 - hero.global_position.distance_to(global_position) / REACH) if hero else 1.0
	var pace := clampf(stone.spin / PACE, 0.0, 1.3)
	_roll_level = move_toward(_roll_level, minf(pace, 1.0), delta * 4.0)
	var rubs := stone.touching and stone.spin > Grindstone.SPARK_SPIN * 0.5
	_steel_level = move_toward(_steel_level, minf(pace, 1.0) if rubs else 0.0, delta * (12.0 if rubs else 9.0))
	_loop(_roll, _roll_level * near, STONE_DB, 0.8 + 0.2 * pace)
	_loop(_steel, _steel_level * near, STEEL_DB, 0.93 + 0.2 * stone.touch_at)
	if floori(stone.turn / TAU + 0.15) != _round:
		_round = floori(stone.turn / TAU + 0.15)
		if stone.spin > 1.0:
			creaks += 1
			_play(_once, &"grind_pedal", PEDAL_DB, near, 0.06)
	if rubs:
		_rubbed += delta
		_off = 0.0
	elif not stone.touching or stone.blade == null:
		_off += delta
		if _off > OFF:
			if _rubbed > RUBBED:
				rings += 1
				_play(_bell, &"grind_ring", RING_DB, near, 0.03)
			_rubbed = 0.0


func _loop(player: AudioStreamPlayer3D, level: float, db: float, pitch: float) -> void:
	if level < 0.005:
		player.stop()
		return
	player.volume_db = db + linear_to_db(level)
	player.pitch_scale = pitch
	if not player.playing:
		player.play(randf() * player.stream.get_length())


func _play(player: AudioStreamPlayer3D, sound: StringName, db: float, near: float, jitter: float) -> void:
	if near <= 0.0:
		return
	player.stream = load(RoomAmbience.PATH % ("%s_%02d" % [sound, 1 + randi() % RoomAmbience.variants(sound)]))
	player.volume_db = db + linear_to_db(near)
	player.pitch_scale = randf_range(1.0 - jitter, 1.0 + jitter)
	player.play()


func _player(sound := &"") -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = RoomAmbience.BUS
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.attenuation_filter_cutoff_hz = 20500.0
	player.volume_db = SILENT_DB
	if sound != &"":
		var stream := load(RoomAmbience.PATH % sound) as AudioStreamOggVorbis
		stream.loop = true
		player.stream = stream
	add_child(player)
	return player
