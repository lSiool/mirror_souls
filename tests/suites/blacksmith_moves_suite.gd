extends "res://tests/suite_base.gd"
## Боковой удар, таран и прыжок Кузнеца (§6.3): боковой идёт перед ним и не сверху; таран предупреждает замахом, сбивает стоящего,
## перекат сквозь него спасает, а стена арены оглушает. С клипами video2rig (их нет в git) и без них.

var smith: Blacksmith
## Вид тарана, который сейчас проверяем.
var _low := false
## Насколько клип отставал от удара, худшее (с клипа).
var _drift := 0.0


func _init() -> void:
	start_room = &"cursed_village"
	time_limit = 180.0


func body() -> void:
	player.hurtbox.invulnerable = true
	smith = room_node("Objects/Blacksmith") as Blacksmith
	await put(Vector3(smith.global_position.x - 5.0, 0.1, 0.0), 1.0)
	for i in 600:
		if smith._engaged:
			break
		await get_tree().physics_frame
	check(smith._engaged, "Кузнец встал")
	await between()
	smith.chase_speed = 0.0
	await sweeps()
	picks()
	await ram(false)
	await ram(true)
	await leap()
	await hands(SpiritHand.Strike.UP, false)
	await hands(SpiritHand.Strike.PALM, false)
	await hands(SpiritHand.Strike.UP, true)
	await hands(SpiritHand.Strike.PALM, true)
	await hands(SpiritHand.Strike.SIDE, false)
	await hands(SpiritHand.Strike.SIDE, true)
	await slam_sound()
	check(_drift < 0.35, "клипы идут вместе с ударами (отставание до %.2f с)" % _drift)


## Кадр клипа против времени удара; первые мгновения после смены клипа не в счёт.
func watch() -> void:
	var at := smith.clip_at()
	if at >= 0.0 and smith._state_time > 0.1:
		_drift = maxf(_drift, absf(smith.model._clip_gone(at)))


## Между ударами: стоит и идёт с молотом перед собой, а не волочит его за спиной; опорная стопа не скользит.
func between() -> void:
	print("== Стойка и шаг")
	if not smith.model.own_clips.has(EnemyModel.SMITH_WALK):
		print("   клипов нет — прежняя поза")
		return
	for blow: Blacksmith.Blow in smith._cooldowns:
		smith._cooldowns[blow] = 99.0
	for i in 300:
		if smith.state == Dummy.State.CHASE:
			break
		await get_tree().physics_frame
	smith.chase_speed = 0.0
	smith.global_position.x = 9.0
	await put(Vector3(-4.0, 0.1, 0.0), 1.0)
	await seconds(1.0)
	check(smith.clip_name() == EnemyModel.SMITH_GUARD, "стоит — стойка с молотом (%s)" % smith.clip_name())
	smith.chase_speed = 2.2
	await seconds(0.8)
	check(smith.clip_name() == EnemyModel.SMITH_WALK, "идёт — шаг с молотом (%s)" % smith.clip_name())
	var skeleton := smith.model.hero.skeleton
	var toes: Array[int] = [skeleton.find_bone("LeftToes"), skeleton.find_bone("RightToes")]
	var stand := -1
	var from := 0.0
	var frames_down := 0
	var slides: Array[float] = []
	var behind := 9.0
	var low := 9.0
	var gap := 0.0
	var start := smith.global_position.x
	Sfx.history.clear()
	var steps := 0
	var above := 0.0
	for i in 130:
		await get_tree().physics_frame
		watch()
		gap = maxf(gap, smith.weapon_gap())
		var head := smith.hammer_head.global_position - smith.global_position
		behind = minf(behind, head.x * smith.facing)
		low = minf(low, head.y)
		var feet: Array[Vector3] = []
		for bone in toes:
			feet.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin)
		if Sfx.history.count(&"smith_step") > steps:
			steps += 1
			var front := 0 if (feet[0].x - feet[1].x) * smith.facing > 0.0 else 1
			above = maxf(above, feet[front].y - feet[1 - front].y)
		# Опорная — та, что ниже. Сколько уехала, пока стояла, кроме кадров смены ног.
		var down := 0 if feet[0].y < feet[1].y else 1
		frames_down = frames_down + 1 if down == stand else 0
		stand = down
		if frames_down == 4:
			from = feet[down].x
		elif frames_down == 24:
			slides.append(absf(feet[down].x - from))
	var walked := absf(smith.global_position.x - start)
	check(walked > 3.0, "прошёл %.1f м" % walked)
	check(behind > 0.0 and low > 1.0, "молот впереди и поднят (вперёд от %.2f м, над полом от %.2f м)" % [behind, low])
	check(slides.size() >= 2 and slides.max() < 0.15, "опорная стопа стоит (за треть секунды тело прошло 0.73 м, стопы: %s)" % [slides.map(func(x: float) -> String: return "%.2f" % x)])
	check(gap < 0.15, "молот в руках (разрыв до %.2f м)" % gap)
	check(steps >= 3 and steps <= 5 and above < 0.12, "шаги слышны, когда стопа легла (%d, над полом до %.2f м)" % [steps, above])
	for blow: Blacksmith.Blow in smith._cooldowns:
		smith._cooldowns[blow] = 2.0


## Начать серию и подождать.
func strike(blows: Array, wait: float) -> void:
	for i in 600:
		if smith.state == Dummy.State.CHASE:
			break
		await get_tree().physics_frame
	# Середина арены: у края герой встал бы за дверью и комната сменилась.
	smith.global_position.x = 4.0
	await put(Vector3(0.5, 0.1, 0.0), 1.0)
	var chain: Array[Blacksmith.Blow] = []
	chain.assign(blows)
	smith._begin(chain, -1.0)
	await seconds(wait)


func sweeps() -> void:
	print("== Два боковых подряд")
	Sfx.history.clear()
	await strike([Blacksmith.Blow.SWEEP, Blacksmith.Blow.SWEEP], 0.0)
	var front := 0
	var ahead := -9.0
	var highest := 0.0
	# Навершие впереди: насколько низко прошло — достаёт ли героя.
	var lowest := 9.0
	var gap := 0.0
	var twist := 0.0
	var skeleton := smith.model.hero.skeleton
	var start := smith.global_position.x
	var reach := 0.0
	var last := smith.state
	for i in 600:
		await get_tree().physics_frame
		player.health.current = player.health.max_health
		gap = maxf(gap, smith.weapon_gap())
		watch()
		if smith.state == Dummy.State.ATTACK:
			var head := smith.hammer_head.global_position - smith.global_position
			ahead = maxf(ahead, head.x * smith.facing)
			highest = maxf(highest, head.y)
			if head.x * smith.facing > 1.2:
				lowest = minf(lowest, head.y)
		if smith.clip_name() == EnemyModel.SMITH_SWEEP:
			twist = maxf(twist, _twist(skeleton))
			reach = maxf(reach, (smith.global_position.x - start) * smith.facing)
		if last == Dummy.State.ATTACK and smith.state != last:
			front += int(ahead > 1.2)
			ahead = -9.0
		if last == Dummy.State.RECOVER and smith.state == Dummy.State.CHASE:
			break
		last = smith.state
	check(Sfx.history.count(&"smith_sweep") == 2 and not Sfx.history.has(&"sword_swing") and Sfx.variants(&"smith_sweep") >= 2, "оба раза слышен воздух от молота, а не взмах меча")
	check(front == 2, "оба раза навершие проходит перед ним (%d)" % front)
	check((highest < 3.2 and lowest < 2.0) or not smith.model.own_clips.has(EnemyModel.SMITH_SWEEP), "боковой — от плеча, не сверху, впереди — на высоте героя (навершие от %.2f до %.2f м)" % [highest, lowest])
	check(gap < 0.15, "молот в руке (разрыв до %.2f м)" % gap)
	if smith.model.own_clips.has(EnemyModel.SMITH_SWEEP):
		check(twist < 70.0, "поясницу не скручивает (плечи к тазу до %.0f°)" % twist)
		check(reach > 1.8 and reach < 3.0, "оба раза шагает вперёд, сколько давал рывок (всего %.1f м)" % reach)


## Поворот плеч к тазу вокруг вертикали, градусы.
func _twist(skeleton: Skeleton3D) -> float:
	var line := func(left: String, right: String) -> Vector2:
		var across := skeleton.get_bone_global_pose(skeleton.find_bone(left)).origin - skeleton.get_bone_global_pose(skeleton.find_bone(right)).origin
		return Vector2(across.x, across.z)
	return absf(rad_to_deg((line.call("LeftUpperLeg", "RightUpperLeg") as Vector2).angle_to(line.call("LeftUpperArm", "RightUpperArm"))))


## Кузнец в at разбегается на героя в hero_x; roll — герой перекатывается навстречу перед ударом.
func charge(at: float, hero_x: float, roll: bool) -> Dictionary:
	for i in 900:
		if smith.state == Dummy.State.CHASE:
			break
		await get_tree().physics_frame
	smith.global_position.x = at
	player.restore()
	player.hurtbox.invulnerable = false
	player._combat_t = 99.0
	var side := signf(hero_x - at)
	await put(Vector3(hero_x, 0.1, 0.0), -side)
	player.health.current = player.health.max_health
	var full := player.health.current
	var chain: Array[Blacksmith.Blow] = [Blacksmith.Blow.RAM]
	next_ram(_low)
	smith._begin(chain, side)
	check(smith._ram_low == _low, "вид тарана — заданный")
	var seen := {"warned": 0.0, "gap": 0.0, "path": 0.0, "end": -1, "hurt": 0.0}
	var start := at
	var rolled := false
	var trace := ""
	for i in 600:
		await get_tree().physics_frame
		seen.gap = maxf(seen.gap, smith.weapon_gap())
		watch()
		if rolled:
			trace += "%s/%.1f/%s " % [Player.State.keys()[player.state], player.global_position.x - smith.global_position.x, player.hurtbox.invulnerable]
		if smith.state == Dummy.State.WINDUP:
			seen.warned = smith._state_time
			start = smith.global_position.x
		elif smith.state == Dummy.State.ATTACK:
			if roll and not rolled and absf(player.global_position.x - smith.global_position.x) < 3.6:
				rolled = true
				trace = ""
				tap("roll")
		else:
			seen.end = smith.state
			break
	await seconds(0.3)
	release_all()
	print("   след: ", trace)
	seen.path = absf(smith.global_position.x - start)
	seen.hurt = full - player.health.current
	player.health.current = player.health.max_health
	return seen


## Руки духа: конец рукояти вбит в землю, под героем круг, потом бьёт рука — стоящего достаёт, ушедшего нет.
func hands(how: SpiritHand.Strike, leaves: bool) -> void:
	print("== Руки духа: %s, герой %s" % [SpiritHand.Strike.keys()[how], "уходит" if leaves else "стоит"])
	for i in 600:
		if smith.state == Dummy.State.CHASE and get_tree().get_nodes_in_group(&"spirit_hands").is_empty():
			break
		await get_tree().physics_frame
	smith.global_position.x = 9.0
	await put(Vector3(3.0, 0.1, 0.0), 1.0)
	player.restore()
	player.hurtbox.invulnerable = false
	player._combat_t = 99.0
	player.health.current = player.health.max_health
	smith.hand_strike = how
	var chain: Array[Blacksmith.Blow] = [Blacksmith.Blow.HANDS]
	Sfx.history.clear()
	smith._begin(chain, -1.0)
	var seen := 0
	var first := 0.0
	var hurt := -1.0
	var t := 0.0
	var tilt := 9.0
	var gap := 0.0
	var stood: Array[Vector3] = []
	var step := 0.0
	var tips: Array[Vector3] = []
	var leap_most := 0.0
	for i in 420:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		gap = maxf(gap, smith.weapon_gap())
		var up := get_tree().get_nodes_in_group(&"spirit_hands")
		if seen == 0 and not up.is_empty():
			first = t
		seen = maxi(seen, up.size())
		if leaves and seen > 0 and hurt < 0.0:
			# Уходит от каждого круга: рука бьёт туда, где он стоял.
			player.global_position.x -= 5.0 * get_physics_process_delta_time()
		if hurt < 0.0 and player.health.current < player.health.max_health:
			hurt = t
		if smith.clip_name() == EnemyModel.SMITH_CAST and smith.state != Dummy.State.WINDUP:
			var feet := feet_at()
			for side in 2:
				if stood.is_empty():
					stood = feet
				step = maxf(step, feet[side].distance_to(stood[side]))
			var tip := smith.hammer.global_position
			if smith.state == Dummy.State.RECOVER:
				tips.append(tip)
				if tips.size() > 6:
					leap_most = maxf(leap_most, tip.distance_to(tips[-7]))
		if smith.state == Dummy.State.ATTACK:
			tilt = minf(tilt, absf(wrapf(smith.hammer.rotation.z, -PI, PI)))
		if smith.state == Dummy.State.CHASE and seen > 0 and up.is_empty():
			break
	check(seen >= 1, "рука поднялась")
	check(get_tree().get_nodes_in_group(&"spirit_hands").is_empty(), "и ушла обратно под землю")
	check(Sfx.history.count(&"smith_hand") == 2 and Sfx.variants(&"smith_hand") >= 2, "каждую из двух рук слышно один раз")
	if smith.model.own_clips.has(EnemyModel.SMITH_CAST):
		check(Sfx.history.count(&"smith_plant") == 1 and Sfx.variants(&"smith_plant") >= 2, "рукоять вошла в землю — слышно один раз")
	if leaves:
		check(hurt < 0.0, "ушедшего с круга не достаёт")
	else:
		check(hurt - first > 0.75, "стоящего достаёт, но круг предупредил (%.2f с)" % (hurt - first))
	if smith.model.own_clips.has(EnemyModel.SMITH_CAST):
		check(tilt < 0.06, "молот стоит отвесно (отклонён на %.1f°)" % rad_to_deg(tilt))
		check(gap < 0.15, "молот в руках (разрыв до %.2f м)" % gap)
		check(step < 0.06, "стопы стоят на месте (сдвиг до %.2f м)" % step)
		check(tips.size() > 40 and leap_most < 0.5, "молот поднимается плавно (за 0,1 с до %.2f м)" % leap_most)
	player.hurtbox.invulnerable = true


func feet_at() -> Array[Vector3]:
	var skeleton: Skeleton3D = smith.model.hero.skeleton
	var out: Array[Vector3] = []
	for bone: String in ["LeftFoot", "RightFoot"]:
		out.append((skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin)
	return out


## Прыжок второй фазы: приземлился перед стоящим героем, ударил молотом, волны — после стоп; следом бьют волны.
func leap() -> void:
	print("== Прыжок")
	for i in 600:
		if smith.state == Dummy.State.CHASE:
			break
		await get_tree().physics_frame
	smith.global_position.x = 9.0
	await put(Vector3(1.0, 0.1, 0.0), 1.0)
	player.restore()
	player.hurtbox.invulnerable = false
	player._combat_t = 99.0
	player.health.current = player.health.max_health
	var stood := player.global_position.x
	var floor_y := smith.global_position.y
	var chain: Array[Blacksmith.Blow] = [Blacksmith.Blow.LEAP]
	Sfx.history.clear()
	smith._begin(chain, -1.0)
	var warned := 0.0
	var top := 0.0
	var landed := -1.0
	var struck := -1.0
	var gap := 0.0
	var head := 9.0
	var cracked := false
	for i in 400:
		await get_tree().physics_frame
		if smith.state == Dummy.State.WINDUP and is_instance_valid(smith._heave):
			cracked = true
		gap = maxf(gap, smith.weapon_gap())
		watch()
		if smith.state == Dummy.State.WINDUP:
			warned = smith._state_time
		elif smith.state == Dummy.State.ATTACK:
			top = maxf(top, smith.global_position.y - floor_y)
			struck = smith._state_time
			if smith.is_on_floor() and top > 1.0 and landed < 0.0:
				landed = smith._state_time
		elif smith.state == Dummy.State.RECOVER:
			head = smith.hammer_head.global_position.y - smith.global_position.y
			if landed < 0.0 and top > 1.0:
				# Без клипа бьёт в тот же такт, в который приземлился.
				landed = struck
			break
	var own := smith.model.own_clips.has(EnemyModel.SMITH_LEAP)
	check(warned > (0.85 if own else 0.5), "замах предупреждает (%.2f с)" % warned)
	check(cracked and smith._heave == null, "земля под ним трещит в присесте и вздымается в отрыве")
	check(Sfx.history.count(&"smith_launch") == 1 and Sfx.variants(&"smith_launch") >= 2, "отрыв слышен один раз: земля раскалывается")
	check(top > 2.0, "взлетает (%.1f м)" % top)
	check(landed > 0.0 and struck - landed < 0.3, "удар сразу за стопами (через %.2f с)" % (struck - landed))
	check(Sfx.history.count(&"smith_slam") == 1, "приземление с молотом слышно один раз")
	check(head < 0.9 or not own, "в момент удара навершие у пола (%.2f м)" % head)
	var space := absf(smith.global_position.x - stood)
	check(space < 3.0, "приземлился рядом с тем местом, где стоял герой (%.1f м)" % space)
	check(player.health.current < player.health.max_health, "стоящего на месте достаёт (урон %.0f)" % (player.health.max_health - player.health.current))
	player.hurtbox.invulnerable = true
	print("   герой: стоял %.1f, теперь %.1f; Кузнец %.1f" % [stood, player.global_position.x, smith.global_position.x])
	for i in 200:
		if smith.state != Dummy.State.RECOVER:
			break
		await get_tree().physics_frame
		gap = maxf(gap, smith.weapon_gap())
		watch()
	check(gap < 0.15, "молот в руке (разрыв до %.2f м)" % gap)


## Удар сверху слышен в миг удара; запасные звуки есть и там, где нет локальных (Sfx.LOCAL).
func slam_sound() -> void:
	print("== Звук удара сверху")
	check(Sfx._load_bank(Sfx.ROOT, &"smith_slam").size() >= 2 and Sfx.variants(&"smith_slam") >= 2, "звук и запасной на месте")
	Sfx.history.clear()
	await strike([Blacksmith.Blow.SLAM], 0.0)
	var early := false
	for i in 300:
		if smith.state != Dummy.State.WINDUP:
			break
		early = early or Sfx.history.has(&"smith_slam")
		await get_tree().physics_frame
	for i in 60:
		if Sfx.history.has(&"smith_slam"):
			break
		await get_tree().physics_frame
	check(not early and Sfx.history.count(&"smith_slam") == 1, "удар слышен один раз и не в замахе")


## Вид тарана случаен, но трёх одинаковых подряд не бывает.
func picks() -> void:
	print("== Таран: какой из двух")
	var row := 0
	var longest := 0
	var low := 0
	var last := false
	for i in 200:
		smith._pick_ram()
		row = row + 1 if smith._ram_low == last and i > 0 else 1
		last = smith._ram_low
		longest = maxi(longest, row)
		low += int(last)
	check(longest <= 2, "подряд не больше двух одинаковых (было %d)" % longest)
	check(low > 60 and low < 140, "оба вида попадаются поровну (%d из 200)" % low)


## Следующий таран будет этого вида: прежний вид уже шёл дважды.
func next_ram(low: bool) -> void:
	smith._ram_low = not low
	smith._ram_same = 2


func ram(low: bool) -> void:
	print("== Таран, молот ", "поперёк груди" if low else "на плече")
	_low = low
	Sfx.history.clear()
	var hit: Dictionary = await charge(-2.0, 4.5, false)
	check(Sfx.history.count(&"smith_stamp") == 1 and Sfx.variants(&"smith_stamp") >= 2, "упор в замахе слышен один раз")
	check(hit.warned > 1.1, "замах предупреждает (%.2f с)" % hit.warned)
	check(hit.hurt > 0.0, "стоящего на месте сбивает (урон %.0f)" % hit.hurt)
	check(hit.end == Dummy.State.RECOVER, "после попадания тормозит")
	check(hit.gap < 0.15, "молот в руке (разрыв до %.2f м)" % hit.gap)
	var dodged: Dictionary = await charge(-2.0, 4.5, true)
	check(dodged.hurt == 0.0, "перекат сквозь него спасает (урон %.0f)" % dodged.hurt)
	check(dodged.path > 6.5, "пробегает мимо (%.1f м)" % dodged.path)
	Sfx.history.clear()
	var wall: Dictionary = await charge(9.0, 16.5, true)
	var steps := Sfx.history.count(&"smith_step")
	check(steps >= 3 and steps <= 6 and Sfx.variants(&"smith_step") == 4, "шаги бега слышны (%d)" % steps)
	check(not Sfx.history.has(&"boulder_rumble"), "гула валуна в таране нет")
	check(wall.end == Dummy.State.STAGGER, "у края арены влетает в туманную стену — оглушён")
	check(Sfx.history.has(&"smith_ram_wall") and Sfx.variants(&"smith_ram_wall") >= 2, "удар о стену слышен")
	check(smith.stagger_time >= 1.5, "окно для удара %.1f с" % smith.stagger_time)
	player.hurtbox.invulnerable = true
	for i in int(smith.stagger_time * 60.0):
		await get_tree().physics_frame
		watch()
	check(smith.state != Dummy.State.STAGGER, "приходит в себя")
