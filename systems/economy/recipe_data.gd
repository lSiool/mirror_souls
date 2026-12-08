class_name RecipeData
extends Resource
## Рецепт уникального оружия (§8.6): выпадает с босса предметом, куёт кузнец хаба за отзвуки и
## материалы. Ресурсы — data/recipes/<id>.tres; где куют — ShopData.recipes.

const DIR := "res://data/recipes/%s.tres"

@export var id: StringName
## Предмет-рецепт в инвентаре героя (ItemCatalog, раздел «Рецепты»).
@export var recipe_item: StringName
## Что выкуют (id оружия из GameState.WEAPONS).
@export var weapon: StringName
@export var price := 1000
## Материалы: предмет → сколько (списываются при ковке).
@export var materials: Dictionary = {}


static func by_id(recipe_id: StringName) -> RecipeData:
	var path := DIR % recipe_id
	return load(path) as RecipeData if ResourceLoader.exists(path) else null
