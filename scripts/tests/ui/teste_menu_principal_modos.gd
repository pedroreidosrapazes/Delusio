extends SceneTree

## Teste Automatizado Headless — Menu Principal como Entrada e Seleção de Modos:
## Verifica project.godot, botões de Debug Mode e Modo História,
## disponibilidade do Modo História com narrativa completa e propagação para GameManager.

var _falhas: Array[String] = []


func _initialize() -> void:
	call_deferred("_executar")


func _verificar(condicao: bool, mensagem: String) -> void:
	if not condicao:
		_falhas.append(mensagem)
		push_error("FALHA: " + mensagem)


func _executar() -> void:
	print("=== INICIANDO TESTES DO MENU PRINCIPAL E SELEÇÃO DE MODOS ===\n")

	var main_scene := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	_verificar(main_scene == "res://scenes/ui/main_menu.tscn", "A cena inicial do projeto deve ser res://scenes/ui/main_menu.tscn (atual: %s)." % main_scene)

	var cena_menu := load("res://scenes/ui/main_menu.tscn") as PackedScene
	_verificar(cena_menu != null, "Não foi possível carregar res://scenes/ui/main_menu.tscn.")
	if cena_menu != null:
		var menu := cena_menu.instantiate() as MainMenu
		_verificar(menu != null, "Instância raiz de main_menu.tscn deve ser MainMenu.")
		if menu != null:
			root.add_child(menu)
			await process_frame

			var btn_endless := menu.get_node_or_null("MenuPrincipal/ColunaEsquerda/BotoesContainer/BotaoModoEndless") as Button
			var btn_historia := menu.get_node_or_null("MenuPrincipal/ColunaEsquerda/BotoesContainer/BotaoModoHistoria") as Button
			var btn_config := menu.get_node_or_null("MenuPrincipal/ColunaEsquerda/BotoesContainer/BotaoConfiguracoes") as Button
			var btn_sair := menu.get_node_or_null("MenuPrincipal/ColunaEsquerda/BotoesContainer/BotaoSair") as Button
			var lbl_desc := menu.get_node_or_null("MenuPrincipal/ColunaEsquerda/LabelDescricaoModo") as Label

			_verificar(btn_endless != null and btn_historia != null and btn_config != null and btn_sair != null, "Todos os botões principais (Debug Mode, História, Config, Sair) devem existir em main_menu.tscn.")
			if btn_endless != null:
				_verificar(btn_endless.text == "DEBUG MODE", "BotaoModoEndless deve exibir 'DEBUG MODE' (atual: '%s')." % btn_endless.text)
			if btn_historia != null:
				_verificar(btn_historia.text == "MODO HISTÓRIA", "BotaoModoHistoria deve exibir 'MODO HISTÓRIA' (atual: '%s')." % btn_historia.text)
			_verificar(menu.label_recorde_endless != null and not menu.label_recorde_endless.visible, "LabelRecordeEndless deve permanecer oculto no menu principal.")
			_verificar(lbl_desc != null, "LabelDescricaoModo deve existir abaixo dos botões principais.")
			_verificar(menu.modo_historia_disponivel, "Modo História deve iniciar habilitado (modo_historia_disponivel == true).")

			var iniciou_historia := menu.iniciar_modo_historia()
			_verificar(iniciou_historia, "iniciar_modo_historia() deve retornar true e carregar o Modo História.")
			_verificar(GameManager.modo_jogo_selecionado == GameManager.ModoJogo.HISTORIA, "iniciar_modo_historia() deve selecionar ModoJogo.HISTORIA.")

			menu.queue_free()
			await process_frame

	GameManager.definir_modo_jogo(GameManager.ModoJogo.ENDLESS)
	var cena_mundo := load("res://scenes/levels/world.tscn") as PackedScene
	_verificar(cena_mundo != null, "Não foi possível carregar res://scenes/levels/world.tscn.")
	if cena_mundo != null:
		var mundo := cena_mundo.instantiate()
		root.add_child(mundo)
		current_scene = mundo
		await process_frame

		var gerente := mundo.get_node_or_null("GameManager") as GameManager
		_verificar(gerente != null, "GameManager deve existir em world.tscn.")
		if gerente != null:
			_verificar(gerente.modo_jogo == GameManager.ModoJogo.ENDLESS, "GameManager deve herdar MODO_DEBUG.")
			_verificar(gerente.esta_em_modo_debug(), "esta_em_modo_debug() deve retornar true.")
			_verificar(gerente.esta_em_modo_endless(), "esta_em_modo_endless() deve manter compatibilidade retornando true.")
			_verificar(gerente.obter_nome_modo_jogo() == "DEBUG MODE", "obter_nome_modo_jogo() deve retornar 'DEBUG MODE'.")

		mundo.queue_free()
		await process_frame

		GameManager.definir_modo_jogo(GameManager.ModoJogo.HISTORIA)
		var mundo_hist := cena_mundo.instantiate()
		root.add_child(mundo_hist)
		current_scene = mundo_hist
		await process_frame

		var gerente_hist := mundo_hist.get_node_or_null("GameManager") as GameManager
		_verificar(gerente_hist != null, "GameManager deve existir em world.tscn no Modo História.")
		if gerente_hist != null:
			_verificar(gerente_hist.modo_jogo == GameManager.ModoJogo.HISTORIA, "GameManager deve herdar ModoJogo.HISTORIA.")
			_verificar(not gerente_hist.esta_em_modo_debug(), "esta_em_modo_debug() deve retornar false no Modo História.")
			_verificar(not gerente_hist.esta_em_sandbox_debug(), "esta_em_sandbox_debug() deve retornar false no Modo História.")
			_verificar(gerente_hist.obter_nome_modo_jogo() == "MODO HISTÓRIA", "obter_nome_modo_jogo() deve retornar 'MODO HISTÓRIA'.")
			_verificar(gerente_hist.exigir_ordem_tarefas, "Modo História deve manter ordem sequencial das tarefas.")
			if gerente_hist.intro_dia1 != null:
				gerente_hist.intro_dia1.iniciar_introducao(true)
				await process_frame
				_verificar(gerente_hist.deve_bloquear_portas_intro(), "Modo História deve manter narrativa/introdução do Dia 1 com portas bloqueadas até fim do rádio.")

		mundo_hist.queue_free()
		await process_frame

	if _falhas.is_empty():
		print("\nOK: Menu principal como entrada, Debug Mode, Modo História completo e propagação ao GameManager validados!")
		quit(0)
	else:
		push_error("\nERRO: %d falhas encontradas:" % _falhas.size())
		for f in _falhas:
			push_error(" - " + f)
		quit(1)
