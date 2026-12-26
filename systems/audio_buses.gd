class_name AudioBuses
## Шины звука (§8.12 «Настройки»): у каждой свой ползунок. Сами по себе ничего не меняют — все на 0 дБ,
## громкость игрока поверх ставит Settings. Шину фона с фильтром «за стеной» заводит RoomAmbience.

const MUSIC: StringName = &"Music"
## Бой и мир: удары, шаги, стекло, двери, ловушки.
const WORLD: StringName = &"World"
const VOICE: StringName = &"Voice"
const UI: StringName = &"Ui"


static func ensure() -> void:
	for bus: StringName in [MUSIC, WORLD, VOICE, UI]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	RoomAmbience.ensure_bus()


## Громкость шины 0…1; ноль — тишина.
static func set_level(bus: StringName, level: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(level, 0.0001)))
	AudioServer.set_bus_mute(index, level <= 0.0)


## Звуки, которые комната принесла сама и шину не назвала (гул зеркала), — к «Бою и миру».
static func adopt(room: Node) -> void:
	for type: String in ["AudioStreamPlayer3D", "AudioStreamPlayer"]:
		for player in room.find_children("*", type, true, false):
			if player.get("bus") == &"Master":
				player.set("bus", WORLD)
