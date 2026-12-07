class_name TarefaInterativa
extends Interactable

## Tarefa interativa do cenário (Ex: Regar plantas, cuidar da fazenda).

@export_category("Configurações da Tarefa")
@export var id_tarefa: String = "regar_horta"
@export var nome_exibicao: String = "Regar a horta"

var concluida: bool = false


func _init() -> void:
	exigir_sequencia_direcional = true
	tamanho_sequencia = 4
	tempo_limite_sequencia = 6.0


func pode_interagir() -> bool:
	return super.pode_interagir() and not concluida


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return
	if GameManager.instance != null and not GameManager.instance.verificar_permissao_tarefa(id_tarefa, true):
		return
	super.interagir(jogador)


func _ready() -> void:
	prompt_interacao = nome_exibicao
	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)
	resetar_tarefa()


func resetar_tarefa() -> void:
	var dia: int = GameManager.instance.dia_atual if GameManager.instance != null else 1
	var ativa_hoje: bool = true
	if id_tarefa in ["pegar_foice", "rocar_mato", "pegar_machado", "regar_horta", "consertar_cerca", "consertar_caixa_agua", "alimentar_gado", "podar_cerca", "consertar_bomba"]:
		ativa_hoje = (dia == 1)
	elif id_tarefa in ["abastecer_comedouro", "construir_janela", "montar_armadilha_urso", "acender_lareira"]:
		ativa_hoje = (dia == 2)
	elif id_tarefa == "cortar_lenha":
		ativa_hoje = (dia <= 2)
	elif id_tarefa in ["inspecionar_armadilha_dia3", "limpar_ferramentas_poco", "alimentar_animais_dia3", "sintonizar_radio_tarde"]:
		ativa_hoje = (dia >= 3)

	if ativa_hoje:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")
	concluida = not ativa_hoje
	interacao_ativa = ativa_hoje
	visible = ativa_hoje
	for child in find_children("*", "CollisionShape3D", true, false):
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not ativa_hoje


func _ao_iniciar_novo_dia(_dia: int) -> void:
	resetar_tarefa()


func _executar_interacao(_jogador: Node3D) -> void:
	if concluida:
		print("Você já concluiu esta tarefa hoje: ", nome_exibicao)
		return

	concluida = true
	interacao_ativa = false
	print("Tarefa realizada: ", nome_exibicao)

	# Feedback visual (desativa colisão e visibilidade)
	visible = false
	for child in find_children("*", "CollisionShape3D"):
		if child is CollisionShape3D:
			child.disabled = true

	var sfx_id: StringName = &"tarefa_agua"
	var tipo_burst: StringName = &"agua"
	match id_tarefa:
		"podar_cerca":
			sfx_id = &"tarefa_cerca"
			tipo_burst = &"folhas"
		"consertar_bomba":
			sfx_id = &"tarefa_bomba"
			tipo_burst = &"faiscas"
	var pai_fx: Node = get_parent() if get_parent() != null else self
	BancoAudioDelusio.tocar_3d(pai_fx, sfx_id, global_position, -2.0, 18.0)
	FabricaParticulasDelusio.disparar_burst_tarefa(pai_fx, tipo_burst, global_position)

	# Notifica o GameManager
	if GameManager.instance:
		GameManager.instance.concluir_tarefa(id_tarefa)
	else:
		var manager = get_tree().current_scene.get_node_or_null("GameManager")
		if manager and manager.has_method("concluir_tarefa"):
			manager.concluir_tarefa()
