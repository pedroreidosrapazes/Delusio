class_name Player
extends CharacterBody3D

## Controlador de Jogador em Primeira Pessoa.

signal hotbar_alterada()
signal hotbar_selecionada(indice: int)
signal interagivel_focado_alterado(alvo: Interactable)
signal sequencia_interacao_iniciada(sequencia: Array[int], tempo_limite: float, titulo: String)
signal sequencia_interacao_passo(indice: int, total: int)
signal sequencia_interacao_erro(motivo: String, nova_sequencia: Array[int], tempo_restante: float)
signal sequencia_interacao_tempo(restante: float, limite: float)
signal sequencia_interacao_finalizada(sucesso: bool)
signal som_emitido(posicao: Vector3, raio: float, tipo: String)
signal lanterna_estado_alterado(acesa: bool)
signal lanterna_desbloqueada_alterada(desbloqueada: bool)
signal vigilia_janela_alterada(ativa: bool)
signal debug_voo_alterado(ativo: bool, noclip: bool)

const HOTBAR_SLOTS: int = 6
const MAX_POR_ITEM: int = 50
const ACAO_OLHAR_TRAS: StringName = &"look_back"
const LIMITE_PAN_OLHAR_TRAS_GRAUS: float = 85.0

var indice_slot_selecionado: int:
	get:
		return _indice_slot_selecionado

var _indice_slot_selecionado: int = 1
var _slots_hotbar: Array[Dictionary] = [
	{"id": &"lanterna", "quantidade": 1},
	{"id": &"", "quantidade": 0},
	{"id": &"", "quantidade": 0},
	{"id": &"", "quantidade": 0},
	{"id": &"", "quantidade": 0},
	{"id": &"", "quantidade": 0},
]
@export var lanterna_desbloqueada_inicialmente: bool = false
var lanterna_desbloqueada: bool = false
var _lanterna_equipada: bool = false
var _luz_lanterna_acesa: bool = false

@export_category("Movimentação")
@export var velocidade_andar: float = 3.5
@export var velocidade_correr: float = 5.5
@export var forca_pulo: float = 4.0
@export var gravidade: float = 9.8
@export var reticula: ColorRect
@export var label_aviso: Label

const CENA_BALDE_MAO: PackedScene = preload("res://assets/props/balde/balde_dread_fields.glb")
const CENA_ARMADILHA_MAO: PackedScene = preload("res://assets/armadilha de urso/armadilha_urso_dread_fields.glb")
const TEX_TRIGO_COLHIDO: Texture2D = preload("res://assets/props/celeiro/tex_trigo_colhido_dread.png")
const TEX_MADEIRA_TABUAS: Texture2D = preload("res://assets/props/celeiro/tex_madeira_baia_dread.png")
const MAT_FOICE_MADEIRA: Material = preload("res://materials/props/mat_foice_madeira.tres")
const MAT_FOICE_FERRO: Material = preload("res://materials/props/mat_foice_ferro.tres")
const SCRIPT_MACHADO_VISUAL: Script = preload("res://scripts/player/machado_visual.gd")

var tem_foice: bool = false
var tem_machado: bool = false
var tem_balde: bool = false
var balde_cheio: bool = false
var tem_trigo: bool = false
var tem_tabuas: bool = false
var tem_armadilha: bool = false
var _foice_mao: Node3D = null
var _balde_mao: Node3D = null
var _trigo_mao: Node3D = null
var _tabuas_mao: Node3D = null
var _armadilha_mao: Node3D = null
var _tween_foice: Tween = null
var _tween_aviso: Tween = null
var _rot_foice_base: Vector3 = Vector3(-0.18, 0.25, 0.15)

@export_category("Câmera")
@export var sensibilidade_mouse: float = 0.002
@export var sensibilidade_controle: float = 2.4
var rotacao_x_camera: float = 0.0
var olhando_para_tras: bool = false
var _rotacao_y_olhar_tras: float = 0.0
var _ultima_direcao_analogica_seq: int = -1

@export_category("Balanço de Câmera (Head Bobbing)")
@export var balanco_ativo: bool = true
@export var frequencia_andar: float = 2.0
@export var frequencia_correr: float = 3.2
@export var amplitude_vertical: float = 0.06
@export var amplitude_horizontal: float = 0.03

@onready var camera: Camera3D = $Camera3D
@onready var raycast: RayCast3D = $Camera3D/RayCast3D
@onready var lanterna: Node3D = $Camera3D/Flashlight
@onready var luz_lanterna: SpotLight3D = get_node_or_null("Camera3D/Flashlight/SpotLight3D") as SpotLight3D

const COR_LANTERNA_PADRAO := Color("#ffe3a8")
const ALCANCE_LANTERNA_PADRAO: float = 34.0
const ANGULO_LANTERNA_PADRAO: float = 54.0
const ATENUACAO_DISTANCIA_LANTERNA: float = 0.72
const ATENUACAO_ANGULO_LANTERNA: float = 0.70
var _energia_base_lanterna: float = 4.8
var fator_interferencia_lanterna_externo: float = 1.0
var _lanterna_bloqueada_temporariamente: bool = false
var luz_preenchimento_lanterna: OmniLight3D = null

var tempo_balanco: float = 0.0
var posicao_original_camera: Vector3

var _desafio_sequencia: SequenciaDirecionalDesafio = SequenciaDirecionalDesafio.new()
var _interacao_ativa_alvo: Interactable = null
var _interagivel_focado: Interactable = null
var _prompt_interagivel_focado: String = ""
var esconderijo_atual: Node = null
var janela_vigilia_atual: Node = null
var _camera_transform_antes_janela: Transform3D = Transform3D.IDENTITY
var _base_janela_global: Transform3D = Transform3D.IDENTITY
var _rot_janela_yaw: float = 0.0
var _rot_janela_pitch: float = 0.0
var _cooldown_dica_lanterna: float = 0.0
var _timer_som_movimento: float = 0.0
var particulas_poeira_lanterna: GPUParticles3D = null
var controle_travado: bool = false
var debug_voo_ativo: bool = false
var debug_noclip_ativo: bool = false
var debug_multiplicador_velocidade: float = 1.0
var debug_lanterna_sempre_livre: bool = true
@onready var _colisao_corpo: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
var _ultimo_fator_lanterna_aplicado: float = -1.0
var _ultimo_particulas_lanterna: int = -1
var _reticula_interagivel_cache: int = -1
var _camera_em_repouso: bool = true


func _ready() -> void:
	add_to_group("player")
	GameManager.garantir_mapeamento_controle_xbox()
	BancoAudioDelusio.precarregar_sfx([
		&"passo_terra",
		&"passo_madeira",
		&"lanterna_ligar",
		&"lanterna_desligar",
		&"lanterna_bloqueada",
		&"hotbar_troca"
	])
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if camera:
		posicao_original_camera = camera.transform.origin
	_garantir_luz_preenchimento_lanterna()
	if luz_lanterna:
		_aplicar_configuracao_lanterna()
	particulas_poeira_lanterna = FabricaParticulasDelusio.criar_poeira_lanterna()
	var pai_particulas: Node = lanterna if lanterna != null else camera
	if pai_particulas != null:
		pai_particulas.add_child(particulas_poeira_lanterna)

	var em_pesadelo_gm: bool = GameManager.instance != null and GameManager.instance.em_pesadelo
	var horario_escuro: bool = GameManager.instance != null and GameManager.instance.horario_atual >= 1
	var iniciar_desbloqueada: bool = lanterna_desbloqueada_inicialmente or em_pesadelo_gm or horario_escuro
	lanterna_desbloqueada = iniciar_desbloqueada
	_indice_slot_selecionado = 0 if iniciar_desbloqueada else 1
	_lanterna_equipada = iniciar_desbloqueada
	_luz_lanterna_acesa = iniciar_desbloqueada and (em_pesadelo_gm or lanterna_desbloqueada_inicialmente)

	_atualizar_aparencia_lanterna()
	call_deferred("_conectar_sinais_monstros_lanterna")

	_desafio_sequencia.sequencia_iniciada.connect(
		func(seq: Array[int], limite: float, tit: String):
			sequencia_interacao_iniciada.emit(seq, limite, tit)
	)
	_desafio_sequencia.passo_acertado.connect(
		func(idx: int, tot: int):
			sequencia_interacao_passo.emit(idx, tot)
	)
	_desafio_sequencia.sequencia_errada.connect(
		func(motivo: String, seq: Array[int], rest: float):
			emitir_som(22.0, "erro_sequencia")
			sequencia_interacao_erro.emit(motivo, seq, rest)
	)
	_desafio_sequencia.tempo_atualizado.connect(
		func(rest: float, lim: float):
			sequencia_interacao_tempo.emit(rest, lim)
	)
	_desafio_sequencia.sequencia_concluida.connect(_ao_concluir_sequencia)
	_desafio_sequencia.sequencia_cancelada.connect(_ao_cancelar_sequencia)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_definir_olhar_para_tras(false)


func esta_em_interacao_sequencia() -> bool:
	return _desafio_sequencia != null and _desafio_sequencia.ativo


func iniciar_interacao_sequencia(alvo: Interactable) -> void:
	if alvo == null or not alvo.pode_interagir():
		return
	if _desafio_sequencia.ativo:
		cancelar_interacao_sequencia()
	_interacao_ativa_alvo = alvo
	var cfg := alvo.obter_config_sequencia()
	_desafio_sequencia.iniciar(cfg)


func cancelar_interacao_sequencia() -> void:
	if not esta_em_interacao_sequencia():
		return
	_desafio_sequencia.cancelar()


func submeter_direcao_sequencia(dir: int) -> String:
	if not esta_em_interacao_sequencia():
		return "inativo"
	var gerente := GameManager.instance
	if gerente != null and gerente.horario_atual == 2:
		if _interacao_ativa_alvo != null and ("exigir_lanterna_a_noite" in _interacao_ativa_alvo) and _interacao_ativa_alvo.exigir_lanterna_a_noite:
			var em_ambiente_iluminado := _interacao_ativa_alvo.has_method("esta_em_ambiente_iluminado") and _interacao_ativa_alvo.esta_em_ambiente_iluminado()
			if not em_ambiente_iluminado and not esta_com_lanterna_acesa():
				return "escuro"
	return _desafio_sequencia.submeter_direcao(dir)


func _ao_concluir_sequencia() -> void:
	var alvo := _interacao_ativa_alvo
	_interacao_ativa_alvo = null
	sequencia_interacao_finalizada.emit(true)
	if alvo != null and is_instance_valid(alvo) and alvo.pode_interagir():
		alvo.concluir_interacao_direta(self)


func _ao_cancelar_sequencia() -> void:
	_interacao_ativa_alvo = null
	sequencia_interacao_finalizada.emit(false)


func _deve_manter_cursor_livre() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	if tree.paused:
		return true
	for node in tree.get_nodes_in_group("modal_cursor_ui"):
		if node is CanvasItem and (node as CanvasItem).is_visible_in_tree():
			return true
	return false


func definir_controle_travado(travado: bool) -> void:
	controle_travado = travado
	if travado:
		velocity.x = 0.0
		velocity.z = 0.0
		_timer_som_movimento = 0.0
		if olhando_para_tras:
			_definir_olhar_para_tras(false)


func _unhandled_input(event: InputEvent) -> void:
	if controle_travado:
		return

	# Teclas repetidas não devem alternar nem selecionar novamente a hotbar.
	if event is InputEventKey and event.echo:
		return

	# Não recapturar mouse ou mover câmera enquanto um menu modal ou pausa estiver aberto.
	if _deve_manter_cursor_livre():
		return

	# Olhar para trás instantaneamente enquanto segura o botão (bloqueado durante vigília na janela).
	if not esta_olhando_janela() and InputMap.has_action(ACAO_OLHAR_TRAS):
		if event.is_action_pressed(ACAO_OLHAR_TRAS):
			_definir_olhar_para_tras(true)
		elif event.is_action_released(ACAO_OLHAR_TRAS):
			_definir_olhar_para_tras(false)

	# Controle de rotação da câmera pelo mouse
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		_aplicar_rotacao_camera_delta(event.relative.x * sensibilidade_mouse, event.relative.y * sensibilidade_mouse)

	# Alternar captura do cursor do mouse
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			if not _tentar_rachar_lenha_mirando():
				_tentar_rocar_plantacao()
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	elif InputMap.has_action(&"primary_action") and event.is_action_pressed(&"primary_action"):
		if not _tentar_rachar_lenha_mirando():
			_tentar_rocar_plantacao()

	# Se estiver espiando pela janela, sair com [E]/[A], [Esc]/[B] ou Botão Direito
	if esta_olhando_janela():
		var quer_sair_janela: bool = event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)
		if quer_sair_janela:
			sair_vigilia_janela()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("flashlight"):
			alternar_lanterna()
		return

	# Se estiver escondido, sair com tecla de interação ou pulo/cancelar
	if esta_escondido():
		if event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel") or (InputMap.has_action("jump") and event.is_action_pressed("jump")):
			if esconderijo_atual != null and esconderijo_atual.has_method("sair"):
				esconderijo_atual.sair(self)
			else:
				sair_esconderijo()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("flashlight"):
			alternar_lanterna()
		return

	# Se estiver no desafio de sequência direcional
	if esta_em_interacao_sequencia():
		# Cancelar com Botão Direito do Mouse, Backspace ou Botão B / ui_cancel
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT) \
		or (event is InputEventKey and event.pressed and event.keycode == KEY_BACKSPACE) \
		or event.is_action_pressed("ui_cancel"):
			_ultima_direcao_analogica_seq = -1
			cancelar_interacao_sequencia()
			get_viewport().set_input_as_handled()
			return

		var dir_submetida := _resolver_direcao_sequencia_evento(event)
		if dir_submetida != -1:
			submeter_direcao_sequencia(dir_submetida)
			get_viewport().set_input_as_handled()
			return

		# Bloqueia interação e hotbar durante a sequência, mas permite lanterna no botão Y
		if event.is_action_pressed("flashlight") and not (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_DPAD_UP):
			alternar_lanterna()
		return

	# Tecla de Interação
	if event.is_action_pressed("interact"):
		tentar_interagir()

	# Tecla da Lanterna
	if event.is_action_pressed("flashlight"):
		alternar_lanterna()

	# Ciclo da hotbar via LB / RB no controle
	if InputMap.has_action(&"hotbar_prev") and event.is_action_pressed(&"hotbar_prev"):
		_trocar_slot_hotbar_ciclo(-1)
	elif InputMap.has_action(&"hotbar_next") and event.is_action_pressed(&"hotbar_next"):
		_trocar_slot_hotbar_ciclo(1)

	# Seleção dos seis espaços da hotbar.
	for indice in range(HOTBAR_SLOTS):
		var acao := "hotbar_%d" % (indice + 1)
		if InputMap.has_action(acao) and event.is_action_pressed(acao):
			selecionar_slot(indice)
			break


func definir_lanterna_desbloqueada(desbloqueada: bool, selecionar_automaticamente: bool = false) -> void:
	if lanterna_desbloqueada == desbloqueada:
		if not desbloqueada:
			_lanterna_equipada = false
			_luz_lanterna_acesa = false
			if _indice_slot_selecionado == 0:
				_indice_slot_selecionado = 1
			_atualizar_aparencia_lanterna()
		return

	lanterna_desbloqueada = desbloqueada
	if not lanterna_desbloqueada:
		_lanterna_equipada = false
		_luz_lanterna_acesa = false
		if _indice_slot_selecionado == 0:
			_indice_slot_selecionado = 1
			hotbar_selecionada.emit(_indice_slot_selecionado)
		_atualizar_aparencia_lanterna()
		lanterna_estado_alterado.emit(false)
		lanterna_desbloqueada_alterada.emit(false)
		hotbar_alterada.emit()
		return

	lanterna_desbloqueada_alterada.emit(true)
	if selecionar_automaticamente:
		_luz_lanterna_acesa = false
		selecionar_slot(0)
	else:
		_atualizar_aparencia_lanterna()
	hotbar_alterada.emit()


func alternar_lanterna() -> void:
	if not lanterna_desbloqueada:
		return
	if _lanterna_bloqueada_temporariamente:
		if is_inside_tree():
			BancoAudioDelusio.tocar_2d(self, &"lanterna_bloqueada", -4.0, 0.03)
		return
	if not _lanterna_equipada:
		if _slots_hotbar[0]["id"] == &"lanterna":
			selecionar_slot(0)
		else:
			return
	if _luz_lanterna_acesa and _deve_bloquear_desligar_lanterna_zona():
		if is_inside_tree():
			BancoAudioDelusio.tocar_2d(self, &"lanterna_bloqueada", -4.0, 0.03)
		if GameManager.instance != null:
			GameManager.instance.status_temporario.emit("Escuro demais para apagar a lanterna aqui!")
		return
	_luz_lanterna_acesa = not _luz_lanterna_acesa
	_atualizar_aparencia_lanterna()
	if is_inside_tree():
		var id_sfx: StringName = &"lanterna_ligar" if _luz_lanterna_acesa else &"lanterna_desligar"
		BancoAudioDelusio.tocar_2d(self, id_sfx, -5.0, 0.04)
	lanterna_estado_alterado.emit(esta_com_lanterna_acesa())


func esta_com_lanterna_acesa() -> bool:
	return lanterna_desbloqueada and _lanterna_equipada and _luz_lanterna_acesa


func esta_na_zona_breu() -> bool:
	if get_tree() == null:
		return false
	for z in get_tree().get_nodes_in_group("zona_breu_noturno"):
		if z != null and is_instance_valid(z) and z.has_method("esta_jogador_dentro"):
			if z.esta_jogador_dentro(self):
				return true
	return false


func _deve_bloquear_desligar_lanterna_zona() -> bool:
	if GameManager.instance != null and GameManager.instance.has_method("esta_em_sandbox_debug") and GameManager.instance.esta_em_sandbox_debug() and debug_lanterna_sempre_livre:
		return false
	if get_tree() == null:
		return false
	for z in get_tree().get_nodes_in_group("zona_breu_noturno"):
		if z != null and is_instance_valid(z) and z.has_method("deve_bloquear_desligar_lanterna"):
			if z.deve_bloquear_desligar_lanterna(self):
				return true
	return false


func esta_olhando_janela() -> bool:
	return janela_vigilia_atual != null and is_instance_valid(janela_vigilia_atual)


func entrar_vigilia_janela(janela: Node) -> void:
	if janela == null or esta_escondido():
		return
	if esta_olhando_janela():
		sair_vigilia_janela()
	janela_vigilia_atual = janela
	velocity = Vector3.ZERO
	_definir_olhar_para_tras(false)
	_rot_janela_yaw = 0.0
	_rot_janela_pitch = 0.0
	if camera != null:
		_camera_transform_antes_janela = camera.transform
		if janela.has_method("obter_transform_camera"):
			_base_janela_global = janela.obter_transform_camera()
		elif janela is Node3D:
			_base_janela_global = (janela as Node3D).global_transform
		_atualizar_camera_janela()
	if is_inside_tree():
		BancoAudioDelusio.tocar_2d(self, &"janela_entrar", -5.0, 0.04)
	vigilia_janela_alterada.emit(true)


func sair_vigilia_janela() -> void:
	if not esta_olhando_janela():
		return
	var janela := janela_vigilia_atual
	janela_vigilia_atual = null
	_rot_janela_yaw = 0.0
	_rot_janela_pitch = 0.0
	if camera != null:
		camera.transform = _camera_transform_antes_janela
		_atualizar_rotacao_camera()
	if janela != null and is_instance_valid(janela) and janela.has_method("notificar_saida_janela"):
		janela.notificar_saida_janela(self)
	if is_inside_tree():
		BancoAudioDelusio.tocar_2d(self, &"janela_sair", -5.0, 0.04)
	vigilia_janela_alterada.emit(false)


func _atualizar_camera_janela() -> void:
	if camera == null or not esta_olhando_janela():
		return
	var rot_extra := Basis(Vector3.UP, _rot_janela_yaw) * Basis(Vector3.RIGHT, _rot_janela_pitch)
	var alvo_global := Transform3D(_base_janela_global.basis * rot_extra, _base_janela_global.origin)
	if camera.is_inside_tree():
		camera.global_transform = alvo_global
	else:
		camera.transform = alvo_global


func entrar_esconderijo(esconderijo: Node) -> void:
	esconderijo_atual = esconderijo
	velocity = Vector3.ZERO
	if get_tree() != null:
		for monstro in get_tree().get_nodes_in_group("monstros_noturnos"):
			if monstro != null and is_instance_valid(monstro) and monstro.has_method("notificar_jogador_entrou_esconderijo"):
				monstro.notificar_jogador_entrou_esconderijo(self)


func emitir_som(raio: float, tipo: String = "generico") -> void:
	var mult_ruido := 1.0
	var gerente := GameManager.instance
	if gerente != null and ("gerenciador_medicamentos" in gerente) and gerente.gerenciador_medicamentos != null:
		mult_ruido += float(gerente.gerenciador_medicamentos.obter_modificador("ruido_movimento", 0.0))
	var raio_final := maxf(0.0, raio * mult_ruido)
	var pos := global_position if is_inside_tree() else position
	som_emitido.emit(pos, raio_final, tipo)
	if get_tree() != null:
		for monstro in get_tree().get_nodes_in_group("monstros_noturnos"):
			if monstro != null and is_instance_valid(monstro) and monstro.has_method("receber_estimulo_sonoro"):
				monstro.receber_estimulo_sonoro(pos, raio_final)


func sair_esconderijo() -> void:
	esconderijo_atual = null


func esta_escondido() -> bool:
	return esconderijo_atual != null


func obter_slot(indice: int) -> Dictionary:
	if indice < 0 or indice >= HOTBAR_SLOTS:
		return {"id": &"", "quantidade": 0}
	return _slots_hotbar[indice].duplicate()


func selecionar_slot(indice: int) -> void:
	if indice < 0 or indice >= HOTBAR_SLOTS:
		return
	if _slots_hotbar[indice]["id"] == &"lanterna" and not lanterna_desbloqueada:
		return
	var trocou := _indice_slot_selecionado != indice
	_indice_slot_selecionado = indice
	_lanterna_equipada = lanterna_desbloqueada and (_slots_hotbar[indice]["id"] == &"lanterna")
	_atualizar_aparencia_lanterna()
	_atualizar_aparencia_foice()
	_atualizar_aparencia_machado()
	if trocou and is_inside_tree():
		BancoAudioDelusio.tocar_2d(self, &"hotbar_troca", -10.0, 0.04)
	lanterna_estado_alterado.emit(esta_com_lanterna_acesa())
	hotbar_selecionada.emit(indice)


func _trocar_slot_hotbar_ciclo(passo: int) -> void:
	for _i in range(HOTBAR_SLOTS):
		var candidato := posmod(_indice_slot_selecionado + passo * (_i + 1), HOTBAR_SLOTS)
		if _slots_hotbar[candidato]["id"] == &"lanterna" and not lanterna_desbloqueada:
			continue
		selecionar_slot(candidato)
		return


func _aplicar_rotacao_camera_delta(delta_yaw: float, delta_pitch: float) -> void:
	if esta_olhando_janela():
		var lim_y := deg_to_rad(45.0)
		var lim_p := deg_to_rad(25.0)
		_rot_janela_yaw = clampf(_rot_janela_yaw - delta_yaw, -lim_y, lim_y)
		_rot_janela_pitch = clampf(_rot_janela_pitch - delta_pitch, -lim_p, lim_p)
		_atualizar_camera_janela()
	elif olhando_para_tras:
		var limite_pan := deg_to_rad(LIMITE_PAN_OLHAR_TRAS_GRAUS)
		_rotacao_y_olhar_tras = clamp(_rotacao_y_olhar_tras - delta_yaw, -limite_pan, limite_pan)
		rotacao_x_camera = clamp(rotacao_x_camera - delta_pitch, deg_to_rad(-85.0), deg_to_rad(85.0))
		_atualizar_rotacao_camera()
	else:
		rotate_y(-delta_yaw)
		rotacao_x_camera = clamp(rotacao_x_camera - delta_pitch, deg_to_rad(-85.0), deg_to_rad(85.0))
		_atualizar_rotacao_camera()


func aplicar_olhar_controle(look_vec: Vector2, delta: float) -> void:
	if look_vec.length_squared() <= 0.0001 or delta <= 0.0:
		return
	var mag := clampf(look_vec.length(), 0.0, 1.0)
	var curva := look_vec * mag
	_aplicar_rotacao_camera_delta(
		curva.x * sensibilidade_controle * delta,
		curva.y * sensibilidade_controle * delta
	)


func _resolver_direcao_sequencia_evento(event: InputEvent) -> int:
	if event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		if jm.axis != JOY_AXIS_LEFT_X and jm.axis != JOY_AXIS_LEFT_Y:
			return -1
		var stick := Vector2(
			Input.get_joy_axis(jm.device, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(jm.device, JOY_AXIS_LEFT_Y)
		)
		if stick.length_squared() < 0.01:
			stick = Vector2(
				jm.axis_value if jm.axis == JOY_AXIS_LEFT_X else 0.0,
				jm.axis_value if jm.axis == JOY_AXIS_LEFT_Y else 0.0
			)
		var mag := stick.length()
		if mag < 0.35:
			_ultima_direcao_analogica_seq = -1
			return -1
		if mag < 0.62:
			return -1
		var dir_stick: int = -1
		if absf(stick.y) >= absf(stick.x):
			dir_stick = SequenciaDirecionalDesafio.Direcao.CIMA if stick.y < 0.0 else SequenciaDirecionalDesafio.Direcao.BAIXO
		else:
			dir_stick = SequenciaDirecionalDesafio.Direcao.ESQUERDA if stick.x < 0.0 else SequenciaDirecionalDesafio.Direcao.DIREITA
		if dir_stick == _ultima_direcao_analogica_seq:
			return -1
		_ultima_direcao_analogica_seq = dir_stick
		return dir_stick

	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if not jb.pressed:
			return -1
		match jb.button_index:
			JOY_BUTTON_DPAD_UP:
				return SequenciaDirecionalDesafio.Direcao.CIMA
			JOY_BUTTON_DPAD_DOWN:
				return SequenciaDirecionalDesafio.Direcao.BAIXO
			JOY_BUTTON_DPAD_LEFT:
				return SequenciaDirecionalDesafio.Direcao.ESQUERDA
			JOY_BUTTON_DPAD_RIGHT:
				return SequenciaDirecionalDesafio.Direcao.DIREITA

	if event.is_action_pressed("move_forward") or event.is_action_pressed("ui_up") or (event is InputEventKey and event.pressed and (event.keycode == KEY_UP or event.keycode == KEY_W)):
		return SequenciaDirecionalDesafio.Direcao.CIMA
	if event.is_action_pressed("move_back") or event.is_action_pressed("ui_down") or (event is InputEventKey and event.pressed and (event.keycode == KEY_DOWN or event.keycode == KEY_S)):
		return SequenciaDirecionalDesafio.Direcao.BAIXO
	if event.is_action_pressed("move_left") or event.is_action_pressed("ui_left") or (event is InputEventKey and event.pressed and (event.keycode == KEY_LEFT or event.keycode == KEY_A)):
		return SequenciaDirecionalDesafio.Direcao.ESQUERDA
	if event.is_action_pressed("move_right") or event.is_action_pressed("ui_right") or (event is InputEventKey and event.pressed and (event.keycode == KEY_RIGHT or event.keycode == KEY_D)):
		return SequenciaDirecionalDesafio.Direcao.DIREITA
	return -1


func adicionar_item(id: StringName, quantidade: int) -> int:
	if quantidade <= 0:
		return 0
	if id == &"":
		return quantidade

	var alvo := -1
	for indice in range(HOTBAR_SLOTS):
		if _slots_hotbar[indice]["id"] == id:
			alvo = indice
			break
	if alvo == -1:
		for indice in range(HOTBAR_SLOTS):
			if _slots_hotbar[indice]["id"] == &"":
				alvo = indice
				break
	if alvo == -1:
		return quantidade

	var disponivel := MAX_POR_ITEM - int(_slots_hotbar[alvo]["quantidade"])
	var adicionado: int = mini(quantidade, disponivel)
	if adicionado <= 0:
		return quantidade
	_slots_hotbar[alvo]["id"] = id
	_slots_hotbar[alvo]["quantidade"] = int(_slots_hotbar[alvo]["quantidade"]) + adicionado
	hotbar_alterada.emit()
	return quantidade - adicionado


func possui_item(id: StringName, quantidade: int = 1) -> bool:
	if id == &"" or quantidade <= 0:
		return false
	var total := 0
	for indice in range(HOTBAR_SLOTS):
		if _slots_hotbar[indice]["id"] == id:
			total += int(_slots_hotbar[indice]["quantidade"])
			if total >= quantidade:
				return true
	return false


func consumir_item(id: StringName, quantidade: int = 1) -> bool:
	if not possui_item(id, quantidade):
		return false
	var restante := quantidade
	for indice in range(HOTBAR_SLOTS):
		if _slots_hotbar[indice]["id"] == id:
			var qtd_slot := int(_slots_hotbar[indice]["quantidade"])
			var remover := mini(restante, qtd_slot)
			qtd_slot -= remover
			restante -= remover
			if qtd_slot <= 0:
				_slots_hotbar[indice]["id"] = &""
				_slots_hotbar[indice]["quantidade"] = 0
			else:
				_slots_hotbar[indice]["quantidade"] = qtd_slot
			if restante <= 0:
				break
	hotbar_alterada.emit()
	return true


func _garantir_luz_preenchimento_lanterna() -> void:
	if luz_preenchimento_lanterna != null and is_instance_valid(luz_preenchimento_lanterna):
		return
	var pai_luz: Node = lanterna if lanterna != null else camera
	if pai_luz == null:
		return
	luz_preenchimento_lanterna = pai_luz.get_node_or_null("LuzPreenchimentoLanterna") as OmniLight3D
	if luz_preenchimento_lanterna == null:
		luz_preenchimento_lanterna = OmniLight3D.new()
		luz_preenchimento_lanterna.name = "LuzPreenchimentoLanterna"
		pai_luz.add_child(luz_preenchimento_lanterna)
	luz_preenchimento_lanterna.light_color = COR_LANTERNA_PADRAO
	luz_preenchimento_lanterna.light_energy = 0.45
	luz_preenchimento_lanterna.omni_range = 3.2
	luz_preenchimento_lanterna.omni_attenuation = 1.4
	luz_preenchimento_lanterna.shadow_enabled = false


func _conectar_sinais_monstros_lanterna() -> void:
	if get_tree() == null:
		return
	for m in get_tree().get_nodes_in_group("monstros_noturnos"):
		if m != null and is_instance_valid(m) and m.has_signal("atordoado_por_luz"):
			if not m.atordoado_por_luz.is_connected(_ao_rondante_atordoado):
				m.atordoado_por_luz.connect(_ao_rondante_atordoado)


func _ao_rondante_atordoado(_duracao: float) -> void:
	if GameManager.instance != null:
		GameManager.instance.status_temporario.emit("Criatura desnorteada pela luz! Recue!")


func _aplicar_configuracao_lanterna() -> void:
	if luz_lanterna == null:
		return
	luz_lanterna.light_color = COR_LANTERNA_PADRAO
	luz_lanterna.light_energy = _energia_base_lanterna * clampf(fator_interferencia_lanterna_externo, 0.0, 1.5)
	luz_lanterna.spot_range = ALCANCE_LANTERNA_PADRAO
	luz_lanterna.spot_angle = ANGULO_LANTERNA_PADRAO
	luz_lanterna.spot_attenuation = ATENUACAO_DISTANCIA_LANTERNA
	luz_lanterna.spot_angle_attenuation = ATENUACAO_ANGULO_LANTERNA


func _atualizar_aparencia_lanterna() -> void:
	if not lanterna_desbloqueada:
		_lanterna_equipada = false
		_luz_lanterna_acesa = false
	if lanterna:
		lanterna.visible = lanterna_desbloqueada and _lanterna_equipada
	var acesa := lanterna_desbloqueada and _lanterna_equipada and _luz_lanterna_acesa
	if luz_lanterna:
		luz_lanterna.visible = acesa
		if luz_lanterna.visible:
			_aplicar_configuracao_lanterna()
	if luz_preenchimento_lanterna != null and is_instance_valid(luz_preenchimento_lanterna):
		luz_preenchimento_lanterna.visible = acesa
	_atualizar_particulas_lanterna()


func _atualizar_particulas_lanterna() -> void:
	if particulas_poeira_lanterna == null or not is_instance_valid(particulas_poeira_lanterna):
		return
	var noite: bool = GameManager.instance != null and GameManager.instance.horario_atual == 2
	var deve_emitir := esta_com_lanterna_acesa() and noite and is_inside_tree()
	var estado_int := 1 if deve_emitir else 0
	if estado_int != _ultimo_particulas_lanterna:
		_ultimo_particulas_lanterna = estado_int
		particulas_poeira_lanterna.emitting = deve_emitir


func calcular_fator_instabilidade_lanterna(distancia: float) -> float:
	if distancia >= 26.0:
		return 1.0
	return clampf(lerpf(0.35, 1.0, clampf(distancia / 26.0, 0.0, 1.0)), 0.35, 1.0)


func _processar_instabilidade_lanterna(delta: float) -> void:
	if _cooldown_dica_lanterna > 0.0:
		_cooldown_dica_lanterna = maxf(0.0, _cooldown_dica_lanterna - delta)
	if luz_lanterna == null or not is_instance_valid(luz_lanterna) or not _lanterna_equipada or not _luz_lanterna_acesa:
		return

	var fator := clampf(fator_interferencia_lanterna_externo, 0.0, 1.5)
	if is_equal_approx(fator, _ultimo_fator_lanterna_aplicado):
		return
	_ultimo_fator_lanterna_aplicado = fator
	luz_lanterna.light_energy = _energia_base_lanterna * fator
	if luz_preenchimento_lanterna != null and is_instance_valid(luz_preenchimento_lanterna):
		luz_preenchimento_lanterna.light_energy = 0.45 * fator


func definir_interferencia_lanterna(fator: float) -> void:
	fator_interferencia_lanterna_externo = clampf(fator, 0.0, 1.5)
	_ultimo_fator_lanterna_aplicado = fator_interferencia_lanterna_externo
	if luz_lanterna != null and is_instance_valid(luz_lanterna) and _lanterna_equipada and _luz_lanterna_acesa:
		luz_lanterna.light_energy = _energia_base_lanterna * fator_interferencia_lanterna_externo
	if luz_preenchimento_lanterna != null and is_instance_valid(luz_preenchimento_lanterna):
		luz_preenchimento_lanterna.light_energy = 0.45 * fator_interferencia_lanterna_externo


func forcar_apagar_lanterna(bloquear_religar: bool = false, tocar_sfx: bool = true) -> void:
	_lanterna_bloqueada_temporariamente = bloquear_religar
	if _luz_lanterna_acesa:
		_luz_lanterna_acesa = false
		_atualizar_aparencia_lanterna()
		if tocar_sfx and is_inside_tree():
			BancoAudioDelusio.tocar_2d(self, &"lanterna_desligar", -4.0, 0.04)
		lanterna_estado_alterado.emit(false)


func desbloquear_interferencia_lanterna() -> void:
	_lanterna_bloqueada_temporariamente = false
	definir_interferencia_lanterna(1.0)


func tentar_interagir() -> void:
	if esta_em_interacao_sequencia():
		return

	if raycast == null:
		return

	raycast.force_raycast_update()

	if raycast.is_colliding():
		var col = raycast.get_collider()

		# 1. Se for uma instância de Interactable
		if col is Interactable and col.pode_interagir():
			col.interagir(self)
			return

		# 2. Se o pai for Interactable
		var pai = col.get_parent() if col else null
		if pai is Interactable and pai.pode_interagir():
			pai.interagir(self)
			return

		# 3. Suporte polimórfico genérico (has_method)
		if col and col.has_method("interagir"):
			col.interagir()
			return

		# 4. Tenta chamar o método interagir no nó pai (ex: nó raiz de porta ou mobília importada)
		if pai and pai.has_method("interagir"):
			pai.interagir()
			return

	_tentar_rocar_plantacao()


func equipar_foice() -> void:
	tem_foice = true
	if not possui_item(&"foice", 1):
		adicionar_item(&"foice", 1)
	_garantir_foice_mao()
	for idx in range(HOTBAR_SLOTS):
		if _slots_hotbar[idx]["id"] == &"foice":
			selecionar_slot(idx)
			break
	_atualizar_aparencia_foice()


func desequipar_foice() -> void:
	tem_foice = false
	if possui_item(&"foice", 1):
		consumir_item(&"foice", 1)
	_atualizar_aparencia_foice()


func esta_com_foice_selecionada() -> bool:
	return tem_foice and _slots_hotbar[_indice_slot_selecionado]["id"] == &"foice"


func _atualizar_aparencia_foice() -> void:
	if _foice_mao != null and is_instance_valid(_foice_mao):
		_foice_mao.visible = esta_com_foice_selecionada()


func _garantir_foice_mao() -> void:
	if camera == null:
		return
	if _foice_mao != null and is_instance_valid(_foice_mao):
		return
	_foice_mao = camera.get_node_or_null("FoiceMao") as Node3D
	if _foice_mao != null:
		_rot_foice_base = _foice_mao.rotation
		var mat_madeira := MAT_FOICE_MADEIRA
		var mat_ferro := MAT_FOICE_FERRO
		for child in _foice_mao.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if mi != null and mi.mesh != null:
				if mat_madeira != null and mi.mesh.get_surface_count() > 0:
					mi.set_surface_override_material(0, mat_madeira)
				if mat_ferro != null and mi.mesh.get_surface_count() > 1:
					mi.set_surface_override_material(1, mat_ferro)
	else:
		_foice_mao = Node3D.new()
		_foice_mao.name = "FoiceMao"
		_foice_mao.position = Vector3(-0.32, -0.26, -0.48)
		_foice_mao.rotation = _rot_foice_base

		# Cabo provisório da foice
		var cabo := MeshInstance3D.new()
		var cabo_mesh := BoxMesh.new()
		cabo_mesh.size = Vector3(0.035, 0.55, 0.035)
		var mat_cabo := StandardMaterial3D.new()
		mat_cabo.albedo_color = Color(0.28, 0.18, 0.1)
		mat_cabo.roughness = 1.0
		cabo_mesh.material = mat_cabo
		cabo.mesh = cabo_mesh
		cabo.position = Vector3(0.0, 0.18, 0.0)
		_foice_mao.add_child(cabo)

		# Lâmina provisória da foice
		var lamina := MeshInstance3D.new()
		var lamina_mesh := BoxMesh.new()
		lamina_mesh.size = Vector3(0.24, 0.04, 0.015)
		var mat_lamina := StandardMaterial3D.new()
		mat_lamina.albedo_color = Color(0.55, 0.58, 0.62)
		mat_lamina.roughness = 0.65
		lamina_mesh.material = mat_lamina
		lamina.mesh = lamina_mesh
		lamina.position = Vector3(0.11, 0.44, -0.02)
		lamina.rotation = Vector3(0.0, 0.0, -0.22)
		_foice_mao.add_child(lamina)

		camera.add_child(_foice_mao)
	_foice_mao.visible = tem_foice


func _animar_golpe_foice() -> void:
	_garantir_foice_mao()
	if _foice_mao == null:
		return
	if _tween_foice != null and _tween_foice.is_valid():
		_tween_foice.kill()
	_foice_mao.rotation = _rot_foice_base
	_tween_foice = create_tween()
	_tween_foice.tween_property(_foice_mao, "rotation", _rot_foice_base + Vector3(0.0, 0.25, -0.65), 0.1)
	_tween_foice.tween_property(_foice_mao, "rotation", _rot_foice_base, 0.16)


func mostrar_aviso(texto: String) -> void:
	var lbl := _obter_ou_criar_label_aviso()
	if lbl == null:
		return
	lbl.text = texto
	lbl.visible = true
	lbl.modulate.a = 1.0
	if _tween_aviso != null and _tween_aviso.is_valid():
		_tween_aviso.kill()
	_tween_aviso = create_tween()
	_tween_aviso.tween_interval(2.0)
	_tween_aviso.tween_property(lbl, "modulate:a", 0.0, 0.5)
	_tween_aviso.tween_callback(func(): lbl.visible = false)


func _obter_ou_criar_label_aviso() -> Label:
	if label_aviso != null and is_instance_valid(label_aviso):
		return label_aviso
	if get_tree() == null or get_tree().current_scene == null:
		return null
	var hud := get_tree().current_scene.get_node_or_null("Hud")
	var pai: Node = hud if hud != null else get_tree().current_scene
	label_aviso = Label.new()
	label_aviso.name = "LabelAvisoJogador"
	label_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label_aviso.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	label_aviso.offset_left = -280.0
	label_aviso.offset_right = 280.0
	label_aviso.offset_top = -130.0
	label_aviso.offset_bottom = -90.0
	label_aviso.add_theme_font_size_override("font_size", 20)
	label_aviso.add_theme_color_override("font_color", Color(1.0, 0.92, 0.72, 1.0))
	label_aviso.visible = false
	pai.add_child(label_aviso)
	return label_aviso


func equipar_machado() -> void:
	tem_machado = true
	if not possui_item(&"machado", 1):
		adicionar_item(&"machado", 1)
	_garantir_machado_visual()
	for idx in range(HOTBAR_SLOTS):
		if _slots_hotbar[idx]["id"] == &"machado":
			selecionar_slot(idx)
			break
	_atualizar_aparencia_machado()


func desequipar_machado() -> void:
	tem_machado = false
	if possui_item(&"machado", 1):
		consumir_item(&"machado", 1)
	_atualizar_aparencia_machado()


## Limpa ferramentas, props carregados e travas temporárias ao iniciar um novo dia.
func limpar_estado_itens_dia() -> void:
	if esta_em_interacao_sequencia():
		cancelar_interacao_sequencia()
	if esta_olhando_janela():
		sair_vigilia_janela()
	if esta_escondido():
		sair_esconderijo()
	desequipar_foice()
	desequipar_machado()
	definir_balde_visual(false, false)
	definir_trigo_visual(false)
	definir_tabuas_visual(false)
	definir_armadilha_visual(false)
	desbloquear_interferencia_lanterna()
	definir_controle_travado(false)


func esta_com_machado_selecionado() -> bool:
	return tem_machado and _slots_hotbar[_indice_slot_selecionado]["id"] == &"machado"


func _atualizar_aparencia_machado() -> void:
	if camera == null:
		return
	var machado := camera.get_node_or_null("MachadoPlayer") as Node3D
	if machado != null:
		machado.visible = esta_com_machado_selecionado()


func animar_golpe_machado() -> void:
	var machado := _garantir_machado_visual()
	if machado != null and machado.has_method("animar_golpe"):
		machado.animar_golpe()


func _garantir_machado_visual() -> Node3D:
	if camera == null:
		return null
	var machado := camera.get_node_or_null("MachadoPlayer") as Node3D
	if machado == null:
		machado = MachadoVisual.new() if SCRIPT_MACHADO_VISUAL != null else Node3D.new()
		machado.name = "MachadoPlayer"
		machado.position = Vector3(0.32, -0.24, -0.46)
		machado.rotation = Vector3(-0.15, 0.2, 0.08)
		machado.visible = false
		camera.add_child(machado)
	return machado


func definir_balde_visual(segurando: bool, com_agua: bool = false) -> void:
	tem_balde = segurando
	balde_cheio = segurando and com_agua
	var balde := _garantir_balde_visual()
	if balde == null:
		return
	var alca := balde.find_child("Balde_Alca", true, false) as Node3D
	if alca != null:
		alca.rotation_degrees = Vector3.ZERO
	var agua := balde.find_child("Balde_Agua", true, false) as Node3D
	if agua != null:
		agua.visible = balde_cheio
	balde.visible = tem_balde


func atualizar_agua_balde_visual(com_agua: bool) -> void:
	definir_balde_visual(tem_balde, com_agua)


func _garantir_balde_visual() -> Node3D:
	if camera == null:
		return null
	if _balde_mao != null and is_instance_valid(_balde_mao):
		return _balde_mao
	_balde_mao = camera.get_node_or_null("BaldeMao") as Node3D
	if _balde_mao == null:
		var inst := CENA_BALDE_MAO.instantiate() as Node3D
		if inst == null:
			return null
		inst.name = "BaldeMao"
		inst.position = Vector3(-0.29, -0.35, -0.48)
		inst.rotation_degrees = Vector3(4.0, 14.0, -4.0)
		inst.scale = Vector3(0.76, 0.76, 0.76)
		inst.visible = false
		camera.add_child(inst)
		_balde_mao = inst
		_aplicar_materiais_balde_dread(_balde_mao)
	return _balde_mao


func _aplicar_materiais_balde_dread(raiz: Node) -> void:
	if raiz is MeshInstance3D:
		var mi := raiz as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var cop := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					cop.roughness = 1.0
					cop.metallic = 0.0
					cop.metallic_specular = 0.0
					cop.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
					cop.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
					mi.set_surface_override_material(s, cop)
	for filho in raiz.get_children():
		_aplicar_materiais_balde_dread(filho)


func definir_trigo_visual(segurando: bool) -> void:
	tem_trigo = segurando
	var trigo := _garantir_trigo_visual()
	if trigo != null:
		trigo.visible = tem_trigo


func _garantir_trigo_visual() -> Node3D:
	if camera == null:
		return null
	if _trigo_mao != null and is_instance_valid(_trigo_mao):
		return _trigo_mao
	_trigo_mao = camera.get_node_or_null("TrigoMao") as Node3D
	if _trigo_mao == null:
		var mi := MeshInstance3D.new()
		mi.name = "TrigoMao"
		var cyl := CylinderMesh.new()
		cyl.radial_segments = 8
		cyl.rings = 2
		cyl.top_radius = 0.085
		cyl.bottom_radius = 0.105
		cyl.height = 0.34
		mi.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = TEX_TRIGO_COLHIDO
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.metallic_specular = 0.0
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mi.material_override = mat
		mi.position = Vector3(-0.28, -0.30, -0.46)
		mi.rotation_degrees = Vector3(16.0, 12.0, -14.0)
		mi.visible = false
		camera.add_child(mi)
		_trigo_mao = mi
	return _trigo_mao


## Exibe ou oculta o feixe de tábuas carregado na lateral da câmera.
func definir_tabuas_visual(segurando: bool) -> void:
	tem_tabuas = segurando
	var tabuas := _garantir_tabuas_visual()
	if tabuas != null:
		tabuas.visible = tem_tabuas


func _garantir_tabuas_visual() -> Node3D:
	if camera == null:
		return null
	if _tabuas_mao != null and is_instance_valid(_tabuas_mao):
		return _tabuas_mao
	_tabuas_mao = camera.get_node_or_null("TabuasMao") as Node3D
	if _tabuas_mao == null:
		var raiz := Node3D.new()
		raiz.name = "TabuasMao"
		raiz.position = Vector3(-0.30, -0.28, -0.48)
		raiz.rotation_degrees = Vector3(12.0, 16.0, -10.0)

		var mat := StandardMaterial3D.new()
		mat.albedo_texture = TEX_MADEIRA_TABUAS
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.metallic_specular = 0.0
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

		var specs := [
			{"pos": Vector3(0.0, 0.0, 0.0), "size": Vector3(0.085, 0.024, 0.44), "rot": Vector3(0.0, 0.0, 0.0)},
			{"pos": Vector3(0.022, 0.026, -0.015), "size": Vector3(0.082, 0.024, 0.42), "rot": Vector3(0.02, -0.06, 0.08)},
		]
		for i in range(specs.size()):
			var spec: Dictionary = specs[i]
			var mi := MeshInstance3D.new()
			mi.name = "TabuaMao_%d" % i
			var box := BoxMesh.new()
			box.size = spec["size"]
			mi.mesh = box
			mi.material_override = mat
			mi.position = spec["pos"]
			mi.rotation = spec["rot"]
			raiz.add_child(mi)

		raiz.visible = false
		camera.add_child(raiz)
		_tabuas_mao = raiz
	return _tabuas_mao


## Exibe ou oculta a armadilha de urso carregada na lateral inferior da câmera.
func definir_armadilha_visual(segurando: bool) -> void:
	tem_armadilha = segurando
	var armadilha := _garantir_armadilha_visual()
	if armadilha != null:
		armadilha.visible = tem_armadilha


func _garantir_armadilha_visual() -> Node3D:
	if camera == null:
		return null
	if _armadilha_mao != null and is_instance_valid(_armadilha_mao):
		return _armadilha_mao
	_armadilha_mao = camera.get_node_or_null("ArmadilhaMao") as Node3D
	if _armadilha_mao == null:
		var inst := CENA_ARMADILHA_MAO.instantiate() as Node3D
		if inst == null:
			return null
		inst.name = "ArmadilhaMao"
		inst.position = Vector3(-0.30, -0.32, -0.46)
		inst.rotation_degrees = Vector3(24.0, 28.0, -18.0)
		inst.scale = Vector3(0.62, 0.62, 0.62)
		var mand_esq := inst.find_child("Mandibula_Esq", true, false) as Node3D
		var mand_dir := inst.find_child("Mandibula_Dir", true, false) as Node3D
		if mand_esq != null:
			mand_esq.rotation_degrees = Vector3(-82.0, 0.0, 0.0)
		if mand_dir != null:
			mand_dir.rotation_degrees = Vector3(82.0, 0.0, 0.0)
		inst.visible = false
		camera.add_child(inst)
		_armadilha_mao = inst
		_aplicar_materiais_balde_dread(_armadilha_mao)
	return _armadilha_mao


func _tentar_rachar_lenha_mirando() -> bool:
	if raycast == null:
		return false
	raycast.force_raycast_update()
	if not raycast.is_colliding():
		return false
	var col := raycast.get_collider()
	if col is CepoLenha and col.pode_interagir():
		col.interagir(self)
		return true
	var pai: Node = col.get_parent() if col is Node else null
	if pai is CepoLenha and pai.pode_interagir():
		pai.interagir(self)
		return true
	return false


func _tentar_rocar_plantacao() -> bool:
	if GameManager.instance != null and GameManager.instance.dia_atual != 1:
		return false
	if camera == null or get_tree() == null:
		return false
	var plantacoes := get_tree().get_nodes_in_group("plantacoes_cortaveis")
	if plantacoes.is_empty():
		return false
	var ponto_corte := camera.global_position + (-camera.global_transform.basis.z * 1.5)

	var perto_de_plantacao := false
	var plantacao_pendente_alvo: Node = null
	for plantacao in plantacoes:
		if plantacao != null and plantacao.has_method("tem_tufo_no_alcance"):
			if plantacao.tem_tufo_no_alcance(ponto_corte, 2.2):
				perto_de_plantacao = true
				if "concluida" in plantacao and not bool(plantacao.get("concluida")):
					plantacao_pendente_alvo = plantacao
				break

	if not perto_de_plantacao:
		return false

	if plantacao_pendente_alvo != null and GameManager.instance != null:
		var id_plant := str(plantacao_pendente_alvo.get("id_tarefa")) if ("id_tarefa" in plantacao_pendente_alvo) else "rocar_mato"
		if not GameManager.instance.verificar_permissao_tarefa(id_plant, true):
			return false

	if not tem_foice:
		if GameManager.instance != null and GameManager.instance.has_method("mostrar_pensamento"):
			GameManager.instance.mostrar_pensamento("O mato está alto demais. Preciso pegar a foice dentro do paiol.", 3.2)
		else:
			mostrar_aviso("Preciso pegar a foice dentro do paiol primeiro.")
		return false
	if not esta_com_foice_selecionada():
		mostrar_aviso("Selecione a foice na hotbar para cortar.")
		return false

	_animar_golpe_foice()
	var cortados_total := 0
	for plantacao in plantacoes:
		if plantacao != null and plantacao.has_method("cortar_na_area"):
			cortados_total += int(plantacao.cortar_na_area(ponto_corte, 1.8))
	return cortados_total > 0


func _definir_olhar_para_tras(ativo: bool) -> void:
	if olhando_para_tras == ativo:
		return
	olhando_para_tras = ativo
	_rotacao_y_olhar_tras = 0.0
	_atualizar_rotacao_camera()


func _atualizar_rotacao_camera() -> void:
	if camera == null:
		return
	var yaw := (PI + _rotacao_y_olhar_tras) if olhando_para_tras else 0.0
	camera.rotation = Vector3(rotacao_x_camera, yaw, 0.0)


func _process(delta: float) -> void:
	if esta_em_interacao_sequencia():
		if _interacao_ativa_alvo == null or not is_instance_valid(_interacao_ativa_alvo) or not _interacao_ativa_alvo.pode_interagir():
			cancelar_interacao_sequencia()
		else:
			_desafio_sequencia.processar_delta(delta)

	if not controle_travado and not _deve_manter_cursor_livre() and InputMap.has_action(ACAO_OLHAR_TRAS) and not esta_olhando_janela():
		var pressionado := Input.is_action_pressed(ACAO_OLHAR_TRAS)
		if olhando_para_tras != pressionado:
			_definir_olhar_para_tras(pressionado)

	_processar_instabilidade_lanterna(delta)
	_atualizar_particulas_lanterna()
	_atualizar_reticula()


func _atualizar_reticula() -> void:
	if reticula == null or raycast == null:
		return

	var novo_focado: Interactable = null
	var interagivel := false

	if raycast.is_colliding():
		var col = raycast.get_collider()

		if col is Interactable and col.pode_interagir():
			novo_focado = col
			interagivel = true
		elif col and col.get_parent() is Interactable and (col.get_parent() as Interactable).pode_interagir():
			novo_focado = col.get_parent() as Interactable
			interagivel = true
		elif col and col.has_method("interagir"):
			interagivel = true
		elif col and col.get_parent() and col.get_parent().has_method("interagir"):
			interagivel = true

	var novo_prompt := novo_focado.prompt_interacao if novo_focado != null else ""
	if _interagivel_focado != novo_focado or _prompt_interagivel_focado != novo_prompt:
		_interagivel_focado = novo_focado
		_prompt_interagivel_focado = novo_prompt
		interagivel_focado_alterado.emit(_interagivel_focado)

	var estado_reticula := 1 if interagivel else 0
	if estado_reticula != _reticula_interagivel_cache:
		_reticula_interagivel_cache = estado_reticula
		reticula.color = Color.GREEN if interagivel else Color.WHITE


func _physics_process(delta: float) -> void:
	if debug_voo_ativo:
		_processar_movimento_voo_debug(delta)
		return

	if not is_on_floor():
		velocity.y -= gravidade * delta

	if controle_travado:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_timer_som_movimento = 0.0
		return

	if _deve_manter_cursor_livre():
		velocity.x = move_toward(velocity.x, 0, velocidade_andar)
		velocity.z = move_toward(velocity.z, 0, velocidade_andar)
		move_and_slide()
		_timer_som_movimento = 0.0
		return

	if esta_em_interacao_sequencia():
		velocity.x = move_toward(velocity.x, 0, velocidade_andar)
		velocity.z = move_toward(velocity.z, 0, velocidade_andar)
		move_and_slide()
		return

	if esta_escondido():
		velocity.x = move_toward(velocity.x, 0, velocidade_andar)
		velocity.z = move_toward(velocity.z, 0, velocidade_andar)
		move_and_slide()
		return

	# Rotação suave da câmera pelo Analógico Direito do controle
	var look_vec := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	aplicar_olhar_controle(look_vec, delta)

	if esta_olhando_janela():
		velocity.x = move_toward(velocity.x, 0, velocidade_andar)
		velocity.z = move_toward(velocity.z, 0, velocidade_andar)
		move_and_slide()
		return

	# Pulo (suporta a ação "jump" e fallback para "ui_accept")
	var quer_pular := Input.is_action_just_pressed("jump") if InputMap.has_action("jump") else Input.is_action_just_pressed("ui_accept")
	if quer_pular and is_on_floor():
		velocity.y = forca_pulo

	var esta_correndo := Input.is_action_pressed("run")
	var vel_base := velocidade_correr if esta_correndo else velocidade_andar
	var mult_dbg := debug_multiplicador_velocidade if _pode_usar_debug_livre() else 1.0
	var vel_atual := vel_base * mult_dbg

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var mag_mov := clampf(input_dir.length(), 0.0, 1.0)
	var direcao := transform.basis * Vector3(input_dir.x, 0, input_dir.y)

	if direcao.length_squared() > 0.0001 and mag_mov > 0.0:
		var dir_norm := direcao.normalized()
		velocity.x = dir_norm.x * vel_atual * mag_mov
		velocity.z = dir_norm.z * vel_atual * mag_mov
	else:
		velocity.x = move_toward(velocity.x, 0, vel_atual)
		velocity.z = move_toward(velocity.z, 0, vel_atual)

	move_and_slide()

	if is_on_floor() and Vector2(velocity.x, velocity.z).length() > 0.4:
		_timer_som_movimento += delta
		if _timer_som_movimento >= 0.45:
			_timer_som_movimento = 0.0
			if is_inside_tree():
				var em_madeira := false
				if get_tree() != null:
					var casa_ctrl: Node = get_tree().get_first_node_in_group("casa_controlador")
					if casa_ctrl != null and casa_ctrl.has_method("contem_ponto_interno"):
						em_madeira = bool(casa_ctrl.contem_ponto_interno(global_position))
				var id_passo: StringName = &"passo_madeira" if em_madeira else &"passo_terra"
				var vol_passo: float = -7.0 if esta_correndo else -12.0
				BancoAudioDelusio.tocar_2d(self, id_passo, vol_passo, 0.09)
			if esta_correndo:
				emitir_som(18.0, "corrida")
			else:
				emitir_som(6.5, "passos")
	else:
		_timer_som_movimento = 0.0

	if balanco_ativo and camera:
		_processar_balanco_camera(delta, input_dir, esta_correndo)


func _processar_balanco_camera(delta: float, input_dir: Vector2, esta_correndo: bool) -> void:
	var movendo := input_dir.length() > 0.0 and is_on_floor()

	if movendo:
		var freq := frequencia_correr if esta_correndo else frequencia_andar
		tempo_balanco += delta * freq * (velocity.length() / velocidade_andar)

		var bob_y := sin(tempo_balanco * 2.0) * amplitude_vertical
		var bob_x := cos(tempo_balanco) * amplitude_horizontal

		camera.transform.origin = posicao_original_camera + Vector3(bob_x, bob_y, 0)
		_camera_em_repouso = false
	else:
		tempo_balanco = 0.0
		if not _camera_em_repouso:
			if camera.transform.origin.distance_squared_to(posicao_original_camera) <= 0.000001:
				camera.transform.origin = posicao_original_camera
				_camera_em_repouso = true
			else:
				camera.transform.origin = camera.transform.origin.lerp(posicao_original_camera, delta * 8.0)


func _pode_usar_debug_livre() -> bool:
	return GameManager.instance != null and GameManager.instance.has_method("esta_em_modo_debug") and GameManager.instance.esta_em_modo_debug()


func definir_debug_voo(ativo: bool, com_noclip: bool = false) -> void:
	if not _pode_usar_debug_livre():
		debug_voo_ativo = false
		debug_noclip_ativo = false
		_aplicar_estado_colisao_debug()
		return
	debug_voo_ativo = ativo
	if not ativo:
		debug_noclip_ativo = false
	elif com_noclip:
		debug_noclip_ativo = true
	velocity = Vector3.ZERO
	_aplicar_estado_colisao_debug()
	debug_voo_alterado.emit(debug_voo_ativo, debug_noclip_ativo)


func definir_debug_noclip(ativo: bool) -> void:
	if not _pode_usar_debug_livre():
		debug_noclip_ativo = false
		_aplicar_estado_colisao_debug()
		return
	debug_noclip_ativo = ativo
	if ativo and not debug_voo_ativo:
		debug_voo_ativo = true
	_aplicar_estado_colisao_debug()
	debug_voo_alterado.emit(debug_voo_ativo, debug_noclip_ativo)


func _aplicar_estado_colisao_debug() -> void:
	if _colisao_corpo != null and is_instance_valid(_colisao_corpo):
		_colisao_corpo.disabled = debug_voo_ativo and debug_noclip_ativo


func definir_debug_velocidade(multiplicador: float) -> void:
	debug_multiplicador_velocidade = clampf(multiplicador, 0.5, 10.0)


func teleportar_debug(posicao_global: Vector3) -> void:
	velocity = Vector3.ZERO
	if esta_olhando_janela():
		sair_vigilia_janela()
	if esta_escondido():
		if esconderijo_atual != null and esconderijo_atual.has_method("sair"):
			esconderijo_atual.sair(self)
		else:
			sair_esconderijo()
	global_position = posicao_global


func debug_equipar_todas_ferramentas_e_itens() -> void:
	definir_lanterna_desbloqueada(true, false)
	var slot_anterior := _indice_slot_selecionado
	equipar_foice()
	equipar_machado()
	if not possui_item(&"silver_tape", 5):
		adicionar_item(&"silver_tape", 5)
	if not possui_item(&"tabuas_cerca", 5):
		adicionar_item(&"tabuas_cerca", 5)
	selecionar_slot(slot_anterior)
	if GameManager.instance != null:
		GameManager.instance.jogador_com_lenha = true
		GameManager.instance.status_temporario.emit("Ferramentas e itens adicionados ao inventário (Debug).")


func _processar_movimento_voo_debug(delta: float) -> void:
	if controle_travado or _deve_manter_cursor_livre() or esta_em_interacao_sequencia() or esta_escondido() or esta_olhando_janela():
		velocity = Vector3.ZERO
		return

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_ref: Basis = camera.global_transform.basis if (camera != null and camera.is_inside_tree()) else transform.basis
	var frente := -basis_ref.z
	var direita := basis_ref.x
	var direcao := (direita * input_dir.x) + (frente * (-input_dir.y))

	if Input.is_action_pressed("jump") or Input.is_key_pressed(KEY_SPACE):
		direcao.y += 1.0
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C):
		direcao.y -= 1.0

	var vel_voo := velocidade_correr * 2.2 * clampf(debug_multiplicador_velocidade, 0.5, 10.0)
	if Input.is_action_pressed("run"):
		vel_voo *= 2.0

	if direcao.length_squared() > 0.001:
		velocity = direcao.normalized() * vel_voo
	else:
		velocity = velocity.move_toward(Vector3.ZERO, vel_voo * 6.0 * delta)

	if debug_noclip_ativo:
		global_position += velocity * delta
	else:
		move_and_slide()

	if camera != null:
		camera.transform.origin = camera.transform.origin.lerp(posicao_original_camera, delta * 10.0)
