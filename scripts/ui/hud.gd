class_name HUD
extends CanvasLayer

## Interface do Usuário (HUD).

const CENA_LANTERNA: PackedScene = preload("res://scenes/props/flashlight.tscn")
const CENA_SILVER_TAPE: PackedScene = preload("res://assets/props/fita_silver_tape/fita_silver_tape.blend")
const CENA_FOICE: PackedScene = preload("res://assets/Foiceblend.blend")
const CENA_MACHADO: PackedScene = preload("res://assets/props/lenha/machado_ps1.glb")
const FILTRO_DELUSIO_CONTROLADOR := preload("res://scripts/visual/filtro_delusio_controlador.gd")
const MENU_ESCOLHA_MEDICAMENTOS := preload("res://scripts/ui/menu_escolha_medicamentos.gd")
const PAINEL_LEITURA_DOCUMENTO := preload("res://scripts/ui/painel_leitura_documento.gd")
const PAINEL_LISTA_TAREFAS := preload("res://scripts/ui/painel_lista_tarefas.gd")
const LEGENDA_RADIO_UI := preload("res://scripts/ui/legenda_radio_ui.gd")
const TELA_GAME_OVER := preload("res://scripts/ui/tela_game_over.gd")
const PAINEL_DEBUG_MODE := preload("res://scripts/ui/painel_debug_mode.gd")
const TELA_APRESENTACAO_PREVIA := preload("res://scripts/ui/tela_apresentacao_previa.gd")
const MINIGAME_TIMING_HUD := preload("res://scripts/ui/minigame_timing_hud.gd")
const INTERACAO_SEGURAR := preload("res://scripts/ui/interacao_segurar.gd")

@onready var label_tarefas: Label = $LabelTarefas
@onready var reticula: ColorRect = $ColorRect

@export var player: Player
@export var permitir_atalhos_debug_em_historia: bool = false

var usando_controle: bool = false

var _barra: Control
var _slots: Array[Dictionary] = []
var _temporizador: Timer
var _viewport_icone: SubViewport
var _viewport_icone_silver_tape: SubViewport
var _viewport_icone_foice: SubViewport
var _viewport_icone_machado: SubViewport
var _estilo_normal: StyleBoxFlat
var _estilo_selecionado: StyleBoxFlat
var _estilo_destaque_lanterna: StyleBoxFlat
var _destaque_lanterna_ativo: bool = false
var _tween_pulso_lanterna: Tween = null
var _timer_pulso_lanterna: Timer = null

var _painel_sequencia: PainelSequenciaInteracao
var _minigame_timing: Control = null
var _interacao_segurar: Control = null
var _painel_lista_tarefas: PainelListaTarefas
var _legenda_radio: LegendaRadioUI
var _label_dica_lista_tarefas: Label
var _filtro_delusio: FiltroDelusioControlador
var _label_prompt_interacao: Label
var _label_timer_dia: Label
var _label_estado_lanterna: Label
var _label_banner_noite: Label
var _alvo_focado_atual: Interactable = null
var menu_medicamentos: MenuEscolhaMedicamentos = null
var _tela_apresentacao_previa: TelaApresentacaoPrevia = null
var painel_leitura: PainelLeituraDocumento = null
var _tela_game_over: TelaGameOver = null
var _painel_debug: Control = null
var _label_dica_debug: Label = null
var _label_pensamento: Label = null
var _tween_pensamento: Tween = null
var _timer_pensamento: Timer = null
var _fila_pensamentos: Array[Dictionary] = []
var _texto_pensamento_atual: String = ""
var exibindo_mensagem: bool = false
var _label_dica_intro: Label = null
var _tween_dica_intro: Tween = null
var caderno_habilitado: bool = true
var _pensamento_pendente_modal: Dictionary = {}
var _token_status_temp: int = 0
var _aguardando_banner_noite: bool = false
var _painel_alerta_urgente: PanelContainer = null
var _label_alerta_urgente: Label = null
var _tween_alerta_urgente: Tween = null
var _label_mensagem_canto_madrugada: Label = null
var _tween_mensagem_canto_madrugada: Tween = null
var _overlay_esconderijo_madrugada: ColorRect = null
var _tween_vinheta_madrugada: Tween = null
var _flash_estatica_madrugada: ColorRect = null
var _tween_banner_noite: Tween = null
var _corte_preto_jumpscare: ColorRect = null
var _ultimo_texto_tarefas: String = ""
var _ultimo_texto_timer_dia: String = ""
var _ultimo_horario_timer_dia: int = -1
var _ultimo_texto_indicador_lanterna: String = ""
var _ultimo_visivel_indicador_lanterna: int = -1
var _ultimo_acesa_indicador_lanterna: int = -1
var _ultimo_texto_prompt: String = ""
var _ultimo_texto_dica_debug: String = ""
var _ultimo_visivel_dica_debug: int = -1


func _ready() -> void:
	layer = 1
	add_to_group("hud_principal")
	_centralizar_reticula()

	_criar_filtro_delusio()
	_criar_painel_sequencia()
	_criar_minigame_timing()
	_criar_interacao_segurar()
	_criar_painel_lista_tarefas()
	_criar_legenda_radio()
	_criar_prompt_interacao()
	_criar_indicadores_fase2()
	_criar_banner_noite()
	_criar_hotbar()
	_criar_label_pensamento()
	_criar_label_dica_intro()
	_criar_menu_medicamentos()
	_criar_tela_apresentacao_previa()
	_criar_painel_leitura()
	_criar_tela_game_over()
	_criar_painel_debug()

	if _legenda_radio != null:
		_legenda_radio.hotbar_alvo = _barra
		_legenda_radio.atualizar_posicionamento_hotbar()

	if GameManager.instance:
		GameManager.instance.tarefas_atualizadas.connect(_on_tarefas_atualizadas)
		GameManager.instance.status_temporario.connect(_on_status_temporario)
		GameManager.instance.horario_alterado.connect(_on_horario_alterado)
		GameManager.instance.dia_iniciado.connect(_on_dia_iniciado)
		if GameManager.instance.has_signal("tempo_dia_atualizado"):
			GameManager.instance.tempo_dia_atualizado.connect(_on_tempo_dia_atualizado)
		if GameManager.instance.has_signal("vigilia_progresso_atualizado"):
			GameManager.instance.vigilia_progresso_atualizado.connect(_on_vigilia_progresso_atualizado)
		if GameManager.instance.has_signal("protecao_captura_alterada"):
			GameManager.instance.protecao_captura_alterada.connect(func(_ativa: bool): _atualizar_indicador_lanterna())
		if GameManager.instance.has_signal("noite_sobrevivida"):
			GameManager.instance.noite_sobrevivida.connect(_ao_noite_sobrevivida)
		if GameManager.instance.has_signal("game_over_disparado"):
			GameManager.instance.game_over_disparado.connect(_ao_game_over)
		if GameManager.instance.has_signal("pensamento_exibido"):
			GameManager.instance.pensamento_exibido.connect(mostrar_pensamento)
		if GameManager.instance.has_signal("lanterna_liberada_ao_escurecer"):
			GameManager.instance.lanterna_liberada_ao_escurecer.connect(_ao_lanterna_liberada_ao_escurecer)
		if GameManager.instance.has_signal("dispositivo_entrada_alterado"):
			GameManager.instance.dispositivo_entrada_alterado.connect(_ao_dispositivo_entrada_alterado)
		_ao_dispositivo_entrada_alterado(GameManager.instance.usando_controle or GameManager.usando_controle_global)
		if _filtro_delusio:
			_filtro_delusio.definir_estado_horario(GameManager.instance.horario_atual, true)
		if GameManager.instance.em_pesadelo:
			_ocultar_interface_fazenda_em_pesadelo()
		elif (
			DisplayServer.get_name() != "headless"
			and not GameManager.instance.evento_madrugada_ativo
			and not GameManager.instance.evento_madrugada_dia2_ativo
			and GameManager.instance.horario_atual == 0
			and not GameManager.instance.jogo_encerrado
			and not (GameManager.instance.has_method("esta_em_sandbox_debug") and GameManager.instance.esta_em_sandbox_debug())
		):
			call_deferred("_iniciar_fluxo_abertura_manha")
	if player:
		player.hotbar_alterada.connect(_sincronizar_hotbar)
		player.hotbar_selecionada.connect(_ao_selecionar_slot)
		player.interagivel_focado_alterado.connect(_ao_interagivel_focado_alterado)
		player.sequencia_interacao_iniciada.connect(_ao_sequencia_iniciada)
		player.sequencia_interacao_passo.connect(_ao_sequencia_passo)
		player.sequencia_interacao_erro.connect(_ao_sequencia_erro)
		player.sequencia_interacao_tempo.connect(_ao_sequencia_tempo)
		player.sequencia_interacao_finalizada.connect(_ao_sequencia_finalizada)
		if player.has_signal("lanterna_estado_alterado"):
			player.lanterna_estado_alterado.connect(_ao_lanterna_estado_alterado)
		if player.has_signal("lanterna_desbloqueada_alterada"):
			player.lanterna_desbloqueada_alterada.connect(_ao_lanterna_desbloqueada_alterada)
		if player.has_signal("vigilia_janela_alterada"):
			player.vigilia_janela_alterada.connect(func(_ativa: bool): _atualizar_indicador_lanterna(); _atualizar_prompt_interacao())
		if player.has_signal("debug_voo_alterado"):
			player.debug_voo_alterado.connect(func(_a: bool, _n: bool): _atualizar_dica_debug())
		_sincronizar_hotbar()
	_atualizar_label_timer_dia()
	_atualizar_indicador_lanterna()
	_atualizar_dica_debug()
	if GameManager.instance != null and GameManager.instance.em_pesadelo:
		_ocultar_interface_fazenda_em_pesadelo()
	call_deferred("_aplicar_configuracoes_salvas")


func _centralizar_reticula() -> void:
	if reticula == null:
		return
	reticula.set_anchors_preset(Control.PRESET_CENTER)
	reticula.anchor_left = 0.5
	reticula.anchor_top = 0.5
	reticula.anchor_right = 0.5
	reticula.anchor_bottom = 0.5
	reticula.offset_left = -2.5
	reticula.offset_top = -2.5
	reticula.offset_right = 2.5
	reticula.offset_bottom = 2.5
	reticula.grow_horizontal = Control.GROW_DIRECTION_BOTH
	reticula.grow_vertical = Control.GROW_DIRECTION_BOTH
	reticula.scale = Vector2.ONE
	reticula.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _aplicar_configuracoes_salvas() -> void:
	var dados: Dictionary = ConfiguracoesUsuario.carregar()
	ConfiguracoesUsuario.aplicar_todas(dados, get_tree(), false)


func obter_painel_sequencia() -> PainelSequenciaInteracao:
	return _painel_sequencia


func obter_filtro_delusio() -> FiltroDelusioControlador:
	return _filtro_delusio


func obter_menu_medicamentos() -> MenuEscolhaMedicamentos:
	return menu_medicamentos


func obter_painel_leitura() -> PainelLeituraDocumento:
	return painel_leitura


func _criar_painel_leitura() -> void:
	if painel_leitura != null:
		return
	painel_leitura = PAINEL_LEITURA_DOCUMENTO.new()
	painel_leitura.name = "PainelLeituraDocumento"
	painel_leitura.filtro_delusio = _filtro_delusio
	painel_leitura.leitura_aberta.connect(func(_t): _atualizar_prompt_interacao(); _ocultar_pensamento_imediato())
	painel_leitura.leitura_fechada.connect(func(): _atualizar_prompt_interacao(); _tentar_exibir_pensamento_pendente())
	add_child(painel_leitura)


func obter_painel_lista_tarefas() -> PainelListaTarefas:
	return _painel_lista_tarefas


func obter_legenda_radio() -> LegendaRadioUI:
	return _legenda_radio


func _criar_legenda_radio() -> void:
	if _legenda_radio != null:
		return
	var existente := get_node_or_null("LegendaRadioUI") as LegendaRadioUI
	if existente != null:
		_legenda_radio = existente
		return
	_legenda_radio = LEGENDA_RADIO_UI.new()
	_legenda_radio.name = "LegendaRadioUI"
	if _legenda_radio.has_signal("legenda_iniciada"):
		_legenda_radio.legenda_iniciada.connect(_ao_radio_legenda_iniciada)
	if _legenda_radio.has_signal("legenda_encerrada"):
		_legenda_radio.legenda_encerrada.connect(_ao_radio_legenda_encerrada)
	add_child(_legenda_radio)


func _criar_painel_lista_tarefas() -> void:
	if _painel_lista_tarefas == null:
		_painel_lista_tarefas = PAINEL_LISTA_TAREFAS.new()
		_painel_lista_tarefas.name = "PainelListaTarefas"
		add_child(_painel_lista_tarefas)

	if _label_dica_lista_tarefas == null:
		_label_dica_lista_tarefas = Label.new()
		_label_dica_lista_tarefas.name = "LabelDicaListaTarefas"
		_label_dica_lista_tarefas.position = Vector2(36.0, 68.0)
		_label_dica_lista_tarefas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label_dica_lista_tarefas.add_theme_font_size_override("font_size", 12)
		_label_dica_lista_tarefas.add_theme_color_override("font_color", TemaSurvivalHorror.COR_STATUS_AMBAR)
		_label_dica_lista_tarefas.text = "%s Lista de Tarefas" % obter_etiqueta_acao(&"caderno_tarefas")
		_label_dica_lista_tarefas.visible = caderno_habilitado
		add_child(_label_dica_lista_tarefas)


func definir_caderno_habilitado(habilitado: bool) -> void:
	caderno_habilitado = habilitado
	if _label_dica_lista_tarefas != null:
		_label_dica_lista_tarefas.visible = habilitado and not (GameManager.instance != null and GameManager.instance.em_pesadelo)
	if not habilitado and _painel_lista_tarefas != null and _painel_lista_tarefas.esta_aberta():
		_painel_lista_tarefas.fechar()


func definir_dica_lateral_caderno_visivel(visivel: bool) -> void:
	if _label_dica_lista_tarefas != null:
		_label_dica_lista_tarefas.visible = visivel and caderno_habilitado


func alternar_lista_tarefas() -> void:
	if not caderno_habilitado:
		return
	if _painel_lista_tarefas == null:
		_criar_painel_lista_tarefas()
	_painel_lista_tarefas.alternar()
	_atualizar_dica_lista_tarefas()


func _atualizar_dica_lista_tarefas() -> void:
	if _label_dica_lista_tarefas == null:
		return
	var acao_txt := obter_etiqueta_acao(&"caderno_tarefas")
	var aberta := _painel_lista_tarefas != null and _painel_lista_tarefas.esta_aberta()
	_label_dica_lista_tarefas.text = "%s Ocultar Tarefas" % acao_txt if aberta else "%s Lista de Tarefas" % acao_txt


func obter_etiqueta_acao(acao: StringName) -> String:
	if usando_controle:
		match acao:
			&"interact":
				return "[A]"
			&"flashlight":
				return "[Y]"
			&"primary_action":
				return "[RT]"
			&"run":
				return "[LS]"
			&"caderno_tarefas":
				return "[View]"
			&"pause":
				return "[Menu]"
			&"ui_cancel":
				return "[B]"
			&"hotbar":
				return "[LB/RB]"
	match acao:
		&"interact":
			return "[E]"
		&"flashlight":
			return "[F]"
		&"primary_action":
			return "[Clique Esq]"
		&"run":
			return "[Shift]"
		&"caderno_tarefas":
			return "[X]"
		&"pause", &"ui_cancel":
			return "[Esc]"
		&"hotbar":
			return "[1-6]"
	return ""


func _ao_dispositivo_entrada_alterado(novo_usando_controle: bool) -> void:
	usando_controle = novo_usando_controle
	if _minigame_timing != null:
		_minigame_timing.definir_usando_controle(novo_usando_controle)
	if _interacao_segurar != null:
		_interacao_segurar.definir_usando_controle(novo_usando_controle)
	_atualizar_prompt_interacao()
	_atualizar_indicador_lanterna()
	_atualizar_dica_lista_tarefas()
	if not _slots.is_empty() and _slots[0].has("badge_f"):
		var badge_f := _slots[0]["badge_f"] as Label
		if badge_f != null:
			badge_f.text = obter_etiqueta_acao(&"flashlight")
	if _painel_lista_tarefas != null and _painel_lista_tarefas.esta_aberta():
		_painel_lista_tarefas.atualizar_lista()


func _ocultar_interface_fazenda_em_pesadelo() -> void:
	if label_tarefas != null:
		label_tarefas.visible = false
	if _label_timer_dia != null:
		_label_timer_dia.visible = false
	if _label_estado_lanterna != null:
		_label_estado_lanterna.visible = false
	if _label_dica_lista_tarefas != null:
		_label_dica_lista_tarefas.visible = false
	if _painel_lista_tarefas != null:
		_painel_lista_tarefas.visible = false
	if _barra != null:
		_barra.visible = false
	if _label_dica_debug != null:
		_label_dica_debug.visible = false
	if _painel_debug != null and _painel_debug.visible:
		_painel_debug.fechar()
	_ocultar_pensamento_imediato()


func mostrar_corte_preto_imediato(ativo: bool) -> void:
	if _corte_preto_jumpscare == null:
		_corte_preto_jumpscare = ColorRect.new()
		_corte_preto_jumpscare.name = "CortePretoJumpscare"
		_corte_preto_jumpscare.set_anchors_preset(Control.PRESET_FULL_RECT)
		_corte_preto_jumpscare.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_corte_preto_jumpscare.color = Color(0.0, 0.0, 0.0, 1.0)
		_corte_preto_jumpscare.z_index = 200
		add_child(_corte_preto_jumpscare)
	_corte_preto_jumpscare.visible = ativo


func _criar_menu_medicamentos() -> void:
	if menu_medicamentos != null:
		return
	menu_medicamentos = MENU_ESCOLHA_MEDICAMENTOS.new()
	menu_medicamentos.name = "MenuEscolhaMedicamentos"
	menu_medicamentos.filtro_delusio = _filtro_delusio
	if GameManager.instance:
		menu_medicamentos.gerenciador = GameManager.instance.gerenciador_medicamentos
	if menu_medicamentos.has_signal("escolha_feita") and not menu_medicamentos.escolha_feita.is_connected(_ao_finalizar_menu_medicamentos):
		menu_medicamentos.escolha_feita.connect(_ao_finalizar_menu_medicamentos)
	add_child(menu_medicamentos)
	if not menu_medicamentos.visibility_changed.is_connected(_ao_alterar_visibilidade_menu_medicamentos):
		menu_medicamentos.visibility_changed.connect(_ao_alterar_visibilidade_menu_medicamentos)


func _ao_alterar_visibilidade_menu_medicamentos() -> void:
	if menu_medicamentos != null and menu_medicamentos.visible:
		if _barra:
			_barra.hide()
		if _temporizador:
			_temporizador.stop()
		if _legenda_radio:
			_legenda_radio.visible = false
	else:
		if _legenda_radio:
			_legenda_radio.visible = true
			_legenda_radio.atualizar_posicionamento_hotbar()
	_atualizar_prompt_interacao()


func _ao_finalizar_menu_medicamentos(_opcao: int, _resultado: Dictionary) -> void:
	_tentar_exibir_pensamento_pendente()


func _criar_tela_apresentacao_previa() -> void:
	if _tela_apresentacao_previa != null:
		return
	_tela_apresentacao_previa = TELA_APRESENTACAO_PREVIA.new()
	_tela_apresentacao_previa.name = "TelaApresentacaoPrevia"
	if not _tela_apresentacao_previa.apresentacao_concluida.is_connected(_ao_apresentacao_previa_concluida):
		_tela_apresentacao_previa.apresentacao_concluida.connect(_ao_apresentacao_previa_concluida)
	if not _tela_apresentacao_previa.visibility_changed.is_connected(_ao_alterar_visibilidade_apresentacao_previa):
		_tela_apresentacao_previa.visibility_changed.connect(_ao_alterar_visibilidade_apresentacao_previa)
	add_child(_tela_apresentacao_previa)


func _ao_alterar_visibilidade_apresentacao_previa() -> void:
	if _tela_apresentacao_previa != null and _tela_apresentacao_previa.visible:
		if _barra:
			_barra.hide()
		if _temporizador:
			_temporizador.stop()
		if _legenda_radio:
			_legenda_radio.visible = false
	elif menu_medicamentos == null or not menu_medicamentos.visible:
		if _legenda_radio:
			_legenda_radio.visible = true
			_legenda_radio.atualizar_posicionamento_hotbar()
	_atualizar_prompt_interacao()


func _deve_exibir_apresentacao_previa(gerente: GameManager) -> bool:
	return (
		gerente != null
		and gerente.modo_jogo == GameManager.ModoJogo.HISTORIA
		and gerente.dia_atual == 1
		and not gerente.apresentacao_previa_concluida_dia1
	)


func _iniciar_fluxo_abertura_manha(forcar_prologo_em_headless: bool = false) -> void:
	var gerente := GameManager.instance
	if gerente == null:
		return
	if gerente.jogo_encerrado or gerente.em_pesadelo or gerente.evento_madrugada_ativo or gerente.evento_madrugada_dia2_ativo or gerente.horario_atual != 0:
		return
	if DisplayServer.get_name() == "headless" and not forcar_prologo_em_headless:
		return
	if gerente.has_method("esta_em_sandbox_debug") and gerente.esta_em_sandbox_debug():
		return

	if _deve_exibir_apresentacao_previa(gerente):
		gerente.apresentacao_previa_concluida_dia1 = true
		_aguardando_banner_noite = false
		_criar_tela_apresentacao_previa()
		_ocultar_pensamento_imediato()
		if _tela_apresentacao_previa != null:
			_tela_apresentacao_previa.abrir()
		return

	if _tela_apresentacao_previa != null and _tela_apresentacao_previa.esta_ativa():
		return
	_aguardando_banner_noite = false
	abrir_menu_medicamentos()


func _ao_apresentacao_previa_concluida() -> void:
	var gerente := GameManager.instance
	if gerente != null and (gerente.jogo_encerrado or gerente.em_pesadelo or gerente.evento_madrugada_ativo or gerente.evento_madrugada_dia2_ativo or gerente.horario_atual != 0):
		return
	abrir_menu_medicamentos()


func obter_tela_apresentacao_previa() -> TelaApresentacaoPrevia:
	return _tela_apresentacao_previa


func abrir_menu_medicamentos(vidros: Dictionary = {}) -> void:
	if _tela_apresentacao_previa != null and _tela_apresentacao_previa.esta_ativa():
		return
	if GameManager.instance != null and (GameManager.instance.em_pesadelo or GameManager.instance.evento_madrugada_ativo or GameManager.instance.evento_madrugada_dia2_ativo or GameManager.instance.jogo_encerrado):
		return
	if menu_medicamentos == null:
		_criar_menu_medicamentos()
	if menu_medicamentos != null and menu_medicamentos.visible:
		return
	if menu_medicamentos != null:
		_ocultar_pensamento_imediato()
		menu_medicamentos.filtro_delusio = _filtro_delusio
		if GameManager.instance and menu_medicamentos.gerenciador == null:
			menu_medicamentos.gerenciador = GameManager.instance.gerenciador_medicamentos
		menu_medicamentos.abrir(vidros)


func _criar_filtro_delusio() -> void:
	if _filtro_delusio != null:
		return
	_filtro_delusio = FILTRO_DELUSIO_CONTROLADOR.new()
	_filtro_delusio.name = "FiltroDelusio"
	add_child(_filtro_delusio)


func _on_horario_alterado(estado: int) -> void:
	if _filtro_delusio:
		_filtro_delusio.definir_estado_horario(estado, false)
	if _painel_lista_tarefas != null and _painel_lista_tarefas.esta_aberta():
		_painel_lista_tarefas.atualizar_lista()
	_atualizar_label_timer_dia()


func _criar_indicadores_fase2() -> void:
	if _label_timer_dia == null:
		_label_timer_dia = Label.new()
		_label_timer_dia.name = "LabelTimerDia"
		_label_timer_dia.anchor_left = 1.0
		_label_timer_dia.anchor_right = 1.0
		_label_timer_dia.anchor_top = 0.0
		_label_timer_dia.anchor_bottom = 0.0
		_label_timer_dia.offset_left = -280.0
		_label_timer_dia.offset_right = -36.0
		_label_timer_dia.offset_top = 34.0
		_label_timer_dia.offset_bottom = 68.0
		_label_timer_dia.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_label_timer_dia.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label_timer_dia.add_theme_font_size_override("font_size", 18)
		_label_timer_dia.add_theme_color_override("font_color", TemaSurvivalHorror.COR_TEXTO_ATIVO)
		_label_timer_dia.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
		_label_timer_dia.add_theme_constant_override("shadow_offset_x", 1)
		_label_timer_dia.add_theme_constant_override("shadow_offset_y", 1)
		add_child(_label_timer_dia)

	if _label_estado_lanterna == null:
		_label_estado_lanterna = Label.new()
		_label_estado_lanterna.name = "LabelEstadoLanterna"
		_label_estado_lanterna.anchor_left = 0.0
		_label_estado_lanterna.anchor_right = 0.0
		_label_estado_lanterna.anchor_top = 1.0
		_label_estado_lanterna.anchor_bottom = 1.0
		_label_estado_lanterna.offset_left = 36.0
		_label_estado_lanterna.offset_right = 580.0
		_label_estado_lanterna.offset_top = -54.0
		_label_estado_lanterna.offset_bottom = -24.0
		_label_estado_lanterna.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label_estado_lanterna.add_theme_font_size_override("font_size", 13)
		_label_estado_lanterna.add_theme_color_override("font_color", TemaSurvivalHorror.COR_TEXTO_NORMAL)
		_label_estado_lanterna.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
		_label_estado_lanterna.add_theme_constant_override("shadow_offset_x", 1)
		_label_estado_lanterna.add_theme_constant_override("shadow_offset_y", 1)
		add_child(_label_estado_lanterna)


func _criar_banner_noite() -> void:
	if _label_banner_noite != null:
		return
	_label_banner_noite = Label.new()
	_label_banner_noite.name = "LabelBannerNoiteSobrevivida"
	_label_banner_noite.anchor_left = 0.5
	_label_banner_noite.anchor_right = 0.5
	_label_banner_noite.anchor_top = 0.0
	_label_banner_noite.anchor_bottom = 0.0
	_label_banner_noite.offset_left = -280.0
	_label_banner_noite.offset_right = 280.0
	_label_banner_noite.offset_top = 82.0
	_label_banner_noite.offset_bottom = 122.0
	_label_banner_noite.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_banner_noite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_banner_noite.add_theme_font_size_override("font_size", 22)
	_label_banner_noite.add_theme_color_override("font_color", TemaSurvivalHorror.COR_STATUS_AMBAR)
	_label_banner_noite.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	_label_banner_noite.add_theme_constant_override("shadow_offset_x", 2)
	_label_banner_noite.add_theme_constant_override("shadow_offset_y", 2)
	_label_banner_noite.visible = false
	add_child(_label_banner_noite)


func _criar_tela_game_over() -> void:
	if _tela_game_over != null:
		return
	_tela_game_over = TELA_GAME_OVER.new()
	_tela_game_over.name = "TelaGameOver"
	_tela_game_over.z_index = 100
	add_child(_tela_game_over)


func _criar_painel_debug() -> void:
	if _painel_debug == null:
		_painel_debug = PAINEL_DEBUG_MODE.new()
		_painel_debug.name = "PainelDebugMode"
		_painel_debug.painel_aberto.connect(func() -> void: _atualizar_prompt_interacao(); _atualizar_dica_debug())
		_painel_debug.painel_fechado.connect(func() -> void: _atualizar_prompt_interacao(); _atualizar_dica_debug())
		add_child(_painel_debug)

	if _label_dica_debug == null:
		_label_dica_debug = Label.new()
		_label_dica_debug.name = "LabelDicaDebugMode"
		_label_dica_debug.anchor_left = 1.0
		_label_dica_debug.anchor_right = 1.0
		_label_dica_debug.anchor_top = 1.0
		_label_dica_debug.anchor_bottom = 1.0
		_label_dica_debug.offset_left = -560.0
		_label_dica_debug.offset_right = -24.0
		_label_dica_debug.offset_top = -42.0
		_label_dica_debug.offset_bottom = -16.0
		_label_dica_debug.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_label_dica_debug.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label_dica_debug.add_theme_font_size_override("font_size", 12)
		_label_dica_debug.add_theme_color_override("font_color", TemaSurvivalHorror.COR_STATUS_AMBAR)
		_label_dica_debug.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
		_label_dica_debug.add_theme_constant_override("shadow_offset_x", 1)
		_label_dica_debug.add_theme_constant_override("shadow_offset_y", 1)
		_label_dica_debug.visible = false
		add_child(_label_dica_debug)


func obter_painel_debug() -> Control:
	return _painel_debug


func alternar_painel_debug() -> void:
	if not _atalhos_debug_ativos():
		return
	if _painel_debug == null:
		_criar_painel_debug()
	if _painel_debug != null:
		_painel_debug.alternar()


func _atualizar_dica_debug() -> void:
	if _label_dica_debug == null:
		return
	var em_pesadelo := GameManager.instance != null and GameManager.instance.em_pesadelo
	var sandbox := GameManager.instance != null and GameManager.instance.has_method("esta_em_sandbox_debug") and GameManager.instance.esta_em_sandbox_debug()
	var painel_visivel := _painel_debug != null and _painel_debug.visible
	var visivel_agora := _atalhos_debug_ativos() and sandbox and not em_pesadelo and not painel_visivel
	var vis_int := 1 if visivel_agora else 0
	if vis_int != _ultimo_visivel_dica_debug:
		_ultimo_visivel_dica_debug = vis_int
		_label_dica_debug.visible = visivel_agora
	if not visivel_agora:
		return
	var estado_voo := "ON" if (player != null and player.debug_voo_ativo) else "OFF"
	if player != null and player.debug_voo_ativo and player.debug_noclip_ativo:
		estado_voo = "NOCLIP"
	var novo_txt := "DEBUG  •  [F1] Menu  |  [V] Voar: %s  |  [T] Horário  |  [N] Dia/Noite  |  [P] Pílulas  |  [F6-F9] Eventos" % estado_voo
	if novo_txt != _ultimo_texto_dica_debug:
		_ultimo_texto_dica_debug = novo_txt
		_label_dica_debug.text = novo_txt


func _on_tempo_dia_atualizado(_restante: float, _total: float, _horario: int) -> void:
	_atualizar_label_timer_dia()
	if _painel_lista_tarefas != null and _painel_lista_tarefas.esta_aberta():
		_painel_lista_tarefas.atualizar_lista()


func _on_vigilia_progresso_atualizado(_progresso: float, _concluida: bool, _resumo: String) -> void:
	_atualizar_label_timer_dia()
	if _painel_lista_tarefas != null and _painel_lista_tarefas.esta_aberta():
		_painel_lista_tarefas.atualizar_lista()


func _atualizar_label_timer_dia() -> void:
	if _label_timer_dia == null:
		return
	var gerente := GameManager.instance
	if gerente == null:
		if _ultimo_texto_timer_dia != "DIA 1 • 06:00":
			_ultimo_texto_timer_dia = "DIA 1 • 06:00"
			_label_timer_dia.text = _ultimo_texto_timer_dia
		return
	var hora_txt: String = gerente.obter_hora_formatada() if gerente.has_method("obter_hora_formatada") else "06:00"
	var texto_alvo := ""
	var cor_alvo := TemaSurvivalHorror.COR_TEXTO_ATIVO
	var horario_tag := 0
	match gerente.horario_atual:
		0:
			texto_alvo = "DIA %d  •  %s" % [gerente.dia_atual, hora_txt]
			cor_alvo = TemaSurvivalHorror.COR_TEXTO_ATIVO
			horario_tag = 0
		1:
			texto_alvo = "TARDE  •  %s" % hora_txt
			cor_alvo = TemaSurvivalHorror.COR_STATUS_AMBAR
			horario_tag = 1
		_:
			texto_alvo = "DIA %d  •  %s" % [gerente.dia_atual, hora_txt]
			cor_alvo = TemaSurvivalHorror.COR_DESTAQUE_VERMELHO
			horario_tag = 2
	if texto_alvo != _ultimo_texto_timer_dia:
		_ultimo_texto_timer_dia = texto_alvo
		_label_timer_dia.text = texto_alvo
	if horario_tag != _ultimo_horario_timer_dia:
		_ultimo_horario_timer_dia = horario_tag
		_label_timer_dia.add_theme_color_override("font_color", cor_alvo)


func _atualizar_indicador_lanterna() -> void:
	if _label_estado_lanterna == null or player == null:
		return
	var partes: Array[String] = []
	var acesa := player.esta_com_lanterna_acesa()
	var key_lanterna := obter_etiqueta_acao(&"flashlight")
	var key_interact := obter_etiqueta_acao(&"interact")
	if player.lanterna_desbloqueada:
		partes.append("%s Lanterna: Acesa" % key_lanterna if acesa else "%s Lanterna: Apagada" % key_lanterna)
	if player.has_method("esta_olhando_janela") and player.esta_olhando_janela():
		partes.append("%s Sair da Janela" % key_interact)
	elif player.esta_escondido():
		partes.append("%s Sair do Esconderijo" % key_interact)
	if GameManager.instance != null and GameManager.instance.has_method("possui_protecao_captura_ativa") and GameManager.instance.possui_protecao_captura_ativa():
		partes.append("Pílula: 2ª Chance")
	if partes.is_empty():
		if _ultimo_texto_indicador_lanterna != "":
			_ultimo_texto_indicador_lanterna = ""
			_label_estado_lanterna.text = ""
		if _ultimo_visivel_indicador_lanterna != 0:
			_ultimo_visivel_indicador_lanterna = 0
			_label_estado_lanterna.visible = false
		return
	if _ultimo_visivel_indicador_lanterna != 1:
		_ultimo_visivel_indicador_lanterna = 1
		_label_estado_lanterna.visible = true
	var novo_texto := "   |   ".join(partes)
	if novo_texto != _ultimo_texto_indicador_lanterna:
		_ultimo_texto_indicador_lanterna = novo_texto
		_label_estado_lanterna.text = novo_texto
	var estado_acesa := 1 if acesa else 0
	if estado_acesa != _ultimo_acesa_indicador_lanterna:
		_ultimo_acesa_indicador_lanterna = estado_acesa
		_label_estado_lanterna.add_theme_color_override(
			"font_color",
			TemaSurvivalHorror.COR_STATUS_AMBAR if acesa else TemaSurvivalHorror.COR_TEXTO_APAGADO
		)


func obter_label_timer_dia() -> Label:
	return _label_timer_dia


func obter_label_estado_lanterna() -> Label:
	return _label_estado_lanterna


func _criar_label_dica_intro() -> void:
	if _label_dica_intro != null:
		return
	_label_dica_intro = Label.new()
	_label_dica_intro.name = "LabelDicaIntro"
	_label_dica_intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_dica_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label_dica_intro.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_label_dica_intro.offset_left = 140.0
	_label_dica_intro.offset_right = -140.0
	_label_dica_intro.offset_top = -236.0
	_label_dica_intro.offset_bottom = -200.0
	_label_dica_intro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_dica_intro.add_theme_font_size_override("font_size", 16)
	_label_dica_intro.add_theme_color_override("font_color", Color(0.94, 0.92, 0.88, 1.0))
	_label_dica_intro.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	_label_dica_intro.add_theme_constant_override("shadow_offset_x", 1)
	_label_dica_intro.add_theme_constant_override("shadow_offset_y", 1)
	_label_dica_intro.visible = false
	_label_dica_intro.modulate.a = 0.0
	add_child(_label_dica_intro)


func mostrar_dica_intro(texto: String, duracao_fade_in: float = 0.25) -> void:
	if texto.is_empty():
		return
	_criar_label_dica_intro()
	if _label_dica_intro == null:
		return
	_label_dica_intro.text = texto
	_label_dica_intro.visible = true
	if _tween_dica_intro != null and _tween_dica_intro.is_valid():
		_tween_dica_intro.kill()
	if DisplayServer.get_name() == "headless":
		_label_dica_intro.modulate.a = 1.0
		return
	_label_dica_intro.modulate.a = 0.0
	_tween_dica_intro = create_tween()
	_tween_dica_intro.tween_property(_label_dica_intro, "modulate:a", 1.0, maxf(0.05, duracao_fade_in))


func ocultar_dica_intro(duracao_fade_out: float = 0.45) -> void:
	if _label_dica_intro == null or not _label_dica_intro.visible:
		return
	if _tween_dica_intro != null and _tween_dica_intro.is_valid():
		_tween_dica_intro.kill()
	if DisplayServer.get_name() == "headless":
		_label_dica_intro.modulate.a = 0.0
		_label_dica_intro.visible = false
		return
	_tween_dica_intro = create_tween()
	_tween_dica_intro.tween_property(_label_dica_intro, "modulate:a", 0.0, maxf(0.05, duracao_fade_out))
	_tween_dica_intro.tween_callback(func() -> void:
		if _label_dica_intro != null:
			_label_dica_intro.visible = false
	)


func obter_label_dica_intro() -> Label:
	return _label_dica_intro


func _criar_label_pensamento() -> void:
	if _label_pensamento != null:
		return
	_label_pensamento = Label.new()
	_label_pensamento.name = "LabelPensamento"
	_label_pensamento.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_pensamento.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label_pensamento.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_label_pensamento.offset_left = 120.0
	_label_pensamento.offset_right = -120.0
	_label_pensamento.offset_top = -316.0
	_label_pensamento.offset_bottom = -252.0
	_label_pensamento.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label_pensamento.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_pensamento.add_theme_font_size_override("font_size", 18)
	_label_pensamento.add_theme_color_override("font_color", Color(0.84, 0.85, 0.88, 1.0))
	_label_pensamento.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_label_pensamento.add_theme_constant_override("shadow_offset_x", 1)
	_label_pensamento.add_theme_constant_override("shadow_offset_y", 1)
	_label_pensamento.z_index = -1
	_label_pensamento.visible = false
	_label_pensamento.modulate.a = 0.0
	add_child(_label_pensamento)


func _tem_modal_cursor_visivel() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for node in tree.get_nodes_in_group("modal_cursor_ui"):
		if node is CanvasItem and (node as CanvasItem).is_visible_in_tree():
			return true
	return false


func _ocultar_pensamento_imediato() -> void:
	if _timer_pensamento != null and not _timer_pensamento.is_stopped():
		_timer_pensamento.stop()
	if _tween_pensamento != null and _tween_pensamento.is_valid():
		_tween_pensamento.kill()
		_tween_pensamento = null
	if _label_pensamento != null:
		_label_pensamento.modulate.a = 0.0
		_label_pensamento.visible = false
	_texto_pensamento_atual = ""
	exibindo_mensagem = false


func limpar_fila_pensamentos() -> void:
	_fila_pensamentos.clear()
	_pensamento_pendente_modal = {}
	_ocultar_pensamento_imediato()


func limpar_pensamentos_madrugada() -> void:
	limpar_fila_pensamentos()
	definir_alerta_urgente_madrugada("", false)
	definir_mensagem_canto_madrugada("", false)
	if _legenda_radio != null and _legenda_radio.has_method("ocultar_legenda_imediato"):
		_legenda_radio.ocultar_legenda_imediato()


func _radio_legenda_ativa() -> bool:
	return _legenda_radio != null and _legenda_radio.has_method("esta_exibindo_legenda_visivel") and _legenda_radio.esta_exibindo_legenda_visivel()


func _ao_radio_legenda_iniciada() -> void:
	if _label_pensamento != null and _label_pensamento.visible and not _texto_pensamento_atual.is_empty():
		var texto_interrompido := _texto_pensamento_atual
		_ocultar_pensamento_imediato()
		if _fila_pensamentos.is_empty() or str(_fila_pensamentos[0].get("texto", "")) != texto_interrompido:
			_fila_pensamentos.push_front({"texto": texto_interrompido, "duracao": 3.0})


static func calcular_tempo_exibicao_texto(texto: String) -> float:
	return clampf(1.8 + (float(texto.length()) * 0.048), 2.8, 6.5)


func _ao_radio_legenda_encerrada() -> void:
	_processar_fila_pensamentos()


func _tentar_exibir_pensamento_pendente() -> void:
	if _pensamento_pendente_modal.is_empty():
		_processar_fila_pensamentos()
		return
	if _tem_modal_cursor_visivel():
		return
	var p := _pensamento_pendente_modal
	_pensamento_pendente_modal = {}
	call_deferred("mostrar_pensamento", str(p.get("texto", "")), float(p.get("duracao", -1.0)), bool(p.get("imediato", false)))


func mostrar_pensamento(texto: String, duracao: float = -1.0, imediato: bool = false) -> void:
	if texto.is_empty():
		return
	if GameManager.instance != null and GameManager.instance.em_pesadelo:
		return
	var eh_madrugada2 := GameManager.instance != null and GameManager.instance.evento_madrugada_dia2_ativo
	var eh_imediato := imediato or eh_madrugada2 or (GameManager.instance != null and bool(GameManager.instance.get("_proximo_pensamento_imediato")))
	var tempo_dinamico := calcular_tempo_exibicao_texto(texto)
	var duracao_efetiva := tempo_dinamico if duracao <= 0.0 else maxf(duracao, tempo_dinamico)

	if _tem_modal_cursor_visivel():
		_pensamento_pendente_modal = {"texto": texto, "duracao": duracao_efetiva, "imediato": eh_imediato}
		_ocultar_pensamento_imediato()
		return
	_criar_label_pensamento()
	if _label_pensamento == null:
		return

	if DisplayServer.get_name() == "headless":
		if eh_imediato:
			_fila_pensamentos.clear()
		_ocultar_pensamento_imediato()
		exibindo_mensagem = true
		_texto_pensamento_atual = texto
		_label_pensamento.text = '"%s"' % texto
		_label_pensamento.visible = true
		_label_pensamento.modulate.a = 1.0
		return

	if texto == _texto_pensamento_atual and (exibindo_mensagem or (not eh_imediato)):
		return
	if not eh_imediato and not _fila_pensamentos.is_empty() and str(_fila_pensamentos[-1].get("texto", "")) == texto:
		return

	# Pensamentos imediatos (ou durante Madrugada 2) limpam pendências e substituem o texto atual
	# sem encavalamento na tela.
	if eh_imediato:
		_fila_pensamentos.clear()
		if exibindo_mensagem and not _radio_legenda_ativa():
			_substituir_pensamento_suave(texto, duracao_efetiva)
			return
		if not _radio_legenda_ativa():
			_exibir_pensamento_agora(texto, duracao_efetiva)
			return

	if exibindo_mensagem or _radio_legenda_ativa():
		if _fila_pensamentos.size() < 6:
			_fila_pensamentos.append({"texto": texto, "duracao": duracao_efetiva})
		return

	_exibir_pensamento_agora(texto, duracao_efetiva)


func _substituir_pensamento_suave(texto: String, duracao: float) -> void:
	if _timer_pensamento != null and not _timer_pensamento.is_stopped():
		_timer_pensamento.stop()
	if _tween_pensamento != null and _tween_pensamento.is_valid():
		_tween_pensamento.kill()
		_tween_pensamento = null
	if _label_pensamento == null or not _label_pensamento.visible:
		_exibir_pensamento_agora(texto, duracao)
		return
	_texto_pensamento_atual = texto
	exibindo_mensagem = true
	_tween_pensamento = create_tween()
	_tween_pensamento.tween_property(_label_pensamento, "modulate:a", 0.0, 0.12)
	_tween_pensamento.tween_callback(func() -> void:
		_exibir_pensamento_agora(texto, duracao)
	)


func _exibir_pensamento_agora(texto: String, duracao: float) -> void:
	if _label_pensamento == null:
		return
	if _timer_pensamento == null:
		_timer_pensamento = Timer.new()
		_timer_pensamento.name = "TimerPensamentoHUD"
		_timer_pensamento.one_shot = true
		_timer_pensamento.timeout.connect(_ao_expirar_timer_pensamento)
		add_child(_timer_pensamento)

	_timer_pensamento.stop()
	if _tween_pensamento != null and _tween_pensamento.is_valid():
		_tween_pensamento.kill()
		_tween_pensamento = null

	exibindo_mensagem = true
	_texto_pensamento_atual = texto
	_label_pensamento.text = '"%s"' % texto
	_label_pensamento.visible = true
	_label_pensamento.modulate.a = 0.0

	_tween_pensamento = create_tween()
	_tween_pensamento.tween_property(_label_pensamento, "modulate:a", 1.0, 0.30)
	_timer_pensamento.wait_time = maxf(0.5, duracao) + 0.30
	_timer_pensamento.start()


func _ao_expirar_timer_pensamento() -> void:
	if _tween_pensamento != null and _tween_pensamento.is_valid():
		_tween_pensamento.kill()
		_tween_pensamento = null
	if _label_pensamento == null:
		exibindo_mensagem = false
		_texto_pensamento_atual = ""
		_processar_fila_pensamentos()
		return
	_tween_pensamento = create_tween()
	_tween_pensamento.tween_property(_label_pensamento, "modulate:a", 0.0, 0.45)
	_tween_pensamento.tween_callback(func() -> void:
		if _label_pensamento != null:
			_label_pensamento.visible = false
		_texto_pensamento_atual = ""
		exibindo_mensagem = false
		_processar_fila_pensamentos()
	)


func _processar_fila_pensamentos() -> void:
	if exibindo_mensagem or _radio_legenda_ativa() or _tem_modal_cursor_visivel():
		return
	if GameManager.instance != null and GameManager.instance.em_pesadelo:
		_fila_pensamentos.clear()
		return
	if _fila_pensamentos.is_empty():
		return
	var proximo: Dictionary = _fila_pensamentos.pop_front()
	_exibir_pensamento_agora(str(proximo.get("texto", "")), float(proximo.get("duracao", 3.0)))


func obter_tela_game_over() -> TelaGameOver:
	return _tela_game_over


func _criar_painel_sequencia() -> void:
	_painel_sequencia = PainelSequenciaInteracao.new()
	_painel_sequencia.name = "PainelSequenciaInteracao"
	add_child(_painel_sequencia)


func _criar_minigame_timing() -> void:
	if _minigame_timing != null:
		return
	_minigame_timing = MINIGAME_TIMING_HUD.new()
	_minigame_timing.definir_usando_controle(usando_controle)
	_minigame_timing.timing_iniciado.connect(func(_t: String): _atualizar_prompt_interacao())
	_minigame_timing.timing_finalizado.connect(func(_s: bool): _atualizar_prompt_interacao())
	add_child(_minigame_timing)


func _criar_interacao_segurar() -> void:
	if _interacao_segurar != null:
		return
	_interacao_segurar = INTERACAO_SEGURAR.new()
	_interacao_segurar.definir_usando_controle(usando_controle)
	_interacao_segurar.segurar_iniciado.connect(func(_r: String): _atualizar_prompt_interacao())
	_interacao_segurar.segurar_concluido.connect(func(): _atualizar_prompt_interacao())
	_interacao_segurar.segurar_cancelado.connect(func(): _atualizar_prompt_interacao())
	add_child(_interacao_segurar)


func obter_minigame_timing() -> Control:
	return _minigame_timing


func obter_interacao_segurar() -> Control:
	return _interacao_segurar


func esta_em_minigame_timing() -> bool:
	return _minigame_timing != null and _minigame_timing.esta_ativo()


func esta_em_interacao_segurar() -> bool:
	return _interacao_segurar != null and _interacao_segurar.esta_ativo()


func iniciar_timing(
	callback: Callable,
	alvo_3d: Node3D = null,
	titulo: String = "",
	ponto_ancora: Vector3 = Vector3.INF
) -> void:
	_criar_minigame_timing()
	cancelar_segurar()
	if _minigame_timing != null:
		_minigame_timing.iniciar_timing(callback, alvo_3d, titulo, ponto_ancora)


func cancelar_timing() -> void:
	if _minigame_timing != null:
		_minigame_timing.cancelar_timing()


func iniciar_segurar(
	alvo: Node3D,
	duracao: float,
	ao_concluir: Callable,
	rotulo: String = "",
	ao_progresso: Callable = Callable(),
	ao_cancelar: Callable = Callable(),
	ponto_ancora: Vector3 = Vector3.INF
) -> void:
	_criar_interacao_segurar()
	cancelar_timing()
	if _interacao_segurar != null:
		_interacao_segurar.iniciar_segurar(alvo, duracao, ao_concluir, rotulo, ao_progresso, ao_cancelar, ponto_ancora)


func cancelar_segurar() -> void:
	if _interacao_segurar != null:
		_interacao_segurar.cancelar_segurar()


func _criar_prompt_interacao() -> void:
	_label_prompt_interacao = Label.new()
	_label_prompt_interacao.name = "LabelPromptInteracao"
	_label_prompt_interacao.anchor_left = 0.5
	_label_prompt_interacao.anchor_right = 0.5
	_label_prompt_interacao.anchor_top = 0.5
	_label_prompt_interacao.anchor_bottom = 0.5
	_label_prompt_interacao.offset_left = -260.0
	_label_prompt_interacao.offset_right = 260.0
	_label_prompt_interacao.offset_top = 28.0
	_label_prompt_interacao.offset_bottom = 60.0
	_label_prompt_interacao.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_prompt_interacao.add_theme_font_size_override("font_size", 14)
	_label_prompt_interacao.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.95))
	_label_prompt_interacao.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_label_prompt_interacao.add_theme_constant_override("shadow_offset_x", 1)
	_label_prompt_interacao.add_theme_constant_override("shadow_offset_y", 1)
	_label_prompt_interacao.visible = false
	add_child(_label_prompt_interacao)


func _ao_interagivel_focado_alterado(alvo: Interactable) -> void:
	_alvo_focado_atual = alvo
	_atualizar_prompt_interacao()


func _atualizar_prompt_interacao() -> void:
	if _label_prompt_interacao == null:
		return

	if _alvo_focado_atual == null or not is_instance_valid(_alvo_focado_atual) or not _alvo_focado_atual.pode_interagir():
		_label_prompt_interacao.visible = false
		return

	if (menu_medicamentos != null and menu_medicamentos.visible) or (painel_leitura != null and painel_leitura.visible) or (_painel_debug != null and _painel_debug.visible) or esta_em_minigame_timing() or esta_em_interacao_segurar() or (player != null and (player.esta_em_interacao_sequencia() or (player.has_method("esta_olhando_janela") and player.esta_olhando_janela()))):
		_label_prompt_interacao.visible = false
		return

	var prompt := _alvo_focado_atual.prompt_interacao
	var key_interact := obter_etiqueta_acao(&"interact")
	var novo_prompt_txt := ""
	if _alvo_focado_atual.exigir_sequencia_direcional:
		novo_prompt_txt = "%s %s (%d setas • %.1fs)" % [
			key_interact,
			prompt,
			_alvo_focado_atual.tamanho_sequencia,
			_alvo_focado_atual.tempo_limite_sequencia
		]
	elif _alvo_focado_atual.has_method("usa_interacao_segurar") and bool(_alvo_focado_atual.usa_interacao_segurar()):
		novo_prompt_txt = "Segure %s %s" % [key_interact, prompt]
	else:
		novo_prompt_txt = "%s %s" % [key_interact, prompt]

	if novo_prompt_txt != _ultimo_texto_prompt:
		_ultimo_texto_prompt = novo_prompt_txt
		_label_prompt_interacao.text = novo_prompt_txt

	if not _label_prompt_interacao.visible:
		_label_prompt_interacao.visible = true


func _ao_sequencia_iniciada(sequencia: Array[int], tempo_limite: float, titulo: String) -> void:
	cancelar_timing()
	cancelar_segurar()
	if _label_prompt_interacao:
		_label_prompt_interacao.visible = false
	if _temporizador:
		_temporizador.stop()
	if _barra:
		_barra.hide()
	if _painel_sequencia:
		_painel_sequencia.mostrar_sequencia(sequencia, tempo_limite, titulo)


func _ao_sequencia_passo(indice: int, total: int) -> void:
	if _painel_sequencia:
		_painel_sequencia.atualizar_passo(indice, total)


func _ao_sequencia_erro(motivo: String, nova_sequencia: Array[int], tempo_restante: float) -> void:
	if _painel_sequencia:
		_painel_sequencia.registrar_erro(motivo, nova_sequencia, tempo_restante)
	if _filtro_delusio:
		_filtro_delusio.registrar_impulso_tensao(0.42)


func _ao_sequencia_tempo(restante: float, limite: float) -> void:
	if _painel_sequencia:
		_painel_sequencia.atualizar_tempo(restante, limite)


func _ao_sequencia_finalizada(sucesso: bool) -> void:
	if _painel_sequencia:
		_painel_sequencia.finalizar(sucesso)
	_atualizar_prompt_interacao()


func _criar_hotbar() -> void:
	_barra = MarginContainer.new()
	_barra.name = "Hotbar"
	_barra.anchor_left = 0.5
	_barra.anchor_right = 0.5
	_barra.anchor_top = 1.0
	_barra.anchor_bottom = 1.0
	_barra.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_barra.offset_left = -183.0
	_barra.offset_right = 183.0
	_barra.offset_top = -70.0
	_barra.offset_bottom = -14.0
	_barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barra.visible = false
	add_child(_barra)

	var linha := HBoxContainer.new()
	linha.name = "Slots"
	linha.add_theme_constant_override("separation", 6)
	linha.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barra.add_child(linha)

	_estilo_normal = _criar_estilo_slot(false)
	_estilo_selecionado = _criar_estilo_slot(true)
	_estilo_destaque_lanterna = _criar_estilo_destaque_lanterna()
	for indice in Player.HOTBAR_SLOTS:
		var painel := PanelContainer.new()
		painel.name = "Slot%d" % (indice + 1)
		painel.custom_minimum_size = Vector2(56.0, 56.0)
		painel.pivot_offset = Vector2(28.0, 28.0)
		painel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		painel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		painel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		painel.add_theme_stylebox_override("panel", _estilo_normal)
		linha.add_child(painel)

		var conteudo := Control.new()
		conteudo.custom_minimum_size = Vector2(52.0, 52.0)
		conteudo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		painel.add_child(conteudo)

		var numero := Label.new()
		numero.text = str(indice + 1)
		numero.position = Vector2(3.0, 0.0)
		numero.mouse_filter = Control.MOUSE_FILTER_IGNORE
		numero.add_theme_font_size_override("font_size", 10)
		numero.add_theme_color_override("font_color", Color(0.72, 0.76, 0.82, 0.85))
		conteudo.add_child(numero)

		var icone := TextureRect.new()
		icone.anchor_left = 0.5
		icone.anchor_right = 0.5
		icone.anchor_top = 0.5
		icone.anchor_bottom = 0.5
		icone.offset_left = -16.0
		icone.offset_right = 16.0
		icone.offset_top = -17.0
		icone.offset_bottom = 15.0
		icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
		conteudo.add_child(icone)

		var nome_item := Label.new()
		nome_item.name = "Item"
		nome_item.anchor_left = 0.0
		nome_item.anchor_right = 1.0
		nome_item.anchor_top = 1.0
		nome_item.anchor_bottom = 1.0
		nome_item.offset_left = 2.0
		nome_item.offset_right = -2.0
		nome_item.offset_top = -13.0
		nome_item.offset_bottom = 0.0
		nome_item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nome_item.clip_text = true
		nome_item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nome_item.add_theme_font_size_override("font_size", 9)
		conteudo.add_child(nome_item)

		var quantidade := Label.new()
		quantidade.name = "Quantidade"
		quantidade.anchor_left = 1.0
		quantidade.anchor_right = 1.0
		quantidade.offset_left = -22.0
		quantidade.offset_right = -3.0
		quantidade.offset_top = 0.0
		quantidade.offset_bottom = 14.0
		quantidade.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		quantidade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		quantidade.add_theme_font_size_override("font_size", 10)
		conteudo.add_child(quantidade)

		var badge_f := Label.new()
		badge_f.name = "BadgeTeclaF"
		badge_f.text = "[F]"
		badge_f.anchor_left = 0.0
		badge_f.anchor_right = 1.0
		badge_f.anchor_top = 1.0
		badge_f.anchor_bottom = 1.0
		badge_f.offset_left = 2.0
		badge_f.offset_right = -2.0
		badge_f.offset_top = -14.0
		badge_f.offset_bottom = 0.0
		badge_f.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_f.add_theme_font_size_override("font_size", 10)
		badge_f.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45, 0.98))
		badge_f.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
		badge_f.add_theme_constant_override("shadow_offset_x", 1)
		badge_f.add_theme_constant_override("shadow_offset_y", 1)
		badge_f.visible = false
		conteudo.add_child(badge_f)

		_slots.append({"painel": painel, "icone": icone, "nome": nome_item, "quantidade": quantidade, "badge_f": badge_f})

	_temporizador = Timer.new()
	_temporizador.name = "HotbarHideTimer"
	_temporizador.one_shot = true
	_temporizador.wait_time = 3.0
	_temporizador.timeout.connect(_ocultar_hotbar)
	add_child(_temporizador)

	_timer_pulso_lanterna = Timer.new()
	_timer_pulso_lanterna.name = "TimerDestaqueLanterna"
	_timer_pulso_lanterna.one_shot = true
	_timer_pulso_lanterna.wait_time = 3.2
	_timer_pulso_lanterna.timeout.connect(encerrar_destaque_lanterna_liberada)
	add_child(_timer_pulso_lanterna)


func _sincronizar_hotbar() -> void:
	if not player:
		return
	for indice in Player.HOTBAR_SLOTS:
		var painel: PanelContainer = _slots[indice]["painel"]
		var item: Dictionary = player.obter_slot(indice)
		var id: StringName = item.get("id", &"")
		var quantidade: int = item.get("quantidade", 0)
		var rotulo: Label = _slots[indice]["quantidade"]
		var nome_item: Label = _slots[indice]["nome"]
		var icone_rect: TextureRect = _slots[indice]["icone"] as TextureRect
		var badge_f: Label = _slots[indice]["badge_f"] as Label

		var ocultar_lanterna := (id == &"lanterna") and (not player.lanterna_desbloqueada)
		painel.visible = not ocultar_lanterna
		if ocultar_lanterna:
			rotulo.text = ""
			nome_item.text = ""
			nome_item.tooltip_text = ""
			icone_rect.texture = null
			if badge_f != null:
				badge_f.visible = false
			continue

		rotulo.text = str(quantidade) if quantidade > 0 else ""
		nome_item.text = _nome_item_legivel(id) if id != &"lanterna" else ""
		nome_item.tooltip_text = str(id)
		if badge_f != null:
			badge_f.visible = (id == &"lanterna") and player.lanterna_desbloqueada
		if id == &"lanterna":
			_preparar_icone_lanterna()
			icone_rect.texture = _viewport_icone.get_texture()
		elif id == &"silver_tape":
			_preparar_icone_silver_tape()
			icone_rect.texture = _viewport_icone_silver_tape.get_texture()
		elif id == &"foice":
			_preparar_icone_foice()
			icone_rect.texture = _viewport_icone_foice.get_texture()
		elif id == &"machado":
			_preparar_icone_machado()
			icone_rect.texture = _viewport_icone_machado.get_texture()
		else:
			icone_rect.texture = null
	_atualizar_destaque()
	if menu_medicamentos != null and menu_medicamentos.visible:
		if _barra:
			_barra.hide()
		if _temporizador:
			_temporizador.stop()
		return
	if _barra:
		_barra.show()
	if _temporizador:
		_temporizador.wait_time = 3.5 if _destaque_lanterna_ativo else 3.0
		_temporizador.start()
	if _legenda_radio:
		_legenda_radio.atualizar_posicionamento_hotbar()


func _ao_lanterna_estado_alterado(acesa: bool) -> void:
	_atualizar_indicador_lanterna()
	if acesa and _destaque_lanterna_ativo:
		encerrar_destaque_lanterna_liberada()


func _ao_lanterna_desbloqueada_alterada(desbloqueada: bool) -> void:
	if not desbloqueada:
		encerrar_destaque_lanterna_liberada()
	_sincronizar_hotbar()
	_atualizar_indicador_lanterna()


func _ao_lanterna_liberada_ao_escurecer() -> void:
	ativar_destaque_lanterna_liberada()


func ativar_destaque_lanterna_liberada() -> void:
	if _slots.is_empty():
		return
	_destaque_lanterna_ativo = true
	_sincronizar_hotbar()
	_atualizar_indicador_lanterna()
	if _barra:
		_barra.show()
	if _temporizador:
		_temporizador.wait_time = 3.5
		_temporizador.start()

	var painel_lanterna: PanelContainer = _slots[0]["painel"]
	painel_lanterna.visible = true
	painel_lanterna.pivot_offset = painel_lanterna.size * 0.5
	painel_lanterna.add_theme_stylebox_override("panel", _estilo_destaque_lanterna)

	if _tween_pulso_lanterna != null and _tween_pulso_lanterna.is_valid():
		_tween_pulso_lanterna.kill()
	if DisplayServer.get_name() != "headless":
		_tween_pulso_lanterna = create_tween().set_loops()
		_tween_pulso_lanterna.tween_property(painel_lanterna, "scale", Vector2(1.13, 1.13), 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_tween_pulso_lanterna.parallel().tween_property(painel_lanterna, "modulate", Color(1.25, 1.15, 0.85, 1.0), 0.38)
		_tween_pulso_lanterna.tween_property(painel_lanterna, "scale", Vector2.ONE, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_tween_pulso_lanterna.parallel().tween_property(painel_lanterna, "modulate", Color.WHITE, 0.38)

	if _timer_pulso_lanterna != null:
		_timer_pulso_lanterna.stop()
		_timer_pulso_lanterna.start()


func encerrar_destaque_lanterna_liberada() -> void:
	_destaque_lanterna_ativo = false
	if _timer_pulso_lanterna != null:
		_timer_pulso_lanterna.stop()
	if _tween_pulso_lanterna != null and _tween_pulso_lanterna.is_valid():
		_tween_pulso_lanterna.kill()
		_tween_pulso_lanterna = null
	if not _slots.is_empty():
		var painel_lanterna: PanelContainer = _slots[0]["painel"]
		painel_lanterna.scale = Vector2.ONE
		painel_lanterna.modulate = Color.WHITE
	_atualizar_destaque()


func _ao_selecionar_slot(indice: int) -> void:
	if indice < 0 or indice >= Player.HOTBAR_SLOTS:
		return
	_atualizar_destaque()
	if menu_medicamentos != null and menu_medicamentos.visible:
		if _barra:
			_barra.hide()
		if _temporizador:
			_temporizador.stop()
		return
	if _barra:
		_barra.show()
	if _temporizador:
		_temporizador.start()
	if _legenda_radio:
		_legenda_radio.atualizar_posicionamento_hotbar()


func _atualizar_destaque() -> void:
	for indice in Player.HOTBAR_SLOTS:
		var painel: PanelContainer = _slots[indice]["painel"]
		if indice == 0 and _destaque_lanterna_ativo and player != null and player.lanterna_desbloqueada:
			painel.add_theme_stylebox_override("panel", _estilo_destaque_lanterna)
		else:
			painel.add_theme_stylebox_override("panel", _estilo_selecionado if indice == player.indice_slot_selecionado else _estilo_normal)


func _criar_estilo_destaque_lanterna() -> StyleBoxFlat:
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.20, 0.14, 0.04, 0.92)
	estilo.set_border_width_all(3)
	estilo.border_color = Color(1.0, 0.90, 0.48, 1.0)
	estilo.set_corner_radius_all(4)
	estilo.content_margin_left = 2.0
	estilo.content_margin_right = 2.0
	estilo.content_margin_top = 2.0
	estilo.content_margin_bottom = 2.0
	return estilo


func _criar_estilo_slot(selecionado: bool) -> StyleBoxFlat:
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.04, 0.05, 0.07, 0.78)
	var largura_borda := 2 if selecionado else 1
	estilo.set_border_width_all(largura_borda)
	estilo.border_color = Color(1.0, 0.82, 0.34, 1.0) if selecionado else Color(0.7, 0.75, 0.82, 0.7)
	estilo.set_corner_radius_all(4)
	estilo.content_margin_left = 2.0
	estilo.content_margin_right = 2.0
	estilo.content_margin_top = 2.0
	estilo.content_margin_bottom = 2.0
	return estilo


func _nome_item_legivel(id: StringName) -> String:
	var nome := str(id).replace("_", " ")
	if nome.length() > 10:
		nome = nome.substr(0, 9) + "…"
	return nome.capitalize()


func _preparar_icone_lanterna() -> void:
	if _viewport_icone:
		return
	_viewport_icone = SubViewport.new()
	_viewport_icone.name = "LanternaIconViewport"
	_viewport_icone.size = Vector2i(128, 128)
	_viewport_icone.transparent_bg = true
	_viewport_icone.own_world_3d = true
	_viewport_icone.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport_icone)

	var mundo_icone := Node3D.new()
	_viewport_icone.add_child(mundo_icone)
	var modelo := CENA_LANTERNA.instantiate() as Node3D
	modelo.rotation_degrees = Vector3(14.0, -35.0, -12.0)
	mundo_icone.add_child(modelo)

	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	luz.light_energy = 2.0
	mundo_icone.add_child(luz)

	var camera_icone := Camera3D.new()
	camera_icone.position = Vector3(0.22, 0.14, -0.22)
	camera_icone.fov = 35.0
	mundo_icone.add_child(camera_icone)
	camera_icone.look_at(Vector3(0.0, 0.0, -0.01))
	camera_icone.current = true


func _preparar_icone_silver_tape() -> void:
	if _viewport_icone_silver_tape:
		return
	_viewport_icone_silver_tape = SubViewport.new()
	_viewport_icone_silver_tape.name = "SilverTapeIconViewport"
	_viewport_icone_silver_tape.size = Vector2i(128, 128)
	_viewport_icone_silver_tape.transparent_bg = true
	_viewport_icone_silver_tape.own_world_3d = true
	_viewport_icone_silver_tape.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport_icone_silver_tape)

	var mundo_icone := Node3D.new()
	_viewport_icone_silver_tape.add_child(mundo_icone)
	var modelo := CENA_SILVER_TAPE.instantiate() as Node3D
	modelo.rotation_degrees = Vector3(25.0, 35.0, -10.0)
	mundo_icone.add_child(modelo)

	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	luz.light_energy = 2.5
	mundo_icone.add_child(luz)

	var camera_icone := Camera3D.new()
	camera_icone.position = Vector3(0.0, 0.04, 0.22)
	camera_icone.fov = 40.0
	mundo_icone.add_child(camera_icone)
	camera_icone.look_at(Vector3.ZERO)
	camera_icone.current = true


func _preparar_icone_foice() -> void:
	if _viewport_icone_foice:
		return
	_viewport_icone_foice = SubViewport.new()
	_viewport_icone_foice.name = "FoiceIconViewport"
	_viewport_icone_foice.size = Vector2i(128, 128)
	_viewport_icone_foice.transparent_bg = true
	_viewport_icone_foice.own_world_3d = true
	_viewport_icone_foice.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport_icone_foice)

	var mundo_icone := Node3D.new()
	_viewport_icone_foice.add_child(mundo_icone)
	var modelo := CENA_FOICE.instantiate() as Node3D
	modelo.scale = Vector3(0.35, 0.35, 0.35)
	modelo.position = Vector3(0.28, 0.05, 0.0)
	modelo.rotation_degrees = Vector3(0.0, 20.0, -25.0)
	var mat_madeira := load("res://materials/props/mat_foice_madeira.tres") as Material
	var mat_ferro := load("res://materials/props/mat_foice_ferro.tres") as Material
	for child in modelo.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi != null and mi.mesh != null:
			if mat_madeira != null and mi.mesh.get_surface_count() > 0:
				mi.set_surface_override_material(0, mat_madeira)
			if mat_ferro != null and mi.mesh.get_surface_count() > 1:
				mi.set_surface_override_material(1, mat_ferro)
	mundo_icone.add_child(modelo)

	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	luz.light_energy = 2.8
	mundo_icone.add_child(luz)

	var camera_icone := Camera3D.new()
	camera_icone.position = Vector3(0.0, 0.1, 2.2)
	camera_icone.fov = 42.0
	mundo_icone.add_child(camera_icone)
	camera_icone.look_at(Vector3(0.0, 0.05, 0.0))
	camera_icone.current = true


func _preparar_icone_machado() -> void:
	if _viewport_icone_machado:
		return
	_viewport_icone_machado = SubViewport.new()
	_viewport_icone_machado.name = "MachadoIconViewport"
	_viewport_icone_machado.size = Vector2i(128, 128)
	_viewport_icone_machado.transparent_bg = true
	_viewport_icone_machado.own_world_3d = true
	_viewport_icone_machado.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport_icone_machado)

	var mundo_icone := Node3D.new()
	_viewport_icone_machado.add_child(mundo_icone)
	var modelo := CENA_MACHADO.instantiate() as Node3D
	modelo.position = Vector3(0.0, -0.25, 0.0)
	modelo.rotation_degrees = Vector3(10.0, 55.0, -18.0)
	mundo_icone.add_child(modelo)

	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	luz.light_energy = 2.8
	mundo_icone.add_child(luz)

	var camera_icone := Camera3D.new()
	camera_icone.position = Vector3(0.0, 0.1, 1.15)
	camera_icone.fov = 40.0
	mundo_icone.add_child(camera_icone)
	camera_icone.look_at(Vector3(0.0, 0.05, 0.0))
	camera_icone.current = true


func _ocultar_hotbar() -> void:
	_barra.hide()


func _on_tarefas_atualizadas(_concluidas: int, _totais: int, mensagem: String) -> void:
	var em_m2 := GameManager.instance != null and GameManager.instance.evento_madrugada_dia2_ativo
	if em_m2:
		definir_modo_madrugada2_minimalista(true)
		return
	if label_tarefas and mensagem != _ultimo_texto_tarefas:
		_ultimo_texto_tarefas = mensagem
		label_tarefas.text = mensagem
	if _painel_lista_tarefas != null and _painel_lista_tarefas.esta_aberta():
		_painel_lista_tarefas.atualizar_lista()


func _on_status_temporario(mensagem: String) -> void:
	if GameManager.instance != null and GameManager.instance.evento_madrugada_dia2_ativo:
		definir_modo_madrugada2_minimalista(true)
		return
	if label_tarefas and mensagem != _ultimo_texto_tarefas:
		_ultimo_texto_tarefas = mensagem
		label_tarefas.text = mensagem
	_token_status_temp += 1
	var token_atual := _token_status_temp
	if DisplayServer.get_name() != "headless" and is_inside_tree():
		await get_tree().create_timer(3.0).timeout
		if is_instance_valid(self) and token_atual == _token_status_temp and GameManager.instance != null:
			GameManager.instance.atualizar_hud()


func _ao_game_over(resumo: Dictionary) -> void:
	cancelar_timing()
	cancelar_segurar()
	_aguardando_banner_noite = false
	if _tween_banner_noite and _tween_banner_noite.is_valid():
		_tween_banner_noite.kill()
	if _label_banner_noite != null:
		_label_banner_noite.visible = false
	if menu_medicamentos != null and menu_medicamentos.visible and menu_medicamentos.has_method("fechar"):
		menu_medicamentos.fechar()
	if painel_leitura != null and painel_leitura.visible and painel_leitura.has_method("fechar"):
		painel_leitura.fechar()
	if _painel_lista_tarefas != null and _painel_lista_tarefas.esta_aberta():
		_painel_lista_tarefas.fechar()
	if _tela_game_over != null:
		_tela_game_over.abrir(resumo)


func _ao_noite_sobrevivida(dia_concluido: int, dias_sobr: int, _novo_rec: bool) -> void:
	if _label_banner_noite == null:
		return
	if GameManager.instance != null and (GameManager.instance.em_pesadelo or GameManager.instance.evento_madrugada_ativo or GameManager.instance.jogo_encerrado):
		return
	_label_banner_noite.text = "NOITE %d SOBREVIVIDA  •  NOITES: %d" % [dia_concluido, dias_sobr]
	_label_banner_noite.visible = true

	if DisplayServer.get_name() == "headless":
		_label_banner_noite.modulate.a = 1.0
		_aguardando_banner_noite = false
		return

	_aguardando_banner_noite = true
	if _tween_banner_noite and _tween_banner_noite.is_valid():
		_tween_banner_noite.kill()
	_label_banner_noite.modulate.a = 0.0
	_tween_banner_noite = create_tween()
	_tween_banner_noite.tween_property(_label_banner_noite, "modulate:a", 1.0, 0.25)
	_tween_banner_noite.tween_interval(1.35)
	_tween_banner_noite.tween_property(_label_banner_noite, "modulate:a", 0.0, 0.35)
	_tween_banner_noite.tween_callback(func() -> void:
		_aguardando_banner_noite = false
		if _label_banner_noite != null:
			_label_banner_noite.visible = false
	)


func _on_dia_iniciado(_dia: int) -> void:
	limpar_fila_pensamentos()
	encerrar_destaque_lanterna_liberada()
	definir_alerta_urgente_madrugada("", false)
	definir_vinheta_esconderijo_madrugada(false)
	_sincronizar_hotbar()
	if _painel_lista_tarefas != null:
		_painel_lista_tarefas.atualizar_lista()
	if GameManager.instance != null and GameManager.instance.jogo_encerrado:
		return
	if _tela_game_over != null:
		_tela_game_over.fechar()
	if _painel_lista_tarefas != null and _painel_lista_tarefas.esta_aberta():
		_painel_lista_tarefas.atualizar_lista()
	_atualizar_label_timer_dia()
	_atualizar_indicador_lanterna()
	_atualizar_dica_debug()
	_iniciar_fluxo_abertura_manha()


func _atalhos_debug_ativos() -> bool:
	if GameManager.instance != null and GameManager.instance.has_method("esta_em_modo_debug"):
		if GameManager.instance.esta_em_modo_debug():
			return true
		return permitir_atalhos_debug_em_historia and (OS.has_feature("editor") or OS.is_debug_build())
	if GameManager.modo_jogo_selecionado == GameManager.MODO_DEBUG:
		return true
	return permitir_atalhos_debug_em_historia and (OS.has_feature("editor") or OS.is_debug_build())


func _eventos_debug_narrativos_ativos() -> bool:
	if GameManager.instance != null and GameManager.instance.has_method("esta_em_modo_debug"):
		return GameManager.instance.esta_em_modo_debug()
	return GameManager.modo_jogo_selecionado == GameManager.MODO_DEBUG


func _input(event: InputEvent) -> void:
	if GameManager.instance == null:
		var tipo := GameManager.detectar_dispositivo_evento(event)
		if tipo != -1:
			var novo_ctrl := (tipo == 1)
			if usando_controle != novo_ctrl:
				GameManager.usando_controle_global = novo_ctrl
				_ao_dispositivo_entrada_alterado(novo_ctrl)


func _unhandled_input(event: InputEvent) -> void:
	if GameManager.instance != null and (GameManager.instance.jogo_encerrado or GameManager.instance.em_pesadelo):
		return
	if event is InputEventKey and event.echo:
		return
	var apertou_caderno: bool = (
		(event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_X)
		or (InputMap.has_action("caderno_tarefas") and event.is_action_pressed("caderno_tarefas"))
	)
	if apertou_caderno:
		if not caderno_habilitado:
			return
		if (menu_medicamentos and menu_medicamentos.is_visible_in_tree()) or (painel_leitura and painel_leitura.is_visible_in_tree()) or (_painel_sequencia and _painel_sequencia.is_visible_in_tree()):
			return
		alternar_lista_tarefas()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_F1 and _atalhos_debug_ativos():
			alternar_painel_debug()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_V and _atalhos_debug_ativos():
			if not _tem_modal_cursor_visivel() and player != null:
				player.definir_debug_voo(not player.debug_voo_ativo, player.debug_noclip_ativo)
				_atualizar_dica_debug()
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_T and GameManager.instance and _atalhos_debug_ativos():
			if not _tem_modal_cursor_visivel():
				var prox_horario: int = (GameManager.instance.horario_atual + 1) % 3
				GameManager.instance.debug_definir_horario(prox_horario)
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_P and _atalhos_debug_ativos():
			if GameManager.instance != null and GameManager.instance.evento_madrugada_ativo:
				return
			if menu_medicamentos and menu_medicamentos.is_visible_in_tree():
				menu_medicamentos.fechar()
				_tentar_exibir_pensamento_pendente()
			else:
				abrir_menu_medicamentos()
		elif event.keycode == KEY_N and GameManager.instance and _atalhos_debug_ativos():
			if GameManager.instance.evento_madrugada_ativo:
				GameManager.instance.evento_madrugada_ativo = false
				GameManager.instance.dia_atual += 1
				if GameManager.instance.gerenciador_medicamentos != null:
					GameManager.instance.gerenciador_medicamentos.limpar_efeitos_diarios()
				GameManager.instance.iniciar_novo_dia()
			elif GameManager.instance.horario_atual != 2:
				GameManager.instance.iniciar_evento_terror()
			else:
				GameManager.instance.dia_atual += 1
				if GameManager.instance.gerenciador_medicamentos != null:
					GameManager.instance.gerenciador_medicamentos.limpar_efeitos_diarios()
				GameManager.instance.iniciar_novo_dia()
		elif event.keycode == KEY_F6 and GameManager.instance and _eventos_debug_narrativos_ativos():
			if _painel_debug != null and _painel_debug.visible:
				_painel_debug.fechar()
			GameManager.instance.debug_disparar_pesadelo_1()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F7 and GameManager.instance and _eventos_debug_narrativos_ativos():
			if _painel_debug != null and _painel_debug.visible:
				_painel_debug.fechar()
			GameManager.instance.debug_disparar_madrugada_1()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F8 and GameManager.instance and (_eventos_debug_narrativos_ativos() or _atalhos_debug_ativos() or OS.is_debug_build()):
			if _painel_debug != null and _painel_debug.visible:
				_painel_debug.fechar()
			GameManager.instance.debug_disparar_madrugada_2()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F9 and GameManager.instance and _eventos_debug_narrativos_ativos():
			if _painel_debug != null and _painel_debug.visible:
				_painel_debug.fechar()
			GameManager.instance.debug_ir_para_dia_3()
			get_viewport().set_input_as_handled()


func definir_modo_madrugada2_minimalista(ativo: bool) -> void:
	if ativo:
		if label_tarefas != null:
			label_tarefas.text = ""
			label_tarefas.visible = false
		_ultimo_texto_tarefas = ""
		if _label_dica_lista_tarefas != null:
			_label_dica_lista_tarefas.visible = false
		if _painel_lista_tarefas != null and _painel_lista_tarefas.esta_aberta():
			_painel_lista_tarefas.fechar()
		definir_alerta_urgente_madrugada("", false)
	else:
		var bloquear_ui := GameManager.instance != null and (GameManager.instance.em_pesadelo or GameManager.instance.jogo_encerrado)
		if not bloquear_ui:
			if label_tarefas != null:
				label_tarefas.visible = true
			if _label_dica_lista_tarefas != null:
				_label_dica_lista_tarefas.visible = caderno_habilitado


func definir_alerta_urgente_madrugada(texto: String, ativo: bool) -> void:
	if _tween_alerta_urgente != null and _tween_alerta_urgente.is_valid():
		_tween_alerta_urgente.kill()
		_tween_alerta_urgente = null

	var em_m2 := GameManager.instance != null and GameManager.instance.evento_madrugada_dia2_ativo
	if em_m2 or not ativo or texto.is_empty():
		if _painel_alerta_urgente != null:
			_painel_alerta_urgente.visible = false
		if _label_alerta_urgente != null:
			_label_alerta_urgente.text = ""
		return

	_garantir_alerta_urgente_madrugada()
	if _painel_alerta_urgente == null or _label_alerta_urgente == null:
		return

	_label_alerta_urgente.text = texto
	_painel_alerta_urgente.visible = true
	_painel_alerta_urgente.modulate = Color(1.0, 1.0, 1.0, 1.0)
	if DisplayServer.get_name() != "headless":
		_tween_alerta_urgente = create_tween().set_loops()
		_tween_alerta_urgente.tween_property(_painel_alerta_urgente, "modulate:a", 0.72, 0.42).set_trans(Tween.TRANS_SINE)
		_tween_alerta_urgente.tween_property(_painel_alerta_urgente, "modulate:a", 1.0, 0.42).set_trans(Tween.TRANS_SINE)


func esta_alerta_urgente_madrugada_ativo() -> bool:
	return _painel_alerta_urgente != null and _painel_alerta_urgente.visible


func obter_texto_alerta_urgente_madrugada() -> String:
	return _label_alerta_urgente.text if (_label_alerta_urgente != null and esta_alerta_urgente_madrugada_ativo()) else ""


func _garantir_alerta_urgente_madrugada() -> void:
	if _painel_alerta_urgente != null:
		return

	_painel_alerta_urgente = PanelContainer.new()
	_painel_alerta_urgente.name = "PainelAlertaUrgenteMadrugada"
	_painel_alerta_urgente.anchor_left = 0.5
	_painel_alerta_urgente.anchor_right = 0.5
	_painel_alerta_urgente.anchor_top = 0.20
	_painel_alerta_urgente.anchor_bottom = 0.20
	_painel_alerta_urgente.offset_left = -290.0
	_painel_alerta_urgente.offset_right = 290.0
	_painel_alerta_urgente.offset_top = -32.0
	_painel_alerta_urgente.offset_bottom = 32.0
	_painel_alerta_urgente.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painel_alerta_urgente.visible = false

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.01, 0.02, 0.88)
	sb.border_color = Color(0.95, 0.16, 0.16, 0.96)
	sb.set_border_width_all(2)
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	_painel_alerta_urgente.add_theme_stylebox_override("panel", sb)

	_label_alerta_urgente = Label.new()
	_label_alerta_urgente.name = "LabelAlertaUrgente"
	_label_alerta_urgente.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_alerta_urgente.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label_alerta_urgente.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_alerta_urgente.add_theme_font_size_override("font_size", 26)
	_label_alerta_urgente.add_theme_color_override("font_color", Color(1.0, 0.96, 0.96, 1.0))
	_label_alerta_urgente.add_theme_color_override("font_outline_color", Color(0.65, 0.02, 0.02, 1.0))
	_label_alerta_urgente.add_theme_constant_override("outline_size", 4)
	_painel_alerta_urgente.add_child(_label_alerta_urgente)
	add_child(_painel_alerta_urgente)


func definir_vinheta_esconderijo_madrugada(ativa: bool) -> void:
	if _tween_vinheta_madrugada != null and _tween_vinheta_madrugada.is_valid():
		_tween_vinheta_madrugada.kill()
		_tween_vinheta_madrugada = null

	if _overlay_esconderijo_madrugada == null:
		if not ativa:
			return
		_overlay_esconderijo_madrugada = ColorRect.new()
		_overlay_esconderijo_madrugada.name = "VinhetaEsconderijoMadrugada"
		_overlay_esconderijo_madrugada.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_overlay_esconderijo_madrugada.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay_esconderijo_madrugada.z_index = -3
		var shader := Shader.new()
		shader.code = """
shader_type canvas_item;
uniform float intensidade = 0.0;
void fragment() {
	vec2 d = UV - vec2(0.5);
	float vig = smoothstep(0.24, 0.72, length(d));
	COLOR = vec4(0.0, 0.0, 0.0, vig * intensidade);
}
"""
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("intensidade", 0.0)
		_overlay_esconderijo_madrugada.material = mat
		_overlay_esconderijo_madrugada.visible = false
		add_child(_overlay_esconderijo_madrugada)

	var mat_ov := _overlay_esconderijo_madrugada.material as ShaderMaterial
	if mat_ov == null:
		return
	var alvo := 0.82 if ativa else 0.0
	if ativa:
		_overlay_esconderijo_madrugada.visible = true
	if DisplayServer.get_name() == "headless":
		mat_ov.set_shader_parameter("intensidade", alvo)
		_overlay_esconderijo_madrugada.visible = ativa
		return
	var atual := float(mat_ov.get_shader_parameter("intensidade"))
	_tween_vinheta_madrugada = create_tween()
	_tween_vinheta_madrugada.tween_method(func(v: float) -> void:
		if mat_ov != null:
			mat_ov.set_shader_parameter("intensidade", v), atual, alvo, 0.45)
	if not ativa:
		_tween_vinheta_madrugada.tween_callback(func() -> void:
			if _overlay_esconderijo_madrugada != null:
				_overlay_esconderijo_madrugada.visible = false)


func disparar_flash_estatica_madrugada(duracao: float = 0.28) -> void:
	if _filtro_delusio != null and _filtro_delusio.has_method("registrar_impulso_tensao"):
		_filtro_delusio.registrar_impulso_tensao(0.75)

	if _flash_estatica_madrugada == null:
		_flash_estatica_madrugada = ColorRect.new()
		_flash_estatica_madrugada.name = "FlashEstaticaMadrugada"
		_flash_estatica_madrugada.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_flash_estatica_madrugada.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_flash_estatica_madrugada.color = Color(0.88, 0.92, 0.95, 0.0)
		_flash_estatica_madrugada.visible = false
		add_child(_flash_estatica_madrugada)

	if DisplayServer.get_name() == "headless":
		return
	_flash_estatica_madrugada.visible = true
	_flash_estatica_madrugada.color.a = 0.42
	var tw := create_tween()
	tw.tween_property(_flash_estatica_madrugada, "color:a", 0.08, duracao * 0.4)
	tw.tween_property(_flash_estatica_madrugada, "color:a", 0.30, duracao * 0.25)
	tw.tween_property(_flash_estatica_madrugada, "color:a", 0.0, duracao * 0.35)
	tw.tween_callback(func() -> void:
		if _flash_estatica_madrugada != null:
			_flash_estatica_madrugada.visible = false)


func definir_mensagem_canto_madrugada(texto: String, ativo: bool) -> void:
	if _tween_mensagem_canto_madrugada != null and _tween_mensagem_canto_madrugada.is_valid():
		_tween_mensagem_canto_madrugada.kill()
		_tween_mensagem_canto_madrugada = null

	if not ativo or texto.is_empty():
		if _label_mensagem_canto_madrugada != null:
			_label_mensagem_canto_madrugada.text = ""
			_label_mensagem_canto_madrugada.visible = false
			_label_mensagem_canto_madrugada.modulate.a = 0.0
		return

	_garantir_mensagem_canto_madrugada()
	if _label_mensagem_canto_madrugada == null:
		return

	_label_mensagem_canto_madrugada.text = texto
	_label_mensagem_canto_madrugada.visible = true
	if DisplayServer.get_name() == "headless":
		_label_mensagem_canto_madrugada.modulate.a = 1.0
	else:
		_label_mensagem_canto_madrugada.modulate.a = 0.0
		_tween_mensagem_canto_madrugada = create_tween()
		_tween_mensagem_canto_madrugada.tween_property(_label_mensagem_canto_madrugada, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)


func esta_mensagem_canto_madrugada_ativa() -> bool:
	return _label_mensagem_canto_madrugada != null and _label_mensagem_canto_madrugada.visible and not _label_mensagem_canto_madrugada.text.is_empty()


func obter_texto_mensagem_canto_madrugada() -> String:
	return _label_mensagem_canto_madrugada.text if esta_mensagem_canto_madrugada_ativa() else ""


func _garantir_mensagem_canto_madrugada() -> void:
	if _label_mensagem_canto_madrugada != null:
		return

	_label_mensagem_canto_madrugada = Label.new()
	_label_mensagem_canto_madrugada.name = "LabelMensagemCantoMadrugada"
	_label_mensagem_canto_madrugada.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_label_mensagem_canto_madrugada.offset_left = 34.0
	_label_mensagem_canto_madrugada.offset_top = 34.0
	_label_mensagem_canto_madrugada.offset_right = 400.0
	_label_mensagem_canto_madrugada.offset_bottom = 70.0
	_label_mensagem_canto_madrugada.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label_mensagem_canto_madrugada.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label_mensagem_canto_madrugada.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_mensagem_canto_madrugada.add_theme_font_size_override("font_size", 18)
	_label_mensagem_canto_madrugada.add_theme_color_override("font_color", Color(0.86, 0.86, 0.82, 0.92))
	_label_mensagem_canto_madrugada.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	_label_mensagem_canto_madrugada.add_theme_constant_override("shadow_offset_x", 1)
	_label_mensagem_canto_madrugada.add_theme_constant_override("shadow_offset_y", 1)
	_label_mensagem_canto_madrugada.visible = false
	_label_mensagem_canto_madrugada.modulate.a = 0.0
	add_child(_label_mensagem_canto_madrugada)


func limpar_efeitos_para_fim_demo() -> void:
	cancelar_timing()
	cancelar_segurar()
	_aguardando_banner_noite = false
	_token_status_temp += 1
	definir_alerta_urgente_madrugada("", false)
	definir_mensagem_canto_madrugada("", false)
	definir_vinheta_esconderijo_madrugada(false)
	if _tween_vinheta_madrugada != null and _tween_vinheta_madrugada.is_valid():
		_tween_vinheta_madrugada.kill()
		_tween_vinheta_madrugada = null
	if _overlay_esconderijo_madrugada != null:
		_overlay_esconderijo_madrugada.visible = false
	if _flash_estatica_madrugada != null:
		_flash_estatica_madrugada.visible = false
	if _corte_preto_jumpscare != null:
		_corte_preto_jumpscare.visible = false
	if _tween_banner_noite != null and _tween_banner_noite.is_valid():
		_tween_banner_noite.kill()
		_tween_banner_noite = null
	if _label_banner_noite != null:
		_label_banner_noite.visible = false
	if _label_prompt_interacao != null:
		_label_prompt_interacao.visible = false
	if _legenda_radio != null:
		_legenda_radio.visible = false
	if _label_dica_intro != null:
		_label_dica_intro.visible = false
	if _painel_sequencia != null:
		_painel_sequencia.visible = false
	if _filtro_delusio != null:
		_filtro_delusio.visible = false
		_filtro_delusio.set_process(false)
	if reticula != null:
		reticula.visible = false
	_ocultar_interface_fazenda_em_pesadelo()
	limpar_fila_pensamentos()
