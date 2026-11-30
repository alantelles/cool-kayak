extends Control
## Tela de opções do jogo.

@onready var dist_btn: Button = $Center/VBox/DistButton
@onready var back_btn: Button = $Center/VBox/BackButton

func _ready() -> void:
	MusicPlayer.play_menu()
	dist_btn.pressed.connect(_toggle_distance)
	back_btn.pressed.connect(_on_back)
	dist_btn.grab_focus()
	_refresh()

func _toggle_distance() -> void:
	GameData.fast_distance = not GameData.fast_distance
	_refresh()

func _refresh() -> void:
	dist_btn.text = "Distância: 2x (Rápida)" if GameData.fast_distance else "Distância: 1x (Normal)"

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back()

func _on_back() -> void:
	get_tree().change_scene_to_file("res://scenes/title.tscn")
