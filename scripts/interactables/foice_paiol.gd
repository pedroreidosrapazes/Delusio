class_name FoicePaiol
extends Interactable

## Foice posicionada dentro do paiol que precisa ser coletada antes de roçar a plantação.

@export var som_pegar: AudioStream
@export var resetar_todo_dia: bool = true
@export var id_tarefa: String = "pegar_foice"
@export var nome_exibicao: String = "Pegar foice no paiol"

const MAT_FOICE_MADEIRA: Material = preload("res://materials/props/mat_foice_madeira.tres")
const MAT_FOICE_FERRO: Material = preload("res://materials/props/mat_foice_ferro.tres")

var concluida: bool = false
var _audio_pegar: AudioStreamPlayer3D


func _ready() -> void:
	prompt_interacao = "Pegar foice"
	exigir_lanterna_a_noite = false
	_aplicar_materiais_foice()

	if resetar_todo_dia:
		if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
			GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)
		_atualizar_disponibilidade_por_dia(GameManager.instance.dia_atual if GameManager.instance != null else 1)


func _atualizar_disponibilidade_por_dia(dia: int) -> void:
	var ativa_dia_1 := dia == 1
	if ativa_dia_1:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")
	concluida = not ativa_dia_1
	interacao_ativa = ativa_dia_1
	visible = ativa_dia_1
	set_process(ativa_dia_1)
	set_physics_process(ativa_dia_1)
	_definir_colisao(ativa_dia_1)
	var player := _resolver_player(null)
	if player != null and player.has_method("desequipar_foice"):
		player.desequipar_foice()


func _aplicar_materiais_foice() -> void:
	var mat_madeira := MAT_FOICE_MADEIRA
	var mat_ferro := MAT_FOICE_FERRO
	for child in find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi != null and mi.mesh != null:
			if mat_madeira != null and mi.mesh.get_surface_count() > 0:
				mi.set_surface_override_material(0, mat_madeira)
			if mat_ferro != null and mi.mesh.get_surface_count() > 1:
				mi.set_surface_override_material(1, mat_ferro)


func interagir(jogador: Node3D = null) -> void:
	if GameManager.instance != null and GameManager.instance.dia_atual != 1:
		return
	if not pode_interagir():
		return
	if GameManager.instance != null and not GameManager.instance.verificar_permissao_tarefa(id_tarefa, true):
		return

	var player := _resolver_player(jogador)
	if player != null and player.has_method("equipar_foice"):
		player.equipar_foice()

	concluida = true
	interacao_ativa = false
	visible = false
	_definir_colisao(false)
	_tocar_som_pegar()

	print("Foice equipada.")
	if GameManager.instance != null:
		GameManager.instance.concluir_tarefa(id_tarefa)
		GameManager.instance.status_temporario.emit("Foice equipada.")
	elif player != null and player.has_method("mostrar_aviso"):
		player.mostrar_aviso("Foice equipada.")

	interagiu.emit(player)


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_disponibilidade_por_dia(dia)


func _ao_iniciar_novo_dia(dia: int) -> void:
	if resetar_todo_dia:
		_atualizar_disponibilidade_por_dia(dia)


func _resolver_player(jogador: Node3D) -> Player:
	if jogador is Player:
		return jogador as Player
	if get_tree() != null:
		return get_tree().get_first_node_in_group("player") as Player
	return null


func _definir_colisao(ativa: bool) -> void:
	for child in find_children("*", "CollisionShape3D", true, false):
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not ativa


func _tocar_som_pegar() -> void:
	if som_pegar == null:
		return
	if _audio_pegar == null:
		_audio_pegar = AudioStreamPlayer3D.new()
		_audio_pegar.name = "AudioPegarFoice"
		_audio_pegar.max_distance = 12.0
		add_child(_audio_pegar)
	_audio_pegar.stream = som_pegar
	_audio_pegar.play()
