extends SceneTree

## Teste Automatizado Headless — Debug Mode Livre (Sandbox, Horários, Movimento e Mecânicas):
## Valida:
## 1. Ativação do sandbox livre (portas destrancadas, lanterna liberada, tempo congelado, ordem livre de tarefas)
## 2. Troca de horário livre (Manhã, Meio-dia, Tarde, Noite, Madrugada, slider de hora, atalho [T]/[N])
## 3. Movimentação livre (Modo Voar [V], Noclip, multiplicador de velocidade, teleporte e pontos do mapa)
## 4. Interação livre com mecânicas (PilhaLenha, Lareira, CaixaFusiveis, tarefas fora de ordem, ferramentas)
## 5. PainelDebugMode ([F1]) e isolamento do Modo História

var _falhas: Array[String] = []


func _initialize() -> void:
	call_deferred("_executar")


func _verificar(condicao: bool, mensagem: String) -> void:
	if not condicao:
		_falhas.append(mensagem)
		push_error("FALHA: " + mensagem)


func _enviar_tecla(alvo: Node, keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	ev.echo = false
	alvo._unhandled_input(ev)


func _executar() -> void:
	print("=== INICIANDO TESTE: DEBUG MODE LIVRE ===\n")

	GameManager.definir_modo_jogo(GameManager.MODO_DEBUG)
	var cena := load("res://scenes/levels/world.tscn") as PackedScene
	_verificar(cena != null, "Não foi possível carregar res://scenes/levels/world.tscn.")
	if cena == null:
		_finalizar()
		return

	var mundo := cena.instantiate() as Node3D
	root.add_child(mundo)
	current_scene = mundo
	await process_frame
	await physics_frame

	var gerente := mundo.get_node_or_null("GameManager") as GameManager
	var player := mundo.get_node_or_null("CharacterBody3D") as Player
	var hud := mundo.get_node_or_null("Hud") as HUD

	_verificar(gerente != null and player != null and hud != null, "GameManager, Player e HUD devem existir em world.tscn.")
	if gerente == null or player == null or hud == null:
		_finalizar()
		return

	# 1. Ativar Sandbox Debug Livre
	gerente.ativar_sandbox_debug(true)
	await process_frame

	_verificar(gerente.esta_em_sandbox_debug(), "esta_em_sandbox_debug() deve retornar true.")
	_verificar(player.lanterna_desbloqueada, "Lanterna deve ficar desbloqueada durante o dia no Debug Mode.")
	_verificar(hud.caderno_habilitado, "Caderno [X] deve estar habilitado desde o início no Debug Mode.")

	for porta in get_nodes_in_group("portas"):
		if porta is PortaEntrada:
			_verificar(not (porta as PortaEntrada).bloqueada, "Portas devem estar destrancadas no Debug Mode.")

	# Tempo congelado por padrão no sandbox
	var tempo_antes := gerente.tempo_dia_restante
	gerente.processar_tempo_dia(15.0)
	_verificar(is_equal_approx(gerente.tempo_dia_restante, tempo_antes), "Tempo do dia deve ficar congelado quando debug_tempo_congelado=true.")

	# Ordem livre de tarefas
	_verificar(gerente.verificar_permissao_tarefa("regar_horta", false), "Ordem livre deve permitir 'regar_horta' sem fazer tarefas anteriores.")
	_verificar(gerente.verificar_permissao_tarefa("consertar_caixa_agua", false), "Ordem livre deve permitir 'consertar_caixa_agua' diretamente.")

	# 2. Mudança de horário livre
	gerente.debug_definir_horario(1, 0.75)
	_verificar(gerente.horario_atual == 1, "debug_definir_horario(1) deve mudar para Tarde (1).")
	gerente.debug_definir_horario(2)
	_verificar(gerente.horario_atual == 2, "debug_definir_horario(2) deve mudar para Noite (2).")
	gerente.debug_definir_hora_dia(12.0)
	_verificar(gerente.horario_atual == 0 and gerente.obter_hora_formatada() == "12:00", "debug_definir_hora_dia(12.0) deve ajustar para 12:00 (atual: %s)." % gerente.obter_hora_formatada())
	_enviar_tecla(hud, KEY_T)
	_verificar(gerente.horario_atual == 1, "[T] no Debug Mode deve avançar de Dia (0) para Tarde (1).")

	var pos_antes_madrugada := player.global_position
	gerente.debug_iniciar_madrugada(false)
	_verificar(gerente.evento_madrugada_ativo and gerente.horario_atual == 2, "debug_iniciar_madrugada(false) deve ativar madrugada.")
	_verificar(player.global_position.distance_to(pos_antes_madrugada) < 0.01, "debug_iniciar_madrugada(false) deve manter o jogador onde está.")
	gerente.debug_definir_horario(0, 0.0)
	_verificar(not gerente.evento_madrugada_ativo and gerente.horario_atual == 0, "debug_definir_horario(0) deve sair da madrugada e voltar ao Dia.")

	# 3. Movimentação livre (Voar, Noclip, Velocidade, Teleporte)
	_enviar_tecla(hud, KEY_V)
	_verificar(player.debug_voo_ativo, "[V] deve ativar Modo Voar no Debug Mode.")
	player.definir_debug_noclip(true)
	_verificar(player.debug_noclip_ativo and player._colisao_corpo.disabled, "Noclip deve desabilitar colisão do corpo enquanto voa.")
	player.definir_debug_voo(false)
	_verificar(not player.debug_voo_ativo and not player.debug_noclip_ativo and not player._colisao_corpo.disabled, "Desligar Modo Voar deve restaurar colisão do corpo.")
	player.definir_debug_velocidade(4.0)
	_verificar(is_equal_approx(player.debug_multiplicador_velocidade, 4.0), "Multiplicador de velocidade deve atualizar para 4.0x.")

	var pontos_tp := gerente.debug_obter_pontos_teleporte()
	_verificar(pontos_tp.size() >= 8, "debug_obter_pontos_teleporte() deve descobrir >= 8 pontos do mapa (atual: %d)." % pontos_tp.size())
	if not pontos_tp.is_empty():
		var destino := pontos_tp[-1]["pos"] as Vector3
		player.teleportar_debug(destino)
		_verificar(player.global_position.distance_to(destino) < 0.01, "teleportar_debug() deve mover o jogador para o ponto escolhido.")

	# 4. Interação livre com mecânicas e ferramentas
	player.debug_equipar_todas_ferramentas_e_itens()
	_verificar(player.tem_foice and player.tem_machado and player.possui_item(&"silver_tape", 5) and player.possui_item(&"tabuas_cerca", 5),
		"debug_equipar_todas_ferramentas_e_itens() deve entregar todas as ferramentas e itens.")

	var pilha := mundo.find_child("PilhaLenha", true, false) as PilhaLenha
	var lareira := mundo.find_child("Lareira", true, false) as Lareira
	var caixa_luz := mundo.find_child("caixa_de_luz", true, false)
	var caixa_fus := caixa_luz.find_children("*", "CaixaFusiveis", true, false)[0] as CaixaFusiveis if caixa_luz != null else null
	if pilha != null:
		gerente.precisa_aquecer = false
		gerente.jogador_com_lenha = false
		pilha.interagir(player)
		_verificar(gerente.jogador_com_lenha, "PilhaLenha deve entregar lenha durante o dia em Debug Mode.")
	if lareira != null:
		gerente.jogador_com_lenha = false
		lareira.interagir(player)
		_verificar(lareira.lareira_acesa and gerente.lareira_acesa, "Lareira deve acender livremente no Debug Mode.")
	if caixa_fus != null:
		caixa_fus.interagir(player)
		_verificar(player.esta_com_lanterna_acesa() == false and player.esta_em_interacao_sequencia(), "CaixaFusiveis deve permitir interação de teste no Debug Mode.")
		player.cancelar_interacao_sequencia()

	var antes_queda := gerente.debug_alternar_queda_energia()
	_verificar(antes_queda, "debug_alternar_queda_energia() deve ativar queda de energia.")
	var depois_queda := gerente.debug_alternar_queda_energia()
	_verificar(not depois_queda, "debug_alternar_queda_energia() deve restaurar energia.")

	gerente.debug_concluir_todas_tarefas()
	_verificar(gerente.tarefas_concluidas >= gerente.tarefas_totais, "debug_concluir_todas_tarefas() deve completar todas as tarefas.")
	gerente.debug_resetar_tarefas_dia()
	_verificar(gerente.tarefas_concluidas == 0, "debug_resetar_tarefas_dia() deve zerar tarefas concluídas.")

	# 5. PainelDebugMode ([F1]) e bloqueio no Modo História
	_enviar_tecla(hud, KEY_F1)
	await process_frame
	var painel_dbg := hud.obter_painel_debug()
	_verificar(painel_dbg != null and painel_dbg.visible, "[F1] deve abrir PainelDebugMode no Debug Mode.")
	_enviar_tecla(hud, KEY_F1)
	await process_frame
	_verificar(painel_dbg != null and not painel_dbg.visible, "[F1] novamente deve fechar PainelDebugMode.")

	gerente.modo_jogo = GameManager.ModoJogo.HISTORIA
	hud.permitir_atalhos_debug_em_historia = false
	_verificar(not gerente.esta_em_sandbox_debug(), "Modo História não pode estar em sandbox debug.")
	_enviar_tecla(hud, KEY_F1)
	_enviar_tecla(hud, KEY_V)
	await process_frame
	_verificar(not painel_dbg.visible and not player.debug_voo_ativo, "Atalhos [F1]/[V] devem ficar bloqueados no Modo História.")

	mundo.queue_free()
	await process_frame
	await process_frame
	BancoAudioDelusio.limpar_cache()
	_finalizar()


func _finalizar() -> void:
	if _falhas.is_empty():
		print("\nOK: Debug Mode Livre validado (movimentação, horários, teleporte, mecânicas e painel [F1])!")
		quit(0)
	else:
		push_error("\nERRO: %d falhas no teste de Debug Mode Livre:" % _falhas.size())
		for f in _falhas:
			push_error(" - " + f)
		quit(1)
