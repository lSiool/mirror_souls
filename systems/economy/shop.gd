class_name Shop
## Правила лавки (§8.3, §8.6): что сейчас на прилавке и что происходит при покупке. Без интерфейса —
## окно (ui/shop_menu.gd) и тесты зовут одно и то же.
## Предложение — словарь: kind (BUY / FORGE / LEFTOVER), item, title, note, price, count,
## locked (почему нельзя; пусто — можно), recipe (для ковки).

enum Kind { BUY, FORGE, LEFTOVER }

const SECTION_NAMES := {Kind.BUY: "Товары", Kind.FORGE: "Ковка", Kind.LEFTOVER: "Подобрано на пожарище"}
const BOUGHT_FLAG := "bought_%s_%s"
const FORGED_FLAG := "forged_%s"


## Всё, что лавка предлагает герою сейчас, по разделам: товары, ковка, упущенное.
static func offers(shop: ShopData) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var stage := GameState.village_stage()
	for good: Dictionary in shop.goods:
		var item: StringName = good.get("item", &"")
		if item == &"":
			continue
		var need_flag: StringName = good.get("need_flag", &"")
		if need_flag != &"" and not GameState.has_flag(need_flag):
			continue
		if good.get("once", false) and (GameState.has_flag(_bought(shop, item)) or GameState.item_count(item) > 0):
			continue
		var price: int = good.get("price", ItemCatalog.price(item))
		var locked := ""
		if stage < int(good.get("need_stage", 0)):
			locked = "появится, когда деревня отстроится"
		elif GameState.echoes < price:
			locked = "не хватает отзвуков"
		list.append({"kind": Kind.BUY, "item": item, "title": ItemCatalog.display_name(item),
			"note": ItemCatalog.description(item), "price": price, "count": 1, "locked": locked,
			"once": good.get("once", false)})
	for recipe_id in shop.recipes:
		var recipe := RecipeData.by_id(recipe_id)
		if recipe == null or GameState.item_count(recipe.recipe_item) <= 0 or GameState.item_count(recipe.weapon) > 0:
			continue
		var locked := ""
		var lacking := _lacking(recipe)
		if stage < shop.forge_stage:
			locked = "кузня ещё не отстроена"
		elif lacking != "":
			locked = "нужно: " + lacking
		elif GameState.echoes < recipe.price:
			locked = "не хватает отзвуков"
		list.append({"kind": Kind.FORGE, "item": recipe.weapon, "title": "Выковать: " + ItemCatalog.display_name(recipe.weapon),
			"note": _materials_text(recipe) + ItemCatalog.description(recipe.weapon), "price": recipe.price, "count": 1,
			"locked": locked, "recipe": recipe})
	if shop.leftovers:
		for item: StringName in GameState.run_leftovers:
			var count: int = GameState.run_leftovers[item]
			var price := ItemCatalog.price(item) * count
			list.append({"kind": Kind.LEFTOVER, "item": item, "title": ItemCatalog.display_name(item), "note": ItemCatalog.description(item),
				"price": price, "count": count, "locked": "" if GameState.echoes >= price else "не хватает отзвуков"})
	return list


## Купить или выковать. false — нельзя (ничего не списано).
static func buy(shop: ShopData, offer: Dictionary) -> bool:
	if offer.get("locked", "") != "" or GameState.echoes < int(offer.price):
		return false
	var item: StringName = offer.item
	match offer.kind:
		Kind.LEFTOVER:
			if not GameState.buy_leftover(item):
				return false
		Kind.FORGE:
			var recipe: RecipeData = offer.recipe
			for material: StringName in recipe.materials:
				for i in int(recipe.materials[material]):
					GameState.take_item(material)
			GameState.add_echoes(-recipe.price)
			GameState.own_weapon(item)
			GameState.set_flag(StringName(FORGED_FLAG % recipe.id))
		_:
			GameState.add_echoes(-int(offer.price))
			give(item)
			if offer.get("once", false):
				GameState.set_flag(_bought(shop, item))
	# О предмете окно находки уже сказал GameState.add_item, об оружии — некому.
	if GameState.WEAPONS.has(item):
		Events.item_found.emit(item)
	return true


## Вещь герою: оружие — в арсенал, остальное — в предметы.
static func give(item: StringName, count := 1) -> void:
	if GameState.WEAPONS.has(item):
		GameState.own_weapon(item)
	else:
		GameState.add_item(item, count)


static func _bought(shop: ShopData, item: StringName) -> StringName:
	return StringName(BOUGHT_FLAG % [shop.id, item])


static func _lacking(recipe: RecipeData) -> String:
	var parts := PackedStringArray()
	for material: StringName in recipe.materials:
		var need := int(recipe.materials[material])
		if GameState.item_count(material) < need:
			parts.append("%s ×%d" % [ItemCatalog.display_name(material), need])
	return ", ".join(parts)


static func _materials_text(recipe: RecipeData) -> String:
	if recipe.materials.is_empty():
		return ""
	var parts := PackedStringArray()
	for material: StringName in recipe.materials:
		parts.append("%s ×%d" % [ItemCatalog.display_name(material), int(recipe.materials[material])])
	return "Материалы: %s. " % ", ".join(parts)
