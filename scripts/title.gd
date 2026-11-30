extends Control
## Tela inicial com Start e Opções.

func _ready() -> void:
	MusicPlayer.play_menu()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	$Center/VBox/StartButton.grab_focus()
	$Center/VBox/StartButton.pressed.connect(_on_start)
	$Center/VBox/OptionsButton.pressed.connect(_on_options)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_Z, KEY_X]:
		if $Center/VBox/OptionsButton.has_focus():
			_on_options()
		else:
			_on_start()

func _on_start() -> void:
	get_tree().change_scene_to_file("res://scenes/route_select.tscn")

func _on_options() -> void:
	get_tree().change_scene_to_file("res://scenes/options.tscn")
