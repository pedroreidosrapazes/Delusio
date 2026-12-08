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
signal tarefa_ativa_alterada(id_tarefa: String, indice: int, total: int)
signal lanterna_liberada_ao_escurecer()
signal dispositivo_entrada_alterado(usando_controle: bool)

static var usando_controle_global: bool = false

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

@export_category("Ordem Sequencial de Tarefas")
@export var exigir_ordem_tarefas: bool = true
@export var tarefas_dia_1: Array[String] = [
	"pegar_foice",
	"rocar_mato",
	"pegar_machado",
	"cortar_lenha",
	"regar_horta",
	"consertar_cerca",
	"consertar_caixa_agua"
]
@export var tarefas_dia_2: Array[String] = [
	"abastecer_comedouro",
	"construir_janela",
	"montar_armadilha_urso",
	"cortar_lenha",
	"acender_lareira"
]
@export var tarefas_dia_3: Array[String] = [
	"inspecionar_armadilha_dia3",
	"limpar_ferramentas_poco",
	"alimentar_animais_dia3",
	"sintonizar_radio_tarde"
]

var ordem_tarefas_dia: Array[String]:
	get:
		return tarefas_dia_1
	set(valor):
		tarefas_dia_1 = valor

var ordem_tarefas_dia_2: Array[String]:
	get:
		return tarefas_dia_2
	set(valor):
		tarefas_dia_2 = valor

@export_category("Aquecimento Noturno / Lareira")
@export var exigir_lareira_acesa_para_dormir: bool = true

@export_category("Debug Mode (Sandbox Livre)")
@export var debug_auto_ativar_modo_livre: bool = false
var debug_modo_livre: bool = false
var debug_tempo_congelado: bool = false
var debug_escala_tempo: float = 1.0
var debug_ordem_livre_tarefas: bool = true
var debug_interacao_livre: bool = true
var debug_permitir_intro_dia1: bool = false
var _debug_sandbox_inicializado: bool = false

var lareira_acesa: bool = false
var precisa_aquecer: bool = false
var jogador_com_lenha: bool = false

var regador_testado: bool = false
var jogador_com_balde: bool = false
var balde_com_agua: bool = false
var plantas_regadas: bool = false

var jogador_com_trigo: bool = false
var comedouro_abastecido: bool = false
var jogador_com_tabuas: bool = false
var janela_fechada: bool = false
var jogador_com_armadilha: bool = false
var armadilha_montada: bool = false
var jogador_com_ferramentas_sujas: bool = false
var ferramentas_lavadas: bool = false
var radio_chiado_tarde_ativo: bool = false
var radio_tarde_checado: bool = false
var _aguardando_boletim_dia2: bool = false

var tarefas_concluidas: int = 0
var horario_atual: int = 0
var tempo_dia_restante: float = 360.0
var duracao_dia_efetiva: float = 360.0
var _fila_tarefas_ativa: Array[String] = []
var _indice_tarefa_atual: int = 0
var _tarefas_concluidas_ids: Dictionary = {}
var _tarefas_liberadas: bool = true
var _ultimo_pensamento_bloqueio_ms: int = -10000
var _transicao_fim_dia_em_andamento: bool = false

const GERENCIADOR_MEDICAMENTOS := preload("res://scripts/core/gerenciador_medicamentos.gd")
const INTRO_DIA1_CONTROLLER := preload("res://scripts/core/intro_dia1_controller.gd")
const RAIO_LOCALIZADOR_SCRIPT := preload("res://scripts/visual/raio_localizador.gd")
const CONTROLADOR_MADRUGADA_DIA2_SCRIPT := preload("res://scripts/core/controlador_madrugada_dia2.gd")
const CENA_PESADELO_PATH: String = "res://scenes/levels/pesadelo.tscn"
const CENA_MENU_PRINCIPAL_PATH: String = "res://scenes/ui/main_menu.tscn"
const NOMES_TAREFAS_PADRAO := {
	"abastecer_comedouro": "Abastecer o comedouro com o trigo colhido",
	"construir_janela": "Fechar a janela aberta da casa",
	"montar_armadilha_urso": "Montar armadilha de urso no quintal",
	"acender_lareira": "Acender lareira para aquecer a casa",
	"inspecionar_armadilha_dia3": "Verificar a armadilha de urso no quintal",
	"limpar_ferramentas_poco": "Lavar as ferramentas sujas no poço",
	"alimentar_animais_dia3": "Verificar e alimentar os animais no celeiro",
	"sintonizar_radio_tarde": "Checar o rádio da sala antes de anoitecer",
	"pegar_foice": "Pegar foice no paiol",
	"rocar_mato": "Roçar plantação",
	"pegar_machado": "Pegar machado no paiol",
	"cortar_lenha": "Cortar lenha no cepo",
	"regar_horta": "Regar as plantas",
	"consertar_cerca": "Consertar a cerca",
	"consertar_caixa_agua": "Consertar caixa d'água",
	"alimentar_gado": "Alimentar animais"
}

@export var duracao_pesadelo_media: float = 20.0
@export var modo_apenas_dia_1: bool = false
@export var encerrar_demo_apos_madrugada_dia2: bool = true
var _encerramento_demo_em_andamento: bool = false
var em_pesadelo: bool = false
var _radio_ouvido_hoje: bool = false
var _tempo_sem_progresso: float = 0.0
var _dica_inatividade_exibida: bool = false
var evento_madrugada_ativo: bool = false
var evento_madrugada_dia2_ativo: bool = false
var _etapa_narrativa_madrugada: int = 0
var _tempo_acordou_madrugada_ms: int = 0
var _tempo_ultima_etapa_madrugada_ms: int = 0
var _player_na_sala_madrugada: bool = false
var _player_perto_porta_madrugada: bool = false
var _porta_na_tela_madrugada: bool = false
var _fala_madrugada_acordou_disparada: bool = false
var _fala_madrugada_porta_aberta_disparada: bool = false
var _fala_madrugada_sem_arrombamento_disparada: bool = false
var _fala_madrugada_vento_disparada: bool = false
var _ultimo_pensamento_texto: String = ""
var _ultimo_pensamento_ms: int = -10000
var _proximo_pensamento_imediato: bool = false
var _area_sala_madrugada: Area3D = null
var _area_aprox_porta_madrugada: Area3D = null
var _notificador_porta_madrugada: VisibleOnScreenNotifier3D = null
var _pensamento_inicial_pendente: String = ""
var _lanterna_liberada_neste_ciclo: bool = false
var _radio_iniciado_no_dia: bool = false
var apresentacao_previa_concluida_dia1: bool = false
var _posicao_inicial_player: Vector3 = Vector3.ZERO
var _tem_posicao_inicial_player: bool = false

var pontos_vigilia_ativos: bool = false
var recargas_luz_disponiveis: int = 2
var tempo_vigilia_restante: float = 0.0
var vigilia_concluida: bool = true
var checagens_janela_vigilia: int = 0
var fusiveis_religados_noite: int = 0
var _ultimo_segundo_emitido: int = -1

var gerenciador_medicamentos: GerenciadorMedicamentos = null
var intro_dia1: IntroDia1Controller = null
var controlador_madrugada_dia2: ControladorMadrugadaDia2 = null
var _tela_fim_demo_layer: CanvasLayer = null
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
var usando_controle: bool = false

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
@export var raio_localizador: Node3D = null


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


static func definir_modo_jogo(modo: int) -> void:
	modo_jogo_selecionado = modo


func esta_em_modo_debug() -> bool:
	return modo_jogo == MODO_DEBUG


func aplicar_modo_tela_cheia(ativar: bool) -> void:
	ConfiguracoesUsuario.aplicar_modo_tela_cheia(ativar, get_tree(), true)
	if get_tree() != null:
		for node in get_tree().get_nodes_in_group("menu_pausa_ui"):
			if node != null and node.has_method("sincronizar_checkbox_tela_cheia"):
				node.sincronizar_checkbox_tela_cheia(ativar)


func _unhandled_input(event: InputEvent) -> void:
	if ConfiguracoesUsuario.evento_eh_atalho_tela_cheia(event):
		var novo_estado := not ConfiguracoesUsuario.esta_tela_cheia_ativa()
		aplicar_modo_tela_cheia(novo_estado)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	var tipo := detectar_dispositivo_evento(event)
	if tipo == -1:
		return
	var novo_controle := (tipo == 1)
	if usando_controle != novo_controle or usando_controle_global != novo_controle:
		usando_controle = novo_controle
		usando_controle_global = novo_controle
		dispositivo_entrada_alterado.emit(novo_controle)


static func detectar_dispositivo_evento(event: InputEvent) -> int:
	if event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			return 1
		return -1
	if event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) >= 0.25:
			return 1
		return -1
	if event is InputEventKey:
		var ev_k := event as InputEventKey
		if ev_k.pressed and not ev_k.echo:
			return 0
		return -1
	if event is InputEventMouseButton:
		if (event as InputEventMouseButton).pressed:
			return 0
		return -1
	if event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length_squared() >= 4.0:
			return 0
		return -1
	return -1


static func _garantir_acao_com_deadzone(acao: StringName, deadzone: float) -> void:
	if not InputMap.has_action(acao):
		InputMap.add_action(acao, deadzone)
	else:
		InputMap.action_set_deadzone(acao, deadzone)


static func _adicionar_joy_btn(acao: StringName, botao: JoyButton) -> void:
	for ev in InputMap.action_get_events(acao):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == botao:
			return
	var jb := InputEventJoypadButton.new()
	jb.button_index = botao
	jb.device = -1
	InputMap.action_add_event(acao, jb)


static func _adicionar_joy_eixo(acao: StringName, eixo: JoyAxis, valor: float) -> void:
	for ev in InputMap.action_get_events(acao):
		if ev is InputEventJoypadMotion:
			var jm := ev as InputEventJoypadMotion
			if jm.axis == eixo and is_equal_approx(jm.axis_value, valor):
				return
	var novo := InputEventJoypadMotion.new()
	novo.axis = eixo
	novo.axis_value = valor
	novo.device = -1
	InputMap.action_add_event(acao, novo)


static func _adicionar_tecla_fallback(acao: StringName, tecla: Key) -> void:
	for ev in InputMap.action_get_events(acao):
		if ev is InputEventKey:
			var ek := ev as InputEventKey
			if ek.keycode == tecla or ek.physical_keycode == tecla:
				return
	var novo := InputEventKey.new()
	novo.physical_keycode = tecla
	novo.device = -1
	InputMap.action_add_event(acao, novo)


static func garantir_mapeamento_controle_xbox() -> void:
	var eixos_mov := {
		&"move_left": [JOY_AXIS_LEFT_X, -1.0],
		&"move_right": [JOY_AXIS_LEFT_X, 1.0],
		&"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
		&"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	}
	for acao in eixos_mov.keys():
		_garantir_acao_com_deadzone(acao, 0.20)
		var spec: Array = eixos_mov[acao]
		_adicionar_joy_eixo(acao, spec[0], spec[1])

	var eixos_look := {
		&"look_left": [JOY_AXIS_RIGHT_X, -1.0],
		&"look_right": [JOY_AXIS_RIGHT_X, 1.0],
		&"look_up": [JOY_AXIS_RIGHT_Y, -1.0],
		&"look_down": [JOY_AXIS_RIGHT_Y, 1.0],
	}
	for acao in eixos_look.keys():
		_garantir_acao_com_deadzone(acao, 0.18)
		var spec: Array = eixos_look[acao]
		_adicionar_joy_eixo(acao, spec[0], spec[1])

	_garantir_acao_com_deadzone(&"run", 0.40)
	_adicionar_joy_btn(&"run", JOY_BUTTON_LEFT_STICK)
	_adicionar_joy_eixo(&"run", JOY_AXIS_TRIGGER_LEFT, 1.0)

	_garantir_acao_com_deadzone(&"interact", 0.20)
	_adicionar_joy_btn(&"interact", JOY_BUTTON_A)
	_adicionar_joy_btn(&"interact", JOY_BUTTON_X)

	_garantir_acao_com_deadzone(&"flashlight", 0.20)
	_adicionar_joy_btn(&"flashlight", JOY_BUTTON_Y)
	_adicionar_joy_btn(&"flashlight", JOY_BUTTON_DPAD_UP)

	_garantir_acao_com_deadzone(&"primary_action", 0.40)
	_adicionar_joy_eixo(&"primary_action", JOY_AXIS_TRIGGER_RIGHT, 1.0)

	_garantir_acao_com_deadzone(&"caderno_tarefas", 0.20)
	_adicionar_tecla_fallback(&"caderno_tarefas", KEY_X)
	_adicionar_joy_btn(&"caderno_tarefas", JOY_BUTTON_BACK)
	_adicionar_joy_btn(&"caderno_tarefas", JOY_BUTTON_DPAD_DOWN)

	_garantir_acao_com_deadzone(&"hotbar_prev", 0.20)
	_adicionar_joy_btn(&"hotbar_prev", JOY_BUTTON_LEFT_SHOULDER)

	_garantir_acao_com_deadzone(&"hotbar_next", 0.20)
	_adicionar_joy_btn(&"hotbar_next", JOY_BUTTON_RIGHT_SHOULDER)

	_garantir_acao_com_deadzone(&"look_back", 0.20)
	_adicionar_joy_btn(&"look_back", JOY_BUTTON_RIGHT_STICK)

	_garantir_acao_com_deadzone(&"ui_accept", 0.20)
	_adicionar_joy_btn(&"ui_accept", JOY_BUTTON_A)

	_garantir_acao_com_deadzone(&"ui_cancel", 0.20)
	_adicionar_joy_btn(&"ui_cancel", JOY_BUTTON_B)
	_adicionar_joy_btn(&"ui_cancel", JOY_BUTTON_START)

	var nav_ui := {
		&"ui_up": [JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, -1.0],
		&"ui_down": [JOY_BUTTON_DPAD_DOWN, JOY_AXIS_LEFT_Y, 1.0],
		&"ui_left": [JOY_BUTTON_DPAD_LEFT, JOY_AXIS_LEFT_X, -1.0],
		&"ui_right": [JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X, 1.0],
	}
	for acao in nav_ui.keys():
		_garantir_acao_com_deadzone(acao, 0.50)
		var spec: Array = nav_ui[acao]
		_adicionar_joy_btn(acao, spec[0])
		_adicionar_joy_eixo(acao, spec[1], spec[2])


func esta_em_modo_endless() -> bool:
	return esta_em_modo_debug()


func esta_em_sandbox_debug() -> bool:
	return esta_em_modo_debug() and debug_modo_livre


func esta_interacao_livre_debug() -> bool:
	return esta_em_sandbox_debug() and debug_interacao_livre


func pode_ignorar_ordem_tarefas_debug() -> bool:
	return esta_em_sandbox_debug() and debug_ordem_livre_tarefas


func tarefas_em_ordem_livre() -> bool:
	return dia_atual >= 2 or not exigir_ordem_tarefas or pode_ignorar_ordem_tarefas_debug()


func ativar_sandbox_debug(ativo: bool = true) -> void:
	debug_modo_livre = ativo and esta_em_modo_debug()
	if debug_modo_livre:
		if not _debug_sandbox_inicializado:
			_debug_sandbox_inicializado = true
			debug_tempo_congelado = true
			debug_ordem_livre_tarefas = true
			debug_interacao_livre = true
		_tarefas_liberadas = true
		if controlador_madrugada_dia2 != null:
			if evento_madrugada_dia2_ativo and controlador_madrugada_dia2.has_method("cancelar_ou_resetar"):
				controlador_madrugada_dia2.cancelar_ou_resetar()
			elif controlador_madrugada_dia2.has_method("restaurar_casa_se_oculta"):
				controlador_madrugada_dia2.restaurar_casa_se_oculta()
		if intro_dia1 != null:
			intro_dia1.encerrar_se_ativa()
		debug_destrancar_todas_portas()
		var jogador := get_tree().get_first_node_in_group("player") if get_tree() != null else null
		if jogador != null and jogador.has_method("definir_lanterna_desbloqueada"):
			jogador.definir_lanterna_desbloqueada(true, false)
	_atualizar_raio_localizador()
	atualizar_hud()


func obter_nome_modo_jogo() -> String:
	return "MODO HISTÓRIA" if modo_jogo == ModoJogo.HISTORIA else "DEBUG MODE"


func _ready() -> void:
	garantir_mapeamento_controle_xbox()
	BancoAudioDelusio.precarregar_sfx()
	usando_controle = usando_controle_global
	process_mode = Node.PROCESS_MODE_ALWAYS
	modo_jogo = modo_jogo_selecionado
	if gerenciador_medicamentos == null:
		gerenciador_medicamentos = GerenciadorMedicamentos.new()
		gerenciador_medicamentos.name = "GerenciadorMedicamentos"
		add_child(gerenciador_medicamentos)

	if intro_dia1 == null:
		intro_dia1 = IntroDia1Controller.new()
		intro_dia1.name = "IntroDia1Controller"
		add_child(intro_dia1)

	if controlador_madrugada_dia2 == null and get_tree() != null:
		controlador_madrugada_dia2 = get_tree().get_first_node_in_group("controlador_madrugada_dia2") as ControladorMadrugadaDia2
	if controlador_madrugada_dia2 == null and get_parent() != null:
		controlador_madrugada_dia2 = get_parent().find_child("ControladorMadrugadaDia2", true, false) as ControladorMadrugadaDia2
	if controlador_madrugada_dia2 == null:
		controlador_madrugada_dia2 = CONTROLADOR_MADRUGADA_DIA2_SCRIPT.new() as ControladorMadrugadaDia2
		controlador_madrugada_dia2.name = "ControladorMadrugadaDia2"
		add_child(controlador_madrugada_dia2)

	if not intro_dia1.introducao_concluida.is_connected(_ao_introducao_dia1_concluida):
		intro_dia1.introducao_concluida.connect(_ao_introducao_dia1_concluida)
	if not intro_dia1.etapa_alterada.is_connected(_ao_etapa_intro_alterada):
		intro_dia1.etapa_alterada.connect(_ao_etapa_intro_alterada)

	if gerenciador_medicamentos.has_signal("escolha_aplicada") and not gerenciador_medicamentos.escolha_aplicada.is_connected(_ao_aplicar_escolha_medicamentos):
		gerenciador_medicamentos.escolha_aplicada.connect(_ao_aplicar_escolha_medicamentos)

	_garantir_esconderijo_cena()
	if get_tree() != null:
		var p := get_tree().get_first_node_in_group("player") as Node3D
		if p != null:
			_posicao_inicial_player = p.global_position
			_tem_posicao_inicial_player = true
	_conectar_sinais_radio()
	if environment_noite != null and environment_noite.has_signal("horario_mudou") and not environment_noite.is_connected("horario_mudou", _ao_clima_mudar_horario):
		environment_noite.connect("horario_mudou", _ao_clima_mudar_horario)
	iniciar_novo_dia()


func _conectar_sinais_radio() -> void:
	if radio == null and get_tree() != null:
		radio = get_tree().get_first_node_in_group("radio") as Node3D
	if radio == null:
		return
	if radio.has_signal("transmissao_iniciada") and not radio.transmissao_iniciada.is_connected(_ao_ouvir_radio):
		radio.transmissao_iniciada.connect(_ao_ouvir_radio)
	if radio.has_signal("transmissao_finalizada") and not radio.transmissao_finalizada.is_connected(_ao_radio_transmissao_finalizada):
		radio.transmissao_finalizada.connect(_ao_radio_transmissao_finalizada)
	if radio.has_signal("radio_desligado") and not radio.radio_desligado.is_connected(_ao_radio_desligado):
		radio.radio_desligado.connect(_ao_radio_desligado)


func _ao_ouvir_radio(_dia: int = 1) -> void:
	if not _radio_ouvido_hoje:
		_radio_ouvido_hoje = true
		atualizar_hud()


func _ao_radio_desligado() -> void:
	if _aguardando_boletim_dia2:
		concluir_boletim_matinal_dia2(false)


func _ao_radio_transmissao_finalizada() -> void:
	if _aguardando_boletim_dia2:
		concluir_boletim_matinal_dia2(true)
		return
	if jogo_encerrado or em_pesadelo or evento_madrugada_ativo or horario_atual >= 2:
		return
	if not _tarefas_liberadas or tarefas_concluidas >= tarefas_totais:
		return
	if radio != null and radio.has_method("iniciar_musica_programacao"):
		if not (radio.has_method("esta_tocando_musica_programacao") and radio.esta_tocando_musica_programacao()):
			radio.iniciar_musica_programacao()


func concluir_boletim_matinal_dia2(iniciar_musica: bool = false) -> void:
	_aguardando_boletim_dia2 = false
	if radio != null and ("bloquear_desligamento_manual" in radio):
		radio.bloquear_desligamento_manual = false
	for porta in _coletar_portas_casa():
		if "interacao_ativa" in porta:
			porta.interacao_ativa = true
		if "bloqueada" in porta:
			porta.bloqueada = false
	ativar_sequencia_tarefas_dia()
	if iniciar_musica and radio != null and not jogo_encerrado and not em_pesadelo and not evento_madrugada_ativo and not evento_madrugada_dia2_ativo and horario_atual < 2 and tarefas_concluidas < tarefas_totais:
		if radio.has_method("iniciar_musica_programacao") and not (radio.has_method("esta_tocando_musica_programacao") and radio.esta_tocando_musica_programacao()):
			radio.iniciar_musica_programacao()
	if DisplayServer.get_name() != "headless":
		if dia_atual == 2:
			mostrar_pensamento("O que ronda essas estradas não vai me pegar desprevenido. Preciso cuidar dos animais, fechar a janela, proteger a propriedade e garantir lenha.", 5.0)
		elif dia_atual == 3:
			mostrar_pensamento("Botas de trabalho rural... saindo e voltando para a mesma propriedade? Não... não pode ser. Preciso checar o terreno.", 4.8)


func _ao_clima_mudar_horario(estado: int) -> void:
	_processar_desbloqueio_lanterna_horario(estado)


func _processar_desbloqueio_lanterna_horario(estado: int) -> void:
	var jogador := get_tree().get_first_node_in_group("player") if get_tree() != null else null
	if estado == 0:
		if esta_em_sandbox_debug():
			_lanterna_liberada_neste_ciclo = true
			if jogador != null and jogador.has_method("definir_lanterna_desbloqueada"):
				jogador.definir_lanterna_desbloqueada(true, false)
			return
		_lanterna_liberada_neste_ciclo = false
		if jogador != null and jogador.has_method("definir_lanterna_desbloqueada"):
			jogador.definir_lanterna_desbloqueada(false)
		return

	if estado < 1 or jogo_encerrado or em_pesadelo:
		return

	if _lanterna_liberada_neste_ciclo:
		if jogador != null and ("lanterna_desbloqueada" in jogador) and not bool(jogador.lanterna_desbloqueada):
			if jogador.has_method("definir_lanterna_desbloqueada"):
				jogador.definir_lanterna_desbloqueada(true, not evento_madrugada_ativo)
		return

	_lanterna_liberada_neste_ciclo = true
	if jogador != null and jogador.has_method("definir_lanterna_desbloqueada"):
		jogador.definir_lanterna_desbloqueada(true, not evento_madrugada_ativo)
	if not evento_madrugada_ativo and not evento_madrugada_dia2_ativo:
		lanterna_liberada_ao_escurecer.emit()
		mostrar_pensamento("Está escurecendo, devo usar a lanterna.", 4.0)


func mostrar_pensamento(texto: String, duracao: float = -1.0, imediato: bool = false) -> void:
	if texto.is_empty():
		return
	var agora_ms := Time.get_ticks_msec()
	if texto == _ultimo_pensamento_texto and (agora_ms - _ultimo_pensamento_ms) < 1500 and not imediato:
		return
	_ultimo_pensamento_texto = texto
	_ultimo_pensamento_ms = agora_ms
	_proximo_pensamento_imediato = imediato
	pensamento_exibido.emit(texto, duracao)
	_proximo_pensamento_imediato = false


func preparar_isolamento_madrugada_dia2() -> void:
	evento_madrugada_ativo = false
	evento_madrugada_dia2_ativo = true
	_desativar_ameacas_e_eventos_noite()
	_desativar_gatilhos_madrugada()
	_fala_madrugada_acordou_disparada = false
	_fala_madrugada_porta_aberta_disparada = false
	_fala_madrugada_sem_arrombamento_disparada = false
	_fala_madrugada_vento_disparada = false
	_pensamento_inicial_pendente = ""
	_ultimo_pensamento_texto = ""
	_ultimo_pensamento_ms = -10000
	if radio != null and is_instance_valid(radio) and radio.has_method("parar_radio"):
		radio.parar_radio(true)
	if get_tree() != null:
		var hud: Node = get_tree().get_first_node_in_group("hud_principal")
		if hud == null:
			hud = get_tree().get_first_node_in_group("hud")
		if hud == null and get_tree().current_scene != null:
			hud = get_tree().current_scene.get_node_or_null("Hud")
		if hud != null:
			if hud.has_method("limpar_pensamentos_madrugada"):
				hud.limpar_pensamentos_madrugada()
			elif hud.has_method("limpar_fila_pensamentos"):
				hud.limpar_fila_pensamentos()
			if hud.has_method("definir_modo_madrugada2_minimalista"):
				hud.definir_modo_madrugada2_minimalista(true)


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


func deve_bloquear_portas_intro() -> bool:
	return _aguardando_boletim_dia2 or (intro_dia1 != null and intro_dia1.deve_bloquear_portas())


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

		if modo_jogo != ModoJogo.HISTORIA and gerenciador_medicamentos != null and gerenciador_medicamentos.obter_modificador("resolver_dia_imediato", 0.0) > 0.0:
			if tarefas_concluidas < tarefas_totais:
				for id_fila in _fila_tarefas_ativa:
					_tarefas_concluidas_ids[id_fila] = true
				_indice_tarefa_atual = _fila_tarefas_ativa.size()
				tarefas_concluidas = tarefas_totais
				tarefas_concluidas_rodada += tarefas_totais
				_atualizar_raio_localizador()
				atualizar_hud()
				if modo_noturno == ModoNoturno.NENHUM:
					modo_noturno = ModoNoturno.VIGILIA_DOMESTICA
				iniciar_evento_terror()

	if horario_atual == 0 and not jogo_encerrado and not em_pesadelo and not evento_madrugada_ativo:
		if not _pensamento_inicial_pendente.is_empty():
			var msg_inicial := _pensamento_inicial_pendente
			_pensamento_inicial_pendente = ""
			if DisplayServer.get_name() != "headless" and not (intro_dia1 != null and intro_dia1.esta_ativa_no_dia_1()):
				mostrar_pensamento(msg_inicial, 4.8 if dia_atual == 3 else 3.8)

		_conectar_sinais_radio()
		if radio and radio.has_method("tocar_noticia") and not _radio_iniciado_no_dia:
			_radio_iniciado_no_dia = true
			if _aguardando_boletim_dia2 and ("bloquear_desligamento_manual" in radio):
				radio.bloquear_desligamento_manual = true
			radio.tocar_noticia(dia_atual)
			if _aguardando_boletim_dia2 and not (radio.has_method("esta_transmitindo") and radio.esta_transmitindo()):
				concluir_boletim_matinal_dia2(false)
		elif _aguardando_boletim_dia2:
			concluir_boletim_matinal_dia2(false)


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
	if get_tree() != null and get_tree().paused:
		return
	if horario_atual == 2:
		return
	if intro_dia1 != null and intro_dia1.esta_ativa_no_dia_1():
		return
	if esta_em_sandbox_debug() and debug_tempo_congelado:
		return

	var delta_efetivo: float = delta * (debug_escala_tempo if esta_em_sandbox_debug() else 1.0)
	tempo_dia_restante = maxf(0.0, tempo_dia_restante - delta_efetivo)
	var seg_atual: int = int(ceilf(tempo_dia_restante))
	if seg_atual != _ultimo_segundo_emitido:
		_ultimo_segundo_emitido = seg_atual
		tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)

	if horario_atual == 0 and tempo_dia_restante > 0.0 and tempo_dia_restante <= duracao_dia_efetiva * 0.35:
		horario_atual = 1
		if environment_noite and environment_noite.has_method("mudar_horario"):
			environment_noite.mudar_horario(1, _obter_duracao_transicao_clima())
		_processar_desbloqueio_lanterna_horario(1)
		horario_alterado.emit(1)
		tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)

	if tempo_dia_restante <= 0.0 and horario_atual != 2:
		if dia_atual >= 3 and _fila_tarefas_ativa.has("sintonizar_radio_tarde") and todas_tarefas_externas_dia3_concluidas() and not esta_tarefa_concluida("sintonizar_radio_tarde"):
			if not radio_chiado_tarde_ativo:
				radio_chiado_tarde_ativo = true
				if radio != null and radio.has_method("iniciar_chiado_tarde_dia3"):
					radio.iniciar_chiado_tarde_dia3()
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
				var msg_inatividade := "O paiol fica perto da lavoura... a foice e o machado devem estar lá dentro."
				if dia_atual >= 2:
					msg_inatividade = "O paiol fica perto da lavoura... as ferramentas e materiais devem estar lá dentro."
				mostrar_pensamento(msg_inatividade, 4.5)


func _process(delta: float) -> void:
	processar_tempo_dia(delta)
	_processar_gatilhos_madrugada()
	if tarefas_em_ordem_livre() and _tarefas_liberadas and not jogo_encerrado and not em_pesadelo and not evento_madrugada_ativo and not evento_madrugada_dia2_ativo and tarefas_concluidas < tarefas_totais:
		_atualizar_raio_localizador()


func iniciar_novo_dia() -> void:
	Engine.time_scale = 1.0
	if get_tree() != null and get_tree().paused:
		get_tree().paused = false
	jogo_encerrado = false
	em_pesadelo = false
	evento_madrugada_ativo = false
	evento_madrugada_dia2_ativo = false
	_encerramento_demo_em_andamento = false
	_aguardando_boletim_dia2 = false
	if controlador_madrugada_dia2 != null:
		if controlador_madrugada_dia2.esta_ativo():
			controlador_madrugada_dia2.cancelar_ou_resetar()
		elif controlador_madrugada_dia2.has_method("restaurar_casa_se_oculta"):
			controlador_madrugada_dia2.restaurar_casa_se_oculta()
	if is_instance_valid(_tela_fim_demo_layer):
		_tela_fim_demo_layer.queue_free()
	_tela_fim_demo_layer = null
	if radio:
		if "bloquear_desligamento_manual" in radio:
			radio.bloquear_desligamento_manual = false
		if radio.has_method("resetar_ciclo_programacao_dia"):
			radio.resetar_ciclo_programacao_dia()
		if radio.has_method("parar_radio"):
			radio.parar_radio()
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
	fusiveis_religados_noite = 0
	_ultimo_segundo_emitido = -1
	_radio_ouvido_hoje = false
	_radio_iniciado_no_dia = false
	_pensamento_inicial_pendente = ""
	_tempo_sem_progresso = 0.0
	_dica_inatividade_exibida = false
	_transicao_fim_dia_em_andamento = false
	lareira_acesa = false
	precisa_aquecer = false
	jogador_com_lenha = false
	resetar_estado_rega()
	_desativar_ameacas_e_eventos_noite()

	var mult_t: float = 0.0
	if gerenciador_medicamentos != null:
		mult_t = gerenciador_medicamentos.obter_modificador("mult_tempo_dia", 0.0)
	var params: Dictionary = obter_parametros_dificuldade_dia(dia_atual)
	var mult_dia_endless: float = float(params.get("mult_duracao_dia", 1.0))
	duracao_vigilia_efetiva = float(params.get("duracao_vigilia", duracao_vigilia_segundos))
	tempo_dia_restante = maxf(60.0, duracao_dia_segundos * mult_dia_endless * (1.0 + mult_t))
	duracao_dia_efetiva = tempo_dia_restante

	# Reseta a iluminação para DIA e bloqueia a lanterna enquanto estiver claro
	_processar_desbloqueio_lanterna_horario(0)
	if environment_noite and environment_noite.has_method("mudar_horario"):
		environment_noite.mudar_horario(0) # 0 = DIA
	horario_alterado.emit(0)

	# Reseta e isola objetos de tarefa na cena conforme dia_atual
	resetar_tarefas_na_cena()

	# Se medicamento raro resolver tarefas imediatamente (bloqueado no Modo História)
	if modo_jogo != ModoJogo.HISTORIA and gerenciador_medicamentos != null and gerenciador_medicamentos.obter_modificador("resolver_dia_imediato", 0.0) > 0.0:
		_reconstruir_fila_tarefas_dia()
		for id_fila in _fila_tarefas_ativa:
			_tarefas_concluidas_ids[id_fila] = true
		_indice_tarefa_atual = _fila_tarefas_ativa.size()
		tarefas_concluidas = tarefas_totais
	else:
		_reconstruir_fila_tarefas_dia()

	var _sandbox_interativo := (
		esta_em_modo_debug()
		and debug_auto_ativar_modo_livre
		and DisplayServer.get_name() != "headless"
		and not debug_permitir_intro_dia1
	)
	if _sandbox_interativo:
		debug_modo_livre = true
		if not _debug_sandbox_inicializado:
			_debug_sandbox_inicializado = true
			debug_tempo_congelado = true
			debug_ordem_livre_tarefas = true
			debug_interacao_livre = true

	_aguardando_boletim_dia2 = (
		dia_atual == 3
		and not esta_em_sandbox_debug()
		and DisplayServer.get_name() != "headless"
	)
	if dia_atual >= 3 and not esta_em_sandbox_debug():
		_posicionar_player_na_cama()
	_resetar_portas_fechadas()
	if intro_dia1 != null:
		if dia_atual == 1 and not intro_dia1.foi_concluida() and not esta_em_sandbox_debug():
			intro_dia1.iniciar_introducao()
		else:
			intro_dia1.encerrar_se_ativa()
	_tarefas_liberadas = esta_em_sandbox_debug() or (
		not _aguardando_boletim_dia2
		and not (dia_atual == 1 and intro_dia1 != null and intro_dia1.esta_ativa_no_dia_1())
	)
	if esta_em_sandbox_debug():
		debug_destrancar_todas_portas()
		_processar_desbloqueio_lanterna_horario(0)
	var jogador_reset := get_tree().get_first_node_in_group("player") if get_tree() != null else null
	if jogador_reset != null:
		if jogador_reset.has_method("limpar_estado_itens_dia"):
			jogador_reset.limpar_estado_itens_dia()
		elif jogador_reset.has_method("desbloquear_interferencia_lanterna"):
			jogador_reset.desbloquear_interferencia_lanterna()
	_conectar_sinais_radio()
	_garantir_raio_localizador()
	_atualizar_raio_localizador()
	call_deferred("_sincronizar_tarefas_e_raio_pos_ready")
	atualizar_hud()
	protecao_captura_alterada.emit(cargas_segunda_chance_restantes > 0)
	tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)
	print("--- DIA %d INICIADO ---" % dia_atual)
	dia_iniciado.emit(dia_atual)

	if DisplayServer.get_name() != "headless":
		var msg_acordar := "Mais um dia silencioso... Melhor ouvir o rádio e começar o trabalho."
		if dia_atual == 2:
			msg_acordar = "Dormi mal... Preciso preparar a fazenda antes que escureça."
		elif dia_atual == 3:
			msg_acordar = "Eu... estou na cama? Eu juro que ele estava dentro da sala... Foi só outro pesadelo? Minha perna está latejando..."
		var tem_hud_ou_modal := get_tree() != null and (
			get_tree().get_first_node_in_group("modal_cursor_ui") != null
			or (get_tree().current_scene != null and get_tree().current_scene.get_node_or_null("Hud") != null)
		)
		if tem_hud_ou_modal:
			_pensamento_inicial_pendente = msg_acordar
		else:
			call_deferred("mostrar_pensamento", msg_acordar, 4.8 if dia_atual == 3 else 3.8)


func _ao_introducao_dia1_concluida() -> void:
	ativar_sequencia_tarefas_dia()


func _ao_etapa_intro_alterada(nova_etapa: int) -> void:
	if nova_etapa != IntroDia1Controller.Etapa.INATIVA and nova_etapa != IntroDia1Controller.Etapa.CONCLUIDA:
		_tarefas_liberadas = false
		_atualizar_raio_localizador()
	elif nova_etapa == IntroDia1Controller.Etapa.CONCLUIDA:
		_tarefas_liberadas = true
		_atualizar_raio_localizador()
	atualizar_hud()


func _sincronizar_tarefas_e_raio_pos_ready() -> void:
	_conectar_sinais_radio()
	_garantir_raio_localizador()
	_atualizar_raio_localizador()
	atualizar_hud()


func resetar_tarefas_na_cena() -> void:
	if get_tree() == null:
		return
	var candidatos: Array[Node] = []
	var vistos: Dictionary = {}
	var grupos_tarefas := [
		"tarefas",
		"trigo_colhido",
		"comedouro_animais",
		"tabuas_paiol",
		"janela_aberta_casa",
		"armadilha_paiol",
		"ponto_armadilha_urso",
		"machado_paiol",
		"lareiras",
		"pilhas_lenha"
	]
	for grupo in grupos_tarefas:
		for nodo in get_tree().get_nodes_in_group(grupo):
			if nodo != null and is_instance_valid(nodo) and not vistos.has(nodo.get_instance_id()):
				vistos[nodo.get_instance_id()] = true
				candidatos.append(nodo)
	if get_tree().current_scene != null:
		for nodo in get_tree().current_scene.find_children("*", "Interactable", true, false):
			if nodo != null and is_instance_valid(nodo) and ("id_tarefa" in nodo) and not vistos.has(nodo.get_instance_id()):
				vistos[nodo.get_instance_id()] = true
				candidatos.append(nodo)

	for t in candidatos:
		if t.has_method("resetar_tarefa"):
			t.resetar_tarefa()
			continue
		if t.has_method("_ao_iniciar_novo_dia"):
			t._ao_iniciar_novo_dia(dia_atual)
			continue
		var id_t := str(t.get("id_tarefa")) if ("id_tarefa" in t) else ""
		var exclusiva_dia_1 := id_t in ["pegar_foice", "rocar_mato", "pegar_machado", "regar_horta", "consertar_cerca", "consertar_caixa_agua", "alimentar_gado", "podar_cerca", "consertar_bomba"]
		var exclusiva_dia_1_2 := id_t == "cortar_lenha"
		var exclusiva_dia_2 := id_t in ["abastecer_comedouro", "construir_janela", "montar_armadilha_urso", "acender_lareira"]
		var exclusiva_dia_3 := id_t in ["inspecionar_armadilha_dia3", "limpar_ferramentas_poco", "alimentar_animais_dia3", "sintonizar_radio_tarde"]
		var ativa_hoje := (not exclusiva_dia_1 or dia_atual == 1) and (not exclusiva_dia_1_2 or dia_atual <= 2) and (not exclusiva_dia_2 or dia_atual == 2) and (not exclusiva_dia_3 or dia_atual >= 3)
		if ativa_hoje:
			if not t.is_in_group("tarefas"):
				t.add_to_group("tarefas")
		elif t.is_in_group("tarefas"):
			t.remove_from_group("tarefas")
		t.visible = ativa_hoje
		if t is CollisionObject3D:
			for child in t.find_children("*", "CollisionShape3D"):
				if child is CollisionShape3D:
					(child as CollisionShape3D).disabled = not ativa_hoje
		elif t.has_node("CollisionShape3D"):
			t.get_node("CollisionShape3D").disabled = not ativa_hoje
		if "concluida" in t:
			t.set("concluida", not ativa_hoje)
		if "ja_usado" in t:
			t.set("ja_usado", not ativa_hoje)
		if "interacao_ativa" in t:
			t.set("interacao_ativa", ativa_hoje)


func _reconstruir_fila_tarefas_dia() -> void:
	_fila_tarefas_ativa.clear()
	_tarefas_concluidas_ids.clear()
	_indice_tarefa_atual = 0
	var lista_origem: Array[String] = tarefas_dia_1
	if dia_atual == 2 and not tarefas_dia_2.is_empty():
		lista_origem = tarefas_dia_2
	elif dia_atual >= 3 and not tarefas_dia_3.is_empty():
		lista_origem = tarefas_dia_3
	for item in lista_origem:
		var id_limpo := str(item).strip_edges()
		if not id_limpo.is_empty() and not _fila_tarefas_ativa.has(id_limpo):
			_fila_tarefas_ativa.append(id_limpo)
	if (exigir_ordem_tarefas or dia_atual >= 2) and not _fila_tarefas_ativa.is_empty():
		tarefas_totais = _fila_tarefas_ativa.size()


func ativar_sequencia_tarefas_dia() -> void:
	_conectar_sinais_radio()
	_tarefas_liberadas = true
	_garantir_raio_localizador()
	_avancar_indice_para_proxima_pendente()
	_atualizar_raio_localizador()
	if not tarefas_em_ordem_livre():
		var id_atual := obter_id_tarefa_atual()
		if not id_atual.is_empty():
			tarefa_ativa_alterada.emit(id_atual, _indice_tarefa_atual, _fila_tarefas_ativa.size())
	if horario_atual < 2 and not evento_madrugada_ativo and tarefas_concluidas < tarefas_totais and radio != null:
		var radio_transmitindo: bool = radio.has_method("esta_transmitindo") and radio.esta_transmitindo()
		var ja_tocando_musica: bool = radio.has_method("esta_tocando_musica_programacao") and radio.esta_tocando_musica_programacao()
		if not radio_transmitindo and not ja_tocando_musica and radio.has_method("iniciar_musica_programacao"):
			radio.iniciar_musica_programacao()
	atualizar_hud()


func obter_id_tarefa_atual() -> String:
	if _fila_tarefas_ativa.is_empty():
		return ""
	if _indice_tarefa_atual < 0 or _indice_tarefa_atual >= _fila_tarefas_ativa.size():
		return ""
	return _fila_tarefas_ativa[_indice_tarefa_atual]


func esta_tarefa_concluida(id_tarefa: String) -> bool:
	if id_tarefa.is_empty():
		return false
	return bool(_tarefas_concluidas_ids.get(id_tarefa, false))


func esta_de_noite() -> bool:
	if horario_atual == ClimaAmbiente.EstadoDia.NOITE:
		return true
	if environment_noite != null and ("estado_atual" in environment_noite):
		return int(environment_noite.estado_atual) == ClimaAmbiente.EstadoDia.NOITE
	return false


func deve_aquecer_casa_antes_dormir() -> bool:
	if not exigir_lareira_acesa_para_dormir or evento_madrugada_ativo or dia_atual == 3:
		return false
	return esta_de_noite() and not lareira_acesa


func registrar_coleta_lenha_lareira() -> void:
	jogador_com_lenha = true
	mostrar_pensamento("Peguei a lenha. Agora vou colocar na lareira e acender o fogo.", 3.5)
	atualizar_hud()
	status_temporario.emit("Acenda a lareira.")


func registrar_lareira_acesa() -> void:
	lareira_acesa = true
	jogador_com_lenha = false
	if _fila_tarefas_ativa.has("acender_lareira") and not esta_tarefa_concluida("acender_lareira"):
		concluir_tarefa("acender_lareira")
		return
	mostrar_pensamento("O fogo pegou... A casa já está esquentando. Agora posso dormir.", 3.5)
	atualizar_hud()
	status_temporario.emit("Vá dormir na cama.")


func obter_no_tarefa(id_tarefa: String) -> Node3D:
	if id_tarefa.is_empty() or get_tree() == null:
		return null
	for no in get_tree().get_nodes_in_group("tarefas"):
		if no == null or not is_instance_valid(no) or not (no is Node3D):
			continue
		if "id_tarefa" in no and str(no.get("id_tarefa")) == id_tarefa:
			return no as Node3D
	return null


func obter_nome_tarefa(id_tarefa: String) -> String:
	if id_tarefa.is_empty():
		return ""
	var no := obter_no_tarefa(id_tarefa)
	if no != null:
		if "nome_exibicao" in no and not str(no.get("nome_exibicao")).is_empty():
			return str(no.get("nome_exibicao"))
		if "prompt_interacao" in no and not str(no.get("prompt_interacao")).is_empty():
			return str(no.get("prompt_interacao"))
	if NOMES_TAREFAS_PADRAO.has(id_tarefa):
		return str(NOMES_TAREFAS_PADRAO[id_tarefa])
	return id_tarefa.replace("_", " ").capitalize()


func obter_nome_tarefa_atual() -> String:
	return obter_nome_tarefa(obter_id_tarefa_atual())


func obter_lista_tarefas_ordenadas() -> Array[Dictionary]:
	var resultado: Array[Dictionary] = []
	var ids_processados: Dictionary = {}
	var ordem_livre := tarefas_em_ordem_livre()
	var id_ativo := "" if ordem_livre else (obter_id_tarefa_atual() if _tarefas_liberadas else "")

	for id_t in _fila_tarefas_ativa:
		ids_processados[id_t] = true
		var no := obter_no_tarefa(id_t)
		var feita := bool(_tarefas_concluidas_ids.get(id_t, false))
		if no != null:
			if "concluida" in no and bool(no.get("concluida")):
				feita = true
			elif "ja_usado" in no and bool(no.get("ja_usado")):
				feita = true
			elif "lareira_acesa" in no and bool(no.get("lareira_acesa")):
				feita = true
		var eh_ativa := (not ordem_livre) and _tarefas_liberadas and not feita and id_t == id_ativo
		var bloqueada := (not feita) and (not _tarefas_liberadas or (not ordem_livre and not eh_ativa))
		resultado.append({
			"id": id_t,
			"nome": obter_nome_tarefa(id_t),
			"concluida": feita,
			"ativa": eh_ativa,
			"bloqueada": bloqueada
		})

	if get_tree() != null and (not exigir_ordem_tarefas or _fila_tarefas_ativa.is_empty()):
		for no in get_tree().get_nodes_in_group("tarefas"):
			if not is_instance_valid(no):
				continue
			var id_no := str(no.get("id_tarefa")) if ("id_tarefa" in no) else ""
			if (id_no == "abastecer_comedouro" or id_no == "construir_janela" or id_no == "montar_armadilha_urso" or id_no == "acender_lareira") and dia_atual != 2:
				continue
			if (id_no in ["inspecionar_armadilha_dia3", "limpar_ferramentas_poco", "alimentar_animais_dia3", "sintonizar_radio_tarde"]) and dia_atual < 3:
				continue
			if (id_no in ["pegar_foice", "rocar_mato", "pegar_machado", "cortar_lenha", "regar_horta", "consertar_cerca", "consertar_caixa_agua", "alimentar_gado"]) and dia_atual >= 3:
				continue
			if (id_no in ["pegar_foice", "rocar_mato", "pegar_machado", "regar_horta", "consertar_cerca", "consertar_caixa_agua", "alimentar_gado"]) and dia_atual >= 2:
				continue
			if not id_no.is_empty() and ids_processados.has(id_no):
				continue
			var nome := str(no.name)
			if "nome_exibicao" in no and not str(no.get("nome_exibicao")).is_empty():
				nome = str(no.get("nome_exibicao"))
			elif "prompt_interacao" in no and not str(no.get("prompt_interacao")).is_empty():
				nome = str(no.get("prompt_interacao"))
			var feita := false
			if "concluida" in no:
				feita = bool(no.get("concluida"))
			elif "ja_usado" in no:
				feita = bool(no.get("ja_usado"))
			resultado.append({
				"id": id_no,
				"nome": nome,
				"concluida": feita,
				"ativa": false,
				"bloqueada": false
			})

	return resultado


func verificar_permissao_tarefa(id_tarefa: String, mostrar_feedback: bool = true) -> bool:
	if pode_ignorar_ordem_tarefas_debug():
		if not id_tarefa.is_empty() and bool(_tarefas_concluidas_ids.get(id_tarefa, false)):
			return false
		return true

	if not _tarefas_liberadas:
		if mostrar_feedback and DisplayServer.get_name() != "headless":
			var tecla_caderno := "[View]" if (usando_controle or usando_controle_global) else "[X]"
			var msg_bloq := "Preciso ouvir o boletim matinal no rádio primeiro." if _aguardando_boletim_dia2 else ("Preciso abrir o caderno %s para ver o que fazer primeiro." % tecla_caderno)
			_mostrar_pensamento_bloqueio(msg_bloq)
		return false

	if tarefas_em_ordem_livre() or _fila_tarefas_ativa.is_empty():
		if not id_tarefa.is_empty() and bool(_tarefas_concluidas_ids.get(id_tarefa, false)):
			return false
		return true

	if id_tarefa.is_empty() or not _fila_tarefas_ativa.has(id_tarefa):
		return true

	if bool(_tarefas_concluidas_ids.get(id_tarefa, false)):
		return false

	var id_ativo := obter_id_tarefa_atual()
	if id_tarefa == id_ativo:
		return true

	if mostrar_feedback:
		var agora_ms := Time.get_ticks_msec()
		if agora_ms - _ultimo_pensamento_bloqueio_ms >= 900:
			_ultimo_pensamento_bloqueio_ms = agora_ms
			var msg_bloqueio := "Melhor fazer uma coisa de cada vez... preciso ver o que está marcado primeiro."
			mostrar_pensamento(msg_bloqueio, 3.0, true)
			status_temporario.emit(msg_bloqueio)
	return false


func _mostrar_pensamento_bloqueio(texto: String) -> void:
	var agora_ms := Time.get_ticks_msec()
	if agora_ms - _ultimo_pensamento_bloqueio_ms >= 900:
		_ultimo_pensamento_bloqueio_ms = agora_ms
		mostrar_pensamento(texto, 3.0, true)


func _avancar_indice_para_proxima_pendente() -> void:
	if _fila_tarefas_ativa.is_empty():
		_indice_tarefa_atual = 0
		return
	for i in range(_fila_tarefas_ativa.size()):
		var id_i := _fila_tarefas_ativa[i]
		if not bool(_tarefas_concluidas_ids.get(id_i, false)):
			_indice_tarefa_atual = i
			return
	_indice_tarefa_atual = _fila_tarefas_ativa.size()


func _garantir_raio_localizador() -> Node3D:
	if raio_localizador != null and is_instance_valid(raio_localizador):
		return raio_localizador
	if get_tree() != null:
		var existente := get_tree().get_first_node_in_group("raio_localizador") as Node3D
		if existente != null and is_instance_valid(existente):
			raio_localizador = existente
			return raio_localizador
		var cena := get_tree().current_scene
		if cena != null:
			var encontrado := cena.find_child("RaioLocalizador", true, false) as Node3D
			if encontrado != null:
				raio_localizador = encontrado
				return raio_localizador
			raio_localizador = RAIO_LOCALIZADOR_SCRIPT.new()
			raio_localizador.name = "RaioLocalizador"
			cena.add_child(raio_localizador)
			return raio_localizador
	return null


func obter_raio_localizador() -> Node3D:
	return _garantir_raio_localizador()


func resetar_estado_rega() -> void:
	regador_testado = false
	jogador_com_balde = false
	balde_com_agua = false
	plantas_regadas = false
	jogador_com_trigo = false
	comedouro_abastecido = false
	jogador_com_tabuas = false
	janela_fechada = false
	jogador_com_armadilha = false
	armadilha_montada = false
	jogador_com_ferramentas_sujas = false
	ferramentas_lavadas = false
	radio_chiado_tarde_ativo = false
	radio_tarde_checado = false


func atualizar_alvo_raio_localizador() -> void:
	_atualizar_raio_localizador()


func _obter_alvo_dinamico_tarefa(id_t: String) -> Node3D:
	var alvo := obter_no_tarefa(id_t)
	if alvo != null and alvo.has_method("obter_alvo_raio_localizador"):
		var alvo_dinamico: Node3D = alvo.obter_alvo_raio_localizador() as Node3D
		if alvo_dinamico != null:
			alvo = alvo_dinamico
	return alvo


func _escolher_no_mais_proximo(candidatos: Array[Node3D], jogador: Node3D) -> Node3D:
	if candidatos.is_empty():
		return null
	if jogador == null or not is_instance_valid(jogador) or not jogador.is_inside_tree():
		return candidatos[0]
	var pos_p := jogador.global_position
	var melhor: Node3D = null
	var menor_dist_sq := INF
	for c in candidatos:
		if c == null or not is_instance_valid(c):
			continue
		var pos_c := c.global_position if c.is_inside_tree() else c.position
		var d_sq := pos_p.distance_squared_to(pos_c)
		if d_sq < menor_dist_sq:
			menor_dist_sq = d_sq
			melhor = c
	return melhor if melhor != null else candidatos[0]


func _resolver_alvo_raio_modo_livre() -> Node3D:
	if _fila_tarefas_ativa.is_empty():
		return null

	var jogador := get_tree().get_first_node_in_group("player") as Node3D if get_tree() != null else null

	# Prioridade 1: Quando o jogador já pegou um item-chave (tábuas, armadilha, trigo ou lenha),
	# aponta imediatamente para o destino daquele item (janela, quintal, comedouro ou lareira).
	var alvos_entrega: Array[Node3D] = []
	var entrega_map := {
		"construir_janela": jogador_com_tabuas and not janela_fechada,
		"montar_armadilha_urso": jogador_com_armadilha and not armadilha_montada,
		"abastecer_comedouro": jogador_com_trigo and not comedouro_abastecido,
		"alimentar_animais_dia3": jogador_com_trigo and not comedouro_abastecido,
		"limpar_ferramentas_poco": jogador_com_ferramentas_sujas and not ferramentas_lavadas,
		"acender_lareira": jogador_com_lenha and not lareira_acesa
	}
	for id_entrega in entrega_map.keys():
		if bool(entrega_map[id_entrega]) and _fila_tarefas_ativa.has(id_entrega) and not esta_tarefa_concluida(id_entrega):
			var alvo_ent := _obter_alvo_dinamico_tarefa(id_entrega)
			if alvo_ent != null:
				alvos_entrega.append(alvo_ent)

	if not alvos_entrega.is_empty():
		return _escolher_no_mais_proximo(alvos_entrega, jogador)

	# Prioridade 2: Tarefa pendente mais próxima do jogador
	var aguardar_externas_dia3 := dia_atual >= 3 and _fila_tarefas_ativa.has("sintonizar_radio_tarde") and not todas_tarefas_externas_dia3_concluidas()
	var candidatos: Array[Node3D] = []
	for id_t in _fila_tarefas_ativa:
		if esta_tarefa_concluida(id_t):
			continue
		if aguardar_externas_dia3 and id_t == "sintonizar_radio_tarde":
			continue
		var no_t := obter_no_tarefa(id_t)
		if no_t != null:
			if "concluida" in no_t and bool(no_t.get("concluida")):
				continue
			if "ja_usado" in no_t and bool(no_t.get("ja_usado")):
				continue
		var alvo_t := _obter_alvo_dinamico_tarefa(id_t)
		if alvo_t != null:
			candidatos.append(alvo_t)

	if candidatos.is_empty():
		return null
	return _escolher_no_mais_proximo(candidatos, jogador)


func _atualizar_raio_localizador() -> void:
	var raio := _garantir_raio_localizador()
	if raio == null:
		return
	if evento_madrugada_dia2_ativo:
		raio.desativar()
		return
	if jogo_encerrado or em_pesadelo or evento_madrugada_ativo or not _tarefas_liberadas or tarefas_concluidas >= tarefas_totais:
		raio.desativar()
		return
	var alvo: Node3D = null
	if tarefas_em_ordem_livre():
		alvo = _resolver_alvo_raio_modo_livre()
	else:
		var id_atual := obter_id_tarefa_atual()
		if not id_atual.is_empty():
			alvo = _obter_alvo_dinamico_tarefa(id_atual)
	if alvo != null:
		if not (raio.esta_ativo() and raio.obter_alvo_atual() == alvo):
			raio.ativar_em_alvo(alvo)
	else:
		raio.desativar()


func todas_tarefas_externas_dia3_concluidas() -> bool:
	for id_ext in ["inspecionar_armadilha_dia3", "limpar_ferramentas_poco", "alimentar_animais_dia3"]:
		if _fila_tarefas_ativa.has(id_ext) and not esta_tarefa_concluida(id_ext):
			return false
	return true


func progredir_tarefa(id_tarefa: String = "", _quantidade: int = 1) -> void:
	concluir_tarefa(id_tarefa)


func concluir_tarefa(id_tarefa: String = "") -> void:
	if jogo_encerrado:
		return

	var id_efetivo := id_tarefa
	if id_efetivo.is_empty() and not _fila_tarefas_ativa.is_empty():
		id_efetivo = obter_id_tarefa_atual()

	if not id_efetivo.is_empty():
		if not _fila_tarefas_ativa.is_empty() and not _fila_tarefas_ativa.has(id_efetivo):
			return
		if bool(_tarefas_concluidas_ids.get(id_efetivo, false)):
			return
		_tarefas_concluidas_ids[id_efetivo] = true
		_avancar_indice_para_proxima_pendente()

	tarefas_concluidas += 1
	tarefas_concluidas_rodada += 1
	_tempo_sem_progresso = 0.0
	_dica_inatividade_exibida = false
	_atualizar_raio_localizador()
	atualizar_hud()

	if not tarefas_em_ordem_livre() and not _fila_tarefas_ativa.is_empty() and tarefas_concluidas < tarefas_totais:
		var proximo_id := obter_id_tarefa_atual()
		if not proximo_id.is_empty():
			tarefa_ativa_alterada.emit(proximo_id, _indice_tarefa_atual, _fila_tarefas_ativa.size())

	if tarefas_concluidas >= tarefas_totais:
		if modo_noturno == ModoNoturno.NENHUM:
			modo_noturno = ModoNoturno.VIGILIA_DOMESTICA
		iniciar_evento_terror()
		if dia_atual >= 3:
			_ativar_silhueta_discreta_dia3()
		if DisplayServer.get_name() != "headless" and id_efetivo != "sintonizar_radio_tarde":
			mostrar_pensamento("Escureceu rápido demais... Não devo ficar aqui fora. Preciso ir dormir.", 4.0)
	else:
		if DisplayServer.get_name() != "headless":
			var msg_p := "Menos uma coisa para fazer."
			match id_efetivo:
				"pegar_foice":
					msg_p = "Agora posso limpar aquela plantação lá fora."
				"rocar_mato":
					msg_p = "A lavoura está limpa. Menos uma coisa para fazer."
				"pegar_machado":
					msg_p = "Com esse machado posso rachar a lenha no cepo do quintal."
				"cortar_lenha":
					msg_p = "Lenha pronta para a noite."
				"regar_horta":
					msg_p = "Plantas regadas."
				"abastecer_comedouro":
					msg_p = "Comedouro abastecido. Pelo menos os animais estão alimentados."
				"construir_janela":
					msg_p = ""
				"montar_armadilha_urso":
					msg_p = ""
				"inspecionar_armadilha_dia3":
					msg_p = ""
				"limpar_ferramentas_poco":
					msg_p = ""
				"alimentar_animais_dia3":
					msg_p = ""
				"sintonizar_radio_tarde":
					msg_p = ""
				"acender_lareira":
					msg_p = "O fogo pegou... A casa já está aquecida para a noite."
				"consertar_cerca":
					msg_p = "A cerca está firme de novo."
			if not msg_p.is_empty():
				mostrar_pensamento(msg_p, 3.0)
		var entardecer_dia3 := (
			dia_atual >= 3
			and _fila_tarefas_ativa.has("sintonizar_radio_tarde")
			and todas_tarefas_externas_dia3_concluidas()
			and not esta_tarefa_concluida("sintonizar_radio_tarde")
		)
		if entardecer_dia3:
			if horario_atual == 0:
				horario_atual = 1
				if environment_noite and environment_noite.has_method("mudar_horario"):
					environment_noite.mudar_horario(1, _obter_duracao_transicao_clima())
				_processar_desbloqueio_lanterna_horario(1)
				horario_alterado.emit(1)
				tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)
			if not radio_chiado_tarde_ativo:
				radio_chiado_tarde_ativo = true
				if radio != null and radio.has_method("iniciar_chiado_tarde_dia3"):
					radio.iniciar_chiado_tarde_dia3()
			_atualizar_raio_localizador()
			atualizar_hud()
		elif tarefas_totais >= 2 and tarefas_concluidas == tarefas_totais - 1 and horario_atual == 0:
			horario_atual = 1
			if environment_noite and environment_noite.has_method("mudar_horario"):
				environment_noite.mudar_horario(1, _obter_duracao_transicao_clima())
			_processar_desbloqueio_lanterna_horario(1)
			horario_alterado.emit(1)
			tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)


func atualizar_hud() -> void:
	var msg: String
	if evento_madrugada_dia2_ativo:
		msg = ""
		if get_tree() != null:
			var hud_m2 := get_tree().get_first_node_in_group("hud_principal")
			if hud_m2 != null and hud_m2.has_method("definir_modo_madrugada2_minimalista"):
				hud_m2.definir_modo_madrugada2_minimalista(true)
	elif evento_madrugada_ativo:
		var estado_madrugada := _obter_estado_portas_dormir()
		if estado_madrugada["entrada_aberta"]:
			msg = "Verifique a corrente de ar e feche a porta de entrada."
		elif estado_madrugada["quarto_aberta"]:
			msg = _mensagem_portas_abertas(estado_madrugada)
		else:
			msg = "Porta fechada. Volte para a cama e durma."
	elif _aguardando_boletim_dia2:
		msg = "Ouça o boletim matinal no rádio."
	elif intro_dia1 != null and intro_dia1.esta_ativa_no_dia_1():
		match intro_dia1.etapa_atual:
			IntroDia1Controller.Etapa.AGUARDANDO_PILULAS:
				msg = "Tome sua medicação para começar o dia."
			IntroDia1Controller.Etapa.AGUARDANDO_RADIO:
				msg = "Ouça o boletim matinal no rádio."
			_:
				var tecla_caderno_intro := "[View]" if (usando_controle or usando_controle_global) else "[X]"
				msg = "Abra o caderno de tarefas %s para ver o primeiro afazer." % tecla_caderno_intro
	elif tarefas_concluidas >= tarefas_totais:
		if precisa_aquecer and not lareira_acesa:
			msg = "Acenda a lareira." if jogador_com_lenha else "Pegue lenha e acenda a lareira."
		else:
			var estado_portas := _obter_estado_portas_dormir()
			if estado_portas["entrada_aberta"] or estado_portas["quarto_aberta"]:
				msg = _mensagem_portas_abertas(estado_portas)
			elif precisa_aquecer and lareira_acesa:
				msg = "Vá dormir na cama."
			else:
				msg = "A noite caiu. Volte para dentro de casa e vá dormir."
	else:
		if tarefas_em_ordem_livre() and dia_atual >= 2:
			if jogador_com_ferramentas_sujas and not ferramentas_lavadas:
				msg = "Lave as ferramentas manchadas no poço velho. (%d/%d)" % [tarefas_concluidas, tarefas_totais]
			elif jogador_com_trigo and not comedouro_abastecido:
				if dia_atual >= 3:
					msg = "Verifique e abasteça o comedouro no celeiro. (%d/%d)" % [tarefas_concluidas, tarefas_totais]
				else:
					msg = "Abasteça o comedouro dos animais no celeiro. (%d/%d)" % [tarefas_concluidas, tarefas_totais]
			elif jogador_com_tabuas and not janela_fechada:
				msg = "Vá até a janela aberta da casa e pregue as tábuas. (%d/%d)" % [tarefas_concluidas, tarefas_totais]
			elif jogador_com_armadilha and not armadilha_montada:
				msg = "Monte a armadilha de urso no quintal perto da passagem. (%d/%d)" % [tarefas_concluidas, tarefas_totais]
			elif jogador_com_lenha and not lareira_acesa and dia_atual == 2:
				msg = "Acenda a lareira dentro de casa. (%d/%d)" % [tarefas_concluidas, tarefas_totais]
			elif dia_atual >= 3 and radio_chiado_tarde_ativo and not radio_tarde_checado:
				msg = "Cheque o rádio chiando na sala antes de anoitecer. (%d/%d)" % [tarefas_concluidas, tarefas_totais]
			else:
				msg = "Tarefas do Dia %d (%d/%d) — Ordem livre [X]" % [dia_atual, tarefas_concluidas, tarefas_totais]
		else:
			var id_atual_hud := obter_id_tarefa_atual()
			if id_atual_hud == "abastecer_comedouro":
				if not jogador_com_trigo:
					msg = "Pegue o trigo colhido do dia anterior para alimentar os animais."
				else:
					msg = "Abasteça o comedouro dos animais no celeiro."
			elif id_atual_hud == "construir_janela":
				if not jogador_com_tabuas:
					msg = "Pegue tábuas de madeira no paiol para fechar a janela aberta da casa."
				else:
					msg = "Vá até a janela aberta da casa e pregue as tábuas."
			elif id_atual_hud == "montar_armadilha_urso":
				if not jogador_com_armadilha:
					msg = "Pegue a armadilha de urso no paiol para proteger o terreno."
				else:
					msg = "Monte a armadilha de urso no quintal perto da passagem."
			elif id_atual_hud == "cortar_lenha" and dia_atual >= 2:
				var p_hud := get_tree().get_first_node_in_group("player") if get_tree() != null else null
				if p_hud != null and ("tem_machado" in p_hud) and not bool(p_hud.get("tem_machado")):
					msg = "Pegue o machado no paiol para cortar lenha."
				else:
					msg = "Corte lenha no cepo do quintal."
			elif id_atual_hud == "acender_lareira":
				if not jogador_com_lenha:
					msg = "Pegue lenha no quintal para acender a lareira."
				else:
					msg = "Acenda a lareira dentro de casa."
			else:
				var nome_atual := obter_nome_tarefa_atual()
				if not nome_atual.is_empty():
					msg = "Tarefa (%d/%d): %s" % [mini(tarefas_concluidas + 1, tarefas_totais), tarefas_totais, nome_atual]
				else:
					msg = "Tarefas da Fazenda (%d/%d)" % [tarefas_concluidas, tarefas_totais]

	if label_tarefas:
		label_tarefas.text = msg
	if not evento_madrugada_dia2_ativo and get_tree() != null:
		var hud_padrao := get_tree().get_first_node_in_group("hud_principal")
		if hud_padrao != null and hud_padrao.has_method("definir_modo_madrugada2_minimalista"):
			hud_padrao.definir_modo_madrugada2_minimalista(false)

	tarefas_atualizadas.emit(tarefas_concluidas, tarefas_totais, msg)


func iniciar_evento_madrugada(mover_para_cama: bool = true) -> void:
	_transicao_fim_dia_em_andamento = false
	evento_madrugada_ativo = true
	horario_atual = 2
	_radio_iniciado_no_dia = true
	_pensamento_inicial_pendente = ""
	_desativar_ameacas_e_eventos_noite()
	_fechar_interfaces_modais()

	if mover_para_cama and get_tree() != null:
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
	_processar_desbloqueio_lanterna_horario(2)
	horario_alterado.emit(2)

	var porta := _obter_porta_principal()
	if porta != null and porta.has_method("definir_aberta_instantaneo"):
		porta.definir_aberta_instantaneo(true)
	elif porta != null and ("esta_aberta" in porta):
		porta.esta_aberta = true

	if radio != null and radio.has_method("tocar_transmissao_madrugada"):
		radio.tocar_transmissao_madrugada()

	_atualizar_raio_localizador()
	atualizar_hud()
	_etapa_narrativa_madrugada = 0
	_tempo_acordou_madrugada_ms = Time.get_ticks_msec()
	_tempo_ultima_etapa_madrugada_ms = _tempo_acordou_madrugada_ms
	_player_na_sala_madrugada = false
	_player_perto_porta_madrugada = false
	_porta_na_tela_madrugada = false
	_fala_madrugada_acordou_disparada = false
	_fala_madrugada_porta_aberta_disparada = false
	_fala_madrugada_sem_arrombamento_disparada = false
	_fala_madrugada_vento_disparada = false
	_configurar_gatilhos_madrugada_porta()
	if not _fala_madrugada_acordou_disparada:
		_fala_madrugada_acordou_disparada = true
		mostrar_pensamento("Que frio é esse...? Tem uma corrente de ar vindo da sala.", 4.5)


func ao_fechar_porta_madrugada() -> void:
	if evento_madrugada_dia2_ativo:
		if controlador_madrugada_dia2 != null and controlador_madrugada_dia2.has_method("notificar_porta_fechada_madrugada"):
			controlador_madrugada_dia2.notificar_porta_fechada_madrugada(_obter_porta_principal())
		atualizar_hud()
		return
	if not evento_madrugada_ativo:
		return
	if not _existem_portas_abertas():
		_etapa_narrativa_madrugada = 3
		_desativar_gatilhos_madrugada()
		if not _fala_madrugada_vento_disparada:
			_fala_madrugada_vento_disparada = true
			mostrar_pensamento("Deve ter sido só o vento forte da madrugada que empurrou o trinco. É isso... foi só o vento. Preciso voltar a dormir.", 4.8)
	atualizar_hud()


func _configurar_gatilhos_madrugada_porta() -> void:
	var porta := _obter_porta_principal()
	if porta == null or not is_instance_valid(porta) or not (porta is Node3D):
		return
	var porta_3d := porta as Node3D

	# 1. Notificador visual na porta de entrada para detectar quando o jogador olhar para a porta aberta
	if _notificador_porta_madrugada == null or not is_instance_valid(_notificador_porta_madrugada):
		_notificador_porta_madrugada = porta_3d.get_node_or_null("NotificadorPortaMadrugada") as VisibleOnScreenNotifier3D
	if _notificador_porta_madrugada == null:
		_notificador_porta_madrugada = VisibleOnScreenNotifier3D.new()
		_notificador_porta_madrugada.name = "NotificadorPortaMadrugada"
		_notificador_porta_madrugada.aabb = AABB(Vector3(-0.6, -1.0, -0.4), Vector3(1.2, 2.2, 0.8))
		porta_3d.add_child(_notificador_porta_madrugada)
		_notificador_porta_madrugada.screen_entered.connect(func() -> void: _porta_na_tela_madrugada = true)
		_notificador_porta_madrugada.screen_exited.connect(func() -> void: _porta_na_tela_madrugada = false)
	_porta_na_tela_madrugada = _notificador_porta_madrugada.is_on_screen()

	# 2. Area3D na saída do quarto / sala para perceber a porta aberta ao entrar na sala
	var pos_sala := porta_3d.global_position + Vector3(0.0, 0.0, -2.8)
	var casa := get_tree().current_scene.get_node_or_null("Casa _final-col") as Node3D if (get_tree() != null and get_tree().current_scene != null) else null
	if casa != null:
		var dir_interior := casa.global_position - porta_3d.global_position
		dir_interior.y = 0.0
		if dir_interior.length_squared() > 0.01:
			pos_sala = porta_3d.global_position + dir_interior.normalized() * 2.8
	if _area_sala_madrugada == null or not is_instance_valid(_area_sala_madrugada):
		_area_sala_madrugada = _criar_area_gatilho_madrugada("AreaSalaPortaMadrugada", 2.6, pos_sala)
		_area_sala_madrugada.body_entered.connect(func(body: Node3D) -> void:
			if body != null and body.is_in_group("player"):
				_player_na_sala_madrugada = true
		)
	else:
		_area_sala_madrugada.global_position = pos_sala
		_area_sala_madrugada.monitoring = true

	# 3. Area3D próxima à porta de entrada para checar a ausência de arrombamento
	if _area_aprox_porta_madrugada == null or not is_instance_valid(_area_aprox_porta_madrugada):
		_area_aprox_porta_madrugada = _criar_area_gatilho_madrugada("AreaAproximacaoPortaMadrugada", 2.15, porta_3d.global_position)
		_area_aprox_porta_madrugada.body_entered.connect(func(body: Node3D) -> void:
			if body != null and body.is_in_group("player"):
				_player_perto_porta_madrugada = true
		)
	else:
		_area_aprox_porta_madrugada.global_position = porta_3d.global_position
		_area_aprox_porta_madrugada.monitoring = true


func _criar_area_gatilho_madrugada(nome_area: String, raio: float, pos_global: Vector3) -> Area3D:
	var area := Area3D.new()
	area.name = nome_area
	area.collision_layer = 0
	area.collision_mask = 0xFFFFFFFF
	area.monitorable = false
	area.monitoring = true
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var esfera := SphereShape3D.new()
	esfera.radius = raio
	col.shape = esfera
	area.add_child(col)
	var pai: Node = get_tree().current_scene if (get_tree() != null and get_tree().current_scene != null) else self
	pai.add_child(area)
	area.global_position = pos_global
	return area


func _desativar_gatilhos_madrugada() -> void:
	if _area_sala_madrugada != null and is_instance_valid(_area_sala_madrugada):
		_area_sala_madrugada.monitoring = false
	if _area_aprox_porta_madrugada != null and is_instance_valid(_area_aprox_porta_madrugada):
		_area_aprox_porta_madrugada.monitoring = false
	_porta_na_tela_madrugada = false
	_player_na_sala_madrugada = false
	_player_perto_porta_madrugada = false


func _processar_gatilhos_madrugada() -> void:
	if not evento_madrugada_ativo or evento_madrugada_dia2_ativo or jogo_encerrado or em_pesadelo or _etapa_narrativa_madrugada >= 2:
		return
	var porta := _obter_porta_principal()
	if porta == null or not is_instance_valid(porta) or not (porta is Node3D):
		return
	if ("esta_aberta" in porta) and not bool(porta.esta_aberta):
		return
	var player_node := get_tree().get_first_node_in_group("player") as Node3D if get_tree() != null else null
	if player_node == null:
		return

	var porta_3d := porta as Node3D
	var dist_xz := Vector2(player_node.global_position.x, player_node.global_position.z).distance_to(
		Vector2(porta_3d.global_position.x, porta_3d.global_position.z)
	)
	if not _player_na_sala_madrugada and _area_sala_madrugada != null and is_instance_valid(_area_sala_madrugada) and _area_sala_madrugada.monitoring:
		if _area_sala_madrugada.overlaps_body(player_node) or Vector2(player_node.global_position.x, player_node.global_position.z).distance_to(Vector2(_area_sala_madrugada.global_position.x, _area_sala_madrugada.global_position.z)) <= 2.4:
			_player_na_sala_madrugada = true
	if not _player_perto_porta_madrugada and _area_aprox_porta_madrugada != null and is_instance_valid(_area_aprox_porta_madrugada) and _area_aprox_porta_madrugada.monitoring:
		if _area_aprox_porta_madrugada.overlaps_body(player_node) or dist_xz <= 2.15:
			_player_perto_porta_madrugada = true
	var agora_ms := Time.get_ticks_msec()
	var tempo_desde_acordar := agora_ms - _tempo_acordou_madrugada_ms
	var olhando_porta := _porta_na_tela_madrugada
	if camera_player != null and is_instance_valid(camera_player):
		var frente_cam := Vector3(-camera_player.global_transform.basis.z.x, 0.0, -camera_player.global_transform.basis.z.z).normalized()
		var dir_porta := Vector3(porta_3d.global_position.x - camera_player.global_position.x, 0.0, porta_3d.global_position.z - camera_player.global_position.z)
		if dir_porta.length_squared() > 0.01 and frente_cam.dot(dir_porta.normalized()) >= 0.60:
			olhando_porta = true

	if _etapa_narrativa_madrugada == 0:
		if _player_na_sala_madrugada or (_player_perto_porta_madrugada and dist_xz <= 2.2) or (olhando_porta and tempo_desde_acordar >= 1800):
			_etapa_narrativa_madrugada = 1
			_tempo_ultima_etapa_madrugada_ms = agora_ms
			if not _fala_madrugada_porta_aberta_disparada:
				_fala_madrugada_porta_aberta_disparada = true
				mostrar_pensamento("A porta está aberta... Eu tenho certeza de que tranquei antes de dormir. Será que alguém entrou aqui?", 4.5)
			return

	var delay_etapa_2_ms := 0 if DisplayServer.get_name() == "headless" else 1600
	if _etapa_narrativa_madrugada == 1:
		if (_player_perto_porta_madrugada or dist_xz <= 2.15) and (agora_ms - _tempo_ultima_etapa_madrugada_ms >= delay_etapa_2_ms):
			_etapa_narrativa_madrugada = 2
			_tempo_ultima_etapa_madrugada_ms = agora_ms
			if not _fala_madrugada_sem_arrombamento_disparada:
				_fala_madrugada_sem_arrombamento_disparada = true
				mostrar_pensamento("Nada foi mexido e a fechadura não está arrombada... Ninguém entrou.", 4.5)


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
	var bloquear_intro := deve_bloquear_portas_intro()
	for porta in _coletar_portas_casa():
		if "interacao_ativa" in porta:
			porta.interacao_ativa = true
		if "bloqueada" in porta:
			porta.bloqueada = bloquear_intro and not _eh_porta_interna(porta)
		if porta.has_method("definir_aberta_instantaneo"):
			porta.definir_aberta_instantaneo(false)
		elif "esta_aberta" in porta:
			porta.esta_aberta = false


func _eh_porta_interna(porta: Node) -> bool:
	if porta == null:
		return false
	if porta.has_method("eh_porta_interna"):
		return bool(porta.eh_porta_interna())
	var ctx := _contexto_nome_porta(porta)
	return ("quarto" in ctx) or ("banheiro" in ctx) or ("001" in ctx)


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


func _posicionar_player_na_cama() -> void:
	if get_tree() == null:
		return
	var p := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if p == null:
		return
	p.velocity = Vector3.ZERO
	if ponto_acordar_cama != null:
		p.global_position = ponto_acordar_cama.global_position
	elif get_tree().current_scene != null:
		var cama_no := get_tree().current_scene.find_child("cama", true, false) as Node3D
		if cama_no != null:
			p.global_position = Vector3(cama_no.global_position.x + 1.05, 0.62, cama_no.global_position.z + 0.85)
		elif _tem_posicao_inicial_player:
			p.global_position = _posicao_inicial_player
	elif _tem_posicao_inicial_player:
		p.global_position = _posicao_inicial_player
	if "rotacao_x_camera" in p:
		p.rotacao_x_camera = 0.0
	if p.has_method("_atualizar_rotacao_camera"):
		p._atualizar_rotacao_camera()


func _ativar_silhueta_discreta_dia3() -> void:
	if get_tree() == null:
		return
	if silhueta == null or not is_instance_valid(silhueta):
		for m in get_tree().get_nodes_in_group("monstros_noturnos"):
			if m is Silhueta:
				silhueta = m as Node3D
				break
	if silhueta == null or not is_instance_valid(silhueta):
		var caminho_sil := "res://scenes/monsters/silhueta.tscn"
		if ResourceLoader.exists(caminho_sil):
			var ps := load(caminho_sil) as PackedScene
			if ps != null:
				var inst := ps.instantiate() as Node3D
				if inst != null:
					var pai := get_tree().current_scene if get_tree().current_scene != null else get_parent()
					if pai != null:
						pai.add_child(inst)
						silhueta = inst
	if silhueta == null or not is_instance_valid(silhueta):
		return

	var cam := camera_player
	if cam == null:
		var player := get_tree().get_first_node_in_group("player")
		if player != null and ("camera" in player):
			cam = player.camera
	if "camera" in silhueta and cam != null:
		silhueta.camera = cam

	if silhueta.has_method("ativar"):
		silhueta.ativar()
	if "estagio_introducao" in silhueta:
		silhueta.estagio_introducao = Silhueta.EstagioIntroducao.ETAPA_C_CICLO_NORMAL
	if "anel_atual" in silhueta:
		silhueta.anel_atual = 3
	if "tempo_limite_lanterna" in silhueta:
		silhueta.tempo_limite_lanterna = 999.0
	if silhueta.has_method("_atualizar_limites_distancia"):
		silhueta._atualizar_limites_distancia()
	silhueta.global_position = Vector3(24.0, 0.58, 25.0)
	if "altura_padrao" in silhueta:
		silhueta.altura_padrao = 0.58
	if cam != null and silhueta.has_method("_alinhar_para_alvo"):
		silhueta._alinhar_para_alvo(cam.global_position, 0.0)


func iniciar_evento_terror() -> void:
	if evento_madrugada_dia2_ativo:
		return
	print("A noite caiu...")
	horario_atual = 2
	_pensamento_inicial_pendente = ""
	if not evento_madrugada_ativo and radio:
		if radio.has_method("esta_tocando_musica_programacao") and radio.esta_tocando_musica_programacao() and radio.has_method("parar_musica_programacao_suave"):
			radio.parar_musica_programacao_suave(2.0)
		elif radio.has_method("parar_radio"):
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
	_processar_desbloqueio_lanterna_horario(2)
	horario_alterado.emit(2)
	tempo_dia_atualizado.emit(0.0, duracao_dia_efetiva, horario_atual)
	_atualizar_raio_localizador()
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
	if jogo_encerrado or em_pesadelo or _transicao_fim_dia_em_andamento:
		return
	if evento_madrugada_dia2_ativo:
		if controlador_madrugada_dia2 != null and controlador_madrugada_dia2.has_method("tentar_dormir_pela_cama"):
			controlador_madrugada_dia2.tentar_dormir_pela_cama()
		else:
			mostrar_pensamento("Não dá para voltar a dormir agora... preciso ver o que aconteceu lá fora!", 3.2)
		return
	var livre_debug := esta_interacao_livre_debug()
	if livre_debug or evento_madrugada_ativo or tarefas_concluidas >= tarefas_totais:
		if not livre_debug and not _ignorar_vigilia and deve_aquecer_casa_antes_dormir():
			precisa_aquecer = true
			mostrar_pensamento("Está frio, devo acender a lareira.", 3.5)
			atualizar_hud()
			status_temporario.emit("Pegue lenha e acenda a lareira.")
			return

		var estado_portas := _obter_estado_portas_dormir()
		if not livre_debug and (estado_portas["entrada_aberta"] or estado_portas["quarto_aberta"]):
			var aviso_portas := _mensagem_portas_abertas(estado_portas)
			if label_tarefas:
				label_tarefas.text = aviso_portas
			status_temporario.emit(aviso_portas)
			if DisplayServer.get_name() != "headless":
				mostrar_pensamento(_pensamento_portas_abertas(estado_portas), 3.2)
			await get_tree().create_timer(3.0).timeout
			if not is_instance_valid(self) or get_tree() == null or jogo_encerrado:
				return
			atualizar_hud()
			return

		var era_madrugada := evento_madrugada_ativo
		evento_madrugada_ativo = false
		_desativar_gatilhos_madrugada()
		if radio and radio.has_method("parar_radio"):
			radio.parar_radio()
		print("Você dormiu em segurança...")
		if era_madrugada:
			if gerenciador_medicamentos != null:
				gerenciador_medicamentos.limpar_efeitos_diarios()
			var dia_madrugada: int = dia_atual
			dias_sobrevividos += 1
			var novo_rec_mad: bool = false
			if _pode_persistir_save_endless():
				var reg_mad: Dictionary = RegistroEndless.registrar_progresso_noite(dias_sobrevividos, tarefas_concluidas_rodada, caminho_save_endless)
				novo_rec_mad = bool(reg_mad.get("novo_recorde", false))
			noite_sobrevivida.emit(dia_madrugada, dias_sobrevividos, novo_rec_mad)
			dia_atual += 1
			if DisplayServer.get_name() != "headless":
				_transicao_fim_dia_em_andamento = true
				_executar_transicao_fim_dia(dia_madrugada, false, "Amanhecendo — Dia %d..." % dia_atual)
			else:
				iniciar_novo_dia()
			return
		var dia_concluido: int = dia_atual
		if dia_concluido == 1 and DisplayServer.get_name() != "headless":
			_transicao_fim_dia_em_andamento = true
			_executar_transicao_fim_dia(dia_concluido, true)
			return
		if dia_concluido == 2 and not livre_debug and controlador_madrugada_dia2 != null:
			controlador_madrugada_dia2.iniciar_sequencia()
			return
		dias_sobrevividos += 1
		var novo_rec: bool = false
		if _pode_persistir_save_endless():
			var reg: Dictionary = RegistroEndless.registrar_progresso_noite(dias_sobrevividos, tarefas_concluidas_rodada, caminho_save_endless)
			novo_rec = bool(reg.get("novo_recorde", false))
		noite_sobrevivida.emit(dia_concluido, dias_sobrevividos, novo_rec)
		dia_atual += 1
		if gerenciador_medicamentos != null:
			gerenciador_medicamentos.limpar_efeitos_diarios()
		if DisplayServer.get_name() != "headless":
			_transicao_fim_dia_em_andamento = true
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
		if not is_instance_valid(self) or get_tree() == null or jogo_encerrado:
			return
		atualizar_hud()


func deve_encerrar_demo_apos_madrugada_dia2() -> bool:
	return encerrar_demo_apos_madrugada_dia2 and modo_jogo == ModoJogo.HISTORIA


func concluir_madrugada_dia2_para_dia3() -> void:
	if deve_encerrar_demo_apos_madrugada_dia2():
		executar_encerramento_demo_madrugada_dia2()
		return
	evento_madrugada_dia2_ativo = false
	_transicao_fim_dia_em_andamento = false
	var dia_concluido: int = dia_atual
	dias_sobrevividos += 1
	var novo_rec: bool = false
	if _pode_persistir_save_endless():
		var reg: Dictionary = RegistroEndless.registrar_progresso_noite(dias_sobrevividos, tarefas_concluidas_rodada, caminho_save_endless)
		novo_rec = bool(reg.get("novo_recorde", false))
	noite_sobrevivida.emit(dia_concluido, dias_sobrevividos, novo_rec)
	dia_atual = 3
	if gerenciador_medicamentos != null:
		gerenciador_medicamentos.limpar_efeitos_diarios()
	iniciar_novo_dia()


func _parar_todos_loops_sonoros_encerramento(tree: SceneTree) -> void:
	if tree == null:
		return
	for g_audio in tree.get_nodes_in_group("gerenciador_audio_mundo"):
		if g_audio != null and is_instance_valid(g_audio) and g_audio.has_method("parar_tudo_imediato"):
			g_audio.parar_tudo_imediato()
	if radio != null and is_instance_valid(radio):
		if radio.has_method("resetar_ciclo_programacao_dia"):
			radio.resetar_ciclo_programacao_dia()
		if radio.has_method("parar_radio"):
			radio.parar_radio(true)
	for lareira in tree.get_nodes_in_group("lareiras"):
		if lareira != null and is_instance_valid(lareira) and lareira.has_method("apagar_imediato"):
			lareira.apagar_imediato()
	if tree.current_scene != null:
		for node in tree.current_scene.find_children("*", "AudioStreamPlayer", true, false):
			var ap := node as AudioStreamPlayer
			if ap != null and ap.playing:
				ap.stop()
		for node3d in tree.current_scene.find_children("*", "AudioStreamPlayer3D", true, false):
			var ap3d := node3d as AudioStreamPlayer3D
			if ap3d != null and ap3d.playing:
				ap3d.stop()


func executar_encerramento_demo_madrugada_dia2() -> void:
	if _encerramento_demo_em_andamento:
		return
	_encerramento_demo_em_andamento = true
	evento_madrugada_dia2_ativo = false
	evento_madrugada_ativo = false
	_transicao_fim_dia_em_andamento = false
	jogo_encerrado = true
	Engine.time_scale = 1.0

	var tree := get_tree()
	if tree == null or tree.root == null:
		return

	if is_instance_valid(_tela_fim_demo_layer):
		_tela_fim_demo_layer.queue_free()
	_tela_fim_demo_layer = null

	# Camada preta opaca permanente com a Tela Final de Demo limpa e botão de retorno ao menu
	var layer := CanvasLayer.new()
	layer.name = "TelaFimDemoLayer"
	layer.layer = 130
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_tela_fim_demo_layer = layer

	var fundo_preto := ColorRect.new()
	fundo_preto.name = "FundoPretoFimDemo"
	fundo_preto.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fundo_preto.color = Color(0.0, 0.0, 0.0, 1.0)
	fundo_preto.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(fundo_preto)

	var centro := CenterContainer.new()
	centro.name = "CentroFimDemo"
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_PASS
	layer.add_child(centro)

	var painel := PanelContainer.new()
	painel.name = "PainelFimDemo"
	painel.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.018, 0.018, 0.022, 0.94)
	sb.border_color = Color(0.28, 0.25, 0.22, 0.72)
	sb.set_border_width_all(1)
	sb.content_margin_left = 56.0
	sb.content_margin_right = 56.0
	sb.content_margin_top = 42.0
	sb.content_margin_bottom = 42.0
	painel.add_theme_stylebox_override("panel", sb)
	painel.modulate.a = 0.0
	centro.add_child(painel)

	var vbox := VBoxContainer.new()
	vbox.name = "ConteudoFimDemo"
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	painel.add_child(vbox)

	var lbl_titulo := Label.new()
	lbl_titulo.name = "LabelTituloFimDemo"
	lbl_titulo.text = "DELUSIO"
	lbl_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_titulo.add_theme_font_size_override("font_size", 42)
	lbl_titulo.add_theme_color_override("font_color", TemaSurvivalHorror.COR_TEXTO_ATIVO)
	vbox.add_child(lbl_titulo)

	var lbl_sub := Label.new()
	lbl_sub.name = "LabelSubtituloFimDemo"
	lbl_sub.text = "FIM DA DEMONSTRAÇÃO"
	lbl_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_sub.add_theme_font_size_override("font_size", 16)
	lbl_sub.add_theme_color_override("font_color", TemaSurvivalHorror.COR_TEXTO_APAGADO)
	vbox.add_child(lbl_sub)

	var sep := HSeparator.new()
	sep.modulate = Color(1.0, 1.0, 1.0, 0.25)
	vbox.add_child(sep)

	var lbl_frase := Label.new()
	lbl_frase.name = "LabelFraseFimDemo"
	lbl_frase.text = "“Nem toda porta trancada mantém o escuro do lado de fora.”"
	lbl_frase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_frase.add_theme_font_size_override("font_size", 18)
	lbl_frase.add_theme_color_override("font_color", Color(0.84, 0.80, 0.72, 0.95))
	vbox.add_child(lbl_frase)

	var espaco := Control.new()
	espaco.custom_minimum_size = Vector2(0.0, 10.0)
	vbox.add_child(espaco)

	var btn_menu := Button.new()
	btn_menu.name = "BotaoVoltarMenuPrincipal"
	btn_menu.text = "Voltar ao Menu Principal"
	btn_menu.custom_minimum_size = Vector2(260.0, 44.0)
	btn_menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_menu.add_theme_font_size_override("font_size", 16)
	btn_menu.pressed.connect(func() -> void:
		_voltar_ao_menu_principal_fim_demo(layer)
	)
	vbox.add_child(btn_menu)

	tree.root.add_child(layer)

	# Limpa imediatamente instâncias do monstro, alertas vermelhos, vinhetas e loops sonoros
	if controlador_madrugada_dia2 != null and is_instance_valid(controlador_madrugada_dia2) and controlador_madrugada_dia2.has_method("limpar_para_fim_demo"):
		controlador_madrugada_dia2.limpar_para_fim_demo()
	_desativar_ameacas_e_eventos_noite()
	_desativar_gatilhos_madrugada()
	_fechar_interfaces_modais()
	_atualizar_raio_localizador()

	var p := tree.get_first_node_in_group("player")
	if p != null and is_instance_valid(p):
		if p.has_method("definir_controle_travado"):
			p.definir_controle_travado(true)
		if p.has_method("forcar_apagar_lanterna"):
			p.forcar_apagar_lanterna(true, false)

	var hud_node := tree.get_first_node_in_group("hud_principal")
	if hud_node == null:
		hud_node = tree.get_first_node_in_group("hud")
	if hud_node == null and tree.current_scene != null:
		hud_node = tree.current_scene.get_node_or_null("Hud")
	if hud_node != null and hud_node.has_method("limpar_efeitos_para_fim_demo"):
		hud_node.limpar_efeitos_para_fim_demo()

	_parar_todos_loops_sonoros_encerramento(tree)

	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	btn_menu.grab_focus()

	if DisplayServer.get_name() == "headless":
		painel.modulate.a = 1.0
	else:
		var tw_in := layer.create_tween()
		tw_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw_in.tween_property(painel, "modulate:a", 1.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _voltar_ao_menu_principal_fim_demo(layer: CanvasLayer = null) -> void:
	var tree := get_tree()
	_restaurar_casa_global()
	if is_instance_valid(layer):
		layer.queue_free()
	elif is_instance_valid(_tela_fim_demo_layer):
		_tela_fim_demo_layer.queue_free()
	_tela_fim_demo_layer = null
	_encerramento_demo_em_andamento = false
	jogo_encerrado = false
	if tree == null:
		return
	Engine.time_scale = 1.0
	tree.paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	GameManager.definir_modo_jogo(ModoJogo.HISTORIA)
	if DisplayServer.get_name() != "headless" and ResourceLoader.exists(CENA_MENU_PRINCIPAL_PATH):
		tree.change_scene_to_file(CENA_MENU_PRINCIPAL_PATH)


func _restaurar_casa_global() -> void:
	if controlador_madrugada_dia2 != null and is_instance_valid(controlador_madrugada_dia2) and controlador_madrugada_dia2.has_method("restaurar_casa_se_oculta"):
		controlador_madrugada_dia2.restaurar_casa_se_oculta()
	if get_tree() != null:
		for casa in get_tree().get_nodes_in_group("casa_controlador"):
			if casa != null and is_instance_valid(casa):
				if casa.has_method("definir_desaparecida_madrugada"):
					casa.definir_desaparecida_madrugada(false)
				else:
					casa.process_mode = Node.PROCESS_MODE_INHERIT
					casa.visible = true


func _executar_transicao_fim_dia(dia_concluido: int, entrar_pesadelo: bool, texto_custom: String = "") -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		_transicao_fim_dia_em_andamento = false
		iniciar_novo_dia()
		return

	_transicao_fim_dia_em_andamento = true
	var layer := CanvasLayer.new()
	layer.name = "TelaPretaTransicaoLayer"
	layer.layer = 95
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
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
	tw_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_in.tween_property(rect, "color:a", 1.0, 0.7)
	tw_in.tween_property(lbl, "modulate:a", 1.0, 0.7)
	await tw_in.finished

	await tree.create_timer(2.5, true).timeout

	if modo_apenas_dia_1 and dia_concluido == 1:
		_transicao_fim_dia_em_andamento = false
		jogo_encerrado = true
		return

	if entrar_pesadelo:
		if is_instance_valid(layer):
			layer.queue_free()
		_executar_sequencia_pesadelo()
		return

	_transicao_fim_dia_em_andamento = false
	iniciar_novo_dia()
	var tw_out := tree.create_tween().set_parallel(true)
	tw_out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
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
	if radio:
		if radio.has_method("resetar_ciclo_programacao_dia"):
			radio.resetar_ciclo_programacao_dia()
		if radio.has_method("parar_radio"):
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
	tw_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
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
	tw_out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_out.tween_property(fade_rect, "color:a", 0.0, 0.7)
	await tw_out.finished

	var ctrl_pesadelo := pesadelo_inst.find_child("ControladorPesadeloDia1", true, false)
	if ctrl_pesadelo != null and ctrl_pesadelo.has_signal("pesadelo_concluido"):
		var estado := {"concluido": false}
		var on_concluido := func() -> void:
			estado["concluido"] = true
		ctrl_pesadelo.connect("pesadelo_concluido", on_concluido, CONNECT_ONE_SHOT)
		var tempo_limite := 25.0
		if "duracao_pesadelo" in ctrl_pesadelo:
			tempo_limite = maxf(10.0, float(ctrl_pesadelo.get("duracao_pesadelo")) + 10.0)
		var timer_seguranca := tree.create_timer(tempo_limite)
		while not bool(estado["concluido"]) and timer_seguranca.time_left > 0.0 and is_instance_valid(pesadelo_inst):
			await tree.process_frame
		fade_rect.color.a = 1.0
	else:
		var duracao := randf_range(maxf(5.0, duracao_pesadelo_media - 2.0), duracao_pesadelo_media + 2.0)
		await tree.create_timer(duracao).timeout

		var tw_end := tree.create_tween()
		tw_end.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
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
	tw_wake.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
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


func registrar_vigilia_janela() -> void:
	checagens_janela_vigilia += 1


func concluir_vigilia_domestica() -> void:
	vigilia_concluida = true
	tempo_vigilia_restante = 0.0
	vigilia_progresso_atualizado.emit(1.0, true, "Vigília concluída.")


# ==============================================================================
# API DE CONTROLE DO DEBUG MODE (SANDBOX LIVRE)
# ==============================================================================

func debug_definir_horario(estado: int, frac_dia: float = -1.0) -> void:
	if not esta_em_modo_debug() or jogo_encerrado or em_pesadelo:
		return
	var estado_clamped := clampi(estado, 0, 2)
	if evento_madrugada_ativo:
		evento_madrugada_ativo = false
		_desativar_gatilhos_madrugada()

	horario_atual = estado_clamped
	if estado_clamped == 2:
		tempo_dia_restante = 0.0
	else:
		var frac_efetiva := frac_dia
		if frac_efetiva < 0.0:
			frac_efetiva = 0.0 if estado_clamped == 0 else 0.75
		tempo_dia_restante = maxf(1.0, duracao_dia_efetiva * (1.0 - clampf(frac_efetiva, 0.0, 0.99)))

	var dur_transicao := 0.35 if DisplayServer.get_name() != "headless" else 0.0
	if environment_noite != null and environment_noite.has_method("mudar_horario"):
		environment_noite.mudar_horario(estado_clamped, dur_transicao)
	_processar_desbloqueio_lanterna_horario(estado_clamped)
	horario_alterado.emit(estado_clamped)
	tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)
	atualizar_hud()
	if estado_clamped == 2:
		noite_iniciada.emit()


func debug_definir_hora_dia(hora_decimal: float) -> void:
	if not esta_em_modo_debug() or jogo_encerrado or em_pesadelo:
		return
	var hora_clamped := clampf(hora_decimal, 6.0, 18.0)
	if hora_clamped >= 18.0:
		debug_definir_horario(2)
		return
	var frac := clampf((hora_clamped - 6.0) / 12.0, 0.0, 0.99)
	var estado := 1 if frac >= 0.65 else 0
	debug_definir_horario(estado, frac)


func debug_iniciar_madrugada(mover_para_cama: bool = false) -> void:
	if not esta_em_modo_debug() or jogo_encerrado or em_pesadelo:
		return
	iniciar_evento_madrugada(mover_para_cama)


func debug_definir_dia(novo_dia: int, reiniciar_dia: bool = true) -> void:
	if not esta_em_modo_debug() or jogo_encerrado or em_pesadelo:
		return
	dia_atual = maxi(1, novo_dia)
	if gerenciador_medicamentos != null:
		gerenciador_medicamentos.limpar_efeitos_diarios()
	if reiniciar_dia:
		iniciar_novo_dia()
	else:
		atualizar_hud()
		tempo_dia_atualizado.emit(tempo_dia_restante, duracao_dia_efetiva, horario_atual)


func debug_definir_ordem_livre_tarefas(ativa: bool) -> void:
	debug_ordem_livre_tarefas = ativa
	_atualizar_raio_localizador()
	atualizar_hud()


func debug_definir_interacao_livre(ativa: bool) -> void:
	debug_interacao_livre = ativa
	atualizar_hud()


func debug_destrancar_todas_portas() -> void:
	for porta in _coletar_portas_casa():
		if "bloqueada" in porta:
			porta.bloqueada = false


func debug_definir_todas_portas_abertas(abertas: bool) -> void:
	debug_destrancar_todas_portas()
	for porta in _coletar_portas_casa():
		if porta.has_method("definir_aberta_instantaneo"):
			porta.definir_aberta_instantaneo(abertas)
		elif "esta_aberta" in porta:
			porta.esta_aberta = abertas
	atualizar_hud()


func debug_concluir_proxima_tarefa() -> void:
	if not esta_em_modo_debug() or jogo_encerrado:
		return
	var id_alvo := obter_id_tarefa_atual()
	if id_alvo.is_empty():
		return
	var no := obter_no_tarefa(id_alvo)
	if no != null:
		if "concluida" in no:
			no.set("concluida", true)
		if "interacao_ativa" in no:
			no.set("interacao_ativa", false)
	concluir_tarefa(id_alvo)


func debug_concluir_todas_tarefas() -> void:
	if not esta_em_modo_debug() or jogo_encerrado:
		return
	for id_fila in _fila_tarefas_ativa:
		if bool(_tarefas_concluidas_ids.get(id_fila, false)):
			continue
		var no := obter_no_tarefa(id_fila)
		if no != null:
			if "concluida" in no:
				no.set("concluida", true)
			if "interacao_ativa" in no:
				no.set("interacao_ativa", false)
		_tarefas_concluidas_ids[id_fila] = true
		tarefas_concluidas += 1
		tarefas_concluidas_rodada += 1
	_avancar_indice_para_proxima_pendente()
	_atualizar_raio_localizador()
	atualizar_hud()


func debug_resetar_tarefas_dia() -> void:
	if not esta_em_modo_debug() or jogo_encerrado or get_tree() == null:
		return
	tarefas_concluidas = 0
	resetar_estado_rega()
	_reconstruir_fila_tarefas_dia()
	_tarefas_liberadas = true
	resetar_tarefas_na_cena()
	for item in get_tree().get_nodes_in_group("itens_coletaveis"):
		if item != null and is_instance_valid(item) and item.has_method("_ao_iniciar_novo_dia"):
			item._ao_iniciar_novo_dia(dia_atual)
	_atualizar_raio_localizador()
	atualizar_hud()


func debug_alternar_queda_energia() -> bool:
	if get_tree() == null:
		return false
	var novo_estado := false
	for casa in get_tree().get_nodes_in_group("casa_controlador"):
		if casa != null and is_instance_valid(casa) and casa.has_method("definir_queda_energia"):
			novo_estado = not bool(casa.get("queda_energia_ativa"))
			casa.definir_queda_energia(novo_estado)
	for cx in get_tree().get_nodes_in_group("caixas_fusiveis"):
		if cx != null and is_instance_valid(cx) and cx.has_method("atualizar_faiscas"):
			cx.atualizar_faiscas(1 if novo_estado else 0)
	status_temporario.emit("Queda de energia ativada (Debug)." if novo_estado else "Energia restaurada (Debug).")
	return novo_estado


func debug_definir_lareira_acesa(acesa: bool) -> void:
	if get_tree() == null:
		return
	for l in get_tree().get_nodes_in_group("lareiras"):
		if l == null or not is_instance_valid(l):
			continue
		if acesa:
			if l.has_method("_executar_interacao") and not bool(l.get("lareira_acesa")):
				l._executar_interacao(null)
		else:
			if l.has_method("_ao_iniciar_novo_dia"):
				l._ao_iniciar_novo_dia(dia_atual)
	if not acesa:
		lareira_acesa = false
		precisa_aquecer = false
		jogador_com_lenha = false
	for p in get_tree().get_nodes_in_group("pilhas_lenha"):
		if p != null and is_instance_valid(p) and not acesa and p.has_method("_ao_iniciar_novo_dia"):
			p._ao_iniciar_novo_dia(dia_atual)
	atualizar_hud()


func debug_testar_pesadelo() -> void:
	debug_disparar_pesadelo_1()


func debug_disparar_pesadelo_1() -> void:
	if not esta_em_modo_debug() or jogo_encerrado or em_pesadelo:
		return
	if controlador_madrugada_dia2 != null:
		if controlador_madrugada_dia2.esta_ativo():
			controlador_madrugada_dia2.cancelar_ou_resetar()
		elif controlador_madrugada_dia2.has_method("restaurar_casa_se_oculta"):
			controlador_madrugada_dia2.restaurar_casa_se_oculta()
	if is_instance_valid(_tela_fim_demo_layer):
		_tela_fim_demo_layer.queue_free()
	_tela_fim_demo_layer = null
	evento_madrugada_dia2_ativo = false
	evento_madrugada_ativo = false
	_desativar_gatilhos_madrugada()
	_fechar_interfaces_modais()
	if intro_dia1 != null:
		intro_dia1.encerrar_se_ativa()

	dia_atual = 1
	_reconstruir_fila_tarefas_dia()
	for id_t in _fila_tarefas_ativa:
		_tarefas_concluidas_ids[id_t] = true
	_indice_tarefa_atual = _fila_tarefas_ativa.size()
	tarefas_concluidas = tarefas_totais
	_transicao_fim_dia_em_andamento = false
	atualizar_hud()
	_executar_sequencia_pesadelo()


func debug_disparar_madrugada_1() -> void:
	if not esta_em_modo_debug() or jogo_encerrado or em_pesadelo:
		return
	if controlador_madrugada_dia2 != null:
		if controlador_madrugada_dia2.esta_ativo():
			controlador_madrugada_dia2.cancelar_ou_resetar()
		elif controlador_madrugada_dia2.has_method("restaurar_casa_se_oculta"):
			controlador_madrugada_dia2.restaurar_casa_se_oculta()
	if is_instance_valid(_tela_fim_demo_layer):
		_tela_fim_demo_layer.queue_free()
	_tela_fim_demo_layer = null
	evento_madrugada_dia2_ativo = false
	_fechar_interfaces_modais()
	if intro_dia1 != null:
		intro_dia1.encerrar_se_ativa()

	dia_atual = 1
	_reconstruir_fila_tarefas_dia()
	for id_t in _fila_tarefas_ativa:
		_tarefas_concluidas_ids[id_t] = true
	_indice_tarefa_atual = _fila_tarefas_ativa.size()
	tarefas_concluidas = tarefas_totais
	debug_destrancar_todas_portas()
	_posicionar_player_na_cama()
	iniciar_evento_madrugada(false)


func debug_disparar_madrugada_2() -> void:
	if not (esta_em_modo_debug() or OS.is_debug_build() or OS.has_feature("editor")) or em_pesadelo:
		return
	_encerramento_demo_em_andamento = false
	jogo_encerrado = false
	if is_instance_valid(_tela_fim_demo_layer):
		_tela_fim_demo_layer.queue_free()
	_tela_fim_demo_layer = null
	if controlador_madrugada_dia2 == null:
		return
	if controlador_madrugada_dia2.esta_ativo():
		controlador_madrugada_dia2.cancelar_ou_resetar()
	_restaurar_casa_global()
	evento_madrugada_ativo = false
	_desativar_gatilhos_madrugada()
	_fechar_interfaces_modais()
	if intro_dia1 != null:
		intro_dia1.encerrar_se_ativa()

	dia_atual = 2
	_reconstruir_fila_tarefas_dia()
	for id_t in _fila_tarefas_ativa:
		_tarefas_concluidas_ids[id_t] = true
	_indice_tarefa_atual = _fila_tarefas_ativa.size()
	tarefas_concluidas = tarefas_totais
	armadilha_montada = true
	janela_fechada = true
	comedouro_abastecido = true
	lareira_acesa = true

	if get_tree() != null:
		var ponto := get_tree().get_first_node_in_group("ponto_armadilha_urso")
		if ponto != null and ponto.has_method("_atualizar_estado_por_dia"):
			ponto._atualizar_estado_por_dia(2)
			ponto.armadilha_montada = true
			if ponto.has_method("_definir_armadilha_armada"):
				ponto._definir_armadilha_armada(true, false)

	controlador_madrugada_dia2.iniciar_sequencia()


func debug_ir_para_dia_3() -> void:
	if not esta_em_modo_debug() or jogo_encerrado or em_pesadelo:
		return
	if controlador_madrugada_dia2 != null:
		if controlador_madrugada_dia2.esta_ativo():
			controlador_madrugada_dia2.cancelar_ou_resetar()
		elif controlador_madrugada_dia2.has_method("restaurar_casa_se_oculta"):
			controlador_madrugada_dia2.restaurar_casa_se_oculta()
	if is_instance_valid(_tela_fim_demo_layer):
		_tela_fim_demo_layer.queue_free()
	_tela_fim_demo_layer = null
	evento_madrugada_dia2_ativo = false
	evento_madrugada_ativo = false
	_desativar_gatilhos_madrugada()
	_fechar_interfaces_modais()
	if intro_dia1 != null:
		intro_dia1.encerrar_se_ativa()
	if gerenciador_medicamentos != null:
		gerenciador_medicamentos.limpar_efeitos_diarios()

	dia_atual = 3
	iniciar_novo_dia()
	_aguardando_boletim_dia2 = false
	_tarefas_liberadas = true
	debug_destrancar_todas_portas()
	_posicionar_player_na_cama()
	_atualizar_raio_localizador()
	atualizar_hud()
	if DisplayServer.get_name() != "headless":
		mostrar_pensamento(
			"Eu... estou na cama? Eu juro que ele estava dentro da sala... Foi só outro pesadelo? Minha perna está latejando...",
			4.8
		)
	if radio != null and radio.has_method("tocar_noticia") and not _radio_iniciado_no_dia:
		_radio_iniciado_no_dia = true
		radio.tocar_noticia(3)


func debug_ativar_intro_dia1() -> void:
	if not esta_em_modo_debug() or intro_dia1 == null:
		return
	debug_permitir_intro_dia1 = true
	debug_modo_livre = false
	dia_atual = 1
	intro_dia1.etapa_atual = IntroDia1Controller.Etapa.INATIVA
	iniciar_novo_dia()


func debug_obter_pontos_teleporte() -> Array[Dictionary]:
	var pontos: Array[Dictionary] = []
	if _tem_posicao_inicial_player:
		pontos.append({"nome": "Casa (Spawn)", "pos": _posicao_inicial_player})
	if get_tree() == null or get_tree().current_scene == null:
		return pontos

	var cena := get_tree().current_scene
	var candidatos: Array[Dictionary] = [
		{"nome": "Rádio", "grupo": "radio", "offset": Vector3(0.0, 0.3, 1.3)},
		{"nome": "Lareira", "grupo": "lareiras", "offset": Vector3(0.0, 0.3, 1.4)},
		{"nome": "Janela Vigília", "grupo": "janelas_vigilia", "offset": Vector3(0.0, 0.3, 1.3)},
		{"nome": "Caixa de Fusíveis", "grupo": "caixas_fusiveis", "offset": Vector3(0.0, 0.2, 1.4)},
		{"nome": "Armário (Esconderijo)", "grupo": "esconderijos", "offset": Vector3(0.0, 0.3, 1.4)},
		{"nome": "Pilha de Lenha", "grupo": "pilhas_lenha", "offset": Vector3(0.0, 0.3, 1.8)},
		{"nome": "Paiol (Foice/Machado)", "node": "paiol", "offset": Vector3(0.0, 0.4, 2.2)},
		{"nome": "Ponto Armadilha Urso", "node": "PontoArmadilhaUrso", "offset": Vector3(0.0, 0.4, 1.8)},
		{"nome": "Lavoura (Roçar)", "node": "PlantacaoCortavel", "offset": Vector3(0.0, 0.5, 4.5)},
		{"nome": "Cepo de Lenha", "node": "CepoLenha", "offset": Vector3(0.0, 0.4, 1.8)},
		{"nome": "Horta de Abóboras", "node": "plantacao_aboboras", "offset": Vector3(0.0, 0.4, 2.5)},
		{"nome": "Cerca Quebrada", "node": "CercaQuebrada", "offset": Vector3(0.0, 0.4, 2.0)},
		{"nome": "Caixa d'Água", "node": "caixa_da_agua", "offset": Vector3(0.0, 0.4, 2.5)},
		{"nome": "Poço", "node": "Poco", "offset": Vector3(0.0, 0.4, 2.2)},
		{"nome": "Cama", "node_find": "cama", "offset": Vector3(0.0, 0.4, 1.5)}
	]

	for spec in candidatos:
		var alvo: Node3D = null
		if spec.has("grupo"):
			alvo = get_tree().get_first_node_in_group(str(spec["grupo"])) as Node3D
		elif spec.has("node"):
			alvo = cena.get_node_or_null(str(spec["node"])) as Node3D
		elif spec.has("node_find"):
			alvo = cena.find_child(str(spec["node_find"]), true, false) as Node3D

		if alvo != null and is_instance_valid(alvo):
			var off := spec.get("offset", Vector3(0.0, 0.4, 1.6)) as Vector3
			var pos_final := alvo.global_position + alvo.global_transform.basis * off
			pos_final.y = maxf(alvo.global_position.y + 0.3, 0.6)
			pontos.append({"nome": str(spec["nome"]), "pos": pos_final})

	return pontos
