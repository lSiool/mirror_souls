extends "res://tests/suite_base.gd"
## Экономика хаба (§8.3, §8.6): лавка (товары, штучное, условия), остатки с забегов, ковка по
## рецепту, пожертвования и стадии восстановления деревни, окно лавки и двор часовни.


func _init() -> void:
	start_room = &"chapel_yard"
	time_limit = 150.0


func key(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await frames(3)
	Input.action_release(action)
	await frames(2)


func offer_of(shop: ShopData, item: StringName, kind := Shop.Kind.BUY) -> Dictionary:
	for offer in Shop.offers(shop):
		if offer.item == item and offer.kind == kind:
			return offer
	return {}


func work_of(shop: ShopData, item: StringName) -> Dictionary:
	for work in Shop.works(shop):
		if work.item == item:
			return work
	return {}


func body() -> void:
	rules()
	forging()
	village_fund()
	await menu()
	await shop_from_talk()
	await yard()
	await first_vampire()


func rules() -> void:
	print("-- Лавка: правила")
	var shop := ShopData.by_id(&"test_shop")
	check(shop != null and ShopData.by_id(&"no_such_shop") == null, "лавка грузится по id")
	GameState.echoes = 20
	var knife := offer_of(shop, &"throwing_knife")
	check(not knife.is_empty() and knife.price == ItemCatalog.price(&"throwing_knife") and knife.locked == "", "товар по обычной цене")
	var had := GameState.item_count(&"throwing_knife")
	check(Shop.buy(shop, knife) and GameState.item_count(&"throwing_knife") == had + 1 and GameState.echoes == 5, "покупка списывает отзвуки")
	knife = offer_of(shop, &"throwing_knife")
	check(knife.locked != "" and not Shop.buy(shop, knife) and GameState.echoes == 5, "не хватает — не продаётся, ничего не списано")
	# Штучная вещь.
	GameState.echoes = 600
	var shield := offer_of(shop, &"shield_hoplon")
	check(shield.price == 250 and Shop.buy(shop, shield), "своя цена у штучной вещи")
	check(GameState.item_count(&"shield_hoplon") == 1 and GameState.echoes == 350, "щит куплен")
	check(offer_of(shop, &"shield_hoplon").is_empty(), "штучное второй раз не продаётся")
	# Условия.
	check(offer_of(shop, &"silver_stake").is_empty(), "товар по флагу скрыт без флага")
	GameState.set_flag(&"test_shop_secret")
	check(not offer_of(shop, &"silver_stake").is_empty(), "с флагом — на прилавке")
	var flask := offer_of(shop, &"fire_flask")
	check(flask.locked != "" and not Shop.buy(shop, flask), "товар стадии 2 виден, но закрыт")
	# Остатки с забегов, включая оружие.
	GameState.echoes = 1000
	GameState.add_leftover(&"fire_flask", 2)
	GameState.add_leftover(&"axe", 1)
	var left := offer_of(shop, &"fire_flask", Shop.Kind.LEFTOVER)
	check(left.count == 2 and left.price == ItemCatalog.price(&"fire_flask") * 2, "упущенное продаётся стопкой по обычной цене")
	had = GameState.item_count(&"fire_flask")
	check(Shop.buy(shop, left) and GameState.item_count(&"fire_flask") == had + 2 and not GameState.run_leftovers.has(&"fire_flask"),
		"стопка куплена и ушла с прилавка")
	check(Shop.buy(shop, offer_of(shop, &"axe", Shop.Kind.LEFTOVER)) and GameState.owned_weapons().has(&"axe"), "упущенное оружие — в арсенал")


func forging() -> void:
	print("-- Ковка по чертежу")
	var shop := ShopData.by_id(&"test_shop")
	var weapon := load("res://data/weapons/hammer.tres") as WeaponData
	check(weapon != null and weapon.id == &"hammer" and weapon.type == &"hammer" and weapon.two_handed, "тяжёлый молот — оружие типа «молот»")
	check(GameState.WEAPONS.has(&"hammer") and ItemCatalog.display_name(&"hammer") == "Тяжёлый молот", "молот в списках игры")
	var recipe := RecipeData.by_id(&"heavy_hammer")
	check(recipe != null and recipe.result == &"hammer" and recipe.price == 1000 and recipe.once, "чертёж грузится, он одноразовый")
	GameState.village_fund = GameState.VILLAGE_STAGES[0]
	GameState.echoes = 1200
	var forge := work_of(shop, &"hammer")
	check(forge.state == Shop.State.MISSING and forge.title == "Неизвестный чертёж" and not Shop.make(forge), "чертежа нет — в списке без имени, не куётся")
	GameState.add_item(&"recipe_heavy_hammer")
	GameState.village_fund = 0
	forge = work_of(shop, &"hammer")
	check(forge.state == Shop.State.READY and not Shop.make(forge), "чертёж есть, кузня не отстроена — закрыто")
	GameState.village_fund = GameState.VILLAGE_STAGES[0]
	GameState.echoes = 400
	check(not Shop.make(work_of(shop, &"hammer")) and GameState.item_count(&"recipe_heavy_hammer") == 1, "не хватает отзвуков — не куёт, чертёж цел")
	GameState.echoes = 1200
	check(Shop.make(work_of(shop, &"hammer")), "кузнец куёт")
	check(GameState.owned_weapons().has(&"hammer") and GameState.echoes == 200 and GameState.has_flag(&"forged_heavy_hammer"),
		"молот в арсенале, 1000 отзвуков списано")
	GameState.echoes = 5000
	forge = work_of(shop, &"hammer")
	check(GameState.item_count(&"recipe_heavy_hammer") == 0 and forge.state == Shop.State.USED and not Shop.make(forge),
		"чертёж ушёл из сумки и остался у кузнеца погасшим, второй раз не куётся")
	# Чертёж меча вампира кузнец продаёт сам — после первого убитого вампира.
	var smith := ShopData.by_id(&"smith")
	GameState.echoes = 10000
	check(offer_of(smith, &"recipe_vampire_sword").is_empty(), "вампиров ещё не убивал — чертежа меча на прилавке нет")
	GameState.set_flag(&"vampire_slain")
	check(Shop.buy(smith, offer_of(smith, &"recipe_vampire_sword")) and GameState.echoes == 0, "чертёж меча вампира — 10 000")
	check(Shop.make(work_of(smith, &"vampire_sword")) and GameState.owned_weapons().has(&"vampire_sword"), "по нему куют без доплаты")
	check(offer_of(smith, &"recipe_vampire_sword").is_empty(), "второй раз не продаётся")
	check(not WeaponData.by_id(&"vampire_sword").combo.is_empty(), "меч бьёт ударами двуручника")
	# Материалы рецепта.
	var costly := RecipeData.new()
	costly.id = &"test_costly"
	costly.recipe_item = &"recipe_heavy_hammer"
	costly.result = &"greatsword"
	costly.price = 10
	costly.materials = {&"tempered_glass": 2}
	GameState.items[&"tempered_glass"] = 1
	check(Shop._lacking(costly) != "", "не хватает материала — видно, какого")
	GameState.items[&"tempered_glass"] = 3
	check(Shop._lacking(costly) == "", "материала хватает")
	GameState.village_fund = 0


func village_fund() -> void:
	print("-- Восстановление деревни")
	var seen: Array[StringName] = []
	var on_flag := func(id: StringName, value: bool) -> void:
		if value:
			seen.append(id)
	Events.flag_changed.connect(on_flag)
	GameState.echoes = 1000
	check(GameState.village_stage() == 0 and GameState.village_need() == 300, "начало: стадия 0, до первой — 300")
	check(GameState.donate(100) == 0 and GameState.village_fund == 100 and GameState.echoes == 900, "пожертвование копится")
	check(GameState.donate(200) == 1 and GameState.has_flag(&"village_stage_1"), "порог — стадия 1 и её флаг")
	check(seen.has(&"village_stage_1"), "Events.flag_changed сообщает о флаге")
	check(GameState.donate(600) == 2 and GameState.village_stage() == 2 and GameState.echoes == 100, "стадия 2")
	check(GameState.donate(5000) == 0 and GameState.echoes == 0 and GameState.village_fund == 1000, "больше, чем есть, не отдать")
	check(GameState.donate(10) == 0, "пустой кошель — ничего")
	GameState.echoes = 9000
	check(GameState.donate(9000) == 4 and GameState.has_flag(&"village_stage_3") and GameState.has_flag(&"village_stage_4"),
		"разом через две стадии — оба флага")
	check(GameState.village_need() == 0, "деревня отстроена")
	GameState.set_flag(&"village_stage_4")
	check(seen.count(&"village_stage_4") == 1, "флаг без смены значения не шумит")
	Events.flag_changed.disconnect(on_flag)
	# Гибель фонд не трогает; новая игра — обнуляет.
	check(GameState.SAVED_FIELDS.has("village_fund") and GameState.SAVE_VERSION >= 2, "фонд пишется в сохранение (версия ≥ 2)")
	var old := GameState._migrate({"echoes": 5, "version": 1}, 1)
	check(old.get("village_fund") == 0 and old.version == 2, "старое сохранение переводится: фонд 0")
	GameState.reset()
	check(GameState.village_fund == 0 and GameState.village_stage() == 0, "новая игра — пепелище")


func menu() -> void:
	print("-- Окно лавки")
	await fresh(&"chapel_yard")
	GameState.echoes = 100
	check(room_node("Objects/HerbCounter") == null, "короба травницы нет, пока она не спасена")
	var counter := room_node("Objects/SmithCounter") as Npc
	check(counter != null and counter.shop == &"smith", "прилавок кузнеца во дворе")
	put(counter.global_position + Vector3(0.0, 0.1, 0.0), 1.0)
	await seconds(0.4)
	await key(&"interact")
	await seconds(0.3)
	var shop := Story.shop_menu
	check(Story.busy and shop != null and shop.is_open and shop.shop.id == &"smith", "«взаимодействие» у прилавка открывает лавку")
	check(player.in_menu, "герой у прилавка не действует")
	check(shop.page == ShopMenu.Page.GOODS and shop.offers.size() == 4 and shop.offers[0].item == &"throwing_knife" and shop.offers[3].item == &"shield_hoplon",
		"четыре товара, последний — гоплон (%d)" % shop.offers.size())
	await key(&"pause")
	check(shop.is_open == false, "«пауза» закрывает лавку, а не открывает меню")
	check(not rooms.level_menu.is_open, "меню паузы не открылось")
	await seconds(0.5)
	check(not Story.busy and not player.in_menu, "герой свободен")
	await key(&"interact")
	await seconds(0.3)
	check(shop.is_open, "лавка открыта снова")
	var had := GameState.item_count(&"throwing_knife")
	await key(&"interact")
	check(GameState.item_count(&"throwing_knife") == had + 1 and GameState.echoes == 85, "кнопка покупает строку под курсором")
	await key(&"move_down")
	await key(&"interact")
	check(GameState.item_count(&"throwing_axe") == 1 and GameState.echoes == 55, "вниз — следующая строка")
	await key(&"move_up")
	await key(&"move_up")
	check(shop._at == shop.offers.size() - 1, "вверх с первой строки — на последнюю")
	check(not shop.buy(7), "строки с таким номером нет")
	await key(&"move_right")
	check(shop.page == ShopMenu.Page.WORKS and shop.offers.size() == 2 and shop.offers[0].state == Shop.State.MISSING, "вторая страница — чертежи")
	await key(&"interact")
	check(GameState.item_count(&"hammer") == 0 and GameState.echoes == 55, "без чертежа кнопка ничего не делает")
	await key(&"roll")
	await seconds(0.5)
	check(not shop.is_open and not Story.busy, "«перекат» закрывает лавку")
	check(player.state == Player.State.MOVE, "и героя не катит")


## Победа над вампиром ставит флаг, по которому кузнец продаёт чертёж.
func first_vampire() -> void:
	print("-- Первый вампир")
	await fresh(&"castle_gallery")
	check(not GameState.has_flag(&"vampire_slain"), "вампир ещё жив")
	(room_node("Objects/Vampire") as Vampire).health.take_damage(INF)
	await seconds(0.3)
	check(GameState.has_flag(&"vampire_slain"), "убит первый вампир — у кузнеца появится чертёж")


func shop_from_talk() -> void:
	print("-- Лавка из диалога")
	Story.talk(&"test_shop_talk")
	await seconds(0.8)
	check(Story.shop_menu == null or not Story.shop_menu.is_open, "пока идёт реплика, лавка закрыта")
	await key(&"interact")
	await seconds(0.5)
	check(Story.shop_menu.is_open and Story.shop_menu.shop.id == &"test_shop", "реплики кончились — открылась лавка")
	check(Story.busy and player.in_menu and not Story.box.is_open(), "сюжет занят лавкой, окно диалога закрыто")
	await key(&"roll")
	await seconds(0.5)
	check(not Story.busy and not player.in_menu, "закрыл лавку — свободен")


func yard() -> void:
	print("-- Двор часовни: пожертвования на глазах")
	# Перед ящиком — разговор с именем: плашка не должна остаться рассказчику.
	Story.talk(&"test_shop_talk")
	await seconds(0.8)
	Story.stop_talk()
	await seconds(0.6)
	check(room_node("Decor/Rubble") != null and room_node("Decor/Scaffold") == null, "стадия 0: обломки, лесов нет")
	check(room_node("Decor/Forge") == null and not VillagerData.by_id(&"carpenter").in_village(), "кузни и жителей ещё нет")
	var box := room_node("Objects/DonationBox") as Npc
	GameState.echoes = 320
	put(box.global_position + Vector3(0.0, 0.1, 0.0), 1.0)
	await seconds(0.4)
	await key(&"interact")
	await seconds(1.6)
	var text := Story.box.text_label.get_parsed_text()
	check(text.contains("300"), "ящик говорит, сколько не хватает (%s)" % text)
	check(Story.box.name_label.text == "", "у рассказчика плашка имени пуста (%s)" % Story.box.name_label.text)
	check(Story.box.shown_choices().size() == 4, "четыре варианта")
	Dialogic.Choices.select_choice(2)
	await seconds(0.9)
	check(GameState.village_fund == 200 and GameState.echoes == 120, "положил 200")
	await key(&"interact")
	await seconds(0.8)
	check(not Story.busy and room_node("Decor/Scaffold") == null, "порог не взят — двор прежний")
	await key(&"interact")
	await seconds(1.6)
	check(Story.box.text_label.get_parsed_text().contains("100"), "теперь не хватает 100")
	Dialogic.Choices.select_choice(2)
	await seconds(0.9)
	check(Story.box.text_label.get_parsed_text().begins_with("Столько"), "200 уже нет — отказ")
	check(GameState.village_fund == 200, "ничего не списано")
	await key(&"interact")
	await seconds(0.8)
	await key(&"interact")
	await seconds(1.6)
	Dialogic.Choices.select_choice(3)
	await seconds(0.9)
	check(GameState.village_fund == 320 and GameState.echoes == 0 and GameState.village_stage() == 1, "отдал всё — стадия 1")
	await key(&"interact")
	await seconds(0.6)
	check(Story.busy and Story.current == &"village_grows", "после диалога — сцена «прошло время»")
	var left := 8.0
	while Story.busy and left > 0.0:
		await seconds(0.2)
		left -= 0.2
	check(not Story.busy and not player.frozen and not player.in_menu, "сцена кончилась, герой свободен")
	check(room_node("Decor/Scaffold") != null and room_node("Decor/Rubble") == null, "двор перестроился: леса вместо обломков")
	check(absf(player.global_position.x - 1.6) < 1.0, "герой остался у ящика")
	# Дальние стадии — сразу флагами: кровля, кузня, жители, лавки.
	GameState.echoes = 9000
	GameState.donate(9000)
	rooms.refresh_room()
	await seconds(0.4)
	check(room_node("Decor/NewRoof") != null and room_node("Decor/Forge") != null, "стадии 2 и 3: кровля и кузня")
	check((room_node("Objects/VillageLife") as VillageLife).crowd.has(&"carpenter"), "стадия 4: вернулись жители")
	GameState.echoes = 500
	var herbs := ShopData.by_id(&"herbalist")
	check(offer_of(herbs, &"fire_flask").locked == "", "у травницы открылись склянки")
	check(offer_of(ShopData.by_id(&"glassblower"), &"tempered_glass").locked == "", "у стекольщика открылось закалённое стекло")
	GameState.echoes = 100
	check(offer_of(ShopData.by_id(&"glassblower"), &"tempered_glass").locked != "", "но не даром")
	put(Vector3(1.6, 0.1, 0.0), 1.0)
	await seconds(0.3)
	await key(&"interact")
	await seconds(1.4)
	check(Story.box.text_label.get_parsed_text().begins_with("Ящик пуст"), "отстроенной деревне ящик не нужен")
	check(Dialogic.current_state != DialogicGameHandler.States.AWAITING_CHOICE, "и вопроса нет")
	await key(&"interact")
	await seconds(0.6)
