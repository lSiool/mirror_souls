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
	&"werewolf": [{"track": &"boss_werewolf", "fight": 15.68, "loop": 63.8549}],
	&"blacksmith": [
		{"track": &"boss_blacksmith_1", "fight": 0.0, "loop": 15.5617},
		{"track": &"boss_blacksmith_2", "fight": 0.0, "loop": 29.383},
	],
}
## Вторая фаза (§6.6) — свой трек: пока идёт сцена перехода, прежняя тема глохнет и уходит в тишину, новый вступает
## вместе с ударом, который сцену кончает. Нет строки — тема не меняется. Первый трек — с фразой хора — звучит, только
## когда игрок впервые дошёл до второй фазы, дальше остальные по очереди, начиная со случайного (автор, 2026-12-24).
const SECOND_PHASE := {
	&"blacksmith": [
		{"track": &"boss_blacksmith_phase2_1", "loop": 11.4242},
		{"track": &"boss_blacksmith_phase2_2", "loop": 22.384},
		{"track": &"boss_blacksmith_phase2_3", "loop": 16.0218},
	],
}
## Сколько раз доходили до второй фазы — в том же счётчике попыток, под своим ключом.
const SECOND_KEY := "%s_2"
## Глохнет: шина с фильтром, за сколько секунд и до скольких герц.
const VEIL: StringName = &"MusicVeil"
const VEIL_OPEN := 20000.0
const VEIL_HZ := 260.0
const VEIL_TIME := 1.2
const VEIL_FADE := 3.6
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
## Какой трек второй фазы звучал последним: 0 — ещё ни один из очереди.
var _second := 0
## Чья тема звучит сейчас (EnemyData.id); пусто — тема места или тишина.
var _boss: StringName


func _ready() -> void:
	Events.boss_engaged.connect(_on_boss_engaged)
	Events.boss_left.connect(_on_boss_over)
	Events.boss_phase_changing.connect(_on_phase_changing)
	Events.boss_phase_begun.connect(_on_phase_begun)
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


## Какой по счёту трек второй фазы звучит, когда до неё дошли в times-й раз; last — прошлый.
static func next_second(count: int, times: int, last: int) -> int:
	if times == 1 or count == 1:
		return 0
	return randi_range(1, count - 1) if last == 0 else last % (count - 1) + 1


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


## Музыку будто накрыло: сперва уходит верх, потом громкость.
func _on_phase_changing(boss: Dummy) -> void:
	var id: StringName = boss.data.id if boss.data else &""
	if id == &"" or id != _boss or not SECOND_PHASE.has(id):
		return
	var veil := _veil()
	veil.cutoff_hz = VEIL_OPEN
	_player.bus = VEIL
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(veil, ^"cutoff_hz", VEIL_HZ, VEIL_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	_tween.tween_property(_player, ^"volume_db", SILENT_DB, VEIL_FADE).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _on_phase_begun(boss: Dummy) -> void:
	var id: StringName = boss.data.id if boss.data else &""
	if id == &"" or id != _boss or not SECOND_PHASE.has(id):
		return
	var key := StringName(SECOND_KEY % id)
	var times: int = GameState.boss_tries.get(key, 0) + 1
	GameState.boss_tries[key] = times
	var themes: Array = SECOND_PHASE[id]
	_second = next_second(themes.size(), times, _second)
	var theme: Dictionary = themes[_second]
	_start(theme.track, theme.loop)
	_boss = id
	_player.volume_db = VOLUME_DB
	_player.play()


## Шина с фильтром для музыки, которая глохнет.
static func _veil() -> AudioEffectLowPassFilter:
	if AudioServer.get_bus_index(VEIL) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, VEIL)
		AudioServer.add_bus_effect(AudioServer.bus_count - 1, AudioEffectLowPassFilter.new())
	return AudioServer.get_bus_effect(AudioServer.get_bus_index(VEIL), 0) as AudioEffectLowPassFilter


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
