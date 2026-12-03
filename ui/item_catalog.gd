class_name ItemCatalog
## Названия, значки и разделы предметов для интерфейса (§8.12): окно находки, «Предметы», HUD.
## Значок — файл assets/ui/icons/<id>.svg (или .png): заменить стиль — заменить файлы, код не меняется.
## Грани берут имя из Facet, оружие — из своего .tres, если здесь имени нет.

enum Kind { WEAPON, CONSUMABLE, AMMO, MATERIAL, RECIPE, KEY, NOTE, SPELL, ARMOR, RING }

const ICONS_DIR := "res://assets/ui/icons/"
const KIND_NAMES := {Kind.WEAPON: "Оружие", Kind.CONSUMABLE: "Расходники", Kind.AMMO: "Стрелы", Kind.MATERIAL: "Материалы",
	Kind.RECIPE: "Рецепты", Kind.KEY: "Ключевые", Kind.NOTE: "Записки", Kind.SPELL: "Заклинания", Kind.ARMOR: "Броня", Kind.RING: "Кольца"}
## id → [название, раздел, описание].
const ITEMS := {
	&"stick": ["Брусок", Kind.WEAPON, "Крепкое полено из поленницы у хижины. Бьёт как меч, но слабее."],
	&"sword": ["Меч", Kind.WEAPON, "Меч от кузнеца часовни. Быстрый, режет; мастеру — кровотечение."],
	&"candlestick": ["Подсвечник", Kind.WEAPON, "Тяжёлый подсвечник мародёра. Молот низкого качества: бьёт слабее, но теми же ударами."],
	&"greatsword": ["Двуручный меч", Kind.WEAPON, "Длинный тяжёлый клинок в две руки. Медленный, сбивает стойку и ломает щиты; щит — за спину."],
	&"axe": ["Топор", Kind.WEAPON, "Одноручный топор: рубит щиты в щепу, щит в левой руке остаётся."],
	&"dagger": ["Кинжал", Kind.WEAPON, "Короткий и быстрый. Слабый удар, зато сильный в спину; мастеру — сильное кровотечение."],
	&"torch": ["Факел-дубина", Kind.WEAPON, "Смоляная дубина с огнём на конце. Поджигает врагов и светит, как фонарь. Открытый огонь — осторожно с рудничным газом."],
	&"staff": ["Посох", Kind.WEAPON, "Посох с навершием из стекла — катализатор стеклянной магии. С ним удар творит заклинание из активной ячейки; нет маны — бьёт как палка."],
	&"glint": ["Блик", Kind.SPELL, "Вспышка отражённого света с навершия посоха. Ослепляет тех, кто перед героем: человек трёт глаза, оборотень ревёт, вампир теряется. Скелету и стеклу всё равно."],
	&"shield_hoplon": ["Щит-гоплон", Kind.WEAPON, "Старый, но удар держит. Парирует сразу; блок им дешевле."],
	&"bow_hunter": ["Охотничий лук", Kind.WEAPON, "Лёгкий лук: натягивается быстро, бьёт слабее."],
	&"bow_guard": ["Лук стражи", Kind.WEAPON, "Тугой лук: натягивать дольше, стрела бьёт сильнее."],
	&"has_bow": ["Лук", Kind.WEAPON, "Простой лук."],
	&"throwing_knife": ["Метательный нож", Kind.CONSUMABLE, "Летит почти прямо и быстро. Ранит слабо, зато не будит всю округу. Сильнее в ловкой руке."],
	&"throwing_axe": ["Метательный топорик", Kind.CONSUMABLE, "Летит дугой, кувыркаясь. Тяжёлый: бьёт больно и сбивает стойкость."],
	&"fire_flask": ["Огненная склянка", Kind.CONSUMABLE, "Разбивается вспышкой огня, горящее масло растекается по полу. Жжёт и того, кто бросил. Задержи бросок — полетит дальше."],
	&"poison_flask": ["Склянка с ядом", Kind.CONSUMABLE, "Разбивается ядовитым облаком. Кто вдохнул — отравлен; не стой в нём сам."],
	&"acid_flask": ["Кислотный коктейль", Kind.CONSUMABLE, "Брызги кислоты разъедают броню: по врагу бьют больнее, стойкость сбивается легче. Щит пропускает больше."],
	&"holy_flask": ["Святая вода", Kind.CONSUMABLE, "Вспышка света: нежить и нечисть горят во много раз сильнее. Свет ещё долго освещает тёмную комнату."],
	&"tar_flask": ["Клейкая смола", Kind.CONSUMABLE, "Не ранит, но намертво клеит врага к полу. Смола на земле держится дольше. Огонь по смоле — взрыв."],
	&"armor_fire_cloak": ["Пропитанный плащ", Kind.ARMOR, "Плащ, вымоченный в глине и квасцах (болванка брони). Тело. Огонь: −25 % урона."],
	&"armor_smith_apron": ["Фартук кузнеца", Kind.ARMOR, "Толстая кожа с железными бляхами (болванка брони). Тело. Огонь: −50 % урона."],
	&"armor_felt_hood": ["Войлочный капюшон", Kind.ARMOR, "Мокрый войлок держит жар (болванка брони). Голова. Огонь: −25 % урона; с фартуком — −75 %."],
	&"armor_village_clothes": ["Рубаха с чужого плеча", Kind.ARMOR, "Залатанная льняная рубаха и шерстяная безрукавка. Тело. Не защищает — просто одежда."],
	&"armor_militia_leather": ["Куртка ополченца", Kind.ARMOR, "Толстая кожа деревенского ополчения (болванка брони). Тело. Защита от ударов придёт вместе с бронёй (§8.6)."],
	&"chain_hook": ["Крюк на цепи", Kind.KEY, "Кованый крюк на тяжёлой цепи. В прыжке у железного кольца — бросить (H или перекат в воздухе): притянет, раскачает или перебросит через стену."],
	&"silver_stake": ["Серебряный кол", Kind.KEY, "Гранёный кол из серебра. Добивая вампира, герой бьёт им в сердце — вернее любого клинка. Кол остаётся в теле."],
	&"poison_arrow": ["Отравленные стрелы", Kind.AMMO, "Наконечник в яде: попадание травит. Пока бьют ими только стреломёты в стенах (§8.14)."],
	&"tar_arrow": ["Смоляные стрелы", Kind.AMMO, "Наконечник в смоле: цель вязнет и медлит, огонь её взрывает. Пока — только у стреломётов в стенах."],
	&"fire_arrow": ["Огненные стрелы", Kind.AMMO, "Горят на лету и поджигают цель. Попадут в смолу — взрыв. Гнездо стрел выбирается у осколка, в бою — сменить стрелы."],
	&"flask_vessel": ["Второй глоток зелья", Kind.KEY, "У лечебного зелья стало на глоток больше."],
	&"flask_potency": ["Крепкое зелье Травницы", Kind.KEY, "Травница сделала зелье крепче."],
	&"tempered_glass": ["Закалённое стекло", Kind.MATERIAL, "Редкий материал. У осколка закаляет оружие."],
	&"clear_glass": ["Чистое стекло", Kind.MATERIAL, "Освобождает вложенные очки характеристик. Возраст не возвращает."],
	&"facet_slot": ["Слот для граней", Kind.KEY, "Ещё одна грань поместится на героя."],
	&"recipe_heavy_hammer": ["Рецепт: тяжёлый молот", Kind.RECIPE, "Выкует кузнец часовни."],
	&"boss_smith_echo": ["Отзвук Безмолвного Кузнеца", Kind.KEY, "Память о старом кузнеце. Тяжёлая, как его молот."],
	&"crypt_key": ["Ключ от склепа", Kind.KEY, "Тяжёлый ключ мародёров. Отпирает запечатанный склеп на нижней дорожке кладбища."],
	&"lantern": ["Фонарь фонарщика", Kind.KEY, "Масляный фонарь из катакомб. Светит вокруг, но занимает левую руку вместо щита: C или крестовина вниз — достать или убрать. Только им зажигаются свечи катакомб."],
}
## Зелье — не предмет GameState.items, но в «Расходниках» и HUD оно есть.
const FLASK := &"flask"
## Обычные стрелы — бесконечны, не предмет; значок для HUD у лука.
const ARROW := &"arrow"


## Обычная цена предмета в отзвуках (черновик): по ней торговец продаёт упущенное
## на уровне-забеге, без наценки (§8.11).
const PRICES := {
	&"throwing_knife": 15, &"throwing_axe": 30, &"fire_flask": 60, &"poison_flask": 60, &"acid_flask": 80,
	&"holy_flask": 80, &"silver_stake": 120, &"tar_flask": 50, &"fire_arrow": 20, &"tempered_glass": 400, &"clear_glass": 600,
	&"facet_slot": 800, &"flask_vessel": 700,
}
const DEFAULT_PRICE := 100


static func price(id: StringName) -> int:
	return PRICES.get(id, DEFAULT_PRICE)


static func display_name(id: StringName) -> String:
	if ITEMS.has(id):
		return ITEMS[id][0]
	var facet := Facet.by_id(id)
	if facet:
		return facet.display_name
	if ResourceLoader.exists("res://data/weapons/%s.tres" % id):
		return WeaponData.by_id(id).display_name
	return String(id)


static func description(id: StringName) -> String:
	if ITEMS.has(id):
		return ITEMS[id][2]
	var facet := Facet.by_id(id)
	return facet.description if facet else ""


static func kind(id: StringName) -> Kind:
	return ITEMS[id][1] if ITEMS.has(id) else Kind.KEY


## Значок предмета, грани или эффекта; нет файла — общий «неизвестный».
static func icon(id: StringName) -> Texture2D:
	var facet := Facet.by_id(id) if String(id).begins_with("facet_") else null
	if facet and facet.icon:
		return facet.icon
	for ext in ["png", "svg"]:
		var path := "%s%s.%s" % [ICONS_DIR, id, ext]
		if ResourceLoader.exists(path):
			return load(path)
	return load(ICONS_DIR + "unknown.svg")


## Что лежит в разделе: id предметов, которые есть у героя.
static func owned(of_kind: Kind) -> Array[StringName]:
	var result: Array[StringName] = []
	for id: StringName in ITEMS:
		if ITEMS[id][1] == of_kind and GameState.item_count(id) > 0 and id != &"has_bow":
			result.append(id)
	return result
