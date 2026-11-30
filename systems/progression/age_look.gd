class_name AgeLook
extends RefCounted
## Как возраст виден на капсуле (§8.6): рост, плечи, седина, сутулость. Заглушка до модели,
## где то же сделают blend shapes (§7.4). Одни числа и для героя, и для его отражения.

const HAIR_DARK := Color(0.16, 0.11, 0.08)
const HAIR_GREY := Color(0.78, 0.78, 0.76)
const STOOP_MAX := 0.16
## Опоры возраста — ключи формы модели героя; база модели — 22 года (без ключа). Между опорами — смесь двух соседних.
const AGE_KEYS := [[14.0, &"age_14"], [16.0, &"age_16"], [18.0, &"age_18"], [22.0, &""], [26.0, &"age_26"],
		[35.0, &"age_35"], [55.0, &"age_55"]]
## Телосложение (HeroOrigin.build) → ключ формы; среднее — база.
const BUILD_KEYS := {&"thin": &"build_thin", &"heavy": &"build_heavy"}


## Масштаб капсулы: растёт до 24 лет, плечи раздаются до 40.
static func body_scale(age: float) -> Vector3:
	var height := lerpf(0.95, 1.03, clampf((age - 14.0) / 10.0, 0.0, 1.0))
	var width := lerpf(0.92, 1.12, clampf((age - 14.0) / 26.0, 0.0, 1.0))
	return Vector3(width, height, width)


## Седина 0…1: с 30 лет, к 50 — полностью.
static func hair_color(age: float) -> Color:
	return HAIR_DARK.lerp(HAIR_GREY, clampf((age - 30.0) / 20.0, 0.0, 1.0))


## Наклон вперёд, рад: сутулится после 38.
static func stoop(age: float) -> float:
	return STOOP_MAX * clampf((age - 38.0) / 14.0, 0.0, 1.0)


## Веса ключей формы модели героя: возраст (две соседние опоры) и телосложение. Все ключи в ответе — и нулевые,
## чтобы снять прежние.
static func shape_weights(age: float, build: StringName) -> Dictionary:
	var weights := {}
	for anchor: Array in AGE_KEYS:
		if anchor[1] != &"":
			weights[anchor[1]] = 0.0
	var at := clampf(age, AGE_KEYS[0][0], AGE_KEYS[-1][0])
	for i in AGE_KEYS.size() - 1:
		var low: Array = AGE_KEYS[i]
		var high: Array = AGE_KEYS[i + 1]
		if at > high[0]:
			continue
		var t: float = (at - low[0]) / (high[0] - low[0])
		if low[1] != &"":
			weights[low[1]] = 1.0 - t
		if high[1] != &"":
			weights[high[1]] = t
		break
	for key: StringName in BUILD_KEYS.values():
		weights[key] = 0.0
	if BUILD_KEYS.has(build):
		weights[BUILD_KEYS[build]] = 1.0
	return weights
