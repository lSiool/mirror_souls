class_name RoomAmbience
extends Node
## Звуковой фон места (docs/SOUND_PLAN.md «Звуковые сцены»): основа — петли, которые звучат всегда, и редкие звуки
## по одному в случайный момент. RoomManager после загрузки комнаты зовёт play_for(); слой, который есть и в новой
## сцене, не прерывается. В доме фон приглушён стенами (шина Ambience). Звук из точки комнаты (костёр) — RoomSound.
## Файлы — audio/ambience/ (tools/sound/scene_bake.py), громкость слоёв он же и печатает.

const PATH := "res://audio/ambience/%s.ogg"
const BUS: StringName = &"Ambience"
## base: слой → дБ. rare: звук → дБ; у словаря — ещё флаг мира, без которого звук не звучит.
## gap — пауза между редкими звуками, с.
const SCENES := {
	&"fire": {"base": {&"fire_roar": -13.0, &"fire_timber": -13.0}, "rare": {&"collapse": -4.0}, "gap": Vector2(18.0, 35.0)},
	&"after": {"base": {&"wind": -13.0, &"embers": -18.0}, "rare": {&"gust": -7.0, &"creak": -9.0, &"howl": -10.0},
			"gap": Vector2(14.0, 32.0)},
	&"yard": {"base": {&"breeze": -20.0, &"crickets": -17.0},
			"rare": {&"owl": -11.0, &"dog": {"db": -12.0, "flag": &"village_stage_4"}}, "gap": Vector2(18.0, 40.0)},
	&"mirror": {"base": {&"mirror_wind": -10.0}, "rare": {&"glass": -18.0}, "gap": Vector2(20.0, 45.0)},
	&"mirror_back": {"base": {&"mirror_wind_back": -10.0}, "rare": {&"glass": -18.0}, "gap": Vector2(20.0, 45.0)},
}
const ROOMS := {
	&"village_hut": &"after",
	&"village_street": &"after",
	&"village_house": &"after",
	&"village_square": &"after",
	&"chapel_yard": &"yard",
	&"run_village": &"fire",
}
## Любая комната, пока она горит (Room.is_burning).
const BURNING: StringName = &"fire"
## Отражение: живого и обычного ветра там нет, порывы раскачивают стеклянные ноты. Каждый новый переход — следующий
## вариант по кругу; первый — основной (выбор автора, 2026-12-24).
const REFLECTIONS: Array[StringName] = [&"mirror", &"mirror_back"]
const INDOORS: Array[StringName] = [&"village_hut", &"village_house"]
const WALLS_HZ := 900.0
const OPEN_HZ := 20000.0
const SILENT_DB := -60.0
const FADE_IN := 2.5
const FADE_OUT := 1.5
const PITCH_JITTER := 0.04

var scene: StringName
## Слой → плеер петли.
var layers := {}
## Последний редкий звук (для тестов и отладки).
var last_rare: StringName

var _crossings := 0
var _rare_player: AudioStreamPlayer
var _wait := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	ensure_bus()
	_rare_player = AudioStreamPlayer.new()
	_rare_player.bus = BUS
	add_child(_rare_player)


## Шина фона с фильтром «за стеной».
static func ensure_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, BUS)
	var walls := AudioEffectLowPassFilter.new()
	walls.cutoff_hz = OPEN_HZ
	AudioServer.add_bus_effect(index, walls)


## Комната пересобралась или сменилась уже за зеркалом — вариант отражения тот же.
func scene_for(room: Room, reality: StringName) -> StringName:
	if reality != RoomManager.NORMAL:
		if scene in REFLECTIONS:
			return scene
		_crossings += 1
		return REFLECTIONS[(_crossings - 1) % REFLECTIONS.size()]
	return BURNING if room.is_burning() else ROOMS.get(room.room_id, &"")


func play_for(room: Room, reality: StringName) -> void:
	var walls := AudioServer.get_bus_effect(AudioServer.get_bus_index(BUS), 0) as AudioEffectLowPassFilter
	walls.cutoff_hz = WALLS_HZ if reality == RoomManager.NORMAL and room.room_id in INDOORS else OPEN_HZ
	play(scene_for(room, reality))


func play(id: StringName) -> void:
	if id == scene:
		return
	scene = id
	_rare_player.stop()
	var base: Dictionary = SCENES[id].base if id != &"" else {}
	for layer: StringName in layers.keys():
		if not base.has(layer):
			_fade_away(layers[layer])
			layers.erase(layer)
	for layer: StringName in base:
		if not layers.has(layer):
			layers[layer] = _start(layer, base[layer])
	if id != &"":
		_wait = _pause()


func _process(delta: float) -> void:
	if scene == &"":
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = _pause()
		_play_rare()


func _pause() -> float:
	var gap: Vector2 = SCENES[scene].gap
	return _rng.randf_range(gap.x, gap.y)


## Что сейчас может прозвучать: без флага мира — нельзя.
func rare_now() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in SCENES[scene].rare:
		var rule: Variant = SCENES[scene].rare[id]
		if rule is float or GameState.has_flag(rule.flag):
			out.append(id)
	return out


## Один и тот же звук дважды подряд не звучит, если есть другой.
func _play_rare() -> void:
	var ready := rare_now()
	if ready.size() > 1:
		ready.erase(last_rare)
	if ready.is_empty():
		return
	last_rare = ready[_rng.randi() % ready.size()]
	var rule: Variant = SCENES[scene].rare[last_rare]
	_rare_player.stream = load(PATH % ("%s_%02d" % [last_rare, 1 + _rng.randi() % variants(last_rare)]))
	_rare_player.volume_db = rule if rule is float else rule.db
	_rare_player.pitch_scale = _rng.randf_range(1.0 - PITCH_JITTER, 1.0 + PITCH_JITTER)
	_rare_player.play()


static func variants(id: StringName) -> int:
	var count := 0
	while ResourceLoader.exists(PATH % ("%s_%02d" % [id, count + 1])):
		count += 1
	return count


func _start(layer: StringName, db: float) -> AudioStreamPlayer:
	var stream := load(PATH % layer) as AudioStreamOggVorbis
	stream.loop = true
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = BUS
	player.volume_db = SILENT_DB
	add_child(player)
	player.play(_rng.randf() * stream.get_length())
	var fade := player.create_tween()
	fade.tween_property(player, ^"volume_db", db, FADE_IN).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	return player


func _fade_away(player: AudioStreamPlayer) -> void:
	var fade := player.create_tween()
	fade.tween_property(player, ^"volume_db", SILENT_DB, FADE_OUT).set_ease(Tween.EASE_IN)
	fade.tween_callback(player.queue_free)
