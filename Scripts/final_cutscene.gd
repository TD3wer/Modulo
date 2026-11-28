extends Node2D

## Cutscene final da Stage 1: tela preta + DialogueBox (typewriter) com a conversa
## com o alto escalão. Dois finais:
##   Final A = o caso do comandante é reaberto (deixou passar gente demais);
##   Final B = o comandante é elogiado e avaliado pra promoção.
## Estrutura da cena: este nó (Node2D) com UM filho chamado "DialogueBox"
## (instância de dialogue_box.tscn).

## Pontuação provisória: vazamentos comuns + 2 × bosses que passaram.
## A partir disso o caso é reaberto (Final A); abaixo disso, elogio (Final B).
const REOPEN_SCORE: int = 3
## Segundos de tela preta depois da última fala, antes de voltar pro menu.
const END_PAUSE: float = 1.0

## Pra testar cada final sem jogar a fase: abra esta cena e rode ela (F6).
@export_enum("Automático", "Final A (caso reaberto)", "Final B (promoção)") var force_ending: int = 0

## Uma fala por linha. Aceita BBCode ([b], [wave], [shake]).
@export_multiline var lines_final_a: String = """Alto Comando: Comandante, obrigado por comparecer. Sente-se.
Alto Comando: Revisamos o relatório da ocorrência de hoje: a rota dos traficantes de [b]chronos[/b].
Alto Comando: Muitos passaram pela sua linha. Mais do que a nossa margem aceita.
Alto Comando: Encontramos algumas [b]discrepâncias[/b] entre o seu histórico e a sua conduta.
Alto Comando: Iremos [shake]reabrir o seu caso[/shake] para verificar a sua pureza.
Alto Comando: Estaremos te atualizando o mais breve possível sobre o andamento do processo.
Alto Comando: Está dispensado, comandante."""

@export_multiline var lines_final_b: String = """Alto Comando: Comandante, obrigado por comparecer. Sente-se.
Alto Comando: Revisamos o relatório da ocorrência de hoje: a rota dos traficantes de [b]chronos[/b].
Alto Comando: Pouquíssimos passaram pela sua linha. Um desempenho [wave]excepcional[/wave].
Alto Comando: Todas as ocorrências vinculadas ao seu nome têm uma resolução [b]sublime[/b].
Alto Comando: O comitê está avaliando uma [b]promoção[/b] pelo seu desempenho.
Alto Comando: Muito bom trabalho, comandante.
Alto Comando: Está dispensado."""

@onready var dialogue_box: Control = $DialogueBox


func _ready() -> void:
	Music.stop_music()  # só o typewriter nessa cena

	# Fundo preto atrás da caixa de diálogo.
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = get_viewport().get_visible_rect().size
	add_child(black)
	move_child(black, 0)

	dialogue_box.dialogue_lines = _parse_lines(lines_final_a if _is_final_a() else lines_final_b)
	dialogue_box.dialogue_finished.connect(_on_dialogue_finished)
	dialogue_box.start_dialogue()


func _is_final_a() -> bool:
	if force_ending == 1:
		return true
	if force_ending == 2:
		return false
	return Game.leaks + 2 * Game.boss_leaks >= REOPEN_SCORE


func _parse_lines(text: String) -> Array[String]:
	var lines: Array[String] = []
	for raw_line in text.split("\n"):
		var line: String = raw_line.strip_edges()
		if line != "":
			lines.append(line)
	return lines


func _on_dialogue_finished() -> void:
	await get_tree().create_timer(END_PAUSE).timeout
	Game.reset()  # campanha nova: zera vidas, moral, contadores e o Family

	if Game.main_menu_scene == null:
		push_warning("FinalCutscene: 'Main Menu Scene' não configurado no Game.tscn.")
		return
	get_tree().change_scene_to_packed(Game.main_menu_scene)