extends SceneTree

## Teste Automatizado Headless — Mecânica de Frio Noturno, Pilha de Lenha e Lareira:
## 1. Estado inicial apagado (lareira_acesa = false, precisa_aquecer = false, LuzFogo #ff8833 com sombra e alcance 5.0m desligada)
## 2. Tentativa antecipada de pegar lenha / acender lareira exibe mensagens corretas
## 3. Ao anoitecer (EstadoDia.NOITE), tentar dormir bloqueia, mostra pensamento e objetivo, e libera PilhaLenha
## 4. Coleta lenha em PilhaLenha -> acende Lareira (malhas, luz com flicker, som, partículas, pensamento e objetivo)
## 5. Dormir funciona após acender a lareira e reseta tudo para o novo dia

var _falhas: Array[String] = []


func _initialize() -> void:
	call_deferred("_executar")


func _verificar(condicao: bool, mensagem: String) -> void:
	if not condicao:
		_falhas.append(mensagem)
		push_error("FALHA: " + mensagem)


func _executar() -> void:
	print("=== INICIANDO TESTE: MECÂNICA DE FRIO E LAREIRA NOTURNA ===\n")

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
	var lareira := mundo.get_node_or_null("Casa _final-col/Lareira") as Lareira
	var pilha := mundo.get_node_or_null("PilhaLenha") as PilhaLenha
	var cama := casa.find_child("StaticBody3D", true, false) as Cama if casa != null else null
	for node_c in get_nodes_in_group("interactables") if false else []:
		pass
	if casa != null:
		var no_cama := casa.find_child("cama", true, false)
		if no_cama != null:
			for f in no_cama.get_children():
				if f is Cama:
					cama = f as Cama
					break

	_verificar(gerente != null and player != null and casa != null and lareira != null and pilha != null and cama != null,
		"Nós obrigatórios (GameManager, Player, Casa, Lareira, PilhaLenha, Cama) devem existir em world.tscn.")

	if _falhas.is_empty():
		_teste_1_estado_inicial(gerente, casa, lareira, pilha)
		_teste_2_bloqueios_iniciais(gerente, player, lareira, pilha)
		_teste_3_fluxo_noite_dormir_lenha_lareira(gerente, player, lareira, pilha, cama)

	mundo.queue_free()
	await process_frame

	if _falhas.is_empty():
		print("\nOK: Todos os testes da mecânica de frio e lareira passaram!")
		quit(0)
	else:
		push_error("\nERRO: %d falhas encontradas no teste da lareira:" % _falhas.size())
		for f in _falhas:
			push_error(" - " + f)
		quit(1)


func _teste_1_estado_inicial(gerente: GameManager, casa: CasaControlador, lareira: Lareira, pilha: PilhaLenha) -> void:
	print("--- [1] Estado Inicial Apagado ---")
	_verificar(not gerente.lareira_acesa and not gerente.precisa_aquecer and not gerente.jogador_com_lenha,
		"GameManager deve iniciar com lareira_acesa=false, precisa_aquecer=false, jogador_com_lenha=false.")
	_verificar(not lareira.lareira_acesa and lareira.pode_interagir(), "Lareira deve iniciar apagada e interagível.")
	_verificar(not lareira.is_in_group("tarefas"), "Lareira não deve poluir o grupo 'tarefas' diurnas.")
	_verificar(casa.contem_ponto_interno(lareira.global_position), "Lareira deve estar dentro da Casa _final-col.")

	var col_lareira := lareira.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var col_pilha := pilha.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_verificar(col_lareira != null and not col_lareira.disabled, "Lareira deve ter CollisionShape3D ativo.")
	_verificar(col_pilha != null and not col_pilha.disabled, "PilhaLenha deve ter CollisionShape3D ativo.")

	var apagada := lareira.find_child("Lenha_Apagada", true, false) as Node3D
	var acesa := lareira.find_child("Lenha_Acesa_Brasas", true, false) as Node3D
	var chamas := lareira.find_child("Chamas_Quads", true, false) as Node3D
	var luz := lareira.get_node_or_null("LuzFogo") as OmniLight3D
	var toras_sup := pilha.get_node_or_null("MalhaPilha/TorasSuperiores") as Node3D

	_verificar(apagada != null and apagada.visible, "Lenha_Apagada deve iniciar visível.")
	_verificar(acesa != null and not acesa.visible, "Lenha_Acesa_Brasas deve iniciar oculta.")
	_verificar(chamas != null and not chamas.visible, "Chamas_Quads deve iniciar oculto.")
	_verificar(luz != null and not luz.visible and luz.shadow_enabled and is_equal_approx(luz.omni_range, 5.0),
		"LuzFogo deve iniciar desligada com range 5.0 e sombras ativadas.")
	_verificar(luz != null and luz.light_color.is_equal_approx(Color("#ff8833")), "LuzFogo deve ter cor âmbar #ff8833.")
	_verificar(toras_sup != null and toras_sup.visible, "PilhaLenha deve iniciar com todas as toras visíveis.")


func _teste_2_bloqueios_iniciais(gerente: GameManager, player: Player, lareira: Lareira, pilha: PilhaLenha) -> void:
	print("--- [2] Bloqueios Antecipados (PilhaLenha e Lareira) ---")
	var pensamentos: Array[String] = []
	gerente.pensamento_exibido.connect(func(txt: String, _d: float): pensamentos.append(txt))

	pilha.interagir(player)
	_verificar(not gerente.jogador_com_lenha, "PilhaLenha não deve entregar lenha antes de precisa_aquecer=true.")
	_verificar(pensamentos.size() >= 1 and pensamentos[-1] == "Não preciso de lenha agora.",
		"PilhaLenha antes do frio deve exibir 'Não preciso de lenha agora.'")

	lareira.interagir(player)
	_verificar(not lareira.lareira_acesa and not gerente.lareira_acesa, "Lareira não deve acender sem jogador_com_lenha.")
	_verificar(pensamentos.size() >= 2 and pensamentos[-1] == "Preciso pegar lenha antes de acender o fogo.",
		"Lareira sem lenha deve exibir 'Preciso pegar lenha antes de acender o fogo.'")


func _teste_3_fluxo_noite_dormir_lenha_lareira(gerente: GameManager, player: Player, lareira: Lareira, pilha: PilhaLenha, cama: Cama) -> void:
	print("--- [3] Fluxo Completo ao Anoitecer ---")
	if gerente.intro_dia1 != null:
		gerente.intro_dia1.encerrar_se_ativa()
	gerente.ativar_sequencia_tarefas_dia()

	for p in get_nodes_in_group("portas"):
		if p is PortaEntrada:
			(p as PortaEntrada).definir_aberta_instantaneo(false)

	for id_t in gerente.ordem_tarefas_dia:
		gerente.concluir_tarefa(id_t)

	_verificar(gerente.horario_atual == ClimaAmbiente.EstadoDia.NOITE, "Após concluir tarefas do dia, deve estar em EstadoDia.NOITE.")

	var pensamentos: Array[String] = []
	gerente.pensamento_exibido.connect(func(txt: String, _d: float): pensamentos.append(txt))

	var dia_antes := gerente.dia_atual
	cama.interagir(player)
	_verificar(gerente.dia_atual == dia_antes, "Cama deve bloquear o sono quando lareira_acesa=false.")
	_verificar(gerente.precisa_aquecer, "Tentativa de dormir no frio deve ativar precisa_aquecer=true.")
	_verificar(not pensamentos.is_empty() and pensamentos[-1] == "Está frio, devo acender a lareira.",
		"Cama deve exibir pensamento 'Está frio, devo acender a lareira.'")
	_verificar(gerente.label_tarefas != null and gerente.label_tarefas.text == "Pegue lenha e acenda a lareira.",
		"HUD objetivo deve atualizar para 'Pegue lenha e acenda a lareira.'")

	# Coleta lenha na PilhaLenha
	pilha.interagir(player)
	_verificar(gerente.jogador_com_lenha, "PilhaLenha deve definir jogador_com_lenha=true.")
	var toras_sup := pilha.get_node_or_null("MalhaPilha/TorasSuperiores") as Node3D
	_verificar(toras_sup != null and not toras_sup.visible, "PilhaLenha deve reduzir visualmente ao coletar.")
	_verificar(pensamentos[-1] == "Peguei a lenha. Agora vou colocar na lareira e acender o fogo.",
		"PilhaLenha deve exibir pensamento esperado ao pegar lenha.")
	_verificar(gerente.label_tarefas != null and gerente.label_tarefas.text == "Acenda a lareira.",
		"HUD objetivo deve atualizar para 'Acenda a lareira.'")

	# Acende a lareira
	lareira.interagir(player)
	_verificar(lareira.lareira_acesa and gerente.lareira_acesa, "Lareira deve acender após pegar lenha.")
	_verificar(not lareira.pode_interagir(), "Lareira acesa não deve permitir nova interação.")
	_verificar(pensamentos[-1] == "O fogo pegou... A casa já está esquentando. Agora posso dormir.",
		"Lareira deve exibir pensamento esperado ao acender.")
	_verificar(gerente.label_tarefas != null and gerente.label_tarefas.text == "Vá dormir na cama.",
		"HUD objetivo deve atualizar para 'Vá dormir na cama.'")

	var apagada := lareira.find_child("Lenha_Apagada", true, false) as Node3D
	var acesa := lareira.find_child("Lenha_Acesa_Brasas", true, false) as Node3D
	var chamas := lareira.find_child("Chamas_Quads", true, false) as Node3D
	var luz := lareira.get_node_or_null("LuzFogo") as OmniLight3D
	var audio := lareira.get_node_or_null("AudioFogoLoop") as AudioStreamPlayer3D

	_verificar(apagada != null and not apagada.visible, "Lenha_Apagada deve ocultar ao acender.")
	_verificar(acesa != null and acesa.visible, "Lenha_Acesa_Brasas deve aparecer ao acender.")
	_verificar(chamas != null and chamas.visible, "Chamas_Quads deve aparecer ao acender.")
	_verificar(luz != null and luz.visible and luz.light_energy > 0.5, "LuzFogo deve acender com energia positiva.")
	_verificar(audio != null and audio.stream != null, "AudioFogoLoop deve possuir stream válido.")

	lareira._process(0.15)
	_verificar(luz.light_energy > 0.5, "Flicker da LuzFogo deve oscilar mantendo energia válida.")

	# Agora consegue dormir e reseta para o novo dia
	cama.interagir(player)
	_verificar(gerente.dia_atual == dia_antes + 1, "Com lareira_acesa=true, cama deve avançar o dia.")
	_verificar(not gerente.lareira_acesa and not gerente.precisa_aquecer and not gerente.jogador_com_lenha,
		"Novo dia deve resetar estados de aquecimento no GameManager.")
	_verificar(not lareira.lareira_acesa and lareira.pode_interagir(), "Lareira deve resetar apagada no novo dia.")
	_verificar(toras_sup != null and toras_sup.visible and pilha.pode_interagir(),
		"PilhaLenha deve restaurar visual e interação no novo dia.")
