extends AudioStreamPlayer
## Gerenciador global de música em loop (Autoload).

const MAIN_MUSIC := "res://audio/music/Cool Kayak main Menu.ogg"
const MAIN_LOOP_OFFSET := 1.538


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var musica := load(MAIN_MUSIC) as AudioStreamOggVorbis
	if musica == null:
		return
	musica.loop = true
	musica.loop_offset = MAIN_LOOP_OFFSET
	stream = musica
	volume_db = -6.0
	play()
