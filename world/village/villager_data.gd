class_name VillagerData
extends Resource
## Крестьянин (§8.3 «Живая деревня»): кто он, когда вернулся в деревню, как живёт и что говорит.
## Ресурсы — data/villagers/<id>.tres. Распорядок plan идёт по кругу по игровому времени (GameState.play_seconds):
## по нему в любой миг известно, в какой он комнате и чем занят, — даже когда герой далеко. Суток в игре нет,
## круги у всех разной длины, и встречи в деревне каждый раз другие.

const PATH := "res://data/villagers/%s.tres"
const ORDER: Array[StringName] = [&"old_man", &"cook", &"boy", &"woodcutter", &"laundress", &"shepherd", &"watchman",
	&"carpenter", &"widow", &"trader"]

@export var id: StringName
## Подсказка: «Поговорить: Плотник».
@export var title := "Крестьянин"
## Кто он: для авторов, модели и голоса. В игре не показывается.
@export_multiline var note := ""
## С какого флага он в деревне (стадия восстановления, §8.3).
@export var appear_flag: StringName = &"fire_out"
## Пока этого флага нет, живёт первой строкой распорядка: выжившие сидят у костра, пока герой к ним не пришёл.
@export var settled_flag: StringName
## Распорядок по кругу: {"room": комната, "minutes": сколько, "do": занятия (VillagerActs) по выбору}
## или {"room", "minutes", "home": имя дома (VillageDoor.house)}. Соседние строки — одна комната или соседние;
## комната без VillageLife (поля, лес) — он ушёл туда и вернётся.
@export var plan: Array[Dictionary] = []
## С какой минуты круга начинает: чтобы не ходили строем.
@export var starts_at := 0.0

@export_group("Облик")
@export var height := 1.75
@export var girth := 0.34
@export var color := Color(0.3, 0.26, 0.22)
## Шаг, м/с. Бег — вдвое быстрее.
@export var pace := 1.25
## Носит с собой фонарь.
@export var lantern := false

@export_group("Характер")
## Как охотно болтает с соседями: 0…1.
@export var sociable := 0.6
## Увязывается за героем (мальчишка).
@export var curious := false
## Не убегает от махания мечом, а ругается.
@export var brave := false

@export_group("Речь")
## Разговор с героем — как у Npc: реплики по порядку, последнюю повторяет; chapters — после событий.
@export var lines := PackedStringArray()
@export var chapters: Array[Dictionary] = []
## Здоровается мимоходом: {"flag": с какого флага (пусто — всегда), "lines": варианты}. Звучит последнее, чей флаг стоит.
@export var greets: Array[Dictionary] = []
## Бормочет за делом.
@export var mutters := PackedStringArray()
## Испугался или рассердился.
@export var startled := PackedStringArray()

static var _all: Array[VillagerData] = []


static func all() -> Array[VillagerData]:
	if _all.is_empty():
		for one in ORDER:
			_all.append(load(PATH % one))
	return _all


static func by_id(one: StringName) -> VillagerData:
	return load(PATH % one)


func in_village() -> bool:
	return appear_flag == &"" or GameState.has_flag(appear_flag)


func circle() -> float:
	var sum := 0.0
	for block in plan:
		sum += block.minutes * 60.0
	return sum


## Что у него сейчас: {"index": строка plan, "since": сколько секунд она идёт}.
func now(seconds: float) -> Dictionary:
	if settled_flag != &"" and not GameState.has_flag(settled_flag):
		return {"index": 0, "since": INF}
	var at := fposmod(seconds + starts_at * 60.0, circle())
	for i in plan.size():
		var length: float = plan[i].minutes * 60.0
		if at < length:
			return {"index": i, "since": at}
		at -= length
	return {"index": 0, "since": 0.0}


## Варианты приветствия сейчас.
func greetings() -> PackedStringArray:
	for i in range(greets.size() - 1, -1, -1):
		if greets[i].flag == &"" or GameState.has_flag(greets[i].flag):
			return greets[i].lines
	return PackedStringArray()
