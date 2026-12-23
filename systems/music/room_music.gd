class_name RoomMusic
extends Node
## Музыка комнат: у сцены своя тема (docs/SOUND_PLAN.md «Музыка комнат»). RoomManager после загрузки комнаты
## зовёт play_for(); тема та же — трек не прерывается, другая — старый затихает, новый вступает.
## Что где звучит — только в таблицах ниже. Новая тема — файл audio/music/<имя>.ogg и строка в таблице.
## Тема босса (GAME_DESIGN §6.6) вступает с Events.boss_engaged и обрывается, когда босс убит или ушёл.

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
## Темы боссов по EnemyData.id. В одном файле — появление, потом бой: fight — где начинается бой,
## loop — куда трек возвращается с конца (печатает tools/sound/music_loop.py); без появления fight — 0.
## Тем несколько — на каждой новой попытке следующая по кругу.
const BOSSES := {
	&"werewolf": [{"track": &"boss_werewolf", "fight": 11.865, "loop": 25.8179}],
	&"blacksmith": [
		{"track": &"boss_blacksmith_1", "fight": 0.0, "loop": 15.5617},
		{"track": &"boss_blacksmith_2", "fight": 0.0, "loop": 29.383},
	],
}
## Появление звучит на первых попытках, а с этой — через раз: иначе надоедает (автор, 2026-12-23).
const SKIP_OPENING_FROM := 3
const VOLUME_DB := -14.0
const SILENT_DB := -60.0
const FADE_OUT := 1.5
const FADE_IN := 2.0
## Огонь стих (§9.2): сначала тишина, потом впервые звучит тема деревни.
const AFTER_FIRE_PAUSE := 4.0
## Конец боя с боссом: музыка обрывается, слышна тишина.
const BOSS_CUT := 0.25

var track: StringName
var playing: bool:
	get:
		return _player != null and _player.playing

var _player: AudioStreamPlayer
var _tween: Tween
## Тема места, где герой (у босса звучит своя).
var _place: StringName
## Чья тема звучит сейчас (EnemyData.id); пусто — тема места или тишина.
var _boss: StringName


func _ready() -> void:
	Events.boss_engaged.connect(_on_boss_engaged)
	Events.boss_left.connect(_on_boss_over)
	Events.enemy_killed.connect(_on_boss_over)


static func track_for(room: Room) -> StringName:
	if room.is_burning():
		return BURNING
	return ROOMS.get(room.room_id, COMMON)


## Звучит ли появление босса на этой попытке: 1, 2 — да, 3 — нет, дальше через раз.
static func has_opening(attempt: int) -> bool:
	return attempt < SKIP_OPENING_FROM or (attempt - SKIP_OPENING_FROM) % 2 == 1


static func boss_theme(id: StringName, attempt: int) -> Dictionary:
	var themes: Array = BOSSES[id]
	return themes[(attempt - 1) % themes.size()]


func play_for(room: Room) -> void:
	var id := track_for(room)
	var pause := AFTER_FIRE_PAUSE if _place == BURNING and id == ROOMS[&"village_square"] else 0.0
	_place = id
	play(id, pause)


func play(id: StringName, pause := 0.0) -> void:
	if id == track or not ResourceLoader.exists(PATH % id):
		return
	_start(id, 0.0)
	_player.volume_db = SILENT_DB
	_tween = create_tween()
	if pause > 0.0:
		_tween.tween_interval(pause)
	_tween.tween_callback(_player.play)
	_tween.tween_property(_player, ^"volume_db", VOLUME_DB, FADE_IN).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)


func _on_boss_engaged(boss: Dummy) -> void:
	var id: StringName = boss.data.id if boss.data else &""
	if not BOSSES.has(id) or _boss == id:
		return
	var attempt: int = GameState.boss_tries.get(id, 0) + 1
	GameState.boss_tries[id] = attempt
	var theme := boss_theme(id, attempt)
	_start(theme.track, theme.loop)
	_boss = id
	_player.volume_db = VOLUME_DB
	_player.play(0.0 if has_opening(attempt) else theme.fight)


## Дальше тишина: тема места вернётся со следующей комнатой.
func _on_boss_over(boss: Dummy) -> void:
	var id: StringName = boss.data.id if boss.data else &""
	if id == &"" or id != _boss:
		return
	track = &""
	_boss = &""
	_fade_away(_player, BOSS_CUT)
	_player = null


## Прежний трек затихает, у нового — свой плеер (ещё не играет).
func _start(id: StringName, loop_from: float) -> void:
	track = id
	_boss = &""
	if _tween:
		_tween.kill()
	_fade_away(_player)
	var stream := load(PATH % id) as AudioStreamOggVorbis
	stream.loop = true
	stream.loop_offset = loop_from
	_player = AudioStreamPlayer.new()
	_player.stream = stream
	add_child(_player)


func _fade_away(old: AudioStreamPlayer, time := FADE_OUT) -> void:
	if old == null:
		return
	var fade := create_tween()
	fade.tween_property(old, ^"volume_db", SILENT_DB, time).set_ease(Tween.EASE_IN)
	fade.tween_callback(old.queue_free)
