extends Control
## Tela de escolha de viagem sobre o mapa da baía.

@onready var map_rect: TextureRect = $MapFrame/MapRect
@onready var overlay: Control = $MapFrame/MapRect/Overlay
@onready var info_label: Label = $Bottom/Row/InfoLabel
@onready var prev_btn: Button = $Bottom/Row/PrevBtn
@onready var next_btn: Button = $Bottom/Row/NextBtn
@onready var go_btn: Button = $Bottom/GoBtn

func _ready() -> void:
	MusicPlayer.stop_music()
	overlay.draw.connect(_draw_overlay)
	prev_btn.pressed.connect(func(): _shift(-1))
	next_btn.pressed.connect(func(): _shift(1))
	go_btn.pressed.connect(_start_trip)
	overlay.gui_input.connect(_on_map_input)
	_refresh()

func _shift(delta: int) -> void:
	GameData.selected_index = posmod(GameData.selected_index + delta, GameData.ROUTES.size())
	_refresh()

func _refresh() -> void:
	var r := GameData.current_route()
	var km: float = r.distance_m / 1000.0
	info_label.text = "%s  (%.1f km)" % [r.name, km]
	overlay.queue_redraw()

func _draw_overlay() -> void:
	var sz := overlay.size
	for i in GameData.ROUTES.size():
		var r: Dictionary = GameData.ROUTES[i]
		var a: Vector2 = r.from * sz
		var b: Vector2 = r.to * sz
		var sel := (i == GameData.selected_index)
		if not sel:
			overlay.draw_dashed_line(a, b, Color(1, 1, 1, 0.45), 1.0, 3.0)
			overlay.draw_circle((a + b) * 0.5, 2.5, Color(1, 1, 1, 0.65))
	var cur := GameData.current_route()
	var ca: Vector2 = cur.from * sz
	var cb: Vector2 = cur.to * sz
	overlay.draw_line(ca, cb, Color(1.0, 0.85, 0.2, 0.95), 2.5)
	overlay.draw_circle(ca, 3.5, Color(0.2, 0.95, 0.45))
	overlay.draw_circle(cb, 3.5, Color(1.0, 0.3, 0.25))

func _on_map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var uv: Vector2 = event.position / overlay.size
		var best := GameData.selected_index
		var best_d := 999.0
		for i in GameData.ROUTES.size():
			var r: Dictionary = GameData.ROUTES[i]
			var mid: Vector2 = (r.from + r.to) * 0.5
			var d := uv.distance_to(mid)
			if d < best_d:
				best_d = d
				best = i
		GameData.selected_index = best
		_refresh()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
		_shift(-1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
		_shift(1)
	elif event.is_action_pressed("ui_accept") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_Z, KEY_X, KEY_ENTER, KEY_SPACE]):
		_start_trip()
	elif event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://scenes/title.tscn")

func _start_trip() -> void:
	get_tree().change_scene_to_file("res://scenes/main3d.tscn")
