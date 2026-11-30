extends AudioStreamPlayer
## Gerenciador global de música em loop (Autoload).

const MAIN_MUSIC := "res://audio/music/Cool Kayak main Menu.ogg"
const MAIN_LOOP_OFFSET := 1.538

const RIDE_MUSIC := "res://audio/music/Cool Kayak day Ride.ogg"
const RIDE_LOOP_OFFSET := 42.253

var _current_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	volume_db = -6.0


func play_menu() -> void:
	_play_track(MAIN_MUSIC, MAIN_LOOP_OFFSET)


func play_ride() -> void:
	_play_track(RIDE_MUSIC, RIDE_LOOP_OFFSET)


func stop_music() -> void:
	_current_path = ""
	stop()


func _play_track(path: String, loop_offset: float) -> void:
	if _current_path == path and playing:
		return
	var musica := load(path) as AudioStreamOggVorbis
	if musica == null:
		return
	musica.loop = true
	musica.loop_offset = loop_offset
	_current_path = path
	stream = musica
	play()
