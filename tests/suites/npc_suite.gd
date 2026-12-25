extends "res://tests/suite_base.gd"
## Живые жители (NpcModel): облик вместо капсулы, разговор лицом к герою, уход домой по игровому времени.


func _init() -> void:
	start_room = &"chapel_yard"
	time_limit = 120.0


func manager() -> RoomManager:
	return main.get_node("RoomManager") as RoomManager


func man() -> Npc:
	return room_node("Objects/Glassblower") as Npc


func until(state: NpcModel.State, limit := 15.0) -> bool:
	var left := limit
	while man().model.state != state and left > 0.0:
		await frames(1)
		left -= 1.0 / 60.0
	return man().model.state == state


func body() -> void:
	print("-- Стекольщик во дворе")
	var data: Dictionary = NpcModel.LOOKS[&"glassblower"]
	GameState.play_seconds = 0.0
	check(man().model != null, "у стекольщика живой облик, а не капсула")
	check(man().model.anim.is_playing(), "стоит и дышит, а не застыл")
	await put(man().global_position + Vector3(-0.9, 0.1, 0.0))
	var before := man().model.rotation.y
	await tap("interact")
	await seconds(1.0)
	check(man().model.anim.current_animation == data.talk, "говорит — руки двигаются")
	check(man().model.rotation.y < before - 0.2, "и поворачивается к герою")

	print("-- Уходит к себе")
	GameState.play_seconds = data.first
	await seconds(1.0)
	check(man().model.is_here(), "посреди разговора не уходит")
	check(await until(NpcModel.State.RISING), "поговорили — встаёт с табурета")
	check(await until(NpcModel.State.LEAVING), "и идёт к двери")
	check(await until(NpcModel.State.HOME), "дошёл")
	await frames(2)
	check(not man().model.visible and not man().enabled, "дома: его не видно, и говорить не с кем")
	check(man().model.home_light.visible, "в окне свет")
	check((room_node("Objects/GlassCounter") as Npc).enabled, "прилавок торгует и без него")
	await manager().travel(&"cemetery_gate", ^"Spawns/FromChapel")
	await manager().travel(&"chapel_yard", ^"Spawns/FromForest")
	await frames(3)
	check(man().model.state == NpcModel.State.HOME and not man().model.visible, "вышли и вернулись — он всё ещё дома")

	print("-- Возвращается")
	GameState.play_seconds = data.first + data.away
	check(await until(NpcModel.State.RETURNING), "через 15 минут вышел")
	check(man().model.visible and not man().model.home_light.visible, "свет в окне погас")
	check(await until(NpcModel.State.SITTING), "дошёл до табурета")
	check(await until(NpcModel.State.HERE), "и сел на место")
	await frames(2)
	check(man().enabled and absf(man().model.position.x) < 0.1, "с ним снова можно говорить")
