class_name PlantacaoRegar
extends PlantacaoAboborasTarefa

## Controla a sequência de rega da plantação no Dia 1:
## Etapa 1: Regador automático quebra -> aponta RaioLocalizador para o Balde no Paiol.
## Etapa 4: Com o balde cheio de água, rega as plantas, escurece o solo e conclui a tarefa.

@export_category("Áudio Opcional da Rega")
@export var som_falha: AudioStream
@export var som_regar: AudioStream

var regador_testado: bool = false
var jogador_com_balde: bool = false
var balde_com_agua: bool = false
var plantas_regadas: bool = false

var _audio_falha: AudioStreamPlayer3D = null
var _audio_regar: AudioStreamPlayer3D = null
var _cor_solo_original: Color = Color.WHITE
var _solo_original_capturado: bool = false


func _init() -> void:
	super._init()
	id_tarefa = "regar_horta"
	nome_exibicao = "Regar as plantas"
	exigir_sequencia_direcional = false


func _ready() -> void:
	super._ready()
	prompt_interacao = "Regar Plantas"
	_capturar_cor_solo_original()


func obter_alvo_raio_localizador() -> Node3D:
	_sincronizar_do_manager()
	if not regador_testado:
		return self
	if not jogador_com_balde:
		var balde := _obter_balde_paiol()
		return balde if balde != null else self
	if not balde_com_agua:
		var poco := _obter_poco_interativo()
		return poco if poco != null else self
	return self


func usa_interacao_segurar() -> bool:
	if not pode_interagir() or concluida:
		return false
	_sincronizar_do_manager()
	return regador_testado and balde_com_agua


func interagir(jogador: Node3D = null) -> void:
	if GameManager.instance != null and GameManager.instance.dia_atual != 1:
		return
	if not pode_interagir():
		return
	if GameManager.instance != null and not GameManager.instance.verificar_permissao_tarefa(id_tarefa, true):
		return

	_sincronizar_do_manager()

	# Etapa 1: Primeira tentativa no regador automático -> falha mecânica
	if not regador_testado:
		_executar_falha_regador(jogador)
		return

	# Tentativa antes de encher o balde no poço
	if not balde_com_agua:
		if jogador_com_balde:
			_exibir_pensamento("O balde ainda está vazio. Preciso encher de água no poço velho.")
		else:
			_exibir_pensamento("O regador automático quebrou, preciso buscar água no poço velho.")
		_atualizar_raio_e_hud()
		return

	# Etapa 4: Balde cheio -> regar as plantas (segurar [E] com feedback crescente)
	if _iniciar_segurar_micro_interacao(
		jogador,
		1.7,
		func() -> void: concluir_interacao_direta(jogador),
		"Regando plantas"
	):
		return

	super.interagir(jogador)


func _executar_interacao(jogador: Node3D) -> void:
	if concluida:
		return

	plantas_regadas = true
	balde_com_agua = false
	jogador_com_balde = false
	_sincronizar_para_manager()

	var player := _resolver_player(jogador)
	if player != null and player.has_method("definir_balde_visual"):
		player.definir_balde_visual(false, false)

	_aplicar_solo_molhado(true)
	_tocar_som_regar()
	FabricaParticulasDelusio.disparar_burst_tarefa(get_parent() if get_parent() != null else self, &"agua", global_position)
	_exibir_pensamento("Plantas regadas.")

	concluida = true
	interacao_ativa = false
	for child in find_children("*", "CollisionShape3D"):
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = true

	if GameManager.instance != null:
		GameManager.instance.concluir_tarefa(id_tarefa)
	else:
		var manager := get_tree().current_scene.get_node_or_null("GameManager") if get_tree() != null and get_tree().current_scene != null else null
		if manager != null and manager.has_method("concluir_tarefa"):
			manager.concluir_tarefa(id_tarefa)


func _executar_falha_regador(jogador: Node3D) -> void:
	regador_testado = true
	_sincronizar_para_manager()

	_tocar_som_falha()
	nome_exibicao = "Pegue o balde no paiol e busque água no poço velho."
	prompt_interacao = "Precisa de água (Balde no Paiol)"
	_exibir_pensamento("O regador automático quebrou, preciso buscar água no poço velho.", 4.2)

	_atualizar_raio_e_hud()
	interagiu.emit(jogador)


func resetar_tarefa() -> void:
	_token_animacao += 1
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	var ativa_dia_1 := dia == 1
	if ativa_dia_1:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")
	regador_testado = false
	jogador_com_balde = false
	balde_com_agua = false
	plantas_regadas = not ativa_dia_1
	concluida = not ativa_dia_1
	interacao_ativa = ativa_dia_1
	nome_exibicao = "Regar as plantas"
	prompt_interacao = "Regar Plantas"
	_definir_animacao_regar_ativa(false)
	_aplicar_solo_molhado(not ativa_dia_1)

	for child in find_children("*", "CollisionShape3D"):
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not ativa_dia_1

	_sincronizar_para_manager()

	var player := _resolver_player(null)
	if player != null and player.has_method("definir_balde_visual"):
		player.definir_balde_visual(false, false)

	var balde := _obter_balde_paiol()
	if balde != null and balde.has_method("resetar_tarefa"):
		balde.resetar_tarefa()
	var poco := _obter_poco_interativo()
	if poco != null and poco.has_method("resetar_tarefa"):
		poco.resetar_tarefa()


func _ao_iniciar_novo_dia(_dia: int) -> void:
	resetar_tarefa()


func _sincronizar_do_manager() -> void:
	if GameManager.instance == null:
		return
	regador_testado = regador_testado or GameManager.instance.regador_testado
	jogador_com_balde = GameManager.instance.jogador_com_balde
	balde_com_agua = GameManager.instance.balde_com_agua
	plantas_regadas = plantas_regadas or GameManager.instance.plantas_regadas


func _sincronizar_para_manager() -> void:
	if GameManager.instance == null:
		return
	GameManager.instance.regador_testado = regador_testado
	GameManager.instance.jogador_com_balde = jogador_com_balde
	GameManager.instance.balde_com_agua = balde_com_agua
	GameManager.instance.plantas_regadas = plantas_regadas


func _atualizar_raio_e_hud() -> void:
	if GameManager.instance != null:
		GameManager.instance.atualizar_alvo_raio_localizador()
		GameManager.instance.atualizar_hud()
	elif get_tree() != null:
		var raio := get_tree().get_first_node_in_group("raio_localizador")
		var alvo := obter_alvo_raio_localizador()
		if raio != null and raio.has_method("ativar_em_alvo") and alvo != null:
			raio.ativar_em_alvo(alvo)


func _exibir_pensamento(texto: String, duracao: float = 3.5) -> void:
	if GameManager.instance != null:
		GameManager.instance.mostrar_pensamento(texto, duracao)
		GameManager.instance.status_temporario.emit(texto)
	else:
		var p := _resolver_player(null)
		if p != null and p.has_method("mostrar_aviso"):
			p.mostrar_aviso(texto)


func _capturar_cor_solo_original() -> void:
	if _solo_original_capturado:
		return
	var solo := _obter_malha_solo()
	if solo == null:
		return
	var mat := solo.get_active_material(0)
	if mat is BaseMaterial3D:
		var cop := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
		solo.set_surface_override_material(0, cop)
		_cor_solo_original = cop.albedo_color
		_solo_original_capturado = true


func _aplicar_solo_molhado(molhado: bool) -> void:
	_capturar_cor_solo_original()
	var solo := _obter_malha_solo()
	if solo == null:
		return
	var mat := solo.get_active_material(0)
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		if molhado:
			bm.albedo_color = Color(_cor_solo_original.r * 0.56, _cor_solo_original.g * 0.52, _cor_solo_original.b * 0.48, _cor_solo_original.a)
		else:
			bm.albedo_color = _cor_solo_original


func _obter_malha_solo() -> MeshInstance3D:
	var modelo := get_node_or_null(caminho_modelo)
	if modelo == null:
		return null
	return modelo.find_child("Canteiro_Terra", true, false) as MeshInstance3D


func _obter_balde_paiol() -> Node3D:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("balde_paiol") as Node3D


func _obter_poco_interativo() -> Node3D:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("poco_interativo") as Node3D


func _resolver_player(jogador: Node3D) -> Player:
	if jogador is Player:
		return jogador as Player
	if get_tree() != null:
		return get_tree().get_first_node_in_group("player") as Player
	return null


func _tocar_som_falha() -> void:
	if som_falha != null:
		if _audio_falha == null:
			_audio_falha = AudioStreamPlayer3D.new()
			_audio_falha.name = "AudioFalhaRegador"
			_audio_falha.max_distance = 14.0
			add_child(_audio_falha)
		_audio_falha.stream = som_falha
		_audio_falha.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"lanterna_bloqueada", global_position, -1.0, 14.0)


func _tocar_som_regar() -> void:
	if som_regar != null:
		if _audio_regar == null:
			_audio_regar = AudioStreamPlayer3D.new()
			_audio_regar.name = "AudioRegarPlantas"
			_audio_regar.max_distance = 16.0
			add_child(_audio_regar)
		_audio_regar.stream = som_regar
		_audio_regar.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"tarefa_agua", global_position, -2.0, 18.0)
