class_name RoomSound
extends Node3D
## Звук из точки комнаты (docs/SOUND_PLAN.md «Звуковые сцены»): костёр — петля, слышна вблизи; молот кузнеца — изредка.
## Громкость — по расстоянию до героя, а не до камеры (она в 15 м от него); от точки — только сторона, откуда звук.
## Файл — audio/ambience/<sound>.ogg, у редкого — <sound>_01.ogg, _02…

const SILENT_DB := -80.0

@export var sound: StringName
@export var volume_db := -10.0
## Дальше этого не слышно, м.
@export var reach := 16.0
## Пауза между повторами, с (от и до). Ноль — петля.
@export var every := Vector2.ZERO
## Ближе этого (м) не начинает звучать: молот не стучит, когда герой стоит рядом и видит, что кузнец не куёт.
@export var silent_within := 0.0

var player: AudioStreamPlayer3D
var _wait := 0.0


func _ready() -> void:
	RoomAmbience.ensure_bus()
	player = AudioStreamPlayer3D.new()
	player.bus = RoomAmbience.BUS
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	# Иначе Godot глушит верх по расстоянию до камеры, и треска костра не слышно.
	player.attenuation_filter_cutoff_hz = 20500.0
	player.volume_db = SILENT_DB
	add_child(player)
	if is_loop():
		var stream := load(RoomAmbience.PATH % sound) as AudioStreamOggVorbis
		stream.loop = true
		player.stream = stream
		player.play(randf() * stream.get_length())
	else:
		_wait = randf_range(every.x, every.y)


func is_loop() -> bool:
	return every == Vector2.ZERO


func _process(delta: float) -> void:
	var hero := get_tree().get_first_node_in_group(&"player") as Node3D
	var away := hero.global_position.distance_to(global_position) if hero else 0.0
	player.volume_db = maxf(SILENT_DB, volume_db + linear_to_db(maxf(0.0, 1.0 - away / reach)))
	if is_loop():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = randf_range(every.x, every.y)
	if away < silent_within:
		return
	player.stream = load(RoomAmbience.PATH % ("%s_%02d" % [sound, 1 + randi() % RoomAmbience.variants(sound)]))
	player.play()
