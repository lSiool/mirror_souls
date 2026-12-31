class_name VillageSpot
extends Marker3D
## Место, где крестьянин чем-то занят (§8.3): здесь стоит один, лицом туда, куда повёрнут узел (+Z — к камере).
## Что за дело — act (VillagerActs). Место само по себе ничего не делает: его занимают через VillageLife.

@export var act: StringName
## Есть только при этом флаге (прилавок травницы — после спасения). Пусто — всегда.
@export var need_flag: StringName

var taken_by: Villager


func is_open() -> bool:
	return taken_by == null and (need_flag == &"" or GameState.has_flag(need_flag))
