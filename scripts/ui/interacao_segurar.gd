class_name InteracaoSegurar
extends Control

## Indicador circular ao redor da retícula para interações contínuas ("Segure [E]").
## Controla zoom gradual da câmera (-3° FOV), balanço rítmico da mão e reset suave ao soltar.

signal segurar_iniciado(rotulo: String)
signal segurar_progresso(progresso: float)
signal segurar_concluido()
signal segurar_cancelado()

const RAIO_ANEL: float = 19.0
const LARGURA_ANEL: float = 3.5
const DISTANCIA_MAXIMA_METROS: float = 3.2
const VELOCIDADE_RESET: float = 2.8
const INTERVALO_PULSO_SFX: float = 0.42

var _ativo: bool = false
var _alvo: Node3D = null
var _ponto_ancora: Vector3 = Vector3.ZERO
var _player: Node3D = null
var _duracao: float = 1.8
var _progresso: float = 0.0
var _rotulo: String = ""
var _usando_controle: bool = false

var _ao_concluir: Callable = Callable()
var _ao_progresso: Callable = Callable()
var _ao_cancelar: Callable = Callable()

var _timer_pulso_sfx: float = 0.0
var _simular_segurar: bool = false
var _usar_simulacao: bool = false

var _label_acao: Label


func _init() -> void:
	name = "InteracaoSegurar"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER)
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -130.0
	offset_right = 130.0
	offset_top = -60.0
	offset_bottom = 86.0
	custom_minimum_size = Vector2(260.0, 146.0)


func _ready() -> void:
	add_to_group("interacao_segurar_hud")
	_construir_ui()


func _construir_ui() -> void:
	if _label_acao != null:
		return
	_label_acao = Label.new()
	_label_acao.name = "LabelSegurarAcao"
	_label_acao.position = Vector2(0.0, 92.0)
	_label_acao.size = Vector2(260.0, 22.0)
	_label_acao.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_acao.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_acao.add_theme_font_size_override("font_size", 13)
	_label_acao.add_theme_color_override("font_color", Color(0.95, 0.92, 0.84, 0.96))
	_label_acao.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	_label_acao.add_theme_constant_override("shadow_offset_x", 1)
	_label_acao.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_label_acao)


func definir_usando_controle(usando: bool) -> void:
	_usando_controle = usando
	if _ativo:
		_atualizar_label()


func esta_ativo() -> bool:
	return _ativo


func obter_progresso() -> float:
	return _progresso


func definir_hold_simulado(ativo: bool) -> void:
	_usar_simulacao = true
	_simular_segurar = ativo


func iniciar_segurar(
	alvo: Node3D,
	duracao: float,
	ao_concluir: Callable,
	rotulo: String = "",
	ao_progresso: Callable = Callable(),
	ao_cancelar: Callable = Callable(),
	ponto_ancora: Vector3 = Vector3.INF
) -> void:
	_construir_ui()

	_alvo = alvo
	_duracao = clampf(duracao, 0.4, 5.0)
	_ao_concluir = ao_concluir
	_ao_progresso = ao_progresso
	_ao_cancelar = ao_cancelar
	_rotulo = rotulo
	_progresso = 0.01
	_timer_pulso_sfx = 0.0
	_player = get_tree().get_first_node_in_group("player") as Node3D if get_tree() != null else null

	if ponto_ancora != Vector3.INF:
		_ponto_ancora = ponto_ancora
	elif _player != null and _player.get("raycast") != null and _alvo != null:
		var rc := _player.get("raycast") as RayCast3D
		if rc != null and rc.is_colliding():
			var col := rc.get_collider()
			if col == _alvo or (col is Node and (col as Node).get_parent() == _alvo):
				_ponto_ancora = rc.get_collision_point()
			else:
				_ponto_ancora = _alvo.global_position
		else:
			_ponto_ancora = _alvo.global_position
	elif _alvo != null:
		_ponto_ancora = _alvo.global_position
	else:
		_ponto_ancora = Vector3.ZERO

	_ativo = true
	visible = true
	_atualizar_label()
	queue_redraw()
	segurar_iniciado.emit(_rotulo)


func cancelar_segurar() -> void:
	if not _ativo:
		return
	var cb_cancelar := _ao_cancelar
	_limpar_estado()
	if cb_cancelar.is_valid():
		cb_cancelar.call()
	segurar_cancelado.emit()


func _limpar_estado() -> void:
	_ativo = false
	_progresso = 0.0
	_timer_pulso_sfx = 0.0
	_usar_simulacao = false
	_simular_segurar = false
	_alvo = null
	_ao_concluir = Callable()
	_ao_progresso = Callable()
	_ao_cancelar = Callable()
	visible = false
	if _player != null and is_instance_valid(_player):
		_player.definir_zoom_interacao(0.0)
		_player.definir_esforco_segurar(false, 0.0)
	queue_redraw()


func _atualizar_label() -> void:
	if _label_acao == null:
		return
	var tecla := "[A]" if _usando_controle else "[E]"
	if _rotulo.is_empty():
		_label_acao.text = "Segure %s" % tecla
	else:
		_label_acao.text = "Segure %s  •  %s" % [tecla, _rotulo]


func _esta_segurando_input() -> bool:
	if _usar_simulacao:
		return _simular_segurar
	return Input.is_action_pressed("interact")


func _process(delta: float) -> void:
	if not _ativo:
		return

	if GameManager.instance != null and (GameManager.instance.jogo_encerrado or GameManager.instance.em_pesadelo):
		cancelar_segurar()
		return

	if get_tree() != null and get_tree().paused:
		cancelar_segurar()
		return

	if _alvo == null or not is_instance_valid(_alvo) or not _alvo.is_inside_tree():
		cancelar_segurar()
		return

	if _alvo.has_method("pode_interagir") and not _alvo.pode_interagir():
		cancelar_segurar()
		return

	if _player != null and is_instance_valid(_player):
		var travado := bool(_player.get("controle_travado"))
		var escondido := _player.has_method("esta_escondido") and bool(_player.esta_escondido())
		var janela := _player.has_method("esta_olhando_janela") and bool(_player.esta_olhando_janela())
		if travado or escondido or janela:
			cancelar_segurar()
			return
		if _player.global_position.distance_to(_ponto_ancora) > DISTANCIA_MAXIMA_METROS:
			cancelar_segurar()
			return

	if _esta_segurando_input():
		_progresso = minf(1.0, _progresso + (delta / _duracao))
		if _player != null and is_instance_valid(_player):
			_player.definir_zoom_interacao(_progresso)
			_player.definir_esforco_segurar(true, _progresso)

		_timer_pulso_sfx += delta
		if _timer_pulso_sfx >= INTERVALO_PULSO_SFX:
			_timer_pulso_sfx = 0.0
			if is_inside_tree():
				BancoAudioDelusio.tocar_2d(self, &"segurar_pulso", -11.0 + (_progresso * 4.5), 0.05)

		if _ao_progresso.is_valid():
			_ao_progresso.call(_progresso)
		segurar_progresso.emit(_progresso)
		queue_redraw()

		if _progresso >= 1.0:
			var cb_concluir := _ao_concluir
			var p_ref := _player
			_limpar_estado()
			if p_ref != null and is_instance_valid(p_ref) and p_ref.has_method("aplicar_camera_shake"):
				p_ref.aplicar_camera_shake(0.016, 0.10)
			segurar_concluido.emit()
			if cb_concluir.is_valid():
				cb_concluir.call()
	else:
		# Soltou antes de completar: reseta suavemente sem alterar o estado da tarefa
		_timer_pulso_sfx = 0.0
		_progresso = maxf(0.0, _progresso - (delta * VELOCIDADE_RESET))
		if _player != null and is_instance_valid(_player):
			_player.definir_zoom_interacao(_progresso)
			_player.definir_esforco_segurar(false, 0.0)
		if _ao_progresso.is_valid():
			_ao_progresso.call(_progresso)
		queue_redraw()
		if _progresso <= 0.0:
			cancelar_segurar()


func _draw() -> void:
	if not _ativo or _progresso <= 0.0:
		return
	var centro := Vector2(size.x * 0.5, 60.0)
	draw_arc(centro, RAIO_ANEL, 0.0, TAU, 36, Color(0.05, 0.05, 0.06, 0.78), LARGURA_ANEL + 1.5, false)
	draw_arc(centro, RAIO_ANEL + 2.5, 0.0, TAU, 36, Color(0.55, 0.53, 0.48, 0.60), 1.0, false)
	var ang_fim := -PI * 0.5 + (TAU * clampf(_progresso, 0.0, 1.0))
	var cor_progresso := Color(0.88, 0.85, 0.78, 0.95).lerp(Color(0.92, 0.72, 0.28, 1.0), _progresso)
	draw_arc(centro, RAIO_ANEL, -PI * 0.5, ang_fim, 40, cor_progresso, LARGURA_ANEL, false)
