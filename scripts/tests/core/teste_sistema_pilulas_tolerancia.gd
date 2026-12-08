extends SceneTree

## Teste Automatizado: Sistema Enxuto de Pílulas, Tolerância Química e Efeitos Reais.

var _falhas: Array[String] = []


func _initialize() -> void:
	call_deferred("_executar")


func _verificar(condicao: bool, mensagem: String) -> void:
	if not condicao:
		_falhas.append(mensagem)
		push_error("FALHA: " + mensagem)


func _executar() -> void:
	print("=== INICIANDO TESTE: PÍLULAS ENXUTAS, TOLERÂNCIA QUÍMICA E EFEITOS REAIS ===\n")

	var cena := load("res://scenes/levels/world.tscn") as PackedScene
	_verificar(cena != null, "Não foi possível carregar scenes/levels/world.tscn.")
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
	var hud := mundo.get_node_or_null("Hud") as HUD
	var clima := mundo.get_node_or_null("WorldEnvironment") as ClimaAmbiente

	_verificar(gerente != null and player != null and hud != null and clima != null, "Nós básicos (GameManager, Player, Hud, WorldEnvironment) ausentes em world.tscn.")

	if _falhas.is_empty():
		_teste_catalogo_e_sorteio()
		_teste_tolerancia_2_dias_e_endless(gerente, player, hud, clima)
		await _teste_menu_3d_e_pausa(gerente, hud)

	mundo.queue_free()
	await process_frame

	if _falhas.is_empty():
		print("\nOK: Todos os testes do novo sistema de pílulas e tolerância química passaram!")
		quit(0)
	else:
		push_error("\nERRO: %d falhas encontradas:" % _falhas.size())
		for f in _falhas:
			push_error(" - " + f)
		quit(1)


func _teste_catalogo_e_sorteio() -> void:
	print("--- [1] Catálogo Enxuto (3 Famílias, 6 Pílulas, Sem 2ª Chance / Duração do Dia) ---")
	var g_med := GerenciadorMedicamentos.new()
	var cat := g_med.obter_catalogo()
	var fams := g_med.obter_familias()

	_verificar(fams.size() == 3, "Deve haver 3 famílias (atual: %d)." % fams.size())
	_verificar(cat.size() == 6, "Deve haver 6 pílulas (atual: %d)." % cat.size())
	_verificar(not cat.has(&"med_3_redondo") and not cat.has(&"med_4_oval"), "med_3_redondo e med_4_oval devem estar removidos.")

	var regex_digitos := RegEx.new()
	regex_digitos.compile("[0-9%]")
	for id in cat:
		var d: Dictionary = cat[id]
		var buff: String = d.get("buff", "")
		var debuff: String = d.get("debuff", "")
		var mods_b: Dictionary = d.get("mods_buff", {})
		var mods_d: Dictionary = d.get("mods_debuff", {})
		_verificar(not mods_b.has("mult_tempo_dia") and not mods_d.has("mult_tempo_dia"), "Nenhuma pílula pode alterar duração do dia.")
		_verificar(not mods_b.has("segunda_chance_captura") and not mods_d.has("segunda_chance_captura"), "Nenhuma pílula pode dar segunda chance.")
		_verificar(regex_digitos.search(buff) == null and buff.contains("+"), "Buff inválido em %s: %s" % [id, buff])
		_verificar(regex_digitos.search(debuff) == null and debuff.contains("-"), "Debuff inválido em %s: %s" % [id, debuff])

	var vidros := g_med.sortear_vidros_manha()
	_verificar(vidros["esquerda"].size() == 2 and vidros["direita"].size() == 2, "Cada vidro deve ter 2 pílulas.")
	_verificar(vidros["familia_esquerda"] != vidros["familia_direita"], "Os dois vidros devem ter famílias distintas.")
	print("OK: Catálogo e sorteio validados.")


func _teste_tolerancia_2_dias_e_endless(gerente: GameManager, player: Player, hud: HUD, clima: ClimaAmbiente) -> void:
	print("--- [2] Tolerância Química (Dia 1 -> Dia 2 -> Endless) e Efeitos Reais ---")
	var g_med := gerente.gerenciador_medicamentos
	g_med.resetar_historico_tolerancia()

	var vidros := {
		"esquerda": [&"med_1_pilula", &"med_1_oval"],
		"direita": [&"med_2_pilula", &"med_2_oval"],
		"familia_esquerda": &"estimulante",
		"familia_direita": &"sedativo"
	}

	# Dia 1: Estimulante 100%
	var r1 := g_med.aplicar_escolha(0, vidros)
	_verificar(r1["tolerancia"] == 0 and is_equal_approx(float(r1["fator_buff"]), 1.0), "Dia 1 deve aplicar buff 100%.")
	_verificar(is_equal_approx(g_med.obter_modificador("mult_vel_movimento"), 0.18), "Velocidade Dia 1 deve ser +0.18.")
	_verificar(is_equal_approx(g_med.obter_modificador("offset_fov"), 10.0), "FOV Dia 1 deve ser +10.0.")

	# Dia 2: Repetir Estimulante -> Tolerância 1 (buff 50%, debuff 150%)
	g_med.limpar_efeitos_diarios()
	var vidros_d2 := g_med.sortear_vidros_manha()
	_verificar(vidros_d2["familia_esquerda"] == &"estimulante" or vidros_d2["familia_direita"] == &"estimulante", "Sorteio do Dia 2 deve incluir a família do Dia 1.")
	var r2 := g_med.aplicar_escolha(0, vidros)
	_verificar(r2["tolerancia"] == 1 and is_equal_approx(float(r2["fator_buff"]), 0.5) and is_equal_approx(float(r2["fator_debuff"]), 1.5), "Dia 2 repetido deve aplicar tolerância nível 1.")
	_verificar(is_equal_approx(g_med.obter_modificador("mult_vel_movimento"), 0.09), "Velocidade com Tolerância 1 deve cair para +0.09.")
	_verificar(is_equal_approx(g_med.obter_modificador("ruido_movimento"), 0.525), "Ruído com Tolerância 1 deve subir para +0.525.")

	# Dia 3 Endless: Repetir novamente -> Tolerância Máxima (buff 0%, debuff 200%)
	g_med.limpar_efeitos_diarios()
	var r3 := g_med.aplicar_escolha(0, vidros)
	_verificar(r3["tolerancia"] == 2 and is_equal_approx(float(r3["fator_buff"]), 0.0) and is_equal_approx(float(r3["fator_debuff"]), 2.0), "2ª repetição deve zerar buffs e dobrar debuffs.")

	# Trocar para Sedativo -> limpa tolerância e aplica escuridao_noite
	g_med.limpar_efeitos_diarios()
	var r_sed := g_med.aplicar_escolha(1, vidros)
	_verificar(r_sed["tolerancia"] == 0 and r_sed["familia"] == &"sedativo", "Trocar de família deve limpar tolerância.")
	var cfg_noite := clima._obter_config_horario(ClimaAmbiente.EstadoDia.NOITE)
	_verificar(float(cfg_noite["ambient_energy"]) < 0.72, "Sedativo deve escurecer a iluminação noturna.")

	# Estabilizador -> lanterna mais forte + distorção visual no FiltroDelusio
	g_med.aplicar_escolha(0, {
		"esquerda": [&"med_3_oval", &"med_3_pilula"],
		"direita": [&"med_1_pilula", &"med_1_oval"],
		"familia_esquerda": &"estabilizador",
		"familia_direita": &"estimulante"
	})
	player.definir_lanterna_desbloqueada(true, true)
	player._luz_lanterna_acesa = true
	player.atualizar_efeitos_medicamentos()
	if player.luz_lanterna != null:
		_verificar(player.luz_lanterna.spot_range > player.ALCANCE_LANTERNA_PADRAO, "Estabilizador deve aumentar alcance da lanterna.")
	var filtro := hud.obter_filtro_delusio()
	_verificar(filtro != null and is_equal_approx(filtro.calcular_distorcao_medicamentos(), 0.40), "FiltroDelusio deve ler distorcao_visual = 0.40.")

	g_med.resetar_historico_tolerancia()
	player.atualizar_efeitos_medicamentos()
	print("OK: Tolerância e efeitos reais validados.")


func _teste_menu_3d_e_pausa(gerente: GameManager, hud: HUD) -> void:
	print("--- [3] Menu 3D (Sem Ambos) e Resumo no MenuPausa ---")
	var menu := hud.obter_menu_medicamentos()
	_verificar(menu != null, "MenuEscolhaMedicamentos deve existir no HUD.")
	if menu != null:
		_verificar(menu.find_child("BotaoAmbos", true, false) == null, "BotaoAmbos não deve mais existir no menu.")
		_verificar(menu.btn_esq != null and menu.btn_dir != null, "Botões Esquerdo e Direito devem existir.")
		gerente.gerenciador_medicamentos.resetar_historico_tolerancia()
		menu.abrir({
			"esquerda": [&"med_1_pilula", &"med_1_oval"],
			"direita": [&"med_2_pilula", &"med_2_oval"],
			"familia_esquerda": &"estimulante",
			"familia_direita": &"sedativo"
		})
		_verificar(menu.label_efeitos_esq.text.contains("ESTIMULANTE"), "Vidro esquerdo deve mostrar nome da família.")
		_verificar(menu.label_receita.text.contains("Tolerância Química: Nenhuma"), "Rodapé Dia 1 deve explicar tolerância.")
		menu.escolher(0)
		_verificar(not menu.visible, "Menu deve fechar após escolha.")
		_verificar(gerente.gerenciador_medicamentos.obter_resumo_dose_atual() == "Estimulante (Normal)", "Resumo da dose após Dia 1 deve ser 'Estimulante (Normal)'.")
		menu.abrir({
			"esquerda": [&"med_1_pilula", &"med_1_oval"],
			"direita": [&"med_2_pilula", &"med_2_oval"],
			"familia_esquerda": &"estimulante",
			"familia_direita": &"sedativo"
		})
		_verificar(menu.label_efeitos_esq.text.contains("TOLERÂNCIA"), "Vidro repetido no Dia 2 deve exibir alerta de tolerância.")
		_verificar(menu.label_receita.text.contains("Estimulante"), "Rodapé Dia 2 deve citar a família com tolerância.")
		menu.fechar()

	var lbl_lanterna := hud.obter_label_estado_lanterna()
	if lbl_lanterna != null:
		_verificar(not lbl_lanterna.text.contains("2ª Chance"), "HUD não deve mais exibir '2ª Chance'.")
	await process_frame
	print("OK: Menu 3D e resumo validados.")
