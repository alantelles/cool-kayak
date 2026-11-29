extends Node2D
## Fase protótipo: rio vertical com margens, obstáculos e linha de chegada.
const RIVER_HALF := 70.0
const COURSE_LENGTH := 3000.0

@onready var kayak: Node2D = $Kayak
@onready var cam: Camera2D = $Camera2D
@onready var hud: Label = $HUD/Label

var obstacles: Array[Dictionary] = []  # {pos, radius, color, vel}
var elapsed := 0.0
var finished := false
var bumps := 0
var _cooldown := 0.0

func _ready() -> void:
	seed(42)
	kayak.position = Vector2(0, 0)
	var y := -150.0
	while y > -COURSE_LENGTH:
		var kind := randi() % 3
		var x := randf_range(-RIVER_HALF + 12, RIVER_HALF - 12)
		match kind:
			0: obstacles.append({pos = Vector2(x, y), radius = 6.0, color = Color("f4a6a6"), vel = Vector2.ZERO})  # banhista
			1: obstacles.append({pos = Vector2(x, y), radius = 8.0, color = Color("8ecae6"), vel = Vector2(randf_range(-12, 12), 0)})  # caiaque
			2: obstacles.append({pos = Vector2(x, y), radius = 10.0, color = Color("ffffff"), vel = Vector2(0, randf_range(-10, 10))})  # barco
		y -= randf_range(70, 160)

func _physics_process(dt: float) -> void:
	if not finished:
		elapsed += dt
	_cooldown -= dt
	for o in obstacles:
		o.pos += o.vel * dt
		if absf(o.pos.x) > RIVER_HALF - 10:
			o.vel.x = -o.vel.x
		if _cooldown <= 0.0 and o.pos.distance_to(kayak.position) < o.radius + 7.0:
			kayak.bump()
			bumps += 1
			_cooldown = 0.6
	# Margens
	if absf(kayak.position.x) > RIVER_HALF - 6:
		kayak.position.x = signf(kayak.position.x) * (RIVER_HALF - 6)
		kayak.speed *= 0.97
	if -kayak.position.y >= COURSE_LENGTH and not finished:
		finished = true
	cam.position = Vector2(0, kayak.position.y - 40)
	var dist := clampi(int(-kayak.position.y / COURSE_LENGTH * 100.0), 0, 100)
	hud.text = "Tempo %.1fs   Progresso %d%%   Batidas %d" % [elapsed, dist, bumps]
	if finished:
		hud.text += "\nChegou! Z/X para continuar"
	queue_redraw()

func _draw() -> void:
	var top := cam.position.y - 130
	draw_rect(Rect2(-RIVER_HALF, top, RIVER_HALF * 2, 260), Color("4fa3d9"))
	draw_rect(Rect2(-300, top, 300 - RIVER_HALF, 260), Color("6ab04c"))
	draw_rect(Rect2(RIVER_HALF, top, 300, 260), Color("6ab04c"))
	# Ondinhas fixas para dar sensação de movimento
	for i in range(int(top / 24) - 1, int(top / 24) + 12):
		draw_line(Vector2(-30 + (i * 37) % 60, i * 24), Vector2(-20 + (i * 37) % 60, i * 24), Color("7cc0ee"), 1.0)
	draw_rect(Rect2(-RIVER_HALF, -COURSE_LENGTH, RIVER_HALF * 2, 4), Color.WHITE)
	for o in obstacles:
		draw_circle(o.pos, o.radius, o.color)
