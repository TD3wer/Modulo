extends Node

## Coloque este nó em qualquer cena e escolha a música no Inspector.
## Ao entrar na cena ele pede a música pro autoload Music. Se a cena anterior
## já estava tocando a mesma, ela continua sem reiniciar.
@export var music: AudioStream


func _ready() -> void:
	Music.play_music(music)