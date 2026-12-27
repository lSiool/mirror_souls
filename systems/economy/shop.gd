class_name Shop
## Правила лавки (§8.3, §8.6): что сейчас на прилавке, что мастер делает по чертежам и что происходит при
## покупке. Без интерфейса — окно (ui/shop_menu.gd) и тесты зовут одно и то же.
## Товар (offers) — словарь: kind (BUY / LEFTOVER), item, title, note, price, count, locked (почему нельзя;
## пусто — можно). Работа мастера (works) — то же без kind и с state (State) и recipe (RecipeData).

enum Kind { BUY, LEFTOVER }
## Чертёж: нет у героя, лежит в сумке (подсвечен), уже использован (остался у мастера, погас).
enum State { MISSING, READY, USED }

const SECTION_NAMES := {Kind.BUY: "Товары", Kind.LEFTOVER: "Подобрано на пожарище"}
const BOUGHT_FLAG := "bought_%s_%s"
const FORGED_FLAG := "forged_%s"


## Всё, что лежит на прилавке сейчас, по разделам: товары, упущенное.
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
	if shop.leftovers:
		for item: StringName in GameState.run_leftovers:
			var count: int = GameState.run_leftovers[item]
			var price := ItemCatalog.price(item) * count
			list.append({"kind": Kind.LEFTOVER, "item": item, "title": ItemCatalog.display_name(item), "note": ItemCatalog.description(item),
				"price": price, "count": count, "locked": "" if GameState.echoes >= price else "не хватает отзвуков"})
	return list


## Всё, что мастер умеет по чертежам и рецептам, — и чего у героя нет: такое без имени.
static func works(shop: ShopData) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var words: Dictionary = ShopData.CRAFTS[shop.craft]
	for recipe_id in shop.recipes:
		var recipe := RecipeData.by_id(recipe_id)
		if recipe == null:
			continue
		var state := state_of(recipe)
		var locked := ""
		var lacking := _lacking(recipe)
		if state == State.MISSING:
			locked = words.none
		elif state == State.USED:
			locked = words.done
		elif GameState.village_stage() < shop.forge_stage:
			locked = words.closed
		elif lacking != "":
			locked = "нужно: " + lacking
		elif GameState.echoes < recipe.price:
			locked = "не хватает отзвуков"
		list.append({"recipe": recipe, "state": state, "item": recipe.result, "count": recipe.count, "price": recipe.price,
			"title": words.missing if state == State.MISSING else ItemCatalog.display_name(recipe.result),
			"note": "" if state == State.MISSING else ItemCatalog.description(recipe.result), "locked": locked})
	return list


static func state_of(recipe: RecipeData) -> State:
	if recipe.once and GameState.has_flag(StringName(FORGED_FLAG % recipe.id)):
		return State.USED
	return State.READY if GameState.item_count(recipe.recipe_item) > 0 else State.MISSING


## Сделать по чертежу. Одноразовый чертёж остаётся у мастера. false — нельзя (ничего не списано).
static func make(work: Dictionary) -> bool:
	var recipe: RecipeData = work.recipe
	if work.locked != "" or GameState.echoes < recipe.price:
		return false
	for material: StringName in recipe.materials:
		for i in int(recipe.materials[material]):
			GameState.take_item(material)
	GameState.add_echoes(-recipe.price)
	if recipe.once:
		GameState.take_item(recipe.recipe_item)
	GameState.set_flag(StringName(FORGED_FLAG % recipe.id))
	give(recipe.result, recipe.count)
	return true


## Купить. false — нельзя (ничего не списано).
static func buy(shop: ShopData, offer: Dictionary) -> bool:
	if offer.get("locked", "") != "" or GameState.echoes < int(offer.price):
		return false
	var item: StringName = offer.item
	match offer.kind:
		Kind.LEFTOVER:
			if not GameState.buy_leftover(item):
				return false
		_:
			GameState.add_echoes(-int(offer.price))
			give(item)
			if offer.get("once", false):
				GameState.set_flag(_bought(shop, item))
	return true


## Вещь герою: оружие — в сумку (об этом окно находки говорит здесь), остальное — в предметы.
static func give(item: StringName, count := 1) -> void:
	if GameState.WEAPONS.has(item):
		GameState.own_weapon(item)
		Events.item_found.emit(item)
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
