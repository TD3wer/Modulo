extends CanvasLayer

## Botão de pausa no canto superior direito + tela de pausa. Coloque UM nó com este
## script na Stage 1. O sprite é um BLOCO BRANCO de placeholder: quando tiver o sprite,
## salve em res://Assets/Prompts/pause.png (ver input_prompt.gd).

## Distância do botão até a borda de cima e a da direita (pixels do jogo).
@export var margin: int = 4

var _button: TextureButton
var _menu: Control
var _paused_by_us: bool = false


func _ready() -> void:
	layer = 60  # acima do HUD e do Rádio; abaixo do painel de Som (95) e do EyeBlink (100)
	process_mode = Node.PROCESS_MODE_ALWAYS  # precisa funcionar com a árvore pausada

	_button = TextureButton.new()
	# pause.png = normal; pause_hover.png = com o mouse em cima. Se só um dos dois existir, ele vale pros dois.
	var normal: Texture2D = InputPrompt.find_icon("pause")
	var hover: Texture2D = InputPrompt.find_icon("pause_hover")
	if normal == null:
		normal = hover if hover != null else InputPrompt.load_icon("pause", Vector2i(10, 10))
	if hover == null:
		hover = normal
	_button.texture_normal = normal
	_button.texture_hover = hover
	_button.focus_mode = Control.FOCUS_NONE
	_button.pressed.connect(_pause)
	add_child(_button)
	_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, margin)


func _pause() -> void:
	if get_tree().paused:
		return  # o Rádio já pausou (conversa em andamento): não mexe nessa pausa
	get_tree().paused = true
	_paused_by_us = true
	_button.hide()
	_show_menu()


func _resume() -> void:
	if _menu != null:
		_menu.queue_free()
		_menu = null
	_button.show()
	if _paused_by_us:
		_paused_by_us = false
		get_tree().paused = false


func _show_menu() -> void:
	_menu = Control.new()
	_menu.theme = AudioSettings.make_theme()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.mouse_filter = Control.MOUSE_FILTER_STOP  # engole o mouse: o jogo atrás fica parado
	add_child(_menu)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(center)

	var box := PanelContainer.new()
	center.add_child(box)

	var margin_box := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin_box.add_theme_constant_override(side, 8)
	box.add_child(margin_box)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin_box.add_child(column)

	var title := Label.new()
	title.text = "Pausado"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	var continue_button := Button.new()
	continue_button.text = "Continuar"
	continue_button.pressed.connect(_resume)
	column.add_child(continue_button)

	var sound_button := Button.new()
	sound_button.text = "Som"
	sound_button.pressed.connect(AudioSettings.open_panel)
	column.add_child(sound_button)

	continue_button.grab_focus()  # Enter continua o jogo; Esc também


func _unhandled_input(event: InputEvent) -> void:
	if _menu == null or not event.is_action_pressed("ui_cancel"):
		return
	if AudioSettings.is_panel_open():
		return  # o Esc é do painel de Som (ele fecha só ele)
	get_viewport().set_input_as_handled()
	_resume()


func _exit_tree() -> void:
	# Se a cena trocar com a pausa nossa ligada, não deixa a próxima cena nascer pausada.
	if _paused_by_us and is_inside_tree():
		_paused_by_us = false
		get_tree().paused = false
