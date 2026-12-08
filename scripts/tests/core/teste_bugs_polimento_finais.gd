extends SceneTree

## Teste Automatizado Headless — Validação das 8 correções finais de fluxo, portas, lanterna, mão, rádio e diálogos.

var _falhas: Array[String] = []


func _initialize() -> void:
	call_deferred("_executar")


func _verificar(condicao: bool, mensagem: String) -> void:
	if not condicao:
		_falhas.append(mensagem)
		push_error("FALHA: " + mensagem)


func _executar() -> void:
	print("=== INICIANDO TESTE DAS CORREÇÕES FINAIS ===\n")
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
	var casa := mundo.get_node_or_null("Casa _final-col") as CasaControlador
	var hud := mundo.get_node_or_null("Hud")
	var ctrl_m2 := mundo.get_node_or_null("ControladorMadrugadaDia2") as ControladorMadrugadaDia2

	_verificar(gerente != null and player != null and casa != null and hud != null and ctrl_m2 != null, "Nós centrais obrigatórios ausentes.")
	if not _falhas.is_empty():
		quit(1)
		return

	_testar_bug6_radio_na_mesa(gerente, casa)
	_testar_bug1_portas_internas_manhas(gerente, casa)
	_testar_bug2_boletim_dia2_sem_spoiler(gerente)
	_testar_bug3_lanterna_dia2(gerente, player, hud)
	_testar_bug4_itens_mao(player)
	_testar_bug7_dialogos_janela_dia2(gerente, player, hud)
	_testar_climax_madrugada2_fim_demo(gerente, player, casa, ctrl_m2, hud)
	_testar_ps1_e_tarde_laranja(mundo, hud)

	if _falhas.is_empty():
		print("OK: Todos os testes das correções finais passaram (%d verificações)." % 8)
		quit(0)
	else:
		push_error("ERRO: %d falha(s) no teste de correções finais." % _falhas.size())
		quit(1)


func _testar_bug6_radio_na_mesa(gerente: GameManager, casa: CasaControlador) -> void:
	var no_tv := casa.find_child("radio", true, false)
	var no_radio_mesa := casa.find_child("Cube_017", true, false) as Node3D
	_verificar(no_tv != null and no_radio_mesa != null, "Nós radio (TV) e Cube_017 (Rádio mesa) devem existir em Casa _final-col.")
	if no_tv != null:
		var tv_sb := no_tv.get_node_or_null("StaticBody3D")
		_verificar(tv_sb == null or not (tv_sb is Radio), "Televisão (radio/StaticBody3D) não pode manter script Radio.")
		_verificar(tv_sb == null or not tv_sb.is_in_group("radio"), "Televisão não pode pertencer ao grupo 'radio'.")
	if no_radio_mesa != null:
		var radio_sb := no_radio_mesa.get_node_or_null("StaticBody3D") as Radio
		_verificar(radio_sb != null, "Cube_017 deve possuir StaticBody3D com script Radio.")
		_verificar(gerente.radio == radio_sb, "GameManager.radio deve apontar para o Rádio em cima da mesa (Cube_017).")
		if radio_sb != null:
			_verificar(radio_sb.get_node_or_null("CollisionShape3D") != null, "Rádio da mesa precisa de CollisionShape3D.")
			_verificar(radio_sb.audio_player != null and radio_sb.get_parent() == no_radio_mesa, "AudioStreamPlayer3D deve estar vinculado ao Rádio da mesa.")


func _testar_bug1_portas_internas_manhas(gerente: GameManager, casa: CasaControlador) -> void:
	var porta_quarto := casa.find_child("portaQuarto", true, false)
	var porta_banheiro := casa.find_child("portaEntrada_001", true, false)
	_verificar(porta_quarto != null and porta_banheiro != null, "Portas do quarto e banheiro devem existir.")
	var sb_quarto := casa._encontrar_corpo_porta(porta_quarto as Node3D) as PortaEntrada
	var sb_banheiro := casa._encontrar_corpo_porta(porta_banheiro as Node3D) as PortaEntrada
	_verificar(sb_quarto != null and sb_banheiro != null, "StaticBody3D das portas internas deve ter PortaEntrada.")
	if sb_quarto != null and sb_banheiro != null:
		_verificar(sb_quarto.eh_porta_interna() and sb_banheiro.eh_porta_interna(), "Quarto e banheiro devem ser identificados como portas internas.")
		_verificar(not sb_quarto.bloqueada and not sb_banheiro.bloqueada, "Portas internas devem iniciar destrancadas pela manhã no Dia 1.")
		gerente.dia_atual = 2
		gerente.iniciar_novo_dia()
		gerente.concluir_boletim_matinal_dia2(false)
		_verificar(not sb_quarto.bloqueada and not sb_banheiro.bloqueada, "Portas internas devem permanecer destrancadas pela manhã no Dia 2.")
		_verificar(sb_quarto.pode_interagir() and sb_banheiro.pode_interagir(), "Portas internas devem permitir interação com [E] no Dia 2.")


func _testar_bug2_boletim_dia2_sem_spoiler(gerente: GameManager) -> void:
	var script_radio := gerente.radio as Radio
	_verificar(script_radio != null, "Instância Radio ausente para testar boletins.")
	if script_radio != null:
		var boletim_d2: Dictionary = {}
		for item in script_radio.transmissoes_dias:
			if int(item.get("dia", 0)) == 2:
				boletim_d2 = item
				break
		var frases: Array = boletim_d2.get("frases", [])
		var texto_completo := " ".join(PackedStringArray(frases)).to_lower()
		_verificar(not texto_completo.is_empty(), "Boletim do Dia 2 deve conter frases.")
		_verificar(not ("armadilha" in texto_completo) and not ("defesas no quintal" in texto_completo), "Boletim do Dia 2 não pode dar spoiler de armadilhas no quintal.")


func _testar_bug3_lanterna_dia2(gerente: GameManager, player: Player, hud: Node) -> void:
	gerente.dia_atual = 2
	gerente.iniciar_novo_dia()
	_verificar(not player.lanterna_desbloqueada, "No Dia 2 durante EstadoDia.DIA a lanterna deve iniciar oculta/bloqueada.")
	var slot0: Variant = hud.call("obter_painel_slot_hotbar", 0) if hud.has_method("obter_painel_slot_hotbar") else null
	if slot0 is Control:
		_verificar(not (slot0 as Control).visible, "Slot 0 da hotbar deve iniciar oculto no EstadoDia.DIA do Dia 2.")

	gerente._processar_desbloqueio_lanterna_horario(1)
	_verificar(player.lanterna_desbloqueada, "Ao entrar em EstadoDia.TARDE no Dia 2, a lanterna deve desbloquear.")
	player.alternar_lanterna()
	_verificar(player.esta_com_lanterna_acesa(), "Tecla/função [F] deve acender a lanterna no Dia 2 à tarde.")
	if "_slots" in hud and not hud._slots.is_empty():
		var painel_0: Control = hud._slots[0]["painel"]
		_verificar(painel_0.visible, "Slot da lanterna na hotbar deve ficar visível ao escurecer no Dia 2.")


func _testar_bug4_itens_mao(player: Player) -> void:
	player.limpar_estado_itens_dia()
	player.adicionar_item(&"tabuas_cerca", 1)
	_verificar(player.tem_tabuas and player._tabuas_mao != null and player._tabuas_mao.visible, "Ao coletar Tábua de madeira, modelo TabuasMao deve ficar visível na mão.")
	player.adicionar_item(&"silver_tape", 1)
	_verificar(player.tem_silver_tape and player._silver_tape_mao != null and player._silver_tape_mao.visible, "Ao coletar Silver Tape, modelo SilverTapeMao deve ficar visível na mão.")
	_verificar(not player._tabuas_mao.visible, "Ao coletar Silver Tape, outro item temporário na mão deve ficar oculto.")
	player.consumir_item(&"silver_tape", 1)
	_verificar(not player.tem_silver_tape and not player._silver_tape_mao.visible, "Ao concluir reparo com Silver Tape, modelo da mão deve sumir.")
	player.consumir_item(&"tabuas_cerca", 1)
	_verificar(not player.tem_tabuas and not player._tabuas_mao.visible, "Ao concluir reparo da cerca, modelo TabuasMao deve sumir.")


func _testar_bug7_dialogos_janela_dia2(gerente: GameManager, player: Player, hud: Node) -> void:
	gerente.dia_atual = 2
	gerente.iniciar_novo_dia()
	gerente.debug_definir_ordem_livre_tarefas(true)
	var janela := current_scene.find_child("JanelaAberta", true, false) as JanelaAberta
	var tabuas := current_scene.find_child("TabuasPaiol", true, false) as TabuasPaiol
	_verificar(janela != null and tabuas != null, "JanelaAberta e TabuasPaiol devem existir no Dia 2.")
	if janela == null or tabuas == null:
		return

	janela.interagir(player)
	_verificar(hud._texto_pensamento_atual == "Esse vão aberto deixa a casa vulnerável... Preciso pegar tábuas no paiol.", "Pensamento sem tábuas deve corresponder ao texto esperado.")

	tabuas.interagir(player)
	_verificar(hud._texto_pensamento_atual == "Com essas tábuas dá para fechar aquela abertura da janela.", "Pensamento ao pegar tábuas deve corresponder ao texto esperado.")

	janela._concluir_pregar_janela(player)
	_verificar(hud._texto_pensamento_atual == "Pronto, a janela está fechada. Menos um lugar aberto para a noite.", "Pensamento ao pregar janela deve corresponder ao texto esperado.")


func _testar_climax_madrugada2_fim_demo(gerente: GameManager, player: Player, casa: CasaControlador, ctrl_m2: ControladorMadrugadaDia2, hud: Node) -> void:
	gerente.mostrar_pensamento("Deve ter sido só o vento forte da madrugada que empurrou o trinco.", 4.0)
	ctrl_m2.iniciar_sequencia(true)
	_verificar(ctrl_m2.etapa_atual == ControladorMadrugadaDia2.Etapa.ACORDOU_QUARTO, "Madrugada 2 deve iniciar em ACORDOU_QUARTO.")
	_verificar(hud._fila_pensamentos.is_empty(), "Madrugada 2 deve limpar fila de pensamentos da Madrugada 1.")
	_verificar(hud._texto_pensamento_atual == "", "Pensamento antigo da Madrugada 1 não pode vazar ao iniciar Madrugada 2.")
	_verificar(ctrl_m2._monstro_pivot != null and not ctrl_m2._monstro_pivot.visible, "Monstro deve iniciar invisível dentro da casa.")
	_verificar(ctrl_m2._monstro_pivot != null and ctrl_m2._monstro_pivot.process_mode == Node.PROCESS_MODE_DISABLED, "Monstro deve iniciar com PROCESS_MODE_DISABLED dentro da casa.")
	_verificar(ctrl_m2._modelo_monstro_pivot != null and ctrl_m2._modelo_monstro_pivot.get_node_or_null("ModeloMonstroSolDia2") != null, "Monstro da Madrugada 2 deve usar ModeloMonstroSolDia2 (cabeça de sol).")
	_verificar(absf(ctrl_m2.altura_monstro_normalizada - 2.45) < 0.1, "Altura normalizada do monstro deve ser ~2.45m (atual %.2f)." % ctrl_m2.altura_monstro_normalizada)
	if ctrl_m2._animador_monstro != null:
		for anim_req in [&"Idle_Twitch", &"Walk", &"Jumpscare"]:
			_verificar(ctrl_m2._animador_monstro.has_animation(anim_req), "Animação obrigatória ausente no monstro cabeça de sol: %s" % str(anim_req))
	if hud.label_tarefas != null:
		_verificar(not hud.label_tarefas.visible and hud.label_tarefas.text == "", "HUD deve ocultar LabelTarefas durante toda a Madrugada 2.")
	_verificar(hud.obter_texto_alerta_urgente_madrugada() == "", "Não deve exibir banner vermelho de alerta na Madrugada 2.")
	_verificar(ctrl_m2._luz_brasa_entrada != null and ctrl_m2._luz_brasa_entrada.visible, "Luz fraca de brasa perto da entrada deve guiar o retorno na neblina.")

	ctrl_m2.tempo_na_etapa = 1.5
	ctrl_m2._processar_acordou_quarto(0.016)
	_verificar(hud._texto_pensamento_atual == "A armadilha disparou lá fora...", "Pensamento ao acordar na Madrugada 2 deve ser 'A armadilha disparou lá fora...'.")

	# Etapa 2: sair no quintal -> AVISTOU_MONSTRO_QUINTAL
	player.global_position = Vector3(28.0, 0.62, 13.0)
	ctrl_m2._processar_acordou_quarto(0.016)
	_verificar(ctrl_m2.etapa_atual == ControladorMadrugadaDia2.Etapa.AVISTOU_MONSTRO_QUINTAL, "Sair no quintal deve avançar para AVISTOU_MONSTRO_QUINTAL.")
	_verificar(ctrl_m2._monstro_pivot.visible and ctrl_m2._monstro_pivot.process_mode == Node.PROCESS_MODE_INHERIT, "Ao sair no quintal, monstro deve ficar visível e ativo.")
	if ctrl_m2._animador_monstro != null:
		_verificar(ctrl_m2._animador_monstro.current_animation == &"Idle_Twitch", "No quintal, monstro cabeça de sol deve tocar Idle_Twitch.")

	# Olhar diretamente para o monstro por >= 0.45s -> pensamento sutil e avanço
	var dir_m := (ctrl_m2._monstro_pivot.global_position - player.global_position)
	dir_m.y = 0.0
	player.rotation.y = atan2(-dir_m.x, -dir_m.z)
	player.rotacao_x_camera = 0.0
	if player.camera != null:
		player.camera.rotation = Vector3.ZERO
	ctrl_m2._processar_avistou_monstro_quintal(0.55)
	_verificar(ctrl_m2.viu_monstro, "Olhar para o monstro no quintal deve ativar viu_monstro.")
	_verificar(hud._texto_pensamento_atual == "Preciso entrar... trancar a porta!", "Pensamento ao avistar monstro deve ser 'Preciso entrar... trancar a porta!'.")

	# Etapa 3: voltar para dentro da casa -> ARROMBANDO_ENTRADA (porta quarto entreaberta + guia esconderijo)
	player.global_position = Vector3(28.5, 0.62, 8.2)
	ctrl_m2._processar_avistou_monstro_quintal(0.016)
	_verificar(ctrl_m2.etapa_atual == ControladorMadrugadaDia2.Etapa.ARROMBANDO_ENTRADA, "Voltar para casa deve iniciar ARROMBANDO_ENTRADA.")
	_verificar(ctrl_m2._luz_fresta_esconderijo != null and ctrl_m2._luz_fresta_esconderijo.visible, "Feixe sutil de luz fria no esconderijo do quarto deve ficar ativo.")
	var porta_quarto := ctrl_m2._obter_porta_quarto()
	if porta_quarto != null:
		_verificar(bool(porta_quarto.get("esta_aberta")), "Porta do quarto deve ficar entreaberta para guiar até o esconderijo.")
	ctrl_m2.tempo_na_etapa = 0.65
	ctrl_m2._processar_arrombando_entrada(0.016)
	_verificar(hud._texto_pensamento_atual == "Não dá para segurar a porta... preciso me esconder!", "Pensamento no arrombamento deve ser 'Não dá para segurar a porta... preciso me esconder!'.")

	# Etapa 4: porta arrombada -> BUSCA_NO_QUARTO (zero texto na tela + esconderijo reduz FOV e apaga lanterna)
	ctrl_m2.tempo_na_etapa = 3.1
	ctrl_m2._processar_arrombando_entrada(0.016)
	_verificar(ctrl_m2.etapa_atual == ControladorMadrugadaDia2.Etapa.BUSCA_NO_QUARTO, "Após arrombamento, deve iniciar BUSCA_NO_QUARTO.")
	_verificar(hud._texto_pensamento_atual == "", "Durante a busca no quarto não deve haver texto na tela.")
	_verificar(hud.obter_texto_alerta_urgente_madrugada() == "", "Não deve exibir alerta vermelho na busca do quarto.")
	if hud.label_tarefas != null:
		_verificar(not hud.label_tarefas.visible, "LabelTarefas deve permanecer oculta na busca no quarto.")

	player.global_position = Vector3(25.32, 0.62, 4.05)
	for _i in range(6):
		ctrl_m2._processar_busca_no_quarto(0.25)
	_verificar(ctrl_m2.jogador_escondido, "Entrar na ZonaEsconderijoMadrugada deve marcar jogador_escondido.")
	_verificar(ctrl_m2.rangido_esconderijo_tocado, "Passar perto do esconderijo deve tocar som espacial sutil.")
	_verificar(not player.esta_com_lanterna_acesa(), "Ao entrar no esconderijo, lanterna deve apagar suavemente.")
	_verificar(ctrl_m2._fov_esconderijo_atual < 68.0 and player._fov_externo_override < 68.0, "FOV no esconderijo deve reduzir gradualmente de 75 em direção a 64.")
	_verificar(ctrl_m2._audio_respiracao_contida != null and ctrl_m2._audio_respiracao_contida.stream != null, "AudioStreamPlayer de respiração contida deve estar configurado.")

	# Avança inspeção silenciosa do monstro até CAPTURA_FIM_DEMO
	ctrl_m2._monstro_pivot.global_position = ControladorMadrugadaDia2.POS_QUARTO_INSPECAO
	ctrl_m2._indice_waypoint = ctrl_m2._waypoints_busca.size()
	ctrl_m2._subetapa_busca = 1
	ctrl_m2._timer_inspecao_busca = 0.90
	ctrl_m2._processar_busca_no_quarto(0.016)
	_verificar(ctrl_m2._subetapa_busca == 2, "Ao chegar no quarto, monstro deve iniciar giro lento para o esconderijo.")
	ctrl_m2._timer_inspecao_busca = 1.0
	ctrl_m2._processar_busca_no_quarto(0.016)
	_verificar(ctrl_m2.etapa_atual == ControladorMadrugadaDia2.Etapa.CAPTURA_FIM_DEMO, "Inspeção final no quarto deve disparar CAPTURA_FIM_DEMO.")
	if ctrl_m2._animador_monstro != null:
		_verificar(ctrl_m2._animador_monstro.current_animation == &"Jumpscare" and is_equal_approx(ctrl_m2._animador_monstro.speed_scale, 1.0), "Captura deve tocar Jumpscare com speed_scale = 1.0.")

	ctrl_m2._processar_captura_fim_demo(0.9)
	_verificar(ctrl_m2._overlay_preto != null and ctrl_m2._overlay_preto.visible and ctrl_m2._overlay_preto.color.a >= 0.99, "Após 0.85s de lunge, deve cortar para tela preta opaca.")
	ctrl_m2._processar_captura_fim_demo(2.1)

	var layer_fim := root.get_node_or_null("TelaFimDemoLayer") as CanvasLayer
	_verificar(layer_fim != null, "TelaFimDemoLayer deve ser exibida após 2.0s de tela preta.")
	if layer_fim != null:
		var lbl_tit := layer_fim.find_child("LabelTituloFimDemo", true, false) as Label
		var lbl_sub := layer_fim.find_child("LabelSubtituloFimDemo", true, false) as Label
		var lbl_fra := layer_fim.find_child("LabelFraseFimDemo", true, false) as Label
		var btn_menu := layer_fim.find_child("BotaoVoltarMenuPrincipal", true, false) as Button
		_verificar(lbl_tit != null and lbl_tit.text == "DELUSIO", "Título da Tela Final deve ser DELUSIO.")
		_verificar(lbl_sub != null and lbl_sub.text == "FIM DA DEMONSTRAÇÃO", "Subtítulo da Tela Final deve ser FIM DA DEMONSTRAÇÃO.")
		_verificar(lbl_fra != null and "Nem toda porta trancada" in lbl_fra.text, "Frase interpretativa ausente na Tela Final.")
		_verificar(btn_menu != null and btn_menu.text == "Voltar ao Menu Principal", "Botão Voltar ao Menu Principal ausente na Tela Final.")
		gerente._voltar_ao_menu_principal_fim_demo(layer_fim)
		_verificar(casa.visible and casa.process_mode == Node.PROCESS_MODE_INHERIT, "Ao sair da tela final de demo, nó da Casa e process_mode devem ser restaurados.")
		gerente.evento_madrugada_dia2_ativo = false
		gerente.atualizar_hud()
		if hud.label_tarefas != null:
			_verificar(hud.label_tarefas.visible, "LabelTarefas deve voltar a ficar visível fora da Madrugada 2.")


func _testar_ps1_e_tarde_laranja(mundo: Node3D, hud: Node) -> void:
	var estetica := mundo.get_node_or_null("EsteticaPS1") as AplicarEsteticaPS1
	_verificar(estetica != null, "Nó EsteticaPS1 deve existir em world.tscn.")
	if estetica != null:
		_verificar(estetica.camada_shader_ui < hud.layer, "Camada do shader PS1 deve ficar abaixo do HUD para manter textos nítidos.")

	var clima := mundo.get_node_or_null("WorldEnvironment") as ClimaAmbiente
	_verificar(clima != null and clima.environment != null, "WorldEnvironment/Environment deve existir.")
	if clima == null or clima.environment == null:
		return

	clima.mudar_horario(ClimaAmbiente.EstadoDia.TARDE, 0.0)
	var env := clima.environment
	var dl := clima.directional_light
	_verificar(dl != null and dl.light_color == Color("ff9e58"), "DirectionalLight3D deve ter cor âmbar-dourado (#ff9e58) na TARDE.")
	_verificar(dl != null and is_equal_approx(dl.light_energy, 0.9), "DirectionalLight3D deve ter light_energy = 0.9 na TARDE.")
	_verificar(dl != null and dl.rotation_degrees.is_equal_approx(Vector3(-16.0, -120.0, 0.0)), "Sol deve estar em (-16, -120, 0) na TARDE.")
	_verificar(is_equal_approx(env.background_energy_multiplier, 0.75), "background_energy_multiplier deve ser 0.75 na TARDE.")
	_verificar(env.ambient_light_color == Color("d97b45"), "Luz ambiente deve estar em âmbar (#d97b45) na TARDE.")
	_verificar(is_equal_approx(env.ambient_light_energy, 0.58), "ambient_light_energy deve ser 0.58 na TARDE.")
	_verificar(env.fog_enabled and env.fog_light_color == Color("c97346"), "Neblina deve estar em tom quente natural (#c97346) na TARDE.")
	_verificar(is_equal_approx(env.fog_density, 0.014), "fog_density deve ser 0.014 na TARDE.")
	var sky_mat := env.sky.sky_material as ProceduralSkyMaterial if env.sky != null else null
	_verificar(sky_mat != null, "ProceduralSkyMaterial deve estar ativo no Environment.")
	if sky_mat != null:
		_verificar(sky_mat.sky_top_color == Color("#5c4a47") and sky_mat.sky_horizon_color == Color("#e08952") and sky_mat.ground_horizon_color == Color("#8f5b42"), "Cores do ProceduralSkyMaterial na TARDE incorretas.")

	clima.mudar_horario(ClimaAmbiente.EstadoDia.DIA, 0.0)
	if sky_mat != null:
		_verificar(sky_mat.sky_horizon_color != Color("#e08952"), "Sky do Environment deve restaurar cores neutras/frias ao voltar para DIA.")
