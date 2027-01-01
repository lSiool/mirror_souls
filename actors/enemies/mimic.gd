class_name Mimic
extends Dummy
## Мимик (§8.14): сундук, который кусается. Пока притворяется — стоит как сундук и предлагает
## «Открыть». Честные приметы: крышка едва заметно «дышит», замок тусклый — без тёплого блика
## настоящего сундука. Открыл — укус и бой. Ударил заранее (меч, стрела, нож) — мимик просыпается
## оглушённым: награда тому, кто проверяет сундуки, как и с отравленным (Chest.poisoned).
## Убит — отдаёт содержимое (отзвуки — echoes, предметы — items) и с flag_id больше не оживает.
## Первый мимик в игре не добивает (non_lethal, §5.3).

const BITE_DAMAGE := 30.0
const BITE_PUSH := 7.0
## Крышка дышит: размах (рад) и темп.
const BREATH := 0.035
const BREATH_RATE := 1.7
const LID_OPEN := -1.1
const WOKEN_LAYER := 4

## Предметы внутри (GameState.add_item); повтор id — несколько штук.
@export var items: Array[StringName] = []
## Флаг «убит»: мир запомнит, мимик не вернётся после отдыха. Пусто — возвращается, как любой враг.
@export var flag_id: StringName

## Ещё притворяется сундуком.
var disguised := true

var _lure: Lure
var _breath := 0.0
var _tint: StandardMaterial3D

@onready var lid: Node3D = $Visual/Lid
@onready var teeth: Node3D = $Visual/Lid/Teeth


## Зона «Открыть сундук» у притворяющегося мимика.
class Lure extends Interactable:
	var mimic: Mimic

	func interact(by: Player) -> void:
		mimic.opened_by(by)


func _init() -> void:
	graybox_arms = false
	dormant = true


func _ready() -> void:
	super()
	if flag_id != &"" and GameState.has_flag(flag_id):
		queue_free()
		return
	teeth.visible = false
	# Тот же сундук, что и настоящие в этой комнате; цвет замаха и ран ложится поверх.
	($Visual/Body as Node3D).visible = false
	($Visual/Lid/Mesh as Node3D).visible = false
	_tint = StandardMaterial3D.new()
	_tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for part in Chest.dress(visual, lid, owner):
		part.material_overlay = _tint
	teeth.position = Vector3(0.0, 0.0, -lid.position.z)
	# Сундук не загораживает дорогу: тело появляется, когда мимик проснулся.
	collision_layer = 0
	_lure = Lure.new()
	_lure.name = &"Lure"
	_lure.mimic = self
	_lure.prompt = "Открыть сундук"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, 4.0)
	shape.shape = box
	shape.position.y = 0.7
	_lure.add_child(shape)
	add_child(_lure)


## Герой открыл «сундук»: укус, отброс, бой.
func opened_by(by: Player) -> void:
	if not disguised:
		return
	_wake()
	Sfx.play(&"chest_open", global_position)
	if by and not by.is_dead():
		facing = signf(by.global_position.x - global_position.x) if by.global_position.x != global_position.x else facing
		by.health.take_damage(BITE_DAMAGE, non_lethal)
		by.velocity = Vector3(facing * BITE_PUSH, 3.0, 0.0)
		HitSpark.spawn(get_parent(), by.global_position + Vector3(0.0, 1.0, 0.3), Color(0.8, 0.1, 0.1), 16)
	Events.camera_shake_requested.emit(0.35, 0.25)
	# Укусил — отдёргивается: у героя есть миг, чтобы понять и встать в стойку.
	_set_state(State.RECOVER)


func _wake() -> void:
	if not disguised:
		return
	disguised = false
	teeth.visible = true
	collision_layer = WOKEN_LAYER
	if _lure:
		_lure.enabled = false
		_lure.queue_free()
		_lure = null
	_find_player()


## Ударили до открытия: просыпается потерявшим равновесие — можно бить и добивать.
func _on_hurt(hitbox: Hitbox) -> void:
	var caught := disguised
	if caught:
		_wake()
	super(hitbox)
	if caught and state != State.DEAD and not health.is_dead():
		if _player:
			facing = signf(_player.global_position.x - global_position.x)
		_set_state(State.OFF_BALANCE)


func _on_died() -> void:
	var counts := {}
	for item in items:
		counts[item] = counts.get(item, 0) + 1
	for item: StringName in counts:
		GameState.add_item(item, counts[item])
	if flag_id != &"":
		GameState.set_flag(flag_id)
	super()


## Крышка: дышит, пока притворяется; распахнута в замахе, щёлкает в ударе.
func _update_extra(delta: float) -> void:
	_lid(delta)
	var c := _material.albedo_color
	var away := absf(c.r - body_color.r) + absf(c.g - body_color.g) + absf(c.b - body_color.b)
	_tint.albedo_color = Color(c, clampf(away, 0.0, 0.55))


func _physics_process(delta: float) -> void:
	super(delta)
	# Спящего базовый класс не анимирует — крышка дышит здесь.
	if state == State.DORMANT:
		_lid(delta)


func _lid(delta: float) -> void:
	var want := 0.0
	if disguised:
		_breath += delta
		want = -BREATH * (0.5 + 0.5 * sin(_breath * BREATH_RATE))
	else:
		match state:
			State.WINDUP, State.OFF_BALANCE, State.STAGGER, State.KNOCKDOWN, State.CRITICAL_HIT:
				want = LID_OPEN
			State.ATTACK:
				want = 0.0
			State.DEAD:
				want = LID_OPEN * 1.4
			_:
				want = LID_OPEN * 0.35
	lid.rotation.x = lerpf(lid.rotation.x, want, minf(1.0, delta * (30.0 if state == State.ATTACK else 10.0)))
