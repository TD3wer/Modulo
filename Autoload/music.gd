extends Node

## Música de fundo que ATRAVESSA as trocas de cena (autoload "Music").
## Pedir a MESMA música que já está tocando não faz nada (não reinicia, sem corte):
## é isso que deixa o menu e a intro "seamless".

## Volume da música (0.0 = normal; negativo = mais baixo).
const VOLUME_DB: float = 0.0

var _player: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # a pausa do Rádio não corta a música
	_player = AudioStreamPlayer.new()
	_player.bus = &"Music"  # barramento criado pelo autoload AudioSettings
	_player.volume_db = VOLUME_DB
	add_child(_player)
	_player.finished.connect(_on_finished)


## Toca essa música. Se ela já está tocando, não faz nada.
func play_music(stream: AudioStream) -> void:
	if stream == null:
		return
	if _player.stream == stream and _player.playing:
		return
	_player.stream = stream
	_player.play()


func stop_music() -> void:
	_player.stop()


## Plano B: se o mp3 estiver sem Loop na importação, recomeça aqui (pode ter um respiro).
func _on_finished() -> void:
	if _player.stream != null:
		_player.play()
