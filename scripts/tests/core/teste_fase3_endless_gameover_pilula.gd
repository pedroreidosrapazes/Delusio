extends SceneTree

## Teste Automatizado Headless — Fase 3 (Modo Endless, Escalamento, Rádio Cíclico e Menu de Pílulas):
## Valida:
## 1. Catálogo enxuto de 6 pílulas e Menu 3D (Esquerda vs. Direita, sem 2ª chance)
## 2. Escalamento de dificuldade Endless do Dia 1 ao Dia 5
## 3. Boletins cíclicos do rádio no Dia 5+
## 4. Persistência local de recordes (RegistroEndless) + atualização do MainMenu

const CAMINHO_SAVE_TMP := "user://teste_fase3_endless_tmp.cfg"
var _falhas: Array[String] = []


func _initialize() -> void:
	call_deferred("_executar")


func _verificar(condicao: bool, mensagem: String) -> void:
	if not condicao:
		_falhas.append(mensagem)
		push_error("FALHA: " + mensagem)


func _limpar_save_temporario() -> void:
	var caminho_real: String = ProjectSettings.globalize_path(CAMINHO_SAVE_TMP)
	if FileAccess.file_exists(caminho_real):
		DirAccess.remove_absolute(caminho_real)


func _executar() -> void:
	print("=== INICIANDO TESTES DA FASE 3: ENDLESS, GAME OVER E PÍLULA DE 2ª CHANCE ===\n")
	_limpar_save_temporario()

	GameManager.definir_modo_jogo(GameManager.ModoJogo.ENDLESS)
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
	var hud := mundo.get_node_or_null("Hud") as HUD
	var silhueta := mundo.get_node_or_null("shilhueta") as Silhueta
	var rondante := mundo.get_node_or_null("RondanteFazenda") as RondanteFazenda
	var radio := gerente.radio if gerente != null else null

	_verificar(gerente != null and player != null and hud != null and silhueta != null and rondante != null, "Nós principais ausentes em world.tscn.")

	if _falhas.is_empty():
		gerente.caminho_save_endless = CAMINHO_SAVE_TMP
		_teste_1_catalogo_enxuto_sem_segunda_chance(gerente, hud)
		_teste_4_escalamento_dificuldade_endless(gerente)
		_teste_5_radio_ciclico_dia_avancado(radio)
		await _teste_6_persistencia_recorde_e_menu(gerente)

	mundo.queue_free()
	await process_frame
	_limpar_save_temporario()

	if _falhas.is_empty():
		print("\nOK: Todos os testes da Fase 3 (Endless, Game Over e Pílula de 2ª Chance) passaram!")
		quit(0)
	else:
		push_error("\nERRO: %d falhas encontradas na Fase 3:" % _falhas.size())
		for f in _falhas:
			push_error(" - " + f)
		quit(1)


func _teste_1_catalogo_enxuto_sem_segunda_chance(gerente: GameManager, hud: HUD) -> void:
	print("--- [1] Teste do Catálogo Enxuto e Menu 3D (Sem 2ª Chance) ---")
	var g_med := gerente.gerenciador_medicamentos
	_verificar(g_med != null, "GerenciadorMedicamentos deve existir no GameManager.")
	if g_med == null:
		return

	var cat := g_med.obter_catalogo()
	_verificar(cat.size() == 6 and not cat.has(&"med_3_redondo"), "Catálogo deve conter 6 pílulas e não possuir 'med_3_redondo'.")

	var menu_med := hud.obter_menu_medicamentos()
	_verificar(menu_med != null, "MenuEscolhaMedicamentos deve existir no HUD.")
	if menu_med != null:
		menu_med.abrir({"esquerda": [&"med_1_pilula", &"med_1_oval"], "direita": [&"med_2_oval", &"med_2_pilula"]})
		_verificar(menu_med.pilulas_rb_esq.size() == 2, "MenuEscolhaMedicamentos deve instanciar as 2 pílulas do vidro esquerdo.")
		_verificar(menu_med.btn_esq != null and menu_med.btn_dir != null, "Menu deve manter apenas os botões Esquerdo e Direito.")
		menu_med.fechar()

	print("OK: Catálogo enxuto e Menu 3D validados sem 2ª chance.")


func _teste_4_escalamento_dificuldade_endless(gerente: GameManager) -> void:
	print("\n--- [4] Teste de Escalamento Infinito do Modo Endless (Dia 1 -> Dia 5) ---")
	var d1: Dictionary = gerente.obter_parametros_dificuldade_dia(1)
	var d5: Dictionary = gerente.obter_parametros_dificuldade_dia(5)

	_verificar(is_equal_approx(float(d1["mult_duracao_dia"]), 1.0), "Dia 1 deve manter duração base 1.0.")
	_verificar(is_equal_approx(float(d1["mult_velocidade_monstros"]), 1.0), "Dia 1 deve manter velocidade 1.0.")
	_verificar(float(d5["mult_duracao_dia"]) < float(d1["mult_duracao_dia"]), "Dia 5 deve ter dia mais curto que o Dia 1.")
	_verificar(float(d5["duracao_vigilia"]) > float(d1["duracao_vigilia"]), "Dia 5 deve ter vigília mais longa que o Dia 1.")
	_verificar(float(d5["mult_velocidade_monstros"]) > float(d1["mult_velocidade_monstros"]), "Dia 5 deve aumentar velocidade dos monstros.")
	_verificar(float(d5["mult_agressividade_silhueta"]) > float(d1["mult_agressividade_silhueta"]), "Dia 5 deve aumentar agressividade da Silhueta.")
	_verificar(float(d5["mult_visao_rondante"]) > float(d1["mult_visao_rondante"]), "Dia 5 deve ampliar visão do Rondante.")
	_verificar(float(d5["mult_intervalo_eventos"]) < float(d1["mult_intervalo_eventos"]), "Dia 5 deve reduzir intervalo entre eventos noturnos.")
	print("OK: Curva de escalamento Endless validada do Dia 1 ao Dia 5.")


func _teste_5_radio_ciclico_dia_avancado(radio: Node) -> void:
	print("\n--- [5] Teste de Boletins Cíclicos do Rádio no Dia 5+ ---")
	_verificar(radio != null and radio is Radio, "Radio deve estar vinculado no GameManager.")
	if radio == null or not (radio is Radio):
		return
	var r := radio as Radio
	r.tocar_noticia(5)
	_verificar(r.esta_transmitindo(), "Rádio no Dia 5 deve transmitir boletim Endless ao invés de ficar sem falas.")
	_verificar(r.obter_texto_atual().contains("Dia 5"), "Boletim Endless do Dia 5 deve mencionar o dia atual (atual: %s)." % r.obter_texto_atual())
	r.parar_radio()
	print("OK: Boletins cíclicos Endless do rádio validados.")


func _teste_6_persistencia_recorde_e_menu(gerente: GameManager) -> void:
	print("\n--- [6] Teste de Persistência de Recorde Local e MainMenu ---")
	gerente.dia_atual = 1
	gerente.dias_sobrevividos = 0
	gerente.tarefas_concluidas_rodada = 0
	gerente.iniciar_novo_dia()
	gerente.tarefas_concluidas = gerente.tarefas_totais
	gerente.tarefas_concluidas_rodada = gerente.tarefas_totais
	gerente.tentar_dormir(true)
	await process_frame

	_verificar(gerente.dias_sobrevividos == 1 and gerente.dia_atual == 2, "Dormir deve incrementar dias_sobrevividos para 1 e avançar para o Dia 2.")
	var salvo: Dictionary = RegistroEndless.carregar(CAMINHO_SAVE_TMP)
	_verificar(int(salvo.get("recorde_dias", 0)) == 1, "RegistroEndless deve persistir recorde_dias == 1.")
	_verificar(int(salvo.get("recorde_tarefas", 0)) == gerente.tarefas_totais, "RegistroEndless deve persistir recorde_tarefas.")

	var cena_menu := load("res://scenes/ui/main_menu.tscn") as PackedScene
	_verificar(cena_menu != null, "Não foi possível carregar main_menu.tscn para validar exibição do recorde.")
	if cena_menu != null:
		var menu := cena_menu.instantiate() as MainMenu
		root.add_child(menu)
		await process_frame
		menu.atualizar_recorde_endless(CAMINHO_SAVE_TMP)
		_verificar(menu.label_recorde_endless != null and menu.label_recorde_endless.text.contains("1 NOITE"), "MainMenu deve exibir o recorde salvo na LabelRecordeEndless.")
		menu.queue_free()
		await process_frame

	print("OK: Persistência local de recordes e exibição no MainMenu validadas.")
