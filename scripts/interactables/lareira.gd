class_name Lareira
extends Interactable

## Lareira rústica da Sala (Dread Fields / PS2).
## Inicia o dia apagada (Lenha_Apagada visível) e aquece a casa à noite após o jogador pegar lenha.

signal lareira_acesa_alterada(acesa: bool)

@export_category("Configurações da Lareira")
@export var id_tarefa: String = "acender_lareira"
@export var nome_exibicao: String = "Acender lareira"
@export var som_fogo: AudioStream

@export_category("Iluminação do Fogo")
@export var energia_base_fogo: float = 1.85
@export var cor_fogo: Color = Color("#ff8833")

var lareira_acesa: bool = false
var _brasa_fraca: bool = false

var _tempo_fogo: float = 0.0
var _escala_base_chamas: Vector3 = Vector3.ONE

var _lenha_apagada: Node3D = null
var _lenha_acesa: Node3D = null
var _chamas_quads: Node3D = null
var _luz_fogo: OmniLight3D = null
var _particulas_fagulhas: GPUParticles3D = null
var _particulas_fumaca: GPUParticles3D = null
var _audio_fogo_loop: AudioStreamPlayer3D = null


func _init() -> void:
	exigir_lanterna_a_noite = false
	exigir_sequencia_direcional = false


func _ready() -> void:
	add_to_group("lareiras")
	_atualizar_grupo_por_dia(GameManager.instance.dia_atual if GameManager.instance != null else 1)
	_resolver_referencias()
	_configurar_particulas_e_audio()
	_aplicar_estado_fogo(false)

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)


func _exit_tree() -> void:
	if _audio_fogo_loop != null:
		_audio_fogo_loop.stop()
		_audio_fogo_loop.stream = null


func _process(delta: float) -> void:
	if not lareira_acesa:
		return

	_tempo_fogo += delta
	if _luz_fogo != null and is_instance_valid(_luz_fogo):
		var flicker := sin(_tempo_fogo * 7.3) * 0.18 + sin(_tempo_fogo * 17.9) * 0.09
		if _brasa_fraca:
			_luz_fogo.light_energy = clampf(0.32 + flicker * 0.25, 0.16, 0.50)
		else:
			_luz_fogo.light_energy = clampf(energia_base_fogo + flicker, 0.8, 3.2)

	if _chamas_quads != null and is_instance_valid(_chamas_quads):
		var pulse_xz := 1.0 + sin(_tempo_fogo * 11.2) * 0.05
		var pulse_y := 1.0 + sin(_tempo_fogo * 14.7) * 0.11
		_chamas_quads.scale = _escala_base_chamas * Vector3(pulse_xz, pulse_y, pulse_xz)


func pode_interagir() -> bool:
	return super.pode_interagir() and not lareira_acesa


func usa_interacao_segurar() -> bool:
	if not pode_interagir():
		return false
	var gerente := GameManager.instance
	if gerente == null:
		return false
	if gerente.dia_atual >= 2 and not gerente.precisa_aquecer and not gerente.verificar_permissao_tarefa(id_tarefa, false):
		return false
	var tem_lenha := gerente.jogador_com_lenha
	var livre_debug := gerente.has_method("esta_interacao_livre_debug") and gerente.esta_interacao_livre_debug()
	return tem_lenha or livre_debug


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return

	var gerente := GameManager.instance
	if gerente != null and gerente.dia_atual >= 2 and not gerente.precisa_aquecer and not gerente.verificar_permissao_tarefa(id_tarefa, true):
		return
	var tem_lenha := gerente.jogador_com_lenha if gerente != null else false
	var livre_debug := gerente != null and gerente.has_method("esta_interacao_livre_debug") and gerente.esta_interacao_livre_debug()
	if not tem_lenha and not livre_debug:
		if gerente != null:
			gerente.mostrar_pensamento("Preciso pegar lenha antes de acender o fogo.", 3.2)
			gerente.status_temporario.emit("Preciso pegar lenha antes de acender o fogo.")
		return

	if _iniciar_segurar_micro_interacao(
		jogador,
		2.0,
		func() -> void:
			_resetar_brasa_pre_acendimento()
			concluir_interacao_direta(jogador),
		"Acendendo lareira",
		func(p: float) -> void: _atualizar_brasa_pre_acendimento(p),
		func() -> void: _resetar_brasa_pre_acendimento()
	):
		return

	super.interagir(jogador)


func _atualizar_brasa_pre_acendimento(progresso: float) -> void:
	if lareira_acesa or _luz_fogo == null or not is_instance_valid(_luz_fogo):
		return
	_luz_fogo.visible = progresso > 0.04
	_luz_fogo.light_energy = clampf(progresso * 0.55, 0.0, 0.55)


func _resetar_brasa_pre_acendimento() -> void:
	if lareira_acesa or _luz_fogo == null or not is_instance_valid(_luz_fogo):
		return
	_luz_fogo.visible = false
	_luz_fogo.light_energy = 0.0


func _executar_interacao(_jogador: Node3D) -> void:
	if lareira_acesa:
		return

	lareira_acesa = true
	interacao_ativa = false
	_aplicar_estado_fogo(true)

	var pai_fx: Node = get_parent() if get_parent() != null else self
	var pos_fornalha := global_transform * Vector3(0.0, 0.28, 0.30)
	BancoAudioDelusio.tocar_3d(pai_fx, &"lareira_acender", pos_fornalha, -2.0, 16.0)
	FabricaParticulasDelusio.disparar_burst_tarefa(pai_fx, &"faiscas", pos_fornalha)

	if GameManager.instance != null:
		GameManager.instance.registrar_lareira_acesa()

	lareira_acesa_alterada.emit(true)


func _resolver_referencias() -> void:
	var modelo := get_node_or_null("ModeloLareira")
	var raiz_busca: Node = modelo if modelo != null else self
	_lenha_apagada = raiz_busca.find_child("Lenha_Apagada", true, false) as Node3D
	_lenha_acesa = raiz_busca.find_child("Lenha_Acesa_Brasas", true, false) as Node3D
	_chamas_quads = raiz_busca.find_child("Chamas_Quads", true, false) as Node3D
	if _chamas_quads != null:
		_escala_base_chamas = _chamas_quads.scale

	_luz_fogo = get_node_or_null("LuzFogo") as OmniLight3D
	if _luz_fogo == null:
		_luz_fogo = OmniLight3D.new()
		_luz_fogo.name = "LuzFogo"
		_luz_fogo.position = Vector3(0.0, 0.45, 0.44)
		_luz_fogo.omni_range = 5.0
		_luz_fogo.omni_attenuation = 1.3
		_luz_fogo.shadow_enabled = true
		add_child(_luz_fogo)
	_luz_fogo.light_color = cor_fogo


func _configurar_particulas_e_audio() -> void:
	_particulas_fagulhas = get_node_or_null("ParticulasFagulhas") as GPUParticles3D
	if _particulas_fagulhas == null:
		_particulas_fagulhas = FabricaParticulasDelusio.criar_fagulhas_lareira()
		add_child(_particulas_fagulhas)

	_particulas_fumaca = get_node_or_null("ParticulasFumaca") as GPUParticles3D
	if _particulas_fumaca == null:
		_particulas_fumaca = FabricaParticulasDelusio.criar_fumaca_lareira()
		add_child(_particulas_fumaca)

	_audio_fogo_loop = get_node_or_null("AudioFogoLoop") as AudioStreamPlayer3D
	if _audio_fogo_loop == null:
		_audio_fogo_loop = AudioStreamPlayer3D.new()
		_audio_fogo_loop.name = "AudioFogoLoop"
		_audio_fogo_loop.position = Vector3(0.0, 0.35, 0.30)
		_audio_fogo_loop.max_distance = 14.0
		_audio_fogo_loop.volume_db = -7.0
		add_child(_audio_fogo_loop)
	_audio_fogo_loop.bus = BancoAudioDelusio.resolver_bus(&"Ambiente")
	if som_fogo != null:
		_audio_fogo_loop.stream = som_fogo
	elif _audio_fogo_loop.stream == null:
		_audio_fogo_loop.stream = BancoAudioDelusio.obter_sfx(&"lareira_fogo_loop")


func _aplicar_estado_fogo(esta_acesa: bool) -> void:
	if _lenha_apagada != null:
		_lenha_apagada.visible = not esta_acesa
	if _lenha_acesa != null:
		_lenha_acesa.visible = esta_acesa
	if _chamas_quads != null:
		_chamas_quads.visible = esta_acesa
		_chamas_quads.scale = _escala_base_chamas

	if _luz_fogo != null:
		_luz_fogo.visible = esta_acesa
		_luz_fogo.light_energy = energia_base_fogo if esta_acesa else 0.0

	if _particulas_fagulhas != null:
		_particulas_fagulhas.emitting = esta_acesa
	if _particulas_fumaca != null:
		_particulas_fumaca.emitting = esta_acesa

	if _audio_fogo_loop != null:
		if esta_acesa:
			if som_fogo != null:
				_audio_fogo_loop.stream = som_fogo
			elif _audio_fogo_loop.stream == null:
				_audio_fogo_loop.stream = BancoAudioDelusio.obter_sfx(&"lareira_fogo_loop")
			if _audio_fogo_loop.stream != null and not _audio_fogo_loop.playing:
				_audio_fogo_loop.play()
		elif _audio_fogo_loop.playing:
			_audio_fogo_loop.stop()

	prompt_interacao = "Lareira acesa" if esta_acesa else nome_exibicao
	set_process(esta_acesa)


func apagar_imediato() -> void:
	lareira_acesa = false
	_brasa_fraca = false
	_aplicar_estado_fogo(false)


func definir_modo_brasa_fraca(ativo: bool) -> void:
	_brasa_fraca = ativo
	if not lareira_acesa:
		return
	if _chamas_quads != null:
		_chamas_quads.visible = not ativo
	if _lenha_acesa != null:
		_lenha_acesa.visible = true
	if _particulas_fagulhas != null:
		_particulas_fagulhas.emitting = not ativo
	if _particulas_fumaca != null:
		_particulas_fumaca.emitting = true
	if _luz_fogo != null:
		_luz_fogo.visible = true
		_luz_fogo.light_energy = 0.32 if ativo else energia_base_fogo
	if _audio_fogo_loop != null:
		_audio_fogo_loop.volume_db = -17.0 if ativo else -7.0


func obter_alvo_raio_localizador() -> Node3D:
	var gerente := GameManager.instance
	if gerente != null and not lareira_acesa and not gerente.jogador_com_lenha and get_tree() != null:
		var pilha := get_tree().get_first_node_in_group("pilhas_lenha") as Node3D
		if pilha != null:
			return pilha
	return self


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_ao_iniciar_novo_dia(dia)


func _atualizar_grupo_por_dia(dia: int) -> void:
	if dia == 2:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")


func _ao_iniciar_novo_dia(dia: int) -> void:
	_atualizar_grupo_por_dia(dia)
	lareira_acesa = false
	_brasa_fraca = false
	interacao_ativa = true
	_tempo_fogo = 0.0
	_aplicar_estado_fogo(false)
	lareira_acesa_alterada.emit(false)
