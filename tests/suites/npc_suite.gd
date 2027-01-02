extends "res://tests/suite_base.gd"
## Живые жители (NpcModel): облик вместо капсулы, разговор лицом к герою, занятия по местам, уход домой по игровому времени.


func _init() -> void:
	start_room = &"chapel_yard"
	time_limit = 180.0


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


## Дела на месте кончились: уходит на место index — сразу, не обходя остальные, — и доходит до него.
func moves_to(model: NpcModel, index: int) -> bool:
	model._talk = 0.0
	model._stay = 0.0
	model._acts_left = 0
	model._hold = 0.0
	if model._spot_index != index:
		model._spot_index = index - 1
	var left := 30.0
	while left > 0.0 and not (model.is_here() and model._spot_index == index):
		await frames(1)
		left -= 1.0 / 60.0
	return model.is_here() and model.position.distance_to(model.place(model.look.spots[index])) < 0.1


func lies(model: NpcModel, id: StringName) -> bool:
	return (model._tools[id] as Node3D).position.distance_to(model._rests[id].origin) < 0.001


func body() -> void:
	print("-- Кузнец: берёт инструмент, кладёт его для разговора, обходит свои места")
	man().model.set_process(false)             # ждёт своей очереди: за время кузнеца сам ушёл бы на другое место
	var smith := (room_node("Objects/Smith") as Npc).model
	check(smith != null and smith.is_here(), "у кузнеца живой облик")
	check(smith._acts.values().all(func(a: Dictionary) -> bool: return not a.is_empty()), "все клипы на месте")
	smith._rest()                              # пока ждали, он уже успел взяться за дело
	smith.hands = NpcModel.Hands.EMPTY
	smith._hold = 0.0
	var left := 8.0
	while smith.hands != NpcModel.Hands.FULL and left > 0.0:
		await frames(1)
		left -= 1.0 / 60.0
	check(not lies(smith, &"Hammer"), "взял молот")
	smith.talk(man(), 1.0)
	await seconds(2.5)
	check(lies(smith, &"Hammer"), "заговорили — положил молот на наковальню")
	for index in [1, 2, 3]:
		check(await moves_to(smith, index), "дошёл до места %d и занялся делом" % index)
	check(lies(smith, &"Hammer") and lies(smith, &"HelmetHammer") and lies(smith, &"BenchHammer"), "чужого инструмента с собой не носит")
	smith.set_process(false)

	print("-- Стекольщик: разговор за столом и у прилавка")
	man().model.set_process(true)
	var data: Dictionary = NpcModel.LOOKS[&"glassblower"]
	var model := man().model
	GameState.play_seconds = 0.0
	check(model != null and model._acts.values().all(func(a: Dictionary) -> bool: return not a.is_empty()), "живой облик, все клипы на месте")
	await put(man().global_position + Vector3(-0.9, 0.1, 0.0))
	await tap("interact")
	await seconds(1.0)
	check(model.anim.current_animation == data.spots[0].talk, "говорит за столом")
	await hear()
	check(await moves_to(model, 1), "перешёл к прилавку")
	await put(Vector3(man().reach_point().x + 0.5, 0.1, 0.0))
	await frames(3)
	await tap("interact")
	await seconds(1.0)
	check(model.anim.current_animation == data.spots[1].talk, "говорить с ним можно и у прилавка")

	print("-- Уходит к себе и возвращается")
	GameState.play_seconds = data.first
	await seconds(1.0)
	check(model.is_here(), "посреди разговора не уходит")
	await hear()
	check(await until(NpcModel.State.HOME, 40.0), "поговорили — ушёл домой")
	await frames(2)
	check(not model.visible and not man().enabled, "дома: его не видно, и говорить не с кем")
	check((room_node("Objects/GlassCounter") as Npc).enabled, "прилавок торгует и без него")
	await manager().travel(&"cemetery_gate", ^"Spawns/FromChapel")
	await manager().travel(&"chapel_yard", ^"Spawns/FromForest")
	await frames(3)
	check(man().model.state == NpcModel.State.HOME and not man().model.visible, "вышли и вернулись — он всё ещё дома")
	GameState.play_seconds = data.first + data.away
	check(await until(NpcModel.State.HERE, 35.0), "через 15 минут вернулся на место")
	await frames(2)
	check(man().enabled and man().model.visible, "с ним снова можно говорить")

	print("-- Зеркало правды")
	var mirror := get_tree().get_first_node_in_group(TruthMirror.GROUP) as TruthMirror
	check(mirror != null and not mirror._stir, "пока к нему не подошли — обычное зеркало")
	check(await moves_to(man().model, 2) and mirror._stir != null, "стекольщик подошёл — зеркало откликнулось")
