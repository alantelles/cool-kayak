extends Node2D
## Física do caiaque. heading = 0 aponta para cima (-Y); positivo gira para a direita.
@export var input: Node
@export var show_shape := true      # false na versão pseudo-3D (a fase desenha o caiaque)
@export var self_align := 0.0       # quanto o casco volta a apontar para frente (rad/s)
@export var limit_heading := true   # false no mar aberto (pode girar 360°)

const MAX_SPEED := 80.0
const WATER_DRAG := 0.25
const BRAKE_DRAG := 1.8
const STROKE_IMPULSE := 15.0
const SAME_SIDE_PENALTY := 0.3
const FAST_INTERVAL := 0.35         # remada mais rápida que isso = força máxima
const SLOW_INTERVAL := 1.6          # mais lenta que isso = força mínima
const TURN_ACCEL := 2.5
const TURN_DRAG := 1.6
const MAX_TURN := 0.9

var speed := 0.0
var heading := 0.0
var turn_vel := 0.0
var drift := Vector2.ZERO           # empurrão externo (ondas, batidas)
var stun := 0.0                     # tempo sem conseguir remar após uma batida
var tangle_time := 0.0              # tempo com algas embaraçadas no remo
var _last_side := 0
var _last_time := -10.0
var paddle_anim := 0.0              # -1..1, remada animada

func _ready() -> void:
	input.stroke.connect(_on_stroke)

func _on_stroke(side: int) -> void:
	if stun > 0.0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var interval := now - _last_time
	var strength := remap(clampf(interval, FAST_INTERVAL, SLOW_INTERVAL), SLOW_INTERVAL, FAST_INTERVAL, 0.3, 1.0)
	if side == _last_side:
		strength *= SAME_SIDE_PENALTY
	if tangle_time > 0.0:
		strength *= 0.45
	var max_spd := MAX_SPEED * (0.55 if tangle_time > 0.0 else 1.0)
	speed = minf(speed + STROKE_IMPULSE * strength, max_spd)
	turn_vel += -side * 0.04 * strength   # remar de um lado gira levemente para o outro
	_last_side = side
	_last_time = now
	paddle_anim = side

func _physics_process(dt: float) -> void:
	stun = maxf(stun - dt, 0.0)
	tangle_time = maxf(tangle_time - dt, 0.0)
	var drag := BRAKE_DRAG if input.braking else (WATER_DRAG * (1.7 if tangle_time > 0.0 else 1.0))
	speed = move_toward(speed, 0.0, speed * drag * dt + 1.0 * dt)
	turn_vel += input.steer * TURN_ACCEL * dt
	turn_vel = clampf(turn_vel, -MAX_TURN, MAX_TURN)
	turn_vel = move_toward(turn_vel, 0.0, TURN_DRAG * dt)
	heading += turn_vel * dt * (0.4 + clampf(speed / 40.0, 0.0, 1.0))
	heading = move_toward(heading, 0.0, self_align * dt)
	if limit_heading:
		heading = clampf(heading, -1.3, 1.3)
	else:
		heading = wrapf(heading, -PI, PI)
	drift = drift.limit_length(45.0)
	position += Vector2.UP.rotated(heading) * speed * dt + drift * dt
	drift = drift.move_toward(Vector2.ZERO, 25.0 * dt + drift.length() * 0.8 * dt)
	paddle_anim = move_toward(paddle_anim, 0.0, dt * 1.8)   # remada lenta, ~0,55 s
	rotation = heading
	queue_redraw()

func bump(strength := 0.7) -> void:
	speed *= (1.0 - strength)
	turn_vel += randf_range(-1.0, 1.0)
	stun = 0.6

func _draw() -> void:
	if not show_shape:
		return
	draw_colored_polygon(PackedVector2Array([Vector2(0,-16), Vector2(5,-6), Vector2(5,10), Vector2(0,15), Vector2(-5,10), Vector2(-5,-6)]), Color("e8a33d"))
	draw_circle(Vector2(0, 0), 3.5, Color("3b5bdb"))
	var tilt := paddle_anim * 6.0
	draw_line(Vector2(-12, -tilt), Vector2(12, tilt), Color("5c3d1e"), 1.5)
