extends CanvasLayer

## Piscada de "acordando": a tela começa preta e as pálpebras abrem aos poucos,
## com algumas piscadas no meio. Enquanto dura, bloqueia o mouse (ninguém clica no
## Rádio antes dos olhos abrirem). Quando termina, se apaga sozinha.
## Coloque UM nó com este script na Stage 1 (ele toca assim que a cena carrega).

# Cada passo: [quanto fica aberto (0 a 1), tempo abrindo, tempo parado aberto,
#              tempo fechando, tempo parado fechado]. O último passo não fecha de novo.
const STEPS: Array = [
	[0.30, 0.9, 0.35, 0.15, 0.45],
	[0.65, 0.8, 0.30, 0.15, 0.30],
	[1.00, 1.2, 0.00, 0.00, 0.00],
]

var _top: ColorRect
var _bottom: ColorRect
var _screen: Vector2


func _ready() -> void:
	layer = 100  # acima de HUD, Rádio e de tudo
	process_mode = Node.PROCESS_MODE_ALWAYS
	_screen = get_viewport().get_visible_rect().size

	# Cobre a tela inteira e engole o mouse até acabar.
	var blocker := Control.new()
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(blocker)

	_top = _make_lid(blocker)
	_bottom = _make_lid(blocker)
	_set_openness(0.0)  # começa de olhos fechados (tela preta)

	var tween: Tween = create_tween()
	var current: float = 0.0
	for step in STEPS:
		var target: float = step[0]
		tween.tween_method(_set_openness, current, target, step[1]) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)  # abre devagar, suave no fim
		if step[2] > 0.0:
			tween.tween_interval(step[2])
		if step[3] > 0.0:
			tween.tween_method(_set_openness, target, 0.0, step[3]) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)  # fecha rápido
			current = 0.0
			if step[4] > 0.0:
				tween.tween_interval(step[4])
		else:
			current = target
	tween.tween_callback(queue_free)


func _make_lid(parent: Control) -> ColorRect:
	var lid := ColorRect.new()
	lid.color = Color.BLACK
	lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lid)
	return lid


## openness: 0.0 = pálpebras fechadas (tela preta), 1.0 = totalmente abertas.
func _set_openness(openness: float) -> void:
	var lid_height: float = (_screen.y / 2.0) * (1.0 - clampf(openness, 0.0, 1.0))
	_top.position = Vector2.ZERO
	_top.size = Vector2(_screen.x, lid_height)
	_bottom.position = Vector2(0.0, _screen.y - lid_height)
	_bottom.size = Vector2(_screen.x, lid_height)