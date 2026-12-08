class_name ControladorMadrugadaDia2
extends Node

## Controla a sequência final da Madrugada do Dia 2 com condução 100% diegética
## (áudio 3D, iluminação sutil e pensamentos curtos), culminando no quarto:
## ACORDOU_QUARTO -> AVISTOU_MONSTRO_QUINTAL -> ARROMBANDO_ENTRADA -> BUSCA_NO_QUARTO -> CAPTURA_FIM_DEMO.

enum Etapa {
	DORMINDO,
	ACORDOU_QUARTO,
	AVISTOU_MONSTRO_QUINTAL,
	ARROMBANDO_ENTRADA,
	BUSCA_NO_QUARTO,
	CAPTURA_FIM_DEMO
}

const ALTURA_MONSTRO_HUMANA_M: float = 2.45
const ESCALA_MONSTRO_FALLBACK: float = 1.065
const CENA_MONSTRO_SOL_DIA2: PackedScene = preload("res://assets/monstroCabeçaDeSol/monstro_estrela_dread.glb")
const ALTURA_CHAO_CASA: float = 0.60
const ALTURA_CHAO_QUINTAL: float = 0.57

const DISTANCIA_SPAWN_QUINTAL: float = 13.0
const TEMPO_MINIMO_ENCARAR_MONSTRO: float = 0.45
const DOT_ENCARAR_MONSTRO: float = 0.72
const VELOCIDADE_AVANCO_QUINTAL: float = 2.45
const DISTANCIA_CAPTURA_EXTERNA_M: float = 1.65

const DURACAO_ARROMBAMENTO_PORTA_S: float = 3.0
const VELOCIDADE_BUSCA_CASA: float = 2.65
const DISTANCIA_CAPTURA_INTERNA_M: float = 1.55
const FOV_ESCONDERIJO: float = 64.0
const RAIO_FALLBACK_ESCONDERIJO_M: float = 1.85

const DURACAO_LUNGE_CAPTURA_S: float = 0.85
const DURACAO_RESPIRACAO_PRETA_S: float = 2.0

const POS_ARMADILHA_FALLBACK: Vector3 = Vector3(26.2, 0.562, 13.8)
const POS_PORTA_EXTERNA_FALLBACK: Vector3 = Vector3(28.47, 1.72, 10.61)
const POS_SALA_REF_FALLBACK: Vector3 = Vector3(28.53, 0.60, 8.22)
const POS_PORTA_QUARTO_FALLBACK: Vector3 = Vector3(25.01, 0.60, 6.13)
const POS_QUARTO_INSPECAO: Vector3 = Vector3(25.85, 0.60, 4.95)
const POS_ESCONDERIJO_FALLBACK: Vector3 = Vector3(25.32, 0.60, 4.05)

const CAMINHO_SOM_ARMADILHA_URSO: String = "res://assets/audio/D&D Traps  Bear Trap Sound Effect - RPG Audio Vault.mp3"
const SOM_ARMADILHA_URSO_PRELOAD: AudioStream = preload("res://assets/audio/D&D Traps  Bear Trap Sound Effect - RPG Audio Vault.mp3")

@export_category("Configuração Clímax Madrugada 2")
@export var som_armadilha_disparo: AudioStream
@export var zona_sala_madrugada: Area3D
@export var zona_esconderijo_madrugada: Area3D

var etapa_atual: Etapa = Etapa.DORMINDO
var tempo_na_etapa: float = 0.0
var captura_concluida: bool = false

## Estado e telemetria observável
var escala_monstro_aplicada: Vector3 = Vector3.ONE * ESCALA_MONSTRO_FALLBACK
var altura_monstro_normalizada: float = ALTURA_MONSTRO_HUMANA_M
var armadilha_estalou_silenciosa: bool = false
var pensamento_acordar_exibido: bool = false
var pensamento_quintal_exibido: bool = false
var pensamento_porta_exibido: bool = false
var viu_monstro: bool = false
var jogador_escondido: bool = false
var rangido_esconderijo_tocado: bool = false
var ultimo_dot_monstro: float = 0.0

var _transicionando_dormindo: bool = false
var _encerrando_disparado: bool = false

var _camada_fade: CanvasLayer = null
var _overlay_preto: ColorRect = null
var _audio_armadilha_2d: AudioStreamPlayer = null
var _audio_respiracao_contida: AudioStreamPlayer = null
var _tween_fade: Tween = null

var _monstro_pivot: Node3D = null
var _modelo_monstro_pivot: Node3D = null
var _animador_monstro: AnimationPlayer = null
var _luz_captura_monstro: OmniLight3D = null
var _luz_brasa_entrada: OmniLight3D = null
var _luz_fresta_esconderijo: OmniLight3D = null

var _tempo_olhando_monstro: float = 0.0
var _tempo_flicker: float = 0.0
var _timer_zumbido_s: float = 0.0
var _timer_batimento_s: float = 0.0
var _timer_batida_porta_s: float = 0.0
var _timer_passo_monstro_s: float = 0.0
var _fov_original_camera: float = -1.0
var _fov_esconderijo_atual: float = 75.0
var _desligou_lanterna_esconderijo: bool = false

var _waypoints_busca: Array[Vector3] = []
var _indice_waypoint: int = 0
var _subetapa_busca: int = 0
var _timer_inspecao_busca: float = 0.0

var _subetapa_captura: int = 0
var _timer_subetapa_captura: float = 0.0
var _timer_respiracao_s: float = 0.0


func _ready() -> void:
	add_to_group("controlador_madrugada_dia2")
	restaurar_casa_se_oculta()
	_garantir_audio_armadilha_2d()
	_garantir_audio_respiracao_contida()
	BancoAudioDelusio.precarregar_sfx([
		&"passo_terra",
		&"passo_madeira",
		&"porta_abrir",
		&"porta_fechar",
		&"radio_estatica",
		&"silhueta_presenca",
		&"batimento_cardiaco",
		&"game_over_impacto",
		&"evento_porta_janela",
		&"evento_madeira_celeiro",
		&"rondante_passo",
		&"monstro_batida_porta",
		&"monstro_grito_distorcido",
		&"monstro_respiracao_gutural",
		&"lanterna_desligar"
	])
	set_process(false)


func _exit_tree() -> void:
	if _audio_armadilha_2d != null and is_instance_valid(_audio_armadilha_2d):
		_audio_armadilha_2d.stop()
		_audio_armadilha_2d.stream = null
	if _audio_respiracao_contida != null and is_instance_valid(_audio_respiracao_contida):
		_audio_respiracao_contida.stop()
		_audio_respiracao_contida.stream = null
	_remover_luzes_diegeticas()


func esta_ativo() -> bool:
	return _transicionando_dormindo or etapa_atual != Etapa.DORMINDO


func iniciar_sequencia(pular_fade_dormir: bool = false) -> void:
	if esta_ativo():
		cancelar_ou_resetar()

	_garantir_overlay_fade()
	_resetar_contadores_diagnostico()
	_transicionando_dormindo = true
	etapa_atual = Etapa.DORMINDO
	tempo_na_etapa = 0.0
	set_process(true)

	var gerente := GameManager.instance
	if gerente != null:
		if gerente.has_method("preparar_isolamento_madrugada_dia2"):
			gerente.preparar_isolamento_madrugada_dia2()
		else:
			gerente.evento_madrugada_dia2_ativo = true
			gerente.evento_madrugada_ativo = false
			if gerente.has_method("_desativar_ameacas_e_eventos_noite"):
				gerente._desativar_ameacas_e_eventos_noite()
		gerente.atualizar_hud()

	if pular_fade_dormir or DisplayServer.get_name() == "headless":
		_definir_opacidade_fade(0.0)
		_transicionar_para_acordou_quarto()
		return

	var player := _obter_player()
	if player != null and player.has_method("definir_controle_travado"):
		player.definir_controle_travado(true)

	if _overlay_preto != null:
		_matar_tween_fade()
		_overlay_preto.visible = true
		_overlay_preto.color = Color(0.0, 0.0, 0.0, 0.0)
		_tween_fade = create_tween()
		_tween_fade.tween_property(_overlay_preto, "color:a", 1.0, 0.55)
		_tween_fade.tween_interval(0.25)
		_tween_fade.tween_callback(_transicionar_para_acordou_quarto)
	else:
		_transicionar_para_acordou_quarto()


func _transicionar_para_acordou_quarto() -> void:
	if not is_processing() and not _transicionando_dormindo:
		return

	_transicionando_dormindo = false
	etapa_atual = Etapa.ACORDOU_QUARTO
	tempo_na_etapa = 0.0

	restaurar_casa_se_oculta()

	var gerente := GameManager.instance
	var player := _obter_player()
	if gerente != null:
		gerente.horario_atual = 2
		gerente.precisa_aquecer = false
		if gerente.has_method("preparar_isolamento_madrugada_dia2"):
			gerente.preparar_isolamento_madrugada_dia2()
		else:
			gerente.evento_madrugada_dia2_ativo = true
			gerente.evento_madrugada_ativo = false
			if gerente.has_method("_desativar_ameacas_e_eventos_noite"):
				gerente._desativar_ameacas_e_eventos_noite()
		if gerente.environment_noite != null and gerente.environment_noite.has_method("mudar_horario"):
			gerente.environment_noite.mudar_horario(2, 0.2)
		if gerente.has_method("_processar_desbloqueio_lanterna_horario"):
			gerente._processar_desbloqueio_lanterna_horario(2)
		gerente.horario_alterado.emit(2)

	# Portas destrancadas: entrada fechada para saída manual, quarto entreaberto para luz e fuga
	_definir_portas_bloqueadas(false)
	var porta_principal := _obter_porta_principal()
	if porta_principal != null and porta_principal.has_method("definir_aberta_instantaneo"):
		porta_principal.definir_aberta_instantaneo(false)
	var porta_quarto := _obter_porta_quarto()
	if porta_quarto != null and porta_quarto.has_method("definir_aberta_instantaneo"):
		porta_quarto.definir_aberta_instantaneo(true)

	_configurar_lareira_brasa_fraca(true)
	_garantir_luz_brasa_entrada()
	_preparar_armadilha_quintal_disparada()
	_preparar_monstro_oculto_no_quintal()

	if player != null:
		if gerente != null and gerente.has_method("_posicionar_player_na_cama"):
			gerente._posicionar_player_na_cama()
		player.velocity = Vector3.ZERO
		player.rotation.y = 0.0
		if player.has_method("definir_controle_travado"):
			player.definir_controle_travado(false)
		if player.has_method("definir_fov_externo"):
			player.definir_fov_externo(-1.0)
		if player.has_method("desbloquear_interferencia_lanterna"):
			player.desbloquear_interferencia_lanterna()
		if "lanterna_desbloqueada" in player and player.lanterna_desbloqueada and player.has_method("esta_com_lanterna_acesa"):
			if not player.esta_com_lanterna_acesa() and player.has_method("alternar_lanterna"):
				player.alternar_lanterna()
		if player.camera != null and _fov_original_camera < 0.0:
			_fov_original_camera = player.camera.fov
		_fov_esconderijo_atual = player.camera.fov if player.camera != null else 75.0

	_tocar_armadilha_urso_2d()
	armadilha_estalou_silenciosa = true

	if _overlay_preto != null and DisplayServer.get_name() != "headless":
		_matar_tween_fade()
		_overlay_preto.color = Color(0.0, 0.0, 0.0, 1.0)
		_overlay_preto.visible = true
		_tween_fade = create_tween()
		_tween_fade.tween_property(_overlay_preto, "color:a", 0.0, 0.65)
		_tween_fade.tween_callback(func() -> void:
			if _overlay_preto != null and etapa_atual == Etapa.ACORDOU_QUARTO:
				_overlay_preto.visible = false)
	else:
		_definir_opacidade_fade(0.0)

	var hud := _obter_hud()
	if hud != null:
		if hud.has_method("definir_modo_madrugada2_minimalista"):
			hud.definir_modo_madrugada2_minimalista(true)
		if hud.has_method("definir_alerta_urgente_madrugada"):
			hud.definir_alerta_urgente_madrugada("", false)

	if gerente != null:
		gerente.atualizar_hud()
		if gerente.has_method("_atualizar_raio_localizador"):
			gerente._atualizar_raio_localizador()


func notificar_armadilha_inspecionada() -> void:
	if etapa_atual == Etapa.AVISTOU_MONSTRO_QUINTAL and not viu_monstro:
		_registrar_avistamento_monstro()


func _process(delta: float) -> void:
	if not is_processing():
		return

	tempo_na_etapa += delta

	match etapa_atual:
		Etapa.DORMINDO:
			return
		Etapa.ACORDOU_QUARTO:
			_processar_acordou_quarto(delta)
		Etapa.AVISTOU_MONSTRO_QUINTAL:
			_processar_avistou_monstro_quintal(delta)
		Etapa.ARROMBANDO_ENTRADA:
			_processar_arrombando_entrada(delta)
		Etapa.BUSCA_NO_QUARTO:
			_processar_busca_no_quarto(delta)
		Etapa.CAPTURA_FIM_DEMO:
			_processar_captura_fim_demo(delta)


func _processar_acordou_quarto(_delta: float) -> void:
	if _monstro_pivot != null and is_instance_valid(_monstro_pivot):
		_monstro_pivot.visible = false
		if _monstro_pivot.process_mode != Node.PROCESS_MODE_DISABLED:
			_monstro_pivot.process_mode = Node.PROCESS_MODE_DISABLED

	if not pensamento_acordar_exibido and tempo_na_etapa >= 1.2:
		pensamento_acordar_exibido = true
		if GameManager.instance != null and GameManager.instance.has_method("mostrar_pensamento"):
			GameManager.instance.mostrar_pensamento("A armadilha disparou lá fora...", 4.0, true)

	if tempo_na_etapa < 0.20:
		return
	var player := _obter_player()
	if player == null:
		return

	var cruzou_para_quintal := _jogador_esta_no_quintal(player)
	var porta_principal := _obter_porta_principal()
	var porta_aberta_na_saida := (
		porta_principal != null
		and bool(porta_principal.get("esta_aberta"))
		and _distancia_horizontal(player.global_position, porta_principal.global_position) <= 2.4
	)
	if cruzou_para_quintal or porta_aberta_na_saida:
		_iniciar_avistou_monstro_quintal()


func _iniciar_avistou_monstro_quintal() -> void:
	if etapa_atual != Etapa.ACORDOU_QUARTO:
		return

	etapa_atual = Etapa.AVISTOU_MONSTRO_QUINTAL
	tempo_na_etapa = 0.0
	_tempo_olhando_monstro = 0.0
	_tempo_flicker = 0.0
	_timer_zumbido_s = 0.15
	_timer_passo_monstro_s = 0.35
	viu_monstro = false

	_revelar_monstro_no_quintal()
	_garantir_luz_brasa_entrada()
	_tocar_sfx_2d(&"silhueta_presenca", -6.0, 0.85)

	if GameManager.instance != null:
		GameManager.instance.atualizar_hud()
		if GameManager.instance.has_method("_atualizar_raio_localizador"):
			GameManager.instance._atualizar_raio_localizador()


func _registrar_avistamento_monstro() -> void:
	if viu_monstro:
		return
	viu_monstro = true
	if not pensamento_quintal_exibido:
		pensamento_quintal_exibido = true
		if GameManager.instance != null and GameManager.instance.has_method("mostrar_pensamento"):
			GameManager.instance.mostrar_pensamento("Preciso entrar... trancar a porta!", 4.2, true)
	_tocar_animacao_prioritaria([&"Walk", &"Chase_Run", &"Stalk_Walk", &"walkcycle"], 1.15)


func _processar_avistou_monstro_quintal(delta: float) -> void:
	var player := _obter_player()
	if player == null or _monstro_pivot == null:
		return

	_tempo_flicker += delta
	_timer_zumbido_s -= delta
	_olhar_monstro_para(player.global_position)

	var flicker_suave := clampf(0.84 + sin(_tempo_flicker * 19.0) * 0.14 + sin(_tempo_flicker * 41.0) * 0.10, 0.48, 1.0)
	if player.has_method("definir_interferencia_lanterna"):
		player.definir_interferencia_lanterna(flicker_suave)

	if _timer_zumbido_s <= 0.0:
		_timer_zumbido_s = 1.65
		_tocar_sfx_3d(&"silhueta_presenca", _monstro_pivot.global_position, -7.0, 22.0, 0.82)

	var dot_cam := _calcular_dot_para_monstro(player)
	ultimo_dot_monstro = dot_cam

	if not viu_monstro:
		if dot_cam >= DOT_ENCARAR_MONSTRO:
			_tempo_olhando_monstro += delta
			if _tempo_olhando_monstro >= TEMPO_MINIMO_ENCARAR_MONSTRO:
				_registrar_avistamento_monstro()
		elif tempo_na_etapa >= 3.8 and _jogador_esta_no_quintal(player):
			_registrar_avistamento_monstro()
		else:
			_tempo_olhando_monstro = maxf(0.0, _tempo_olhando_monstro - delta * 0.5)

	if viu_monstro:
		var dir_p := Vector3(
			player.global_position.x - _monstro_pivot.global_position.x,
			0.0,
			player.global_position.z - _monstro_pivot.global_position.z
		)
		var dist := dir_p.length()
		if dist <= DISTANCIA_CAPTURA_EXTERNA_M:
			_iniciar_captura_fim_demo()
			return
		if dist > 0.05:
			var vel_quintal := lerpf(VELOCIDADE_AVANCO_QUINTAL, VELOCIDADE_AVANCO_QUINTAL + 1.15, clampf(tempo_na_etapa / 8.0, 0.0, 1.0))
			var passo := minf(dist, vel_quintal * delta)
			var nova_pos := _monstro_pivot.global_position + (dir_p / dist) * passo
			nova_pos.y = ALTURA_CHAO_QUINTAL
			_monstro_pivot.global_position = nova_pos
			_tocar_animacao_prioritaria([&"Walk", &"Chase_Run", &"Stalk_Walk", &"walkcycle"], 1.2, true)
			_timer_passo_monstro_s -= delta
			if _timer_passo_monstro_s <= 0.0:
				_timer_passo_monstro_s = 0.52
				_tocar_sfx_3d(&"rondante_passo", _monstro_pivot.global_position, -6.0, 24.0, randf_range(0.86, 0.98))

	# Ao retornar para dentro da casa, engatilha o arrombamento da porta da frente
	if (viu_monstro or tempo_na_etapa >= 0.40) and _jogador_entrou_na_casa(player):
		_iniciar_arrombando_entrada()


func _iniciar_arrombando_entrada() -> void:
	if etapa_atual != Etapa.AVISTOU_MONSTRO_QUINTAL:
		return

	etapa_atual = Etapa.ARROMBANDO_ENTRADA
	tempo_na_etapa = 0.0
	_timer_batida_porta_s = 0.08
	_timer_batimento_s = 0.35

	var porta_principal := _obter_porta_principal()
	if porta_principal != null:
		if porta_principal.has_method("definir_aberta_instantaneo"):
			porta_principal.definir_aberta_instantaneo(false)
		if "bloqueada" in porta_principal:
			porta_principal.bloqueada = true
		if "mensagem_bloqueio" in porta_principal:
			porta_principal.mensagem_bloqueio = "A tranca não vai segurar!"

	# Garante porta do quarto entreaberta e guia diegética sutil até o esconderijo
	var porta_quarto := _obter_porta_quarto()
	if porta_quarto != null and porta_quarto.has_method("definir_aberta_instantaneo"):
		porta_quarto.definir_aberta_instantaneo(true)
	_garantir_guia_esconderijo_quarto()

	# Posiciona o monstro logo do lado de fora batendo na porta
	if _monstro_pivot != null:
		var pos_porta := _obter_posicao_porta_entrada()
		_monstro_pivot.global_position = Vector3(pos_porta.x, ALTURA_CHAO_QUINTAL, pos_porta.z + 1.25)
		_olhar_monstro_para(pos_porta)
		_tocar_animacao_prioritaria([&"Idle_Twitch", &"Attack_Swipe", &"Idle"], 1.15)

	_tocar_sfx_3d(&"porta_fechar", _obter_posicao_porta_entrada(), -2.0, 18.0, 0.90)


func _processar_arrombando_entrada(delta: float) -> void:
	var player := _obter_player()
	if player == null:
		return

	_tempo_flicker += delta
	_timer_batida_porta_s -= delta
	_timer_batimento_s -= delta

	if not pensamento_porta_exibido and tempo_na_etapa >= 0.55:
		pensamento_porta_exibido = true
		if GameManager.instance != null and GameManager.instance.has_method("mostrar_pensamento"):
			GameManager.instance.mostrar_pensamento("Não dá para segurar a porta... preciso me esconder!", 4.0, true)

	if _timer_batida_porta_s <= 0.0:
		_timer_batida_porta_s = 0.92
		var pos_porta := _obter_posicao_porta_entrada()
		_tocar_sfx_3d(&"monstro_batida_porta", pos_porta, 1.0, 26.0, randf_range(0.88, 1.02))
		_tocar_sfx_3d(&"evento_porta_janela", pos_porta, -4.0, 22.0, 0.92)
		if player.has_method("aplicar_camera_shake"):
			player.aplicar_camera_shake(0.030, 0.20)

	if _timer_batimento_s <= 0.0:
		_timer_batimento_s = 0.65
		_tocar_sfx_2d(&"batimento_cardiaco", -6.0, 1.08)

	_atualizar_pista_esconderijo_e_estado(player, delta)

	if tempo_na_etapa >= DURACAO_ARROMBAMENTO_PORTA_S or (tempo_na_etapa >= 1.50 and jogador_escondido):
		_iniciar_busca_no_quarto()


func _iniciar_busca_no_quarto() -> void:
	if etapa_atual != Etapa.ARROMBANDO_ENTRADA:
		return

	etapa_atual = Etapa.BUSCA_NO_QUARTO
	tempo_na_etapa = 0.0
	_subetapa_busca = 0
	_timer_inspecao_busca = 0.0
	_timer_passo_monstro_s = 0.15
	_timer_batimento_s = 0.45

	# Limpa qualquer texto da tela durante a busca silenciosa no quarto
	var hud := _obter_hud()
	if hud != null:
		if hud.has_method("limpar_pensamentos_madrugada"):
			hud.limpar_pensamentos_madrugada()
		elif hud.has_method("limpar_fila_pensamentos"):
			hud.limpar_fila_pensamentos()
		if hud.has_method("disparar_flash_estatica_madrugada"):
			hud.disparar_flash_estatica_madrugada(0.24)

	# Arromba a porta da frente e garante porta do quarto entreaberta
	var porta_principal := _obter_porta_principal()
	if porta_principal != null:
		if "bloqueada" in porta_principal:
			porta_principal.bloqueada = false
		if porta_principal.has_method("definir_aberta_instantaneo"):
			porta_principal.definir_aberta_instantaneo(true)
	var porta_quarto := _obter_porta_quarto()
	if porta_quarto != null and porta_quarto.has_method("definir_aberta_instantaneo"):
		porta_quarto.definir_aberta_instantaneo(true)

	var pos_porta := _obter_posicao_porta_entrada()
	_tocar_sfx_3d(&"monstro_batida_porta", pos_porta, 2.0, 28.0, 0.85)
	_tocar_sfx_3d(&"porta_abrir", pos_porta, -1.0, 24.0, 1.15)
	_tocar_sfx_2d(&"monstro_grito_distorcido", -5.0, 0.90)

	if _monstro_pivot != null:
		_monstro_pivot.global_position = Vector3(pos_porta.x, ALTURA_CHAO_CASA, pos_porta.z + 0.35)
	_tocar_animacao_prioritaria([&"Walk", &"Stalk_Walk", &"Chase_Run"], 1.05)

	var pos_sala := zona_sala_madrugada.global_position if zona_sala_madrugada != null else POS_SALA_REF_FALLBACK
	var pos_quarto := _obter_posicao_porta_quarto()
	_waypoints_busca = [
		Vector3(pos_sala.x, ALTURA_CHAO_CASA, pos_sala.z),
		Vector3(pos_quarto.x, ALTURA_CHAO_CASA, pos_quarto.z + 0.45),
		Vector3(pos_quarto.x + 0.15, ALTURA_CHAO_CASA, pos_quarto.z - 0.55),
		POS_QUARTO_INSPECAO
	]
	_indice_waypoint = 0


func _processar_busca_no_quarto(delta: float) -> void:
	var player := _obter_player()
	if player == null or _monstro_pivot == null:
		_iniciar_captura_fim_demo()
		return

	_atualizar_pista_esconderijo_e_estado(player, delta)

	_timer_batimento_s -= delta
	if _timer_batimento_s <= 0.0:
		var dist_p := _distancia_horizontal(_monstro_pivot.global_position, player.global_position)
		var prox := clampf(1.0 - dist_p / 9.0, 0.0, 1.0)
		_timer_batimento_s = lerpf(0.85, 0.38, prox)
		_tocar_sfx_2d(&"batimento_cardiaco", lerpf(-11.0, -3.5, prox), lerpf(0.95, 1.18, prox))

	if _subetapa_busca == 0:
		if _indice_waypoint < _waypoints_busca.size():
			var alvo := _waypoints_busca[_indice_waypoint]
			var delta_m := Vector3(alvo.x - _monstro_pivot.global_position.x, 0.0, alvo.z - _monstro_pivot.global_position.z)
			var dist := delta_m.length()
			if dist <= 0.25:
				_indice_waypoint += 1
			else:
				var passo := minf(dist, VELOCIDADE_BUSCA_CASA * delta)
				var nova_pos := _monstro_pivot.global_position + (delta_m / dist) * passo
				nova_pos.y = ALTURA_CHAO_CASA
				_monstro_pivot.global_position = nova_pos
				_olhar_monstro_para(alvo)
				_tocar_animacao_prioritaria([&"Walk", &"Stalk_Walk", &"Chase_Run"], 1.08, true)
				_timer_passo_monstro_s -= delta
				if _timer_passo_monstro_s <= 0.0:
					_timer_passo_monstro_s = 0.56
					_tocar_sfx_3d(&"rondante_passo", _monstro_pivot.global_position, -4.0, 22.0, randf_range(0.84, 0.96))
		else:
			_subetapa_busca = 1
			_timer_inspecao_busca = 0.0
			_tocar_animacao_prioritaria([&"Idle_Twitch", &"Idle", &"Twitch_Stare"], 1.0)
			_tocar_sfx_3d(&"monstro_respiracao_gutural", _monstro_pivot.global_position, -3.0, 18.0, 0.88)

		if not jogador_escondido and _distancia_horizontal(_monstro_pivot.global_position, player.global_position) <= DISTANCIA_CAPTURA_INTERNA_M:
			_iniciar_captura_fim_demo()
			return
	elif _subetapa_busca == 1:
		_timer_inspecao_busca += delta
		_tocar_animacao_prioritaria([&"Idle_Twitch", &"Idle", &"Twitch_Stare"], 1.0, true)
		if _timer_inspecao_busca >= 0.85:
			_subetapa_busca = 2
			_timer_inspecao_busca = 0.0
			_tocar_sfx_3d(&"silhueta_presenca", _monstro_pivot.global_position, -5.0, 18.0, 0.78)
	elif _subetapa_busca == 2:
		_timer_inspecao_busca += delta
		var dir_p := Vector3(player.global_position.x - _monstro_pivot.global_position.x, 0.0, player.global_position.z - _monstro_pivot.global_position.z)
		if dir_p.length_squared() > 0.001:
			var yaw_alvo := atan2(dir_p.x, dir_p.z)
			_monstro_pivot.rotation.y = lerp_angle(_monstro_pivot.rotation.y, yaw_alvo, clampf(delta * 3.0, 0.0, 1.0))
		if _timer_inspecao_busca >= 0.95:
			_iniciar_captura_fim_demo()


func _atualizar_pista_esconderijo_e_estado(player: Node3D, delta: float) -> void:
	if player == null:
		return

	var pos_esc := _obter_posicao_esconderijo()
	var dist_esc := _distancia_horizontal(player.global_position, pos_esc)

	if not rangido_esconderijo_tocado and dist_esc <= 4.5:
		rangido_esconderijo_tocado = true
		_tocar_sfx_3d(&"evento_madeira_celeiro", pos_esc, -9.0, 16.0, 0.92)

	var dentro_zona := false
	if zona_esconderijo_madrugada != null and is_instance_valid(zona_esconderijo_madrugada) and zona_esconderijo_madrugada.overlaps_body(player):
		dentro_zona = true
	elif dist_esc <= RAIO_FALLBACK_ESCONDERIJO_M and _ponto_esta_dentro_casa(player.global_position):
		dentro_zona = true
	elif "esconderijo_atual" in player and player.esconderijo_atual != null:
		dentro_zona = true

	if dentro_zona and not jogador_escondido:
		jogador_escondido = true
		_desligar_lanterna_esconderijo(player)
		_atualizar_respiracao_contida(true)
		var hud := _obter_hud()
		if hud != null and hud.has_method("definir_vinheta_esconderijo_madrugada"):
			hud.definir_vinheta_esconderijo_madrugada(true)
	elif not dentro_zona and jogador_escondido:
		jogador_escondido = false
		_desligou_lanterna_esconderijo = false
		if player.has_method("desbloquear_interferencia_lanterna"):
			player.desbloquear_interferencia_lanterna()
		_atualizar_respiracao_contida(false)
		var hud_saiu := _obter_hud()
		if hud_saiu != null and hud_saiu.has_method("definir_vinheta_esconderijo_madrugada"):
			hud_saiu.definir_vinheta_esconderijo_madrugada(false)

	var fov_base := _fov_original_camera if _fov_original_camera > 0.0 else 75.0
	var fov_alvo := FOV_ESCONDERIJO if jogador_escondido else fov_base
	_fov_esconderijo_atual = lerpf(_fov_esconderijo_atual, fov_alvo, clampf(delta * 5.0, 0.0, 1.0))
	if player.has_method("definir_fov_externo"):
		player.definir_fov_externo(_fov_esconderijo_atual if jogador_escondido else -1.0)


func _desligar_lanterna_esconderijo(player: Node3D) -> void:
	if player == null:
		return
	if player.has_method("definir_interferencia_lanterna"):
		player.definir_interferencia_lanterna(0.0)
	if not _desligou_lanterna_esconderijo:
		_desligou_lanterna_esconderijo = true
		if player.has_method("esta_com_lanterna_acesa") and player.esta_com_lanterna_acesa() and player.has_method("alternar_lanterna"):
			player.alternar_lanterna()
		_tocar_sfx_2d(&"lanterna_desligar", -8.0, 0.95)


func _iniciar_captura_fim_demo() -> void:
	if etapa_atual == Etapa.CAPTURA_FIM_DEMO:
		return

	etapa_atual = Etapa.CAPTURA_FIM_DEMO
	tempo_na_etapa = 0.0
	captura_concluida = true
	_subetapa_captura = 1
	_timer_subetapa_captura = 0.0
	_timer_respiracao_s = 0.0
	_atualizar_respiracao_contida(false)

	var player := _obter_player()
	if player != null:
		player.velocity = Vector3.ZERO
		if player.has_method("definir_controle_travado"):
			player.definir_controle_travado(true)
		if player.has_method("definir_fov_externo"):
			player.definir_fov_externo(60.0)

	var hud := _obter_hud()
	if hud != null:
		if hud.has_method("definir_alerta_urgente_madrugada"):
			hud.definir_alerta_urgente_madrugada("", false)
		if hud.has_method("definir_vinheta_esconderijo_madrugada"):
			hud.definir_vinheta_esconderijo_madrugada(false)
		if hud.has_method("disparar_flash_estatica_madrugada"):
			hud.disparar_flash_estatica_madrugada(0.32)
		if hud.has_method("limpar_pensamentos_madrugada"):
			hud.limpar_pensamentos_madrugada()

	if GameManager.instance != null:
		GameManager.instance.atualizar_hud()

	if player != null and _monstro_pivot != null:
		var dir_para_p := Vector3(
			player.global_position.x - _monstro_pivot.global_position.x,
			0.0,
			player.global_position.z - _monstro_pivot.global_position.z
		)
		var y_chao := ALTURA_CHAO_CASA if _ponto_esta_dentro_casa(player.global_position) else ALTURA_CHAO_QUINTAL
		if dir_para_p.length_squared() > 0.001:
			var dir_norm := dir_para_p.normalized()
			_monstro_pivot.global_position = Vector3(player.global_position.x, y_chao, player.global_position.z) - dir_norm * 1.35
		_olhar_monstro_para(player.global_position)
		_direcionar_camera_jogador_ao_monstro(player, 1.0)
		_garantir_luz_captura_monstro(player)

	_tocar_animacao_prioritaria([&"Jumpscare", &"Attack_Swipe", &"Lunge_Capture", &"Stalk_Walk"], 1.0)
	_tocar_sfx_2d(&"game_over_impacto", -1.0, 0.92)
	_tocar_sfx_2d(&"radio_estatica", -3.0, 1.12)
	_tocar_sfx_2d(&"monstro_grito_distorcido", -4.0, 0.95)


func _processar_captura_fim_demo(delta: float) -> void:
	if etapa_atual != Etapa.CAPTURA_FIM_DEMO:
		return

	_timer_subetapa_captura += delta
	var player := _obter_player()

	if _subetapa_captura == 1:
		if player != null:
			_direcionar_camera_jogador_ao_monstro(player, delta * 14.0)
		if _timer_subetapa_captura >= DURACAO_LUNGE_CAPTURA_S:
			_subetapa_captura = 2
			_timer_subetapa_captura = 0.0
			_timer_respiracao_s = 0.0
			_garantir_overlay_fade()
			_matar_tween_fade()
			_definir_opacidade_fade(1.0)
			_remover_luz_captura_monstro()
			_remover_luzes_diegeticas()
			_destruir_instancia_monstro()
			_tocar_sfx_2d(&"monstro_respiracao_gutural", -8.0, 0.85)
	elif _subetapa_captura == 2:
		_timer_respiracao_s += delta
		if _timer_respiracao_s >= 0.92 and _timer_subetapa_captura < DURACAO_RESPIRACAO_PRETA_S - 0.15:
			_timer_respiracao_s = 0.0
			_tocar_sfx_2d(&"monstro_respiracao_gutural", -10.0, 0.82)
		if _timer_subetapa_captura >= DURACAO_RESPIRACAO_PRETA_S:
			_disparar_tela_final_demo()


func _disparar_tela_final_demo() -> void:
	if _encerrando_disparado:
		return
	_encerrando_disparado = true
	set_process(false)

	var gerente := GameManager.instance
	if gerente != null and gerente.has_method("executar_encerramento_demo_madrugada_dia2"):
		gerente.executar_encerramento_demo_madrugada_dia2()


func limpar_para_fim_demo() -> void:
	_encerrando_disparado = true
	_transicionando_dormindo = false
	etapa_atual = Etapa.DORMINDO
	set_process(false)
	_atualizar_respiracao_contida(false)
	_remover_luz_captura_monstro()
	_remover_luzes_diegeticas()
	_destruir_instancia_monstro()
	_configurar_lareira_brasa_fraca(false)

	var hud := _obter_hud()
	if hud != null:
		if hud.has_method("definir_alerta_urgente_madrugada"):
			hud.definir_alerta_urgente_madrugada("", false)
		if hud.has_method("definir_vinheta_esconderijo_madrugada"):
			hud.definir_vinheta_esconderijo_madrugada(false)

	_matar_tween_fade()
	_definir_opacidade_fade(0.0)


func cancelar_ou_resetar() -> void:
	_encerrando_disparado = false
	_limpar_estado_madrugada(true)


func restaurar_casa_se_oculta() -> void:
	var casa := _obter_casa_controlador()
	if casa != null and casa.has_method("definir_desaparecida_madrugada"):
		casa.definir_desaparecida_madrugada(false)
	elif casa != null:
		casa.process_mode = Node.PROCESS_MODE_INHERIT
		casa.visible = true


func _limpar_estado_madrugada(limpar_fade: bool) -> void:
	_transicionando_dormindo = false
	etapa_atual = Etapa.DORMINDO
	set_process(false)
	_atualizar_respiracao_contida(false)
	_remover_luz_captura_monstro()
	_remover_luzes_diegeticas()
	_destruir_instancia_monstro()
	restaurar_casa_se_oculta()

	if limpar_fade:
		_matar_tween_fade()
		_definir_opacidade_fade(0.0)

	var hud := _obter_hud()
	if hud != null:
		if hud.has_method("definir_alerta_urgente_madrugada"):
			hud.definir_alerta_urgente_madrugada("", false)
		if hud.has_method("definir_vinheta_esconderijo_madrugada"):
			hud.definir_vinheta_esconderijo_madrugada(false)
		if hud.has_method("definir_modo_madrugada2_minimalista"):
			hud.definir_modo_madrugada2_minimalista(false)

	_definir_portas_bloqueadas(false)
	_configurar_lareira_brasa_fraca(false)

	var player := _obter_player()
	if player != null:
		if player.has_method("desbloquear_interferencia_lanterna"):
			player.desbloquear_interferencia_lanterna()
		if player.has_method("definir_controle_travado"):
			player.definir_controle_travado(false)
		if player.has_method("definir_fov_externo"):
			player.definir_fov_externo(-1.0)
		elif player.camera != null and _fov_original_camera > 0.0:
			player.camera.fov = _fov_original_camera

	if GameManager.instance != null:
		GameManager.instance.evento_madrugada_dia2_ativo = false
		GameManager.instance.evento_madrugada_ativo = false


func _resetar_contadores_diagnostico() -> void:
	tempo_na_etapa = 0.0
	captura_concluida = false
	armadilha_estalou_silenciosa = false
	pensamento_acordar_exibido = false
	pensamento_quintal_exibido = false
	pensamento_porta_exibido = false
	viu_monstro = false
	jogador_escondido = false
	rangido_esconderijo_tocado = false
	ultimo_dot_monstro = 0.0
	_encerrando_disparado = false
	_tempo_olhando_monstro = 0.0
	_tempo_flicker = 0.0
	_timer_zumbido_s = 0.0
	_timer_batimento_s = 0.0
	_timer_batida_porta_s = 0.0
	_timer_passo_monstro_s = 0.0
	_fov_esconderijo_atual = 75.0
	_desligou_lanterna_esconderijo = false
	_waypoints_busca.clear()
	_indice_waypoint = 0
	_subetapa_busca = 0
	_timer_inspecao_busca = 0.0
	_subetapa_captura = 0
	_timer_subetapa_captura = 0.0
	_timer_respiracao_s = 0.0


func _garantir_estrutura_monstro() -> void:
	if _monstro_pivot != null and is_instance_valid(_monstro_pivot):
		return
	var raiz := get_tree().current_scene if get_tree() != null else null
	if raiz == null:
		return

	_monstro_pivot = Node3D.new()
	_monstro_pivot.name = "MonstroMadrugadaDia2"
	_monstro_pivot.visible = false
	_monstro_pivot.process_mode = Node.PROCESS_MODE_DISABLED
	raiz.add_child(_monstro_pivot)

	_modelo_monstro_pivot = Node3D.new()
	_modelo_monstro_pivot.name = "ModeloPivot"
	_monstro_pivot.add_child(_modelo_monstro_pivot)

	_animador_monstro = _montar_monstro_novo_no_pivo(_modelo_monstro_pivot)
	if _animador_monstro == null:
		_animador_monstro = RondanteAnimador.montar_no_pivo(_modelo_monstro_pivot)
	_normalizar_escala_e_chao_monstro()
	_desativar_scripts_e_processos_monstro(_monstro_pivot)

	if _animador_monstro != null:
		_animador_monstro.stop()


func _montar_monstro_novo_no_pivo(pivo: Node3D) -> AnimationPlayer:
	if pivo == null:
		return null
	var cena := CENA_MONSTRO_SOL_DIA2
	if cena == null:
		cena = load("res://assets/monstroCabeçaDeSol/monstro_estrela_dread.glb") as PackedScene
	if cena == null:
		return null
	var instancia := cena.instantiate() as Node3D
	if instancia == null:
		return null
	instancia.name = "ModeloMonstroSolDia2"
	pivo.add_child(instancia)

	var anim_encontrado: AnimationPlayer = null
	for cand in instancia.find_children("*", "AnimationPlayer", true, false):
		if cand is AnimationPlayer:
			anim_encontrado = cand as AnimationPlayer
			break
	if anim_encontrado != null:
		for anim_loop in [&"Idle", &"Idle_Twitch", &"Walk", &"Chase_Run", &"Idle_Uncanny", &"Stalk_Walk", &"Twitch_Stare"]:
			if anim_encontrado.has_animation(anim_loop):
				anim_encontrado.get_animation(anim_loop).loop_mode = Animation.LOOP_LINEAR
		for anim_unico in [&"Jumpscare", &"Attack_Swipe", &"Spot_Player", &"Stagger_Hurt", &"Lunge_Capture"]:
			if anim_encontrado.has_animation(anim_unico):
				anim_encontrado.get_animation(anim_unico).loop_mode = Animation.LOOP_NONE
	return anim_encontrado


func _tocar_animacao_prioritaria(candidatos: Array[StringName], speed: float = 1.0, apenas_se_diferente: bool = false) -> void:
	if _animador_monstro == null:
		return
	for nome_anim in candidatos:
		if _animador_monstro.has_animation(nome_anim):
			if not apenas_se_diferente or _animador_monstro.current_animation != nome_anim:
				_animador_monstro.play(nome_anim)
			_animador_monstro.speed_scale = speed
			return


func _normalizar_escala_e_chao_monstro() -> void:
	if _modelo_monstro_pivot == null:
		return

	var min_y := INF
	var max_y := -INF
	var achou_malha := false

	for no in _modelo_monstro_pivot.find_children("*", "MeshInstance3D", true, false):
		var mi := no as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var aabb := mi.get_aabb()
		if aabb.size.y > 0.001:
			achou_malha = true
			min_y = minf(min_y, aabb.position.y)
			max_y = maxf(max_y, aabb.end.y)

	var fator_escala := ESCALA_MONSTRO_FALLBACK
	if achou_malha and max_y > min_y:
		var altura_bruta := max_y - min_y
		fator_escala = clampf(ALTURA_MONSTRO_HUMANA_M / altura_bruta, 0.05, 3.0)
		altura_monstro_normalizada = altura_bruta * fator_escala
		_modelo_monstro_pivot.position = Vector3(0.0, -min_y * fator_escala, 0.0)
	else:
		altura_monstro_normalizada = ALTURA_MONSTRO_HUMANA_M
		_modelo_monstro_pivot.position = Vector3.ZERO

	_modelo_monstro_pivot.scale = Vector3.ONE * fator_escala
	escala_monstro_aplicada = _modelo_monstro_pivot.scale


func _desativar_scripts_e_processos_monstro(raiz: Node) -> void:
	if raiz == null or not is_instance_valid(raiz):
		return
	if not (raiz is AnimationPlayer) and not (raiz is Skeleton3D):
		raiz.set_process(false)
		raiz.set_physics_process(false)
		raiz.set_process_input(false)
		raiz.set_process_unhandled_input(false)
	if raiz is CollisionShape3D:
		(raiz as CollisionShape3D).disabled = true
	elif raiz is CollisionPolygon3D:
		(raiz as CollisionPolygon3D).disabled = true
	elif raiz is CollisionObject3D:
		var col_obj := raiz as CollisionObject3D
		col_obj.collision_layer = 0
		col_obj.collision_mask = 0
	for filho in raiz.get_children():
		if not (filho is AnimationPlayer) and filho.get_script() != null:
			filho.set_script(null)
		_desativar_scripts_e_processos_monstro(filho)


func _preparar_monstro_oculto_no_quintal() -> void:
	_garantir_estrutura_monstro()
	if _monstro_pivot == null:
		return

	var pos_fora := _calcular_pos_spawn_quintal()
	_monstro_pivot.global_position = pos_fora
	_monstro_pivot.visible = false
	_monstro_pivot.process_mode = Node.PROCESS_MODE_DISABLED


func _revelar_monstro_no_quintal() -> void:
	_garantir_estrutura_monstro()
	if _monstro_pivot == null:
		return

	var pos_spawn := _calcular_pos_spawn_quintal()
	_monstro_pivot.global_position = pos_spawn
	_monstro_pivot.process_mode = Node.PROCESS_MODE_INHERIT
	_monstro_pivot.visible = true

	var player := _obter_player()
	if player != null:
		_olhar_monstro_para(player.global_position)

	_tocar_animacao_prioritaria([&"Idle_Twitch", &"Idle", &"Twitch_Stare", &"Idle_Uncanny"], 1.0)


func _calcular_pos_spawn_quintal() -> Vector3:
	var pos_porta := _obter_posicao_porta_entrada()
	var pos_armadilha := _obter_posicao_armadilha()
	var dir_quintal := Vector3(pos_armadilha.x - pos_porta.x, 0.0, pos_armadilha.z - pos_porta.z)
	if dir_quintal.length_squared() < 0.04 or dir_quintal.z <= 0.1:
		dir_quintal = Vector3(-0.18, 0.0, 1.0)
	dir_quintal = dir_quintal.normalized()

	var pos_spawn := Vector3(pos_porta.x, 0.0, pos_porta.z) + dir_quintal * DISTANCIA_SPAWN_QUINTAL
	pos_spawn.x = clampf(pos_spawn.x, 18.0, 35.0)
	pos_spawn.z = clampf(pos_spawn.z, 19.0, 29.0)
	pos_spawn.y = ALTURA_CHAO_QUINTAL
	return pos_spawn


func _olhar_monstro_para(alvo_mundo: Vector3) -> void:
	if _monstro_pivot == null:
		return
	var alvo_plano := Vector3(alvo_mundo.x, _monstro_pivot.global_position.y, alvo_mundo.z)
	if alvo_plano.distance_to(_monstro_pivot.global_position) > 0.05:
		_monstro_pivot.look_at(alvo_plano, Vector3.UP)
		_monstro_pivot.rotate_y(PI)
		_monstro_pivot.rotation.x = 0.0
		_monstro_pivot.rotation.z = 0.0


func _calcular_dot_para_monstro(player: Node3D) -> float:
	if player == null or _monstro_pivot == null:
		return 0.0
	var origem := player.global_position + Vector3(0.0, 1.5, 0.0)
	var frente := -player.global_transform.basis.z.normalized()
	if player.camera != null:
		origem = player.camera.global_position
		frente = -player.camera.global_transform.basis.z.normalized()
	var alvo := _monstro_pivot.global_position + Vector3(0.0, altura_monstro_normalizada * 0.72, 0.0)
	return frente.dot((alvo - origem).normalized())


func _direcionar_camera_jogador_ao_monstro(player: Node3D, peso: float) -> void:
	if player == null or _monstro_pivot == null:
		return
	var dir := _monstro_pivot.global_position - player.global_position
	var dir_xz := Vector2(dir.x, dir.z)
	if dir_xz.length_squared() > 0.001:
		var yaw_alvo := atan2(-dir.x, -dir.z)
		player.rotation.y = lerp_angle(player.rotation.y, yaw_alvo, clampf(peso, 0.0, 1.0))
	if player.camera != null:
		var cam := player.camera as Camera3D
		if cam != null:
			var alvo_y := _monstro_pivot.global_position.y + altura_monstro_normalizada * 0.78
			var cam_y := cam.global_position.y if cam.is_inside_tree() else (player.global_position.y + 1.65)
			var pitch_alvo := clampf(atan2(alvo_y - cam_y, maxf(0.35, dir_xz.length())), -0.5, 0.75)
			var novo_pitch := lerpf(cam.rotation.x, pitch_alvo, clampf(peso, 0.0, 1.0))
			cam.rotation.x = novo_pitch
			if "rotacao_x_camera" in player:
				player.rotacao_x_camera = novo_pitch


func _garantir_luz_captura_monstro(player: Node3D) -> void:
	var raiz := get_tree().current_scene if get_tree() != null else null
	if raiz == null or _monstro_pivot == null:
		return
	if _luz_captura_monstro == null or not is_instance_valid(_luz_captura_monstro):
		_luz_captura_monstro = OmniLight3D.new()
		_luz_captura_monstro.name = "LuzCapturaMadrugadaDia2"
		_luz_captura_monstro.light_color = Color(0.95, 0.88, 0.82, 1.0)
		_luz_captura_monstro.light_energy = 2.6
		_luz_captura_monstro.omni_range = 5.5
		_luz_captura_monstro.omni_attenuation = 1.2
		_luz_captura_monstro.shadow_enabled = false
		raiz.add_child(_luz_captura_monstro)

	var dir_p := Vector3(0.0, 0.0, 1.0)
	if player != null:
		var delta_xz := Vector3(
			player.global_position.x - _monstro_pivot.global_position.x,
			0.0,
			player.global_position.z - _monstro_pivot.global_position.z
		)
		if delta_xz.length_squared() > 0.001:
			dir_p = delta_xz.normalized()
	_luz_captura_monstro.global_position = _monstro_pivot.global_position + dir_p * 0.65 + Vector3(0.0, altura_monstro_normalizada * 0.78, 0.0)
	_luz_captura_monstro.visible = true


func _remover_luz_captura_monstro() -> void:
	if _luz_captura_monstro != null and is_instance_valid(_luz_captura_monstro):
		_luz_captura_monstro.queue_free()
	_luz_captura_monstro = null


func _garantir_luz_brasa_entrada() -> void:
	var raiz := get_tree().current_scene if get_tree() != null else null
	if raiz == null:
		return
	if _luz_brasa_entrada == null or not is_instance_valid(_luz_brasa_entrada):
		_luz_brasa_entrada = OmniLight3D.new()
		_luz_brasa_entrada.name = "LuzBrasaFrestaEntradaDia2"
		_luz_brasa_entrada.light_color = Color(1.0, 0.45, 0.16, 1.0)
		_luz_brasa_entrada.light_energy = 0.72
		_luz_brasa_entrada.omni_range = 4.6
		_luz_brasa_entrada.omni_attenuation = 1.35
		_luz_brasa_entrada.shadow_enabled = false
		raiz.add_child(_luz_brasa_entrada)
	var pos_porta := _obter_posicao_porta_entrada()
	_luz_brasa_entrada.global_position = Vector3(pos_porta.x + 0.35, 1.45, pos_porta.z - 0.15)
	_luz_brasa_entrada.visible = true


func _garantir_guia_esconderijo_quarto() -> void:
	var raiz := get_tree().current_scene if get_tree() != null else null
	if raiz == null:
		return
	if _luz_fresta_esconderijo == null or not is_instance_valid(_luz_fresta_esconderijo):
		_luz_fresta_esconderijo = OmniLight3D.new()
		_luz_fresta_esconderijo.name = "LuzFrestaEsconderijoDia2"
		_luz_fresta_esconderijo.light_color = Color(0.58, 0.74, 0.98, 1.0)
		_luz_fresta_esconderijo.light_energy = 0.85
		_luz_fresta_esconderijo.omni_range = 3.5
		_luz_fresta_esconderijo.omni_attenuation = 1.4
		_luz_fresta_esconderijo.shadow_enabled = false
		raiz.add_child(_luz_fresta_esconderijo)
	var pos_esc := _obter_posicao_esconderijo()
	_luz_fresta_esconderijo.global_position = Vector3(pos_esc.x + 0.25, 2.05, pos_esc.z + 0.10)
	_luz_fresta_esconderijo.visible = true


func _remover_luzes_diegeticas() -> void:
	if _luz_brasa_entrada != null and is_instance_valid(_luz_brasa_entrada):
		_luz_brasa_entrada.queue_free()
	_luz_brasa_entrada = null
	if _luz_fresta_esconderijo != null and is_instance_valid(_luz_fresta_esconderijo):
		_luz_fresta_esconderijo.queue_free()
	_luz_fresta_esconderijo = null


func _destruir_instancia_monstro() -> void:
	if _monstro_pivot != null and is_instance_valid(_monstro_pivot):
		_monstro_pivot.queue_free()
	_monstro_pivot = null
	_modelo_monstro_pivot = null
	_animador_monstro = null


func _garantir_audio_armadilha_2d() -> void:
	if _audio_armadilha_2d != null and is_instance_valid(_audio_armadilha_2d):
		return
	_audio_armadilha_2d = AudioStreamPlayer.new()
	_audio_armadilha_2d.name = "AudioArmadilhaUrso2D"
	_audio_armadilha_2d.volume_db = -1.0
	_audio_armadilha_2d.bus = BancoAudioDelusio.resolver_bus(&"SFX")
	var recurso: Resource = SOM_ARMADILHA_URSO_PRELOAD
	if recurso == null and ResourceLoader.exists(CAMINHO_SOM_ARMADILHA_URSO):
		recurso = load(CAMINHO_SOM_ARMADILHA_URSO)
	if recurso is AudioStream:
		var stream_carregado := recurso as AudioStream
		if "loop" in stream_carregado and bool(stream_carregado.get("loop")):
			stream_carregado.set("loop", false)
		_audio_armadilha_2d.stream = stream_carregado
	add_child(_audio_armadilha_2d)


func _tocar_armadilha_urso_2d() -> void:
	_garantir_audio_armadilha_2d()
	if _audio_armadilha_2d == null or not is_inside_tree():
		return
	if _audio_armadilha_2d.stream != null and "loop" in _audio_armadilha_2d.stream:
		_audio_armadilha_2d.stream.set("loop", false)
	if _audio_armadilha_2d.playing:
		_audio_armadilha_2d.stop()
	_audio_armadilha_2d.play()


func _garantir_audio_respiracao_contida() -> void:
	if _audio_respiracao_contida != null and is_instance_valid(_audio_respiracao_contida):
		return
	_audio_respiracao_contida = AudioStreamPlayer.new()
	_audio_respiracao_contida.name = "AudioRespiracaoContidaDia2"
	_audio_respiracao_contida.volume_db = -13.5
	_audio_respiracao_contida.bus = BancoAudioDelusio.resolver_bus(&"SFX")
	_audio_respiracao_contida.stream = _sintetizar_respiracao_contida_wav()
	add_child(_audio_respiracao_contida)


func _sintetizar_respiracao_contida_wav() -> AudioStreamWAV:
	var mix_rate := 16000
	var duracao := 2.4
	var total := int(duracao * float(mix_rate))
	var dados := PackedByteArray()
	dados.resize(total * 2)
	var filtro := 0.0
	var seed_val := 19991
	for i in range(total):
		seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
		var white := (float(seed_val) / 1073741824.0) - 1.0
		filtro = lerpf(filtro, white, 0.08)
		var t := float(i) / float(mix_rate)
		var ciclo := fmod(t, 2.4) / 2.4
		var env := sin(ciclo * PI) * 0.55 if ciclo < 0.72 else 0.04
		var sample := clampf(filtro * env * 0.35, -1.0, 1.0)
		dados.encode_s16(i * 2, int(sample * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = mix_rate
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total
	wav.data = dados
	return wav


func _atualizar_respiracao_contida(tocar: bool) -> void:
	_garantir_audio_respiracao_contida()
	if _audio_respiracao_contida == null:
		return
	if tocar:
		if not _audio_respiracao_contida.playing and DisplayServer.get_name() != "headless" and is_inside_tree():
			_audio_respiracao_contida.play()
	else:
		if _audio_respiracao_contida.playing:
			_audio_respiracao_contida.stop()


func _configurar_lareira_brasa_fraca(ativo: bool) -> void:
	if get_tree() == null:
		return
	for node in get_tree().get_nodes_in_group("lareiras"):
		if node == null or not is_instance_valid(node):
			continue
		if ativo:
			if "lareira_acesa" in node and not node.lareira_acesa and node.has_method("_aplicar_estado_fogo"):
				node.lareira_acesa = true
				node._aplicar_estado_fogo(true)
		if node.has_method("definir_modo_brasa_fraca"):
			node.definir_modo_brasa_fraca(ativo)


func _preparar_armadilha_quintal_disparada() -> void:
	var ponto := _obter_no_grupo("ponto_armadilha_urso")
	if ponto != null and ponto.has_method("preparar_inspecao_arrebentada_madrugada"):
		ponto.preparar_inspecao_arrebentada_madrugada()
		if "modo_inspecao_madrugada" in ponto:
			ponto.modo_inspecao_madrugada = false


func _eh_porta_interna_casa(node: Node) -> bool:
	if node == null:
		return false
	if node.has_method("eh_porta_interna"):
		return bool(node.eh_porta_interna())
	var ctx := node.name.to_lower()
	if node.get_parent() != null:
		ctx += " " + node.get_parent().name.to_lower()
	return ("quarto" in ctx) or ("banheiro" in ctx) or ("001" in ctx)


func _definir_portas_bloqueadas(bloquear: bool) -> void:
	if get_tree() == null:
		return
	for node in get_tree().get_nodes_in_group("portas"):
		if node == null or not is_instance_valid(node):
			continue
		if _eh_porta_interna_casa(node):
			if "bloqueada" in node:
				node.bloqueada = false
			continue
		if "bloqueada" in node:
			node.bloqueada = bloquear
		if "mensagem_bloqueio" in node:
			node.mensagem_bloqueio = "A tranca não vai segurar!" if bloquear else "Preciso ouvir o rádio antes de sair."


func _obter_casa_controlador() -> Node3D:
	return _obter_no_grupo("casa_controlador")


func _obter_porta_principal() -> Node3D:
	if GameManager.instance != null and GameManager.instance.has_method("_obter_porta_principal"):
		var principal := GameManager.instance._obter_porta_principal()
		if principal is Node3D:
			return principal as Node3D
	return _obter_no_grupo("portas")


func _obter_porta_quarto() -> Node3D:
	if get_tree() == null:
		return null
	for node in get_tree().get_nodes_in_group("portas"):
		if node == null or not is_instance_valid(node):
			continue
		var ctx := node.name.to_lower()
		if node.get_parent() != null:
			ctx += " " + node.get_parent().name.to_lower()
		if "quarto" in ctx:
			return node as Node3D
	return null


func _obter_posicao_porta_quarto() -> Vector3:
	var pq := _obter_porta_quarto()
	return pq.global_position if pq != null else POS_PORTA_QUARTO_FALLBACK


func _obter_posicao_esconderijo() -> Vector3:
	if zona_esconderijo_madrugada != null and is_instance_valid(zona_esconderijo_madrugada):
		return zona_esconderijo_madrugada.global_position
	return POS_ESCONDERIJO_FALLBACK


func _ponto_esta_dentro_casa(pos: Vector3) -> bool:
	var casa := _obter_casa_controlador()
	if casa != null and casa.has_method("esta_desaparecida_madrugada") and bool(casa.esta_desaparecida_madrugada()):
		return false
	if casa != null and casa.has_method("contem_ponto_interno"):
		return casa.contem_ponto_interno(pos)
	return pos.x >= 22.8 and pos.x <= 34.4 and pos.z >= 1.6 and pos.z <= 10.45 and pos.y >= 0.3 and pos.y <= 5.0


func _jogador_esta_no_quintal(player: Node3D) -> bool:
	if player == null:
		return false
	if not _ponto_esta_dentro_casa(player.global_position):
		return true
	var porta := _obter_porta_principal()
	if porta != null and player.global_position.z >= porta.global_position.z + 0.25:
		return true
	return false


func _jogador_entrou_na_casa(player: Node3D) -> bool:
	if player == null:
		return false
	if zona_sala_madrugada != null and is_instance_valid(zona_sala_madrugada) and zona_sala_madrugada.overlaps_body(player):
		return true
	var porta := _obter_porta_principal()
	var limite_z := porta.global_position.z - 0.35 if porta != null else 10.25
	return _ponto_esta_dentro_casa(player.global_position) and player.global_position.z <= limite_z


func _obter_posicao_armadilha() -> Vector3:
	var ponto := _obter_no_grupo("ponto_armadilha_urso")
	return ponto.global_position if ponto != null else POS_ARMADILHA_FALLBACK


func _obter_posicao_porta_entrada() -> Vector3:
	var porta := _obter_porta_principal()
	return porta.global_position if porta != null else POS_PORTA_EXTERNA_FALLBACK


func _distancia_horizontal(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _tocar_sfx_2d(id_sfx: StringName, volume_db: float, escala_pitch: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var ap := BancoAudioDelusio.tocar_2d(self, id_sfx, volume_db, 0.0)
	if ap != null:
		ap.pitch_scale = escala_pitch


func _tocar_sfx_3d(id_sfx: StringName, pos: Vector3, volume_db: float, alcance_m: float = 18.0, escala_pitch: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var ap := BancoAudioDelusio.tocar_3d(self, id_sfx, pos, volume_db, alcance_m, 0.0)
	if ap != null:
		ap.pitch_scale = escala_pitch


func _garantir_overlay_fade() -> void:
	if _camada_fade == null:
		_camada_fade = CanvasLayer.new()
		_camada_fade.name = "FadeMadrugadaDia2Layer"
		_camada_fade.layer = 115
		add_child(_camada_fade)

	if _overlay_preto == null:
		_overlay_preto = ColorRect.new()
		_overlay_preto.name = "OverlayPretoMadrugadaDia2"
		_overlay_preto.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_overlay_preto.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay_preto.color = Color(0.0, 0.0, 0.0, 0.0)
		_overlay_preto.visible = false
		_camada_fade.add_child(_overlay_preto)


func _matar_tween_fade() -> void:
	if _tween_fade != null and _tween_fade.is_valid():
		_tween_fade.kill()
	_tween_fade = null


func _definir_opacidade_fade(alpha: float) -> void:
	if _overlay_preto == null:
		return
	_overlay_preto.color = Color(0.0, 0.0, 0.0, clampf(alpha, 0.0, 1.0))
	_overlay_preto.visible = alpha > 0.001


func _obter_player() -> Node3D:
	return _obter_no_grupo("player")


func _obter_hud() -> Node:
	if get_tree() == null:
		return null
	var por_grupo := get_tree().get_first_node_in_group("hud_principal")
	if por_grupo == null:
		por_grupo = get_tree().get_first_node_in_group("hud")
	if por_grupo != null:
		return por_grupo
	if get_tree().current_scene != null:
		return get_tree().current_scene.get_node_or_null("Hud")
	return null


func _obter_no_grupo(grupo: String) -> Node3D:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group(grupo) as Node3D
