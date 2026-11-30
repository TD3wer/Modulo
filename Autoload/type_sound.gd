extends Node

## Som de digitação do jogo inteiro (autoload "TypeSound").
## UM único player: cada batida CORTA a anterior (nada de batidas simultâneas) e é cortada
## sozinha depois de strike_seconds, pra soar como um "tuc" e acabou.
## Espaço e quebra de linha ficam em silêncio.

## Batidas das letras comuns: uma é sorteada a cada letra, sem repetir a anterior.
@export var strike_sounds: Array[AudioStream] = []
## Batida da ÚLTIMA letra de cada palavra.
@export var last_strike_sound: AudioStream
## Quanto tempo cada batida toca antes de ser cortada (segundos). Ajuste de ouvido.
@export var strike_seconds: float = 0.2
@export var pitch_min: float = 0.9
@export var pitch_max: float = 1.1
@export var volume_db: float = 0.0

var _player: AudioStreamPlayer
var _last_index: int = -1
var _strike_id: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # digita mesmo com o Rádio pausando a árvore
	_player = AudioStreamPlayer.new()
	_player.volume_db = volume_db
	add_child(_player)


## Chame logo DEPOIS de mostrar letras novas num RichTextLabel.
## previous_visible = quantas letras estavam visíveis ANTES (get_visible_characters()).
## Toca UMA batida: a de fim de palavra se alguma letra nova fechou uma palavra.
func on_reveal(label: RichTextLabel, previous_visible: int) -> void:
	var total: int = label.get_total_character_count()
	var now: int = label.get_visible_characters()
	if now < 0:  # -1 = texto inteiro visível
		now = total
	if previous_visible < 0:
		previous_visible = total
	if now <= previous_visible:
		return

	var parsed: String = label.get_parsed_text()
	var any_letter: bool = false
	var any_word_end: bool = false
	for i in range(previous_visible, mini(now, parsed.length())):
		if _is_blank(parsed[i]):
			continue
		any_letter = true
		if i + 1 >= parsed.length() or _is_blank(parsed[i + 1]):
			any_word_end = true

	if any_letter:
		_strike(any_word_end)


## Toca uma batida de teste (o painel de Som usa isso pra você ouvir o nível dos efeitos).
func preview() -> void:
	_strike(false)


func _is_blank(character: String) -> bool:
	return character.strip_edges().is_empty()


func _strike(word_end: bool) -> void:
	var stream: AudioStream = null
	if word_end and last_strike_sound != null:
		stream = last_strike_sound
	elif not strike_sounds.is_empty():
		var index: int = randi() % strike_sounds.size()
		if strike_sounds.size() > 1 and index == _last_index:
			index = (index + 1) % strike_sounds.size()
		_last_index = index
		stream = strike_sounds[index]
	if stream == null:
		return

	_player.stream = stream
	_player.pitch_scale = randf_range(pitch_min, pitch_max)
	_player.play()  # play() recomeça do zero: corta a batida anterior

	_strike_id += 1
	var my_id: int = _strike_id
	await get_tree().create_timer(strike_seconds).timeout
	if my_id == _strike_id:  # nenhuma batida mais nova começou: corta esta
		_player.stop()
