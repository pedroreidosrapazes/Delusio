class_name PilhaLenha
extends Interactable

## Pilha de lenha no quintal usada para aquecer a lareira quando anoitece.
## Só libera a coleta após o jogador tentar dormir e sentir frio (precisa_aquecer == true).

signal lenha_coletada

@export var som_pegar: AudioStream

var precisa_aquecer_local: bool = false
var jogador_com_lenha_local: bool = false

var _toras_superiores: Node3D = null


func _init() -> void:
	exigir_lanterna_a_noite = false
	exigir_sequencia_direcional = false


func _ready() -> void:
	add_to_group("pilhas_lenha")
	prompt_interacao = "Pegar lenha"
	_toras_superiores = get_node_or_null("MalhaPilha/TorasSuperiores") as Node3D
	_aplicar_estado_coletado(false)

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)


func pode_interagir() -> bool:
	return super.pode_interagir() and not _esta_com_lenha() and not _lareira_esta_acesa()


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return

	var livre_debug := GameManager.instance != null and GameManager.instance.has_method("esta_interacao_livre_debug") and GameManager.instance.esta_interacao_livre_debug()
	if not _precisa_aquecer() and not livre_debug:
		if GameManager.instance != null:
			GameManager.instance.mostrar_pensamento("Não preciso de lenha agora.", 3.0)
			GameManager.instance.status_temporario.emit("Não preciso de lenha agora.")
		return

	super.interagir(jogador)


func _executar_interacao(_jogador: Node3D) -> void:
	if _esta_com_lenha() or _lareira_esta_acesa():
		return

	jogador_com_lenha_local = true
	interacao_ativa = false
	_aplicar_estado_coletado(true)

	var pai_fx: Node = get_parent() if get_parent() != null else self
	var stream_pegar: AudioStream = som_pegar if som_pegar != null else BancoAudioDelusio.obter_sfx(&"item_coletar")
	if stream_pegar != null and is_inside_tree():
		var audio := AudioStreamPlayer3D.new()
		audio.stream = stream_pegar
		audio.bus = BancoAudioDelusio.resolver_bus(&"SFX")
		audio.max_distance = 14.0
		pai_fx.add_child(audio)
		audio.global_position = global_position
		audio.finished.connect(audio.queue_free)
		audio.play()

	if GameManager.instance != null:
		GameManager.instance.registrar_coleta_lenha_lareira()
		GameManager.instance.atualizar_alvo_raio_localizador()

	lenha_coletada.emit()


func _precisa_aquecer() -> bool:
	if GameManager.instance != null:
		if GameManager.instance.precisa_aquecer:
			return true
		if GameManager.instance.dia_atual >= 2 and GameManager.instance._tarefas_liberadas and GameManager.instance._fila_tarefas_ativa.has("acender_lareira") and not GameManager.instance.esta_tarefa_concluida("acender_lareira"):
			return true
		return GameManager.instance.obter_id_tarefa_atual() == "acender_lareira"
	return precisa_aquecer_local


func _esta_com_lenha() -> bool:
	if GameManager.instance != null:
		return GameManager.instance.jogador_com_lenha
	return jogador_com_lenha_local


func _lareira_esta_acesa() -> bool:
	if GameManager.instance != null:
		return GameManager.instance.lareira_acesa
	return false


func _aplicar_estado_coletado(coletada: bool) -> void:
	if _toras_superiores != null:
		_toras_superiores.visible = not coletada
	prompt_interacao = "Lenha recolhida" if coletada else "Pegar lenha"


func _ao_iniciar_novo_dia(_dia: int) -> void:
	precisa_aquecer_local = false
	jogador_com_lenha_local = false
	interacao_ativa = true
	_aplicar_estado_coletado(false)
