extends CanvasLayer

## Piscada de olhos da fase (UM nó só, na Stage 1):
##  - ao CARREGAR a cena: a tela começa preta e as pálpebras abrem aos poucos ("acordando");
##  - quando a fase TERMINA (Game.stage_finished): o contrário, os olhos fecham aos poucos
##    até a tela ficar preta (e fica preta até a cena trocar).
## Enquanto uma das duas animações roda, o mouse fica bloqueado.

# Abrir. Cada passo: [quanto fica aberto (0 a 1), tempo abrindo, tempo parado aberto,
#                     tempo fechando, tempo parado fechado]. O último passo não fecha de novo.
const OPEN_STEPS: Array = [
	[0.30, 0.9, 0.35, 0.15, 0.45],
	[0.65, 0.8, 0.30, 0.15, 0.30],
	[1.00, 1.2, 0.00, 0.00, 0.00],
]

# Fechar. Cada passo: [aberto no fim do passo (0 a 1), tempo, tempo parado depois].
# As "reaberturas" curtas (0.80 e 0.40) são a pálpebra lutando contra o sono.
const CLOSE_STEPS: Array = [
	[0.55, 1.00, 0.00],
	[0.80, 0.20, 0.20],
	[0.25, 0.90, 0.00],
	[0.40, 0.20, 0.15],
	[0.00, 0.70, 0.00],
]

var _blocker: Control
var _top: ColorRect
var _bottom: ColorRect
var _screen: Vector2
var _tween: Tween


func _ready() -> void:
	layer = 100  # acima de HUD, Rádio e de tudo
	process_mode = Node.PROCESS_MODE_ALWAYS
	_screen = get_viewport().get_visible_rect().size

	# Cobre a tela inteira e engole o mouse enquanto uma animação roda.
	_blocker = Control.new()
	_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_blocker)

	_top = _make_lid(_blocker)
	_bottom = _make_lid(_blocker)

	Game.stage_finished.connect(_play_close)
	_play_open()


func _make_lid(parent: Control) -> ColorRect:
	var lid := ColorRect.new()
	lid.color = Color.BLACK
	lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lid)
	return lid


func _play_open() -> void:
	_set_openness(0.0)  # começa de olhos fechados (tela preta)

	_tween = create_tween()
	var current: float = 0.0
	for step in OPEN_STEPS:
		var target: float = step[0]
		_tween.tween_method(_set_openness, current, target, step[1]) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)  # abre devagar, suave no fim
		if step[2] > 0.0:
			_tween.tween_interval(step[2])
		if step[3] > 0.0:
			_tween.tween_method(_set_openness, target, 0.0, step[3]) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)  # fecha rápido
			current = 0.0
			if step[4] > 0.0:
				_tween.tween_interval(step[4])
		else:
			current = target
	_tween.tween_callback(_blocker.hide)  # terminou: libera o mouse


func _play_close() -> void:
	if _tween:
		_tween.kill()
	_blocker.show()
	_set_openness(1.0)  # começa de olhos abertos

	_tween = create_tween()
	var current: float = 1.0
	for step in CLOSE_STEPS:
		var target: float = step[0]
		var motion := _tween.tween_method(_set_openness, current, target, step[1])
		if target < current:
			motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)  # pálpebra pesando
		else:
			motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)  # reabre rapidinho
		if step[2] > 0.0:
			_tween.tween_interval(step[2])
		current = target
	# Fica preta até o Game trocar de cena (o bloqueio de mouse também fica).


## openness: 0.0 = pálpebras fechadas (tela preta), 1.0 = totalmente abertas.
func _set_openness(openness: float) -> void:
	var lid_height: float = (_screen.y / 2.0) * (1.0 - clampf(openness, 0.0, 1.0))
	_top.position = Vector2.ZERO
	_top.size = Vector2(_screen.x, lid_height)
	_bottom.position = Vector2(0.0, _screen.y - lid_height)
	_bottom.size = Vector2(_screen.x, lid_height)
