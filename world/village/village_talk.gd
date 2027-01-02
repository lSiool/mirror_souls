class_name VillageTalk
extends RefCounted
## О чём крестьяне говорят между собой (§8.3 «Живая деревня»), когда встретились: герой слышит, проходя мимо.
## Реплики — по очереди, начинает первый. who — чей это разговор ([кто начинает, с кем]; &"" — с кем угодно);
## без who — любые двое взрослых. flag — только после события, until — только до него.
## Новый разговор — строка в TALKS.

const CHILD: StringName = &"boy"
const TALKS: Array[Dictionary] = [
	{"lines": ["Как спалось?", "Какое там. Закрою глаза — горит.", "И у меня горит."]},
	{"lines": ["Дым чуешь?", "Это из трубы.", "Знаю. А всё равно сердце в пятки."]},
	{"lines": ["Опять выли за околицей.", "Далеко?", "Мне и далеко — близко."]},
	{"lines": ["Гвоздей бы.", "Из золы набери. Прямить только.", "Уже полведра. Все кривые."]},
	{"lines": ["А ведь он с нами за одним столом сидел.", "Не надо. Не к ночи.", "Тут всё теперь к ночи."]},
	{"lines": ["Чародея-то кто-нибудь ещё видел?", "Кто видел, того не спросишь."]},
	{"lines": ["Витраж целый. Всё сгорело, а он целый.", "И замок на нём целый.", "Вот это мне и не нравится."]},
	{"until": &"village_stage_1", "lines": ["Уходить надо.", "Куда? Там лес.", "А тут что?", "А тут колодец."]},
	{"until": &"herbalist_rescued", "lines": ["Травницу так и не нашли?", "Ни живой, ни мёртвой.", "Значит, живая. Мёртвых-то нашли."]},
	{"flag": &"herbalist_rescued", "lines": ["Травница вернулась!", "Слышу. Уже рассказала, как сорок разбойников разогнала.", "Было же семеро.", "Вчера было тридцать."]},
	{"flag": &"village_stage_1", "until": &"village_stage_3", "lines": ["Леса поставили.", "Кривые.", "Зато стоят."]},
	{"flag": &"village_stage_2", "lines": ["Ночь под крышей. Первая.", "Ну и как?", "Тихо. Аж не по себе."]},
	{"flag": &"village_stage_3", "lines": ["Горн слышно.", "Пусть стучит. Под стук спится."]},
	{"flag": &"village_stage_4", "lines": ["Народу-то. Как на ярмарке.", "На ярмарке считали выручку. А тут — головы.", "И сколько?", "Больше, чем вчера."]},
	{"flag": &"smith_left", "until": &"village_stage_4", "lines": ["Кузнец-то заперся.", "Не стучи к нему. Друга хоронит.", "Так ведь некого хоронить.", "Оттого и заперся."]},
	{"flag": &"boss_smith", "lines": ["Говорят, за болотом больше не стучит.", "Кто говорит?", "Никто. В том-то и дело: тихо стало."]},
	{"flag": &"wolf_scarred", "lines": ["След у ручья. Волчий, да не волчий.", "С отметиной на морде? Парень наш его палкой.", "Палкой!", "Вот и я говорю."]},

	{"who": [&"boy", &""], "lines": ["А я зверя видел! Вот такого!", "Вчера он был поменьше.", "Так он растёт!"]},
	{"who": [&"boy", &""], "lines": ["Можно я сам топором?", "Вырасти сперва.", "А долго?", "Оглянуться не успеешь. В том и беда."]},
	{"who": [&"cook", &"boy"], "lines": ["Ты ел?", "Ел!", "Врёшь. Котёл у меня, я считаю."]},
	{"who": [&"old_man", &"boy"], "lines": ["Сядь. Не мельтеши.", "Деда, а замок взаправду хрустальный?", "Взаправду — это когда вернулся и рассказал. Никто не вернулся."]},
	{"who": [&"old_man", &"cook"], "lines": ["Соли мало.", "Соли нет совсем.", "Тогда в самый раз."]},
	{"who": [&"carpenter", &"woodcutter"], "lines": ["Сырое привёз.", "Другого лес не даёт.", "Лес нынче и сырое-то отдаёт нехотя."]},
	{"who": [&"widow", &"laundress"], "lines": ["Рубаху его оставь. Не стирай.", "Не буду. Вон, сложила отдельно.", "Спасибо."]},
	{"who": [&"trader", &""], "lines": ["Бери, отдашь потом.", "Когда потом?", "Когда будет чем. Я записываю."]},
	{"who": [&"watchman", &"shepherd"], "lines": ["Все целы?", "Одной недосчитался.", "Волк?", "Волк бы оставил кости."]},
	{"who": [&"watchman", &""], "lines": ["До темноты домой.", "Так темно уже который день.", "Вот и сидели бы дома."]},
]

## Что звучало недавно: номера в TALKS, чтобы не повторяться.
static var _recent: Array[int] = []


static func pick(a: StringName, b: StringName, rng: RandomNumberGenerator) -> Dictionary:
	var fit: Array[int] = []
	for i in TALKS.size():
		if suits(TALKS[i], a, b):
			fit.append(i)
	if fit.is_empty():
		return {}
	var fresh := fit.filter(func(i: int) -> bool: return i not in _recent)
	# Всё уже слышано — то, что звучало давнее всех.
	var at: int = fresh[rng.randi() % fresh.size()] if not fresh.is_empty() else _recent[_recent.find_custom(func(i: int) -> bool: return i in fit)]
	_recent.erase(at)
	_recent.append(at)
	var talk := TALKS[at].duplicate()
	if talk.has("who"):
		talk.who = [a, b] if _between(talk.who, a, b) else [b, a]
	return talk


static func suits(talk: Dictionary, a: StringName, b: StringName) -> bool:
	if talk.has("flag") and not GameState.has_flag(talk.flag) or talk.has("until") and GameState.has_flag(talk.until):
		return false
	if not talk.has("who"):
		return a != CHILD and b != CHILD
	return _between(talk.who, a, b) or _between(talk.who, b, a)


static func _between(who: Array, first: StringName, second: StringName) -> bool:
	return who[0] == first and (who[1] == second or who[1] == &"")
