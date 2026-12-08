class_name CercaQuebradaTarefa
extends Interactable

## Tarefa interativa de consertar a cerca quebrada do perímetro usando tábuas do paiol.

@export_category("Configurações da Tarefa")
@export var id_tarefa: String = "consertar_cerca"
@export var nome_exibicao: String = "Consertar a cerca"
@export var item_necessario: StringName = &"tabuas_cerca"
@export var quantidade_necessaria: int = 1

@export_category("Modelos da Cerca")
@export var caminho_modelo_quebrado: NodePath = ^"ModeloQuebrado"
@export var caminho_modelo_consertado: NodePath = ^"ModeloConsertado"

var concluida: bool = false


func _init() -> void:
	exigir_sequencia_direcional = false
	tamanho_sequencia = 5
	tempo_limite_sequencia = 6.5


func _ready() -> void:
	prompt_interacao = nome_exibicao
	add_to_group("tarefas")
	_aplicar_estado_visual(concluida)

	if GameManager.instance and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)
	_ao_iniciar_novo_dia(GameManager.instance.dia_atual if GameManager.instance != null else 1)


func pode_interagir() -> bool:
	return super.pode_interagir() and not concluida


func interagir(jogador: Node3D = null) -> void:
	if GameManager.instance != null and GameManager.instance.dia_atual != 1:
		return
	if not pode_interagir():
		return
	if GameManager.instance != null and not GameManager.instance.verificar_permissao_tarefa(id_tarefa, true):
		return

	if jogador != null and jogador.has_method("possui_item"):
		if not jogador.possui_item(item_necessario, quantidade_necessaria):
			if GameManager.instance:
				if DisplayServer.get_name() != "headless":
					GameManager.instance.mostrar_pensamento("Preciso pegar as tábuas no paiol para consertar a cerca.", 3.2)
				GameManager.instance.status_temporario.emit("Você precisa das Tábuas (no paiol) para consertar a cerca!")
			return

	if _iniciar_timing_micro_interacao(
		jogador,
		func() -> void: concluir_interacao_direta(jogador),
		"Pregar tábuas na cerca"
	):
		return

	super.interagir(jogador)


func _executar_interacao(jogador: Node3D) -> void:
	if concluida:
		return

	if jogador != null and jogador.has_method("consumir_item"):
		if not jogador.consumir_item(item_necessario, quantidade_necessaria):
			if GameManager.instance:
				GameManager.instance.status_temporario.emit("Você precisa das Tábuas (no paiol) para consertar a cerca!")
			return
		if jogador.has_method("definir_tabuas_visual") and not (jogador.has_method("possui_item") and jogador.possui_item(item_necessario)):
			jogador.definir_tabuas_visual(false)

	concluida = true
	interacao_ativa = false
	_aplicar_estado_visual(true)

	var pai_fx: Node = get_parent() if get_parent() != null else self
	BancoAudioDelusio.tocar_3d(pai_fx, &"tarefa_cerca", global_position, -2.0, 18.0)
	FabricaParticulasDelusio.disparar_burst_tarefa(pai_fx, &"folhas", global_position + Vector3(0.0, 1.2, 0.0))

	if GameManager.instance:
		GameManager.instance.concluir_tarefa(id_tarefa)
		GameManager.instance.status_temporario.emit("Cerca consertada com as tábuas!")
	else:
		var manager := get_tree().current_scene.get_node_or_null("GameManager")
		if manager and manager.has_method("concluir_tarefa"):
			manager.concluir_tarefa(id_tarefa)


func _aplicar_estado_visual(esta_consertada: bool) -> void:
	var quebrado := get_node_or_null(caminho_modelo_quebrado) as Node3D
	var consertado := get_node_or_null(caminho_modelo_consertado) as Node3D
	if quebrado != null:
		quebrado.visible = not esta_consertada
	if consertado != null:
		consertado.visible = esta_consertada


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_ao_iniciar_novo_dia(dia)


func _ao_iniciar_novo_dia(dia: int) -> void:
	var ativa_dia_1 := dia == 1
	if ativa_dia_1:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")
	concluida = not ativa_dia_1
	interacao_ativa = ativa_dia_1
	set_process(ativa_dia_1)
	set_physics_process(ativa_dia_1)
	for child in find_children("*", "CollisionShape3D", true, false):
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not ativa_dia_1
	_aplicar_estado_visual(not ativa_dia_1)
