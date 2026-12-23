class_name RoomMusic
extends Node
## Музыка комнат: у сцены своя тема (docs/SOUND_PLAN.md «Музыка комнат»). RoomManager после загрузки комнаты
## зовёт play_for(); тема та же — трек не прерывается, другая — старый затихает, новый вступает.
## Что где звучит — только в таблицах ниже. Новая тема — файл audio/music/<имя>.ogg и строка в таблице.

const PATH := "res://audio/music/%s.ogg"
## Пока у области нет своей темы.
const COMMON: StringName = &"room_music"
## Горящая деревня: страх, набат. Любая комната, пока она горит (Room.is_burning).
const BURNING: StringName = &"village_fire"
const ROOMS := {
	&"village_hut": &"village",
	&"village_street": &"village",
	&"village_house": &"village",
	&"village_square": &"village",
	&"chapel_yard": &"village",
	&"chapel": &"village",
	&"run_village": &"village_run",
}
const VOLUME_DB := -14.0
const SILENT_DB := -60.0
const FADE_OUT := 1.5
const FADE_IN := 2.0
## Огонь стих (§9.2): сначала тишина, потом впервые звучит тема деревни.
const AFTER_FIRE_PAUSE := 4.0

var track: StringName
var playing: bool:
	get:
		return _player != null and _player.playing

var _player: AudioStreamPlayer
var _tween: Tween


static func track_for(room: Room) -> StringName:
	if room.is_burning():
		return BURNING
	return ROOMS.get(room.room_id, COMMON)


func play_for(room: Room) -> void:
	play(track_for(room))


func play(id: StringName) -> void:
	if id == track or not ResourceLoader.exists(PATH % id):
		return
	var pause := AFTER_FIRE_PAUSE if track == BURNING and id == ROOMS[&"village_square"] else 0.0
	track = id
	if _tween:
		_tween.kill()
	_fade_away(_player)
	var stream := load(PATH % id) as AudioStreamOggVorbis
	stream.loop = true
	_player = AudioStreamPlayer.new()
	_player.stream = stream
	_player.volume_db = SILENT_DB
	add_child(_player)
	_tween = create_tween()
	if pause > 0.0:
		_tween.tween_interval(pause)
	_tween.tween_callback(_player.play)
	_tween.tween_property(_player, ^"volume_db", VOLUME_DB, FADE_IN).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)


func _fade_away(old: AudioStreamPlayer) -> void:
	if old == null:
		return
	var fade := create_tween()
	fade.tween_property(old, ^"volume_db", SILENT_DB, FADE_OUT).set_ease(Tween.EASE_IN)
	fade.tween_callback(old.queue_free)
