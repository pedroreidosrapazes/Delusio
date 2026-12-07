class_name PainelDebugMode
extends Control

## Painel interativo do Debug Mode (aberto com [F1]).
## Permite alterar horário/dia, voar/noclip, ajustar velocidade, teleportar pelo mapa
## e acionar ou liberar mecânicas de gameplay em tempo real.

signal painel_aberto()
signal painel_fechado()

const GRUPO_MODAL_CURSOR := "modal_cursor_ui"
const GRUPO_PAINEL_DEBUG := "painel_debug_mode"

var _painel: PanelContainer
var _label_status: Label
var _label_hora_slider: Label
var _slider_hora: HSlider
var _check_congelar_tempo: CheckBox
var _check_voar: CheckBox
var _check_noclip: CheckBox
var _check_lanterna_livre: CheckBox
var _check_ordem_livre: CheckBox
var _check_interacao_livre: CheckBox
var _grid_teleporte: GridContainer
var _atualizando_ui: bool = false
var _ultimo_status_txt: String = ""
var _ultimo_hora_slider_txt: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GRUPO_MODAL_CURSOR)
	add_to_group(GRUPO_PAINEL_DEBUG)
	z_index = 60
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	_construir_interface()


func esta_aberto() -> bool:
	return visible


func alternar() -> void:
	if visible:
		fechar()
	else:
		abrir()


func abrir() -> void:
	if visible:
		return
	_reconstruir_teleportes()
	atualizar_estado()
	visible = true
	set_process(true)
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	painel_aberto.emit()


func fechar() -> void:
	if not visible:
		return
	visible = false
	set_process(false)
	var tree := get_tree()
	if tree != null and DisplayServer.get_name() != "headless":
		var outro_modal_cursor := false
		for node in tree.get_nodes_in_group(GRUPO_MODAL_CURSOR):
			if node != self and node is CanvasItem and (node as CanvasItem).is_visible_in_tree():
				outro_modal_cursor = true
				break
		if not tree.paused and not outro_modal_cursor:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	painel_fechado.emit()


func _process(_delta: float) -> void:
	if visible:
		atualizar_estado()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		fechar()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func _construir_interface() -> void:
	var fundo := ColorRect.new()
	fundo.name = "FundoEscuroDebug"
	fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fundo.color = Color(0.02, 0.025, 0.035, 0.48)
	fundo.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(fundo)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	_painel = PanelContainer.new()
	_painel.name = "PainelContainerDebug"
	_painel.custom_minimum_size = Vector2(760.0, 520.0)
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.07, 0.08, 0.10, 0.94)
	estilo.set_border_width_all(2)
	estilo.border_color = TemaSurvivalHorror.COR_STATUS_AMBAR
	estilo.set_corner_radius_all(6)
	estilo.content_margin_left = 18.0
	estilo.content_margin_right = 18.0
	estilo.content_margin_top = 14.0
	estilo.content_margin_bottom = 14.0
	_painel.add_theme_stylebox_override("panel", estilo)
	center.add_child(_painel)

	var vbox_raiz := VBoxContainer.new()
	vbox_raiz.add_theme_constant_override("separation", 10)
	_painel.add_child(vbox_raiz)

	# Cabeçalho
	var hbox_top := HBoxContainer.new()
	hbox_top.add_theme_constant_override("separation", 12)
	vbox_raiz.add_child(hbox_top)

	var lbl_titulo := Label.new()
	lbl_titulo.text = "DEBUG MODE  •  PAINEL DE CONTROLE LIVRE"
	lbl_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_titulo.add_theme_font_size_override("font_size", 18)
	lbl_titulo.add_theme_color_override("font_color", TemaSurvivalHorror.COR_STATUS_AMBAR)
	hbox_top.add_child(lbl_titulo)

	var btn_fechar := _criar_botao("Fechar [F1]", func() -> void: fechar())
	btn_fechar.custom_minimum_size = Vector2(120.0, 30.0)
	hbox_top.add_child(btn_fechar)

	_label_status = Label.new()
	_label_status.name = "LabelStatusDebug"
	_label_status.add_theme_font_size_override("font_size", 12)
	_label_status.add_theme_color_override("font_color", Color(0.84, 0.87, 0.91, 1.0))
	vbox_raiz.add_child(_label_status)

	var sep_top := HSeparator.new()
	vbox_raiz.add_child(sep_top)

	# Corpo rolável
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720.0, 410.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox_raiz.add_child(scroll)

	var conteudo := VBoxContainer.new()
	conteudo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conteudo.add_theme_constant_override("separation", 12)
	scroll.add_child(conteudo)

	_construir_secao_horario(conteudo)
	_construir_secao_eventos_narrativos(conteudo)
	_construir_secao_movimentacao(conteudo)
	_construir_secao_teleporte(conteudo)
	_construir_secao_mecanicas(conteudo)


func _construir_secao_eventos_narrativos(pai: VBoxContainer) -> void:
	pai.add_child(_criar_subtitulo("TESTE DE EVENTOS NARRATIVOS"))

	var grid_eventos := GridContainer.new()
	grid_eventos.columns = 2
	grid_eventos.add_theme_constant_override("h_separation", 6)
	grid_eventos.add_theme_constant_override("v_separation", 6)
	pai.add_child(grid_eventos)

	var eventos: Array[Dictionary] = [
		{"txt": "Testar Pesadelo 1 [F6]", "fn": _acao_testar_pesadelo},
		{"txt": "Testar Madrugada 1 (Porta Aberta) [F7]", "fn": _acao_testar_madrugada_1},
		{"txt": "Testar Madrugada 2 (Terror em 3 Atos) [F8]", "fn": _acao_testar_madrugada_2},
		{"txt": "Ir para Dia 3 (Manhã) [F9]", "fn": _acao_ir_para_dia_3},
	]
	for ev in eventos:
		var btn := _criar_botao(str(ev["txt"]), ev["fn"] as Callable)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid_eventos.add_child(btn)


func _construir_secao_horario(pai: VBoxContainer) -> void:
	pai.add_child(_criar_subtitulo("1. HORÁRIO, CLIMA E DIAS"))

	var hbox_periodos := HBoxContainer.new()
	hbox_periodos.add_theme_constant_override("separation", 6)
	pai.add_child(hbox_periodos)
	hbox_periodos.add_child(_criar_botao("Manhã (06:00)", func() -> void: _executar_gm("debug_definir_horario", [0, 0.0])))
	hbox_periodos.add_child(_criar_botao("Meio-dia (12:00)", func() -> void: _executar_gm("debug_definir_horario", [0, 0.5])))
	hbox_periodos.add_child(_criar_botao("Tarde (15:00)", func() -> void: _executar_gm("debug_definir_horario", [1, 0.75])))
	hbox_periodos.add_child(_criar_botao("Noite", func() -> void: _executar_gm("debug_definir_horario", [2])))
	hbox_periodos.add_child(_criar_botao("Madrugada (03:00)", func() -> void: _executar_gm("debug_iniciar_madrugada", [false])))

	var hbox_slider := HBoxContainer.new()
	hbox_slider.add_theme_constant_override("separation", 10)
	pai.add_child(hbox_slider)

	_label_hora_slider = Label.new()
	_label_hora_slider.text = "Hora do Dia: 06:00"
	_label_hora_slider.custom_minimum_size = Vector2(150.0, 0.0)
	_label_hora_slider.add_theme_font_size_override("font_size", 12)
	hbox_slider.add_child(_label_hora_slider)

	_slider_hora = HSlider.new()
	_slider_hora.min_value = 6.0
	_slider_hora.max_value = 18.0
	_slider_hora.step = 0.25
	_slider_hora.value = 6.0
	_slider_hora.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider_hora.value_changed.connect(func(valor: float) -> void:
		if _atualizando_ui:
			return
		_executar_gm("debug_definir_hora_dia", [valor])
		atualizar_estado()
	)
	hbox_slider.add_child(_slider_hora)

	var hbox_tempo := HBoxContainer.new()
	hbox_tempo.add_theme_constant_override("separation", 8)
	pai.add_child(hbox_tempo)

	_check_congelar_tempo = CheckBox.new()
	_check_congelar_tempo.text = "Congelar passagem do tempo"
	_check_congelar_tempo.toggled.connect(func(ativo: bool) -> void:
		if _atualizando_ui:
			return
		if GameManager.instance != null:
			GameManager.instance.debug_tempo_congelado = ativo
		atualizar_estado()
	)
	hbox_tempo.add_child(_check_congelar_tempo)

	hbox_tempo.add_child(_criar_botao("1x", func() -> void: _definir_escala_tempo(1.0)))
	hbox_tempo.add_child(_criar_botao("5x", func() -> void: _definir_escala_tempo(5.0)))
	hbox_tempo.add_child(_criar_botao("15x", func() -> void: _definir_escala_tempo(15.0)))
	hbox_tempo.add_child(_criar_botao("Dia -", func() -> void:
		if GameManager.instance != null:
			GameManager.instance.debug_definir_dia(GameManager.instance.dia_atual - 1)
	))
	hbox_tempo.add_child(_criar_botao("Dia +", func() -> void:
		if GameManager.instance != null:
			GameManager.instance.debug_definir_dia(GameManager.instance.dia_atual + 1)
	))
	hbox_tempo.add_child(_criar_botao("Reiniciar Dia", func() -> void:
		if GameManager.instance != null:
			GameManager.instance.iniciar_novo_dia()
	))


func _construir_secao_movimentacao(pai: VBoxContainer) -> void:
	pai.add_child(_criar_subtitulo("2. MOVIMENTAÇÃO LIVRE & EXPLORAÇÃO"))

	var hbox_voo := HBoxContainer.new()
	hbox_voo.add_theme_constant_override("separation", 12)
	pai.add_child(hbox_voo)

	_check_voar = CheckBox.new()
	_check_voar.text = "Modo Voar [V] (Espaço sobe / Ctrl ou C desce)"
	_check_voar.toggled.connect(func(ativo: bool) -> void:
		if _atualizando_ui:
			return
		var p := _obter_player()
		if p != null:
			p.definir_debug_voo(ativo, _check_noclip.button_pressed if ativo else false)
		atualizar_estado()
	)
	hbox_voo.add_child(_check_voar)

	_check_noclip = CheckBox.new()
	_check_noclip.text = "Atravessar Paredes (Noclip)"
	_check_noclip.toggled.connect(func(ativo: bool) -> void:
		if _atualizando_ui:
			return
		var p := _obter_player()
		if p != null:
			p.definir_debug_noclip(ativo)
		atualizar_estado()
	)
	hbox_voo.add_child(_check_noclip)

	var hbox_vel := HBoxContainer.new()
	hbox_vel.add_theme_constant_override("separation", 6)
	pai.add_child(hbox_vel)

	var lbl_vel := Label.new()
	lbl_vel.text = "Velocidade:"
	lbl_vel.add_theme_font_size_override("font_size", 12)
	hbox_vel.add_child(lbl_vel)

	for mult in [1.0, 2.0, 4.0, 8.0]:
		var m_val: float = mult
		hbox_vel.add_child(_criar_botao("%.0fx" % m_val, func() -> void:
			var p := _obter_player()
			if p != null:
				p.definir_debug_velocidade(m_val)
			atualizar_estado()
		))

	_check_lanterna_livre = CheckBox.new()
	_check_lanterna_livre.text = "Lanterna sempre livre"
	_check_lanterna_livre.toggled.connect(func(ativo: bool) -> void:
		if _atualizando_ui:
			return
		var p := _obter_player()
		if p != null:
			p.debug_lanterna_sempre_livre = ativo
			if ativo:
				p.definir_lanterna_desbloqueada(true, false)
	)
	hbox_vel.add_child(_check_lanterna_livre)

	hbox_vel.add_child(_criar_botao("Lanterna [F]", func() -> void:
		var p := _obter_player()
		if p != null:
			p.definir_lanterna_desbloqueada(true, false)
			p.alternar_lanterna()
	))


func _construir_secao_teleporte(pai: VBoxContainer) -> void:
	pai.add_child(_criar_subtitulo("3. TELEPORTE RÁPIDO PELO MAPA"))
	_grid_teleporte = GridContainer.new()
	_grid_teleporte.columns = 4
	_grid_teleporte.add_theme_constant_override("h_separation", 6)
	_grid_teleporte.add_theme_constant_override("v_separation", 6)
	pai.add_child(_grid_teleporte)
	_reconstruir_teleportes()


func _reconstruir_teleportes() -> void:
	if _grid_teleporte == null:
		return
	for filho in _grid_teleporte.get_children():
		filho.queue_free()

	if GameManager.instance == null or not GameManager.instance.has_method("debug_obter_pontos_teleporte"):
		return

	var pontos := GameManager.instance.debug_obter_pontos_teleporte()
	for ponto in pontos:
		var nome := str(ponto.get("nome", "Ponto"))
		var pos := ponto.get("pos", Vector3.ZERO) as Vector3
		var btn := _criar_botao(nome, func() -> void:
			var p := _obter_player()
			if p != null:
				p.teleportar_debug(pos)
			fechar()
		)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid_teleporte.add_child(btn)


func _construir_secao_mecanicas(pai: VBoxContainer) -> void:
	pai.add_child(_criar_subtitulo("4. MECÂNICAS, ITENS E EVENTOS"))

	var hbox_toggles := HBoxContainer.new()
	hbox_toggles.add_theme_constant_override("separation", 12)
	pai.add_child(hbox_toggles)

	_check_ordem_livre = CheckBox.new()
	_check_ordem_livre.text = "Ordem Livre de Tarefas (Sem sequência obrigatória)"
	_check_ordem_livre.toggled.connect(func(ativo: bool) -> void:
		if _atualizando_ui:
			return
		_executar_gm("debug_definir_ordem_livre_tarefas", [ativo])
		atualizar_estado()
	)
	hbox_toggles.add_child(_check_ordem_livre)

	_check_interacao_livre = CheckBox.new()
	_check_interacao_livre.text = "Requisitos Livres (Cama/Lareira/Lenha/Fusíveis)"
	_check_interacao_livre.toggled.connect(func(ativo: bool) -> void:
		if _atualizando_ui:
			return
		_executar_gm("debug_definir_interacao_livre", [ativo])
		atualizar_estado()
	)
	hbox_toggles.add_child(_check_interacao_livre)

	var grid_acoes := GridContainer.new()
	grid_acoes.columns = 3
	grid_acoes.add_theme_constant_override("h_separation", 6)
	grid_acoes.add_theme_constant_override("v_separation", 6)
	pai.add_child(grid_acoes)

	var acoes: Array[Dictionary] = [
		{"txt": "Dar Ferramentas & Itens", "fn": _acao_dar_ferramentas},
		{"txt": "Destrancar Portas", "fn": func() -> void: _executar_gm("debug_destrancar_todas_portas", [])},
		{"txt": "Abrir Todas Portas", "fn": func() -> void: _executar_gm("debug_definir_todas_portas_abertas", [true])},
		{"txt": "Fechar Todas Portas", "fn": func() -> void: _executar_gm("debug_definir_todas_portas_abertas", [false])},
		{"txt": "Concluir Próx. Tarefa", "fn": func() -> void: _executar_gm("debug_concluir_proxima_tarefa", [])},
		{"txt": "Concluir Todas Tarefas", "fn": func() -> void: _executar_gm("debug_concluir_todas_tarefas", [])},
		{"txt": "Resetar Tarefas do Dia", "fn": func() -> void: _executar_gm("debug_resetar_tarefas_dia", [])},
		{"txt": "Acender Lareira", "fn": func() -> void: _executar_gm("debug_definir_lareira_acesa", [true])},
		{"txt": "Apagar Lareira", "fn": func() -> void: _executar_gm("debug_definir_lareira_acesa", [false])},
		{"txt": "Alternar Queda de Energia", "fn": func() -> void: _executar_gm("debug_alternar_queda_energia", [])},
		{"txt": "Abrir Pílulas [P]", "fn": _acao_abrir_pilulas},
		{"txt": "Rádio: Boletim do Dia", "fn": _acao_radio_boletim},
		{"txt": "Rádio: Música", "fn": _acao_radio_musica},
		{"txt": "Rádio: Estática Noturna", "fn": _acao_radio_estatica},
		{"txt": "Testar Intro Dia 1", "fn": _acao_testar_intro}
	]

	for acao in acoes:
		var btn := _criar_botao(str(acao["txt"]), acao["fn"] as Callable)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid_acoes.add_child(btn)


func _acao_dar_ferramentas() -> void:
	var p := _obter_player()
	if p != null:
		p.debug_equipar_todas_ferramentas_e_itens()


func _acao_abrir_pilulas() -> void:
	fechar()
	var pai_hud := get_parent()
	if pai_hud != null and pai_hud.has_method("abrir_menu_medicamentos"):
		pai_hud.abrir_menu_medicamentos()


func _acao_radio_boletim() -> void:
	var r := _obter_radio()
	if r != null and GameManager.instance != null and r.has_method("tocar_noticia"):
		r.tocar_noticia(GameManager.instance.dia_atual)


func _acao_radio_musica() -> void:
	var r := _obter_radio()
	if r != null and r.has_method("iniciar_musica_programacao"):
		r.iniciar_musica_programacao()


func _acao_radio_estatica() -> void:
	var r := _obter_radio()
	if r != null and r.has_method("tocar_estatica_direcional"):
		r.tocar_estatica_direcional("celeiro")


func _acao_testar_pesadelo() -> void:
	fechar()
	_executar_gm("debug_disparar_pesadelo_1", [])


func _acao_testar_madrugada_1() -> void:
	fechar()
	_executar_gm("debug_disparar_madrugada_1", [])


func _acao_testar_madrugada_2() -> void:
	fechar()
	_executar_gm("debug_disparar_madrugada_2", [])


func _acao_ir_para_dia_3() -> void:
	fechar()
	_executar_gm("debug_ir_para_dia_3", [])


func _acao_testar_intro() -> void:
	fechar()
	_executar_gm("debug_ativar_intro_dia1", [])


func atualizar_estado() -> void:
	_atualizando_ui = true
	var gerente := GameManager.instance
	var player := _obter_player()

	if gerente != null:
		var periodo := "MAD" if gerente.evento_madrugada_ativo else (
			"DIURNO" if gerente.horario_atual == 0 else ("VESPERTINO" if gerente.horario_atual == 1 else "NOTURNO")
		)
		var hora_str := gerente.obter_hora_formatada() if gerente.has_method("obter_hora_formatada") else "06:00"
		var pos_str := "%.1f, %.1f, %.1f" % [player.global_position.x, player.global_position.y, player.global_position.z] if player != null else "0, 0, 0"
		var vel_str := "%.1fx" % player.debug_multiplicador_velocidade if player != null else "1.0x"
		var novo_status := (
			"Dia %d  •  %s (%s)  •  Tarefas: %d/%d  •  Vel: %s  •  Pos: (%s)"
			% [gerente.dia_atual, periodo, hora_str, gerente.tarefas_concluidas, gerente.tarefas_totais, vel_str, pos_str]
		)
		if novo_status != _ultimo_status_txt:
			_ultimo_status_txt = novo_status
			_label_status.text = novo_status
		_check_congelar_tempo.set_pressed_no_signal(gerente.debug_tempo_congelado)
		_check_ordem_livre.set_pressed_no_signal(gerente.debug_ordem_livre_tarefas)
		_check_interacao_livre.set_pressed_no_signal(gerente.debug_interacao_livre)

		var frac := 1.0 - clampf(gerente.tempo_dia_restante / maxf(1.0, gerente.duracao_dia_efetiva), 0.0, 1.0)
		if gerente.horario_atual == 2:
			frac = 1.0
		var hora_dec := lerpf(6.0, 18.0, frac)
		_slider_hora.set_value_no_signal(hora_dec)
		var novo_hora_txt := "Hora do Dia: %s" % hora_str
		if novo_hora_txt != _ultimo_hora_slider_txt:
			_ultimo_hora_slider_txt = novo_hora_txt
			_label_hora_slider.text = novo_hora_txt

	if player != null:
		_check_voar.set_pressed_no_signal(player.debug_voo_ativo)
		_check_noclip.set_pressed_no_signal(player.debug_noclip_ativo)
		_check_lanterna_livre.set_pressed_no_signal(player.debug_lanterna_sempre_livre)

	_atualizando_ui = false


func _definir_escala_tempo(escala: float) -> void:
	if GameManager.instance != null:
		GameManager.instance.debug_tempo_congelado = false
		GameManager.instance.debug_escala_tempo = escala
	atualizar_estado()


func _executar_gm(metodo: String, args: Array) -> void:
	var gerente := GameManager.instance
	if gerente != null and gerente.has_method(metodo):
		gerente.callv(metodo, args)
	atualizar_estado()


func _obter_player() -> Player:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("player") as Player


func _obter_radio() -> Node:
	if GameManager.instance != null and GameManager.instance.radio != null:
		return GameManager.instance.radio
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("radio")


func _criar_subtitulo(texto: String) -> Label:
	var lbl := Label.new()
	lbl.text = texto
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", TemaSurvivalHorror.COR_STATUS_AMBAR)
	return lbl


func _criar_botao(texto: String, ao_pressionar: Callable) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.custom_minimum_size = Vector2(0.0, 30.0)
	btn.add_theme_font_size_override("font_size", 12)
	btn.pressed.connect(ao_pressionar)
	return btn
