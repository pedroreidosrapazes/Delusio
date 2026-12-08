extends SceneTree

## Teste Automatizado Headless — Camada de Imersão Tátil e Micro-Interações:
## 1. FerramentaSway (Mouse Sway, Walk Bobbing, Swing + Camera Shake)
## 2. MinigameTimingHUD (CepoLenha, CercaQuebradaTarefa, JanelaAberta — acerto, erro, ESC, distância > 3.0m)
## 3. InteracaoSegurar (PocoInterativo, PlantacaoRegar, Lareira — zoom FOV -3°, soltar antes reseta, 100% conclui)

var _falhas: Array[String] = []


func _initialize() -> void:
	call_deferred("_executar")


func _verificar(condicao: bool, mensagem: String) -> void:
	if not condicao:
		_falhas.append(mensagem)
		push_error("FALHA: " + mensagem)


func _executar() -> void:
	print("=== INICIANDO TESTES DE GAME FEEL E MICRO-INTERAÇÕES ===\n")

	GameManager.definir_modo_jogo(GameManager.ModoJogo.ENDLESS)
	var cena := load("res://scenes/levels/world.tscn") as PackedScene
	_verificar(cena != null, "Não foi possível carregar res://scenes/levels/world.tscn.")
	if cena == null:
		quit(1)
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

	if gerente != null and player != null and hud != null:
		if gerente.intro_dia1 != null:
			gerente.intro_dia1.encerrar_se_ativa()
		gerente.ativar_sequencia_tarefas_dia()
		gerente.debug_modo_livre = true
		gerente.debug_ordem_livre_tarefas = true
		player.set_meta("_forcar_micro_interacoes_teste", true)

		await _teste_1_ferramenta_sway_e_shake(player)
		await _teste_2_timing_cepo_cerca_janela(gerente, player, hud, mundo)
		await _teste_3_segurar_poco_regar_lareira(gerente, player, hud, mundo)

	mundo.queue_free()
	await process_frame
	await process_frame

	if _falhas.is_empty():
		print("\nOK: Todos os testes de Game Feel e Micro-Interações passaram!")
		quit(0)
	else:
		push_error("\nERRO: %d falhas encontradas:" % _falhas.size())
		for f in _falhas:
			push_error(" - " + f)
		quit(1)


func _teste_1_ferramenta_sway_e_shake(player: Player) -> void:
	print("--- [1] Teste FerramentaSway + Camera Shake ---")
	player.equipar_machado()
	player.equipar_foice()
	player.definir_balde_visual(true, false)
	player.definir_tabuas_visual(true)
	player.definir_armadilha_visual(true)
	player.definir_trigo_visual(true)

	var sway: Node3D = player.camera.get_node_or_null("FerramentaSway") as Node3D
	_verificar(sway != null, "FerramentaSway deve ser criado dentro de Camera3D.")
	if sway == null:
		return

	for nome_item in ["MachadoPlayer", "FoiceMao", "BaldeMao", "TabuasMao", "ArmadilhaMao", "TrigoMao"]:
		_verificar(sway.get_node_or_null(nome_item) != null, "Ferramenta '%s' deve estar dentro de FerramentaSway." % nome_item)

	# 1.1 Mouse Sway
	sway.resetar()
	sway.registrar_movimento_mouse(Vector2(28.0, -14.0))
	sway.atualizar_movimento(0.016, 0.0, true, false)
	_verificar(sway.rotation.length() > 0.001, "Mouse sway deve rotacionar FerramentaSway em resposta ao movimento do mouse.")
	for _i in range(45):
		sway.atualizar_movimento(0.03, 0.0, true, false)
	_verificar(sway.rotation.length() < 0.005, "Mouse sway deve retornar suavemente ao centro após parar o mouse.")

	# 1.2 Walk Bobbing
	sway.resetar()
	sway.atualizar_movimento(0.05, 3.5, true, false)
	var pos_andar: Vector3 = sway.position
	_verificar(pos_andar.length() > 0.0005, "Walk bobbing deve aplicar oscilação quando velocidade > 0.5 no chão.")
	var tempo_andar: float = float(sway.get("_tempo_bob"))
	sway.resetar()
	sway.atualizar_movimento(0.05, 5.5, true, true)
	_verificar(float(sway.get("_tempo_bob")) > tempo_andar, "Walk bobbing deve ser mais rápido ao correr com Shift.")

	# 1.3 Uso de ferramenta + camera shake
	player.animar_uso_ferramenta(true)
	await create_timer(0.20).timeout
	_verificar(player._shake_restante > 0.0 or player._shake_intensidade > 0.0, "animar_uso_ferramenta(true) deve disparar camera shake no impacto.")
	await create_timer(0.25).timeout
	_verificar(player._shake_offset_pos.is_zero_approx() and player._shake_offset_rot.is_zero_approx(), "Camera shake deve zerar após concluir.")

	player.limpar_estado_itens_dia()


func _teste_2_timing_cepo_cerca_janela(gerente: GameManager, player: Player, hud: HUD, mundo: Node3D) -> void:
	print("--- [2] Teste MinigameTimingHUD (Cepo, Cerca, Janela) ---")
	var timing: Control = hud.obter_minigame_timing()
	_verificar(timing != null and not timing.visible, "MinigameTimingHUD deve existir no HUD e iniciar invisível.")
	if timing == null:
		return

	# 2.1 CepoLenha: colocar tora -> abrir timing -> erro não corta -> acerto corta sem pausar mundo
	var cepo := mundo.find_child("CepoLenha", true, false) as CepoLenha
	_verificar(cepo != null, "CepoLenha deve existir em world.tscn.")
	if cepo != null:
		player.equipar_machado()
		player.global_position = cepo.global_position + Vector3(0.0, 0.0, 1.4)
		cepo.interagir(player) # coloca tora
		_verificar(cepo._tem_tora_no_cepo and not timing.esta_ativo(), "1a interação no cepo coloca tora sem abrir timing ainda.")
		cepo.interagir(player) # abre timing
		_verificar(timing.esta_ativo() and timing.visible and not paused, "Rachar tora deve abrir timing sem pausar a SceneTree.")

		# Erro fora da zona alvo
		var alvo: Vector2 = timing.obter_intervalo_alvo()
		var x_fora: float = 4.0 if alvo.x > 10.0 else 214.0
		timing.definir_cursor_x_para_teste(x_fora)
		var acertou_erro: bool = timing.avaliar_tentativa()
		_verificar(not acertou_erro and timing.esta_ativo() and cepo.toras_rachadas == 0, "Erro fora da zona deve manter barra ativa para tentar novamente sem contar tora.")

		# Acerto dentro da zona alvo
		timing.definir_cursor_x_para_teste((alvo.x + alvo.y) * 0.5)
		var acertou_ok: bool = timing.avaliar_tentativa()
		_verificar(acertou_ok and not timing.esta_ativo() and not timing.visible, "Acerto no sweet spot deve fechar a barra de timing.")
		await create_timer(0.35).timeout
		_verificar(cepo.toras_rachadas == 1, "Acerto no timing deve executar o progresso da tora no cepo.")

	# 2.2 CercaQuebradaTarefa: ESC e distância > 3.0m cancelam limpo; acerto conclui
	var cerca := mundo.find_child("CercaQuebrada", true, false) as CercaQuebradaTarefa
	_verificar(cerca != null, "CercaQuebrada deve existir em world.tscn.")
	if cerca != null:
		player.adicionar_item(&"tabuas_cerca", 1)
		player.global_position = cerca.global_position + Vector3(0.0, 0.0, 1.5)
		cerca.interagir(player)
		_verificar(timing.esta_ativo(), "CercaQuebrada deve abrir MinigameTimingHUD.")
		timing.cancelar_timing()
		_verificar(not timing.esta_ativo() and not cerca.concluida, "Cancelar timing (ESC) não deve concluir a cerca.")

		cerca.interagir(player)
		_verificar(timing.esta_ativo(), "Deve permitir reabrir timing após cancelar.")
		player.global_position = cerca.global_position + Vector3(0.0, 0.0, 4.2)
		await process_frame
		await process_frame
		_verificar(not timing.esta_ativo() and not cerca.concluida, "Afastar > 3.0m deve cancelar timing automaticamente.")

		player.global_position = cerca.global_position + Vector3(0.0, 0.0, 1.5)
		cerca.interagir(player)
		var alvo_c: Vector2 = timing.obter_intervalo_alvo()
		timing.definir_cursor_x_para_teste((alvo_c.x + alvo_c.y) * 0.5)
		_verificar(timing.avaliar_tentativa() and cerca.concluida and gerente.esta_tarefa_concluida("consertar_cerca"), "Acerto na cerca deve concluir 'consertar_cerca' no GameManager.")

	# 2.3 JanelaAberta (Dia 2)
	gerente.dia_atual = 2
	gerente.iniciar_novo_dia()
	await process_frame
	gerente.ativar_sequencia_tarefas_dia()
	gerente.debug_ordem_livre_tarefas = true
	player.set_meta("_forcar_micro_interacoes_teste", true)

	var janela := mundo.find_child("JanelaAberta", true, false) as JanelaAberta
	_verificar(janela != null, "JanelaAberta deve existir em world.tscn.")
	if janela != null:
		gerente.jogador_com_tabuas = true
		player.global_position = janela.global_position + Vector3(0.0, 0.0, 1.2)
		janela.interagir(player)
		_verificar(timing.esta_ativo(), "JanelaAberta com tábuas deve abrir MinigameTimingHUD.")
		var alvo_j: Vector2 = timing.obter_intervalo_alvo()
		timing.definir_cursor_x_para_teste((alvo_j.x + alvo_j.y) * 0.5)
		_verificar(timing.avaliar_tentativa() and janela.janela_fechada and gerente.esta_tarefa_concluida("construir_janela"), "Acerto na janela deve fechar a janela e concluir 'construir_janela'.")


func _teste_3_segurar_poco_regar_lareira(gerente: GameManager, player: Player, hud: HUD, mundo: Node3D) -> void:
	print("--- [3] Teste InteracaoSegurar (Poço, Rega, Lareira) ---")
	var segurar: Control = hud.obter_interacao_segurar()
	_verificar(segurar != null and not segurar.visible, "InteracaoSegurar deve existir no HUD e iniciar invisível.")
	if segurar == null:
		return

	# Volta para Dia 1 para testar Poço e PlantacaoRegar
	gerente.dia_atual = 1
	gerente.iniciar_novo_dia()
	await process_frame
	gerente.ativar_sequencia_tarefas_dia()
	gerente.debug_ordem_livre_tarefas = true
	player.set_meta("_forcar_micro_interacoes_teste", true)

	var regar := mundo.find_child("RegarPlantacao", true, false) as PlantacaoRegar
	var poco := get_first_node_in_group("poco_interativo") as PocoInterativo
	var lareira := mundo.find_child("Lareira", true, false) as Lareira
	_verificar(regar != null and poco != null and lareira != null, "RegarPlantacao, PocoInterativo e Lareira devem existir em world.tscn.")
	if regar == null or poco == null or lareira == null:
		return

	var fov_base := player.camera.fov

	# 3.1 Poço: soltar antes reseta sem bugar; segurar 100% enche balde e reduz FOV
	regar.regador_testado = true
	regar.jogador_com_balde = true
	gerente.regador_testado = true
	gerente.jogador_com_balde = true
	player.definir_balde_visual(true, false)

	player.global_position = poco.global_position + Vector3(0.0, 0.0, 1.5)
	poco.interagir(player)
	_verificar(segurar.esta_ativo() and segurar.visible, "Poço deve iniciar InteracaoSegurar.")
	segurar.definir_hold_simulado(true)
	for _i in range(18):
		await process_frame
		segurar._process(0.05)
		player._process(0.05)
	_verificar(segurar.obter_progresso() > 0.35 and not gerente.balde_com_agua, "Segurar parcialmente deve avançar barra sem concluir ainda.")
	_verificar(player.camera.fov < fov_base - 0.8, "Segurar [E] deve aplicar zoom-in gradual na Camera3D.")

	# Soltar antes de encher -> reseta suavemente
	segurar.definir_hold_simulado(false)
	for _i in range(25):
		await process_frame
		segurar._process(0.05)
		player._process(0.05)
	_verificar(not segurar.esta_ativo() and not gerente.balde_com_agua, "Soltar [E] antes de 100% deve resetar suavemente sem encher o balde.")
	_verificar(is_equal_approx(player.camera.fov, fov_base) or absf(player.camera.fov - fov_base) < 0.25, "FOV da câmera deve retornar ao normal ao soltar.")

	# Agora segura até 100%
	poco.interagir(player)
	segurar.definir_hold_simulado(true)
	for _i in range(45):
		if not segurar.esta_ativo():
			break
		await process_frame
		segurar._process(0.05)
		player._process(0.05)
	_verificar(not segurar.esta_ativo() and gerente.balde_com_agua and player.balde_cheio, "Completar 100% no poço deve encher o balde no GameManager e no visual.")

	# 3.2 PlantacaoRegar: segurar 100% rega as plantas e conclui 'regar_horta'
	player.global_position = regar.global_position + Vector3(0.0, 0.0, 1.5)
	regar.interagir(player)
	_verificar(segurar.esta_ativo(), "RegarPlantacao com balde cheio deve iniciar InteracaoSegurar.")
	segurar.definir_hold_simulado(true)
	for _i in range(45):
		if not segurar.esta_ativo():
			break
		await process_frame
		segurar._process(0.05)
	_verificar(not segurar.esta_ativo() and regar.concluida and gerente.esta_tarefa_concluida("regar_horta"), "Completar 100% na plantação deve concluir 'regar_horta'.")

	# 3.3 Lareira: soltar antes apaga brasa prévia; segurar 100% acende lareira
	gerente.precisa_aquecer = true
	gerente.jogador_com_lenha = true
	player.global_position = lareira.global_position + Vector3(0.0, 0.0, 1.5)
	lareira.interagir(player)
	_verificar(segurar.esta_ativo(), "Lareira com lenha deve iniciar InteracaoSegurar.")
	segurar.definir_hold_simulado(true)
	for _i in range(15):
		await process_frame
		segurar._process(0.05)
	_verificar(lareira._luz_fogo.visible and not lareira.lareira_acesa, "Segurar parcialmente na lareira deve mostrar brasa prévia sem acender em definitivo.")
	segurar.definir_hold_simulado(false)
	for _i in range(25):
		if not segurar.esta_ativo():
			break
		await process_frame
		segurar._process(0.05)
	_verificar(not lareira.lareira_acesa and not lareira._luz_fogo.visible, "Soltar antes na lareira deve resetar brasa prévia limpo.")

	lareira.interagir(player)
	segurar.definir_hold_simulado(true)
	for _i in range(50):
		if not segurar.esta_ativo():
			break
		await process_frame
		segurar._process(0.05)
	_verificar(not segurar.esta_ativo() and lareira.lareira_acesa and gerente.lareira_acesa, "Completar 100% na lareira deve acender e registrar no GameManager.")
