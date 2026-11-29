extends Node
## Camada de entrada abstrata: teclado e toque geram os mesmos sinais.
## O jogo só escuta "stroke", "braking" e "steer".
signal stroke(side: int)  # -1 = esquerda, 1 = direita

var braking := false
var steer := 0.0  # -1..1

const SWIPE_DISTANCE := 40.0
var _swipe_acc := 0.0
var _swipe_dir := 0

func _ready() -> void:
	_add_key("paddle_left", KEY_Z)
	_add_key("paddle_right", KEY_X)
	_add_key("steer_left", KEY_LEFT)
	_add_key("steer_right", KEY_RIGHT)

func _add_key(action: String, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)

func _process(_dt: float) -> void:
	braking = Input.is_action_pressed("paddle_left") and Input.is_action_pressed("paddle_right")
	steer = Input.get_axis("steer_left", "steer_right")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("paddle_left"):
		stroke.emit(-1)
	elif event.is_action_pressed("paddle_right"):
		stroke.emit(1)
	elif event is InputEventScreenDrag:
		# Arrastar alternadamente para os lados = remar
		var d := signf(event.relative.x)
		if d == 0.0:
			return
		if int(d) != _swipe_dir:
			_swipe_dir = int(d)
			_swipe_acc = 0.0
		_swipe_acc += absf(event.relative.x)
		if _swipe_acc >= SWIPE_DISTANCE:
			_swipe_acc = 0.0
			stroke.emit(_swipe_dir)
