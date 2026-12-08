extends Node
## Конец первой сцены (§9.2): бой мальчишки с оборотнем нельзя выиграть, но можно пережить.
## Герой обессилел, или зверь ранен настолько, что остаётся отметина, или бой просто затянулся —
## катсцена на движке: зверь с прыжка валит героя и рвёт, но слышит зов из леса, замирает и уходит.
## Герой жив, но теряет сознание и приходит в себя, когда огонь стих.

const FIRE_OUT: StringName = &"fire_out"
## Сумел ранить зверя палкой. Зверь запомнит: пригодится при новой встрече.
const SCARRED: StringName = &"wolf_scarred"
const SCAR_AT := 0.5
const FIGHT_LIMIT := 90.0
const HOWL_DB := -4.0
## Камера в сцене чуть ближе обычного.
const CLOSE_UP := 0.72
## Сколько зверь слушает зов и сколько герой ещё видит, как он уходит.
const LISTEN_TIME := 1.8
const FADE_AFTER_FLEE := 1.3

var _done := false
var _time := 0.0
var _wolf: Werewolf
var _player: Player


func _ready() -> void:
	if GameState.has_flag(FIRE_OUT):
		set_process(false)
		return
	_wolf = owner.get_node("Objects/Werewolf") as Werewolf
	_player = get_tree().get_first_node_in_group("player") as Player
	_wolf.health.changed.connect(_on_wolf_health)
	_player.health_changed.connect(_on_hero_health)


func _process(delta: float) -> void:
	if not _done and _wolf.engaged:
		_time += delta
		if _time >= FIGHT_LIMIT:
			_finish(false)


func _on_hero_health(current: float, _maximum: float) -> void:
	if current <= 1.0 and not _done:
		_finish(false)


func _on_wolf_health(current: float, maximum: float) -> void:
	if current <= maximum * SCAR_AT and not _done:
		_finish(true)


func _finish(scarred: bool) -> void:
	_done = true
	var rooms := owner.get_parent() as RoomManager
	# Сцена срочная (конец боя): шаги — общие (Cutscene, §9).
	var cut := Cutscene.begin(self, &"square_wolf", false, &"", true)
	cut.bars(true)
	cut.zoom(CLOSE_UP, 1.2)
	if scarred:
		GameState.set_flag(SCARRED)
		cut.say("На морде зверя остаётся отметина от палки.")
	# Бой окончен: герой замер на земле, лицом к зверю, больше его ничто не ранит.
	cut.freeze()
	_player.hurtbox.invulnerable = true
	cut.face(_wolf.global_position)
	await _wolf.maul(_player)
	_wolf.heed_call()
	Sfx.play_ui(&"distant_howl", HOWL_DB)
	cut.say("Из леса доносится зов. Зверь замирает и поднимает морду.")
	await cut.wait(LISTEN_TIME)
	_wolf.flee()
	cut.say("Зверь уходит в лес. В глазах темнеет…")
	await cut.wait(FADE_AFTER_FLEE)
	# Дальше ведёт wake_up: затемнение, новая комната, герой и кадр — его.
	cut.end(false)
	rooms.wake_up(FIRE_OUT, ^"Spawns/AfterWolf", "Огонь стих. Деревня молчит.")
