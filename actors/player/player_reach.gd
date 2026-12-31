class_name PlayerReach
extends RefCounted
## Что герой может взять или открыть рядом: зоны Interactable сами сообщают о входе и выходе.
## Ближайшая доступная зона — текущая; её подсказка уходит в HUD. Зон рядом несколько — их можно листать (flip), как в
## Dark Souls 2: выбранная остаётся текущей, пока герой от неё не отошёл; HUD бледно показывает и следующую.

var _targets: Array[Interactable] = []
var _chosen: Interactable
var _prompt := ""
var _next := ""


func add(target: Interactable) -> void:
	if target not in _targets:
		_targets.append(target)


func remove(target: Interactable) -> void:
	_targets.erase(target)


## После телепорта: список не очищаем — если герой остался внутри зоны (зеркало, сундук),
## зона не сообщит о входе повторно. Уходя из зоны, герой и так её отпустит.
func prune() -> void:
	_targets = _targets.filter(is_instance_valid)


## Что можно сделать здесь, в том порядке, в каком герой подошёл.
func options() -> Array[Interactable]:
	return _targets.filter(func(target: Variant) -> bool:
		return is_instance_valid(target) and target.enabled and target.is_inside_tree())


## Ближайшая зона; побочные (Interactable.aside) — только когда других нет.
func nearest(from: Vector3) -> Interactable:
	var best: Interactable = null
	var best_distance := INF
	for target in options():
		if best and target.aside and not best.aside:
			continue
		var d := from.distance_to(target.reach_point())
		if d < best_distance or (best.aside and not target.aside):
			best = target
			best_distance = d
	return best


## Что сделает кнопка сейчас: выбранное листанием, а без него — ближайшее.
func current(from: Vector3) -> Interactable:
	if is_instance_valid(_chosen) and _chosen in options():
		return _chosen
	_chosen = null
	return nearest(from)


## Следующее действие по кругу; пусто — здесь только одно.
func following(from: Vector3) -> Interactable:
	var all := options()
	return all[(all.find(current(from)) + 1) % all.size()] if all.size() > 1 else null


## Перейти к следующему действию. false — листать нечего.
func flip(from: Vector3) -> bool:
	var next := following(from)
	if next == null:
		return false
	_chosen = next
	return true


## Дело сделано — кнопка снова предлагает ближайшее.
func forget() -> void:
	_chosen = null


## Подсказка текущей зоны (пусто — подсказки нет) и следующей; в HUD уходит только смена текста.
func update_prompt(from: Vector3, active: bool) -> void:
	var target := current(from) if active else null
	var after := following(from) if active else null
	var text := target.prompt if target else ""
	var next := after.prompt if after else ""
	if text == _prompt and next == _next:
		return
	_prompt = text
	_next = next
	Events.interact_prompt_changed.emit(text)
	Events.interact_next_changed.emit(next)
