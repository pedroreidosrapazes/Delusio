class_name CochoCavalo
extends Interactable

## Objeto interativo do cocho dos animais.

@export var id_tarefa: String = "alimentar_gado"
@export var nome_exibicao: String = "Alimentar animais"
var ja_usado: bool = false


func _init() -> void:
	exigir_sequencia_direcional = true
	tamanho_sequencia = 5
	tempo_limite_sequencia = 5.5


func pode_interagir() -> bool:
	return super.pode_interagir() and not ja_usado


func _ready() -> void:
	prompt_interacao = "Alimentar Animais"
	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)
	resetar_tarefa()


func resetar_tarefa() -> void:
	var dia: int = GameManager.instance.dia_atual if GameManager.instance != null else 1
	var ativo_dia_1: bool = (dia == 1)
	if ativo_dia_1:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")
	ja_usado = not ativo_dia_1
	interacao_ativa = ativo_dia_1
	for child in find_children("*", "CollisionShape3D", true, false):
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not ativo_dia_1


func _ao_iniciar_novo_dia(_dia: int) -> void:
	resetar_tarefa()


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return
	if GameManager.instance != null and not GameManager.instance.verificar_permissao_tarefa(id_tarefa, true):
		return
	super.interagir(jogador)


func _executar_interacao(_jogador: Node3D) -> void:
	if ja_usado:
		print("Os animais já foram alimentados hoje.")
		return

	ja_usado = true
	interacao_ativa = false
	print("Animais alimentados com sucesso.")
	var pai_fx: Node = get_parent() if get_parent() != null else self
	BancoAudioDelusio.tocar_3d(pai_fx, &"tarefa_cocho", global_position, -2.0, 18.0)
	FabricaParticulasDelusio.disparar_burst_tarefa(pai_fx, &"graos", global_position)

	if GameManager.instance:
		GameManager.instance.concluir_tarefa(id_tarefa)
	else:
		var manager = get_tree().current_scene.get_node_or_null("GameManager")
		if manager and manager.has_method("concluir_tarefa"):
			manager.concluir_tarefa(id_tarefa)
