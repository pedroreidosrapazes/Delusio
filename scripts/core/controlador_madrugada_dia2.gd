class_name ControladorMadrugadaDia2
extends Node

## Controla o evento da Madrugada após o Dia 2 com máquina de estados explícita:
## DORMINDO -> ACORDOU_QUARTO -> ENCONTRO_QUINTAL -> INVERSAO_SALA -> CAPTURA_FINAL -> ENCERRANDO -> Dia 3.
## O monstro inicia oculto e congelado lá fora no quintal (escala humana de 2.0m via AABB).

enum Etapa {
	DORMINDO,
	ACORDOU_QUARTO,
	ENCONTRO_QUINTAL,
	INVERSAO_SALA,
	CAPTURA_FINAL,
	ENCERRANDO
}

const ALTURA_MONSTRO_HUMANA_M: float = 2.0
const ESCALA_MONSTRO_FALLBACK: float = 0.228
const ALTURA_CHAO_CASA: float = 0.60
const ALTURA_CHAO_QUINTAL: float = 0.57

const DOT_OLHAR_DIRETO_LUZ: float = 0.85
const DOT_DESVIAR_OLHAR: float = 0.72
const DURACAO_APAGAO_LANTERNA: float = 0.20
const INTERVALO_ENTRE_APAGOES_MIN: float = 2.0
const INTERVALO_ENTRE_APAGOES_MAX: float = 2.6
const COOLDOWN_SALTO_DESVIO: float = 0.72
const DISTANCIA_SPAWN_QUINTAL: float = 13.0
const SALTO_APROXIMACAO_QUINTAL: float = 2.5
const MAX_APROXIMACOES_QUINTAL: int = 3
const DISTANCIA_INVERSAO_SALA: float = 2.8

const POS_ARMADILHA_FALLBACK: Vector3 = Vector3(26.2, 0.562, 13.8)
const POS_PASSO_LADO_FORA_1: Vector3 = Vector3(31.2, 0.57, 11.9)
const POS_PASSO_LADO_FORA_2: Vector3 = Vector3(32.1, 0.57, 11.4)
const POS_PASSO_LADO_FORA_3: Vector3 = Vector3(32.5, 0.57, 10.9)
const POS_JANELA_FALLBACK: Vector3 = Vector3(32.49, 2.40, 10.25)
const POS_SALA_REF_LAREIRA: Vector3 = Vector3(28.45, 0.60, 5.6)
const POS_ENTRADA_CASA_INTERNA: Vector3 = Vector3(28.47, 0.62, 9.15)
const POS_PORTA_EXTERNA_FALLBACK: Vector3 = Vector3(28.47, 1.72, 10.61)

const COR_BRASA_LAREIRA: Color = Color(0.95, 0.20, 0.08, 1.0)
const CAMINHO_SOM_ARMADILHA_URSO: String = "res://assets/audio/D&D Traps  Bear Trap Sound Effect - RPG Audio Vault.mp3"
const SOM_ARMADILHA_URSO_PRELOAD: AudioStream = preload("res://assets/audio/D&D Traps  Bear Trap Sound Effect - RPG Audio Vault.mp3")

var etapa_atual: Etapa = Etapa.DORMINDO
var tempo_na_etapa: float = 0.0
var captura_concluida: bool = false

## Telemetria e diagnóstico observável para validação automatizada
var escala_monstro_aplicada: Vector3 = Vector3.ONE * ESCALA_MONSTRO_FALLBACK
var altura_monstro_normalizada: float = ALTURA_MONSTRO_HUMANA_M
var armadilha_estalou_silenciosa: bool = false
var passos_lado_fora_tocados: int = 0
var batida_janela_tocada: bool = false
var pensamento_acordar_exibido: bool = false
var pensamento_quintal_exibido: bool = false
var monstro_imobilizado_por_luz: bool = false
var ultimo_dot_monstro: float = 0.0
var flash_steps_executados: int = 0
var apagoes_lanterna_disparados: int = 0
var distancia_inversao_sala: float = 0.0

var _transicionando_dormindo: bool = false
var _encerrando_disparado: bool = false
var _dia3_ja_concluido: bool = false

var _camada_fade: CanvasLayer = null
var _overlay_preto: ColorRect = null
var _audio_armadilha_2d: AudioStreamPlayer = null

var _monstro_pivot: Node3D = null
var _modelo_monstro_pivot: Node3D = null
var _animador_monstro: AnimationPlayer = null
var _luz_brasa_sala: OmniLight3D = null
var _tween_fade: Tween = null

var _saiu_para_fora_da_porta: bool = false
var _tempo_no_quintal: float = 0.0
var _tempo_encarando_com_luz: float = 0.0
var _timer_proximo_apagao: float = 2.1
var _apagao_lanterna_ativo: bool = false
var _timer_apagao_restante: float = 0.0
var _cooldown_salto: float = 0.0
var _cooldown_estatica_sfx: float = 0.0
var _tempo_apos_terceiro_passo: float = 0.0
var _tempo_flicker: float = 0.0

var _subetapa_captura: int = 0
var _timer_subetapa_captura: float = 0.0
var _tempo_corte_preto: float = 0.0
var _fov_original_camera: float = -1.0
var _avisou_correr_casa: bool = false


func _ready() -> void:
	add_to_group("controlador_madrugada_dia2")
	_garantir_audio_armadilha_2d()
	BancoAudioDelusio.precarregar_sfx([
		&"passo_terra",
		&"passo_madeira",
		&"porta_abrir",
		&"porta_fechar",
		&"monstro_batida_porta",
		&"tarefa_janela",
		&"radio_estatica",
		&"game_over_impacto",
		&"batimento_cardiaco",
		&"lanterna_desligar"
	])
	set_process(false)


func _exit_tree() -> void:
	if _audio_armadilha_2d != null and is_instance_valid(_audio_armadilha_2d):
		_audio_armadilha_2d.stop()
		_audio_armadilha_2d.stream = null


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

	# Portas destrancadas e porta principal fechada para evitar disparo prematuro ao acordar
	_definir_portas_bloqueadas(false)
	var porta_principal := _obter_porta_principal()
	if porta_principal != null and porta_principal.has_method("definir_aberta_instantaneo"):
		porta_principal.definir_aberta_instantaneo(false)

	_configurar_lareira_brasa_fraca(true)
	_preparar_armadilha_quintal_disparada()

	# Monstro nasce já fora da casa (12m–16m da porta), 100% invisível, congelado e com altura 2.0m
	_preparar_monstro_oculto_no_quintal()

	if player != null:
		if gerente != null and gerente.has_method("_posicionar_player_na_cama"):
			gerente._posicionar_player_na_cama()
		player.velocity = Vector3.ZERO
		player.rotation.y = 0.0
		if player.has_method("definir_controle_travado"):
			player.definir_controle_travado(false)
		if player.has_method("desbloquear_interferencia_lanterna"):
			player.desbloquear_interferencia_lanterna()
		if "lanterna_desbloqueada" in player and player.lanterna_desbloqueada and player.has_method("esta_com_lanterna_acesa"):
			if not player.esta_com_lanterna_acesa() and player.has_method("alternar_lanterna"):
				player.alternar_lanterna()
		if player.camera != null and _fov_original_camera < 0.0:
			_fov_original_camera = player.camera.fov

	# Estalo metálico da armadilha toca imediatamente via AudioStreamPlayer 2D ao acordar (sem await nem corte de distância)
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
	if hud != null and hud.has_method("definir_alerta_urgente_madrugada"):
		hud.definir_alerta_urgente_madrugada("", false)

	if gerente != null:
		gerente.atualizar_hud()


func notificar_armadilha_inspecionada() -> void:
	if etapa_atual == Etapa.ENCONTRO_QUINTAL:
		_executar_salto_monstro(SALTO_APROXIMACAO_QUINTAL)


func _process(delta: float) -> void:
	if not is_processing():
		return

	tempo_na_etapa += delta

	match etapa_atual:
		Etapa.DORMINDO:
			return
		Etapa.ACORDOU_QUARTO:
			_processar_acordou_quarto(delta)
		Etapa.ENCONTRO_QUINTAL:
			_processar_encontro_quintal(delta)
		Etapa.INVERSAO_SALA:
			_processar_inversao_sala(delta)
		Etapa.CAPTURA_FINAL:
			_processar_captura_final(delta)
		Etapa.ENCERRANDO:
			_processar_encerrando(delta)


func _processar_acordou_quarto(_delta: float) -> void:
	# Garante monstro invisível e congelado enquanto player estiver dentro de casa antes de sair
	if _monstro_pivot != null and is_instance_valid(_monstro_pivot) and _monstro_pivot.visible:
		_monstro_pivot.visible = false

	# Passos pesados do lado de fora da casa na direção da janela após o estalo da armadilha
	if passos_lado_fora_tocados == 0 and tempo_na_etapa >= 2.30:
		passos_lado_fora_tocados = 1
		_tocar_sfx_3d(&"passo_terra", POS_PASSO_LADO_FORA_1, -1.5, 22.0, 0.72)
	elif passos_lado_fora_tocados == 1 and tempo_na_etapa >= 3.00:
		passos_lado_fora_tocados = 2
		_tocar_sfx_3d(&"passo_terra", POS_PASSO_LADO_FORA_2, -1.0, 22.0, 0.70)
	elif passos_lado_fora_tocados == 2 and tempo_na_etapa >= 3.70:
		passos_lado_fora_tocados = 3
		_tocar_sfx_3d(&"passo_terra", POS_PASSO_LADO_FORA_3, -0.5, 22.0, 0.68)

	# 4.35s: Batida seca na janela recém-tampada
	if not batida_janela_tocada and tempo_na_etapa >= 4.35:
		batida_janela_tocada = true
		var pos_jan := _obter_posicao_janela()
		_tocar_sfx_3d(&"monstro_batida_porta", pos_jan, -1.0, 24.0, 0.88)
		_tocar_sfx_3d(&"tarefa_janela", pos_jan, -8.0, 20.0, 0.80)
		var hud := _obter_hud()
		if hud != null and hud.has_method("disparar_flash_estatica_madrugada"):
			hud.disparar_flash_estatica_madrugada(0.16)

	# 4.75s: Pensamento ao acordar na Madrugada 2 sobre o disparo no quintal
	if not pensamento_acordar_exibido and tempo_na_etapa >= 4.75:
		pensamento_acordar_exibido = true
		if GameManager.instance != null and GameManager.instance.has_method("mostrar_pensamento"):
			GameManager.instance.mostrar_pensamento(
				"A armadilha disparou... Tem alguma coisa lá fora no quintal.",
				4.5,
				true
			)

	# Trava rígida: só avança para ENCONTRO_QUINTAL quando o jogador realmente sair da casa ou abrir a PortaEntrada
	if tempo_na_etapa < 0.25:
		return
	var player := _obter_player()
	if player == null:
		return

	var cruzou_para_quintal := _jogador_esta_no_quintal(player)
	var porta_principal := _obter_porta_principal()
	var porta_aberta_na_saida := (
		porta_principal != null
		and bool(porta_principal.get("esta_aberta"))
		and _distancia_horizontal(player.global_position, porta_principal.global_position) <= 2.6
	)
	if cruzou_para_quintal or porta_aberta_na_saida:
		_iniciar_encontro_quintal()


func _iniciar_encontro_quintal() -> void:
	if etapa_atual != Etapa.ACORDOU_QUARTO:
		return

	etapa_atual = Etapa.ENCONTRO_QUINTAL
	tempo_na_etapa = 0.0
	_tempo_no_quintal = 0.0
	_tempo_encarando_com_luz = 0.0
	_timer_proximo_apagao = 2.1
	_apagao_lanterna_ativo = false
	_timer_apagao_restante = 0.0
	_cooldown_salto = 0.55
	_cooldown_estatica_sfx = 0.0
	_tempo_apos_terceiro_passo = 0.0
	_avisou_correr_casa = false

	var player := _obter_player()
	_saiu_para_fora_da_porta = player != null and _jogador_esta_no_quintal(player)

	_revelar_monstro_no_quintal()

	var hud := _obter_hud()
	if hud != null and hud.has_method("definir_alerta_urgente_madrugada"):
		hud.definir_alerta_urgente_madrugada("NÃO TIRE OS OLHOS DELE.", true)

	if GameManager.instance != null:
		GameManager.instance.atualizar_hud()


func _preparar_monstro_oculto_no_quintal() -> void:
	_garantir_estrutura_monstro()
	if _monstro_pivot == null:
		return

	var pos_porta := _obter_posicao_porta_entrada()
	var pos_armadilha := _obter_posicao_armadilha()
	var dir_quintal := Vector3(pos_armadilha.x - pos_porta.x, 0.0, pos_armadilha.z - pos_porta.z)
	if dir_quintal.length_squared() < 0.04 or dir_quintal.z <= 0.1:
		dir_quintal = Vector3(-0.18, 0.0, 1.0)
	dir_quintal = dir_quintal.normalized()

	var pos_fora := Vector3(pos_porta.x, 0.0, pos_porta.z) + dir_quintal * DISTANCIA_SPAWN_QUINTAL
	pos_fora.x = clampf(pos_fora.x, 18.0, 35.0)
	pos_fora.z = clampf(pos_fora.z, 19.0, 29.0)
	pos_fora.y = ALTURA_CHAO_QUINTAL

	_monstro_pivot.global_position = pos_fora
	_monstro_pivot.visible = false
	_desativar_scripts_e_processos_monstro(_monstro_pivot)
	_aplicar_pose_rigida_inclinada(14.0, 0.34, &"wall_peek")


func _revelar_monstro_no_quintal() -> void:
	_garantir_estrutura_monstro()
	if _monstro_pivot == null:
		return

	var pos_ref := _obter_posicao_porta_entrada()
	var pos_armadilha := _obter_posicao_armadilha()
	var dir_quintal := Vector3(pos_armadilha.x - pos_ref.x, 0.0, pos_armadilha.z - pos_ref.z)
	if dir_quintal.length_squared() < 0.04 or dir_quintal.z <= 0.1:
		dir_quintal = Vector3(-0.18, 0.0, 1.0)
	dir_quintal = dir_quintal.normalized()

	var pos_spawn := Vector3(pos_ref.x, 0.0, pos_ref.z) + dir_quintal * DISTANCIA_SPAWN_QUINTAL
	pos_spawn.x = clampf(pos_spawn.x, 18.0, 35.0)
	pos_spawn.z = clampf(pos_spawn.z, 19.0, 29.0)
	pos_spawn.y = ALTURA_CHAO_QUINTAL

	_monstro_pivot.global_position = pos_spawn
	_monstro_pivot.visible = true
	_aplicar_pose_rigida_inclinada(14.0, 0.34, &"wall_peek")


func _processar_encontro_quintal(delta: float) -> void:
	if etapa_atual != Etapa.ENCONTRO_QUINTAL:
		return
	var player := _obter_player()
	if player == null or _monstro_pivot == null:
		return

	_tempo_no_quintal += delta
	_tempo_flicker += delta
	_cooldown_salto = maxf(0.0, _cooldown_salto - delta)
	_cooldown_estatica_sfx = maxf(0.0, _cooldown_estatica_sfx - delta)

	if _jogador_esta_no_quintal(player):
		_saiu_para_fora_da_porta = true

	# 1) Se saiu lá fora e depois recuou correndo de volta para dentro da sala -> INVERSAO_SALA (sem teleportar Player)
	if _saiu_para_fora_da_porta and _ponto_esta_dentro_casa(player.global_position):
		_iniciar_inversao_sala()
		return

	# 2) Gerenciar apagão curto (0.2s) da lanterna
	if _apagao_lanterna_ativo:
		_timer_apagao_restante -= delta
		if player.has_method("definir_interferencia_lanterna"):
			player.definir_interferencia_lanterna(0.0)
		if _timer_apagao_restante <= 0.0:
			_apagao_lanterna_ativo = false
			if player.has_method("definir_interferencia_lanterna"):
				player.definir_interferencia_lanterna(0.95)
	else:
		var visao := avaliar_visao_monstro_quintal()
		var iluminado_direto := bool(visao.get("iluminado_direto", false))
		var desviou_ou_apagou := bool(visao.get("desviou_ou_apagou", false))

		if iluminado_direto:
			monstro_imobilizado_por_luz = true
			_tempo_encarando_com_luz += delta

			var pulso_luz := _calcular_flicker_irregular(_tempo_flicker)
			if player.has_method("definir_interferencia_lanterna"):
				player.definir_interferencia_lanterna(pulso_luz)
			_aplicar_tensao_camera_e_hud(player, delta, clampf(0.35 + flash_steps_executados * 0.20, 0.35, 0.95))

			if _cooldown_estatica_sfx <= 0.0 and pulso_luz < 0.56:
				_cooldown_estatica_sfx = 0.95
				_tocar_sfx_2d(&"radio_estatica", -15.0, randf_range(0.92, 1.15))

			_timer_proximo_apagao -= delta
			if _timer_proximo_apagao <= 0.0:
				_disparar_apagao_com_salto(player)
		else:
			monstro_imobilizado_por_luz = false
			if player.has_method("definir_interferencia_lanterna"):
				player.definir_interferencia_lanterna(1.0)
			_restaurar_fov_gradual(player, delta)

			if desviou_ou_apagou and _cooldown_salto <= 0.0 and _tempo_no_quintal >= 0.45:
				_cooldown_salto = COOLDOWN_SALTO_DESVIO
				_executar_salto_monstro(SALTO_APROXIMACAO_QUINTAL)

	# 3) Após 3 aproximações no quintal, urge entrada; se permanecer fora até o limite, captura no local sem teleportar o Player
	if flash_steps_executados >= MAX_APROXIMACOES_QUINTAL:
		_tempo_apos_terceiro_passo += delta
		if not _avisou_correr_casa:
			_avisou_correr_casa = true
			if GameManager.instance != null:
				GameManager.instance.status_temporario.emit("Entre na casa agora!")
		var dist_horizontal := _distancia_horizontal(player.global_position, _monstro_pivot.global_position)
		if dist_horizontal <= 4.0 or _tempo_apos_terceiro_passo >= 2.0:
			_iniciar_captura_final(true)


func avaliar_visao_monstro_quintal() -> Dictionary:
	var player := _obter_player()
	if player == null or _monstro_pivot == null:
		ultimo_dot_monstro = 0.0
		return {"dot": 0.0, "lanterna_acesa": false, "iluminado_direto": false, "desviou_ou_apagou": true}

	var origem_cam := player.global_position + Vector3(0.0, 1.5, 0.0)
	var frente_cam := -player.global_transform.basis.z.normalized()
	if player.camera != null:
		origem_cam = player.camera.global_position
		frente_cam = -player.camera.global_transform.basis.z.normalized()

	# Peito de um monstro de 2.0m apoiado no chão fica ~1.35m acima do pé
	var alvo_monstro := _monstro_pivot.global_position + Vector3(0.0, 1.35, 0.0)
	var dir_monstro := (alvo_monstro - origem_cam).normalized()
	var dot := frente_cam.dot(dir_monstro)
	ultimo_dot_monstro = dot

	var lanterna_acesa := true
	if player.has_method("esta_com_lanterna_acesa"):
		lanterna_acesa = player.esta_com_lanterna_acesa()
	lanterna_acesa = lanterna_acesa and not _apagao_lanterna_ativo

	var iluminado_direto := lanterna_acesa and dot > DOT_OLHAR_DIRETO_LUZ
	var desviou_ou_apagou := (not lanterna_acesa) or (dot < DOT_DESVIAR_OLHAR)
	return {
		"dot": dot,
		"lanterna_acesa": lanterna_acesa,
		"iluminado_direto": iluminado_direto,
		"desviou_ou_apagou": desviou_ou_apagou
	}


func _disparar_apagao_com_salto(player: Node3D) -> void:
	apagoes_lanterna_disparados += 1
	_apagao_lanterna_ativo = true
	_timer_apagao_restante = DURACAO_APAGAO_LANTERNA
	_timer_proximo_apagao = randf_range(INTERVALO_ENTRE_APAGOES_MIN, INTERVALO_ENTRE_APAGOES_MAX)
	monstro_imobilizado_por_luz = false

	if player != null and player.has_method("definir_interferencia_lanterna"):
		player.definir_interferencia_lanterna(0.0)
	_tocar_sfx_2d(&"lanterna_desligar", -6.0, 0.92)
	_executar_salto_monstro(SALTO_APROXIMACAO_QUINTAL)


func _executar_salto_monstro(distancia_passo: float) -> void:
	if etapa_atual != Etapa.ENCONTRO_QUINTAL or _monstro_pivot == null:
		return
	var player := _obter_player()
	if player == null:
		return

	var pos_m := _monstro_pivot.global_position
	var pos_p := player.global_position
	var delta_horiz := Vector3(pos_p.x - pos_m.x, 0.0, pos_p.z - pos_m.z)
	var dist_atual := delta_horiz.length()
	var dir := delta_horiz.normalized() if dist_atual > 0.01 else Vector3(0.0, 0.0, -1.0)

	var nova_dist := maxf(3.6, dist_atual - distancia_passo)
	var nova_pos := Vector3(pos_p.x, ALTURA_CHAO_QUINTAL, pos_p.z) - dir * nova_dist
	nova_pos.y = ALTURA_CHAO_QUINTAL

	_monstro_pivot.global_position = nova_pos
	_monstro_pivot.visible = true
	_desativar_scripts_e_processos_monstro(_monstro_pivot)

	flash_steps_executados += 1
	var tilt := -15.5 if (flash_steps_executados % 2 == 1) else 14.5
	var frame_pose := 0.24 if (flash_steps_executados % 2 == 1) else 0.48
	var anim_pose := &"desnorteado" if (flash_steps_executados % 2 == 1) else &"wall_peek"
	_aplicar_pose_rigida_inclinada(tilt, frame_pose, anim_pose)

	_tocar_sfx_3d(&"passo_terra", _monstro_pivot.global_position, -1.5, 28.0, 0.62)
	_tocar_sfx_2d(&"game_over_impacto", -14.0, 0.72)

	var hud := _obter_hud()
	if hud != null and hud.has_method("disparar_flash_estatica_madrugada"):
		hud.disparar_flash_estatica_madrugada(0.16)

	if not pensamento_quintal_exibido and flash_steps_executados >= 1:
		pensamento_quintal_exibido = true
		if GameManager.instance != null and GameManager.instance.has_method("mostrar_pensamento"):
			GameManager.instance.mostrar_pensamento(
				"Cada vez que a luz pisca... ele está mais perto!",
				4.2,
				true
			)


func _iniciar_inversao_sala() -> void:
	if etapa_atual != Etapa.ENCONTRO_QUINTAL:
		return

	etapa_atual = Etapa.INVERSAO_SALA
	tempo_na_etapa = 0.0
	_apagao_lanterna_ativo = false

	var player := _obter_player()
	if player != null:
		if player.has_method("forcar_apagar_lanterna"):
			player.forcar_apagar_lanterna(true, true)
		_restaurar_fov_gradual(player, 10.0)

	_fechar_e_trancar_portas_externas()
	_tocar_sfx_3d(&"porta_fechar", _obter_posicao_porta_entrada(), 1.5, 24.0, 0.85)
	_tocar_sfx_3d(&"monstro_batida_porta", _obter_posicao_porta_entrada(), -1.5, 22.0, 0.90)

	_configurar_lareira_brasa_fraca(true)
	_posicionar_monstro_dentro_sala()

	var hud := _obter_hud()
	if hud != null:
		if hud.has_method("definir_alerta_urgente_madrugada"):
			hud.definir_alerta_urgente_madrugada("", false)
		if hud.has_method("disparar_flash_estatica_madrugada"):
			hud.disparar_flash_estatica_madrugada(0.24)

	if GameManager.instance != null:
		GameManager.instance.atualizar_hud()
		GameManager.instance.status_temporario.emit("A porta trancou por fora.")


func _posicionar_monstro_dentro_sala() -> void:
	_garantir_estrutura_monstro()
	if _monstro_pivot == null:
		return

	var player := _obter_player()
	var pos_p := player.global_position if player != null else POS_ENTRADA_CASA_INTERNA
	var ref_sala := POS_SALA_REF_LAREIRA
	var lareira := _obter_no_grupo("lareiras")
	if lareira != null:
		ref_sala = Vector3(
			lerpf(POS_SALA_REF_LAREIRA.x, lareira.global_position.x, 0.5),
			ALTURA_CHAO_CASA,
			lerpf(POS_SALA_REF_LAREIRA.z, lareira.global_position.z, 0.35)
		)

	var dir_sala := Vector3(ref_sala.x - pos_p.x, 0.0, ref_sala.z - pos_p.z)
	if dir_sala.length_squared() < 0.04:
		dir_sala = Vector3(0.0, 0.0, -1.0)
	dir_sala = dir_sala.normalized()

	var pos_monstro := Vector3(pos_p.x, ALTURA_CHAO_CASA, pos_p.z) + dir_sala * DISTANCIA_INVERSAO_SALA
	pos_monstro.x = clampf(pos_monstro.x, 24.0, 32.8)
	pos_monstro.z = clampf(pos_monstro.z, 3.2, 9.6)
	pos_monstro.y = ALTURA_CHAO_CASA

	_monstro_pivot.global_position = pos_monstro
	_monstro_pivot.visible = true
	distancia_inversao_sala = _distancia_horizontal(pos_p, pos_monstro)
	_aplicar_pose_rigida_inclinada(10.0, 0.30, &"wall_peek")
	_garantir_luz_brasa_no_monstro(pos_monstro)


func _processar_inversao_sala(_delta: float) -> void:
	if etapa_atual != Etapa.INVERSAO_SALA:
		return
	var player := _obter_player()
	if player == null or _monstro_pivot == null:
		_iniciar_captura_final()
		return

	# Após 0.6s de choque visual (ou imediatamente após olhar direto depois de 0.6s, limite 1.8s)
	var dot_sala := _calcular_dot_para_monstro(player)
	if (tempo_na_etapa >= 0.60 and dot_sala > 0.60) or tempo_na_etapa >= 1.60:
		_iniciar_captura_final()


func _iniciar_captura_final(direto_do_quintal: bool = false) -> void:
	if etapa_atual != Etapa.INVERSAO_SALA and not (direto_do_quintal and etapa_atual == Etapa.ENCONTRO_QUINTAL):
		return
	etapa_atual = Etapa.CAPTURA_FINAL
	tempo_na_etapa = 0.0
	_subetapa_captura = 0
	_timer_subetapa_captura = 0.0

	var player := _obter_player()
	if player != null:
		if direto_do_quintal and player.has_method("forcar_apagar_lanterna"):
			player.forcar_apagar_lanterna(true, true)
		if player.has_method("definir_controle_travado"):
			player.definir_controle_travado(true)

	var hud := _obter_hud()
	if hud != null and hud.has_method("definir_alerta_urgente_madrugada"):
		hud.definir_alerta_urgente_madrugada("", false)

	if GameManager.instance != null:
		GameManager.instance.atualizar_hud()

	_disparar_investida_1(player)


func _processar_captura_final(delta: float) -> void:
	if etapa_atual != Etapa.CAPTURA_FINAL:
		return
	var player := _obter_player()
	_timer_subetapa_captura += delta

	if _subetapa_captura == 1:
		_direcionar_camera_jogador_ao_monstro(player, delta * 10.0)
		if _timer_subetapa_captura >= 0.22:
			_disparar_investida_2(player)
	elif _subetapa_captura == 2:
		_direcionar_camera_jogador_ao_monstro(player, delta * 16.0)
		if _timer_subetapa_captura >= 0.36:
			_iniciar_encerrando()


func _disparar_investida_1(player: Node3D) -> void:
	_subetapa_captura = 1
	_timer_subetapa_captura = 0.0
	if player != null and _monstro_pivot != null:
		var dir_para_p := Vector3(
			player.global_position.x - _monstro_pivot.global_position.x,
			0.0,
			player.global_position.z - _monstro_pivot.global_position.z
		).normalized()
		var altura_chao := ALTURA_CHAO_CASA if _ponto_esta_dentro_casa(player.global_position) else ALTURA_CHAO_QUINTAL
		if dir_para_p.length_squared() > 0.01:
			_monstro_pivot.global_position = Vector3(player.global_position.x, altura_chao, player.global_position.z) - dir_para_p * 1.65
		_desativar_scripts_e_processos_monstro(_monstro_pivot)
		_aplicar_pose_rigida_inclinada(-16.0, 0.15, &"walkcycle")
		if _animador_monstro != null and _animador_monstro.has_animation(&"walkcycle"):
			_animador_monstro.speed_scale = 2.2

	_tocar_sfx_2d(&"radio_estatica", -2.5, 1.05)
	var hud := _obter_hud()
	if hud != null and hud.has_method("disparar_flash_estatica_madrugada"):
		hud.disparar_flash_estatica_madrugada(0.28)


func _disparar_investida_2(player: Node3D) -> void:
	_subetapa_captura = 2
	_timer_subetapa_captura = 0.0
	captura_concluida = true

	if player != null and _monstro_pivot != null:
		var dir_para_p := Vector3(
			player.global_position.x - _monstro_pivot.global_position.x,
			0.0,
			player.global_position.z - _monstro_pivot.global_position.z
		).normalized()
		var altura_chao := ALTURA_CHAO_CASA if _ponto_esta_dentro_casa(player.global_position) else ALTURA_CHAO_QUINTAL
		if dir_para_p.length_squared() > 0.01:
			_monstro_pivot.global_position = Vector3(player.global_position.x, altura_chao, player.global_position.z) - dir_para_p * 1.05
		_desativar_scripts_e_processos_monstro(_monstro_pivot)
		_olhar_monstro_para(player.global_position)
		_monstro_pivot.rotation.z = 0.0

	if _animador_monstro != null:
		if _animador_monstro.has_animation(&"atacar_garras"):
			_animador_monstro.play(&"atacar_garras")
			_animador_monstro.speed_scale = 2.0
		elif _animador_monstro.has_animation(&"walkcycle"):
			_animador_monstro.play(&"walkcycle")
			_animador_monstro.speed_scale = 2.2

	_tocar_sfx_2d(&"radio_estatica", 0.0, 1.25)
	_tocar_sfx_2d(&"game_over_impacto", -1.5, 0.92)
	var hud := _obter_hud()
	if hud != null and hud.has_method("disparar_flash_estatica_madrugada"):
		hud.disparar_flash_estatica_madrugada(0.35)


func _iniciar_encerrando() -> void:
	if _encerrando_disparado:
		return
	_encerrando_disparado = true
	etapa_atual = Etapa.ENCERRANDO
	tempo_na_etapa = 0.0
	_tempo_corte_preto = 0.0
	captura_concluida = true

	# Corte seco para tela 100% preta opaca (SEM Game Over)
	_garantir_overlay_fade()
	_matar_tween_fade()
	_definir_opacidade_fade(1.0)

	# Remove instância temporária do monstro e luz auxiliar imediatamente
	_remover_luz_brasa_monstro()
	_destruir_instancia_monstro()

	var hud := _obter_hud()
	if hud != null and hud.has_method("definir_alerta_urgente_madrugada"):
		hud.definir_alerta_urgente_madrugada("", false)

	var gerente := GameManager.instance
	if gerente != null and gerente.has_method("deve_encerrar_demo_apos_madrugada_dia2") and gerente.deve_encerrar_demo_apos_madrugada_dia2():
		_dia3_ja_concluido = true
		set_process(false)
		gerente.executar_encerramento_demo_madrugada_dia2()
		return

	_tocar_sfx_2d(&"batimento_cardiaco", -8.0, 0.72)

	if DisplayServer.get_name() == "headless":
		_concluir_madrugada_uma_vez()


func limpar_para_fim_demo() -> void:
	_encerrando_disparado = true
	_dia3_ja_concluido = true
	_transicionando_dormindo = false
	etapa_atual = Etapa.DORMINDO
	set_process(false)
	_apagao_lanterna_ativo = false
	_saiu_para_fora_da_porta = false
	_remover_luz_brasa_monstro()
	_destruir_instancia_monstro()
	_matar_tween_fade()
	_definir_opacidade_fade(0.0)
	if _audio_armadilha_2d != null and is_instance_valid(_audio_armadilha_2d):
		_audio_armadilha_2d.stop()
	for filho in get_children():
		if filho is AudioStreamPlayer and filho != _audio_armadilha_2d:
			(filho as AudioStreamPlayer).stop()
		elif filho is AudioStreamPlayer3D:
			(filho as AudioStreamPlayer3D).stop()
	_definir_portas_bloqueadas(false)
	_configurar_lareira_brasa_fraca(false)


func _processar_encerrando(delta: float) -> void:
	if etapa_atual != Etapa.ENCERRANDO:
		return
	_tempo_corte_preto += delta
	if _tempo_corte_preto >= 1.8:
		_concluir_madrugada_uma_vez()


func _concluir_madrugada_uma_vez() -> void:
	if _dia3_ja_concluido:
		return
	_dia3_ja_concluido = true

	var manter_fade_para_suavizar := DisplayServer.get_name() != "headless"
	_limpar_estado_madrugada(not manter_fade_para_suavizar)

	var gerente := GameManager.instance
	if gerente != null and gerente.has_method("concluir_madrugada_dia2_para_dia3"):
		gerente.concluir_madrugada_dia2_para_dia3()

	if manter_fade_para_suavizar and _overlay_preto != null and is_inside_tree():
		_matar_tween_fade()
		_overlay_preto.visible = true
		_overlay_preto.color = Color(0.0, 0.0, 0.0, 1.0)
		_tween_fade = create_tween()
		_tween_fade.tween_property(_overlay_preto, "color:a", 0.0, 0.65)
		_tween_fade.tween_callback(func() -> void:
			if _overlay_preto != null:
				_overlay_preto.visible = false)


func cancelar_ou_resetar() -> void:
	_encerrando_disparado = false
	_dia3_ja_concluido = false
	_limpar_estado_madrugada(true)


func _limpar_estado_madrugada(limpar_fade: bool) -> void:
	_transicionando_dormindo = false
	etapa_atual = Etapa.DORMINDO
	set_process(false)
	_apagao_lanterna_ativo = false
	_saiu_para_fora_da_porta = false
	_remover_luz_brasa_monstro()
	_destruir_instancia_monstro()

	if limpar_fade:
		_matar_tween_fade()
		_definir_opacidade_fade(0.0)

	var hud := _obter_hud()
	if hud != null and hud.has_method("definir_alerta_urgente_madrugada"):
		hud.definir_alerta_urgente_madrugada("", false)

	_definir_portas_bloqueadas(false)
	_configurar_lareira_brasa_fraca(false)

	var player := _obter_player()
	if player != null:
		if player.has_method("desbloquear_interferencia_lanterna"):
			player.desbloquear_interferencia_lanterna()
		if player.has_method("definir_controle_travado"):
			player.definir_controle_travado(false)
		if player.camera != null and _fov_original_camera > 0.0:
			player.camera.fov = _fov_original_camera

	if GameManager.instance != null:
		GameManager.instance.evento_madrugada_dia2_ativo = false
		GameManager.instance.evento_madrugada_ativo = false


func _resetar_contadores_diagnostico() -> void:
	tempo_na_etapa = 0.0
	captura_concluida = false
	armadilha_estalou_silenciosa = false
	passos_lado_fora_tocados = 0
	batida_janela_tocada = false
	pensamento_acordar_exibido = false
	pensamento_quintal_exibido = false
	monstro_imobilizado_por_luz = false
	ultimo_dot_monstro = 0.0
	flash_steps_executados = 0
	apagoes_lanterna_disparados = 0
	distancia_inversao_sala = 0.0
	_encerrando_disparado = false
	_dia3_ja_concluido = false
	_saiu_para_fora_da_porta = false
	_tempo_no_quintal = 0.0
	_tempo_encarando_com_luz = 0.0
	_timer_proximo_apagao = 2.1
	_apagao_lanterna_ativo = false
	_timer_apagao_restante = 0.0
	_cooldown_salto = 0.0
	_cooldown_estatica_sfx = 0.0
	_tempo_apos_terceiro_passo = 0.0
	_tempo_flicker = 0.0
	_subetapa_captura = 0
	_timer_subetapa_captura = 0.0
	_tempo_corte_preto = 0.0
	_avisou_correr_casa = false


func _garantir_estrutura_monstro() -> void:
	if _monstro_pivot != null and is_instance_valid(_monstro_pivot):
		return
	var raiz := get_tree().current_scene if get_tree() != null else null
	if raiz == null:
		return

	_monstro_pivot = Node3D.new()
	_monstro_pivot.name = "MonstroMadrugadaDia2"
	_monstro_pivot.visible = false
	raiz.add_child(_monstro_pivot)

	_modelo_monstro_pivot = Node3D.new()
	_modelo_monstro_pivot.name = "ModeloPivot"
	_monstro_pivot.add_child(_modelo_monstro_pivot)

	_animador_monstro = RondanteAnimador.montar_no_pivo(_modelo_monstro_pivot)
	_normalizar_escala_e_chao_monstro()
	_desativar_scripts_e_processos_monstro(_monstro_pivot)

	if _animador_monstro != null:
		_animador_monstro.stop()
		_animador_monstro.speed_scale = 0.0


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
		fator_escala = clampf(ALTURA_MONSTRO_HUMANA_M / altura_bruta, 0.05, 1.0)
		altura_monstro_normalizada = altura_bruta * fator_escala
		# Alinha a sola dos pés com y = 0.0 do _monstro_pivot para não afundar nem atravessar o chão
		_modelo_monstro_pivot.position = Vector3(0.0, -min_y * fator_escala, 0.0)
	else:
		altura_monstro_normalizada = ALTURA_MONSTRO_HUMANA_M
		_modelo_monstro_pivot.position = Vector3.ZERO

	_modelo_monstro_pivot.scale = Vector3.ONE * fator_escala
	escala_monstro_aplicada = _modelo_monstro_pivot.scale


func _desativar_scripts_e_processos_monstro(raiz: Node) -> void:
	if raiz == null or not is_instance_valid(raiz):
		return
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


func _destruir_instancia_monstro() -> void:
	if _monstro_pivot != null and is_instance_valid(_monstro_pivot):
		_monstro_pivot.queue_free()
	_monstro_pivot = null
	_modelo_monstro_pivot = null
	_animador_monstro = null


func _aplicar_pose_rigida_inclinada(inclinacao_graus: float, tempo_anim: float, nome_anim: StringName) -> void:
	if _monstro_pivot == null:
		return
	var player := _obter_player()
	if player != null:
		_olhar_monstro_para(player.global_position)
	_monstro_pivot.rotation.z = deg_to_rad(inclinacao_graus)
	if _animador_monstro != null:
		if _animador_monstro.has_animation(nome_anim):
			_animador_monstro.play(nome_anim)
			_animador_monstro.seek(tempo_anim, true)
		elif _animador_monstro.has_animation(&"walkcycle"):
			_animador_monstro.play(&"walkcycle")
			_animador_monstro.seek(tempo_anim, true)
		_animador_monstro.speed_scale = 0.0


func _olhar_monstro_para(alvo_mundo: Vector3) -> void:
	if _monstro_pivot == null:
		return
	var alvo_plano := Vector3(alvo_mundo.x, _monstro_pivot.global_position.y, alvo_mundo.z)
	if alvo_plano.distance_to(_monstro_pivot.global_position) > 0.05:
		_monstro_pivot.look_at(alvo_plano, Vector3.UP)
		_monstro_pivot.rotate_y(PI)


func _calcular_dot_para_monstro(player: Node3D) -> float:
	if player == null or _monstro_pivot == null:
		return 0.0
	var origem := player.global_position + Vector3(0.0, 1.5, 0.0)
	var frente := -player.global_transform.basis.z.normalized()
	if player.camera != null:
		origem = player.camera.global_position
		frente = -player.camera.global_transform.basis.z.normalized()
	var alvo := _monstro_pivot.global_position + Vector3(0.0, 1.35, 0.0)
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
		player.camera.rotation.x = lerpf(player.camera.rotation.x, 0.04, clampf(peso, 0.0, 1.0))


func _calcular_flicker_irregular(t: float) -> float:
	var base := 0.72 + sin(t * 23.0) * 0.16 + sin(t * 47.0) * 0.14
	var tremor := sin(t * 79.0) * 0.08
	return clampf(base + tremor, 0.32, 1.05)


func _aplicar_tensao_camera_e_hud(player: Node3D, delta: float, intensidade: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if player != null and player.camera != null:
		if _fov_original_camera < 0.0:
			_fov_original_camera = player.camera.fov
		var fov_alvo := _fov_original_camera + 3.2 * intensidade + sin(_tempo_flicker * 11.0) * 0.75
		player.camera.fov = lerpf(player.camera.fov, fov_alvo, clampf(delta * 5.0, 0.0, 1.0))
	var hud := _obter_hud()
	if hud != null and hud.get("_filtro_delusio") != null:
		var filtro: Node = hud.get("_filtro_delusio")
		if filtro != null and filtro.has_method("registrar_impulso_tensao"):
			filtro.registrar_impulso_tensao(intensidade * 0.35)


func _restaurar_fov_gradual(player: Node3D, delta: float) -> void:
	if player != null and player.camera != null and _fov_original_camera > 0.0:
		player.camera.fov = lerpf(player.camera.fov, _fov_original_camera, clampf(delta * 6.0, 0.0, 1.0))


func _garantir_luz_brasa_no_monstro(pos_monstro: Vector3) -> void:
	if _luz_brasa_sala != null and is_instance_valid(_luz_brasa_sala):
		_luz_brasa_sala.global_position = pos_monstro + Vector3(0.0, 1.35, 0.45)
		_luz_brasa_sala.visible = true
		return
	var raiz := get_tree().current_scene if get_tree() != null else null
	if raiz == null:
		return
	_luz_brasa_sala = OmniLight3D.new()
	_luz_brasa_sala.name = "LuzBrasaMadrugadaSala"
	_luz_brasa_sala.light_color = COR_BRASA_LAREIRA
	_luz_brasa_sala.light_energy = 0.85
	_luz_brasa_sala.omni_range = 6.5
	_luz_brasa_sala.omni_attenuation = 1.6
	_luz_brasa_sala.shadow_enabled = false
	raiz.add_child(_luz_brasa_sala)
	_luz_brasa_sala.global_position = pos_monstro + Vector3(0.0, 1.35, 0.45)


func _remover_luz_brasa_monstro() -> void:
	if _luz_brasa_sala != null and is_instance_valid(_luz_brasa_sala):
		_luz_brasa_sala.queue_free()
	_luz_brasa_sala = null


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
			node.mensagem_bloqueio = "A porta emperrou por fora!" if bloquear else "Preciso ouvir o rádio antes de sair."


func _fechar_e_trancar_portas_externas() -> void:
	if get_tree() == null:
		return
	for node in get_tree().get_nodes_in_group("portas"):
		if node == null or not is_instance_valid(node):
			continue
		if _eh_porta_interna_casa(node):
			if "bloqueada" in node:
				node.bloqueada = false
			continue
		if node.has_method("definir_aberta_instantaneo"):
			node.definir_aberta_instantaneo(false)
		elif "esta_aberta" in node:
			node.esta_aberta = false
		if "bloqueada" in node:
			node.bloqueada = true
		if "mensagem_bloqueio" in node:
			node.mensagem_bloqueio = "A porta bateu e trancou por fora!"


func _obter_porta_principal() -> Node3D:
	if GameManager.instance != null and GameManager.instance.has_method("_obter_porta_principal"):
		var principal := GameManager.instance._obter_porta_principal()
		if principal is Node3D:
			return principal as Node3D
	return _obter_no_grupo("portas")


func _ponto_esta_dentro_casa(pos: Vector3) -> bool:
	var casa := _obter_no_grupo("casa_controlador")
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


func _obter_posicao_armadilha() -> Vector3:
	var ponto := _obter_no_grupo("ponto_armadilha_urso")
	return ponto.global_position if ponto != null else POS_ARMADILHA_FALLBACK


func _obter_posicao_janela() -> Vector3:
	var jan := _obter_no_grupo("janelas_casa")
	return jan.global_position if jan != null else POS_JANELA_FALLBACK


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


func _tocar_sfx_3d(id_sfx: StringName, pos: Vector3, volume_db: float, dist_max: float = 24.0, escala_pitch: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var ap := BancoAudioDelusio.tocar_3d(self, id_sfx, pos, volume_db, dist_max, 0.0)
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
	var por_grupo := get_tree().get_first_node_in_group("hud")
	if por_grupo != null:
		return por_grupo
	if get_tree().current_scene != null:
		return get_tree().current_scene.get_node_or_null("Hud")
	return null


func _obter_no_grupo(grupo: String) -> Node3D:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group(grupo) as Node3D
