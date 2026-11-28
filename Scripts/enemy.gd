extends Node2D

## Velocidade de deslocamento ao longo do Path2D (em "progress" units/seg,
## que no Godot 4 equivale aproximadamente a pixels por segundo na curva)
@export var speed: float = 80.0
@export var max_health: int = 30
## Quanta moral o jogador ganha quando esse inimigo é DERROTADO (não ao chegar no fim).
@export var morale_reward: int = 2
## Boss: se chegar ao fim, pesa mais no final do jogo (ver Game.register_leak).
@export var is_boss: bool = false

## Sons de dano: um é sorteado a cada hit que NÃO mata. Vazio = sem som.
@export var hurt_sounds: Array[AudioStream] = []
@export var hurt_pitch_min: float = 0.9
@export var hurt_pitch_max: float = 1.1
## Piscada de dano (como não há barra de vida, o hit precisa aparecer no sprite).
@export var hit_flash_color: Color = Color(1.0, 0.35, 0.35)
@export var hit_flash_time: float = 0.15

var health: int
var path_follow: PathFollow2D
var is_dead: bool = false

# Animação de andar: "walk" = de cima pra baixo; "walk_side" (opcional) = da esquerda pra direita,
# espelhada quando ele anda pra esquerda. Sem "walk_side" na cena, usa sempre "walk".
var _last_position: Vector2
var _current_anim: StringName = &"walk"
var _hurt_audio: AudioStreamPlayer2D
var _flash_tween: Tween

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D


func _ready() -> void:
	health = max_health
	# O inimigo sempre nasce como filho de um PathFollow2D (o spawner cuida disso)
	path_follow = get_parent() as PathFollow2D
	add_to_group("enemies")
	anim.play("walk")
	_last_position = global_position
	_hurt_audio = AudioStreamPlayer2D.new()
	add_child(_hurt_audio)


func _physics_process(delta: float) -> void:
	if is_dead or path_follow == null:
		return

	path_follow.progress += speed * delta
	_update_walk_animation()

	# Chegou no fim do caminho (ainda sem sistema de "vida do jogador", só remove por enquanto)
	if path_follow.progress_ratio >= 1.0:
		_reach_end()


## Escolhe a animação pela direção em que ele andou neste frame.
func _update_walk_animation() -> void:
	var movement: Vector2 = global_position - _last_position
	_last_position = global_position
	if movement.length_squared() < 0.0001:
		return

	var wanted: StringName = &"walk"
	var flip: bool = false
	if absf(movement.x) > absf(movement.y) and anim.sprite_frames and anim.sprite_frames.has_animation(&"walk_side"):
		wanted = &"walk_side"
		flip = movement.x < 0.0

	anim.flip_h = flip
	if wanted != _current_anim:
		_current_anim = wanted
		anim.play(wanted)


func take_damage(amount: int) -> void:
	if is_dead:
		return

	health -= amount
	if health <= 0:
		_die()
	else:
		_play_hit_feedback()


## Hit que não matou: sprite pisca vermelho e toca um som de dano (pitch aleatório).
func _play_hit_feedback() -> void:
	if _flash_tween:
		_flash_tween.kill()
	anim.modulate = hit_flash_color
	_flash_tween = create_tween()
	_flash_tween.tween_property(anim, "modulate", Color.WHITE, hit_flash_time)

	if not hurt_sounds.is_empty():
		_hurt_audio.stream = hurt_sounds.pick_random()
		_hurt_audio.pitch_scale = randf_range(hurt_pitch_min, hurt_pitch_max)
		_hurt_audio.play()


func _die() -> void:
	is_dead = true
	remove_from_group("enemies")
	Game.add_morale(morale_reward)

	if anim.sprite_frames and anim.sprite_frames.has_animation("die"):
		anim.play("die")
		await anim.animation_finished

	# Remove o PathFollow2D inteiro, o que remove o inimigo junto
	if is_instance_valid(path_follow):
		path_follow.queue_free()


func _reach_end() -> void:
	is_dead = true
	if is_instance_valid(path_follow):
		path_follow.queue_free()
	Game.register_leak(is_boss)
	Game.take_life(1)
	Game.shake_screen()
