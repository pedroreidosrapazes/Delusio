class_name TelaApresentacaoPrevia
extends Control

## Apresentação prévia discreta e atmosférica exibida antes do Dia 1 no Modo História.
## Prepara o tom psicológico de isolamento e rotina sem revelar o plot twist.

signal apresentacao_concluida

const GRUPO_MODAL_CURSOR := "modal_cursor_ui"
const GRUPO_MODAL_PAUSA := "modal_pausa_jogo"
const CAMINHO_AUDIO_VENTO := "res://assets/audio/sfx/sfx_vento_ambiente.mp3"

const COR_FUNDO := Color(0.025, 0.025, 0.03, 1.0)
const COR_TEXTO := Color(0.85, 0.82, 0.77, 1.0)
const COR_DICA := Color(0.85, 0.82, 0.77, 0.68)

const DURACAO_FADE_IN: float = 1.2
const ATRASO_DICA_CONTINUAR: float = 2.0
const DURACAO_TOTAL_AUTO: float = 8.5
const DURACAO_FADE_OUT: float = 1.2
const ATRASO_MINIMO_AVANCO_MANUAL: float = 0.35

const TEXTO_PROLOGO := (
	"Quando o silêncio dura semanas, o mundo ao redor encolhe até caber dentro de uma única cerca.\n"
	+ "De dia, a terra exige trabalho, rotina e mãos ocupadas.\n"
	+ "De noite, o escuro não traz visitantes de fora — ele apenas devolve ecos do que ficou trancado lá dentro.\n"
	+ "Ouça o rádio. Siga os horários. Nem toda sombra pertence a um estranho."
)

var _fundo: ColorRect = null
var _conteiner_texto: MarginContainer = null
var _label_texto: Label = null
var _label_continuar: Label = null
var _audio_ambiente: AudioStreamPlayer = null

var _ativa: bool = false
var _encerrando: bool = false
var _tempo_decorrido: float = 0.0
var _tempo_fade_out: float = 0.0
var _dica_exibida: bool = false
var _pausou_arvore_por_prologo: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GRUPO_MODAL_CURSOR)
	add_to_group(GRUPO_MODAL_PAUSA)
	z_index = 120
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_construir_interface()


func _exit_tree() -> void:
	_parar_e_limpar_audio()


func _construir_interface() -> void:
	_fundo = ColorRect.new()
	_fundo.name = "FundoPrologo"
	_fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fundo.color = COR_FUNDO
	_fundo.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_fundo)

	_conteiner_texto = MarginContainer.new()
	_conteiner_texto.name = "MargemTextoPrologo"
	_conteiner_texto.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_conteiner_texto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_conteiner_texto.add_theme_constant_override("margin_left", 140)
	_conteiner_texto.add_theme_constant_override("margin_right", 140)
	_conteiner_texto.add_theme_constant_override("margin_top", 90)
	_conteiner_texto.add_theme_constant_override("margin_bottom", 110)
	_conteiner_texto.modulate.a = 0.0
	add_child(_conteiner_texto)

	var vbox := VBoxContainer.new()
	vbox.name = "VBoxPrologo"
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_conteiner_texto.add_child(vbox)

	_label_texto = Label.new()
	_label_texto.name = "LabelTextoPrologo"
	_label_texto.text = TEXTO_PROLOGO
	_label_texto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_texto.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label_texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label_texto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_texto.add_theme_font_size_override("font_size", 24)
	_label_texto.add_theme_constant_override("line_spacing", 14)
	_label_texto.add_theme_color_override("font_color", COR_TEXTO)
	_label_texto.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	_label_texto.add_theme_constant_override("shadow_offset_x", 1)
	_label_texto.add_theme_constant_override("shadow_offset_y", 1)
	vbox.add_child(_label_texto)

	_label_continuar = Label.new()
	_label_continuar.name = "LabelContinuarPrologo"
	_label_continuar.text = "[E] / [A] Continuar"
	_label_continuar.anchor_left = 1.0
	_label_continuar.anchor_right = 1.0
	_label_continuar.anchor_top = 1.0
	_label_continuar.anchor_bottom = 1.0
	_label_continuar.offset_left = -300.0
	_label_continuar.offset_right = -42.0
	_label_continuar.offset_top = -60.0
	_label_continuar.offset_bottom = -28.0
	_label_continuar.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label_continuar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label_continuar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_continuar.add_theme_font_size_override("font_size", 15)
	_label_continuar.add_theme_color_override("font_color", COR_DICA)
	_label_continuar.modulate.a = 0.0
	add_child(_label_continuar)

	_audio_ambiente = AudioStreamPlayer.new()
	_audio_ambiente.name = "AudioAmbientePrologo"
	_audio_ambiente.bus = BancoAudioDelusio.resolver_bus(&"SFX")
	_audio_ambiente.volume_db = -38.0
	add_child(_audio_ambiente)


func esta_ativa() -> bool:
	return _ativa and visible


func abrir() -> void:
	_ativa = true
	_encerrando = false
	_tempo_decorrido = 0.0
	_tempo_fade_out = 0.0
	_dica_exibida = false
	visible = true
	modulate.a = 1.0

	if _fundo != null:
		_fundo.modulate.a = 1.0
	if _conteiner_texto != null:
		_conteiner_texto.modulate.a = 0.0
	if _label_continuar != null:
		_label_continuar.modulate.a = 0.0

	var tree := get_tree()
	if tree != null:
		_pausou_arvore_por_prologo = not tree.paused
		tree.paused = true

	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_iniciar_audio_ambiente()


func fechar() -> void:
	_finalizar_apresentacao(false)


func avancar_manualmente() -> void:
	if not _ativa or _encerrando:
		return
	_iniciar_fade_out()


func _process(delta: float) -> void:
	if not _ativa or not visible:
		return

	if _encerrando:
		_tempo_fade_out += delta
		var t_out := clampf(_tempo_fade_out / DURACAO_FADE_OUT, 0.0, 1.0)
		var alpha_restante := 1.0 - t_out
		if _conteiner_texto != null:
			_conteiner_texto.modulate.a = minf(_conteiner_texto.modulate.a, alpha_restante)
		if _label_continuar != null:
			_label_continuar.modulate.a = minf(_label_continuar.modulate.a, alpha_restante)
		if _fundo != null:
			_fundo.modulate.a = alpha_restante
		if _audio_ambiente != null and _audio_ambiente.playing:
			_audio_ambiente.volume_db = lerpf(-18.0, -44.0, t_out)
		if _tempo_fade_out >= DURACAO_FADE_OUT:
			_finalizar_apresentacao(true)
		return

	_tempo_decorrido += delta

	var alpha_in := clampf(_tempo_decorrido / DURACAO_FADE_IN, 0.0, 1.0)
	if _conteiner_texto != null:
		_conteiner_texto.modulate.a = alpha_in
	if _audio_ambiente != null and _audio_ambiente.playing:
		_audio_ambiente.volume_db = lerpf(-34.0, -18.0, alpha_in)

	if _tempo_decorrido >= ATRASO_DICA_CONTINUAR:
		_dica_exibida = true
		var alpha_dica := clampf((_tempo_decorrido - ATRASO_DICA_CONTINUAR) / 0.55, 0.0, 1.0)
		if _label_continuar != null:
			_label_continuar.modulate.a = alpha_dica

	if _tempo_decorrido >= DURACAO_TOTAL_AUTO:
		_iniciar_fade_out()


func _input(event: InputEvent) -> void:
	if not _ativa or not visible or _encerrando:
		return
	if _tempo_decorrido < ATRASO_MINIMO_AVANCO_MANUAL:
		return

	if _evento_avanco_pressionado(event):
		var vp := get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		_iniciar_fade_out()


func _evento_avanco_pressionado(event: InputEvent) -> bool:
	if event is InputEventKey:
		var ev_key := event as InputEventKey
		if ev_key.echo or not ev_key.pressed:
			return false
		if ev_key.keycode in [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			return true
	elif event is InputEventJoypadButton:
		var ev_joy := event as InputEventJoypadButton
		if ev_joy.pressed and ev_joy.button_index == JOY_BUTTON_A:
			return true
	if InputMap.has_action("interact") and event.is_action_pressed("interact"):
		return true
	if InputMap.has_action("ui_accept") and event.is_action_pressed("ui_accept"):
		return true
	return false


func _iniciar_fade_out() -> void:
	if _encerrando:
		return
	_encerrando = true
	_tempo_fade_out = 0.0


func _finalizar_apresentacao(emitir_sinal: bool) -> void:
	_ativa = false
	_encerrando = false
	visible = false
	_parar_e_limpar_audio()

	var tree := get_tree()
	if tree != null and _pausou_arvore_por_prologo:
		if not _outro_modal_pausa_aberto(tree):
			tree.paused = false
	_pausou_arvore_por_prologo = false

	if emitir_sinal:
		apresentacao_concluida.emit()


func _outro_modal_pausa_aberto(tree: SceneTree) -> bool:
	for node in tree.get_nodes_in_group(GRUPO_MODAL_PAUSA):
		if node != self and node is CanvasItem and (node as CanvasItem).visible and not node.is_queued_for_deletion():
			return true
	for node in tree.get_nodes_in_group("menu_pausa_ui"):
		if node != self and node is CanvasItem and (node as CanvasItem).visible and not node.is_queued_for_deletion():
			return true
	return false


func _iniciar_audio_ambiente() -> void:
	if _audio_ambiente == null:
		return
	var stream: AudioStream = null
	if ResourceLoader.exists(CAMINHO_AUDIO_VENTO):
		stream = load(CAMINHO_AUDIO_VENTO) as AudioStream
	if stream == null:
		stream = BancoAudioDelusio.obter_sfx(&"radio_estatica")
	if stream == null:
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	_audio_ambiente.stream = stream
	_audio_ambiente.volume_db = -34.0
	_audio_ambiente.play()


func _parar_e_limpar_audio() -> void:
	if _audio_ambiente == null:
		return
	if _audio_ambiente.playing:
		_audio_ambiente.stop()
	_audio_ambiente.stream = null
