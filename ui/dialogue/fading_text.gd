class_name FadingText
extends DialogicNode_DialogText
## Реплика появляется целиком и плавно, а не по буквам, как её показывает сам Dialogic (автор, 2026-12-28).
## Прежняя сначала гаснет: сигнал leaving — пока она ещё на месте, её след рисует DialogueBox.

signal leaving

const APPEAR := 0.4
const LEAVE := 0.25
## Нажали, не дождавшись, — остаток проходит во столько раз быстрее.
const HURRY := 4.0

var _wait := 0.0
var _shown := 0.0
var _speed := 1.0


func reveal_text(new_text: String, keep_previous := false) -> void:
	var follows := text != ""
	if follows and not keep_previous:
		leaving.emit()
	super(new_text, keep_previous)
	visible_characters = -1
	_wait = LEAVE if follows else 0.0
	_shown = 0.0
	_speed = 1.0
	modulate.a = 0.0


func _process(delta: float) -> void:
	if Dialogic.paused:
		return
	if _wait > 0.0:
		_wait -= delta
	elif _shown < 1.0:
		_shown = minf(_shown + delta * _speed / APPEAR, 1.0)
		modulate.a = smoothstep(0.0, 1.0, _shown)
	elif revealing:
		finish_text(true)
		# Нажатие, опоздавшее на миг, реплику не пролистнёт.
		Dialogic.Inputs.block_input(ProjectSettings.get_setting("dialogic/text/advance_delay", 0.1))


func finish_text(is_organic := false) -> void:
	_wait = 0.0
	_speed = HURRY
	super(is_organic)
