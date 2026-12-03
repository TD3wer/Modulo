extends Node2D

signal tower_placed(scene: PackedScene, slot_index: int)
signal tower_removed(scene: PackedScene, slot_index: int, cooldown: float)

@export var recruta_scene: PackedScene  # torre inicial/padrão, antes do jogador escolher outra no rádio

@onready var buildable_layer: TileMapLayer = $"../BuildableLayer"
# Camada opcional de tiles que BLOQUEIAM a linha de visão (paredes). Qualquer tile pintado bloqueia.
@onready var los_layer: TileMapLayer = get_node_or_null("../LOSLayer")

const LOS_STEP: float = 2.0  # de quantos em quantos pixels a linha de visão olha o tile
const LOS_RAYS: int = 96  # quantos raios desenham o contorno do alcance

var is_placing: bool = false
var preview: Node2D = null
var occupied_cells: Dictionary = {}  # Vector2i -> true, evita duas torres na mesma célula
var active_tower_scene: PackedScene
var active_slot_index: int = -1
var active_tower_cost: int = 0


func _ready() -> void:
	add_to_group("placement_manager")  # as torres me acham por aqui (linha de visão)
	active_tower_scene = recruta_scene
	if los_layer != null:
		los_layer.visible = false  # os tiles de bloqueio só marcam; não aparecem no jogo


## Chamado pelo Rádio no exato momento em que o jogador PRESSIONA o ícone
## (button_down, não "pressed" — que só dispara ao soltar). O arraste
## começa junto com o clique, sem soltar o botão do mouse.
func set_active_tower(scene: PackedScene, slot_index: int) -> void:
	active_tower_scene = scene
	active_slot_index = slot_index
	_start_placing()


func _start_placing() -> void:
	if active_tower_scene == null:
		return

	var temp := active_tower_scene.instantiate()
	active_tower_cost = temp.morale_cost if "morale_cost" in temp else 0

	if not Game.can_afford(active_tower_cost):
		temp.queue_free()
		push_warning("PlacementManager: moral insuficiente pra essa torre (custa %d)." % active_tower_cost)
		return

	if is_placing and preview:
		preview.queue_free()  # trocou de torre no meio do processo, descarta o fantasma antigo

	is_placing = true
	preview = temp
	preview.is_preview = true
	add_child(preview)


func _process(_delta: float) -> void:
	if not is_placing or preview == null:
		return

	var cell := _get_cell_under_mouse()
	preview.global_position = _cell_to_global(cell)
	# verde se pode soltar aqui, vermelho se não pode; o alcance (maior se o tile der bônus) aparece junto
	var valid: bool = _is_valid_cell(cell)
	if preview.has_method("set_preview_valid"):
		preview.set_preview_valid(valid)
	if preview.has_method("set_range_bonus"):
		preview.set_range_bonus(range_bonus_at(cell) if valid else 0)
	preview.queue_redraw()  # o contorno do alcance depende de onde o fantasma está

	# Solta o botão em QUALQUER lugar confirma — checando o estado do
	# mouse a cada frame em vez de esperar um evento de input específico,
	# não importa se o clique "nasceu" no ícone (um Control) ou no mapa.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_confirm_placement()


func _confirm_placement() -> void:
	is_placing = false

	var cell := _get_cell_under_mouse()
	if _is_valid_cell(cell):
		_place_recruta(cell)

	preview.queue_free()
	preview = null


func _get_cell_under_mouse() -> Vector2i:
	var mouse_local: Vector2 = buildable_layer.to_local(get_global_mouse_position())
	return buildable_layer.local_to_map(mouse_local)


func _cell_to_global(cell: Vector2i) -> Vector2:
	return buildable_layer.to_global(buildable_layer.map_to_local(cell))


func _is_valid_cell(cell: Vector2i) -> bool:
	var is_marked: bool = buildable_layer.get_cell_source_id(cell) != -1
	var is_free: bool = not occupied_cells.has(cell)
	return is_marked and is_free


## Bônus de alcance (em pixels) do tile desta célula: custom data "range_bonus" do TileSet da BuildableLayer.
## Sem a custom data (ou sem valor no tile) é 0.
func range_bonus_at(cell: Vector2i) -> int:
	var tile_set: TileSet = buildable_layer.tile_set
	if tile_set == null or tile_set.get_custom_data_layer_by_name("range_bonus") == -1:
		return 0
	var data: TileData = buildable_layer.get_cell_tile_data(cell)
	return int(data.get_custom_data("range_bonus")) if data != null else 0


func has_los_layer() -> bool:
	return los_layer != null


## true se esse ponto do mundo cai num tile que bloqueia a visão.
func is_los_blocked_at(global_point: Vector2) -> bool:
	if los_layer == null:
		return false
	var cell: Vector2i = los_layer.local_to_map(los_layer.to_local(global_point))
	return los_layer.get_cell_source_id(cell) != -1


## Linha de visão entre dois pontos do mundo: false se algum tile de bloqueio fica no meio.
func has_line_of_sight(from: Vector2, to: Vector2) -> bool:
	if los_layer == null:
		return true
	var distance: float = from.distance_to(to)
	var direction: Vector2 = from.direction_to(to)
	var d: float = LOS_STEP
	while d < distance:
		if is_los_blocked_at(from + direction * d):
			return false
		d += LOS_STEP
	return true


## Contorno do alcance de uma torre em `center` com `radius`: cada raio anda até o raio
## máximo ou até bater numa parede. Devolve o polígono (pontos do mundo) e os tiles de
## parede atingidos (Rect2 do mundo), pra a torre pintá-los de vermelho.
func los_range(center: Vector2, radius: float) -> Dictionary:
	var polygon := PackedVector2Array()
	var wall_cells: Dictionary = {}
	for i in LOS_RAYS:
		var direction: Vector2 = Vector2.RIGHT.rotated(TAU * i / LOS_RAYS)
		var reach: float = radius
		var d: float = LOS_STEP
		while d <= radius:
			var point: Vector2 = center + direction * d
			if is_los_blocked_at(point):
				wall_cells[los_layer.local_to_map(los_layer.to_local(point))] = true
				reach = maxf(d - LOS_STEP, 0.0)  # para na borda da parede
				break
			d += LOS_STEP
		polygon.append(center + direction * reach)

	var wall_rects: Array[Rect2] = []
	var tile_size := Vector2(los_layer.tile_set.tile_size)
	for cell in wall_cells:
		var cell_center: Vector2 = los_layer.to_global(los_layer.map_to_local(cell))
		wall_rects.append(Rect2(cell_center - tile_size / 2.0, tile_size))
	return {"polygon": polygon, "wall_rects": wall_rects}


func _place_recruta(cell: Vector2i) -> void:
	if not Game.spend_for_tower(active_tower_cost):
		return  # segurança: não deveria chegar aqui sem conseguir pagar

	var recruta := active_tower_scene.instantiate()
	get_parent().add_child(recruta)  # entra na árvore ANTES de setar global_position
	recruta.global_position = _cell_to_global(cell)
	occupied_cells[cell] = true

	recruta.placed_cell = cell
	recruta.tower_scene_ref = active_tower_scene
	recruta.slot_index = active_slot_index
	recruta.removed.connect(_on_recruta_removed)
	if recruta.has_method("set_range_bonus"):
		recruta.set_range_bonus(range_bonus_at(cell))

	tower_placed.emit(active_tower_scene, active_slot_index)


func _on_recruta_removed(cell: Vector2i, scene: PackedScene, slot_index: int, cooldown: float) -> void:
	occupied_cells.erase(cell)  # libera a célula pra poder construir ali de novo
	tower_removed.emit(scene, slot_index, cooldown)
