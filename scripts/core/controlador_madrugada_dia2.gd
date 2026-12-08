class_name ControladorMadrugadaDia2
extends Node

## Controla a sequência silenciosa e perturbadora da Madrugada do Dia 2:
## ACORDOU_QUARTO -> OLHOU_MONSTRO -> VOLTAR_E_DORMIR -> ENCERRANDO_SONO.
## O monstro permanece parado no quintal observando em silêncio (sem perseguição nem jumpscare).

enum Etapa {
	DORMINDO,
	ACORDOU_QUARTO,
	OLHOU_MONSTRO,
	VOLTAR_E_DORMIR,
	ENCERRANDO_SONO
}

const ALTURA_MONSTRO_HUMANA_M: float = 4.8
const ESCALA_MONSTRO_FALLBACK: float = 2.087
const CENA_MONSTRO_SOL_DIA2: PackedScene = preload("res://assets/monstroCabeçaDeSol/monstro_estrela_dread.glb")
const ALTURA_CHAO_QUINTAL: float = 0.57

const DISTANCIA_SPAWN_QUINTAL: float = 12.5
const DISTANCIA_MINIMA_JOGADOR_MONSTRO_M: float = 7.5
const DOT_ENCARAR_MONSTRO: float = 0.82
const DISTANCIA_MAX_OLHAR_MONSTRO: float = 22.0
const TEMPO_MINIMO_ENCARAR_MONSTRO: float = 0.60
const VELOCIDADE_ROTACAO_OLHAR_MONSTRO: float = 1.4

const DURACAO_FADE_SONO_S: float = 1.0
const DURACAO_SONO_PRETA_S: float = 2.0

const POS_ARMADILHA_FALLBACK: Vector3 = Vector3(26.2, 0.562, 13.8)
const POS_PORTA_EXTERNA_FALLBACK: Vector3 = Vector3(28.47, 1.72, 10.61)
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
var viu_monstro: bool = false
var porta_fechada_pos_encontro: bool = false
var mensagem_canto_exibida: bool = false
var ultimo_dot_monstro: float = 0.0

var _transicionando_dormindo: bool = false
var _encerrando_disparado: bool = false

var _camada_fade: CanvasLayer = null
var _overlay_preto: ColorRect = null
var _audio_armadilha_2d: AudioStreamPlayer = null
var _audio_zumbido_analog: AudioStreamPlayer = null
var _audio_sono_relogio: AudioStreamPlayer = null
var _tween_fade: Tween = null

var _monstro_pivot: Node3D = null
var _modelo_monstro_pivot: Node3D = null
var _animador_monstro: AnimationPlayer = null
var _barreira_aproximacao: StaticBody3D = null
var _barreira_shape: CollisionShape3D = null

var _tempo_olhando_monstro: float = 0.0
var _subetapa_sono: int = 0
var _timer_sono: float = 0.0


func _ready() -> void:
	add_to_group("controlador_madrugada_dia2")
	restaurar_casa_se_oculta()
	_garantir_audio_armadilha_2d()
	_garantir_audio_zumbido_analog()
	_garantir_audio_sono_relogio()
	BancoAudioDelusio.precarregar_sfx([
		&"passo_terra",
		&"passo_madeira",
		&"porta_abrir",
		&"porta_fechar",
		&"radio_estatica",
		&"silhueta_presenca",
		&"cama_dormir",
		&"lanterna_desligar"
	])
	set_process(false)


func _exit_tree() -> void:
	for ap in [_audio_armadilha_2d, _audio_zumbido_analog, _audio_sono_relogio]:
		if ap != null and is_instance_valid(ap):
			ap.stop()
			ap.stream = null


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
		gerente.horario_atual = 2 # EstadoDia.NOITE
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

	# Todas as portas destrancadas; entrada fechada para saída manual até o quintal
	_definir_portas_bloqueadas(false)
	var porta_principal := _obter_porta_principal()
	if porta_principal != null and porta_principal.has_method("definir_aberta_instantaneo"):
		porta_principal.definir_aberta_instantaneo(false)

	_configurar_lareira_brasa_fraca(true)
	_preparar_armadilha_quintal_disparada()
	_posicionar_monstro_parado_no_quintal()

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
		if hud.has_method("definir_mensagem_canto_madrugada"):
			hud.definir_mensagem_canto_madrugada("", false)

	if gerente != null:
		gerente.atualizar_hud()
		if gerente.has_method("_atualizar_raio_localizador"):
			gerente._atualizar_raio_localizador()


func _process(delta: float) -> void:
	if not is_processing():
		return

	tempo_na_etapa += delta

	match etapa_atual:
		Etapa.DORMINDO:
			return
		Etapa.ACORDOU_QUARTO:
			_processar_acordou_quarto(delta)
		Etapa.OLHOU_MONSTRO:
			_processar_olhou_monstro(delta)
		Etapa.VOLTAR_E_DORMIR:
			_processar_voltar_e_dormir(delta)
		Etapa.ENCERRANDO_SONO:
			_processar_encerramento_sono(delta)


func _processar_acordou_quarto(delta: float) -> void:
	if not pensamento_acordar_exibido and tempo_na_etapa >= 1.2:
		pensamento_acordar_exibido = true
		if GameManager.instance != null and GameManager.instance.has_method("mostrar_pensamento"):
			GameManager.instance.mostrar_pensamento("A armadilha disparou lá fora...", 4.0, true)

	var player := _obter_player()
	if player == null:
		return
	_acompanhar_olhar_monstro(player, delta)
	_impedir_aproximacao_monstro(player)

	if tempo_na_etapa < 0.20:
		return

	var cruzou_para_quintal := _jogador_esta_no_quintal(player)
	var porta_principal := _obter_porta_principal()
	var porta_aberta_na_saida := (
		porta_principal != null
		and bool(porta_principal.get("esta_aberta"))
		and _distancia_horizontal(player.global_position, porta_principal.global_position) <= 2.4
	)
	if cruzou_para_quintal or porta_aberta_na_saida:
		etapa_atual = Etapa.OLHOU_MONSTRO
		tempo_na_etapa = 0.0
		_tempo_olhando_monstro = 0.0


func _processar_olhou_monstro(delta: float) -> void:
	var player := _obter_player()
	if player == null or _monstro_pivot == null:
		return

	_acompanhar_olhar_monstro(player, delta)
	_impedir_aproximacao_monstro(player)

	if viu_monstro:
		return

	if not _jogador_esta_no_quintal(player):
		_tempo_olhando_monstro = maxf(0.0, _tempo_olhando_monstro - delta)
		return

	var dist := _distancia_horizontal(player.global_position, _monstro_pivot.global_position)
	var dot_cam := _calcular_dot_para_monstro(player)
	ultimo_dot_monstro = dot_cam

	if dot_cam > DOT_ENCARAR_MONSTRO and dist <= DISTANCIA_MAX_OLHAR_MONSTRO and _tem_linha_de_visao_monstro(player):
		_tempo_olhando_monstro += delta
		if _tempo_olhando_monstro >= TEMPO_MINIMO_ENCARAR_MONSTRO:
			_ativar_encontro_silencioso()
	else:
		_tempo_olhando_monstro = maxf(0.0, _tempo_olhando_monstro - delta * 0.5)


func _ativar_encontro_silencioso() -> void:
	if viu_monstro:
		return

	viu_monstro = true
	mensagem_canto_exibida = true
	etapa_atual = Etapa.VOLTAR_E_DORMIR
	tempo_na_etapa = 0.0

	_tocar_zumbido_analog_sutil()
	var hud := _obter_hud()
	if hud != null and hud.has_method("definir_mensagem_canto_madrugada"):
		hud.definir_mensagem_canto_madrugada("vá dormir", true)


func _processar_voltar_e_dormir(delta: float) -> void:
	var player := _obter_player()
	if player == null:
		return

	if _monstro_pivot != null and is_instance_valid(_monstro_pivot) and _monstro_pivot.visible:
		_acompanhar_olhar_monstro(player, delta)
		_impedir_aproximacao_monstro(player)

	# Fallback caso a porta principal tenha sido fechada após o jogador entrar em casa
	if viu_monstro and not porta_fechada_pos_encontro and _jogador_lado_interno_porta(player):
		var porta_principal := _obter_porta_principal()
		if porta_principal != null and not bool(porta_principal.get("esta_aberta")) and not bool(porta_principal.get("animando")):
			notificar_porta_fechada_madrugada(porta_principal)


func notificar_porta_fechada_madrugada(porta: Node = null) -> void:
	if not viu_monstro or porta_fechada_pos_encontro:
		return
	if porta != null and _eh_porta_interna_casa(porta):
		return

	var porta_principal := _obter_porta_principal()
	if porta_principal != null and bool(porta_principal.get("esta_aberta")):
		return

	var player := _obter_player()
	if player != null and not _jogador_lado_interno_porta(player):
		return

	porta_fechada_pos_encontro = true
	_ocultar_monstro_quintal()


func tentar_dormir_pela_cama() -> void:
	if etapa_atual == Etapa.ENCERRANDO_SONO:
		return

	if not viu_monstro:
		if GameManager.instance != null and GameManager.instance.has_method("mostrar_pensamento"):
			GameManager.instance.mostrar_pensamento("Não dá para voltar a dormir agora... preciso ver o que aconteceu lá fora!", 3.2, true)
		return

	var porta_principal := _obter_porta_principal()
	var porta_aberta := porta_principal != null and bool(porta_principal.get("esta_aberta"))
	if not porta_fechada_pos_encontro or porta_aberta:
		if GameManager.instance != null and GameManager.instance.has_method("mostrar_pensamento"):
			GameManager.instance.mostrar_pensamento("A porta ainda está aberta... preciso fechá-la antes de deitar.", 3.5, true)
		return

	iniciar_encerramento_sono()


func iniciar_encerramento_sono() -> void:
	if etapa_atual == Etapa.ENCERRANDO_SONO:
		return

	etapa_atual = Etapa.ENCERRANDO_SONO
	tempo_na_etapa = 0.0
	captura_concluida = true
	_subetapa_sono = 1
	_timer_sono = 0.0

	_ocultar_monstro_quintal()
	_parar_zumbido_analog_sutil()

	var hud := _obter_hud()
	if hud != null:
		if hud.has_method("definir_mensagem_canto_madrugada"):
			hud.definir_mensagem_canto_madrugada("", false)
		if hud.has_method("limpar_pensamentos_madrugada"):
			hud.limpar_pensamentos_madrugada()

	var player := _obter_player()
	if player != null:
		player.velocity = Vector3.ZERO
		if player.has_method("definir_controle_travado"):
			player.definir_controle_travado(true)

	_tocar_som_sono_e_relogio()
	_garantir_overlay_fade()
	_matar_tween_fade()

	if DisplayServer.get_name() == "headless":
		_definir_opacidade_fade(1.0)
	elif _overlay_preto != null:
		_overlay_preto.visible = true
		_overlay_preto.color = Color(0.0, 0.0, 0.0, 0.0)
		_tween_fade = create_tween()
		_tween_fade.tween_property(_overlay_preto, "color:a", 1.0, DURACAO_FADE_SONO_S).set_trans(Tween.TRANS_SINE)


func _processar_encerramento_sono(delta: float) -> void:
	if etapa_atual != Etapa.ENCERRANDO_SONO:
		return

	_timer_sono += delta
	if _subetapa_sono == 1:
		if _timer_sono >= DURACAO_FADE_SONO_S:
			_subetapa_sono = 2
			_timer_sono = 0.0
			_definir_opacidade_fade(1.0)
	elif _subetapa_sono == 2:
		if _timer_sono >= DURACAO_SONO_PRETA_S:
			_disparar_tela_final_demo()


func _disparar_tela_final_demo() -> void:
	if _encerrando_disparado:
		return
	_encerrando_disparado = true
	set_process(false)
	_parar_som_sono_e_relogio()

	var gerente := GameManager.instance
	if gerente != null and gerente.has_method("executar_encerramento_demo_madrugada_dia2"):
		gerente.executar_encerramento_demo_madrugada_dia2()


func limpar_para_fim_demo() -> void:
	_encerrando_disparado = true
	_transicionando_dormindo = false
	etapa_atual = Etapa.DORMINDO
	set_process(false)
	_parar_zumbido_analog_sutil()
	_parar_som_sono_e_relogio()
	_destruir_instancia_monstro()
	_configurar_lareira_brasa_fraca(false)

	var hud := _obter_hud()
	if hud != null:
		if hud.has_method("definir_alerta_urgente_madrugada"):
			hud.definir_alerta_urgente_madrugada("", false)
		if hud.has_method("definir_mensagem_canto_madrugada"):
			hud.definir_mensagem_canto_madrugada("", false)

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
	_parar_zumbido_analog_sutil()
	_parar_som_sono_e_relogio()
	_destruir_instancia_monstro()
	restaurar_casa_se_oculta()

	if limpar_fade:
		_matar_tween_fade()
		_definir_opacidade_fade(0.0)

	var hud := _obter_hud()
	if hud != null:
		if hud.has_method("definir_alerta_urgente_madrugada"):
			hud.definir_alerta_urgente_madrugada("", false)
		if hud.has_method("definir_mensagem_canto_madrugada"):
			hud.definir_mensagem_canto_madrugada("", false)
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

	if GameManager.instance != null:
		GameManager.instance.evento_madrugada_dia2_ativo = false
		GameManager.instance.evento_madrugada_ativo = false


func _resetar_contadores_diagnostico() -> void:
	tempo_na_etapa = 0.0
	captura_concluida = false
	armadilha_estalou_silenciosa = false
	pensamento_acordar_exibido = false
	viu_monstro = false
	porta_fechada_pos_encontro = false
	mensagem_canto_exibida = false
	ultimo_dot_monstro = 0.0
	_encerrando_disparado = false
	_tempo_olhando_monstro = 0.0
	_subetapa_sono = 0
	_timer_sono = 0.0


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

	_animador_monstro = _montar_monstro_no_pivo(_modelo_monstro_pivot)
	if _animador_monstro == null:
		_animador_monstro = RondanteAnimador.montar_no_pivo(_modelo_monstro_pivot)
	_normalizar_escala_e_chao_monstro()
	_desativar_scripts_e_processos_monstro(_monstro_pivot)
	_garantir_barreira_aproximacao_monstro()

	if _animador_monstro != null:
		_animador_monstro.stop()


func _montar_monstro_no_pivo(pivo: Node3D) -> AnimationPlayer:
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
		for anim_loop in [&"Idle_Twitch", &"Idle", &"Twitch_Stare", &"Idle_Uncanny"]:
			if anim_encontrado.has_animation(anim_loop):
				anim_encontrado.get_animation(anim_loop).loop_mode = Animation.LOOP_LINEAR
	return anim_encontrado


func _tocar_animacao_parado_encarando() -> void:
	if _animador_monstro == null:
		return
	for nome_anim in [&"Idle_Twitch", &"Idle", &"Twitch_Stare", &"Idle_Uncanny"]:
		if _animador_monstro.has_animation(nome_anim):
			_animador_monstro.play(nome_anim)
			_animador_monstro.speed_scale = 0.85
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
		fator_escala = clampf(ALTURA_MONSTRO_HUMANA_M / altura_bruta, 0.05, 4.0)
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


func _posicionar_monstro_parado_no_quintal() -> void:
	_garantir_estrutura_monstro()
	if _monstro_pivot == null:
		return

	var pos_spawn := _calcular_pos_spawn_quintal()
	_monstro_pivot.global_position = pos_spawn
	_monstro_pivot.process_mode = Node.PROCESS_MODE_INHERIT
	_monstro_pivot.visible = true
	if _barreira_shape != null and is_instance_valid(_barreira_shape):
		_barreira_shape.disabled = false

	var player := _obter_player()
	if player != null:
		_olhar_monstro_para(player.global_position)
	else:
		_olhar_monstro_para(_obter_posicao_porta_entrada())

	_tocar_animacao_parado_encarando()


func _ocultar_monstro_quintal() -> void:
	if _monstro_pivot == null or not is_instance_valid(_monstro_pivot):
		return
	if _barreira_shape != null and is_instance_valid(_barreira_shape):
		_barreira_shape.disabled = true
	_monstro_pivot.visible = false
	_monstro_pivot.process_mode = Node.PROCESS_MODE_DISABLED
	if _animador_monstro != null:
		_animador_monstro.stop()


func _garantir_barreira_aproximacao_monstro() -> void:
	if _monstro_pivot == null or not is_instance_valid(_monstro_pivot):
		return
	if _barreira_aproximacao != null and is_instance_valid(_barreira_aproximacao):
		return
	_barreira_aproximacao = StaticBody3D.new()
	_barreira_aproximacao.name = "BarreiraAproximacaoMonstro"
	_barreira_aproximacao.collision_layer = 1
	_barreira_aproximacao.collision_mask = 0
	_barreira_shape = CollisionShape3D.new()
	_barreira_shape.name = "ColisaoBarreiraMonstro"
	var cil := CylinderShape3D.new()
	cil.radius = DISTANCIA_MINIMA_JOGADOR_MONSTRO_M
	cil.height = 6.0
	_barreira_shape.shape = cil
	_barreira_shape.position = Vector3(0.0, 2.5, 0.0)
	_barreira_shape.disabled = false
	_barreira_aproximacao.add_child(_barreira_shape)
	_monstro_pivot.add_child(_barreira_aproximacao)


func _impedir_aproximacao_monstro(player: Node3D) -> void:
	if player == null or _monstro_pivot == null or not _monstro_pivot.visible:
		return
	var delta_xz := Vector3(
		player.global_position.x - _monstro_pivot.global_position.x,
		0.0,
		player.global_position.z - _monstro_pivot.global_position.z
	)
	var dist := delta_xz.length()
	if dist >= DISTANCIA_MINIMA_JOGADOR_MONSTRO_M:
		return
	var dir_fora: Vector3
	if dist > 0.001:
		dir_fora = delta_xz / dist
	else:
		dir_fora = (_obter_posicao_porta_entrada() - _monstro_pivot.global_position)
		dir_fora.y = 0.0
		dir_fora = dir_fora.normalized() if dir_fora.length_squared() > 0.001 else Vector3(0.0, 0.0, -1.0)
	var alvo_pos := _monstro_pivot.global_position + dir_fora * DISTANCIA_MINIMA_JOGADOR_MONSTRO_M
	alvo_pos.y = player.global_position.y
	player.global_position = alvo_pos
	if "velocity" in player:
		var vel: Vector3 = player.get("velocity")
		var comp_entrada := vel.dot(-dir_fora)
		if comp_entrada > 0.0:
			player.set("velocity", vel + dir_fora * comp_entrada)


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


func _acompanhar_olhar_monstro(player: Node3D, delta: float) -> void:
	if player == null or _monstro_pivot == null or not _monstro_pivot.visible:
		return
	var dir := player.global_position - _monstro_pivot.global_position
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		return
	var yaw_alvo := atan2(dir.x, dir.z)
	_monstro_pivot.rotation.y = lerp_angle(_monstro_pivot.rotation.y, yaw_alvo, clampf(delta * VELOCIDADE_ROTACAO_OLHAR_MONSTRO, 0.0, 1.0))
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
	var alvo := _monstro_pivot.global_position + Vector3(0.0, altura_monstro_normalizada * 0.65, 0.0)
	return frente.dot((alvo - origem).normalized())


func _tem_linha_de_visao_monstro(player: Node3D) -> bool:
	if player == null or _monstro_pivot == null or not is_inside_tree():
		return false
	var mundo := get_viewport().get_world_3d() if get_viewport() != null else null
	if mundo == null or mundo.direct_space_state == null:
		return true
	var cam: Camera3D = player.get("camera") as Camera3D
	var origem: Vector3 = cam.global_position if cam != null else (player.global_position + Vector3(0.0, 1.55, 0.0))
	var destino := _monstro_pivot.global_position + Vector3(0.0, altura_monstro_normalizada * 0.65, 0.0)
	var query := PhysicsRayQueryParameters3D.create(origem, destino)
	var excluir: Array[RID] = []
	if player is CollisionObject3D:
		excluir.append((player as CollisionObject3D).get_rid())
	query.exclude = excluir
	query.collide_with_areas = false
	var hit := mundo.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var colisor: Variant = hit.get("collider")
	if colisor is Node and _monstro_pivot.is_ancestor_of(colisor as Node):
		return true
	return false


func _destruir_instancia_monstro() -> void:
	if _monstro_pivot != null and is_instance_valid(_monstro_pivot):
		_monstro_pivot.queue_free()
	_monstro_pivot = null
	_modelo_monstro_pivot = null
	_animador_monstro = null
	_barreira_aproximacao = null
	_barreira_shape = null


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


func _garantir_audio_zumbido_analog() -> void:
	if _audio_zumbido_analog != null and is_instance_valid(_audio_zumbido_analog):
		return
	_audio_zumbido_analog = AudioStreamPlayer.new()
	_audio_zumbido_analog.name = "AudioZumbidoAnalogMadrugada2"
	_audio_zumbido_analog.volume_db = -15.0
	_audio_zumbido_analog.bus = BancoAudioDelusio.resolver_bus(&"SFX")
	_audio_zumbido_analog.stream = _sintetizar_zumbido_analog_wav()
	add_child(_audio_zumbido_analog)


func _sintetizar_zumbido_analog_wav() -> AudioStreamWAV:
	var mix_rate := 16000
	var duracao := 3.0
	var total := int(duracao * float(mix_rate))
	var dados := PackedByteArray()
	dados.resize(total * 2)
	var filtro := 0.0
	var s_rng := 48271
	for i in range(total):
		s_rng = (s_rng * 1103515245 + 12345) & 0x7fffffff
		var white := (float(s_rng) / 1073741824.0) - 1.0
		filtro = lerpf(filtro, white, 0.12)
		var t := float(i) / float(mix_rate)
		var hum := sin(TAU * 56.0 * t) * 0.55 + sin(TAU * 112.0 * t) * 0.18
		var sample := clampf((hum * 0.35 + filtro * 0.18) * 0.45, -1.0, 1.0)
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


func _tocar_zumbido_analog_sutil() -> void:
	_garantir_audio_zumbido_analog()
	if _audio_zumbido_analog != null and not _audio_zumbido_analog.playing and DisplayServer.get_name() != "headless" and is_inside_tree():
		_audio_zumbido_analog.play()


func _parar_zumbido_analog_sutil() -> void:
	if _audio_zumbido_analog != null and is_instance_valid(_audio_zumbido_analog) and _audio_zumbido_analog.playing:
		_audio_zumbido_analog.stop()


func _garantir_audio_sono_relogio() -> void:
	if _audio_sono_relogio != null and is_instance_valid(_audio_sono_relogio):
		return
	_audio_sono_relogio = AudioStreamPlayer.new()
	_audio_sono_relogio.name = "AudioSonoRelogioMadrugada2"
	_audio_sono_relogio.volume_db = -10.5
	_audio_sono_relogio.bus = BancoAudioDelusio.resolver_bus(&"SFX")
	_audio_sono_relogio.stream = _sintetizar_sono_relogio_wav()
	add_child(_audio_sono_relogio)


func _sintetizar_sono_relogio_wav() -> AudioStreamWAV:
	var mix_rate := 16000
	var duracao := 2.0
	var total := int(duracao * float(mix_rate))
	var dados := PackedByteArray()
	dados.resize(total * 2)
	var filtro := 0.0
	var s_rng := 91377
	for i in range(total):
		s_rng = (s_rng * 1103515245 + 12345) & 0x7fffffff
		var white := (float(s_rng) / 1073741824.0) - 1.0
		filtro = lerpf(filtro, white, 0.08)
		var t := float(i) / float(mix_rate)
		var env_resp := sin(fmod(t, 2.0) / 2.0 * PI) * 0.45
		var t_tick := fmod(t, 0.5)
		var tick := 0.0
		if t_tick < 0.028:
			var freq_t := 980.0 if int(t * 2.0) % 2 == 0 else 760.0
			tick = sin(TAU * freq_t * t_tick) * exp(-t_tick * 115.0) * 0.55
		var sample := clampf(filtro * env_resp * 0.30 + tick, -1.0, 1.0)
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


func _tocar_som_sono_e_relogio() -> void:
	_garantir_audio_sono_relogio()
	if _audio_sono_relogio != null and not _audio_sono_relogio.playing and DisplayServer.get_name() != "headless" and is_inside_tree():
		_audio_sono_relogio.play()


func _parar_som_sono_e_relogio() -> void:
	if _audio_sono_relogio != null and is_instance_valid(_audio_sono_relogio) and _audio_sono_relogio.playing:
		_audio_sono_relogio.stop()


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
		if "bloqueada" in node:
			node.bloqueada = false if _eh_porta_interna_casa(node) else bloquear
		if not _eh_porta_interna_casa(node) and "mensagem_bloqueio" in node:
			node.mensagem_bloqueio = "Preciso ouvir o rádio antes de sair."


func _obter_casa_controlador() -> Node3D:
	return _obter_no_grupo("casa_controlador")


func _obter_porta_principal() -> Node3D:
	if GameManager.instance != null and GameManager.instance.has_method("_obter_porta_principal"):
		var principal := GameManager.instance._obter_porta_principal()
		if principal is Node3D:
			return principal as Node3D
	return _obter_no_grupo("portas")


func _ponto_esta_dentro_casa(pos: Vector3) -> bool:
	var casa := _obter_casa_controlador()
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


func _jogador_lado_interno_porta(player: Node3D) -> bool:
	if player == null:
		return false
	if _ponto_esta_dentro_casa(player.global_position):
		return true
	var porta := _obter_porta_principal()
	return porta != null and player.global_position.z <= porta.global_position.z + 0.20


func _obter_posicao_armadilha() -> Vector3:
	var ponto := _obter_no_grupo("ponto_armadilha_urso")
	return ponto.global_position if ponto != null else POS_ARMADILHA_FALLBACK


func _obter_posicao_porta_entrada() -> Vector3:
	var porta := _obter_porta_principal()
	return porta.global_position if porta != null else POS_PORTA_EXTERNA_FALLBACK


func _distancia_horizontal(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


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
