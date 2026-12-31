class_name HutThing
extends Marker3D
## Вещь в хижине, о которой есть что сказать (HutView, §8.3): узел стоит на самой вещи. Говорит хозяин или герой про себя.

## Как вещь зовётся у кнопки: «Шлем».
@export var title := ""
## Фразы: {"text"; "by": "master" — говорит хозяин, иначе думает герой; "flag" — с какого флага; "unless" — до какого}.
## Звучит последняя подходящая. Слова хозяина — только пока он дома, на своих местах.
@export var lines: Array[Dictionary] = []
## Ставится, когда фраза дослушана: по нему у хозяина появляется новая тема (Npc.topics).
@export var noticed_flag: StringName


## Что прозвучит сейчас; пустой словарь — сказать нечего, кнопки нет.
func line(master_here: bool) -> Dictionary:
	for i in range(lines.size() - 1, -1, -1):
		var entry := lines[i]
		if entry.has("flag") and not GameState.has_flag(entry.flag):
			continue
		if entry.has("unless") and GameState.has_flag(entry.unless):
			continue
		if entry.get("by", "") == "master" and not master_here:
			continue
		return entry
	return {}


## Куда смотреть камере, чтобы вещь встала в середину кадра: взгляд идёт чуть вниз (pitch), вещь — в глубине.
func gaze_height(pitch_deg: float) -> float:
	return global_position.y - global_position.z * tan(deg_to_rad(pitch_deg))
