extends Node

signal life_changed(new_life: int)
signal game_over
signal time_changed(remaining: float)
signal time_up
## Fim REAL da fase: o timer zerou (spawn parou) e não sobrou nenhum inimigo vivo.
signal stage_finished
## Emitido ao fim de reset() (campanha nova): quem guarda estado da campanha se zera sozinho.
signal game_reset
signal screen_shake(duration: float, strength: float)
signal morale_changed(new_morale: int)

@export var cursor_normal: Texture2D
@export var cursor_grab: Texture2D  # usado enquanto o botão do mouse tá pressionado
@export var cursor_scale: int = 4  # multiplicador de tamanho (nearest-neighbor, sem borrar)
## Pra onde o game over leva (arraste MainMenu.tscn aqui, no Game.tscn).
@export var main_menu_scene: PackedScene
## Tremida de tela no game over (maior que a de um inimigo que vaza). A volta ao menu espera ela acabar.
@export var game_over_shake_duration: float = 0.6
@export var game_over_shake_strength: float = 6.0
## Pra onde a fase vai quando termina de verdade (arraste FinalCutscene.tscn aqui, no Game.tscn).
@export var final_cutscene_scene: PackedScene
## Segundos entre o fim da fase (último inimigo) e a troca pra cena final.
## Deixe um pouco MAIOR que a duração de CLOSE_STEPS no eye_blink.gd (~3,35 s),
## pra a tela já estar preta quando a cena trocar.
@export var stage_end_delay: float = 3.6

const MAX_LIFE: int = 5
const STAGE_DURATION: float = 180.0  # 3 minutos

var life: int = MAX_LIFE
var time_remaining: float = STAGE_DURATION
var chosen_gender: String = ""  # "masc" ou "fem" — setado na tela de seleção da intro

## Moral: a "moeda" pra colocar torres. Inimigos derrotados dão moral,
## torres custam moral. Zera a cada fase (ver begin_stage).
var morale: int = 0
## A primeira torre de cada fase é grátis, independente do custo.
var free_tower_available: bool = true

var _timer_running: bool = false
var _waiting_for_clear: bool = false  # timer zerou; esperando o último inimigo morrer/vazar
var _game_over_handled: bool = false  # evita tratar o game over mais de uma vez

## Contadores pro final do jogo (valem pela campanha toda; só o reset() zera).
var leaks: int = 0       # inimigos comuns que chegaram ao fim
var boss_leaks: int = 0  # bosses que chegaram ao fim
var _cursor_normal_scaled: Texture2D
var _cursor_grab_scaled: Texture2D


func _ready() -> void:
	_cursor_normal_scaled = _scaled_cursor(cursor_normal)
	_cursor_grab_scaled = _scaled_cursor(cursor_grab)
	Input.set_custom_mouse_cursor(_cursor_normal_scaled)
	game_over.connect(_on_game_over)
	stage_finished.connect(_on_stage_finished)


func _process(delta: float) -> void:
	if _waiting_for_clear:
		_check_stage_clear()

	if not _timer_running:
		return

	time_remaining = max(time_remaining - delta, 0.0)
	time_changed.emit(time_remaining)

	if time_remaining <= 0.0:
		_timer_running = false
		time_up.emit()
		_waiting_for_clear = true


## Depois do time_up: quando não restar inimigo vivo, a fase acabou de verdade.
## Se o jogador já perdeu (game over), não emite nada.
func _check_stage_clear() -> void:
	if life <= 0:
		_waiting_for_clear = false
		return

	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not enemy.get("is_dead"):
			return

	_waiting_for_clear = false
	stage_finished.emit()


## Game over: tremida grande, espera ela acabar, zera a campanha e volta pro menu.
func _on_game_over() -> void:
	if _game_over_handled:
		return
	_game_over_handled = true

	# Emite direto (não por shake_screen) porque, a partir daqui, shake_screen é ignorado.
	screen_shake.emit(game_over_shake_duration, game_over_shake_strength)
	await get_tree().create_timer(game_over_shake_duration).timeout

	if main_menu_scene == null:
		push_warning("Game: 'Main Menu Scene' não configurado no Inspector (Game.tscn).")
		return

	reset()
	get_tree().change_scene_to_packed(main_menu_scene)


## Chamado por um inimigo que chegou ao fim do caminho (antes de take_life).
func register_leak(is_boss: bool) -> void:
	if is_boss:
		boss_leaks += 1
	else:
		leaks += 1


## A fase terminou de verdade (timer zerou e não sobrou inimigo vivo): vai pra cena final.
func _on_stage_finished() -> void:
	await get_tree().create_timer(stage_end_delay).timeout

	if final_cutscene_scene == null:
		push_warning("Game: 'Final Cutscene Scene' não configurado no Inspector (Game.tscn).")
		return

	get_tree().change_scene_to_packed(final_cutscene_scene)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F11:
		_toggle_fullscreen()

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		Input.set_custom_mouse_cursor(_cursor_grab_scaled if event.pressed else _cursor_normal_scaled)


func _scaled_cursor(tex: Texture2D) -> Texture2D:
	if tex == null or cursor_scale <= 1:
		return tex
	var img: Image = tex.get_image()
	img.resize(img.get_width() * cursor_scale, img.get_height() * cursor_scale, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


func _toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func start_stage_timer() -> void:
	_timer_running = true


func stop_stage_timer() -> void:
	_timer_running = false


func take_life(amount: int = 1) -> void:
	if _game_over_handled:
		return  # game over já começou: ninguém mais tira vida nem reemite game_over

	life = max(life - amount, 0)
	life_changed.emit(life)

	if life <= 0:
		_timer_running = false
		game_over.emit()


func reset() -> void:
	life = MAX_LIFE
	time_remaining = STAGE_DURATION
	_timer_running = false
	_game_over_handled = false
	leaks = 0
	boss_leaks = 0
	begin_stage()
	game_reset.emit()


## Chamado no começo de cada fase: moral zerada e a primeira torre volta a ser grátis.
func begin_stage() -> void:
	_waiting_for_clear = false
	life = MAX_LIFE  # vida cheia a cada fase (sem emitir life_changed: o Family trata isso como vida perdida)
	morale = 0
	free_tower_available = true
	morale_changed.emit(morale)


func add_morale(amount: int) -> void:
	morale += amount
	morale_changed.emit(morale)


## Dá pra colocar uma torre com esse custo agora? (a primeira da fase é sempre grátis)
func can_afford(cost: int) -> bool:
	return free_tower_available or morale >= cost


## Tenta pagar uma torre. Devolve false (sem cobrar nada) se não der.
func spend_for_tower(cost: int) -> bool:
	if free_tower_available:
		free_tower_available = false
		# a moral não mudou, mas o ESTADO mudou (acabou a grátis) — avisa quem escuta
		morale_changed.emit(morale)
		return true

	if morale < cost:
		return false

	morale -= cost
	morale_changed.emit(morale)
	return true


func shake_screen(duration: float = 0.25, strength: float = 3.0) -> void:
	if _game_over_handled:
		return  # durante o game over só vale a tremida grande
	screen_shake.emit(duration, strength)
