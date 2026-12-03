class_name ArmorData
extends Resource
## Доспех (§8.6, броня — черновик): в какую ячейку надевается и от чего защищает. Сопротивления — доли урона,
## которые доспех снимает (0.25 — четверть); надетое складывается, но не больше MAX_RESIST. Пока — болванки
## для проверки механики (огонь лавы, §8.13); вес и физическая защита — позже. Вид на герое (2026-12-01) — look и hides.

const DIRECTORY := "res://data/armor"
## Больше этого надетое не защищает: даже в лучшей броне лава жжёт.
const MAX_RESIST := 0.9
const SLOTS: Array[StringName] = [&"head", &"body", &"hands", &"legs"]

## Ячейка: head, body, hands, legs.
@export var slot: StringName = &"body"
## Вид урона → доля, которую снимает доспех: {&"fire": 0.25}.
@export var resist := {}
## Вид на герое: .glb вещи на скелете героя, с его ключами формы (assets/characters/hero/wear/). Пусто — не видна.
@export_file("*.glb") var look := ""
## Поверхности тела героя, которые вещь закрывает целиком, — их не рисуем (skin_torso, skin_arms, skin_legs,
## skin_feet, skin_hands, skin_head).
@export var hides: Array[StringName] = []


static func by_id(wanted: StringName) -> ArmorData:
	if wanted == &"":
		return null
	var path := "%s/%s.tres" % [DIRECTORY, wanted]
	return load(path) as ArmorData if ResourceLoader.exists(path) else null
