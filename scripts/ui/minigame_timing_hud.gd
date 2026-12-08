class_name MinigameTimingHUD
extends Control

## Micro-minigame reutilizável de timing ("Sweet Spot") estilo PS1/Retrô.
## Posiciona-se logo abaixo da retícula sem pausar o mundo.

signal timing_iniciado(titulo: String)
signal timing_tentativa(acertou: bool)
signal timing_finalizado(sucesso: bool)

const LARGURA_BARRA: float = 220.0
const ALTURA_BARRA: float = 14.0
const LARGURA_ALVO: float = 45.0
const LARGURA_CURSOR: float = 4.0
const ALTURA_CURSOR: float = 20.0
const DURACAO_TRAVESSIA: float = 1.1
const DISTANCIA_MAXIMA_METROS: float = 3.0

var _ativo: bool = false
var _callback: Callable = Callable()
var _alvo_3d: Node3D = null
var _ponto_ancora: Vector3 = Vector3.ZERO
var _player: Node3D = null
var _frame_inicio: int = -1

var _cursor_x: float = 0.0
var _direcao: float = 1.0
var _alvo_x: float = 87.5
var _titulo_atual: String = ""
var _usando_controle: bool = false
var _feedback_erro_restante: float = 0.0

var _label_titulo: Label
var _barra_container: Control
var _fundo_barra: ColorRect
var _borda_barra: ReferenceRect
var _zona_alvo: ColorRect
var _borda_alvo: ReferenceRect
var _cursor: ColorRect
var _label_dica: Label


func _init() -> void:
	name = "MinigameTimingHUD"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER)
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -130.0
	offset_right = 130.0
	offset_top = 28.0
	offset_bottom = 104.0
	custom_minimum_size = Vector2(260.0, 76.0)


func _ready() -> void:
	add_to_group("minigame_timing_hud")
	_construir_ui()


func _construir_ui() -> void:
	if _barra_container != null:
		return

	_label_titulo = Label.new()
	_label_titulo.name = "LabelTituloTiming"
	_label_titulo.position = Vector2(0.0, 0.0)
	_label_titulo.size = Vector2(260.0, 18.0)
	_label_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_titulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_titulo.add_theme_font_size_override("font_size", 12)
	_label_titulo.add_theme_color_override("font_color", Color(0.92, 0.90, 0.84, 0.95))
	_label_titulo.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	_label_titulo.add_theme_constant_override("shadow_offset_x", 1)
	_label_titulo.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_label_titulo)

	_barra_container = Control.new()
	_barra_container.name = "BarraContainer"
	_barra_container.position = Vector2(20.0, 22.0)
	_barra_container.size = Vector2(LARGURA_BARRA, ALTURA_BARRA)
	_barra_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_barra_container)

	_fundo_barra = ColorRect.new()
	_fundo_barra.name = "FundoBarra"
	_fundo_barra.position = Vector2.ZERO
	_fundo_barra.size = Vector2(LARGURA_BARRA, ALTURA_BARRA)
	_fundo_barra.color = Color(0.05, 0.05, 0.06, 0.92)
	_fundo_barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barra_container.add_child(_fundo_barra)

	_zona_alvo = ColorRect.new()
	_zona_alvo.name = "ZonaAlvo"
	_zona_alvo.position = Vector2(_alvo_x, 1.0)
	_zona_alvo.size = Vector2(LARGURA_ALVO, ALTURA_BARRA - 2.0)
	_zona_alvo.color = Color(0.68, 0.72, 0.36, 0.88)
	_zona_alvo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barra_container.add_child(_zona_alvo)

	_borda_alvo = ReferenceRect.new()
	_borda_alvo.name = "BordaAlvo"
	_borda_alvo.position = _zona_alvo.position
	_borda_alvo.size = _zona_alvo.size
	_borda_alvo.border_color = Color(0.95, 0.92, 0.68, 0.85)
	_borda_alvo.border_width = 1.0
	_borda_alvo.editor_only = false
	_borda_alvo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barra_container.add_child(_borda_alvo)

	_borda_barra = ReferenceRect.new()
	_borda_barra.name = "BordaBarra"
	_borda_barra.position = Vector2.ZERO
	_borda_barra.size = Vector2(LARGURA_BARRA, ALTURA_BARRA)
	_borda_barra.border_color = Color(0.48, 0.46, 0.42, 0.95)
	_borda_barra.border_width = 1.0
	_borda_barra.editor_only = false
	_borda_barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barra_container.add_child(_borda_barra)

	_cursor = ColorRect.new()
	_cursor.name = "CursorTiming"
	_cursor.position = Vector2(0.0, -3.0)
	_cursor.size = Vector2(LARGURA_CURSOR, ALTURA_CURSOR)
	_cursor.color = Color("#F2EFE9")
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barra_container.add_child(_cursor)

	_label_dica = Label.new()
	_label_dica.name = "LabelDicaTiming"
	_label_dica.position = Vector2(-20.0, 44.0)
	_label_dica.size = Vector2(300.0, 20.0)
	_label_dica.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_dica.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_dica.add_theme_font_size_override("font_size", 11)
	_label_dica.add_theme_color_override("font_color", Color(0.80, 0.78, 0.74, 0.92))
	_label_dica.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	_label_dica.add_theme_constant_override("shadow_offset_x", 1)
	_label_dica.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_label_dica)


func definir_usando_controle(usando: bool) -> void:
	_usando_controle = usando
	if _ativo and _feedback_erro_restante <= 0.0:
		_atualizar_texto_dica()


func esta_ativo() -> bool:
	return _ativo


func obter_intervalo_alvo() -> Vector2:
	return Vector2(_alvo_x, _alvo_x + LARGURA_ALVO)


func obter_centro_cursor_x() -> float:
	return _cursor_x + (LARGURA_CURSOR * 0.5)


func definir_cursor_x_para_teste(x_centro: float) -> void:
	_cursor_x = clampf(x_centro - (LARGURA_CURSOR * 0.5), 0.0, LARGURA_BARRA - LARGURA_CURSOR)
	if _cursor != null:
		_cursor.position.x = _cursor_x


func iniciar_timing(
	callback: Callable,
	alvo_3d: Node3D = null,
	titulo: String = "",
	ponto_ancora: Vector3 = Vector3.INF
) -> void:
	_construir_ui()

	_callback = callback
	_alvo_3d = alvo_3d
	_titulo_atual = titulo
	_player = get_tree().get_first_node_in_group("player") as Node3D if get_tree() != null else null
	_frame_inicio = int(Engine.get_process_frames())

	if ponto_ancora != Vector3.INF:
		_ponto_ancora = ponto_ancora
	elif _player != null and _player.get("raycast") != null and _alvo_3d != null:
		var rc := _player.get("raycast") as RayCast3D
		if rc != null and rc.is_colliding():
			var col := rc.get_collider()
			if col == _alvo_3d or (col is Node and (col as Node).get_parent() == _alvo_3d):
				_ponto_ancora = rc.get_collision_point()
			else:
				_ponto_ancora = _alvo_3d.global_position
		else:
			_ponto_ancora = _alvo_3d.global_position
	elif _alvo_3d != null:
		_ponto_ancora = _alvo_3d.global_position
	else:
		_ponto_ancora = Vector3.ZERO

	# Randomiza sutilmente a zona alvo sem colar nas bordas extremas
	var margem := 24.0
	var max_x := maxf(margem, LARGURA_BARRA - LARGURA_ALVO - margem)
	_alvo_x = randf_range(margem, max_x)
	_cursor_x = 0.0
	_direcao = 1.0
	_feedback_erro_restante = 0.0

	_zona_alvo.position.x = _alvo_x
	_borda_alvo.position.x = _alvo_x
	_zona_alvo.color = Color(0.68, 0.72, 0.36, 0.88)
	_borda_barra.border_color = Color(0.48, 0.46, 0.42, 0.95)
	_cursor.position.x = _cursor_x

	_label_titulo.text = _titulo_atual
	_label_titulo.visible = not _titulo_atual.is_empty()
	_atualizar_texto_dica()

	_ativo = true
	visible = true
	timing_iniciado.emit(_titulo_atual)


func cancelar_timing() -> void:
	if not _ativo:
		return
	_encerrar(false)


func _encerrar(sucesso: bool) -> void:
	_ativo = false
	_callback = Callable()
	_alvo_3d = null
	_feedback_erro_restante = 0.0
	visible = false
	timing_finalizado.emit(sucesso)


func _atualizar_texto_dica() -> void:
	if _label_dica == null:
		return
	_label_dica.add_theme_color_override("font_color", Color(0.80, 0.78, 0.74, 0.92))
	if _usando_controle:
		_label_dica.text = "[A] / [RT] Acertar  •  [B] Cancelar"
	else:
		_label_dica.text = "[E] / [Clique] Acertar  •  [Esc] Cancelar"


func _process(delta: float) -> void:
	if not _ativo:
		return

	if GameManager.instance != null and (GameManager.instance.jogo_encerrado or GameManager.instance.em_pesadelo):
		cancelar_timing()
		return

	if get_tree() != null and get_tree().paused:
		cancelar_timing()
		return

	if _alvo_3d != null:
		if not is_instance_valid(_alvo_3d) or not _alvo_3d.is_inside_tree():
			cancelar_timing()
			return
		if _alvo_3d.has_method("pode_interagir") and not _alvo_3d.pode_interagir():
			cancelar_timing()
			return
		if _player != null and is_instance_valid(_player):
			if _player.global_position.distance_to(_ponto_ancora) > DISTANCIA_MAXIMA_METROS:
				cancelar_timing()
				return

	var max_cursor := LARGURA_BARRA - LARGURA_CURSOR
	var velocidade := max_cursor / DURACAO_TRAVESSIA
	_cursor_x += _direcao * velocidade * delta
	if _cursor_x >= max_cursor:
		_cursor_x = max_cursor
		_direcao = -1.0
	elif _cursor_x <= 0.0:
		_cursor_x = 0.0
		_direcao = 1.0
	_cursor.position.x = _cursor_x

	if _feedback_erro_restante > 0.0:
		_feedback_erro_restante = maxf(0.0, _feedback_erro_restante - delta)
		if _feedback_erro_restante <= 0.0:
			_borda_barra.border_color = Color(0.48, 0.46, 0.42, 0.95)
			_atualizar_texto_dica()


func _input(event: InputEvent) -> void:
	if not _ativo:
		return
	if int(Engine.get_process_frames()) == _frame_inicio:
		return
	if event is InputEventKey and event.echo:
		return

	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE):
		cancelar_timing()
		get_viewport().set_input_as_handled()
		return

	var clicou_esq: bool = event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	var acionou_primario: bool = InputMap.has_action(&"primary_action") and event.is_action_pressed(&"primary_action")
	var acionou_interagir: bool = event.is_action_pressed("interact")

	if acionou_interagir or acionou_primario or clicou_esq:
		get_viewport().set_input_as_handled()
		avaliar_tentativa()


func avaliar_tentativa() -> bool:
	if not _ativo:
		return false

	var centro_cursor := obter_centro_cursor_x()
	var acertou := centro_cursor >= _alvo_x and centro_cursor <= (_alvo_x + LARGURA_ALVO)

	if acertou:
		if is_inside_tree():
			BancoAudioDelusio.tocar_2d(self, &"timing_acerto", -2.0, 0.05)
		if _player != null and is_instance_valid(_player) and _player.has_method("animar_uso_ferramenta"):
			_player.animar_uso_ferramenta(true)
		var cb := _callback
		_encerrar(true)
		timing_tentativa.emit(true)
		if cb.is_valid():
			cb.call()
		return true

	# Errou fora da zona alvo: feedback rápido e tenta novamente na hora
	if is_inside_tree():
		BancoAudioDelusio.tocar_2d(self, &"timing_erro", -3.0, 0.06)
	if _player != null and is_instance_valid(_player) and _player.has_method("animar_uso_ferramenta"):
		_player.animar_uso_ferramenta(false)

	_feedback_erro_restante = 0.85
	_borda_barra.border_color = Color(0.85, 0.25, 0.20, 0.95)
	_label_dica.text = "Quase... escorregou!"
	_label_dica.add_theme_color_override("font_color", Color(0.95, 0.62, 0.36, 0.98))
	timing_tentativa.emit(false)
	return false
