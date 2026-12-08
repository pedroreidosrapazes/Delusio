class_name MainMenu
extends Control

## Menu Principal e Configurações para "Delusio" (Estética FNAF 1 x Survival Horror).
## Apresenta a Caveira de Delusio em palco 3D sombrio à direita, iluminação dual,
## pós-processamento comparável (Dithering leve vs CRT vs Híbrido via F8),
## comportamentos atmosféricos (espasmos, órbita one-shot, inatividade) e
## animação cinematográfica "Mergulho nas Órbitas" ao iniciar o jogo.

enum ModoFiltroMenu {
	DITHERING_LEVE = 0,
	CRT_ANALOGICO = 1,
	HIBRIDO = 2,
	DESLIGADO = 3
}

const NOMES_FILTRO: Dictionary = {
	ModoFiltroMenu.DITHERING_LEVE: "DITHERING LEVE",
	ModoFiltroMenu.CRT_ANALOGICO: "CRT ANALÓGICO",
	ModoFiltroMenu.HIBRIDO: "HÍBRIDO (DITHER + CRT)",
	ModoFiltroMenu.DESLIGADO: "DESLIGADO"
}

@export_group("Cenas")
@export_file("*.tscn") var cena_jogo: String = "res://scenes/levels/world.tscn"
@export_file("*.tscn") var cena_historia: String = "res://scenes/levels/world.tscn"
@export var modo_historia_disponivel: bool = true

@export_group("Áudio do Menu")
@export var sfx_iniciar_jogo: AudioStream = preload("res://assets/audio/sfx/menu_iniciar_historia.wav")

@export_group("Filtro Visual (Dithering vs CRT)")
@export var modo_filtro: ModoFiltroMenu = ModoFiltroMenu.DITHERING_LEVE:
	set(valor):
		modo_filtro = valor
		_aplicar_parametros_shader()
@export_range(0.0, 1.0, 0.02) var intensidade_dither: float = 0.28:
	set(valor):
		intensidade_dither = valor
		_aplicar_parametros_shader()
@export_range(8.0, 64.0, 1.0) var niveis_cor: float = 36.0:
	set(valor):
		niveis_cor = valor
		_aplicar_parametros_shader()
@export_range(0.0, 0.5, 0.01) var intensidade_scanlines: float = 0.12:
	set(valor):
		intensidade_scanlines = valor
		_aplicar_parametros_shader()
@export_range(0.0, 0.15, 0.002) var curvatura_crt: float = 0.032:
	set(valor):
		curvatura_crt = valor
		_aplicar_parametros_shader()
@export_range(0.0, 0.015, 0.0005) var aberracao_cromatica: float = 0.0022:
	set(valor):
		aberracao_cromatica = valor
		_aplicar_parametros_shader()
@export_range(0.0, 0.4, 0.005) var barra_estatica_forca: float = 0.055:
	set(valor):
		barra_estatica_forca = valor
		_aplicar_parametros_shader()
@export_range(0.0, 0.15, 0.005) var intensidade_grao: float = 0.030:
	set(valor):
		intensidade_grao = valor
		_aplicar_parametros_shader()
@export_range(0.0, 2.0, 0.02) var intensidade_vinheta: float = 1.18:
	set(valor):
		intensidade_vinheta = valor
		_aplicar_parametros_shader()

@export_group("Atmosfera 3D da Caveira")
@export var amplitude_respiracao_pos: float = 0.012
@export var amplitude_respiracao_rot: float = 0.006
@export var energia_base_lampada: float = 2.8
@export var energia_base_recorte: float = 2.1
@export var cor_luz_recorte: Color = Color(0.82, 0.08, 0.09, 1.0)
@export var intervalo_glitch_min: float = 4.0
@export var intervalo_glitch_max: float = 14.0
@export var tempo_inatividade_segundos: float = 25.0
@export var distancia_aproximacao_inatividade: float = 0.65

@onready var menu_principal: MarginContainer = $MenuPrincipal
@onready var menu_configuracoes: MarginContainer = $MenuConfiguracoes
@onready var coluna_esquerda: VBoxContainer = $MenuPrincipal/ColunaEsquerda

@onready var botao_modo_endless: Button = $MenuPrincipal/ColunaEsquerda/BotoesContainer/BotaoModoEndless
@onready var botao_modo_historia: Button = $MenuPrincipal/ColunaEsquerda/BotoesContainer/BotaoModoHistoria
@onready var botao_configuracoes: Button = $MenuPrincipal/ColunaEsquerda/BotoesContainer/BotaoConfiguracoes
@onready var botao_sair: Button = $MenuPrincipal/ColunaEsquerda/BotoesContainer/BotaoSair
@onready var label_descricao_modo: Label = get_node_or_null("MenuPrincipal/ColunaEsquerda/LabelDescricaoModo") as Label
@onready var label_recorde_endless: Label = get_node_or_null("MenuPrincipal/ColunaEsquerda/LabelRecordeEndless") as Label
@onready var titulo_label: TextureRect = get_node_or_null("MenuPrincipal/ColunaEsquerda/BlocoTitulo/Titulo") as TextureRect
@onready var titulo_eco: TextureRect = get_node_or_null("MenuPrincipal/ColunaEsquerda/BlocoTitulo/TituloEco") as TextureRect
@onready var camada_ponteiro_menu: Control = get_node_or_null("CamadaPonteiroMenu") as Control
@onready var ponteiro_seta: TextureRect = get_node_or_null("CamadaPonteiroMenu/PonteiroSeta") as TextureRect
@onready var sublinhado_botao: TextureRect = get_node_or_null("CamadaPonteiroMenu/SublinhadoBotao") as TextureRect

@onready var audio_slider: HSlider = $MenuConfiguracoes/PainelFundo/VBoxContainer/PainelConfig/SecaoAudio/AudioSlider
@onready var audio_label: Label = $MenuConfiguracoes/PainelFundo/VBoxContainer/PainelConfig/SecaoAudio/AudioLabel
@onready var tela_cheia_check_box: CheckBox = $MenuConfiguracoes/PainelFundo/VBoxContainer/PainelConfig/SecaoTela/TelaCheiaCheckBox
@onready var vsync_check_box: CheckBox = $MenuConfiguracoes/PainelFundo/VBoxContainer/PainelConfig/SecaoTela/VSyncCheckBox
@onready var brilho_slider: HSlider = $MenuConfiguracoes/PainelFundo/VBoxContainer/PainelConfig/SecaoBrilho/BrilhoSlider
@onready var brilho_label: Label = $MenuConfiguracoes/PainelFundo/VBoxContainer/PainelConfig/SecaoBrilho/BrilhoLabel
@onready var botao_voltar: Button = $MenuConfiguracoes/PainelFundo/VBoxContainer/BotaoVoltar

@onready var brilho_overlay: ColorRect = $BrilhoOverlay
@onready var corte_preto_overlay: ColorRect = get_node_or_null("CortePretoOverlay") as ColorRect
@onready var efeito_analogico_overlay: ColorRect = get_node_or_null("EfeitoAnalogicoOverlay") as ColorRect
@onready var indicador_filtro: Label = get_node_or_null("IndicadorFiltro") as Label
@onready var musica_menu: AudioStreamPlayer = get_node_or_null("MusicaMenu") as AudioStreamPlayer

@onready var pivot_caveira: Node3D = get_node_or_null("Cenario3DContainer/SubViewport/CenaTitulo3D/PivotCaveira") as Node3D
@onready var caveira_delusio: Node3D = get_node_or_null("Cenario3DContainer/SubViewport/CenaTitulo3D/PivotCaveira/CaveiraDelusio") as Node3D
@onready var olhos_orbitas: Node3D = get_node_or_null("Cenario3DContainer/SubViewport/CenaTitulo3D/PivotCaveira/OlhosOrbitas") as Node3D
@onready var luz_orbitas: OmniLight3D = get_node_or_null("Cenario3DContainer/SubViewport/CenaTitulo3D/PivotCaveira/OlhosOrbitas/LuzOrbitas") as OmniLight3D
@onready var camera_titulo: Camera3D = get_node_or_null("Cenario3DContainer/SubViewport/CenaTitulo3D/CameraTitulo") as Camera3D
@onready var luz_lampada: Light3D = get_node_or_null("Cenario3DContainer/SubViewport/CenaTitulo3D/LuzLampada") as Light3D
@onready var luz_recorte: Light3D = get_node_or_null("Cenario3DContainer/SubViewport/CenaTitulo3D/LuzRecorte") as Light3D
@onready var luz_glitch_carmesim: Light3D = get_node_or_null("Cenario3DContainer/SubViewport/CenaTitulo3D/LuzGlitchCarmesim") as Light3D
@onready var world_env_titulo: WorldEnvironment = get_node_or_null("Cenario3DContainer/SubViewport/CenaTitulo3D/WorldEnvironment") as WorldEnvironment

var caminho_config: String = ConfiguracoesUsuario.CAMINHO_PADRAO
var _tempo_menu: float = 0.0
var _pos_base_camera: Vector3 = Vector3.ZERO
var _rot_base_camera: Vector3 = Vector3.ZERO
var _fov_base_camera: float = 38.0
var _pos_base_caveira: Vector3 = Vector3(1.48, -0.06, 0.0)
var _rot_base_caveira: Vector3 = Vector3(0.04, -0.24, 0.0)

var _fator_oscilacao_luz: float = 1.0
var _pulso_hover_luz: float = 0.0
var _carregando_ui: bool = false
var _transicao_em_andamento: bool = false

# Estados de espasmo (FNAF 1 Twitch)
var _tempo_para_proximo_glitch: float = 6.5
var _tempo_glitch_restante: float = 0.0
var _rot_glitch_caveira: Vector3 = Vector3.ZERO
var _forca_glitch_shader: float = 0.0
var _forca_estatica_shader: float = 0.0

# Evento único nas órbitas ("Você Imaginou Isso?" — One-Shot)
var _evento_orbitas_disparado: bool = false
var _evento_orbitas_ativo: bool = false
var _tempo_para_orbitas: float = 15.0
var _tempo_orbitas_restante: float = 0.0

# Inatividade (aproximação silenciosa)
var _tempo_inativo: float = 0.0
var _inatividade_ativa: bool = false
var _progresso_aproximacao: float = 0.0
var _player_inatividade: AudioStreamPlayer = null
var _tween_indicador_filtro: Tween = null
var _tween_config_caveira: Tween = null
var _tween_ponteiro: Tween = null
var _tween_sublinhado: Tween = null
var _ponteiro_base_x: float = 54.0
var _botao_destacado_atual: Button = null
var _pos_base_eco: Vector2 = Vector2(3.0, 3.0)

const COR_BOTAO_INATIVO := Color("#78736C")
const COR_BOTAO_ATIVO := Color("#F5F0E6")
const COR_BOTAO_SAIR_ATIVO := Color("#C82828")
const DESLOCAMENTO_BOTAO_PX := 14.0
const LARGURAS_SUBLINHADO: Dictionary = {
	"BotaoModoHistoria": 235.0,
	"BotaoModoEndless": 180.0,
	"BotaoConfiguracoes": 215.0,
	"BotaoSair": 95.0
}


func _ready() -> void:
	Engine.time_scale = 1.0
	if get_tree() != null and get_tree().paused:
		get_tree().paused = false
	GameManager.garantir_mapeamento_controle_xbox()
	GameManager.definir_modo_jogo(GameManager.ModoJogo.HISTORIA)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if camera_titulo != null:
		_pos_base_camera = camera_titulo.position
		_rot_base_camera = camera_titulo.rotation
		_fov_base_camera = camera_titulo.fov
	if pivot_caveira != null:
		_pos_base_caveira = pivot_caveira.position
		_rot_base_caveira = pivot_caveira.rotation
	if luz_lampada != null:
		energia_base_lampada = luz_lampada.light_energy
	if luz_recorte != null:
		energia_base_recorte = luz_recorte.light_energy
		luz_recorte.light_color = cor_luz_recorte
	if luz_glitch_carmesim != null:
		luz_glitch_carmesim.light_energy = 0.0
	if olhos_orbitas != null:
		olhos_orbitas.visible = false
	if luz_orbitas != null:
		luz_orbitas.light_energy = 0.0
	if titulo_eco != null:
		_pos_base_eco = titulo_eco.position
	if label_descricao_modo != null:
		label_descricao_modo.visible = false

	_garantir_vertex_colors_caveira()
	_configurar_player_inatividade()
	_aplicar_parametros_shader()

	TemaSurvivalHorror.aplicar_tema_completo(menu_configuracoes)
	_configurar_botoes_menu_principal()
	if not modo_historia_disponivel and botao_modo_historia != null:
		botao_modo_historia.add_theme_color_override("font_color", TemaSurvivalHorror.COR_TEXTO_APAGADO)
	if modo_historia_disponivel and botao_modo_historia != null and botao_modo_historia.text.contains("EM BREVE"):
		botao_modo_historia.text = "MODO HISTÓRIA"

	_conectar_sinais()
	_inicializar_valores_ui()
	atualizar_recorde_endless()
	_mostrar_menu_principal(false)
	call_deferred("_sincronizar_estado_tela_cheia")

	_tempo_para_proximo_glitch = randf_range(intervalo_glitch_min, intervalo_glitch_max)
	_tempo_para_orbitas = randf_range(12.0, 20.0)

	if musica_menu != null and not musica_menu.finished.is_connected(_ao_terminar_musica_menu):
		musica_menu.finished.connect(_ao_terminar_musica_menu)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		_sincronizar_estado_tela_cheia()


func _exit_tree() -> void:
	if musica_menu != null:
		musica_menu.stop()
	if _player_inatividade != null and is_instance_valid(_player_inatividade):
		_player_inatividade.stop()
	BancoAudioDelusio.limpar_cache()


func _garantir_vertex_colors_caveira() -> void:
	if caveira_delusio == null:
		return
	for node in caveira_delusio.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surf_idx in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(surf_idx)
			if mat is StandardMaterial3D:
				(mat as StandardMaterial3D).vertex_color_use_as_albedo = true


func _configurar_player_inatividade() -> void:
	_player_inatividade = AudioStreamPlayer.new()
	_player_inatividade.bus = BancoAudioDelusio.resolver_bus(&"SFX")
	_player_inatividade.stream = BancoAudioDelusio.obter_sfx(&"batimento_cardiaco")
	_player_inatividade.volume_db = -36.0
	add_child(_player_inatividade)


func _ao_terminar_musica_menu() -> void:
	if musica_menu != null and not _transicao_em_andamento and is_inside_tree() and DisplayServer.get_name() != "headless":
		musica_menu.play()


func atualizar_recorde_endless(caminho_save: String = RegistroEndless.CAMINHO_PADRAO) -> void:
	if label_recorde_endless == null:
		return
	label_recorde_endless.visible = false
	var reg: Dictionary = RegistroEndless.carregar(caminho_save)
	var rec_dias: int = int(reg.get("recorde_dias", 0))
	var rec_tarefas: int = int(reg.get("recorde_tarefas", 0))
	if rec_dias > 0 or rec_tarefas > 0:
		label_recorde_endless.text = "DEBUG MODE: %d NOITE(S)  |  %d TAREFA(S)" % [rec_dias, rec_tarefas]
	else:
		label_recorde_endless.text = "DEBUG MODE: NENHUMA NOITE SOBREVIVIDA AINDA"


func _input(event: InputEvent) -> void:
	var tipo := GameManager.detectar_dispositivo_evento(event)
	if tipo != -1:
		GameManager.usando_controle_global = (tipo == 1)

	if _transicao_em_andamento:
		return

	if ConfiguracoesUsuario.evento_eh_atalho_tela_cheia(event):
		var novo_estado := not ConfiguracoesUsuario.esta_tela_cheia_ativa(caminho_config)
		ConfiguracoesUsuario.aplicar_modo_tela_cheia(novo_estado, get_tree(), true, caminho_config)
		_sincronizar_checkbox_tela_cheia(novo_estado)
		get_viewport().set_input_as_handled()
		return

	if menu_configuracoes != null and menu_configuracoes.visible and event.is_action_pressed("ui_cancel") and not event.is_echo():
		_on_botao_voltar_pressed()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey:
		var kev := event as InputEventKey
		if kev.pressed and not kev.echo and kev.keycode == KEY_F8:
			alternar_modo_filtro()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion or event is InputEventMouseButton or (event is InputEventKey and (event as InputEventKey).pressed) or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed) or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.3):
		_registrar_atividade_jogador()


func alternar_modo_filtro() -> void:
	var proximo: int = (int(modo_filtro) + 1) % 4
	modo_filtro = proximo as ModoFiltroMenu
	_mostrar_indicador_filtro()
	_tocar_sfx_curto(&"radio_clique", -18.0)


func _mostrar_indicador_filtro() -> void:
	if indicador_filtro == null:
		return
	var nome: String = str(NOMES_FILTRO.get(modo_filtro, "DESCONHECIDO"))
	indicador_filtro.text = "[FILTRO: %s]  (F8)" % nome
	indicador_filtro.visible = true
	indicador_filtro.modulate.a = 1.0

	if _tween_indicador_filtro != null and _tween_indicador_filtro.is_valid():
		_tween_indicador_filtro.kill()
	_tween_indicador_filtro = create_tween()
	_tween_indicador_filtro.tween_interval(1.4)
	_tween_indicador_filtro.tween_property(indicador_filtro, "modulate:a", 0.0, 0.5)
	_tween_indicador_filtro.tween_callback(func() -> void:
		if is_instance_valid(indicador_filtro):
			indicador_filtro.visible = false
	)


func _aplicar_parametros_shader() -> void:
	if not is_node_ready() or efeito_analogico_overlay == null:
		return
	var mat := efeito_analogico_overlay.material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("modo_filtro", int(modo_filtro))
	mat.set_shader_parameter("intensidade_dither", intensidade_dither)
	mat.set_shader_parameter("niveis_cor", niveis_cor)
	mat.set_shader_parameter("intensidade_scanlines", intensidade_scanlines)
	mat.set_shader_parameter("curvatura_crt", curvatura_crt)
	mat.set_shader_parameter("aberracao_cromatica", aberracao_cromatica)
	mat.set_shader_parameter("barra_estatica_forca", barra_estatica_forca)
	mat.set_shader_parameter("intensidade_grao", intensidade_grao)
	mat.set_shader_parameter("intensidade_vinheta", intensidade_vinheta)


func _atualizar_dinamica_shader() -> void:
	if efeito_analogico_overlay == null:
		return
	var mat := efeito_analogico_overlay.material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("pico_glitch", clampf(_forca_glitch_shader, 0.0, 1.0))
	mat.set_shader_parameter("pico_estatica", clampf(_forca_estatica_shader, 0.0, 1.0))


func _registrar_atividade_jogador() -> void:
	_tempo_inativo = 0.0
	if _inatividade_ativa:
		_encerrar_inatividade_com_corte()


func _encerrar_inatividade_com_corte() -> void:
	_inatividade_ativa = false
	_progresso_aproximacao = 0.0
	if _player_inatividade != null and _player_inatividade.playing:
		_player_inatividade.stop()
	if camera_titulo != null:
		camera_titulo.position = _pos_base_camera
	_forca_estatica_shader = maxf(_forca_estatica_shader, 0.55)
	_forca_glitch_shader = maxf(_forca_glitch_shader, 0.40)
	_tocar_sfx_curto(&"radio_estatica", -22.0)


func _process(delta: float) -> void:
	_tempo_menu += delta

	if _transicao_em_andamento:
		_atualizar_dinamica_shader()
		return

	var em_config: bool = menu_configuracoes != null and menu_configuracoes.visible

	# Decaimento rápido de glitch/estática
	if _tempo_glitch_restante > 0.0:
		_tempo_glitch_restante = maxf(0.0, _tempo_glitch_restante - delta)
		if _tempo_glitch_restante <= 0.0 and luz_glitch_carmesim != null:
			luz_glitch_carmesim.light_energy = 0.0
	else:
		_forca_glitch_shader = move_toward(_forca_glitch_shader, 0.0, delta * 6.5)
		_forca_estatica_shader = move_toward(_forca_estatica_shader, 0.0, delta * 5.0)
		if luz_glitch_carmesim != null and luz_glitch_carmesim.light_energy > 0.0:
			luz_glitch_carmesim.light_energy = move_toward(luz_glitch_carmesim.light_energy, 0.0, delta * 24.0)

	# Temporizador de espasmo FNAF 1
	if not em_config:
		_tempo_para_proximo_glitch -= delta
		if _tempo_para_proximo_glitch <= 0.0:
			_disparar_espasmo_caveira()
			_tempo_para_proximo_glitch = randf_range(intervalo_glitch_min, intervalo_glitch_max)

		# Evento único nas órbitas (One-Shot)
		if not _evento_orbitas_disparado and not _evento_orbitas_ativo:
			_tempo_para_orbitas -= delta
			if _tempo_para_orbitas <= 0.0:
				_iniciar_evento_orbitas_unico()
		elif _evento_orbitas_ativo:
			_tempo_orbitas_restante -= delta
			if luz_orbitas != null:
				luz_orbitas.light_energy = 0.32 + sin(_tempo_menu * 28.0) * 0.06
			if _tempo_orbitas_restante <= 0.0:
				_finalizar_evento_orbitas_unico()

		# Inatividade -> aproximação silenciosa
		_tempo_inativo += delta
		if _tempo_inativo >= tempo_inatividade_segundos:
			if not _inatividade_ativa:
				_inatividade_ativa = true
				if _player_inatividade != null and DisplayServer.get_name() != "headless":
					_player_inatividade.volume_db = -34.0
					_player_inatividade.play()
			_progresso_aproximacao = minf(1.0, _progresso_aproximacao + delta / 18.0)
			if _player_inatividade != null:
				_player_inatividade.volume_db = lerpf(-34.0, -18.0, _progresso_aproximacao)
				if not _player_inatividade.playing and DisplayServer.get_name() != "headless":
					_player_inatividade.play()
	else:
		# Em Configurações: garantir que órbitas e aproximação não fiquem ativas
		if _evento_orbitas_ativo:
			_finalizar_evento_orbitas_unico()
		if _inatividade_ativa:
			_encerrar_inatividade_com_corte()

	# Movimento de respiração + aproximação por inatividade na câmera
	if camera_titulo != null:
		var respiracao_y := sin(_tempo_menu * 0.72) * amplitude_respiracao_pos
		var balanco_x := sin(_tempo_menu * 0.43) * amplitude_respiracao_rot
		var balanco_y := cos(_tempo_menu * 0.35) * amplitude_respiracao_rot
		var offset_aprox := Vector3.ZERO
		if _inatividade_ativa and pivot_caveira != null:
			var dir_caveira := (pivot_caveira.position - _pos_base_camera).normalized()
			offset_aprox = dir_caveira * (distancia_aproximacao_inatividade * _progresso_aproximacao)
		camera_titulo.position = _pos_base_camera + offset_aprox + Vector3(0.0, respiracao_y, 0.0)
		camera_titulo.rotation = _rot_base_camera + Vector3(balanco_x, balanco_y, 0.0)

	# Rastreamento sutil e "quebrado" pelo mouse na caveira
	if pivot_caveira != null:
		if _tempo_glitch_restante > 0.0:
			pivot_caveira.rotation = _rot_glitch_caveira
		else:
			var alvo_rot := _rot_base_caveira
			if not em_config and DisplayServer.get_name() != "headless":
				var vp_size := get_viewport_rect().size
				if vp_size.x > 1.0 and vp_size.y > 1.0:
					var mouse_norm := (get_viewport().get_mouse_position() / vp_size) * 2.0 - Vector2.ONE
					alvo_rot.y += clampf(mouse_norm.x, -1.0, 1.0) * 0.14
					alvo_rot.x += clampf(mouse_norm.y, -1.0, 1.0) * 0.07
			pivot_caveira.rotation = pivot_caveira.rotation.lerp(alvo_rot, minf(1.0, delta * 2.1))

	# Oscilação de lâmpada velha + pulso sutil no hover
	_pulso_hover_luz = move_toward(_pulso_hover_luz, 0.0, delta * 3.5)
	if luz_lampada != null:
		var ruido_suave := sin(_tempo_menu * 5.7) * 0.04 + sin(_tempo_menu * 13.3) * 0.03
		if randf() < 0.022:
			_fator_oscilacao_luz = randf_range(0.58, 0.88)
		else:
			_fator_oscilacao_luz = move_toward(_fator_oscilacao_luz, 1.0 + ruido_suave - _pulso_hover_luz, delta * 6.5)
		luz_lampada.light_energy = maxf(0.2, energia_base_lampada * _fator_oscilacao_luz)

	if luz_recorte != null:
		luz_recorte.light_energy = energia_base_recorte * (0.95 + 0.05 * sin(_tempo_menu * 1.4))

	# Reação da logo à lâmpada 3D + Eco Fantasma sincronizado com espasmos
	if titulo_label != null:
		var lum_titulo: float = clampf(0.86 + _fator_oscilacao_luz * 0.14, 0.80, 1.05)
		titulo_label.modulate = Color(lum_titulo, lum_titulo, lum_titulo, 1.0)

	if titulo_eco != null:
		if _tempo_glitch_restante > 0.0:
			titulo_eco.position = _pos_base_eco + Vector2(randf_range(-14.0, 14.0), randf_range(-2.0, 2.0))
			titulo_eco.modulate.a = 0.32
		else:
			titulo_eco.position = _pos_base_eco + Vector2(sin(_tempo_menu * 0.85) * 1.4, cos(_tempo_menu * 0.65) * 0.8)
			titulo_eco.modulate.a = 0.14

	if ponteiro_seta != null and camada_ponteiro_menu != null and camada_ponteiro_menu.visible:
		ponteiro_seta.position.x = _ponteiro_base_x + sin(_tempo_menu * 3.0) * 1.8

	_atualizar_dinamica_shader()


func _disparar_espasmo_caveira() -> void:
	_tempo_glitch_restante = randf_range(0.045, 0.11)
	_forca_glitch_shader = randf_range(0.55, 0.95)
	_forca_estatica_shader = randf_range(0.28, 0.55)

	# 35% de chance de encarar direto a câmera; 65% de tombo/guinada brusca
	if randf() < 0.35:
		_rot_glitch_caveira = Vector3(0.0, 0.0, randf_range(-0.04, 0.04))
	else:
		_rot_glitch_caveira = _rot_base_caveira + Vector3(
			randf_range(-0.18, 0.16),
			randf_range(-0.28, 0.32),
			randf_range(-0.14, 0.14)
		)

	if luz_glitch_carmesim != null and randf() < 0.7:
		luz_glitch_carmesim.light_energy = randf_range(2.2, 4.0)

	var sfx_id: StringName = &"radio_estatica" if randf() < 0.5 else &"radio_clique"
	_tocar_sfx_curto(sfx_id, -22.0)


func _iniciar_evento_orbitas_unico() -> void:
	_evento_orbitas_disparado = true
	_evento_orbitas_ativo = true
	_tempo_orbitas_restante = randf_range(1.0, 1.5)
	if olhos_orbitas != null:
		olhos_orbitas.visible = true
	if luz_orbitas != null:
		luz_orbitas.light_energy = 0.35


func _finalizar_evento_orbitas_unico() -> void:
	_evento_orbitas_ativo = false
	_evento_orbitas_disparado = true
	if olhos_orbitas != null:
		olhos_orbitas.visible = false
	if luz_orbitas != null:
		luz_orbitas.light_energy = 0.0


func _tocar_sfx_curto(id: StringName, volume_db: float = -16.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	BancoAudioDelusio.tocar_2d(self, id, volume_db, 0.05)


func _atualizar_descricao_modo(texto: String, cor: Color) -> void:
	if label_descricao_modo == null:
		return
	label_descricao_modo.text = texto
	label_descricao_modo.add_theme_color_override("font_color", cor)
	label_descricao_modo.visible = false


func _configurar_botoes_menu_principal() -> void:
	var container := get_node_or_null("MenuPrincipal/ColunaEsquerda/BotoesContainer") as Container
	if container != null and not container.has_meta("delusio_sort_observado"):
		container.set_meta("delusio_sort_observado", true)
		container.sort_children.connect(func() -> void:
			for c in container.get_children():
				if c is Button:
					var btn := c as Button
					if not btn.is_hovered() and not btn.has_focus():
						btn.set_meta("delusio_base_x", btn.position.x)
		)

	for btn: Button in [botao_modo_historia, botao_modo_endless, botao_configuracoes, botao_sair]:
		if btn == null:
			continue
		var vazio := TemaSurvivalHorror.criar_stylebox_vazio(4.0, 6.0)
		btn.add_theme_stylebox_override("normal", vazio)
		btn.add_theme_stylebox_override("hover", vazio)
		btn.add_theme_stylebox_override("focus", vazio)
		btn.add_theme_stylebox_override("pressed", vazio)
		btn.add_theme_stylebox_override("hover_pressed", vazio)
		btn.add_theme_stylebox_override("disabled", vazio)

		var cor_destaque: Color = COR_BOTAO_SAIR_ATIVO if btn == botao_sair else COR_BOTAO_ATIVO
		btn.add_theme_color_override("font_color", COR_BOTAO_INATIVO)
		btn.add_theme_color_override("font_hover_color", cor_destaque)
		btn.add_theme_color_override("font_focus_color", cor_destaque)
		btn.add_theme_color_override("font_pressed_color", COR_BOTAO_SAIR_ATIVO)
		btn.add_theme_color_override("font_hover_pressed_color", cor_destaque)
		btn.add_theme_color_override("font_disabled_color", TemaSurvivalHorror.COR_TEXTO_APAGADO)
		btn.add_theme_color_override("font_outline_color", Color(0.55, 0.05, 0.06, 0.42))
		btn.add_theme_constant_override("outline_size", 1)

		btn.mouse_exited.connect(func() -> void: _atualizar_deslocamento_botao_menu(btn, btn.has_focus()))
		btn.focus_exited.connect(func() -> void: _atualizar_deslocamento_botao_menu(btn, btn.is_hovered()))
		if btn == botao_configuracoes or btn == botao_sair:
			btn.pressed.connect(func() -> void:
				if is_instance_valid(btn) and btn.is_inside_tree():
					BancoAudioDelusio.tocar_2d(btn, &"ui_click", -8.0, 0.03)
			)


func _atualizar_deslocamento_botao_menu(btn: Button, destacado: bool) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	if not btn.has_meta("delusio_base_x"):
		btn.set_meta("delusio_base_x", btn.position.x)
	var base_x: float = float(btn.get_meta("delusio_base_x", 0.0))
	var destino_x: float = base_x + (DESLOCAMENTO_BOTAO_PX if destacado else 0.0)

	if btn.has_meta("delusio_tween_hover"):
		var tw_ant = btn.get_meta("delusio_tween_hover")
		if tw_ant is Tween and (tw_ant as Tween).is_valid():
			(tw_ant as Tween).kill()
	var tw := btn.create_tween()
	tw.tween_property(btn, "position:x", destino_x, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	btn.set_meta("delusio_tween_hover", tw)


func _atualizar_indicador_botao(btn: Button, animar: bool = true) -> void:
	if btn == null or not is_instance_valid(btn) or not is_inside_tree():
		return
	_botao_destacado_atual = btn
	var rect := btn.get_global_rect()
	var base_x: float = float(btn.get_meta("delusio_base_x", 0.0))
	var global_base_x: float = rect.position.x - (btn.position.x - base_x)

	if ponteiro_seta != null:
		_ponteiro_base_x = global_base_x - 32.0
		var destino_y: float = rect.position.y + (rect.size.y - ponteiro_seta.size.y) * 0.5
		if not animar or DisplayServer.get_name() == "headless":
			ponteiro_seta.position = Vector2(_ponteiro_base_x, destino_y)
		else:
			if _tween_ponteiro != null and _tween_ponteiro.is_valid():
				_tween_ponteiro.kill()
			_tween_ponteiro = create_tween()
			_tween_ponteiro.tween_property(ponteiro_seta, "position:y", destino_y, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	if sublinhado_botao != null:
		var largura: float = float(LARGURAS_SUBLINHADO.get(btn.name, 200.0))
		sublinhado_botao.size.x = largura
		sublinhado_botao.position = Vector2(global_base_x + DESLOCAMENTO_BOTAO_PX + 2.0, rect.position.y + rect.size.y - 3.0)
		if not animar or DisplayServer.get_name() == "headless":
			sublinhado_botao.scale.x = 1.0
		else:
			if _tween_sublinhado != null and _tween_sublinhado.is_valid():
				_tween_sublinhado.kill()
			sublinhado_botao.scale.x = 0.0
			_tween_sublinhado = create_tween()
			_tween_sublinhado.tween_property(sublinhado_botao, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _ao_destacar_botao(btn: Button, texto: String, cor: Color) -> void:
	_atualizar_descricao_modo(texto, cor)
	_pulso_hover_luz = 0.24
	_atualizar_deslocamento_botao_menu(btn, true)
	_atualizar_indicador_botao(btn, true)
	_tocar_sfx_curto(&"ui_hover", -12.0)


func _conectar_sinais() -> void:
	botao_modo_endless.pressed.connect(_on_botao_modo_endless_pressed)
	botao_modo_historia.pressed.connect(_on_botao_modo_historia_pressed)
	botao_configuracoes.pressed.connect(_on_botao_configuracoes_pressed)
	botao_sair.pressed.connect(_on_botao_sair_pressed)

	var descricoes: Array[Dictionary] = [
		{
			"botao": botao_modo_endless,
			"texto": "Debug Mode: ande livremente pelo mapa, mude o horário e interaja com as mecânicas.",
			"cor": TemaSurvivalHorror.COR_TEXTO_NORMAL
		},
		{
			"botao": botao_modo_historia,
			"texto": "Modo História: viva a narrativa completa na fazenda, dia após dia, sem atalhos." if modo_historia_disponivel else "Modo História (em desenvolvimento): será construído depois sobre a base validada no Debug Mode.",
			"cor": TemaSurvivalHorror.COR_TEXTO_NORMAL if modo_historia_disponivel else TemaSurvivalHorror.COR_STATUS_AMBAR
		},
		{
			"botao": botao_configuracoes,
			"texto": "Ajuste volume, vídeo e calibragem de brilho.",
			"cor": TemaSurvivalHorror.COR_TEXTO_APAGADO
		},
		{
			"botao": botao_sair,
			"texto": "Encerrar Delusio e voltar para a área de trabalho.",
			"cor": TemaSurvivalHorror.COR_TEXTO_APAGADO
		}
	]
	for item: Dictionary in descricoes:
		var botao: Button = item["botao"] as Button
		var texto: String = str(item["texto"])
		var cor: Color = item["cor"] as Color
		if botao == null:
			continue
		botao.mouse_entered.connect(func() -> void: _ao_destacar_botao(botao, texto, cor))
		botao.focus_entered.connect(func() -> void: _ao_destacar_botao(botao, texto, cor))

	audio_slider.value_changed.connect(_on_audio_slider_value_changed)
	tela_cheia_check_box.toggled.connect(_on_tela_cheia_toggled)
	vsync_check_box.toggled.connect(_on_vsync_toggled)
	brilho_slider.value_changed.connect(_on_brilho_slider_value_changed)
	botao_voltar.pressed.connect(_on_botao_voltar_pressed)


func _inicializar_valores_ui() -> void:
	_carregando_ui = true
	var dados: Dictionary = ConfiguracoesUsuario.carregar(caminho_config)
	ConfiguracoesUsuario.aplicar_todas(dados, get_tree(), DisplayServer.get_name() != "headless", world_env_titulo)

	var volume_pct: float = float(dados.get("volume_master", 100.0))
	var volume_linear: float = clampf(volume_pct / 100.0, 0.0, 1.0)
	audio_slider.set_value_no_signal(volume_linear)
	_atualizar_label_audio(volume_linear)

	# Tela Cheia (sincronizada com o DisplayServer real sem emitir sinal)
	var esta_tela_cheia: bool = ConfiguracoesUsuario.esta_tela_cheia_ativa(caminho_config)
	_sincronizar_checkbox_tela_cheia(esta_tela_cheia)

	var vsync_ativo: bool = bool(dados.get("vsync", true)) if DisplayServer.get_name() == "headless" else (
		DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_ENABLED
	)
	vsync_check_box.set_pressed_no_signal(vsync_ativo)
	TemaSurvivalHorror.atualizar_visual_checkbox(vsync_check_box)

	var v_brilho: float = float(dados.get("brilho", 1.0))
	brilho_slider.set_value_no_signal(v_brilho)
	_atualizar_label_brilho(v_brilho)
	_aplicar_brilho(v_brilho)
	_carregando_ui = false


func _salvar_parcial_config(chave: String, valor: Variant) -> void:
	if _carregando_ui:
		return
	var dados: Dictionary = ConfiguracoesUsuario.carregar(caminho_config)
	dados[chave] = valor
	ConfiguracoesUsuario.salvar(dados, caminho_config)


# ==============================================================================
# TRANSIÇÕES DE INTERFACE E CAVEIRA DE REFERÊNCIA
# ==============================================================================

func _posicionar_caveira_config(em_config: bool, animar: bool = true) -> void:
	if pivot_caveira == null:
		return
	var destino_x: float = _pos_base_caveira.x + (0.42 if em_config else 0.0)
	if not animar or DisplayServer.get_name() == "headless":
		pivot_caveira.position.x = destino_x
		return
	if _tween_config_caveira != null and _tween_config_caveira.is_valid():
		_tween_config_caveira.kill()
	_tween_config_caveira = create_tween()
	_tween_config_caveira.tween_property(pivot_caveira, "position:x", destino_x, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _obter_botao_entrada_principal() -> Button:
	if modo_historia_disponivel and botao_modo_historia != null:
		return botao_modo_historia
	return botao_modo_endless


func _sincronizar_estado_tela_cheia() -> void:
	_sincronizar_checkbox_tela_cheia(ConfiguracoesUsuario.esta_tela_cheia_ativa(caminho_config))


func _sincronizar_checkbox_tela_cheia(ativa: bool) -> void:
	if tela_cheia_check_box == null:
		return
	tela_cheia_check_box.set_block_signals(true)
	tela_cheia_check_box.button_pressed = ativa
	tela_cheia_check_box.set_block_signals(false)
	TemaSurvivalHorror.atualizar_visual_checkbox(tela_cheia_check_box)


func _mostrar_menu_principal(animar: bool = true) -> void:
	var botao_foco := _obter_botao_entrada_principal()
	_posicionar_caveira_config(false, animar)
	if camada_ponteiro_menu != null:
		camada_ponteiro_menu.visible = true
	if animar:
		TemaSurvivalHorror.animar_troca_paineis(menu_configuracoes, menu_principal, botao_foco)
	else:
		menu_principal.visible = true
		menu_configuracoes.visible = false
		if botao_foco != null:
			botao_foco.call_deferred("grab_focus")
	call_deferred("_atualizar_indicador_botao", botao_foco, false)


func _mostrar_configuracoes() -> void:
	_sincronizar_checkbox_tela_cheia(ConfiguracoesUsuario.esta_tela_cheia_ativa(caminho_config))
	if _evento_orbitas_ativo:
		_finalizar_evento_orbitas_unico()
	if _inatividade_ativa:
		_encerrar_inatividade_com_corte()
	if camada_ponteiro_menu != null:
		camada_ponteiro_menu.visible = false
	_posicionar_caveira_config(true, true)
	TemaSurvivalHorror.animar_troca_paineis(menu_principal, menu_configuracoes, botao_voltar)


# ==============================================================================
# CARREGAMENTO DE CENAS & ANIMAÇÃO "MERGULHO NAS ÓRBITAS"
# ==============================================================================

func _carregar_cena_modo(caminho_preferido: String, contexto_erro: String) -> bool:
	var destino: String = caminho_preferido

	if not ResourceLoader.exists(destino) and ResourceLoader.exists("res://scenes/levels/world.tscn"):
		destino = "res://scenes/levels/world.tscn"

	if destino.is_empty():
		push_error("MainMenu: Nenhuma cena de gameplay atribuída para %s." % contexto_erro)
		return false

	if ResourceLoader.exists(destino):
		get_tree().change_scene_to_file(destino)
		return true

	push_error("MainMenu: A cena de %s não foi encontrada no caminho: %s" % [contexto_erro, destino])
	return false


func iniciar_modo_endless() -> bool:
	GameManager.definir_modo_jogo(GameManager.ModoJogo.ENDLESS)
	return _carregar_cena_modo(cena_jogo, "Debug Mode")


func iniciar_modo_historia() -> bool:
	if not modo_historia_disponivel:
		_atualizar_descricao_modo(
			"Modo História ainda em desenvolvimento — use o Debug Mode para validar as mecânicas.",
			TemaSurvivalHorror.COR_STATUS_AMBAR
		)
		return false

	GameManager.definir_modo_jogo(GameManager.ModoJogo.HISTORIA)
	return _carregar_cena_modo(cena_historia, "Modo História")


func _iniciar_transicao_mergulho(eh_historia: bool) -> void:
	if _transicao_em_andamento:
		return
	if eh_historia and not modo_historia_disponivel:
		iniciar_modo_historia()
		return

	_transicao_em_andamento = true
	if _evento_orbitas_ativo:
		_finalizar_evento_orbitas_unico()
	if _player_inatividade != null and _player_inatividade.playing:
		_player_inatividade.stop()

	for btn: Button in [botao_modo_endless, botao_modo_historia, botao_configuracoes, botao_sair]:
		if btn != null:
			btn.disabled = true

	# 1. Cascata rápida apagando os elementos da coluna esquerda e ponteiro + CRT Degauss real
	if sfx_iniciar_jogo != null and DisplayServer.get_name() != "headless":
		var player_iniciar := AudioStreamPlayer.new()
		player_iniciar.bus = BancoAudioDelusio.resolver_bus(&"SFX")
		player_iniciar.stream = sfx_iniciar_jogo
		player_iniciar.volume_db = -2.0
		add_child(player_iniciar)
		player_iniciar.finished.connect(player_iniciar.queue_free)
		player_iniciar.play()

	if camada_ponteiro_menu != null:
		var tw_p := create_tween()
		tw_p.tween_property(camada_ponteiro_menu, "modulate:a", 0.0, 0.08)
	if coluna_esquerda != null:
		var filhos: Array[Node] = coluna_esquerda.get_children()
		for i in range(filhos.size()):
			var ctrl := filhos[i] as CanvasItem
			if ctrl == null or not ctrl.visible:
				continue
			var tw_item := create_tween()
			tw_item.tween_interval(i * 0.035)
			tw_item.tween_property(ctrl, "modulate:a", 0.0, 0.07)

	await get_tree().create_timer(0.24).timeout
	if not is_inside_tree():
		return

	# 2. Lâmpada lateral apaga; luz vermelha dramática ilumina a caveira encarando de frente
	if luz_lampada != null:
		luz_lampada.light_energy = 0.0
	if luz_recorte != null:
		luz_recorte.light_energy = 0.35
	if luz_glitch_carmesim != null:
		luz_glitch_carmesim.light_energy = 4.6
	if pivot_caveira != null:
		pivot_caveira.rotation = Vector3.ZERO
	_forca_glitch_shader = 0.85
	_forca_estatica_shader = 0.45

	await get_tree().create_timer(0.35).timeout
	if not is_inside_tree():
		return

	# 3. Dolly-in acelerado mergulhando nas órbitas + fita parando na música
	var tw_mergulho := create_tween().set_parallel(true)
	if camera_titulo != null:
		var alvo_cam := Vector3(_pos_base_caveira.x, 0.08, 1.35)
		tw_mergulho.tween_property(camera_titulo, "position", alvo_cam, 0.55).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		tw_mergulho.tween_property(camera_titulo, "fov", 26.0, 0.55).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	if musica_menu != null and musica_menu.playing:
		tw_mergulho.tween_property(musica_menu, "pitch_scale", 0.35, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw_mergulho.tween_property(musica_menu, "volume_db", -45.0, 0.52)

	var mat := efeito_analogico_overlay.material as ShaderMaterial if efeito_analogico_overlay != null else null
	if mat != null:
		tw_mergulho.tween_method(func(v: float) -> void:
			_forca_glitch_shader = v
			_forca_estatica_shader = v * 0.9
		, 0.35, 1.0, 0.55)

	await tw_mergulho.finished
	if not is_inside_tree():
		return

	# 4. Corte seco para preto absoluto e silêncio antes de carregar world.tscn
	if musica_menu != null:
		musica_menu.stop()
	if corte_preto_overlay != null:
		corte_preto_overlay.color = Color(0.0, 0.0, 0.0, 1.0)
	_forca_glitch_shader = 0.0
	_forca_estatica_shader = 0.0
	_atualizar_dinamica_shader()

	await get_tree().create_timer(0.25).timeout
	if not is_inside_tree():
		return

	if eh_historia:
		iniciar_modo_historia()
	else:
		iniciar_modo_endless()


func _on_botao_modo_endless_pressed() -> void:
	if DisplayServer.get_name() == "headless":
		iniciar_modo_endless()
		return
	_iniciar_transicao_mergulho(false)


func _on_botao_modo_historia_pressed() -> void:
	if DisplayServer.get_name() == "headless":
		iniciar_modo_historia()
		return
	_iniciar_transicao_mergulho(true)


func _on_botao_configuracoes_pressed() -> void:
	_mostrar_configuracoes()


func _on_botao_sair_pressed() -> void:
	get_tree().quit()


# ==============================================================================
# CALLBACKS - CONFIGURAÇÕES
# ==============================================================================

func _on_audio_slider_value_changed(value: float) -> void:
	var pct: float = clampf(value * 100.0, 0.0, 100.0)
	ConfiguracoesUsuario.aplicar_audio_bus(&"Master", pct)
	_atualizar_label_audio(value)
	_salvar_parcial_config("volume_master", pct)


func _atualizar_label_audio(valor_linear: float) -> void:
	var porcentagem: int = int(round(valor_linear * 100.0))
	audio_label.text = "VOLUME GERAL: %d%%" % porcentagem


func _on_tela_cheia_toggled(toggled_on: bool) -> void:
	ConfiguracoesUsuario.aplicar_modo_tela_cheia(toggled_on, get_tree(), false, caminho_config)
	TemaSurvivalHorror.atualizar_visual_checkbox(tela_cheia_check_box)
	_salvar_parcial_config("tela_cheia", toggled_on)


func _on_vsync_toggled(toggled_on: bool) -> void:
	if DisplayServer.get_name() != "headless":
		var modo: DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED if toggled_on else DisplayServer.VSYNC_DISABLED
		DisplayServer.window_set_vsync_mode(modo)
	_salvar_parcial_config("vsync", toggled_on)


func _on_brilho_slider_value_changed(value: float) -> void:
	_atualizar_label_brilho(value)
	_aplicar_brilho(value)
	_salvar_parcial_config("brilho", value)


func _atualizar_label_brilho(valor: float) -> void:
	brilho_label.text = "CALIBRAGEM DE GAMA / BRILHO: %.2f" % valor


func _aplicar_brilho(valor: float) -> void:
	ConfiguracoesUsuario.aplicar_brilho(valor, get_tree(), world_env_titulo)

	if is_instance_valid(brilho_overlay):
		if valor < 1.0:
			brilho_overlay.color = Color(0.0, 0.0, 0.0, clampf((1.0 - valor) * 0.8, 0.0, 0.85))
		else:
			brilho_overlay.color = Color(1.0, 1.0, 1.0, clampf((valor - 1.0) * 0.35, 0.0, 0.5))


func _on_botao_voltar_pressed() -> void:
	_mostrar_menu_principal(true)
