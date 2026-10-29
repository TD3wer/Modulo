extends CanvasLayer

@export var heart_texture: Texture2D
## Arrasta aqui o nó Radio da Stage (Inspector do HUD dentro da Stage01).
## O contador de moral só aparece enquanto o menu de torres do rádio está aberto.
@export var radio: Node
## Texto que vem antes do número no contador (edita direto no Inspector do HUD).
@export var text_prefix: String = "Moral: "

@onready var hearts_container: HBoxContainer = $HeartsContainer
@onready var timer_label: Label = $TimerLabel
@onready var morale_label: Label = $MoraleLabel


func _ready() -> void:
	Game.life_changed.connect(_on_life_changed)
	Game.time_changed.connect(_on_time_changed)
	Game.game_over.connect(_on_game_over)
	Game.morale_changed.connect(_on_morale_changed)

	_on_life_changed(Game.life)
	_on_time_changed(Game.time_remaining)
	_on_morale_changed(Game.morale)

	morale_label.visible = false  # só aparece com o menu de torres aberto
	if radio:
		radio.tower_menu_toggled.connect(_on_tower_menu_toggled)
	else:
		push_warning("HUD: o campo 'Radio' não está preenchido no Inspector, então o contador de moral nunca vai aparecer.")


func _on_life_changed(new_life: int) -> void:
	for child in hearts_container.get_children():
		child.queue_free()

	for i in range(new_life):
		var heart := TextureRect.new()
		heart.texture = heart_texture
		heart.custom_minimum_size = heart_texture.get_size()
		hearts_container.add_child(heart)


func _on_time_changed(remaining: float) -> void:
	@warning_ignore("integer_division")
	var minutes: int = int(remaining) / 60
	var seconds: int = int(remaining) % 60
	timer_label.text = "%02d:%02d" % [minutes, seconds]


func _on_morale_changed(new_morale: int) -> void:
	morale_label.text = text_prefix + str(new_morale)


func _on_tower_menu_toggled(is_open: bool) -> void:
	morale_label.visible = is_open


func _on_game_over() -> void:
	timer_label.text = "GAME OVER"
	# TODO: tela de derrota / pausar o jogo aqui
