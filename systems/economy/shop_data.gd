class_name ShopData
extends Resource
## Лавка (§8.3, §8.6): что продаёт торговец хаба. Ресурсы — data/shops/<id>.tres; открывает
## Story.shop(id) (из таймлайна: do Story.shop("smith")) или житель с Npc.shop.
## Логика покупки — Shop (systems/economy/shop.gd), окно — ui/shop_menu.gd.

const DIR := "res://data/shops/%s.tres"
## Мастера: название страницы, что делает, что сделал, как зовётся неизвестный лист, почему закрыто.
const CRAFTS := {
	&"smith": {"page": "Чертежи", "verb": "Выковать", "done": "Выковано", "missing": "Неизвестный чертёж",
		"none": "Такого чертежа у тебя нет.", "closed": "кузня ещё не отстроена"},
	&"herbs": {"page": "Рецепты", "verb": "Сварить", "done": "Сварено", "missing": "Неизвестный рецепт",
		"none": "Такого рецепта у тебя нет.", "closed": "очаг травницы ещё не сложен"},
}

@export var id: StringName
@export var title := "Лавка"
## Товары, словарь на каждый: {"item": &"fire_flask"} и по желанию
## "price" (нет — обычная цена ItemCatalog.price), "once" (штучная вещь: купил — исчезла),
## "need_flag" (товара нет, пока нет флага мира), "need_stage" (стадия восстановления деревни).
@export var goods: Array[Dictionary] = []
## Что мастер делает по чертежам и рецептам (RecipeData, data/recipes): вторая страница окна, видна целиком —
## и то, чего у героя ещё нет.
@export var recipes: Array[StringName] = []
## Какой это мастер (CRAFTS): слова и значок страницы.
@export var craft: StringName = &"smith"
## С какой стадии деревни мастер работает (0 — сразу).
@export var forge_stage := 0
## Продаёт упущенное на уровнях-забегах (§8.11): всё из GameState.run_leftovers по обычной цене.
@export var leftovers := false


static func by_id(shop_id: StringName) -> ShopData:
	var path := DIR % shop_id
	return load(path) as ShopData if ResourceLoader.exists(path) else null
