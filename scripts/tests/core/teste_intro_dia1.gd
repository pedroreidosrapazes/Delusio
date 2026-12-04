extends SceneTree

## Teste Automatizado Headless — Sequência de Introdução do Dia 1:
## Valida:
## 1. Bloqueio inicial de todas as portas e do caderno [X] ao iniciar o Dia 1
## 2. Tentativa de abrir porta antes do rádio terminar não abre e mantém bloqueada
## 3. Escolha das pílulas -> libera dica [WASD] Movimentar | [SHIFT] Correr e fade-out após 2s de movimento (ou 6s)
## 4. Fim da transmissão do rádio -> destranca portas + pensamento "Hora de começar o dia."
## 5. Tutorial interativo do caderno [X] (Abrir -> atualiza dica -> Fechar -> conclui introdução)

var _falhas: Array[String] = []


func _initialize() -> void:
	call_deferred("_executar")


func _verificar(condicao: bool, mensagem: String) -> void:
	if not condicao:
		_falhas.append(mensagem)
		push_error("FALHA: " + mensagem)


func _executar() -> void:
	print("=== INICIANDO TESTE: SEQUÊNCIA DE INTRODUÇÃO DO DIA 1 ===\n")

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
	var hud := mundo.get_node_or_null("Hud") as HUD
	var player := mundo.get_node_or_null("CharacterBody3D") as Player
	var intro := gerente.intro_dia1 if gerente != null else null

	_verificar(gerente != null and hud != null and player != null and intro != null, "Nós obrigatórios ausentes.")
	if _falhas.is_empty():
		await _testar_fluxo_completo_dia1(gerente, hud, player, intro)
	if _falhas.is_empty():
		await _testar_sequencia_tarefas_e_raio_localizador(mundo, gerente, hud, player)

	mundo.queue_free()
	await process_frame

	if _falhas.is_empty():
		print("\nOK: Todos os passos da sequência de introdução do Dia 1 passaram!")
		quit(0)
	else:
		push_error("\nERRO: %d falhas encontradas:" % _falhas.size())
		for f in _falhas:
			push_error(" - " + f)
		quit(1)


func _testar_fluxo_completo_dia1(gerente: GameManager, hud: HUD, player: Player, intro: IntroDia1Controller) -> void:
	intro.iniciar_introducao(true)
	await process_frame

	_verificar(intro.etapa_atual == IntroDia1Controller.Etapa.AGUARDANDO_PILULAS, "Etapa inicial deve ser AGUARDANDO_PILULAS.")
	_verificar(not hud.caderno_habilitado, "Caderno deve iniciar bloqueado durante a introdução.")

	var portas := get_nodes_in_group("portas")
	_verificar(not portas.is_empty(), "Devem existir portas no grupo 'portas'.")
	var porta_teste := portas[0] as PortaEntrada
	_verificar(porta_teste != null and porta_teste.bloqueada, "Portas devem iniciar bloqueadas antes do fim do rádio.")

	# Simula tentativa de interação com a porta antes do rádio terminar
	if porta_teste != null:
		porta_teste.interagir(player)
		_verificar(not porta_teste.esta_aberta, "Porta bloqueada não deve abrir ao interagir antes do fim do rádio.")

	# 1. Simula escolha das pílulas (vidros determinísticos para não sortear pílula rara que pula o dia)
	var menu_med := hud.obter_menu_medicamentos()
	_verificar(menu_med != null, "MenuEscolhaMedicamentos deve existir no HUD.")
	if menu_med != null:
		menu_med.vidros_atuais = {
			"esquerda": [&"med_1_oval", &"med_1_redondo"],
			"direita": [&"med_2_oval", &"med_2_redondo"]
		}
		menu_med.escolher(0)
	await process_frame

	_verificar(intro.etapa_atual == IntroDia1Controller.Etapa.AGUARDANDO_RADIO, "Após pílulas, etapa deve avançar para AGUARDANDO_RADIO.")
	var lbl_dica := hud.obter_label_dica_intro()
	_verificar(lbl_dica != null and lbl_dica.visible and lbl_dica.text == "[WASD] Movimentar  |  [SHIFT] Correr", "Dica de movimento WASD/Shift deve aparecer após as pílulas.")

	# Simula 2 segundos de movimento para encerrar a dica de movimento
	player.velocity = Vector3(3.0, 0.0, 0.0)
	for _i in range(22):
		intro._process(0.1)
	_verificar(not lbl_dica.visible, "Dica de movimento deve desaparecer após 2 segundos de movimentação.")

	# Garante que tentativa de desligar o rádio manualmente durante a intro não interrompe o boletim
	var radio := gerente.radio as Radio
	_verificar(radio != null, "Radio deve estar conectado ao GameManager.")
	if radio != null:
		_verificar(radio.bloquear_desligamento_manual, "Desligamento manual do rádio deve estar protegido durante a intro.")
		radio._estado = Radio.EstadoTransmissao.DIGITANDO
		radio._executar_interacao(player)
		_verificar(radio.esta_transmitindo(), "Rádio não deve desligar manualmente antes de concluir a introdução do Dia 1.")

	# Garante que a porta segue bloqueada enquanto o rádio não termina
	if porta_teste != null:
		porta_teste.interagir(player)
		_verificar(not porta_teste.esta_aberta, "Porta deve continuar bloqueada enquanto o rádio não finalizar.")

	# 2. Simula conclusão da última frase do rádio via sinal transmissao_finalizada
	if radio != null:
		radio._fila_frases = ["Frase final de teste."]
		radio._indice_frase = 0
		radio._modo_madrugada = false
		radio.repetir_transmissao = false
		radio._concluir_ciclo_boletim()
	await process_frame

	_verificar(intro.etapa_atual == IntroDia1Controller.Etapa.PENSAMENTO_COMECAR_DIA, "Ao terminar o rádio, etapa deve ser PENSAMENTO_COMECAR_DIA.")
	_verificar(not porta_teste.bloqueada, "Portas devem ser destrancadas assim que o rádio terminar.")
	_verificar(radio == null or not radio.bloquear_desligamento_manual, "Rádio deve liberar controle manual após finalizar o boletim.")

	# 3. Avança os 3.5s da frase "Hora de começar o dia."
	for _i in range(36):
		intro._process(0.1)

	_verificar(intro.etapa_atual == IntroDia1Controller.Etapa.TUTORIAL_ABRIR_CADERNO, "Após 3.5s, deve entrar em TUTORIAL_ABRIR_CADERNO.")
	_verificar(hud.caderno_habilitado, "Caderno deve ser habilitado para a tecla [X] após o pensamento.")
	_verificar(lbl_dica.visible and lbl_dica.text == "Pressione [X] para abrir o caderno de tarefas", "Deve exibir dica para abrir o caderno com [X].")

	var raio := gerente.obter_raio_localizador()
	_verificar(raio != null and not raio.visible, "RaioLocalizador deve permanecer oculto durante a introdução antes de guardar o caderno.")
	_verificar(radio == null or not radio.esta_tocando_musica_programacao(), "Programação musical não deve iniciar antes de guardar o caderno.")

	# 4. Etapa 1 (Abrir caderno) e Etapa 2 (Fechar caderno)
	hud.alternar_lista_tarefas()
	_verificar(intro.etapa_atual == IntroDia1Controller.Etapa.TUTORIAL_FECHAR_CADERNO, "Ao abrir o caderno, deve avançar para TUTORIAL_FECHAR_CADERNO.")
	_verificar(lbl_dica.visible and lbl_dica.text == "Pressione [X] novamente para guardar o caderno", "Deve atualizar a dica para guardar o caderno.")
	_verificar(raio == null or not raio.visible, "RaioLocalizador ainda não deve ativar enquanto o jogador não guardar o caderno.")

	hud.alternar_lista_tarefas()
	_verificar(intro.etapa_atual == IntroDia1Controller.Etapa.CONCLUIDA, "Ao fechar o caderno, introdução deve concluir.")
	_verificar(not lbl_dica.visible, "Dica de tutorial deve desaparecer definitivamente ao guardar o caderno.")
	_verificar(hud.caderno_habilitado, "Caderno deve permanecer liberado livremente após o tutorial.")
	_verificar(gerente.obter_id_tarefa_atual() == "pegar_foice", "Após fechar o caderno, primeira tarefa ativa deve ser 'pegar_foice'.")
	_verificar(raio != null and raio.visible, "RaioLocalizador deve ativar assim que o caderno for fechado.")
	if radio != null:
		_verificar(radio.esta_tocando_musica_programacao(), "Rádio deve iniciar programação musical (musicaDia) após fechar o caderno.")
		_verificar(not radio.esta_transmitindo(), "Programação musical não deve acionar legendas de transmissão falada.")
		_verificar(radio.audio_player != null and radio.audio_player.bus == BancoAudioDelusio.resolver_bus(&"SFX"), "Áudio da programação musical deve tocar limpo no bus padrão (sem filtros extras).")
		_verificar(AudioServer.get_bus_index(&"Radio") == -1, "Não deve existir AudioBus 'Radio' com filtros extras.")
		_verificar(radio.audio_player != null and is_zero_approx(radio.audio_player.max_distance), "max_distance deve ser 0.0 durante musicaDia para alcance global na fazenda.")
		_verificar(radio.audio_player != null and radio.audio_player.stream != null and radio.audio_player.stream.resource_path == "res://assets/audio/musicaDia.wav", "Faixa musicaDia.wav deve estar carregada no rádio.")
		var legenda_ui := hud.obter_legenda_radio()
		_verificar(legenda_ui != null and legenda_ui._painel_legenda != null and legenda_ui._painel_legenda.visible and legenda_ui._texto_legenda != null and legenda_ui._texto_legenda.text.contains("Rádio:") and legenda_ui._texto_legenda.text.contains("♪"), "Legenda 'Rádio: ♪' deve aparecer na parte inferior da tela ao iniciar musicaDia.")
		_verificar(radio.prompt_interacao == "Desligar Rádio (Tocando programação musical)", "Prompt do rádio deve indicar programação musical.")
		var luz_ind := radio.get_node_or_null("LuzIndicadoraRadio") as OmniLight3D
		var part_som := radio.get_node_or_null("ParticulasOndasRadio") as CPUParticles3D
		_verificar(luz_ind != null and luz_ind.visible, "Luz indicadora diegética do rádio deve acender durante a música.")
		_verificar(part_som != null and part_som.emitting, "Partículas retrô do rádio devem emitir durante a música.")


func _testar_sequencia_tarefas_e_raio_localizador(mundo: Node3D, gerente: GameManager, hud: HUD, player: Player) -> void:
	print("\n--- [2] Teste de Ordem Sequencial das Tarefas e RaioLocalizador ---")
	var raio := gerente.obter_raio_localizador()
	_verificar(raio != null, "RaioLocalizador deve existir na cena.")
	if raio == null:
		return

	# Valida geometria low-poly e material retrô do RaioLocalizador
	var malha_feixe: MeshInstance3D = raio.get("_malha_feixe") as MeshInstance3D
	_verificar(malha_feixe != null and malha_feixe.mesh is CylinderMesh, "RaioLocalizador deve gerar CylinderMesh.")
	if malha_feixe != null and malha_feixe.mesh is CylinderMesh:
		var cyl := malha_feixe.mesh as CylinderMesh
		_verificar(cyl.radial_segments >= 6 and cyl.radial_segments <= 8, "Cilindro deve ser low-poly (6-8 lados).")
		_verificar(not cyl.cap_top and not cyl.cap_bottom, "Cilindro do feixe não deve ter tampas (cap_top/cap_bottom = false).")
		_verificar(malha_feixe.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Feixe não deve projetar sombra.")
		_verificar(malha_feixe.material_override is ShaderMaterial, "Feixe deve usar ShaderMaterial retrô.")

	var foice := mundo.find_child("FoicePaiol", true, false) as FoicePaiol
	var plantacao := mundo.find_child("PlantacaoCortavel", true, false) as PlantacaoCortavel
	var machado := mundo.find_child("MachadoPaiol", true, false) as MachadoPaiol
	var cepo := mundo.find_child("CepoLenha", true, false) as CepoLenha
	var regar := mundo.find_child("RegarPlantacao", true, false) as PlantacaoAboborasTarefa
	var cerca := mundo.find_child("CercaQuebrada", true, false) as CercaQuebradaTarefa
	var caixa := mundo.find_child("ConsertarCaixaAgua", true, false) as CaixaDaAguaTarefa
	var lareira := mundo.find_child("Lareira", true, false) as Lareira
	var pilha_lenha := mundo.find_child("PilhaLenha", true, false) as PilhaLenha
	_verificar(foice != null and plantacao != null and machado != null and cepo != null and regar != null and cerca != null and caixa != null and lareira != null and pilha_lenha != null, "Todos os 7 nós de tarefa + Lareira + PilhaLenha devem estar presentes em world.tscn.")
	if foice == null or plantacao == null or machado == null or cepo == null or regar == null or cerca == null or caixa == null or lareira == null or pilha_lenha == null:
		return

	# 1. Verifica que o raio começa apontando para FoicePaiol
	_verificar(raio.visible and raio.obter_alvo_atual() == foice, "RaioLocalizador deve começar apontando para FoicePaiol.")

	# 2. Tentar interagir fora de ordem deve ser bloqueado com pensamento
	var pensamentos: Array[String] = []
	gerente.pensamento_exibido.connect(func(txt: String, _d: float): pensamentos.append(txt))

	machado.interagir(player)
	_verificar(not machado.concluida and not player.tem_machado, "MachadoPaiol não pode ser pego antes da vez.")
	cepo.interagir(player)
	_verificar(not cepo.concluida, "CepoLenha não pode ser usado antes da vez.")
	regar.interagir(player)
	_verificar(not regar.concluida and not player.esta_em_interacao_sequencia(), "RegarPlantacao não pode iniciar minigame antes da vez.")
	cerca.interagir(player)
	_verificar(not cerca.concluida and not player.esta_em_interacao_sequencia(), "CercaQuebrada não pode ser interagida antes da vez.")
	caixa.interagir(player)
	_verificar(not caixa.concluida and not player.esta_em_interacao_sequencia(), "CaixaDaAgua não pode ser interagida antes da vez.")
	_verificar(not pensamentos.is_empty(), "Interação fora de ordem deve emitir pensamento explicativo.")

	# 3. Executa a sequência obrigatória passo a passo e verifica movimentação do raio
	# Passo 1: Pegar foice
	foice.interagir(player)
	_verificar(foice.concluida and player.tem_foice, "Passo 1 deve concluir FoicePaiol e equipar a foice.")
	_verificar(gerente.obter_id_tarefa_atual() == "rocar_mato", "Passo 2 ativo deve ser 'rocar_mato'.")
	_verificar(raio.visible and raio.obter_alvo_atual() == plantacao, "RaioLocalizador deve mover para PlantacaoCortavel.")

	# Passo 2: Roçar plantação
	player.camera.global_position = plantacao.global_position + Vector3(0.0, 1.5, 1.5)
	player.camera.look_at(plantacao.global_position + Vector3(0.0, 0.5, 0.0))
	while not plantacao.concluida:
		var cortou := false
		for i in range(plantacao._posicoes_locais.size()):
			if not plantacao._cortados[i]:
				var pos_t := plantacao.global_transform * plantacao._posicoes_locais[i]
				plantacao.cortar_na_area(pos_t, 2.5)
				cortou = true
				break
		if not cortou:
			break
	_verificar(plantacao.concluida, "Passo 2 deve concluir PlantacaoCortavel.")
	_verificar(gerente.obter_id_tarefa_atual() == "pegar_machado", "Passo 3 ativo deve ser 'pegar_machado'.")
	_verificar(raio.visible and raio.obter_alvo_atual() == machado, "RaioLocalizador deve mover para MachadoPaiol.")

	# Passo 3: Pegar machado
	machado.interagir(player)
	_verificar(machado.concluida and player.tem_machado, "Passo 3 deve concluir MachadoPaiol e equipar machado.")
	_verificar(gerente.obter_id_tarefa_atual() == "cortar_lenha", "Passo 4 ativo deve ser 'cortar_lenha'.")
	_verificar(raio.visible and raio.obter_alvo_atual() == cepo, "RaioLocalizador deve mover para CepoLenha.")

	# Passo 4: Cortar lenha (simula conclusão via concluir_tarefa para evitar timers longos ou executa via cepo)
	cepo.concluida = true
	cepo.interacao_ativa = false
	gerente.concluir_tarefa("cortar_lenha")
	_verificar(gerente.obter_id_tarefa_atual() == "regar_horta", "Passo 5 ativo deve ser 'regar_horta'.")
	_verificar(raio.visible and raio.obter_alvo_atual() == regar, "RaioLocalizador deve mover para RegarPlantacao.")

	# Verifica que o caderno lista em ordem e risca concluídas
	var lista_caderno := gerente.obter_lista_tarefas_ordenadas()
	_verificar(lista_caderno.size() == 7, "Caderno deve conter todas as 7 tarefas em ordem.")
	_verificar(bool(lista_caderno[0]["concluida"]) and bool(lista_caderno[3]["concluida"]) and bool(lista_caderno[4]["ativa"]), "Caderno deve marcar concluídas e destacar a tarefa atual.")
	hud.alternar_lista_tarefas()
	var painel := hud.obter_painel_lista_tarefas()
	_verificar(painel != null and painel.esta_aberta(), "Caderno deve abrir normalmente após tutorial.")
	hud.alternar_lista_tarefas()

	# Passo 5: Regar horta
	regar._executar_interacao(player)
	_verificar(gerente.obter_id_tarefa_atual() == "consertar_cerca", "Passo 6 ativo deve ser 'consertar_cerca'.")
	_verificar(raio.visible and raio.obter_alvo_atual() == cerca, "RaioLocalizador deve mover para CercaQuebrada.")

	# Passo 6: Consertar cerca
	player.adicionar_item(&"tabuas_cerca", 1)
	cerca._executar_interacao(player)
	_verificar(gerente.obter_id_tarefa_atual() == "consertar_caixa_agua", "Passo 7 ativo deve ser 'consertar_caixa_agua'.")
	_verificar(raio.visible and raio.obter_alvo_atual() == caixa, "RaioLocalizador deve mover para ConsertarCaixaAgua.")

	# Passo 7: Consertar caixa d'água -> fim da fila -> desativa raio -> noite -> cama exige aquecer lareira
	player.adicionar_item(&"silver_tape", 1)
	caixa._executar_interacao(player)
	_verificar(gerente.tarefas_concluidas >= gerente.tarefas_totais, "Todas as 7 tarefas devem estar concluídas.")
	_verificar(not raio.visible, "RaioLocalizador deve ser desativado após concluir a última tarefa.")
	_verificar(gerente.horario_atual == 2, "Ambiente deve transicionar para Noite (horario_atual = 2) após última tarefa.")
	var radio := gerente.radio as Radio
	_verificar(radio == null or not radio.esta_tocando_musica_programacao(), "Programação musical do rádio deve parar ao concluir todas as tarefas e anoitecer.")

	# Fecha portas e valida fluxo noturno frio -> pilha de lenha -> lareira -> dormir
	for p in get_nodes_in_group("portas"):
		if p is PortaEntrada:
			(p as PortaEntrada).definir_aberta_instantaneo(false)
	var dia_antes := gerente.dia_atual
	gerente.tentar_dormir()
	_verificar(gerente.dia_atual == dia_antes and gerente.precisa_aquecer, "Sem lareira acesa, dormir à noite deve bloquear e ativar precisa_aquecer.")
	pilha_lenha.interagir(player)
	_verificar(gerente.jogador_com_lenha, "PilhaLenha deve entregar lenha após o gatilho do frio.")
	lareira.interagir(player)
	_verificar(gerente.lareira_acesa and lareira.lareira_acesa, "Lareira deve acender após coletar lenha.")
	gerente.tentar_dormir()
	_verificar(gerente.dia_atual == dia_antes + 1, "Cama deve estar liberada para dormir após acender a lareira.")
