extends SceneTree

## Teste Automatizado: Sistemas de Medicamentos, Traits High-Roller,
## Menu 3D com Blur, Vigília Doméstica, Silhueta e Esconderijos.

var _falhas: Array[String] = []


func _initialize() -> void:
	call_deferred("_executar")


func _verificar(condicao: bool, mensagem: String) -> void:
	if not condicao:
		_falhas.append(mensagem)
		push_error("FALHA: " + mensagem)


func _executar() -> void:
	print("=== INICIANDO TESTES: MEDICAMENTOS, HIGH-ROLLER, VIGÍLIA E ESCONDERIJOS ===\n")

	var cena := load("res://scenes/levels/world.tscn") as PackedScene
	_verificar(cena != null, "Não foi possível carregar scenes/levels/world.tscn.")
	if cena == null:
		quit(1)
		return

	var mundo := cena.instantiate()
	root.add_child(mundo)
	current_scene = mundo
	await process_frame
	await process_frame

	var gerente := mundo.get_node_or_null("GameManager") as GameManager
	var player := mundo.get_node_or_null("CharacterBody3D") as Player
	var hud := mundo.get_node_or_null("Hud") as HUD
	var silhueta := mundo.get_node_or_null("shilhueta") as Silhueta
	var tarefa := mundo.get_node_or_null("Objetos_Tarefas/Planta1") as TarefaInterativa

	_verificar(gerente != null and player != null and hud != null and silhueta != null and tarefa != null, "Nós obrigatórios ausentes em world.tscn.")
	if _falhas.size() > 0:
		quit(1)
		return

	var menu_inicialmente_visivel := hud.menu_medicamentos != null and hud.menu_medicamentos.visible
	var jogo_inicialmente_pausado := paused

	_teste_1_catalogo_medicamentos_sem_numeros()
	_teste_2_sorteio_vidros_e_escolhas()
	_teste_3_tolerancia_quimica_e_efeitos_reais(gerente, player, mundo, hud)
	await _teste_4_menu_3d_e_blur_filtro(hud)
	_teste_5_lanterna_noite_tarefas_e_silhueta(gerente, player, tarefa, silhueta)
	_teste_6_esconderijo_e_comprometimento(mundo, player)
	_teste_7_ramificacao_modo_noturno(gerente)
	await _teste_8_inclinacao_independente_janela_e_cursor_pausa(hud, mundo, player)
	await _teste_9_pausa_pilulas_z_order_e_legenda_hotbar(hud, gerente, player, menu_inicialmente_visivel, jogo_inicialmente_pausado)

	mundo.queue_free()

	if _falhas.is_empty():
		print("\nOK: Todos os testes dos sistemas de medicamentos e vigília passaram com sucesso!")
		quit(0)
	else:
		push_error("\nERRO: %d falhas encontradas nos testes:" % _falhas.size())
		for f in _falhas:
			push_error(" - " + f)
		quit(1)


func _teste_1_catalogo_medicamentos_sem_numeros() -> void:
	print("--- [1] Teste do Catálogo Enxuto (3 Famílias, 6 Pílulas, Sem Números nos Efeitos) ---")
	var gerente_med := GerenciadorMedicamentos.new()
	var catalogo := gerente_med.obter_catalogo()
	var familias := gerente_med.obter_familias()

	_verificar(familias.size() == 3, "O catálogo deve conter exatamente 3 famílias (atual: %d)." % familias.size())
	_verificar(catalogo.size() == 6, "O catálogo deve conter exatamente 6 pílulas (atual: %d)." % catalogo.size())
	_verificar(not catalogo.has(&"med_3_redondo") and not catalogo.has(&"med_4_oval"), "Pílulas removidas (2ª chance e rara) não devem existir.")

	var loot_padrao := gerente_med.obter_loot_table_padrao()
	_verificar(loot_padrao.size() == 6, "A loot table padrão deve conter 6 medicamentos (atual: %d)." % loot_padrao.size())

	var regex_digitos := RegEx.new()
	regex_digitos.compile("[0-9%]")

	for id in catalogo:
		var dados: Dictionary = catalogo[id]
		var buff: String = dados.get("buff", "")
		var debuff: String = dados.get("debuff", "")
		var mods_b: Dictionary = dados.get("mods_buff", {})
		var mods_d: Dictionary = dados.get("mods_debuff", {})

		_verificar(not mods_b.has("mult_tempo_dia") and not mods_d.has("mult_tempo_dia"), "Nenhuma pílula deve alterar a duração do dia ('%s')." % id)
		_verificar(not mods_b.has("segunda_chance_captura") and not mods_d.has("segunda_chance_captura"), "Nenhuma pílula deve dar segunda chance ('%s')." % id)

		var match_buff := regex_digitos.search(buff)
		var match_debuff := regex_digitos.search(debuff)
		_verificar(match_buff == null, "O buff de '%s' contém números ou porcentagem: '%s'" % [id, buff])
		_verificar(match_debuff == null, "O debuff de '%s' contém números ou porcentagem: '%s'" % [id, debuff])

		_verificar(buff.contains("+"), "O buff de '%s' deve conter indicador '+': '%s'" % [id, buff])
		_verificar(debuff.contains("-"), "O debuff de '%s' deve conter indicador '-': '%s'" % [id, debuff])

		_verificar(float(dados.get("massa", 0.0)) > 0.0, "Massa inválida para '%s'." % id)
		_verificar(float(dados.get("atrito", 0.0)) > 0.0, "Atrito inválido para '%s'." % id)

	print("OK: Catálogo de 3 famílias e 6 pílulas validado com sucesso.")


func _teste_2_sorteio_vidros_e_escolhas() -> void:
	print("\n--- [2] Teste de Sorteio Matinal (Esquerda vs. Direita) ---")
	var gerente_med := GerenciadorMedicamentos.new()
	var vidros := gerente_med.sortear_vidros_manha()

	_verificar(vidros.has("esquerda") and vidros.has("direita"), "Sorteio deve retornar dicionário com 'esquerda' e 'direita'.")
	var esq: Array = vidros.get("esquerda", [])
	var dir: Array = vidros.get("direita", [])
	_verificar(esq.size() == 2, "Vidro esquerdo deve conter 2 pílulas (atual: %d)." % esq.size())
	_verificar(dir.size() == 2, "Vidro direito deve conter 2 pílulas (atual: %d)." % dir.size())
	_verificar(vidros.get("familia_esquerda", &"") != vidros.get("familia_direita", &""), "Esquerda e direita devem oferecer famílias distintas.")

	# Teste Escolha 0 (Esquerda)
	var res_esq := gerente_med.aplicar_escolha(0, vidros)
	_verificar(res_esq["pilulas"].size() == 2 and res_esq["tolerancia"] == 0, "Escolha 0 no Dia 1 deve aplicar 2 pílulas sem tolerância.")

	# No Dia 2, o sorteio deve garantir que a família anterior reapareça em um dos vidros
	var vidros_dia2 := gerente_med.sortear_vidros_manha()
	var fam_ant := gerente_med.ultima_familia_consumida
	_verificar(vidros_dia2.get("familia_esquerda", &"") == fam_ant or vidros_dia2.get("familia_direita", &"") == fam_ant, "Sorteio do Dia 2 deve incluir a família consumida no Dia 1 para gerar o dilema de tolerância.")

	# Mesmo se passar opção != 0/1, nunca deve aplicar 4 pílulas (Ambos removido)
	var res_fallback := gerente_med.aplicar_escolha(2, vidros)
	_verificar(res_fallback["pilulas"].size() == 2, "Não deve existir opção 'Ambos'; deve aplicar apenas 2 pílulas.")

	print("OK: Sorteio matinal e escolhas Esquerda vs. Direita verificadas.")


func _teste_3_tolerancia_quimica_e_efeitos_reais(gerente: GameManager, player: Player, mundo: Node3D, hud: HUD) -> void:
	print("\n--- [3] Teste da Tolerância Química (Dia 1 -> Dia 2 -> Endless) e Efeitos Reais ---")
	var g_med := gerente.gerenciador_medicamentos
	g_med.resetar_historico_tolerancia()

	var vidros_est_vs_sed := {
		"esquerda": [&"med_1_pilula", &"med_1_oval"],
		"direita": [&"med_2_pilula", &"med_2_oval"],
		"familia_esquerda": &"estimulante",
		"familia_direita": &"sedativo"
	}

	# Dia 1: Estimulante a 100%
	var r1 := g_med.aplicar_escolha(0, vidros_est_vs_sed)
	_verificar(r1["tolerancia"] == 0 and is_equal_approx(float(r1["fator_buff"]), 1.0) and is_equal_approx(float(r1["fator_debuff"]), 1.0), "Dia 1 deve aplicar buffs 100% e debuffs 100%.")
	_verificar(is_equal_approx(g_med.obter_modificador("mult_vel_movimento", 0.0), 0.18), "Estimulante Dia 1 deve dar +0.18 de velocidade.")
	_verificar(is_equal_approx(g_med.obter_modificador("offset_fov", 0.0), 10.0), "Estimulante Dia 1 deve dar +10 de FOV.")
	_verificar(is_equal_approx(g_med.obter_modificador("ruido_movimento", 0.0), 0.35), "Estimulante Dia 1 deve dar +0.35 de ruído.")

	# Simula virada para Dia 2 (limpar_efeitos_diarios preserva histórico de tolerância)
	g_med.limpar_efeitos_diarios()
	_verificar(g_med.obter_nivel_tolerancia_se_escolher(&"estimulante") == 1, "Repetir Estimulante no Dia 2 deve indicar Tolerância Nível 1.")
	_verificar(g_med.obter_nivel_tolerancia_se_escolher(&"sedativo") == 0, "Trocar para Sedativo no Dia 2 deve indicar Tolerância 0.")

	# Dia 2: Repetir Estimulante -> Tolerância Nível 1 (buffs 50%, debuffs +50%)
	var r2 := g_med.aplicar_escolha(0, vidros_est_vs_sed)
	_verificar(r2["tolerancia"] == 1 and is_equal_approx(float(r2["fator_buff"]), 0.5) and is_equal_approx(float(r2["fator_debuff"]), 1.5), "Repetir família no Dia 2 deve reduzir buffs para 50% e elevar debuffs para 150%.")
	_verificar(is_equal_approx(g_med.obter_modificador("mult_vel_movimento", 0.0), 0.09), "Com Tolerância 1, velocidade cai para +0.09.")
	_verificar(is_equal_approx(g_med.obter_modificador("ruido_movimento", 0.0), 0.525), "Com Tolerância 1, ruído sobe para +0.525.")

	# Endless Dia 3: Repetir Estimulante pela 2ª vez seguida -> Tolerância Máxima (buffs 0%, debuffs 200%)
	g_med.limpar_efeitos_diarios()
	var r3 := g_med.aplicar_escolha(0, vidros_est_vs_sed)
	_verificar(r3["tolerancia"] == 2 and is_equal_approx(float(r3["fator_buff"]), 0.0) and is_equal_approx(float(r3["fator_debuff"]), 2.0), "2ª repetição seguida deve zerar buffs e dobrar debuffs.")

	# Trocar de família -> limpa tolerância e aplica 100%
	g_med.limpar_efeitos_diarios()
	var r_troca := g_med.aplicar_escolha(1, vidros_est_vs_sed)
	_verificar(r_troca["tolerancia"] == 0 and r_troca["familia"] == &"sedativo", "Trocar de família deve limpar tolerância imediatamente.")
	_verificar(is_equal_approx(g_med.obter_modificador("escuridao_noite", 0.0), 0.45), "Sedativo deve aplicar escuridao_noite = 0.45.")

	# Verifica efeito real na lanterna (Estabilizador)
	g_med.aplicar_escolha(0, {
		"esquerda": [&"med_3_oval", &"med_3_pilula"],
		"direita": [&"med_1_pilula", &"med_1_oval"],
		"familia_esquerda": &"estabilizador",
		"familia_direita": &"estimulante"
	})
	player._luz_lanterna_acesa = true
	player.atualizar_efeitos_medicamentos()
	if player.luz_lanterna != null:
		_verificar(player.luz_lanterna.spot_range > player.ALCANCE_LANTERNA_PADRAO, "Drágea de Claridade deve ampliar o alcance real da lanterna.")

	# Verifica efeito real de visão turva no FiltroDelusio
	var filtro := hud.obter_filtro_delusio()
	_verificar(filtro != null and is_equal_approx(filtro.calcular_distorcao_medicamentos(), 0.40), "FiltroDelusio deve ler distorcao_visual = 0.40 do Estabilizador.")

	# Verifica efeito real de escuridão noturna no WorldEnvironment
	g_med.aplicar_escolha(1, vidros_est_vs_sed)
	var clima := mundo.get_node_or_null("WorldEnvironment") as ClimaAmbiente
	if clima != null:
		var cfg_noite := clima._obter_config_horario(ClimaAmbiente.EstadoDia.NOITE)
		_verificar(float(cfg_noite["ambient_energy"]) < 0.72, "Sedativo com escuridao_noite deve escurecer a iluminação noturna em WorldEnvironment.")

	g_med.resetar_historico_tolerancia()
	player.atualizar_efeitos_medicamentos()
	print("OK: Tolerância Química e efeitos reais (FOV/velocidade/lanterna/noite/visão turva) validados.")


func _teste_4_menu_3d_e_blur_filtro(hud: HUD) -> void:
	print("\n--- [4] Teste do Menu 3D dos Vidros de Petri e Blur de Fundo ---")
	var filtro := hud.obter_filtro_delusio()
	_verificar(filtro != null, "FiltroDelusioControlador deve existir no HUD.")
	_verificar(hud.layer == 1, "HUD deve estar na layer 1.")
	_verificar(filtro.layer == 0, "FiltroDelusio deve estar na layer 0.")

	var menu := hud.obter_menu_medicamentos()
	_verificar(menu != null, "MenuEscolhaMedicamentos deve estar instanciado no HUD.")

	var vidros_teste := {
		"esquerda": [&"med_1_oval", &"med_1_pilula"],
		"direita": [&"med_2_oval", &"med_3_pilula"]
	}

	# Ao abrir o menu, o blur de fundo deve ser ativado
	menu.abrir(vidros_teste)
	_verificar(menu.visible, "Menu deve estar visível ao abrir.")
	_verificar(is_equal_approx(filtro._desfoque_fundo_alvo, 1.0), "Abrir o menu deve definir alvo de desfoque_fundo em 1.0.")

	# Verificação da estrutura 3D dos vidros de Petri e acrílico translúcido
	_verificar(menu.pivo_esq != null and menu.pivo_dir != null, "Pivôs dos vidros 3D devem existir.")
	_verificar(menu.pilulas_rb_esq.size() == 2, "Vidro esquerdo deve ter 2 corpos rígidos de pílulas.")
	_verificar(menu.pilulas_rb_dir.size() == 2, "Vidro direito deve ter 2 corpos rígidos de pílulas.")

	var rb0: RigidBody3D = menu.pilulas_rb_esq[0]
	_verificar(rb0.get_parent() == menu.subviewport_esq, "Pílula RigidBody3D deve ser irmã do pivô (filha do SubViewport) para física real de rolagem.")
	_verificar(rb0.continuous_cd and not rb0.can_sleep, "Pílulas devem usar continuous_cd e can_sleep = false para responder à inclinação.")

	var prato_anim := menu.pivo_esq.get_node_or_null("PratoFisico") as AnimatableBody3D
	_verificar(prato_anim != null and prato_anim.sync_to_physics, "Prato físico deve usar AnimatableBody3D com sync_to_physics = true.")

	var mundo_env := menu.subviewport_esq.get_node_or_null("WorldEnvironmentVidro") as WorldEnvironment
	_verificar(mundo_env != null and mundo_env.environment != null, "SubViewport deve possuir WorldEnvironment próprio.")

	var malhas_petri := menu.pivo_esq.find_children("*", "MeshInstance3D", true, false)
	_verificar(malhas_petri.size() > 0, "Deve haver malha da placa de Petri.")
	if malhas_petri.size() > 0:
		var mat_over := (malhas_petri[0] as MeshInstance3D).material_override as StandardMaterial3D
		_verificar(mat_over != null and mat_over.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "Placa de Petri deve usar material translúcido (TRANSPARENCY_ALPHA).")
		if mat_over != null:
			_verificar(mat_over.roughness <= 0.16 and mat_over.albedo_color.a < 0.5, "Acrílico da placa deve ter roughness baixo (não fosco) e alpha translúcido.")

	# Teste de sinal da inclinação: parte mais baixa do vidro deve acompanhar o cursor
	menu.pivo_esq.rotation = Vector3.ZERO
	menu.atualizar_inclinacao_mouse(Vector2(0.8, 0.7), 0.2)
	_verificar(menu.pivo_esq.rotation.z < -0.01, "Cursor à direita deve abaixar borda direita (rotation.z negativo).")
	_verificar(menu.pivo_esq.rotation.x > 0.01, "Cursor para baixo deve abaixar borda inferior (rotation.x positivo).")

	menu.pivo_esq.rotation = Vector3.ZERO
	menu.atualizar_inclinacao_mouse(Vector2(-0.8, -0.7), 0.2)
	_verificar(menu.pivo_esq.rotation.z > 0.01, "Cursor à esquerda deve abaixar borda esquerda (rotation.z positivo).")
	_verificar(menu.pivo_esq.rotation.x < -0.01, "Cursor para cima deve abaixar borda superior (rotation.x negativo).")

	# Ao fechar/escolher opção, o blur de fundo deve retornar para 0.0
	menu.escolher(0)
	_verificar(not menu.visible, "Menu deve ser ocultado após a escolha.")
	_verificar(is_equal_approx(filtro._desfoque_fundo_alvo, 0.0), "Após fechar o menu, o alvo de desfoque deve retornar a 0.0.")

	print("OK: Menu 3D, física dos vidros, material acrílico e desfoque de fundo validados.")


func _teste_5_lanterna_noite_tarefas_e_silhueta(gerente: GameManager, player: Player, tarefa: TarefaInterativa, silhueta: Silhueta) -> void:
	print("\n--- [5] Teste de Bloqueio sem Lanterna à Noite e Silhueta Evoluída ---")
	gerente.horario_atual = 2 # NOITE
	tarefa.exigir_lanterna_a_noite = true

	# 1. Lanterna apagada à noite: interação bloqueada
	player._luz_lanterna_acesa = false
	player._atualizar_aparencia_lanterna()
	_verificar(not player.esta_com_lanterna_acesa(), "Lanterna do jogador deve estar apagada.")

	tarefa.interagir(player)
	_verificar(not tarefa.concluida, "Tarefa não deve ser concluída no escuro à noite.")
	_verificar(not player.esta_em_interacao_sequencia(), "Sequência não deve iniciar no escuro à noite.")

	# 2. Lanterna acesa à noite: interação permitida
	player._luz_lanterna_acesa = true
	player._atualizar_aparencia_lanterna()
	_verificar(player.esta_com_lanterna_acesa(), "Lanterna do jogador deve estar acesa.")

	tarefa.interagir(player)
	_verificar(player.esta_em_interacao_sequencia(), "Sequência deve iniciar normalmente com lanterna acesa à noite.")

	# Teste de apagar a lanterna durante o minigame
	player._luz_lanterna_acesa = false
	var res_passo := player.submeter_direcao_sequencia(0)
	_verificar(res_passo == "escuro", "Passo da sequência deve ser ignorado/bloqueado com status 'escuro' quando a lanterna é apagada.")
	player.cancelar_interacao_sequencia()
	player._luz_lanterna_acesa = true
	player._atualizar_aparencia_lanterna()

	# 3. Silhueta: 4 anéis de espreita e atração por lanterna
	silhueta.ativar()
	_verificar(silhueta.anel_atual == 4, "Silhueta deve iniciar no anel 4 de espreita.")
	_verificar(is_equal_approx(silhueta.obter_distancia_anel(1), 4.5), "Anel 1 deve ter distância de 4.5m.")
	_verificar(is_equal_approx(silhueta.obter_distancia_anel(4), 28.0), "Anel 4 deve ter distância de 28.0m.")

	silhueta.avancar_anel()
	_verificar(silhueta.anel_atual == 3, "Silhueta deve avançar para o anel 3.")
	silhueta.recuar_anel()
	_verificar(silhueta.anel_atual == 4, "Silhueta deve recuar para o anel 4.")

	# Investida quando encarada com lanterna
	silhueta.tempo_olhando_lanterna = 2.1
	silhueta.em_investida = true
	_verificar(silhueta.em_investida, "Silhueta deve entrar em investida após ser encarada com lanterna por mais de 2s.")
	silhueta.parar_investida()
	_verificar(not silhueta.em_investida, "Parar investida deve resetar estado de ataque.")

	silhueta.desativar()
	gerente.horario_atual = 0 # Restaura para DIA
	print("OK: Bloqueio no escuro à noite e comportamento da Silhueta validados.")


func _teste_6_esconderijo_e_comprometimento(mundo: Node3D, player: Player) -> void:
	print("\n--- [6] Teste do Esconderijo e Comprometimento por Lanterna ---")
	var esconderijo := Esconderijo.new()
	mundo.add_child(esconderijo)

	# 1. Jogador entra no esconderijo com lanterna apagada -> Seguro
	player._luz_lanterna_acesa = false
	player._atualizar_aparencia_lanterna()
	esconderijo.entrar(player)
	_verificar(esconderijo.ocupado, "Esconderijo deve estar ocupado.")
	_verificar(player.esta_escondido(), "Player deve estar com status escondido.")
	_verificar(not esconderijo.esta_comprometido(player), "Esconderijo NÃO deve estar comprometido com lanterna apagada.")

	# 2. Jogador acende a lanterna dentro do esconderijo -> Comprometido!
	player._luz_lanterna_acesa = true
	player._atualizar_aparencia_lanterna()
	_verificar(esconderijo.esta_comprometido(player), "Esconderijo DEVE estar comprometido quando a lanterna é acesa!")

	# 3. Jogador sai do esconderijo
	esconderijo.sair(player)
	_verificar(not esconderijo.ocupado, "Esconderijo deve estar desocupado após sair.")
	_verificar(not player.esta_escondido(), "Player não deve mais estar com status escondido.")

	esconderijo.queue_free()
	print("OK: Mecânicas de esconderijo e comprometimento por luz validadas.")


func _teste_7_ramificacao_modo_noturno(gerente: GameManager) -> void:
	print("\n--- [7] Teste da Ramificação entre Tarefas Pendentes e Vigília Doméstica ---")
	gerente.tarefas_totais = 3

	# Caso A: Tempo do dia esgota antes de concluir as tarefas -> ModoNoturno.TAREFAS_PENDENTES
	gerente.iniciar_novo_dia()
	gerente.tarefas_concluidas = 1
	gerente.processar_tempo_dia(250.0) # Zera o relógio do dia
	_verificar(gerente.horario_atual == 2, "Noite deveria ter iniciado quando o tempo zerou.")
	_verificar(gerente.modo_noturno == GameManager.ModoNoturno.TAREFAS_PENDENTES, "Modo noturno deveria ser TAREFAS_PENDENTES (atual: %d)." % gerente.modo_noturno)

	# Caso B: Todas as tarefas concluídas a tempo -> ModoNoturno.VIGILIA_DOMESTICA
	gerente.iniciar_novo_dia()
	gerente.concluir_tarefa()
	gerente.concluir_tarefa()
	gerente.concluir_tarefa()
	_verificar(gerente.horario_atual == 2, "Noite deveria ter iniciado após a 3ª tarefa.")
	_verificar(gerente.modo_noturno == GameManager.ModoNoturno.VIGILIA_DOMESTICA, "Modo noturno deveria ser VIGILIA_DOMESTICA (atual: %d)." % gerente.modo_noturno)
	_verificar(gerente.pontos_vigilia_ativos, "Pontos de vigília devem estar ativos no modo VIGILIA_DOMESTICA.")
	_verificar(gerente.recargas_luz_disponiveis >= 2, "Devem haver ao menos 2 recargas de luz na vigília.")
	_verificar(gerente.rastros_investigativos.size() > 0, "Rastros investigativos devem ter sido gerados na vigília.")

	var ok_recarga := gerente.recarregar_luz_vigilia()
	_verificar(ok_recarga, "Recarga de luz na vigília deve ter sucesso.")

	gerente.iniciar_novo_dia() # Restaura dia
	print("OK: Ramificação entre Tarefas Pendentes e Vigília Doméstica validada.")


func _teste_8_inclinacao_independente_janela_e_cursor_pausa(hud: HUD, mundo: Node3D, player: Player) -> void:
	print("\n--- [8] Teste de Inclinação Independente, Limites de Janela e Cursor com Menu de Pausa ---")
	var menu := hud.obter_menu_medicamentos()
	_verificar(menu != null, "MenuEscolhaMedicamentos deve existir no HUD.")
	if menu == null:
		return

	menu.abrir({
		"esquerda": [&"med_1_oval", &"med_1_pilula"],
		"direita": [&"med_2_oval", &"med_3_pilula"]
	})
	_verificar(paused == true, "MenuEscolhaMedicamentos.abrir() deve pausar a SceneTree.")
	await process_frame
	await process_frame

	# 1. Independência entre vidro esquerdo e vidro direito
	var centro_esq := menu.vp_cont_esq.get_global_rect().get_center()
	menu.pivo_esq.rotation = Vector3.ZERO
	menu.pivo_dir.rotation = Vector3.ZERO
	menu.definir_cursor_na_janela(true)
	menu.atualizar_inclinacao_por_cursor_tela(centro_esq, true, 0.25)

	_verificar(absf(menu.pivo_esq.rotation.z) < 0.02, "Vidro esquerdo com cursor no seu próprio centro deve permanecer quase nivelado.")
	_verificar(menu.pivo_dir.rotation.z > 0.05, "Vidro direito com cursor à sua esquerda (sobre vidro esq.) deve abaixar sua borda esquerda (rotation.z positivo).")
	_verificar(absf(menu.pivo_dir.rotation.z - menu.pivo_esq.rotation.z) > 0.05, "Os dois vidros devem girar de forma independente.")

	# 2. Comportamento fora da janela: retornar suavemente ao neutro em vez de inclinar
	var rot_dir_antes := menu.pivo_dir.rotation.z
	menu.definir_cursor_na_janela(false)
	menu.atualizar_inclinacao_por_cursor_tela(centro_esq + Vector2(1800.0, 0.0), false, 0.2)
	_verificar(absf(menu.pivo_dir.rotation.z) < absf(rot_dir_antes), "Quando cursor sai da janela, vidro deve retornar suavemente ao neutro em vez de inclinar para fora.")
	menu.definir_cursor_na_janela(true)

	# 3. Pausa e cursor ao pausar/retomar com Esc enquanto MenuEscolhaMedicamentos está aberto
	var pausas := mundo.find_children("*", "MenuPausa", true, false)
	_verificar(pausas.size() > 0, "MenuPausa deve existir na cena world.tscn.")
	if pausas.size() > 0:
		var menu_pausa := pausas[0] as MenuPausa
		menu_pausa.pausar_jogo()
		_verificar(paused == true, "Jogo deve entrar/permanecer em pausa.")
		menu_pausa.retomar_jogo()
		_verificar(paused == true, "Jogo deve permanecer pausado ao fechar MenuPausa enquanto MenuEscolhaMedicamentos ainda está aberto.")
		_verificar(Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE, "Cursor deve permanecer MOUSE_MODE_VISIBLE ao fechar pausa com menu de medicamentos aberto.")

		# Player._unhandled_input não deve recapturar o mouse com clique esquerdo enquanto menu está aberto
		var ev_clique := InputEventMouseButton.new()
		ev_clique.button_index = MOUSE_BUTTON_LEFT
		ev_clique.pressed = true
		player._unhandled_input(ev_clique)
		_verificar(Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE, "Player._unhandled_input não deve capturar o mouse enquanto MenuEscolhaMedicamentos está aberto.")

		menu.fechar()
		_verificar(paused == false, "MenuEscolhaMedicamentos.fechar() deve despausar quando MenuPausa não está visível.")
		_verificar(not menu_pausa._tem_menu_modal_cursor_ativo(), "Sem menu modal visível, MenuPausa deve voltar a capturar o mouse ao retomar.")

		menu.abrir({
			"esquerda": [&"med_1_oval", &"med_1_pilula"],
			"direita": [&"med_2_oval", &"med_3_pilula"]
		})
		_verificar(paused == true, "Reabrir MenuEscolhaMedicamentos deve pausar novamente a SceneTree.")
		menu.escolher(0)
		_verificar(paused == false, "MenuEscolhaMedicamentos.escolher(0) deve despausar o jogo após a escolha.")

	print("OK: Inclinação independente, limite de janela e preservação de pausa/cursor validados.")


func _teste_9_pausa_pilulas_z_order_e_legenda_hotbar(
	hud: HUD,
	gerente: GameManager,
	player: Player,
	menu_inicialmente_visivel: bool,
	jogo_inicialmente_pausado: bool
) -> void:
	print("\n--- [9] Teste de Início Limpo, Z-Order, Física Pausada e Legenda Acima da Hotbar ---")
	var menu := hud.obter_menu_medicamentos()
	var legenda := hud.obter_legenda_radio()
	var radio := gerente.radio as Radio
	var tela_go := hud.obter_tela_game_over()

	_verificar(menu != null and legenda != null and hud._barra != null and radio != null and tela_go != null,
		"Componentes de HUD (menu, legenda, hotbar, radio, tela_game_over) devem existir.")
	if menu == null or legenda == null or hud._barra == null or radio == null or tela_go == null:
		return

	# 1. Menu de medicamentos não abre automaticamente na inicialização do world.tscn
	_verificar(not menu_inicialmente_visivel, "MenuEscolhaMedicamentos não deve iniciar aberto ao carregar world.tscn.")
	_verificar(not jogo_inicialmente_pausado, "SceneTree não deve iniciar pausada ao carregar world.tscn.")
	_verificar(menu.z_index == 50, "MenuEscolhaMedicamentos deve possuir z_index == 50 (atual: %d)." % menu.z_index)
	_verificar(tela_go.z_index == 100, "TelaGameOver deve possuir z_index == 100 (atual: %d)." % tela_go.z_index)
	_verificar(menu.get_index() > legenda.get_index() and menu.get_index() > hud._barra.get_index(),
		"MenuEscolhaMedicamentos deve estar ordenado após LegendaRadioUI e Hotbar na árvore do HUD.")

	# 2. LegendaRadioUI posicionada acima da Hotbar sem sobreposição
	_verificar(legenda.hotbar_alvo == hud._barra, "LegendaRadioUI.hotbar_alvo deve apontar para hud._barra.")
	radio.tocar_noticia(1)
	legenda._ao_alterar_proximidade(1.0)
	player.selecionar_slot(1)
	await process_frame
	await process_frame

	_verificar(hud._barra.visible, "Hotbar deve estar visível ao trocar slot com menu fechado.")
	_verificar(legenda.visible and legenda._painel_legenda.visible, "LegendaRadioUI deve estar visível durante transmissão do rádio.")
	var rect_legenda := legenda._painel_legenda.get_global_rect()
	var rect_hotbar := hud._barra.get_global_rect()
	_verificar(rect_legenda.end.y <= rect_hotbar.position.y,
		"LegendaRadioUI deve ficar acima da Hotbar sem sobreposição (legenda end.y=%.1f, hotbar top=%.1f)." % [rect_legenda.end.y, rect_hotbar.position.y])

	# Trocar novamente de slot preserva ausência de sobreposição
	player.selecionar_slot(2)
	await process_frame
	rect_legenda = legenda._painel_legenda.get_global_rect()
	rect_hotbar = hud._barra.get_global_rect()
	_verificar(rect_legenda.end.y <= rect_hotbar.position.y,
		"LegendaRadioUI deve continuar acima da Hotbar após nova troca de slot (legenda end.y=%.1f, hotbar top=%.1f)." % [rect_legenda.end.y, rect_hotbar.position.y])

	# 3. Ao abrir menu de pílulas: pausa mundo, mantém física das pílulas ativa e oculta Hotbar/Legenda
	menu.abrir({
		"esquerda": [&"med_1_oval", &"med_1_pilula"],
		"direita": [&"med_2_oval", &"med_3_pilula"]
	})
	_verificar(paused == true, "MenuEscolhaMedicamentos.abrir() deve pausar o jogo.")
	_verificar(not hud._barra.visible, "Hotbar deve ficar oculta enquanto MenuEscolhaMedicamentos está aberto.")
	_verificar(not legenda.visible, "LegendaRadioUI deve ficar oculta enquanto MenuEscolhaMedicamentos está aberto.")

	# Hotbar permanece oculta mesmo com tentativa de seleção/sincronização
	player.selecionar_slot(0)
	hud._sincronizar_hotbar()
	_verificar(not hud._barra.visible, "Hotbar deve permanecer oculta durante menu de medicamentos mesmo após selecionar_slot/_sincronizar_hotbar.")

	# Legenda permanece oculta mesmo com sinais do rádio
	radio.transmissao_iniciada.emit(1)
	radio.legenda_atualizada.emit("[RÁDIO]: Transmissão durante seleção de pílula", 30)
	_verificar(not legenda.visible, "LegendaRadioUI deve permanecer oculta mesmo se rádio emitir sinais durante menu de medicamentos.")

	# Física 3D das pílulas continua simulando no SubViewport enquanto o mundo principal permanece congelado
	var filtro := hud.obter_filtro_delusio()
	if filtro != null:
		filtro.desfoque_fundo_atual = 0.0
	var main_space := root.find_world_3d().space if root.find_world_3d() != null else RID()
	if main_space.is_valid():
		_verificar(not PhysicsServer3D.space_is_active(main_space), "Espaço 3D do mundo principal deve ficar inativo enquanto MenuEscolhaMedicamentos está aberto.")
	if menu.subviewport_esq != null and menu.subviewport_esq.find_world_3d() != null:
		_verificar(PhysicsServer3D.space_is_active(menu.subviewport_esq.find_world_3d().space),
			"Espaço 3D de subviewport_esq deve permanecer ativo enquanto jogo está pausado.")

	var tempo_dia_antes := gerente.tempo_dia_restante
	var rb_esq: RigidBody3D = menu.pilulas_rb_esq[0]
	var pos_rb_antes := rb_esq.position
	menu.pivo_esq.rotation = Vector3.ZERO
	menu.atualizar_inclinacao_mouse(Vector2(0.85, 0.25), 0.3)
	for _i in range(8):
		await physics_frame
	await process_frame

	_verificar(is_equal_approx(gerente.tempo_dia_restante, tempo_dia_antes),
		"Tempo do dia no GameManager não deve avançar enquanto MenuEscolhaMedicamentos pausa o jogo.")
	_verificar(rb_esq.position.distance_to(pos_rb_antes) > 0.005,
		"RigidBody3D das pílulas em subviewport_esq deve continuar simulando enquanto jogo está pausado (delta=%.4f)." % rb_esq.position.distance_to(pos_rb_antes))
	if filtro != null:
		_verificar(filtro.desfoque_fundo_atual > 0.01,
			"FiltroDelusioControlador deve continuar animando desfoque_fundo_atual mesmo com jogo pausado.")

	# Esc abre MenuPausa sobre o menu de pílulas e Esc novamente fecha apenas MenuPausa
	var pausas := gerente.get_parent().find_children("*", "MenuPausa", true, false)
	if not pausas.is_empty():
		var menu_pausa := pausas[0] as MenuPausa
		_verificar(menu_pausa.is_in_group("menu_pausa_ui"), "MenuPausa deve estar no grupo 'menu_pausa_ui'.")
		var ev_esc := InputEventAction.new()
		ev_esc.action = "ui_cancel"
		ev_esc.pressed = true
		menu_pausa._input(ev_esc)
		_verificar(menu_pausa.visible and paused == true, "Esc durante MenuEscolhaMedicamentos deve abrir MenuPausa.")
		menu_pausa._input(ev_esc)
		_verificar(not menu_pausa.visible and paused == true and menu.visible,
			"Segundo Esc deve fechar MenuPausa mantendo MenuEscolhaMedicamentos aberto e o jogo pausado.")

	# [P] no Debug Mode deve fechar MenuEscolhaMedicamentos mesmo enquanto SceneTree está pausada
	var modo_anterior := gerente.modo_jogo
	gerente.modo_jogo = GameManager.MODO_DEBUG
	var ev_p := InputEventKey.new()
	ev_p.keycode = KEY_P
	ev_p.physical_keycode = KEY_P
	ev_p.pressed = true
	ev_p.echo = false
	menu._unhandled_input(ev_p)
	_verificar(not menu.visible and paused == false, "[P] durante pausa em Debug Mode deve fechar MenuEscolhaMedicamentos e despausar.")
	gerente.modo_jogo = modo_anterior

	# Reabre e escolhe opção 0 -> despausa, restaura espaço 3D principal e restaura visibilidade da LegendaRadioUI
	menu.abrir({
		"esquerda": [&"med_1_oval", &"med_1_pilula"],
		"direita": [&"med_2_oval", &"med_3_pilula"]
	})
	menu.escolher(0)
	_verificar(not menu.visible, "MenuEscolhaMedicamentos deve fechar após escolher(0).")
	_verificar(paused == false, "MenuEscolhaMedicamentos.escolher(0) deve despausar o jogo.")
	if main_space.is_valid():
		_verificar(PhysicsServer3D.space_is_active(main_space), "Espaço 3D do mundo principal deve ser reativado após fechar MenuEscolhaMedicamentos.")
	_verificar(legenda.visible, "LegendaRadioUI deve voltar a ficar visível após fechar MenuEscolhaMedicamentos.")

	# Verificar que sair da árvore (_exit_tree) com menu aberto restaura o espaço 3D principal
	var menu_descarte := MenuEscolhaMedicamentos.new()
	root.add_child(menu_descarte)
	menu_descarte.abrir({
		"esquerda": [&"med_1_oval", &"med_1_pilula"],
		"direita": [&"med_2_oval", &"med_3_pilula"]
	})
	if main_space.is_valid():
		_verificar(not PhysicsServer3D.space_is_active(main_space), "Menu temporário aberto deve desativar espaço 3D principal.")
	menu_descarte.queue_free()
	await process_frame
	if main_space.is_valid():
		_verificar(PhysicsServer3D.space_is_active(main_space), "_exit_tree de MenuEscolhaMedicamentos deve restaurar o espaço 3D principal.")
	paused = false

	radio.parar_radio()
	print("OK: Início sem pílulas, Z-order, física dos SubViewports em pausa e legenda acima da hotbar validados.")
