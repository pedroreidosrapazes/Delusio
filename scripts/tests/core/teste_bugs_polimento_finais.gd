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
	_testar_bug8_madrugada2_dialogos(gerente, ctrl_m2, hud)

	if _falhas.is_empty():
		print("OK: Todos os testes das correções finais passaram (%d verificações)." % 7)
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


func _testar_bug8_madrugada2_dialogos(gerente: GameManager, ctrl_m2: ControladorMadrugadaDia2, hud: Node) -> void:
	gerente.mostrar_pensamento("Deve ter sido só o vento forte da madrugada que empurrou o trinco.", 4.0)
	ctrl_m2.iniciar_sequencia(true)
	_verificar(hud._fila_pensamentos.is_empty(), "Madrugada 2 deve limpar fila de pensamentos da Madrugada 1.")
	_verificar(hud._texto_pensamento_atual == "", "Pensamento antigo da Madrugada 1 não pode vazar ao iniciar Madrugada 2.")

	ctrl_m2.tempo_na_etapa = 5.0
	ctrl_m2._processar_acordou_quarto(0.016)
	_verificar(hud._texto_pensamento_atual == "A armadilha disparou... Tem alguma coisa lá fora no quintal.", "Pensamento ao acordar na Madrugada 2 incorreto.")
	_verificar(not ("varanda" in hud._texto_pensamento_atual.to_lower()), "Texto da Madrugada 2 não pode mencionar varanda.")

	ctrl_m2._iniciar_encontro_quintal()
	var alerta := hud.get_node_or_null("LabelAlertaUrgenteMadrugada") as Label
	if alerta == null and "_label_alerta_madrugada" in hud:
		alerta = hud._label_alerta_madrugada
	if alerta != null:
		_verificar(alerta.text == "NÃO TIRE OS OLHOS DELE.", "Alerta no quintal da Madrugada 2 deve ser 'NÃO TIRE OS OLHOS DELE.'.")
	ctrl_m2._executar_salto_monstro(ctrl_m2.SALTO_APROXIMACAO_QUINTAL)
	_verificar(hud._texto_pensamento_atual == "Cada vez que a luz pisca... ele está mais perto!", "Pensamento após salto da criatura na Madrugada 2 deve substituir o anterior sem encavalar.")
