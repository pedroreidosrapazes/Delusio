class_name MachadoPaiol
extends Interactable

## Machado low-poly posicionado dentro do paiol que precisa ser coletado antes de rachar lenha.

@export var som_pegar: AudioStream
@export var resetar_todo_dia: bool = true
@export var id_tarefa: String = "pegar_machado"
@export var nome_exibicao: String = "Pegar machado no paiol"

var concluida: bool = false
var _audio_pegar: AudioStreamPlayer3D


func _ready() -> void:
	prompt_interacao = "Pegar machado"
	exigir_lanterna_a_noite = false

	if resetar_todo_dia:
		add_to_group("tarefas")
		if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
			GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return
	if GameManager.instance != null and not GameManager.instance.verificar_permissao_tarefa(id_tarefa, true):
		return

	var player := _resolver_player(jogador)
	if player != null and player.has_method("equipar_machado"):
		player.equipar_machado()

	concluida = true
	interacao_ativa = false
	visible = false
	_definir_colisao(false)
	_tocar_som_pegar()

	print("Machado equipado.")
	if GameManager.instance != null:
		GameManager.instance.concluir_tarefa(id_tarefa)
		GameManager.instance.status_temporario.emit("Machado equipado.")
	elif player != null and player.has_method("mostrar_aviso"):
		player.mostrar_aviso("Machado equipado.")

	interagiu.emit(player)


func resetar_tarefa() -> void:
	concluida = false
	interacao_ativa = true
	visible = true
	_definir_colisao(true)
	var player := _resolver_player(null)
	if player != null and player.has_method("desequipar_machado"):
		player.desequipar_machado()


func _ao_iniciar_novo_dia(_dia: int) -> void:
	if resetar_todo_dia:
		resetar_tarefa()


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
		_audio_pegar.name = "AudioPegarMachado"
		_audio_pegar.max_distance = 12.0
		add_child(_audio_pegar)
	_audio_pegar.stream = som_pegar
	_audio_pegar.play()
