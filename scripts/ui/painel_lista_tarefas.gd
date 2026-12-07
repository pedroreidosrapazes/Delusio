class_name PainelListaTarefas
extends Control

## Painel retrátil de Lista de Tarefas sobre o Caderno Dobrado 3D (acionado pela tecla X).
## Sobe a partir da borda inferior esquerda da tela com texto em tinta escura alinhado à página.

signal caderno_aberto()
signal caderno_fechado()

const CENA_CADERNO_DOBRADO: PackedScene = preload("res://assets/ui/caderno_dobrado_tasks.glb")
const POS_X_BASE := 30.0
const LARGURA_CADERNO := 316.0
const ALTURA_CADERNO := 440.0

var _painel: Control
var _cartao_caderno: Control
var _sub_viewport: SubViewport
var _pivot_caderno: Node3D
var _conteudo_folha: MarginContainer
var _label_titulo: Label
var _label_periodo: Label
var _lista_container: VBoxContainer
var _label_rodape: Label
var _tween_visibilidade: Tween
var _aberta: bool = false
var _ultimo_titulo: String = ""
var _ultimo_periodo: String = ""
var _ultimo_horario_cor: int = -1
var _ultimo_rodape: String = ""
var _ultima_cor_rodape_tag: int = -1
var _ultima_assinatura_itens: String = "__init__"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0
	_construir_interface()


func _construir_interface() -> void:
	_cartao_caderno = Control.new()
	_cartao_caderno.name = "PainelTarefasFundo"
	_cartao_caderno.size = Vector2(LARGURA_CADERNO, ALTURA_CADERNO)
	_cartao_caderno.pivot_offset = Vector2(LARGURA_CADERNO * 0.5, ALTURA_CADERNO)
	_cartao_caderno.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cartao_caderno)
	_painel = _cartao_caderno

	var vp_container := SubViewportContainer.new()
	vp_container.name = "CadernoViewportContainer"
	vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp_container.stretch = true
	vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cartao_caderno.add_child(vp_container)

	_sub_viewport = SubViewport.new()
	_sub_viewport.name = "SubViewportCaderno"
	_sub_viewport.own_world_3d = true
	_sub_viewport.transparent_bg = true
	_sub_viewport.handle_input_locally = false
	_sub_viewport.msaa_3d = Viewport.MSAA_2X
	_sub_viewport.size = Vector2i(int(LARGURA_CADERNO), int(ALTURA_CADERNO))
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	vp_container.add_child(_sub_viewport)

	var cena_3d := Node3D.new()
	cena_3d.name = "CenaCaderno3D"
	_sub_viewport.add_child(cena_3d)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.81, 0.73, 1.0)
	env.ambient_light_energy = 0.56
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	cena_3d.add_child(world_env)

	var luz_frente := DirectionalLight3D.new()
	luz_frente.name = "LuzPrincipalCaderno"
	luz_frente.rotation_degrees = Vector3(-26.0, 18.0, 0.0)
	luz_frente.light_color = Color(1.0, 0.96, 0.89, 1.0)
	luz_frente.light_energy = 1.15
	luz_frente.shadow_enabled = false
	cena_3d.add_child(luz_frente)

	var luz_recorte := DirectionalLight3D.new()
	luz_recorte.name = "LuzRecorteCaderno"
	luz_recorte.rotation_degrees = Vector3(15.0, -140.0, 0.0)
	luz_recorte.light_color = Color(0.76, 0.84, 0.95, 1.0)
	luz_recorte.light_energy = 0.30
	luz_recorte.shadow_enabled = false
	cena_3d.add_child(luz_recorte)

	var cam := Camera3D.new()
	cam.name = "CameraCaderno"
	cam.fov = 30.0
	cam.near = 0.05
	cam.position = Vector3(0.06, 0.0, 3.65)
	cam.current = true
	cena_3d.add_child(cam)

	_pivot_caderno = Node3D.new()
	_pivot_caderno.name = "PivotCaderno"
	cena_3d.add_child(_pivot_caderno)

	var instancia := CENA_CADERNO_DOBRADO.instantiate() as Node3D
	if instancia != null:
		instancia.name = "CadernoDobradoModelo"
		_pivot_caderno.add_child(instancia)

	_conteudo_folha = MarginContainer.new()
	_conteudo_folha.name = "ConteudoFolha"
	_conteudo_folha.anchor_left = 0.135
	_conteudo_folha.anchor_top = 0.105
	_conteudo_folha.anchor_right = 0.715
	_conteudo_folha.anchor_bottom = 0.895
	_conteudo_folha.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_conteudo_folha.add_theme_constant_override("margin_left", 6)
	_conteudo_folha.add_theme_constant_override("margin_top", 6)
	_conteudo_folha.add_theme_constant_override("margin_right", 6)
	_conteudo_folha.add_theme_constant_override("margin_bottom", 6)
	_cartao_caderno.add_child(_conteudo_folha)

	var vbox := VBoxContainer.new()
	vbox.name = "Conteudo"
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	_conteudo_folha.add_child(vbox)

	_label_titulo = Label.new()
	_label_titulo.text = "TAREFAS DO DIA 1"
	_label_titulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_titulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label_titulo.add_theme_font_size_override("font_size", 15)
	_label_titulo.add_theme_color_override("font_color", TemaSurvivalHorror.COR_PAPEL_VERMELHO)
	vbox.add_child(_label_titulo)

	_label_periodo = Label.new()
	_label_periodo.text = "[ 06:00 • DIURNO ]"
	_label_periodo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_periodo.add_theme_font_size_override("font_size", 11)
	_label_periodo.add_theme_color_override("font_color", TemaSurvivalHorror.COR_PAPEL_ERVA)
	vbox.add_child(_label_periodo)

	var sep_topo := HSeparator.new()
	sep_topo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TemaSurvivalHorror.aplicar_estilo_separador_papel(sep_topo)
	vbox.add_child(sep_topo)

	_lista_container = VBoxContainer.new()
	_lista_container.name = "ItensTarefas"
	_lista_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lista_container.add_theme_constant_override("separation", 3)
	vbox.add_child(_lista_container)

	var sep_rodape := HSeparator.new()
	sep_rodape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TemaSurvivalHorror.aplicar_estilo_separador_papel(sep_rodape)
	vbox.add_child(sep_rodape)

	_label_rodape = Label.new()
	_label_rodape.text = "[X] Ocultar caderno"
	_label_rodape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_rodape.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label_rodape.add_theme_font_size_override("font_size", 11)
	_label_rodape.add_theme_color_override("font_color", TemaSurvivalHorror.COR_PAPEL_TINTA_SUAVE)
	vbox.add_child(_label_rodape)


func _calcular_posicoes_caderno() -> Dictionary:
	var alt_vp: float = get_viewport_rect().size.y if is_inside_tree() else 648.0
	if alt_vp <= 10.0:
		alt_vp = 648.0
	var y_visivel: float = clampf(alt_vp - ALTURA_CADERNO - 118.0, 90.0, maxf(90.0, alt_vp - ALTURA_CADERNO - 24.0))
	var y_oculto: float = alt_vp + 36.0
	return {"x": POS_X_BASE, "y_visivel": y_visivel, "y_oculto": y_oculto}


func esta_aberta() -> bool:
	return _aberta


func alternar() -> void:
	if _aberta:
		fechar()
	else:
		abrir()


func abrir() -> void:
	atualizar_lista()
	_aberta = true
	visible = true

	if _tween_visibilidade and _tween_visibilidade.is_valid():
		_tween_visibilidade.kill()

	var pos_cfg: Dictionary = _calcular_posicoes_caderno()
	var pos_x: float = float(pos_cfg["x"])
	var y_visivel: float = float(pos_cfg["y_visivel"])
	var y_oculto: float = float(pos_cfg["y_oculto"])

	if DisplayServer.get_name() == "headless":
		_cartao_caderno.position = Vector2(pos_x, y_visivel)
		_cartao_caderno.rotation_degrees = 0.0
		if _pivot_caderno != null:
			_pivot_caderno.rotation_degrees = Vector3.ZERO
		modulate.a = 1.0
		caderno_aberto.emit()
		return

	if is_inside_tree():
		BancoAudioDelusio.tocar_2d(self, &"papel_abrir", -7.0, 0.06)

	_cartao_caderno.position = Vector2(pos_x, y_oculto)
	_cartao_caderno.rotation_degrees = -3.5
	if _pivot_caderno != null:
		_pivot_caderno.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	modulate.a = 0.0

	_tween_visibilidade = create_tween().set_parallel(true)
	_tween_visibilidade.tween_property(self, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween_visibilidade.tween_property(_cartao_caderno, "position:y", y_visivel, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween_visibilidade.tween_property(_cartao_caderno, "rotation_degrees", 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _pivot_caderno != null:
		_tween_visibilidade.tween_property(_pivot_caderno, "rotation_degrees:x", 0.0, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	caderno_aberto.emit()


func fechar() -> void:
	var estava_aberto := _aberta
	_aberta = false
	if _tween_visibilidade and _tween_visibilidade.is_valid():
		_tween_visibilidade.kill()

	if DisplayServer.get_name() == "headless":
		modulate.a = 0.0
		visible = false
		if estava_aberto:
			caderno_fechado.emit()
		return

	if is_inside_tree():
		BancoAudioDelusio.tocar_2d(self, &"papel_fechar", -7.0, 0.06)

	var pos_cfg: Dictionary = _calcular_posicoes_caderno()
	var y_oculto: float = float(pos_cfg["y_oculto"])

	_tween_visibilidade = create_tween().set_parallel(true)
	_tween_visibilidade.tween_property(self, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween_visibilidade.tween_property(_cartao_caderno, "position:y", y_oculto, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween_visibilidade.tween_property(_cartao_caderno, "rotation_degrees", -3.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	if _pivot_caderno != null:
		_tween_visibilidade.tween_property(_pivot_caderno, "rotation_degrees:x", 12.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween_visibilidade.chain().tween_callback(func() -> void:
		if not _aberta:
			visible = false
	)
	if estava_aberto:
		caderno_fechado.emit()


func atualizar_lista() -> void:
	if _lista_container == null:
		return

	var gerente := GameManager.instance
	var dia: int = gerente.dia_atual if gerente != null else 1
	var concluidas: int = gerente.tarefas_concluidas if gerente != null else 0
	var totais: int = gerente.tarefas_totais if gerente != null else 0
	var horario: int = gerente.horario_atual if gerente != null else 0

	var novo_titulo := "TAREFAS DO DIA %d" % dia
	if novo_titulo != _ultimo_titulo:
		_ultimo_titulo = novo_titulo
		_label_titulo.text = novo_titulo

	var hora_txt: String = gerente.obter_hora_formatada() if (gerente != null and gerente.has_method("obter_hora_formatada")) else "06:00"
	var novo_periodo := ""
	var cor_periodo := TemaSurvivalHorror.COR_PAPEL_ERVA
	var tag_horario := 0
	match horario:
		0:
			novo_periodo = "[ %s • DIURNO ]" % hora_txt
			cor_periodo = TemaSurvivalHorror.COR_PAPEL_ERVA
			tag_horario = 0
		1:
			novo_periodo = "[ %s • VESPERTINO ]" % hora_txt
			cor_periodo = TemaSurvivalHorror.COR_PAPEL_AMBAR
			tag_horario = 1
		2:
			novo_periodo = "[ %s • NOTURNO ]" % hora_txt
			cor_periodo = TemaSurvivalHorror.COR_PAPEL_VERMELHO
			tag_horario = 2
	if novo_periodo != _ultimo_periodo:
		_ultimo_periodo = novo_periodo
		_label_periodo.text = novo_periodo
	if tag_horario != _ultimo_horario_cor:
		_ultimo_horario_cor = tag_horario
		_label_periodo.add_theme_color_override("font_color", cor_periodo)

	var itens := _coletar_tarefas_do_dia()
	var partes_assinatura: PackedStringArray = PackedStringArray()
	for item in itens:
		partes_assinatura.append("%s|%s|%s|%s" % [
			str(item.get("nome", "")),
			"1" if bool(item.get("concluida", false)) else "0",
			"1" if bool(item.get("ativa", false)) else "0",
			"1" if bool(item.get("bloqueada", false)) else "0"
		])
	var assinatura_atual := "__vazio__" if itens.is_empty() else "\n".join(partes_assinatura)
	if assinatura_atual != _ultima_assinatura_itens:
		_ultima_assinatura_itens = assinatura_atual
		for filho in _lista_container.get_children():
			_lista_container.remove_child(filho)
			filho.queue_free()

		if itens.is_empty():
			var vazio := Label.new()
			vazio.text = "Nenhuma tarefa registrada."
			vazio.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vazio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vazio.add_theme_font_size_override("font_size", 12)
			vazio.add_theme_color_override("font_color", TemaSurvivalHorror.COR_PAPEL_TINTA_SUAVE)
			_lista_container.add_child(vazio)
		else:
			for item in itens:
				_adicionar_linha_tarefa(
					str(item.get("nome", "")),
					bool(item.get("concluida", false)),
					bool(item.get("ativa", false)),
					bool(item.get("bloqueada", false))
				)

	var novo_rodape := ""
	var cor_rodape := TemaSurvivalHorror.COR_PAPEL_TINTA_SUAVE
	var tag_cor_rodape := 0
	if totais > 0 and concluidas >= totais:
		if gerente != null and gerente.exigir_conclusao_vigilia_para_dormir and gerente.modo_noturno == GameManager.ModoNoturno.VIGILIA_DOMESTICA and not gerente.vigilia_concluida:
			novo_rodape = "» Vigília (%ds): observe a janela ou os fusíveis." % int(ceilf(gerente.tempo_vigilia_restante))
			cor_rodape = TemaSurvivalHorror.COR_PAPEL_AMBAR
			tag_cor_rodape = 1
		else:
			novo_rodape = "» Tudo pronto! Volte e durma na cama."
			cor_rodape = TemaSurvivalHorror.COR_PAPEL_ERVA
			tag_cor_rodape = 2
	else:
		var ordem_livre: bool = gerente != null and gerente.has_method("tarefas_em_ordem_livre") and gerente.tarefas_em_ordem_livre()
		var nome_ativa: String = "" if ordem_livre else (gerente.obter_nome_tarefa_atual() if (gerente != null and gerente.has_method("obter_nome_tarefa_atual")) else "")
		var restantes: int = maxi(0, totais - concluidas)
		var tecla_caderno := "[View]" if (GameManager.usando_controle_global or (gerente != null and gerente.usando_controle)) else "[X]"
		if ordem_livre:
			novo_rodape = "Ordem livre • Pendentes: %d de %d  |  %s Ocultar" % [restantes, totais, tecla_caderno]
		elif not nome_ativa.is_empty():
			novo_rodape = "Atual (%d/%d): %s" % [mini(concluidas + 1, totais), totais, nome_ativa]
		else:
			novo_rodape = "Pendentes: %d de %d  |  %s Ocultar" % [restantes, totais, tecla_caderno]
		cor_rodape = TemaSurvivalHorror.COR_PAPEL_TINTA_SUAVE
		tag_cor_rodape = 0

	if novo_rodape != _ultimo_rodape:
		_ultimo_rodape = novo_rodape
		_label_rodape.text = novo_rodape
	if tag_cor_rodape != _ultima_cor_rodape_tag:
		_ultima_cor_rodape_tag = tag_cor_rodape
		_label_rodape.add_theme_color_override("font_color", cor_rodape)


func _coletar_tarefas_do_dia() -> Array[Dictionary]:
	if GameManager.instance != null and GameManager.instance.has_method("obter_lista_tarefas_ordenadas"):
		var ordenadas := GameManager.instance.obter_lista_tarefas_ordenadas()
		if not ordenadas.is_empty():
			return ordenadas

	var resultado: Array[Dictionary] = []
	var tree := get_tree()
	if tree == null:
		return resultado

	var nos := tree.get_nodes_in_group("tarefas")
	for no in nos:
		if not is_instance_valid(no):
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

		resultado.append({"nome": nome, "concluida": feita, "ativa": false, "bloqueada": false})

	return resultado


func _adicionar_linha_tarefa(nome: String, concluida: bool, ativa: bool = false, bloqueada: bool = false) -> void:
	var linha := HBoxContainer.new()
	linha.mouse_filter = Control.MOUSE_FILTER_IGNORE
	linha.add_theme_constant_override("separation", 5)
	_lista_container.add_child(linha)

	var marcador := Label.new()
	marcador.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marcador.add_theme_font_size_override("font_size", 11)
	if concluida:
		marcador.text = "[ X ]"
		marcador.add_theme_color_override("font_color", TemaSurvivalHorror.COR_PAPEL_ERVA)
	elif ativa:
		marcador.text = "» [  ]"
		marcador.add_theme_color_override("font_color", TemaSurvivalHorror.COR_PAPEL_VERMELHO)
	elif bloqueada:
		marcador.text = "[ · ]"
		marcador.add_theme_color_override("font_color", TemaSurvivalHorror.COR_PAPEL_TINTA_SUAVE)
	else:
		marcador.text = "[   ]"
		marcador.add_theme_color_override("font_color", TemaSurvivalHorror.COR_PAPEL_VERMELHO)
	linha.add_child(marcador)

	var rotulo := RichTextLabel.new()
	rotulo.bbcode_enabled = true
	rotulo.fit_content = true
	rotulo.scroll_active = false
	rotulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rotulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rotulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rotulo.add_theme_font_size_override("normal_font_size", 11)
	rotulo.add_theme_font_size_override("bold_font_size", 11)
	if concluida:
		rotulo.add_theme_color_override("default_color", TemaSurvivalHorror.COR_PAPEL_TINTA_SUAVE)
		rotulo.text = "[s]%s[/s]" % nome
	elif ativa:
		rotulo.add_theme_color_override("default_color", TemaSurvivalHorror.COR_PAPEL_VERMELHO)
		rotulo.text = "[b]%s[/b]" % nome
	elif bloqueada:
		rotulo.add_theme_color_override("default_color", TemaSurvivalHorror.COR_PAPEL_TINTA_SUAVE)
		rotulo.text = nome
	else:
		rotulo.add_theme_color_override("default_color", TemaSurvivalHorror.COR_PAPEL_TINTA)
		rotulo.text = nome
	linha.add_child(rotulo)
