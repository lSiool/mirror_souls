class_name RecipeData
extends Resource
## Чертёж оружия или доспеха (кузнец) или рецепт зелья (травница) — §8.6. Лежит предметом у героя: с босса
## или из находки; делают у прилавка за отзвуки и материалы. Ресурсы — data/recipes/<id>.tres; где делают — ShopData.recipes.

const DIR := "res://data/recipes/%s.tres"

@export var id: StringName
## Предмет-чертёж в сумке героя (ItemCatalog, раздел «Чертежи и рецепты»).
@export var recipe_item: StringName
## Что получится: оружие (GameState.WEAPONS) или предмет (ItemCatalog) и сколько штук.
@export var result: StringName
@export var count := 1
## Одноразовый: сделали — ушёл из сумки героя и остался у мастера, второй раз по нему не делают.
@export var once := true
@export var price := 1000
## Цвет дыма над листом — сила босса, с которого чертёж (BlueprintSheet).
@export var haze := Color(0.54, 0.3, 1.0)
## Материалы: предмет → сколько (списываются при работе).
@export var materials: Dictionary = {}


static func by_id(recipe_id: StringName) -> RecipeData:
	var path := DIR % recipe_id
	return load(path) as RecipeData if ResourceLoader.exists(path) else null
