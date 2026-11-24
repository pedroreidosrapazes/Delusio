class_name GameManager
extends Node

## Gerenciador principal do ciclo de dias, tarefas e eventos de terror.

static var instance: GameManager

signal dia_iniciado(dia: int)
signal noite_iniciada()
signal tarefas_atualizadas(concluidas: int, totais: int, mensagem: String)
signal status_temporario(mensagem: String)
signal horario_alterado(estado: int)
signal tempo_dia_atualizado(restante: float, total: float, horario: int)
signal vigilia_progresso_atualizado(progresso: float, concluida: bool, resumo: String)
signal jogador_capturado_na_noite(monstro: Node3D)
signal segunda_chance_consumida(monstro: Node3D)
signal protecao_captura_alterada(ativa: bool)
signal noite_sobrevivida(dia_concluido: int, dias_sobrevividos: int, novo_recorde: bool)
signal game_over_disparado(resumo: Dictionary)
signal documento_lido_registrado(documento_id: StringName)
signal pensamento_exibido(texto: String, duracao: float)

enum ModoNoturno { NENHUM = 0, VIGILIA_DOMESTICA = 1, TAREFAS_PENDENTES = 2 }
enum ModoJogo { ENDLESS = 0, HISTORIA = 1 }
const MODO_DEBUG: int = ModoJogo.ENDLESS
static var modo_jogo_selecionado: int = ModoJogo.ENDLESS

var modo_noturno: int = ModoNoturno.NENHUM

@export_category("Configurações do Dia")
@export var modo_jogo: int = ModoJogo.ENDLESS
@export var dia_atual: int = 1
@export var tarefas_totais: int = 3
@export var duracao_dia_segundos: float = 360.0
@export var duracao_vigilia_segundos: float = 45.0
@export var exigir_conclusao_vigilia_para_dormir: bool = false

var tarefas_concluidas: int = 0
var horario_atual: int = 0
var tempo_dia_restante: float = 360.0
var duracao_dia_efetiva: float = 360.0

const GERENCIADOR_MEDICAMENTOS := preload("res://scripts/core/gerenciador_medicamentos.gd")
const CENA_PESADELO_PATH: String = "res://scenes/levels/pesadelo.tscn"

@export var duracao_pesadelo_media: float = 20.0
@export var modo_apenas_dia_1: bool = false
var em_pesadelo: bool = false
var _radio_ouvido_hoje: bool = false
var _tempo_sem_progresso: float = 0.0
var _dica_inatividade_exibida: bool = false
var evento_madrugada_ativo: bool = false
var _pensamento_inicial_pendente: String = ""
var _radio_iniciado_no_dia: bool = false
var _posicao_inicial_player: Vector3 = Vector3.ZERO
var _tem_posicao_inicial_player: bool = false

var pontos_vigilia_ativos: bool = false
var recargas_luz_disponiveis: int = 2
var rastros_investigativos: Array[Node3D] = []
var tempo_vigilia_restante: float = 0.0
var vigilia_concluida: bool = true
var checagens_janela_vigilia: int = 0
var rastros_inspecionados: int = 0
var fusiveis_religados_noite: int = 0
var _ultimo_segundo_emitido: int = -1

var gerenciador_medicamentos: GerenciadorMedicamentos = null
var documentos_lidos: Array[StringName] = []
var jornal_silhueta_lido: bool = false
var estagio_introducao_silhueta: int = 0

var jogo_encerrado: bool = false
var cargas_segunda_chance_restantes: int = 0
var capturas_sofridas_na_noite: int = 0
var dias_sobrevividos: int = 0
var tarefas_concluidas_rodada: int = 0
var duracao_vigilia_efetiva: float = 45.0
var ultimo_resumo_game_over: Dictionary = {}
var caminho_save_endless: String = RegistroEndless.CAMINHO_PADRAO

@export_category("Referências da Cena")
@export var label_tarefas: Label
@export var silhueta: Node3D = null
@export var rondante: Node3D = null
@export var diretor_eventos_noite: Node = null
@export var ponto_intro_silhueta: Node3D = null
@export var camera_player: Camera3D
@export var environment_noite: WorldEnvironment
@export var radio: Node3D
@export var porta_principal: Node3D
@export var porta_quarto: Node3D
@export var ponto_acordar_cama: Node3D


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


static func definir_modo_jogo(modo: int) -> void:
	modo_jogo_selecionado = modo


func esta_em_modo_debug() -> bool:
	return modo_jogo == MODO_DEBUG


func esta_em_modo_endless() -> bool:
	return esta_em_modo_debug()


func obter_nome_modo_jogo() -> String:
	return "MODO HISTÓRIA" if modo_jogo == ModoJogo.HISTORIA else "DEBUG MODE"


func _ready() -> void:
	modo_jogo = modo_jogo_selecionado
	if gerenciador_medicamentos == null:
		gerenciador_medicamentos = GerenciadorMedicamentos.new()
		gerenciador_medicamentos.name = "GerenciadorMedicamentos"
		add_child(gerenciador_medicamentos)

	if gerenciador_medicamentos.has_signal("escolha_aplicada") and not gerenciador_medicamentos.escolha_aplicada.is_connected(_ao_aplicar_escolha_medicamentos):
		gerenciador_medicamentos.escolha_aplicada.connect(_ao_aplicar_escolha_medicamentos)

	_garantir_esconderijo_cena()
	if get_tree() != null:
		var p := get_tree().get_first_node_in_group("player") as Node3D
		if p != null:
			_posicao_inicial_player = p.global_position
			_tem_posicao_inicial_player = true
	if radio != null and radio.has_signal("transmissao_iniciada") and not radio.transmissao_iniciada.is_connected(_ao_ouvir_radio):
		radio.transmissao_iniciada.connect(_ao_ouvir_radio)
	iniciar_novo_dia()


func _ao_ouvir_radio(_dia: int = 1) -> void:
	if not _radio_ouvido_hoje:
		_radio_ouvido_hoje = true
		atualizar_hud()


func mostrar_pensamento(texto: String, duracao: float = 3.0) -> void:
	pensamento_exibido.emit(texto, duracao)


func _pode_persistir_save_endless() -> bool:
	if caminho_save_endless != RegistroEndless.CAMINHO_PADRAO:
		return true
	return DisplayServer.get_name() != "headless"


func _calcular_cargas_segunda_chance() -> int:
	if gerenciador_medicamentos != null and gerenciador_medicamentos.has_method("possui_protecao_segunda_captura"):
		return 1 if gerenciador_medicamentos.possui_protecao_segunda_captura() else 0
	return 0


func possui_protecao_captura_ativa() -> bool:
	return cargas_segunda_chance_restantes > 0


func obter_parametros_dificuldade_dia(dia: int = -1) -> Dictionary:
	var d: int = dia if dia > 0 else dia_atual
	var nivel: int = maxi(0, d - 1) if modo_jogo == ModoJogo.ENDLESS else 0
	return {
		"nivel": nivel,
		"mult_duracao_dia": maxf(0.55, 1.0 - float(nivel) * 0.06),
		"duracao_vigilia": clampf(duracao_vigilia_segundos + float(nivel) * 4.0, duracao_vigilia_segundos, 75.0),
		"mult_velocidade_monstros": minf(1.38, 1.0 + float(nivel) * 0.045),
		"mult_agressividade_silhueta": minf(1.65, 1.0 + float(nivel) * 0.08),
		"mult_visao_rondante": minf(1.35, 1.0 + float(nivel) * 0.04),
		"mult_intervalo_eventos": maxf(0.55, 1.0 - float(nivel) * 0.05)
	}


func _fechar_interfaces_modais() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("modal_cursor_ui"):
		if node != null and is_instance_valid(node):
			if node.has_method("fechar"):
				node.fechar()
			elif node is CanvasItem:
				(node as CanvasItem).visible = false
	if tree.current_scene != null:
		for lista in tree.current_scene.find_children("*", "PainelListaTarefas", true, false):
			if lista != null and lista.has_method("fechar"):
				lista.fechar()
		for pausa in tree.current_scene.find_children("*", "MenuPausa", true, false):
			if pausa != null and pausa.has_method("retomar_jogo"):
				pausa.retomar_jogo(true)
	if tree.paused:
		tree.paused = false


func _desativar_ameacas_e_eventos_noite() -> void:
	if diretor_eventos_noite != null and diretor_eventos_noite.has_method("desativar"):
		diretor_eventos_noite.desativar()
	if silhueta != null and silhueta.has_method("desativar"):
		silhueta.desativar()
	if rondante != null and rondante.has_method("desativar"):
		rondante.desativar()
	var tree := get_tree()
	if tree == null:
		return
	for monstro in tree.get_nodes_in_group("monstros_noturnos"):
		if monstro != null and is_instance_valid(monstro) and monstro.has_method("desativar"):
			monstro.desativar()
	for casa in tree.get_nodes_in_group("casa_controlador"):
		if casa != null and is_instance_valid(casa) and casa.has_method("definir_queda_energia"):
			casa.definir_queda_energia(false)


func _ao_aplicar_escolha_medicamentos(_opcao: int, _resultado: Dictionary) -> void:
	cargas_segunda_chance_restantes = _calcular_cargas_segunda_chance()
	protecao_captura_alterada.emit(cargas_segunda_chance_restantes > 0)

	if horario_atual == 0 and not jogo_encerrado and not em_pesadelo and not evento_madrugada_ativo:
		var mult_t: float = 0.0
		if gerenciador_medicamentos != null:
			mult_t = gerenciador_medicamentos.obter_modificador("mult_tempo_dia", 0.0)
		var params: Dictionary = obter_parametros_dificuldade_dia(dia_atual)
		var mult_dia_endless: float = float(params.get("mult_duracao_dia", 1.0))
		var nova_duracao: float = maxf(60.0, duracao_dia_segundos * mult_dia_endless * (1.0 + mult_t))
		var frac_restante: float = clampf(tempo_dia_restante / maxf(1.0, duracao_dia_efetiva), 0.0, 1.0)
		duracao_dia_efetiva = nova_duracao
		tempo_dia_restante = maxf(1.0, duracao_dia_efetiva * frac_restante)
		tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)

		if gerenciador_medicamentos != null and gerenciador_medicamentos.obter_modificador("resolver_dia_imediato", 0.0) > 0.0:
			if tarefas_concluidas < tarefas_totais:
				tarefas_concluidas = tarefas_totais
				tarefas_concluidas_rodada += tarefas_totais
				atualizar_hud()
				if modo_noturno == ModoNoturno.NENHUM:
					modo_noturno = ModoNoturno.VIGILIA_DOMESTICA
				iniciar_evento_terror()

	if horario_atual == 0 and not jogo_encerrado and not em_pesadelo and not evento_madrugada_ativo:
		if not _pensamento_inicial_pendente.is_empty():
			var msg_inicial := _pensamento_inicial_pendente
			_pensamento_inicial_pendente = ""
			if DisplayServer.get_name() != "headless":
				mostrar_pensamento(msg_inicial, 3.8)

		if radio and radio.has_method("tocar_noticia") and not _radio_iniciado_no_dia:
			_radio_iniciado_no_dia = true
			radio.tocar_noticia(dia_atual)


func registrar_documento_lido(documento_id: StringName) -> void:
	if documento_id != &"" and not documentos_lidos.has(documento_id):
		documentos_lidos.append(documento_id)
	documento_lido_registrado.emit(documento_id)


func _garantir_esconderijo_cena() -> void:
	if get_tree() == null:
		return
	if not get_tree().get_nodes_in_group("esconderijos").is_empty():
		return
	for node in get_tree().current_scene.find_children("*", "Esconderijo", true, false) if get_tree().current_scene != null else []:
		if node != null:
			return


func _obter_duracao_transicao_clima() -> float:
	if DisplayServer.get_name() == "headless":
		return 0.0
	return 3.5


func obter_hora_formatada() -> String:
	if horario_atual == 2:
		return "NOITE"
	var frac: float = 1.0 - clampf(tempo_dia_restante / maxf(1.0, duracao_dia_efetiva), 0.0, 1.0)
	var minutos_brutos: float = lerpf(360.0, 1080.0, frac) # Relógio rural: 06:00 -> 18:00
	var minutos_totais: int = int(floorf(minutos_brutos / 5.0)) * 5
	var h: int = clampi(minutos_totais / 60, 6, 18)
	var m: int = minutos_totais % 60
	return "%02d:%02d" % [h, m]


func processar_tempo_dia(delta: float) -> void:
	if jogo_encerrado or em_pesadelo:
		return
	if horario_atual == 2:
		return

	tempo_dia_restante = maxf(0.0, tempo_dia_restante - delta)
	var seg_atual: int = int(ceilf(tempo_dia_restante))
	if seg_atual != _ultimo_segundo_emitido:
		_ultimo_segundo_emitido = seg_atual
		tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)

	if horario_atual == 0 and tempo_dia_restante > 0.0 and tempo_dia_restante <= duracao_dia_efetiva * 0.35:
		horario_atual = 1
		if environment_noite and environment_noite.has_method("mudar_horario"):
			environment_noite.mudar_horario(1, _obter_duracao_transicao_clima())
		horario_alterado.emit(1)
		tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)

	if tempo_dia_restante <= 0.0 and horario_atual != 2:
		if tarefas_concluidas < tarefas_totais:
			modo_noturno = ModoNoturno.TAREFAS_PENDENTES
			iniciar_evento_terror()
		else:
			if modo_noturno == ModoNoturno.NENHUM:
				modo_noturno = ModoNoturno.VIGILIA_DOMESTICA
			iniciar_evento_terror()

	if horario_atual < 2 and tarefas_concluidas < tarefas_totais:
		_tempo_sem_progresso += delta
		if _tempo_sem_progresso >= 45.0 and not _dica_inatividade_exibida:
			_dica_inatividade_exibida = true
			if DisplayServer.get_name() != "headless":
				mostrar_pensamento("O paiol fica perto da lavoura... a foice e o machado devem estar lá dentro.", 4.5)


func _process(delta: float) -> void:
	processar_tempo_dia(delta)


func iniciar_novo_dia() -> void:
	jogo_encerrado = false
	em_pesadelo = false
	evento_madrugada_ativo = false
	capturas_sofridas_na_noite = 0
	ultimo_resumo_game_over.clear()
	cargas_segunda_chance_restantes = _calcular_cargas_segunda_chance()

	tarefas_concluidas = 0
	horario_atual = 0
	modo_noturno = ModoNoturno.NENHUM
	pontos_vigilia_ativos = false
	tempo_vigilia_restante = 0.0
	vigilia_concluida = true
	checagens_janela_vigilia = 0
	rastros_inspecionados = 0
	fusiveis_religados_noite = 0
	_ultimo_segundo_emitido = -1
	_radio_ouvido_hoje = false
	_radio_iniciado_no_dia = false
	_pensamento_inicial_pendente = ""
	_tempo_sem_progresso = 0.0
	_dica_inatividade_exibida = false
	_desativar_ameacas_e_eventos_noite()

	var mult_t: float = 0.0
	if gerenciador_medicamentos != null:
		mult_t = gerenciador_medicamentos.obter_modificador("mult_tempo_dia", 0.0)
	var params: Dictionary = obter_parametros_dificuldade_dia(dia_atual)
	var mult_dia_endless: float = float(params.get("mult_duracao_dia", 1.0))
	duracao_vigilia_efetiva = float(params.get("duracao_vigilia", duracao_vigilia_segundos))
	tempo_dia_restante = maxf(60.0, duracao_dia_segundos * mult_dia_endless * (1.0 + mult_t))
	duracao_dia_efetiva = tempo_dia_restante

	# Reseta a iluminação para DIA
	if environment_noite and environment_noite.has_method("mudar_horario"):
		environment_noite.mudar_horario(0) # 0 = DIA
	horario_alterado.emit(0)

	# Reativa todos os objetos de tarefa no mapa
	var tarefas = get_tree().get_nodes_in_group("tarefas")
	for t in tarefas:
		t.visible = true
		if t is CollisionObject3D:
			for child in t.find_children("*", "CollisionShape3D"):
				if child is CollisionShape3D:
					child.disabled = false
		elif t.has_node("CollisionShape3D"):
			t.get_node("CollisionShape3D").disabled = false

		if "concluida" in t:
			t.concluida = false
		if "ja_usado" in t:
			t.ja_usado = false
		if "interacao_ativa" in t:
			t.interacao_ativa = true

	# Se medicamento raro resolver tarefas imediatamente
	if gerenciador_medicamentos != null and gerenciador_medicamentos.obter_modificador("resolver_dia_imediato", 0.0) > 0.0:
		tarefas_concluidas = tarefas_totais

	_resetar_portas_fechadas()
	atualizar_hud()
	protecao_captura_alterada.emit(cargas_segunda_chance_restantes > 0)
	tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)
	print("--- DIA %d INICIADO ---" % dia_atual)
	dia_iniciado.emit(dia_atual)

	if radio and radio.has_method("parar_radio"):
		radio.parar_radio()

	if DisplayServer.get_name() != "headless":
		var tem_hud_ou_modal := get_tree() != null and (
			get_tree().get_first_node_in_group("modal_cursor_ui") != null
			or (get_tree().current_scene != null and get_tree().current_scene.get_node_or_null("Hud") != null)
		)
		if tem_hud_ou_modal:
			_pensamento_inicial_pendente = "Mais um dia silencioso... Melhor ouvir o rádio e começar o trabalho."
		else:
			call_deferred("mostrar_pensamento", "Mais um dia silencioso... Melhor ouvir o rádio e começar o trabalho.", 3.8)


func progredir_tarefa(_id_tarefa: String = "", _quantidade: int = 1) -> void:
	concluir_tarefa()


func concluir_tarefa(id_tarefa: String = "") -> void:
	if jogo_encerrado:
		return
	tarefas_concluidas += 1
	tarefas_concluidas_rodada += 1
	_tempo_sem_progresso = 0.0
	_dica_inatividade_exibida = false
	atualizar_hud()

	if tarefas_concluidas >= tarefas_totais:
		if modo_noturno == ModoNoturno.NENHUM:
			modo_noturno = ModoNoturno.VIGILIA_DOMESTICA
		iniciar_evento_terror()
		if DisplayServer.get_name() != "headless":
			mostrar_pensamento("Escureceu rápido demais... Não devo ficar aqui fora. Preciso ir dormir.", 4.0)
	else:
		if DisplayServer.get_name() != "headless":
			var msg_p := "Menos uma coisa para fazer."
			if id_tarefa == "cortar_lenha":
				msg_p = "Lenha pronta para a noite."
			elif id_tarefa == "rocar_mato":
				msg_p = "A lavoura está limpa. Menos uma coisa para fazer."
			mostrar_pensamento(msg_p, 3.0)
		if tarefas_totais >= 2 and tarefas_concluidas == tarefas_totais - 1 and horario_atual == 0:
			horario_atual = 1
			if environment_noite and environment_noite.has_method("mudar_horario"):
				environment_noite.mudar_horario(1, _obter_duracao_transicao_clima())
			horario_alterado.emit(1)
			tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)


func atualizar_hud() -> void:
	var msg: String
	if evento_madrugada_ativo:
		var estado_madrugada := _obter_estado_portas_dormir()
		if estado_madrugada["entrada_aberta"]:
			msg = "Verifique o rádio na sala e feche a porta."
		elif estado_madrugada["quarto_aberta"]:
			msg = _mensagem_portas_abertas(estado_madrugada)
		else:
			msg = "Porta trancada. Volte para a cama e durma."
	elif tarefas_concluidas >= tarefas_totais:
		var estado_portas := _obter_estado_portas_dormir()
		if estado_portas["entrada_aberta"] or estado_portas["quarto_aberta"]:
			msg = _mensagem_portas_abertas(estado_portas)
		else:
			msg = "A noite caiu. Volte para dentro de casa e vá dormir."
	elif not _radio_ouvido_hoje and tarefas_concluidas == 0:
		msg = "Ouça o rádio na casa e verifique os afazeres da fazenda."
	else:
		msg = "Tarefas da Fazenda (%d/%d) — Roce a plantação e corte lenha." % [tarefas_concluidas, tarefas_totais]

	if label_tarefas:
		label_tarefas.text = msg

	tarefas_atualizadas.emit(tarefas_concluidas, tarefas_totais, msg)


func iniciar_evento_madrugada() -> void:
	evento_madrugada_ativo = true
	horario_atual = 2
	_radio_iniciado_no_dia = true
	_pensamento_inicial_pendente = ""
	_desativar_ameacas_e_eventos_noite()
	_fechar_interfaces_modais()

	if get_tree() != null:
		var p := get_tree().get_first_node_in_group("player") as CharacterBody3D
		if p != null:
			p.velocity = Vector3.ZERO
			if ponto_acordar_cama != null:
				p.global_position = ponto_acordar_cama.global_position
			elif _tem_posicao_inicial_player:
				p.global_position = _posicao_inicial_player

	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	if environment_noite and environment_noite.has_method("mudar_horario"):
		environment_noite.mudar_horario(2, 0.0) # EstadoDia.NOITE
	horario_alterado.emit(2)

	var porta := _obter_porta_principal()
	if porta != null and porta.has_method("definir_aberta_instantaneo"):
		porta.definir_aberta_instantaneo(true)
	elif porta != null and ("esta_aberta" in porta):
		porta.esta_aberta = true

	if radio != null and radio.has_method("tocar_transmissao_madrugada"):
		radio.tocar_transmissao_madrugada()

	atualizar_hud()
	if DisplayServer.get_name() != "headless":
		mostrar_pensamento("Que barulho é esse...? Eu desliguei o rádio antes de dormir.", 4.0)


func ao_fechar_porta_madrugada() -> void:
	if not evento_madrugada_ativo:
		return
	if not _existem_portas_abertas():
		if DisplayServer.get_name() != "headless":
			mostrar_pensamento("Porta trancada. Preciso voltar a dormir.", 3.5)
	atualizar_hud()


func _coletar_portas_casa() -> Array[Node]:
	var portas: Array[Node] = []
	var tree := get_tree()
	if tree == null:
		return portas
	for porta in tree.get_nodes_in_group("portas"):
		if porta != null and is_instance_valid(porta) and not (porta in portas):
			portas.append(porta)
	if tree.current_scene != null:
		for porta in tree.current_scene.find_children("*", "PortaEntrada", true, false):
			if porta != null and is_instance_valid(porta) and not (porta in portas):
				portas.append(porta)
	for extra in [porta_principal, porta_quarto]:
		if extra != null and is_instance_valid(extra) and not (extra in portas):
			portas.append(extra)
	return portas


func _resetar_portas_fechadas() -> void:
	for porta in _coletar_portas_casa():
		if porta.has_method("definir_aberta_instantaneo"):
			porta.definir_aberta_instantaneo(false)
		elif "esta_aberta" in porta:
			porta.esta_aberta = false


func _obter_porta_principal() -> Node3D:
	if porta_principal != null and is_instance_valid(porta_principal):
		return porta_principal
	var portas := _coletar_portas_casa()
	for porta in portas:
		if porta is Node3D and _eh_porta_entrada(porta):
			return porta as Node3D
	return portas[0] as Node3D if not portas.is_empty() and portas[0] is Node3D else null


func _contexto_nome_porta(porta: Node) -> String:
	var nome_ctx := porta.name.to_lower()
	if porta.get_parent() != null:
		nome_ctx += " " + porta.get_parent().name.to_lower()
	return nome_ctx


func _eh_porta_entrada(porta: Node) -> bool:
	if porta_principal != null and is_instance_valid(porta_principal) and porta == porta_principal:
		return true
	var nome_ctx := _contexto_nome_porta(porta)
	return "entrada" in nome_ctx and not ("001" in nome_ctx) and not ("banheiro" in nome_ctx)


func _eh_porta_quarto(porta: Node) -> bool:
	if porta_quarto != null and is_instance_valid(porta_quarto) and porta == porta_quarto:
		return true
	return "quarto" in _contexto_nome_porta(porta)


func _obter_estado_portas_dormir() -> Dictionary:
	var estado := {
		"entrada_aberta": false,
		"quarto_aberta": false
	}
	for porta in _coletar_portas_casa():
		if not ("esta_aberta" in porta) or not bool(porta.esta_aberta):
			continue
		if _eh_porta_entrada(porta):
			estado["entrada_aberta"] = true
		if _eh_porta_quarto(porta):
			estado["quarto_aberta"] = true

	return estado


func _mensagem_portas_abertas(estado: Dictionary) -> String:
	var entrada_aberta := bool(estado.get("entrada_aberta", false))
	var quarto_aberta := bool(estado.get("quarto_aberta", false))
	if entrada_aberta and quarto_aberta:
		return "Feche a porta da entrada e a do quarto antes de dormir."
	if entrada_aberta:
		return "Feche a porta da entrada antes de dormir."
	if quarto_aberta:
		return "Feche a porta do quarto antes de dormir."
	return ""


func _pensamento_portas_abertas(estado: Dictionary) -> String:
	var entrada_aberta := bool(estado.get("entrada_aberta", false))
	var quarto_aberta := bool(estado.get("quarto_aberta", false))
	if entrada_aberta and quarto_aberta:
		return "Deixei a porta da entrada e a do quarto abertas... Preciso fechar as duas antes de dormir."
	if entrada_aberta:
		return "Deixei a porta da entrada aberta... Preciso fechá-la antes de dormir."
	if quarto_aberta:
		return "Deixei a porta do quarto aberta... Preciso fechá-la antes de dormir."
	return ""


func _existem_portas_abertas() -> bool:
	var estado := _obter_estado_portas_dormir()
	return bool(estado["entrada_aberta"]) or bool(estado["quarto_aberta"])


func iniciar_evento_terror() -> void:
	print("A noite caiu...")
	horario_atual = 2
	_pensamento_inicial_pendente = ""
	if not evento_madrugada_ativo and radio and radio.has_method("parar_radio"):
		radio.parar_radio()

	if modo_noturno == ModoNoturno.NENHUM:
		if tarefas_concluidas >= tarefas_totais:
			modo_noturno = ModoNoturno.VIGILIA_DOMESTICA
		else:
			modo_noturno = ModoNoturno.TAREFAS_PENDENTES

	# Transiciona a iluminação para NOITE (suave de 1.5s fora do headless)
	var dur_noite := 1.5 if DisplayServer.get_name() != "headless" else 0.0
	if environment_noite and environment_noite.has_method("mudar_horario"):
		environment_noite.mudar_horario(2, dur_noite) # 2 = NOITE
	horario_alterado.emit(2)
	tempo_dia_atualizado.emit(0.0, duracao_dia_efetiva, horario_atual)
	atualizar_hud()
	noite_iniciada.emit()


func disparar_game_over(_monstro: Node3D = null) -> Dictionary:
	# Mecânica de morte/Game Over removida.
	return {}


func reiniciar_rodada_endless() -> void:
	jogo_encerrado = false
	GameManager.definir_modo_jogo(ModoJogo.ENDLESS)
	if get_tree() != null:
		get_tree().paused = false
		get_tree().reload_current_scene()


func tentar_dormir(_ignorar_vigilia: bool = false) -> void:
	if jogo_encerrado or em_pesadelo:
		return
	if evento_madrugada_ativo or tarefas_concluidas >= tarefas_totais:
		var estado_portas := _obter_estado_portas_dormir()
		if estado_portas["entrada_aberta"] or estado_portas["quarto_aberta"]:
			var aviso_portas := _mensagem_portas_abertas(estado_portas)
			if label_tarefas:
				label_tarefas.text = aviso_portas
			status_temporario.emit(aviso_portas)
			if DisplayServer.get_name() != "headless":
				mostrar_pensamento(_pensamento_portas_abertas(estado_portas), 3.2)
			await get_tree().create_timer(3.0).timeout
			atualizar_hud()
			return

		var era_madrugada := evento_madrugada_ativo
		evento_madrugada_ativo = false
		if radio and radio.has_method("parar_radio"):
			radio.parar_radio()
		print("Você dormiu em segurança...")
		if era_madrugada:
			if DisplayServer.get_name() != "headless":
				var dia_madrugada: int = dia_atual
				dias_sobrevividos += 1
				var novo_rec_mad: bool = false
				if _pode_persistir_save_endless():
					var reg_mad: Dictionary = RegistroEndless.registrar_progresso_noite(dias_sobrevividos, tarefas_concluidas_rodada, caminho_save_endless)
					novo_rec_mad = bool(reg_mad.get("novo_recorde", false))
				noite_sobrevivida.emit(dia_madrugada, dias_sobrevividos, novo_rec_mad)
				dia_atual += 1
				_executar_transicao_fim_dia(dia_madrugada, false, "Amanhecendo — Dia %d..." % dia_atual)
			else:
				iniciar_novo_dia()
			return
		var dia_concluido: int = dia_atual
		if dia_concluido == 1 and DisplayServer.get_name() != "headless":
			_executar_transicao_fim_dia(dia_concluido, true)
			return
		dias_sobrevividos += 1
		var novo_rec: bool = false
		if _pode_persistir_save_endless():
			var reg: Dictionary = RegistroEndless.registrar_progresso_noite(dias_sobrevividos, tarefas_concluidas_rodada, caminho_save_endless)
			novo_rec = bool(reg.get("novo_recorde", false))
		noite_sobrevivida.emit(dia_concluido, dias_sobrevividos, novo_rec)
		dia_atual += 1
		if DisplayServer.get_name() != "headless":
			_executar_transicao_fim_dia(dia_concluido, false)
		else:
			iniciar_novo_dia()
	else:
		print("Ainda não! Você precisa terminar todas as tarefas do dia antes de dormir.")
		var aviso = "Você ainda tem tarefas pendentes!"
		if label_tarefas:
			label_tarefas.text = aviso
		status_temporario.emit(aviso)
		if DisplayServer.get_name() != "headless":
			mostrar_pensamento("Ainda não terminei o trabalho do dia.", 3.0)
		# Restaura texto normal após 3 segundos
		await get_tree().create_timer(3.0).timeout
		atualizar_hud()


func _executar_transicao_fim_dia(dia_concluido: int, entrar_pesadelo: bool, texto_custom: String = "") -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		iniciar_novo_dia()
		return

	var layer := CanvasLayer.new()
	layer.name = "TelaPretaTransicaoLayer"
	layer.layer = 95
	var rect := ColorRect.new()
	rect.name = "TelaPretaTransicao"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(0.0, 0.0, 0.0, 0.0)
	layer.add_child(rect)

	var lbl := Label.new()
	lbl.name = "LabelFimDia"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	if not texto_custom.is_empty():
		lbl.text = texto_custom
	elif modo_apenas_dia_1 and dia_concluido == 1:
		lbl.text = "Fim da Demo — Dia 1 Concluído."
	else:
		lbl.text = "Fim do Dia %d..." % dia_concluido
	lbl.add_theme_font_size_override("font_size", 30)
	lbl.add_theme_color_override("font_color", Color(0.9, 0.9, 0.92, 1.0))
	lbl.modulate.a = 0.0
	layer.add_child(lbl)
	tree.root.add_child(layer)

	var tw_in := tree.create_tween().set_parallel(true)
	tw_in.tween_property(rect, "color:a", 1.0, 0.7)
	tw_in.tween_property(lbl, "modulate:a", 1.0, 0.7)
	await tw_in.finished

	await tree.create_timer(2.5).timeout

	if modo_apenas_dia_1 and dia_concluido == 1:
		jogo_encerrado = true
		return

	if entrar_pesadelo:
		if is_instance_valid(layer):
			layer.queue_free()
		_executar_sequencia_pesadelo()
		return

	iniciar_novo_dia()
	var tw_out := tree.create_tween().set_parallel(true)
	tw_out.tween_property(rect, "color:a", 0.0, 0.7)
	tw_out.tween_property(lbl, "modulate:a", 0.0, 0.7)
	await tw_out.finished
	if is_instance_valid(layer):
		layer.queue_free()


func _executar_sequencia_pesadelo() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		iniciar_novo_dia()
		return

	var cena_pesadelo := load(CENA_PESADELO_PATH) as PackedScene
	if cena_pesadelo == null:
		push_warning("Cena de pesadelo não encontrada em: %s" % CENA_PESADELO_PATH)
		iniciar_novo_dia()
		return

	em_pesadelo = true
	if radio and radio.has_method("parar_radio"):
		radio.parar_radio()
	_fechar_interfaces_modais()
	var proc_anterior := process_mode
	process_mode = PROCESS_MODE_ALWAYS

	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 100
	fade_layer.process_mode = PROCESS_MODE_ALWAYS
	var fade_rect := ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	fade_layer.add_child(fade_rect)
	tree.root.add_child(fade_layer)

	var tw_in := tree.create_tween()
	tw_in.tween_property(fade_rect, "color:a", 1.0, 0.7)
	await tw_in.finished

	var world_root := tree.current_scene
	var canvas_visiveis: Array[Dictionary] = []
	if world_root != null:
		for nodo in world_root.find_children("*", "CanvasLayer", true, false):
			var cl := nodo as CanvasLayer
			if cl != null:
				canvas_visiveis.append({"node": cl, "visible": cl.visible})
				cl.visible = false
		world_root.visible = false
		world_root.process_mode = PROCESS_MODE_DISABLED

	var pesadelo_inst := cena_pesadelo.instantiate()
	tree.root.add_child(pesadelo_inst)
	var cam_pesadelo := pesadelo_inst.find_child("Camera3D", true, false) as Camera3D
	if cam_pesadelo != null:
		cam_pesadelo.make_current()
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	var tw_out := tree.create_tween()
	tw_out.tween_property(fade_rect, "color:a", 0.0, 0.7)
	await tw_out.finished

	var duracao := randf_range(maxf(5.0, duracao_pesadelo_media - 2.0), duracao_pesadelo_media + 2.0)
	await tree.create_timer(duracao).timeout

	var tw_end := tree.create_tween()
	tw_end.tween_property(fade_rect, "color:a", 1.0, 0.7)
	await tw_end.finished

	if is_instance_valid(pesadelo_inst):
		if pesadelo_inst.get_parent() != null:
			pesadelo_inst.get_parent().remove_child(pesadelo_inst)
		pesadelo_inst.queue_free()

	if world_root != null and is_instance_valid(world_root):
		world_root.process_mode = PROCESS_MODE_INHERIT
		world_root.visible = true
		for item in canvas_visiveis:
			var cl := item["node"] as CanvasLayer
			if cl != null and is_instance_valid(cl):
				cl.visible = bool(item["visible"])
	if camera_player != null and is_instance_valid(camera_player):
		camera_player.make_current()

	process_mode = proc_anterior
	em_pesadelo = false
	iniciar_evento_madrugada()

	var tw_wake := tree.create_tween()
	tw_wake.tween_property(fade_rect, "color:a", 0.0, 0.7)
	await tw_wake.finished

	if is_instance_valid(fade_layer):
		fade_layer.queue_free()


func recarregar_luz_vigilia() -> bool:
	if not pontos_vigilia_ativos or recargas_luz_disponiveis <= 0:
		return false
	recargas_luz_disponiveis -= 1
	return true


func registrar_captura_monstro(_monstro: Node3D, _player: Node3D = null) -> void:
	# Mecânica de morte/Game Over removida; método mantido para compatibilidade.
	pass


func registrar_fusivel_religado() -> void:
	fusiveis_religados_noite += 1


func registrar_rastro_inspecionado(_rastro: Node3D = null) -> void:
	rastros_inspecionados += 1


func registrar_vigilia_janela() -> void:
	checagens_janela_vigilia += 1


func concluir_vigilia_domestica() -> void:
	vigilia_concluida = true
	tempo_vigilia_restante = 0.0
	vigilia_progresso_atualizado.emit(1.0, true, "Vigília concluída.")
