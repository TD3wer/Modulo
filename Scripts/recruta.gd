extends Node2D

@export var fire_rate: float = 1.0  # tiros por segundo
@export var damage: int = 10
@export var bullet_scene: PackedScene
@export var is_preview: bool = false  # true = fantasma seguindo o mouse durante o arraste

@export_group("Habilidade: Tiro Rápido")
@export var ability_charge_time: float = 30.0
@export var ability_duration: float = 8.0
@export var ability_fire_rate_multiplier: float = 2.0
@export var ability_animation_fps_boost: float = 4.0  # quanto mais rápido a animação de tiro fica
@export var ability_charging_color: Color = Color(0.1, 0.1, 0.1, 0.75)  # barra cinza (carregando)
@export var ability_active_color: Color = Color(1.0, 0.4, 0.4, 0.75)  # barra vermelha (ativa, contando)

@export_group("Remoção")
@export var remove_cooldown: float = 15.0  # segundos até o ícone dessa torre liberar de novo no rádio

@export_group("Economia")
@export var morale_cost: int = 8  # quanto de moral custa colocar essa torre (ignorado se for a grátis da fase)

@export_group("Som")
@export var shoot_sound: AudioStream
@export var shoot_pitch_min: float = 0.9
@export var shoot_pitch_max: float = 1.1

signal removed(placed_cell: Vector2i, tower_scene: PackedScene, slot_index: int, cooldown: float)

enum State { DROPPING, IDLE, SHOOTING }

var state: State = State.DROPPING
var enemies_in_range: Array[Node2D] = []

var ability_charge: float = 0.0
var ability_ready: bool = false
var ability_active: bool = false

var placed_cell: Vector2i  # setado de fora (pelo PlacementManager) na hora que é colocada
var tower_scene_ref: PackedScene  # idem — pra saber qual ícone reativar quando remover
var slot_index: int = -1  # qual posição no array Tower Scenes do rádio (não a cena em si)

var _hovering_tower: bool = false
var _hovering_remove_button: bool = false
var _hovering_ability_button: bool = false
var _show_range: bool = false
var _hover_hide_request_id: int = 0  # invalida pedidos de "esconder" antigos quando o mouse volta

# Alcance extra dado pelo tile onde a torre fica (tile com custom data "range_bonus"), em pixels.
var range_bonus: int = 0
var _base_range_radius: float = -1.0
var _placement_manager: Node = null

const RANGE_COLOR: Color = Color(0.4, 1.0, 1.0, 0.35)
const WALL_HIT_COLOR: Color = Color(1.0, 0.2, 0.2, 0.6)  # parede que corta a visão, dentro do alcance

@onready var range_area: Area2D = $RangeArea
@onready var range_shape: CollisionShape2D = $RangeArea/Shape
@onready var fire_timer: Timer = $FireTimer
@onready var muzzle: Marker2D = get_node_or_null("Muzzle")  # opcional
@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var click_area: Area2D = $ClickArea
@onready var remove_button: TextureButton = $RemoveButton
@onready var ability_button: TextureButton = $AbilityButton
@onready var ability_overlay: ColorRect = $AbilityButton/CooldownOverlay
@onready var shoot_audio: AudioStreamPlayer2D = $ShootAudio


func _ready() -> void:
	if is_preview:
		anim.play("idle")
		anim.pause()  # trava num frame só, fica inerte enquanto é carregado
		# TODO: quando tiver uma animação de "sendo helidropado", troca aqui
		_show_range = true  # o alcance aparece enquanto o jogador arrasta a torre
		queue_redraw()
		return

	print("Recruta: ability_charge_time = ", ability_charge_time, " | ability_duration = ", ability_duration)

	range_area.area_entered.connect(_on_area_entered)
	range_area.area_exited.connect(_on_area_exited)
	click_area.mouse_entered.connect(_on_tower_mouse_entered)
	click_area.mouse_exited.connect(_on_tower_mouse_exited)

	remove_button.visible = false
	remove_button.pressed.connect(_on_remove_button_pressed)
	remove_button.mouse_entered.connect(_on_remove_button_mouse_entered)
	remove_button.mouse_exited.connect(_on_remove_button_mouse_exited)

	ability_button.visible = false
	ability_button.disabled = true  # começa carregando, ninguém clica ainda
	ability_button.pressed.connect(_try_activate_ability)
	ability_button.mouse_entered.connect(_on_ability_button_mouse_entered)
	ability_button.mouse_exited.connect(_on_ability_button_mouse_exited)
	ability_overlay.color = ability_charging_color
	ability_overlay.anchor_top = 0.0  # cobre 100% — carga começa em zero

	fire_timer.wait_time = 1.0 / max(fire_rate, 0.01)
	fire_timer.timeout.connect(_on_fire_timer_timeout)
	fire_timer.start()

	anim.animation_finished.connect(_on_animation_finished)
	anim.play("drop")  # animação de "sendo colocado" assim que nasce


func _on_animation_finished() -> void:
	# tanto o drop quanto o shoot terminam voltando pro idle
	if state == State.DROPPING or state == State.SHOOTING:
		_enter_idle()


func _enter_idle() -> void:
	state = State.IDLE
	anim.play("idle")


func _process(delta: float) -> void:
	if is_preview or state == State.DROPPING:
		return

	var target := _get_target()
	if target:
		_face_target(target)

	_update_ability_charge(delta)


func _on_area_entered(area: Area2D) -> void:
	var enemy := area.get_parent() as Node2D
	if enemy and enemy.is_in_group("enemies") and not enemies_in_range.has(enemy):
		enemies_in_range.append(enemy)


func _on_area_exited(area: Area2D) -> void:
	var enemy := area.get_parent() as Node2D
	enemies_in_range.erase(enemy)


## Alvo = o inimigo mais ADIANTADO no caminho (maior progress) dentro do alcance.
## É reavaliado a cada chamada (a cada tiro), então se um inimigo mais adiantado
## entra no alcance, o próximo tiro já vai nele. O FireTimer não é mexido aqui:
## trocar de alvo não reseta o ritmo de tiro.
func _get_target() -> Node2D:
	enemies_in_range = enemies_in_range.filter(func(e): return is_instance_valid(e))

	var best: Node2D = null
	var best_progress: float = -1.0
	for enemy in enemies_in_range:
		if enemy.get("is_dead"):
			continue
		if not _has_line_of_sight(enemy):
			continue  # tem uma parede (tile de bloqueio) entre a torre e ele
		var follow = enemy.get("path_follow")
		if not is_instance_valid(follow):
			continue
		var progress: float = follow.progress
		if progress > best_progress:
			best_progress = progress
			best = enemy
	return best


func _on_fire_timer_timeout() -> void:
	if state == State.DROPPING:
		return  # ainda sendo colocado, não atira nesse meio tempo

	var target := _get_target()
	if target == null or bullet_scene == null:
		return

	_face_target(target)

	state = State.SHOOTING
	anim.play("shoot")

	var bullet := bullet_scene.instantiate()
	get_parent().add_child(bullet)
	bullet.global_position = muzzle.global_position if muzzle else global_position
	bullet.target = target
	bullet.damage = damage

	_play_shoot_sound()


func _play_shoot_sound() -> void:
	if shoot_sound == null:
		return
	shoot_audio.stream = shoot_sound
	shoot_audio.pitch_scale = randf_range(shoot_pitch_min, shoot_pitch_max)
	shoot_audio.play()


func _face_target(target: Node2D) -> void:
	# sprite olha pra direita por padrão; inverte só quando o alvo tá à esquerda
	var facing_left: bool = target.global_position.x < global_position.x
	anim.flip_h = facing_left

	# se tiver Muzzle, espelha o x dele também, senão a bala nasce sempre do lado direito
	if muzzle:
		muzzle.position.x = -abs(muzzle.position.x) if facing_left else abs(muzzle.position.x)


func _update_ability_charge(delta: float) -> void:
	if ability_active or ability_ready:
		return  # já em uso ou já pronta esperando clique, não carrega mais

	ability_charge += delta
	ability_overlay.anchor_top = clampf(ability_charge / ability_charge_time, 0.0, 1.0)

	if ability_charge >= ability_charge_time:
		ability_charge = ability_charge_time
		ability_ready = true
		ability_button.disabled = false  # agora sim, clicável


func _on_tower_mouse_entered() -> void:
	_hovering_tower = true
	_update_hover_visuals()


func _on_tower_mouse_exited() -> void:
	_hovering_tower = false
	_update_hover_visuals()


func _on_remove_button_mouse_entered() -> void:
	_hovering_remove_button = true
	_update_hover_visuals()


func _on_remove_button_mouse_exited() -> void:
	_hovering_remove_button = false
	_update_hover_visuals()


func _on_ability_button_mouse_entered() -> void:
	_hovering_ability_button = true
	_update_hover_visuals()


func _on_ability_button_mouse_exited() -> void:
	_hovering_ability_button = false
	_update_hover_visuals()


## Ganhar hover mostra na hora. Perder hover NÃO esconde na hora — espera
## 0.1s (coyote time) pra dar tempo do mouse atravessar o vão entre a torre
## e os botões. Se o mouse voltar (pra torre OU pra qualquer botão) antes
## desse tempo passar, o esconder é cancelado.
func _update_hover_visuals() -> void:
	var hovering: bool = _hovering_tower or _hovering_remove_button or _hovering_ability_button
	_hover_hide_request_id += 1  # qualquer mudança de estado invalida um esconder pendente antigo

	if hovering:
		_show_range = true
		queue_redraw()
		remove_button.visible = true
		ability_button.visible = true
	else:
		_request_hide_after_delay(_hover_hide_request_id)


func _request_hide_after_delay(request_id: int) -> void:
	await get_tree().create_timer(0.10, false).timeout

	# se o mouse voltou nesse meio tempo, um request mais novo já rodou —
	# esse aqui tá desatualizado, não faz nada
	if request_id != _hover_hide_request_id:
		return

	_show_range = false
	queue_redraw()
	remove_button.visible = false
	ability_button.visible = false


func _draw() -> void:
	if not _show_range or range_shape == null:
		return
	var shape := range_shape.shape
	if shape is CircleShape2D:
		var radius: float = (shape as CircleShape2D).radius
		var manager := _get_placement_manager()
		if manager != null and manager.has_los_layer() and not ignores_los():
			# alcance cortado pelas paredes: o polígono para na parede e a parede fica vermelha
			var result: Dictionary = manager.los_range(global_position + range_shape.position, radius)
			var polygon := PackedVector2Array()
			for point in result["polygon"]:
				polygon.append(to_local(point))
			draw_colored_polygon(polygon, RANGE_COLOR)
			for wall_rect in result["wall_rects"]:
				draw_rect(Rect2(to_local(wall_rect.position), wall_rect.size), WALL_HIT_COLOR, true)
		else:
			draw_circle(range_shape.position, radius, RANGE_COLOR, true, -1.0, false)
	else:
		push_warning("Recruta: RangeArea/CollisionShape2D não tem um CircleShape2D atribuído (shape = %s). O círculo de alcance não aparece sem isso." % shape)


## Alcance extra do tile onde a torre está (ou vai ficar, no caso do fantasma). 0 = normal.
func set_range_bonus(bonus: int) -> void:
	if bonus == range_bonus and _base_range_radius >= 0.0:
		return
	var circle := range_shape.shape as CircleShape2D
	if circle == null:
		return
	if _base_range_radius < 0.0:
		_base_range_radius = circle.radius
		# o círculo vem do .tscn e é COMPARTILHADO entre as torres: cada uma fica com o seu
		range_shape.shape = circle.duplicate()
		circle = range_shape.shape as CircleShape2D
	range_bonus = bonus
	circle.radius = _base_range_radius + bonus
	queue_redraw()


## Fantasma: verde se dá pra colocar aqui, vermelho se não. Só o sprite muda de cor
## (o círculo de alcance mantém as cores dele).
func set_preview_valid(valid: bool) -> void:
	anim.modulate = Color(0.4, 1.0, 0.4, 0.7) if valid else Color(1.0, 0.4, 0.4, 0.7)


func _get_placement_manager() -> Node:
	if not is_instance_valid(_placement_manager):
		_placement_manager = get_tree().get_first_node_in_group("placement_manager")
	return _placement_manager


## Torre em tile de cobertura (+alcance) enxerga por cima das paredes: ignora o bloqueio de LOS.
func ignores_los() -> bool:
	return range_bonus > 0


func _has_line_of_sight(enemy: Node2D) -> bool:
	if ignores_los():
		return true
	var manager := _get_placement_manager()
	return manager == null or manager.has_line_of_sight(global_position, enemy.global_position)


func _on_remove_button_pressed() -> void:
	removed.emit(placed_cell, tower_scene_ref, slot_index, remove_cooldown)
	queue_free()


func _try_activate_ability() -> void:
	if not ability_ready or ability_active:
		return

	ability_ready = false
	ability_active = true
	ability_charge = 0.0

	ability_button.disabled = true
	ability_overlay.color = ability_active_color
	ability_overlay.anchor_top = 0.0  # barra vermelha cheia, vai recuando ao longo da duração

	var boosted_wait_time: float = (1.0 / max(fire_rate, 0.01)) / ability_fire_rate_multiplier
	fire_timer.wait_time = boosted_wait_time
	fire_timer.start()  # reinicia o ciclo do zero — só trocar wait_time deixa sobra do intervalo antigo rodando

	_on_fire_timer_timeout()  # atira agora, não espera o próximo tick do timer
	_set_shoot_animation_boost(true)

	var tween := create_tween()
	tween.tween_property(ability_overlay, "anchor_top", 1.0, ability_duration)
	await tween.finished

	ability_active = false
	fire_timer.wait_time = 1.0 / max(fire_rate, 0.01)
	fire_timer.start()
	_set_shoot_animation_boost(false)

	# volta a carregar do zero, barra cinza cheia de novo
	ability_overlay.color = ability_charging_color
	ability_overlay.anchor_top = 0.0


## speed_scale é por INSTÂNCIA do AnimatedSprite2D — diferente de mexer
## direto no SpriteFrames, que geralmente é um recurso compartilhado
## entre todos os Recrutas (mudar ali afetaria todo mundo de uma vez).
func _set_shoot_animation_boost(active: bool) -> void:
	if anim.sprite_frames == null or not anim.sprite_frames.has_animation("shoot"):
		return

	var base_fps: float = anim.sprite_frames.get_animation_speed("shoot")
	if active and base_fps > 0.0:
		anim.speed_scale = (base_fps + ability_animation_fps_boost) / base_fps
	else:
		anim.speed_scale = 1.0
