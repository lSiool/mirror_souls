extends "res://tests/suite_base.gd"
## Низкие выступы (§3, автор 2026-12-27): на болоте с Утопленником мостки 0,35 м были стеной — ни пройти, ни увернуться без прыжка.


func _init() -> void:
	start_room = &"swamp"
	time_limit = 60.0


func body() -> void:
	(room_node("Objects/DrownedKnight") as Node).queue_free()
	await frames(2)
	for i in 4:
		var plank := room_node("Geometry/Walkway%d" % i) as Node3D
		for dir: float in [1.0, -1.0]:
			await _cross(plank.global_position.x, dir, "")
	var x := (room_node("Geometry/Walkway1") as Node3D).global_position.x
	await _cross(x, 1.0, "roll")
	await _cross(x, -1.0, "roll")
	game_state.set_flag(&"has_bow")
	await _cross(x, 1.0, "shoot")
	await _cross(x, 1.0, "block")


## Перейти мостки: на них — наверху, за ними — снова на земле, ни разу не остановившись.
func _cross(x: float, dir: float, how: String) -> void:
	var name_ := "мостки x=%.1f, %s%s" % [x, "вправо" if dir > 0.0 else "влево", {"": "", "roll": ", кувырком", "shoot": ", с луком", "block": ", в блоке"}[how]]
	await put(Vector3(x - dir * 2.3, 0.1, 0.0), dir)
	await seconds(0.3)
	var key := "move_right" if dir > 0.0 else "move_left"
	press(key)
	if how == "shoot" or how == "block":
		press(how)
	elif how == "roll":
		await seconds(0.05)
		await tap("roll")
	var top := 0.0
	var stuck := 0
	var worst := 0
	var up := 0.0
	var down := 0.0
	var last := player.global_position
	for i in 600:
		await get_tree().physics_frame
		# То, что видно: тело вместе с моделью.
		var now := player.global_position + Vector3(0.0, player.model.position.y, 0.0)
		stuck = stuck + 1 if (now.x - last.x) * dir < 0.002 else 0
		worst = maxi(worst, stuck)
		up = maxf(up, now.y - last.y)
		down = maxf(down, last.y - now.y)
		last = now
		top = maxf(top, now.y) if absf(now.x - x) < 0.8 else top
		if (now.x - x) * dir > 2.2:
			break
	release(key)
	if how == "shoot" or how == "block":
		release(how)
	check((player.global_position.x - x) * dir > 2.2 and worst < 20, "%s: прошёл без остановки (стоял %d кадров)" % [name_, worst])
	check(top > 0.3 and top < 0.6, "%s: по верху, а не прыжком (%.2f м; за кадр вверх %.2f, вниз %.2f)" % [name_, top, up, down])
	check(up < 0.13 and down < 0.13, "%s: без рывка" % name_)
	await seconds(0.4)
	player.restore()
