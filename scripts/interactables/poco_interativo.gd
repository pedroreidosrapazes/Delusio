class_name PocoInterativo
extends Interactable

## Poço velho interativo: enche o balde do jogador com água durante a tarefa de rega do Dia 1.

@export_category("Áudio Opcional")
@export var som_agua: AudioStream

var _audio_agua: AudioStreamPlayer3D = null
var _tween_poco: Tween = null
var _manivela_base_capturada: bool = false
var _rot_manivela_base: float = 0.0
var _y_balde_poco_base: float = 0.0


func _ready() -> void:
	prompt_interacao = "Encher Balde"
	exigir_lanterna_a_noite = false
	add_to_group("poco_interativo")

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)
	resetar_tarefa()


func usa_interacao_segurar() -> bool:
	if not pode_interagir():
		return false
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	if dia == 3:
		var gerente := GameManager.instance
		return gerente != null and not gerente.ferramentas_lavadas and gerente.jogador_com_ferramentas_sujas
	if dia != 1:
		return false
	var plantacao := _obter_plantacao_regar()
	return _obter_regador_testado(plantacao) and _obter_jogador_com_balde(plantacao) and not _obter_balde_com_agua(plantacao)


func interagir(jogador: Node3D = null) -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	if dia == 3:
		if not pode_interagir():
			return
		var gerente := GameManager.instance
		if gerente != null and not gerente.verificar_permissao_tarefa("limpar_ferramentas_poco", true):
			return
		if gerente != null and gerente.ferramentas_lavadas:
			return
		if gerente == null or not gerente.jogador_com_ferramentas_sujas:
			_exibir_pensamento("O poço velho... Preciso pegar as ferramentas sujas no paiol primeiro.", 3.5)
			return

		var player3 := _resolver_player(jogador)
		if _iniciar_segurar_micro_interacao(
			player3,
			1.8,
			func() -> void: _concluir_lavar_ferramentas_dia3(player3),
			"Lavando ferramentas",
			func(p: float) -> void: _atualizar_animacao_poco_progresso(p),
			func() -> void: _resetar_animacao_poco_parcial()
		):
			return

		_concluir_lavar_ferramentas_dia3(player3)
		return

	if dia != 1:
		return
	if not pode_interagir():
		return

	var plantacao := _obter_plantacao_regar()
	var regador_testado := _obter_regador_testado(plantacao)
	var com_balde := _obter_jogador_com_balde(plantacao)
	var balde_cheio := _obter_balde_com_agua(plantacao)

	if not regador_testado:
		_exibir_pensamento("Um poço velho... ainda tem água lá embaixo.", 3.0)
		return

	if not com_balde:
		_exibir_pensamento("Preciso pegar o balde no paiol primeiro para tirar água.", 3.5)
		return

	if balde_cheio:
		_exibir_pensamento("O balde já está cheio. Preciso voltar e regar as plantas.", 3.0)
		return

	var player := _resolver_player(jogador)
	if _iniciar_segurar_micro_interacao(
		player,
		1.9,
		func() -> void: _concluir_encher_balde_dia1(player, plantacao),
		"Enchendo balde",
		func(p: float) -> void: _atualizar_animacao_poco_progresso(p),
		func() -> void: _resetar_animacao_poco_parcial()
	):
		return

	_concluir_encher_balde_dia1(player, plantacao)


func _concluir_lavar_ferramentas_dia3(player: Player) -> void:
	var gerente := GameManager.instance
	if gerente == null or gerente.ferramentas_lavadas or not gerente.jogador_com_ferramentas_sujas:
		return
	gerente.ferramentas_lavadas = true
	gerente.jogador_com_ferramentas_sujas = false
	_animar_poco()
	_tocar_som_agua()
	var pai_fx := get_parent() if get_parent() != null else self
	FabricaParticulasDelusio.disparar_burst_tarefa(pai_fx, &"agua", global_position + Vector3(0.0, 0.9, 0.0))
	_exibir_pensamento("A água ficou toda turva... Preciso tirar isso da minha vista.", 4.2)
	gerente.concluir_tarefa("limpar_ferramentas_poco")
	interagiu.emit(player)


func _concluir_encher_balde_dia1(player: Player, plantacao: PlantacaoRegar) -> void:
	if _obter_balde_com_agua(plantacao):
		return
	# Etapa 3: Enche o balde com água
	if GameManager.instance != null:
		GameManager.instance.balde_com_agua = true
	if plantacao != null:
		plantacao.balde_com_agua = true
		plantacao.nome_exibicao = "Volte e regue as plantas."
		plantacao.prompt_interacao = "Regar Plantas (Balde Cheio)"

	if player != null and player.has_method("atualizar_agua_balde_visual"):
		player.atualizar_agua_balde_visual(true)

	_animar_poco()
	_tocar_som_agua()
	_exibir_pensamento("O balde está cheio. Agora posso regar as plantas.", 3.8)
	_atualizar_raio_e_hud(plantacao)
	interagiu.emit(player)


func _atualizar_animacao_poco_progresso(progresso: float) -> void:
	if not is_inside_tree():
		return
	var raiz := get_parent() if get_parent() != null else self
	var manivela := raiz.find_child("Poco_Sarilho_Manivela", true, false) as Node3D
	var balde_poco := raiz.find_child("Poco_Balde_Corda", true, false) as Node3D
	if not _manivela_base_capturada:
		_manivela_base_capturada = true
		if manivela != null:
			_rot_manivela_base = manivela.rotation.x
		if balde_poco != null:
			_y_balde_poco_base = balde_poco.position.y
	if manivela != null:
		manivela.rotation.x = _rot_manivela_base + (progresso * TAU * 1.4)
	if balde_poco != null:
		balde_poco.position.y = _y_balde_poco_base - (sin(clampf(progresso, 0.0, 1.0) * PI) * 0.35)


func _resetar_animacao_poco_parcial() -> void:
	if not is_inside_tree() or not _manivela_base_capturada:
		return
	var raiz := get_parent() if get_parent() != null else self
	var balde_poco := raiz.find_child("Poco_Balde_Corda", true, false) as Node3D
	if balde_poco != null:
		balde_poco.position.y = _y_balde_poco_base


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	var ativa_no_dia := (dia == 1 or dia == 3)
	prompt_interacao = "Lavar ferramentas no poço" if dia == 3 else "Encher Balde"
	interacao_ativa = ativa_no_dia
	for child in find_children("*", "CollisionShape3D", true, false):
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not ativa_no_dia
	if _tween_poco != null and _tween_poco.is_valid():
		_tween_poco.kill()


func _ao_iniciar_novo_dia(_dia: int) -> void:
	resetar_tarefa()


func _animar_poco() -> void:
	if not is_inside_tree():
		return
	var raiz := get_parent() if get_parent() != null else self
	var manivela := raiz.find_child("Poco_Sarilho_Manivela", true, false) as Node3D
	var balde_poco := raiz.find_child("Poco_Balde_Corda", true, false) as Node3D
	if manivela == null and balde_poco == null:
		return

	if _tween_poco != null and _tween_poco.is_valid():
		_tween_poco.kill()

	_tween_poco = create_tween().set_parallel(true)
	if manivela != null:
		var rot_orig := manivela.rotation.x
		_tween_poco.tween_property(manivela, "rotation:x", rot_orig + TAU, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if balde_poco != null:
		var y_orig := balde_poco.position.y
		var seq := create_tween()
		seq.tween_property(balde_poco, "position:y", y_orig - 0.35, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		seq.tween_property(balde_poco, "position:y", y_orig, 0.40).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _obter_plantacao_regar() -> PlantacaoRegar:
	if get_tree() == null:
		return null
	for n in get_tree().get_nodes_in_group("tarefas"):
		if n is PlantacaoRegar:
			return n as PlantacaoRegar
	return null


func _obter_regador_testado(plantacao: PlantacaoRegar) -> bool:
	if GameManager.instance != null and GameManager.instance.regador_testado:
		return true
	return plantacao != null and plantacao.regador_testado


func _obter_jogador_com_balde(plantacao: PlantacaoRegar) -> bool:
	if GameManager.instance != null and GameManager.instance.jogador_com_balde:
		return true
	return plantacao != null and plantacao.jogador_com_balde


func _obter_balde_com_agua(plantacao: PlantacaoRegar) -> bool:
	if GameManager.instance != null and GameManager.instance.balde_com_agua:
		return true
	return plantacao != null and plantacao.balde_com_agua


func _atualizar_raio_e_hud(plantacao: PlantacaoRegar) -> void:
	if GameManager.instance != null:
		GameManager.instance.atualizar_alvo_raio_localizador()
		GameManager.instance.atualizar_hud()
	elif get_tree() != null and plantacao != null:
		var raio := get_tree().get_first_node_in_group("raio_localizador")
		if raio != null and raio.has_method("ativar_em_alvo"):
			raio.ativar_em_alvo(plantacao)


func _exibir_pensamento(texto: String, duracao: float = 3.5) -> void:
	if GameManager.instance != null:
		GameManager.instance.mostrar_pensamento(texto, duracao)
		GameManager.instance.status_temporario.emit(texto)
	else:
		var p := _resolver_player(null)
		if p != null and p.has_method("mostrar_aviso"):
			p.mostrar_aviso(texto)


func _resolver_player(jogador: Node3D) -> Player:
	if jogador is Player:
		return jogador as Player
	if get_tree() != null:
		return get_tree().get_first_node_in_group("player") as Player
	return null


func _tocar_som_agua() -> void:
	if som_agua != null:
		if _audio_agua == null:
			_audio_agua = AudioStreamPlayer3D.new()
			_audio_agua.name = "AudioEncherBalde"
			_audio_agua.max_distance = 16.0
			add_child(_audio_agua)
		_audio_agua.stream = som_agua
		_audio_agua.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"tarefa_agua", global_position, -1.5, 18.0)
