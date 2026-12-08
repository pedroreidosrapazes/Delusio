class_name IntroDia1Controller
extends Node

## Controlador da sequência de introdução interativa do Dia 1 em Delusio.
## Fluxo: Despertar/Pílulas -> Dica WASD/Shift -> Portas bloqueadas até fim do rádio
## -> Pensamento "Hora de começar o dia." -> Tutorial interativo do Caderno [X].

enum Etapa {
	INATIVA = 0,
	AGUARDANDO_PILULAS = 1,
	AGUARDANDO_RADIO = 2,
	PENSAMENTO_COMECAR_DIA = 3,
	TUTORIAL_ABRIR_CADERNO = 4,
	TUTORIAL_FECHAR_CADERNO = 5,
	CONCLUIDA = 6
}

signal etapa_alterada(nova_etapa: int)
signal introducao_concluida()

const DURACAO_MOVIMENTO_NECESSARIA: float = 2.0
const DURACAO_MAXIMA_DICA_MOVIMENTO: float = 6.0
const DURACAO_PENSAMENTO_COMECAR: float = 3.5

var etapa_atual: Etapa = Etapa.INATIVA
var _dica_movimento_ativa: bool = false
var _tempo_movimento_acumulado: float = 0.0
var _tempo_dica_movimento_total: float = 0.0
var _tempo_pensamento_restante: float = 0.0
var _sinais_ui_conectados: bool = false
var _sinal_radio_conectado: bool = false
var _forcar_headless: bool = false


func _ready() -> void:
	set_process(false)


func esta_ativa_no_dia_1() -> bool:
	return etapa_atual != Etapa.INATIVA and etapa_atual != Etapa.CONCLUIDA


func deve_bloquear_portas() -> bool:
	return etapa_atual in [Etapa.AGUARDANDO_PILULAS, Etapa.AGUARDANDO_RADIO]


func foi_concluida() -> bool:
	return etapa_atual == Etapa.CONCLUIDA


func iniciar_introducao(forcar_em_headless: bool = false) -> void:
	_forcar_headless = forcar_em_headless
	if DisplayServer.get_name() == "headless" and not _forcar_headless:
		etapa_atual = Etapa.INATIVA
		set_process(false)
		return

	set_process(true)
	_definir_etapa(Etapa.AGUARDANDO_PILULAS)
	_dica_movimento_ativa = false
	_tempo_movimento_acumulado = 0.0
	_tempo_dica_movimento_total = 0.0
	_tempo_pensamento_restante = 0.0

	_definir_portas_bloqueadas(true)
	_configurar_radio_intro(true)
	_conectar_sinais_ui()
	_conectar_sinal_radio()
	call_deferred("_aplicar_travas_pos_ready")


func _aplicar_travas_pos_ready() -> void:
	if not esta_ativa_no_dia_1():
		return
	if deve_bloquear_portas():
		_definir_portas_bloqueadas(true)
		_configurar_radio_intro(true)
	_conectar_sinais_ui()
	_conectar_sinal_radio()
	var hud := _obter_hud()
	if hud != null and etapa_atual in [Etapa.AGUARDANDO_PILULAS, Etapa.AGUARDANDO_RADIO, Etapa.PENSAMENTO_COMECAR_DIA]:
		hud.definir_caderno_habilitado(false)


func encerrar_se_ativa() -> void:
	if etapa_atual == Etapa.CONCLUIDA or etapa_atual == Etapa.INATIVA:
		return
	_dica_movimento_ativa = false
	_definir_portas_bloqueadas(false)
	_configurar_radio_intro(false)
	var hud := _obter_hud()
	if hud != null:
		hud.ocultar_dica_intro(0.2)
		hud.definir_caderno_habilitado(true)
		hud.definir_dica_lateral_caderno_visivel(true)
	_definir_etapa(Etapa.CONCLUIDA)
	if GameManager.instance != null and GameManager.instance.has_method("ativar_sequencia_tarefas_dia"):
		GameManager.instance.ativar_sequencia_tarefas_dia()


func _process(delta: float) -> void:
	if not esta_ativa_no_dia_1():
		return

	if not _sinais_ui_conectados:
		_conectar_sinais_ui()
	if not _sinal_radio_conectado:
		_conectar_sinal_radio()

	if _dica_movimento_ativa:
		_tempo_dica_movimento_total += delta
		if _jogador_esta_movendo():
			_tempo_movimento_acumulado += delta
		if _tempo_movimento_acumulado >= DURACAO_MOVIMENTO_NECESSARIA or _tempo_dica_movimento_total >= DURACAO_MAXIMA_DICA_MOVIMENTO:
			_encerrar_dica_movimento()

	if etapa_atual == Etapa.PENSAMENTO_COMECAR_DIA:
		_tempo_pensamento_restante -= delta
		if _tempo_pensamento_restante <= 0.0:
			_iniciar_tutorial_abrir_caderno()


func notificar_pilulas_consumidas() -> void:
	if etapa_atual != Etapa.AGUARDANDO_PILULAS:
		return
	_definir_etapa(Etapa.AGUARDANDO_RADIO)
	_definir_portas_bloqueadas(true)
	_configurar_radio_intro(true)
	_iniciar_dica_movimento()


func notificar_radio_finalizado() -> void:
	if not (etapa_atual in [Etapa.AGUARDANDO_PILULAS, Etapa.AGUARDANDO_RADIO]):
		return

	_encerrar_dica_movimento()
	_configurar_radio_intro(false)
	_definir_portas_bloqueadas(false)
	_definir_etapa(Etapa.PENSAMENTO_COMECAR_DIA)
	_tempo_pensamento_restante = DURACAO_PENSAMENTO_COMECAR

	var gerente := GameManager.instance
	if gerente != null and DisplayServer.get_name() != "headless":
		gerente.mostrar_pensamento("Hora de começar o dia.", 2.6)


func _iniciar_dica_movimento() -> void:
	_dica_movimento_ativa = true
	_tempo_movimento_acumulado = 0.0
	_tempo_dica_movimento_total = 0.0
	var hud := _obter_hud()
	if hud != null:
		var ctrl := GameManager.usando_controle_global or (GameManager.instance != null and GameManager.instance.usando_controle)
		hud.mostrar_dica_intro(
			"[Analógico Esq] Movimentar  |  [LS / LT] Correr" if ctrl else "[WASD] Movimentar  |  [SHIFT] Correr",
			0.3
		)


func _encerrar_dica_movimento() -> void:
	if not _dica_movimento_ativa:
		return
	_dica_movimento_ativa = false
	var hud := _obter_hud()
	if hud != null:
		hud.ocultar_dica_intro(0.5)


func _iniciar_tutorial_abrir_caderno() -> void:
	_definir_etapa(Etapa.TUTORIAL_ABRIR_CADERNO)
	var hud := _obter_hud()
	if hud != null:
		hud.definir_caderno_habilitado(true)
		hud.definir_dica_lateral_caderno_visivel(false)
		var tecla := "[View]" if (GameManager.usando_controle_global or (GameManager.instance != null and GameManager.instance.usando_controle)) else "[X]"
		hud.mostrar_dica_intro("Pressione %s para abrir o caderno de tarefas" % tecla, 0.25)


func _ao_caderno_aberto() -> void:
	if etapa_atual != Etapa.TUTORIAL_ABRIR_CADERNO:
		return
	_definir_etapa(Etapa.TUTORIAL_FECHAR_CADERNO)
	var hud := _obter_hud()
	if hud != null:
		var tecla := "[View]" if (GameManager.usando_controle_global or (GameManager.instance != null and GameManager.instance.usando_controle)) else "[X]"
		hud.mostrar_dica_intro("Pressione %s novamente para guardar o caderno" % tecla, 0.2)


func _ao_caderno_fechado() -> void:
	if etapa_atual != Etapa.TUTORIAL_FECHAR_CADERNO:
		return
	_definir_etapa(Etapa.CONCLUIDA)
	var hud := _obter_hud()
	if hud != null:
		hud.ocultar_dica_intro(0.45)
		hud.definir_caderno_habilitado(true)
		hud.definir_dica_lateral_caderno_visivel(true)
	if GameManager.instance != null:
		if GameManager.instance.has_method("ativar_sequencia_tarefas_dia"):
			GameManager.instance.ativar_sequencia_tarefas_dia()
		GameManager.instance.atualizar_hud()
	introducao_concluida.emit()


func _ao_escolha_medicamentos(_opcao: int, _resultado: Dictionary) -> void:
	notificar_pilulas_consumidas()


func _ao_radio_transmissao_finalizada() -> void:
	notificar_radio_finalizado()


func _definir_etapa(nova: Etapa) -> void:
	if etapa_atual == nova:
		return
	etapa_atual = nova
	set_process(nova != Etapa.INATIVA and nova != Etapa.CONCLUIDA)
	etapa_alterada.emit(int(nova))


func _jogador_esta_movendo() -> bool:
	var player := _obter_player()
	if player == null:
		return false
	if Vector2(player.velocity.x, player.velocity.z).length() > 0.4:
		return true
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return input_vec.length() > 0.1


func _definir_portas_bloqueadas(bloquear: bool) -> void:
	if get_tree() == null:
		return
	for porta in get_tree().get_nodes_in_group("portas"):
		if porta != null and is_instance_valid(porta) and ("bloqueada" in porta):
			var eh_interna: bool = porta.has_method("eh_porta_interna") and bool(porta.eh_porta_interna())
			porta.bloqueada = false if eh_interna else bloquear
	var raiz := get_tree().current_scene
	if raiz != null:
		for porta in raiz.find_children("*", "PortaEntrada", true, false):
			if porta != null and is_instance_valid(porta):
				var p_entrada := porta as PortaEntrada
				p_entrada.bloqueada = false if p_entrada.eh_porta_interna() else bloquear


func _configurar_radio_intro(bloquear: bool) -> void:
	var radio := _obter_radio()
	if radio != null and ("bloquear_desligamento_manual" in radio):
		radio.bloquear_desligamento_manual = bloquear


func _conectar_sinal_radio() -> void:
	var radio := _obter_radio()
	if radio == null:
		return
	if radio.has_signal("transmissao_finalizada") and not radio.transmissao_finalizada.is_connected(_ao_radio_transmissao_finalizada):
		radio.transmissao_finalizada.connect(_ao_radio_transmissao_finalizada)
	_sinal_radio_conectado = true


func _conectar_sinais_ui() -> void:
	var hud := _obter_hud()
	if hud == null:
		return

	if etapa_atual in [Etapa.AGUARDANDO_PILULAS, Etapa.AGUARDANDO_RADIO, Etapa.PENSAMENTO_COMECAR_DIA]:
		hud.definir_caderno_habilitado(false)

	var menu_med := hud.obter_menu_medicamentos() if hud.has_method("obter_menu_medicamentos") else null
	if menu_med != null and menu_med.has_signal("escolha_feita") and not menu_med.escolha_feita.is_connected(_ao_escolha_medicamentos):
		menu_med.escolha_feita.connect(_ao_escolha_medicamentos)

	var painel := hud.obter_painel_lista_tarefas() if hud.has_method("obter_painel_lista_tarefas") else null
	if painel != null:
		if painel.has_signal("caderno_aberto") and not painel.caderno_aberto.is_connected(_ao_caderno_aberto):
			painel.caderno_aberto.connect(_ao_caderno_aberto)
		if painel.has_signal("caderno_fechado") and not painel.caderno_fechado.is_connected(_ao_caderno_fechado):
			painel.caderno_fechado.connect(_ao_caderno_fechado)
		_sinais_ui_conectados = true


func _obter_hud() -> HUD:
	if get_tree() == null:
		return null
	var raiz := get_tree().current_scene
	if raiz == null and get_parent() != null:
		raiz = get_parent().get_parent()
	if raiz != null:
		var hud := raiz.get_node_or_null("Hud") as HUD
		if hud != null:
			return hud
	return null


func _obter_radio() -> Radio:
	if GameManager.instance != null and GameManager.instance.radio is Radio:
		return GameManager.instance.radio as Radio
	if get_tree() != null:
		return get_tree().get_first_node_in_group("radio") as Radio
	return null


func _obter_player() -> Player:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("player") as Player
