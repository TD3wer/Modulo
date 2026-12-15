extends Node

## Volume do jogo (autoload "AudioSettings"). Deixe ele PRIMEIRO na lista de autoloads.
##  - Cria os barramentos "Music" e "SFX" (filhos do Master) se eles não existirem.
##  - Todo AudioStreamPlayer/2D que aparecer no jogo e estiver no Master vai pro SFX
##    automaticamente (a música escolhe o "Music" sozinha, ver music.gd).
##  - Guarda os volumes em user://settings.cfg e abre o painel de Som (open_panel()).

const SETTINGS_PATH: String = "user://settings.cfg"
const FONT_PATH: String = "res://Assets/pixel_operator/PixelOperator8.ttf"

## Ajuste fixo de cada barramento (em dB), antes do controle do jogador.
## É aqui que se deixa "tudo num nível parão": música mais baixa que efeitos, por exemplo.
const BASE_DB: Dictionary = {
	&"Master": 0.0,
	&"Music": -10.0,  # as 3 músicas vêm masterizadas a -9 a -11 LUFS (altas demais pra um jogo)
	&"SFX": 0.0,
}

# Volume escolhido pelo jogador em cada barramento (0.0 a 1.0).
var _volumes: Dictionary = {&"Master": 1.0, &"Music": 1.0, &"SFX": 1.0}
var _panel: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus(&"Music")
	_ensure_bus(&"SFX")
	_load_settings()
	for bus in _volumes:
		_apply(bus)

	# Tudo que já existe e tudo que nascer daqui pra frente.
	_route_existing(get_tree().root)
	get_tree().node_added.connect(_route_node)


# ---------------------------------------------------------------- API

func get_volume(bus: StringName) -> float:
	return _volumes.get(bus, 1.0)


func set_volume(bus: StringName, linear: float) -> void:
	_volumes[bus] = clampf(linear, 0.0, 1.0)
	_apply(bus)


func save_settings() -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)  # preserva outras seções futuras (erro se não existir é normal)
	for bus in _volumes:
		config.set_value("audio", String(bus), _volumes[bus])
	var err: int = config.save(SETTINGS_PATH)
	if err != OK:
		push_warning("AudioSettings: não consegui salvar %s (erro %d)." % [SETTINGS_PATH, err])


# ---------------------------------------------------------------- barramentos

func _ensure_bus(bus_name: StringName) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var index: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, &"Master")


func _apply(bus: StringName) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	if index == -1:
		return
	var linear: float = _volumes[bus]
	AudioServer.set_bus_mute(index, linear <= 0.001)
	AudioServer.set_bus_volume_db(index, float(BASE_DB[bus]) + linear_to_db(maxf(linear, 0.001)))


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return  # primeira vez: fica tudo em 100%
	for bus in _volumes:
		_volumes[bus] = clampf(float(config.get_value("audio", String(bus), 1.0)), 0.0, 1.0)


func _route_existing(node: Node) -> void:
	_route_node(node)
	for child in node.get_children():
		_route_existing(child)


func _route_node(node: Node) -> void:
	if (node is AudioStreamPlayer or node is AudioStreamPlayer2D) and node.bus == &"Master":
		node.bus = &"SFX"


# ---------------------------------------------------------------- painel de Som

func open_panel() -> void:
	if _panel != null:
		return

	_panel = CanvasLayer.new()
	_panel.layer = 95
	_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(_panel)

	var root := Control.new()
	root.theme = make_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP  # engole o mouse: nada atrás do painel é clicável
	_panel.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var box := PanelContainer.new()
	center.add_child(box)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 8)
	box.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)

	var title := Label.new()
	title.text = "Som"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	var first_slider: HSlider = _add_row(column, "Geral", &"Master")
	_add_row(column, "Música", &"Music")
	_add_row(column, "Efeitos", &"SFX")

	var close_button := Button.new()
	close_button.text = "Voltar"
	close_button.pressed.connect(close_panel)
	column.add_child(close_button)

	first_slider.grab_focus()  # dá pra mexer só com teclado: ← → mudam, Esc volta


func close_panel() -> void:
	if _panel == null:
		return
	save_settings()
	_panel.queue_free()
	_panel = null


func is_panel_open() -> bool:
	return _panel != null


func _unhandled_input(event: InputEvent) -> void:
	if _panel != null and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_panel()


func _add_row(column: VBoxContainer, text: String, bus: StringName) -> HSlider:
	var row := HBoxContainer.new()
	column.add_child(row)

	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(52.0, 0.0)
	row.add_child(label)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = get_volume(bus)
	slider.custom_minimum_size = Vector2(110.0, 8.0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(value: float) -> void:
		set_volume(bus, value)
		if bus != &"Music":
			TypeSound.preview()  # uma batida de teste pra ouvir o nível
	)
	slider.drag_ended.connect(func(_changed: bool) -> void: save_settings())
	row.add_child(slider)
	return slider


## Tema pixel dos painéis: fonte do jogo e slider fininho (o padrão do Godot é grande demais num canvas 320x180).
## Também usado pelo menu de pausa (pause_button.gd).
func make_theme() -> Theme:
	var theme := Theme.new()
	var font: Font = load(FONT_PATH)
	if font != null:
		theme.default_font = font
	theme.default_font_size = 8

	var grabber_image := Image.create_empty(4, 8, false, Image.FORMAT_RGBA8)
	grabber_image.fill(Color.WHITE)
	var grabber: ImageTexture = ImageTexture.create_from_image(grabber_image)
	theme.set_icon("grabber", "HSlider", grabber)
	theme.set_icon("grabber_highlight", "HSlider", grabber)
	theme.set_icon("grabber_disabled", "HSlider", grabber)

	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.25, 0.25, 0.25)
	track.content_margin_top = 1.0
	track.content_margin_bottom = 1.0
	theme.set_stylebox("slider", "HSlider", track)

	var filled := StyleBoxFlat.new()
	filled.bg_color = Color(0.85, 0.85, 0.85)
	filled.content_margin_top = 1.0
	filled.content_margin_bottom = 1.0
	theme.set_stylebox("grabber_area", "HSlider", filled)
	theme.set_stylebox("grabber_area_highlight", "HSlider", filled)
	return theme
