class_name InputPrompt
extends TextureRect

## Ícone de "tecla/botão" (prompt de entrada) do jogo.
## Procura res://Assets/Prompts/<icon_name>.png; se esse arquivo não existir, usa um
## BLOCO BRANCO de placeholder. Quando você tiver o sprite, é só salvar o PNG com o nome
## certo nessa pasta (enter.png, pause.png, ...): não precisa mexer em cena nem em código.

const FOLDER: String = "res://Assets/Prompts/"
const PLACEHOLDER_SIZE: Vector2i = Vector2i(12, 8)

## Nome do arquivo (sem .png) na pasta de prompts.
@export var icon_name: String = "enter"
## Pisca devagar pra chamar atenção.
@export var pulse: bool = true


func _ready() -> void:
	texture = load_icon(icon_name, PLACEHOLDER_SIZE)
	stretch_mode = TextureRect.STRETCH_KEEP
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if pulse:
		var tween: Tween = create_tween().set_loops()
		tween.tween_property(self, "modulate:a", 0.45, 0.6)
		tween.tween_property(self, "modulate:a", 1.0, 0.6)


## Devolve o ícone <name>.png da pasta de prompts, ou null se esse arquivo não existir.
static func find_icon(icon: String) -> Texture2D:
	var path: String = FOLDER + icon + ".png"
	return load(path) if ResourceLoader.exists(path) else null


## Devolve o ícone <name>.png da pasta de prompts, ou um bloco branco do tamanho dado.
static func load_icon(icon: String, placeholder_size: Vector2i) -> Texture2D:
	var path: String = FOLDER + icon + ".png"
	if ResourceLoader.exists(path):
		return load(path)
	var image := Image.create_empty(placeholder_size.x, placeholder_size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	return ImageTexture.create_from_image(image)
