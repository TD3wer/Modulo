extends Button

## Anexe este script num botão (ex.: ConfigButton do menu). Ao clicar, abre o painel de Som.


func _ready() -> void:
	pressed.connect(AudioSettings.open_panel)
