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


func until_act(model: NpcModel) -> void:
	var left := 5.0
	while model.act == &"" and left > 0.0:
		await frames(1)
		left -= 1.0 / 60.0


## Взял инструмент и занялся делом.
func until_works(model: NpcModel) -> void:
	var left := 8.0
	while model.hands != NpcModel.Hands.FULL and left > 0.0:
		await frames(1)
		left -= 1.0 / 60.0
	await frames(2)


## Дела кончились: кладёт инструмент и уходит с места.
func until_leaves(model: NpcModel) -> void:
	model._acts_left = 0
	model._hold = 0.0
	var left := 8.0
	while model.is_here() and left > 0.0:
		await frames(1)
		left -= 1.0 / 60.0


func lies(model: NpcModel, id: StringName) -> bool:
	return (model._tools[id] as Node3D).position.distance_to(model._rests[id].origin) < 0.001


func body() -> void:
	print("-- Кузнец у наковальни")
	man().model.set_process(false)             # ждёт своей очереди: за время кузнеца сам ушёл бы на другое место
	var smith := (room_node("Objects/Smith") as Npc).model
	check(smith != null and smith.is_here(), "у кузнеца живой облик")
	var anvil := (room_node("Decor/Anvil") as Node3D).global_position
	check(absf(smith.global_position.x - anvil.x) < 0.2 and smith.global_position.z < anvil.z - 0.5, "стоит за наковальней")
	check(smith._acts.values().all(func(a: Dictionary) -> bool: return not a.is_empty()), "клипы ковки на месте")
	smith._rest()                              # пока ждали, он уже успел взяться за дело
	smith.hands = NpcModel.Hands.EMPTY
	smith._hold = 0.0
	await seconds(0.5)
	check(smith.act == &"forge_take" and lies(smith, &"Hammer") and lies(smith, &"Tongs"), "тянется к молоту и клещам — они лежат")
	var hammer: Node3D = smith._tools[&"Hammer"]
	var leap := 0.0
	var was := hammer.position
	while smith.hands == NpcModel.Hands.TAKING:
		await frames(1)
		leap = maxf(leap, hammer.position.distance_to(was))
		was = hammer.position
	check(leap < 0.06 and not lies(smith, &"Hammer"), "взял молот — тот не прыгнул в руку (шаг %.1f см)" % (leap * 100.0))
	check(smith.act == &"forge_hammer", "куёт")
	await seconds(0.6)
	var palm := smith.anim.get_parent().find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var spreading := [false, AABB()]
	var measure := func() -> void:                 # как молот лежит в кисти — в тот миг, когда скелет готов к кадру
		var hand := (palm.global_transform * palm.get_bone_global_pose(palm.find_bone("RightHand"))).orthonormalized()
		var head := hand.affine_inverse() * (hammer.global_transform * Vector3(0.0, 0.3, 0.0))
		spreading[1] = (spreading[1] as AABB).expand(head) if spreading[0] else AABB(head, Vector3.ZERO)
		spreading[0] = true
	palm.skeleton_updated.connect(measure)
	await seconds(3.0)
	smith._acts_left = 1
	smith._hold = 0.0
	await seconds(1.0)
	check(smith.act in smith.spot.acts, "дела идут подряд, без передышки")
	palm.skeleton_updated.disconnect(measure)
	var play: float = (spreading[1] as AABB).size.length()
	print("   молот в кисти гуляет, см: %.2f" % (play * 100.0))
	check(play < 0.005, "молот жёстко в правой кисти: и в ударе, и на стыке клипов")
	smith.talk(man(), 1.0)
	check(smith.hands == NpcModel.Hands.PUTTING, "заговорили — кладёт молот, а не роняет")
	await seconds(2.0)
	check(smith.act == &"" and lies(smith, &"Hammer"), "говорит — молот лежит на наковальне")
	smith._talk = 0.0
	smith._stay = 0.0
	await until_leaves(smith)
	check(smith.state != NpcModel.State.HERE and smith.spot.has("side"), "отковал — идёт к чурбаку со шлемом")
	var left := 15.0
	while not smith.is_here() and left > 0.0:
		await frames(1)
		left -= 1.0 / 60.0
	check(smith.is_here() and smith.position.distance_to(smith.place(smith.spot)) < 0.1, "дошёл и сел")
	var helmet: Node3D = smith._tools[&"Helmet"]
	var stood := helmet.position
	await until_works(smith)
	check(smith.act == &"helmet_fix", "правит шлем")
	await seconds(0.7)
	check(helmet.position.distance_to(stood) < 0.02, "взялся за шлем — шлем не прыгнул")
	check(smith._held[&"HelmetHammer"] == 1.0 and lies(smith, &"Hammer"), "бьёт вторым молотом, первый — на наковальне")
	await until_leaves(smith)
	check(lies(smith, &"HelmetHammer") and lies(smith, &"BenchHammer"), "уходит с пустыми руками")
	left = 20.0
	while not smith.is_here() and left > 0.0:
		await frames(1)
		left -= 1.0 / 60.0
	check(smith.is_here() and smith.position.distance_to(smith.place(smith.look.spots[2])) < 0.1, "от чурбака идёт за верстак и садится")
	helmet = smith._tools[&"BenchHelmet"]
	stood = helmet.position
	await until_works(smith)
	await seconds(0.7)
	check(smith.act == &"helmet_look" and helmet.position.distance_to(stood) < 0.01, "осматривает шлем на верстаке")
	smith.anim.seek(60.0 / 24.0)
	await frames(3)
	check(helmet.position.y > stood.y + 0.1, "поднимает его к глазам")
	await until_leaves(smith)
	check(lies(smith, &"HelmetHammer") and lies(smith, &"BenchHammer"), "уходит с пустыми руками")
	left = 20.0
	while not smith.is_here() and left > 0.0:
		await frames(1)
		left -= 1.0 / 60.0
	check(smith.is_here() and smith.position.distance_to(smith.place(smith.look.spots[3])) < 0.1, "от верстака идёт к точилу и садится")
	var stone := room_node("Decor/Grindstone") as Grindstone
	var sword: Node3D = smith._tools[&"Sword"]
	smith._hold = 0.0
	await until_works(smith)
	var foot_bone := smith._skeleton.find_bone(&"RightFoot")
	for clip: StringName in [&"sword_grind", &"sword_check"]:
		smith._acts_left = 1
		smith._next_act = smith.spot.acts.find(clip)
		smith._hold = 0.0
		await frames(2)
		check(smith.act == clip, "точит меч: %s" % clip)
		await seconds(0.7)
		var from := stone.turn
		var gaps: Array[float] = []
		var stray := false
		var near := INF
		var far := 0.0
		var lit := 0
		for i in 60:
			await frames(3)
			var pedal := stone._treadle.global_position + stone._treadle.global_basis.x.normalized() * stone._arm * 0.5
			gaps.append((smith._skeleton.global_transform * smith._skeleton.get_bone_global_pose(foot_bone)).origin.distance_to(pedal))
			var blade := sword.global_position.distance_to(stone._wheel.global_position)
			near = minf(near, blade)
			far = maxf(far, blade)
			lit += int(stone.sparks.lit)
			stray = stray or (stone.sparks.lit and not stone.touching)
		check(stone.turn > from + 6.0, "камень крутится, пока он точит")
		check(gaps.max() - gaps.min() < 0.05, "нога ходит вместе с педалью (расхождение %.1f см)" % ((gaps.max() - gaps.min()) * 100.0))
		check(near < 0.4 and far > near + 0.05, "меч то на камне, то у глаз")
		check(lit > 10 and lit < 60 and not stray, "искры только в касании (%d из 60 замеров)" % lit)
	smith.talk(man(), 0.5)
	await seconds(2.2)
	check(smith.anim.current_animation == &"Grind_Idle" and lies(smith, &"Sword"), "положил меч на точило")
	check(absf(stone.turn - roundf(stone.turn / TAU) * TAU) < 0.05, "и камень встал педалью вниз")
	check(not stone.sparks.lit and stone.sound.rings > 0 and stone.sound.creaks > 0, "искры погасли; снятый клинок звенел, педаль скрипела")
	smith._talk = 0.0
	smith.set_process(false)
	var worst := 0.0
	var low := INF
	var high := -INF
	for i in 24:                               # полный оборот: тяга не отрывается от педали, педаль качается, а не крутится
		stone.turn = TAU * i / 24.0
		var foot := stone._rod.position - stone._rod.basis.y * stone._rod_length
		var end := stone._treadle.position + stone._treadle.basis.x * stone._arm
		worst = maxf(worst, Vector2(foot.x - end.x, foot.y - end.y).length())
		low = minf(low, stone._treadle.rotation.z)
		high = maxf(high, stone._treadle.rotation.z)
	stone.turn = 0.0
	check(worst < 0.002 and high - low > 0.2 and high - low < 0.8, "точило крутится, педаль ходит вместе с ним")

	print("-- Стекольщик во дворе")
	man().model.set_process(true)
	var data: Dictionary = NpcModel.LOOKS[&"glassblower"]
	GameState.play_seconds = 0.0
	check(man().model != null, "у стекольщика живой облик, а не капсула")
	check(man().model.anim.is_playing(), "стоит и дышит, а не застыл")
	await put(man().global_position + Vector3(-0.9, 0.1, 0.0))
	var before := man().model.rotation.y
	await tap("interact")
	await seconds(1.0)
	check(man().model.anim.current_animation == data.spots[0].talk, "говорит — руки двигаются")
	check(man().model.rotation.y < before - 0.2, "и поворачивается к герою")
	await hear()

	print("-- Занят делом")
	var model := man().model
	check(model._acts.values().all(func(a: Dictionary) -> bool: return not a.is_empty()), "все свои клипы на месте")
	var flask: Node3D = model._tools[&"Flask"]
	var on_counter := flask.position
	model._talk = 0.0
	model._stay = 0.0
	model._acts_left = 1
	model._hold = 0.0
	model.act = &""
	await frames(2)
	check(model.act in data.spots[0].acts, "за столом лепит фигурку")
	await seconds(1.0)
	check(model._held[&"Rod"] == 1.0 and flask.position.is_equal_approx(on_counter), "прут с фигуркой в руке, склянка на прилавке")
	model._acts_left = 0
	model._hold = 0.0
	check(await until(NpcModel.State.RETURNING), "доделал — встаёт и идёт на другое место")
	check(await until(NpcModel.State.HERE, 20.0), "дошёл до прилавка")
	check(model.position.distance_to(model.place(data.spots[1])) < 0.1, "и стоит за ним")
	await until_act(model)
	await seconds(1.0)
	check(model.act in data.spots[1].acts and model._rag.visible, "протирает склянку тряпкой")
	check(flask.position.distance_to(on_counter) > 0.1, "склянка у него в руках")
	await put(Vector3(man().reach_point().x + 0.5, 0.1, 0.0))
	await frames(3)
	await tap("interact")
	await seconds(1.0)
	check(model.anim.current_animation == data.spots[1].talk, "говорить с ним можно и у прилавка")
	check(flask.position.is_equal_approx(on_counter) and not model._rag.visible, "на время разговора склянку поставил")

	print("-- Уходит к себе")
	GameState.play_seconds = data.first
	await seconds(1.0)
	check(man().model.is_here(), "посреди разговора не уходит")
	await hear()
	check(await until(NpcModel.State.LEAVING, 25.0), "поговорили — идёт к двери")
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
	check(await until(NpcModel.State.HERE, 20.0), "дошёл до табурета и сел")
	await frames(2)
	check(man().enabled and man().model.position.distance_to(man().model.place(man().model.spot)) < 0.1, "с ним снова можно говорить")

	print("-- Зеркало правды")
	var mirror := get_tree().get_first_node_in_group(TruthMirror.GROUP) as TruthMirror
	check(mirror != null and mirror._glass != null, "складень стоит в мастерской")
	check(not mirror._stir, "пока к нему не подошли — обычное зеркало")
	model = man().model
	model._take_spot(2)
	model._get_up(true)
	check(await until(NpcModel.State.RETURNING) and await until(NpcModel.State.HERE, 20.0), "стекольщик подошёл к зеркалу")
	check(mirror._stir != null and mirror._stir.is_running(), "зеркало откликнулось")
	await seconds(TruthMirror.DELAY.y + 2.2)
	check(mirror._material.get_shader_parameter("beyond") > 0.0, "за стеклом мгла")
	await seconds(5.0)
	check(is_zero_approx(mirror._material.get_shader_parameter("beyond")), "и снова обычное зеркало")
