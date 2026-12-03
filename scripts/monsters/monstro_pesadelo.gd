class_name MonstroPesadelo
extends CharacterBody3D

## Monstro do Pesadelo do Dia 1 (utiliza o modelo 3D real RIG-Monstro e animações unificadas).
## Permanece completamente oculto e desativado durante todo o pesadelo, surgindo apenas no jumpscare final
## alinhado frontalmente à Camera3D e com áudio pré-carregado em sincronia exata.

signal jumpscare_concluido()

const CAMINHO_SOM_JUMPSCARE := "res://assets/audio/JUMP SCARE SOUND EFFECT _ NO COPYRIGHT [y4v3Zh6v_R4].mp3"
const SOM_JUMPSCARE_PADRAO: AudioStream = preload(CAMINHO_SOM_JUMPSCARE)

@export_category("Modelo 3D e Captura")
@export var nome_animacao_captura: StringName = &"atacar_garras"
@export var escala_modelo_3d: float = 0.20
@export var offset_rotacao_y_modelo_graus: float = 180.0

@export_category("Jumpscare e Enquadramento")
@export var offset_jumpscare: Vector3 = Vector3(0.0, -1.35, -0.95)
@export_range(-180.0, 180.0, 1.0) var rotacao_extra_y_graus: float = 0.0
@export_range(0.5, 5.0, 0.1) var velocidade_animacao_jumpscare: float = 2.0
@export_range(0.4, 3.0, 0.05) var duracao_maxima_jumpscare: float = 0.9
@export_range(0.01, 0.25, 0.005) var intensidade_camera_shake: float = 0.085
@export var som_jumpscare: AudioStream = SOM_JUMPSCARE_PADRAO
@export_range(0.0, 2.0, 0.01) var ponto_inicio_som: float = 0.54

var modelo_pivot: Node3D = null
var anim_player: AnimationPlayer = null
var luz_jumpscare: OmniLight3D = null
var audio_jumpscare: AudioStreamPlayer = null

var _em_jumpscare: bool = false
var _tween_shake: Tween = null


func _ready() -> void:
	_garantir_estrutura()
	ocultar_e_desativar()


func _exit_tree() -> void:
	if _tween_shake != null and _tween_shake.is_valid():
		_tween_shake.kill()
	if anim_player != null:
		anim_player.speed_scale = 1.0


func ocultar_e_desativar() -> void:
	visible = false
	velocity = Vector3.ZERO
	set_physics_process(false)
	set_process(false)
	if anim_player != null:
		anim_player.stop()
		anim_player.speed_scale = 1.0
	if luz_jumpscare != null:
		luz_jumpscare.visible = false
	_definir_visibilidade_filhos(self, false)
	process_mode = Node.PROCESS_MODE_DISABLED


func _definir_visibilidade_filhos(no: Node, visivel: bool) -> void:
	for filho in no.get_children():
		if filho == luz_jumpscare:
			continue
		if filho is Node3D:
			(filho as Node3D).visible = visivel
		_definir_visibilidade_filhos(filho, visivel)


func _garantir_estrutura() -> void:
	if som_jumpscare == null:
		som_jumpscare = SOM_JUMPSCARE_PADRAO

	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.40
		cap.height = 1.80
		col.shape = cap
		col.position = Vector3(0.0, 0.90, 0.0)
		add_child(col)

	modelo_pivot = get_node_or_null("ModeloPivot") as Node3D
	if modelo_pivot == null:
		modelo_pivot = Node3D.new()
		modelo_pivot.name = "ModeloPivot"
		add_child(modelo_pivot)
	modelo_pivot.scale = Vector3.ONE * escala_modelo_3d
	modelo_pivot.rotation = Vector3(0.0, deg_to_rad(offset_rotacao_y_modelo_graus), 0.0)

	anim_player = RondanteAnimador.montar_no_pivo(modelo_pivot)
	if anim_player != null:
		anim_player.speed_scale = 1.0
		if anim_player.has_animation(nome_animacao_captura):
			anim_player.get_animation(nome_animacao_captura).loop_mode = Animation.LOOP_NONE

	luz_jumpscare = get_node_or_null("LuzJumpscare") as OmniLight3D
	if luz_jumpscare == null:
		luz_jumpscare = OmniLight3D.new()
		luz_jumpscare.name = "LuzJumpscare"
		luz_jumpscare.position = Vector3(0.0, 1.70, -0.55)
		luz_jumpscare.light_color = Color(1.0, 0.84, 0.72, 1.0)
		luz_jumpscare.light_energy = 2.8
		luz_jumpscare.omni_range = 4.5
		luz_jumpscare.omni_attenuation = 1.1
		luz_jumpscare.shadow_enabled = false
		luz_jumpscare.visible = false
		add_child(luz_jumpscare)

	# AudioStreamPlayer 2D pré-carregado no _ready() para eliminar atraso de I/O e atenuação
	audio_jumpscare = get_node_or_null("AudioJumpscare") as AudioStreamPlayer
	if audio_jumpscare == null:
		audio_jumpscare = AudioStreamPlayer.new()
		audio_jumpscare.name = "AudioJumpscare"
		audio_jumpscare.bus = BancoAudioDelusio.resolver_bus(&"SFX")
		audio_jumpscare.volume_db = 4.0
		add_child(audio_jumpscare)
	if audio_jumpscare.stream != som_jumpscare and som_jumpscare != null:
		audio_jumpscare.stream = som_jumpscare

	if not _em_jumpscare:
		visible = false
		_definir_visibilidade_filhos(self, false)


func executar_jumpscare(alvo_player: Player, hud_alvo: HUD = null) -> void:
	if _em_jumpscare:
		return
	_em_jumpscare = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_garantir_estrutura()

	if alvo_player != null and is_instance_valid(alvo_player):
		alvo_player.definir_controle_travado(true)

	# Alinhamento perfeito na frente da Camera3D usando vetor frontal horizontal (-Z)
	var cam: Camera3D = alvo_player.camera if (alvo_player != null and is_instance_valid(alvo_player)) else null
	var h_off_orig := 0.0
	var v_off_orig := 0.0
	var fov_orig := 75.0
	if cam != null:
		h_off_orig = cam.h_offset
		v_off_orig = cam.v_offset
		fov_orig = cam.fov

		var frente := Vector3(-cam.global_transform.basis.z.x, 0.0, -cam.global_transform.basis.z.z)
		if frente.length_squared() < 0.001:
			frente = Vector3(-alvo_player.global_transform.basis.z.x, 0.0, -alvo_player.global_transform.basis.z.z)
		frente = frente.normalized()

		var direita := Vector3(cam.global_transform.basis.x.x, 0.0, cam.global_transform.basis.x.z)
		if direita.length_squared() < 0.001:
			direita = Vector3(frente.z, 0.0, -frente.x)
		direita = direita.normalized()

		# Eixo +Z da câmera aponta para trás (-frente), mantendo offset_jumpscare.z negativo à frente
		var eixo_z_cam := -frente
		global_position = cam.global_position \
			+ direita * offset_jumpscare.x \
			+ Vector3.UP * offset_jumpscare.y \
			+ eixo_z_cam * offset_jumpscare.z

		var pos_olhar := Vector3(cam.global_position.x, global_position.y, cam.global_position.z)
		if global_position.distance_to(pos_olhar) > 0.01:
			look_at(pos_olhar, Vector3.UP)
		rotation_degrees.y += rotacao_extra_y_graus

		# Enquadra rosto e garras perfeitamente centralizados no campo de visão
		cam.rotation.x = 0.04
		cam.fov = 64.0

	if luz_jumpscare != null:
		luz_jumpscare.visible = true

	if audio_jumpscare != null and audio_jumpscare.stream == null:
		audio_jumpscare.stream = som_jumpscare if som_jumpscare != null else _criar_som_jumpscare_fallback()

	var duracao_espera := 0.15 if DisplayServer.get_name() == "headless" else duracao_maxima_jumpscare
	var tem_anim := anim_player != null and anim_player.has_animation(nome_animacao_captura)
	if tem_anim:
		anim_player.speed_scale = maxf(0.1, velocidade_animacao_jumpscare)
		anim_player.stop()
		if DisplayServer.get_name() != "headless":
			var len_efetiva := anim_player.get_animation(nome_animacao_captura).length / anim_player.speed_scale
			if len_efetiva > 0.1:
				duracao_espera = minf(len_efetiva, duracao_maxima_jumpscare)

	# Sincronia frame-exact: visível + animação + áudio disparados juntos antes de qualquer await ou Tween
	_definir_visibilidade_filhos(self, true)
	visible = true
	if tem_anim:
		anim_player.play(nome_animacao_captura, 0.0)
	if audio_jumpscare != null and audio_jumpscare.stream != null and DisplayServer.get_name() != "headless":
		var dur_som := audio_jumpscare.stream.get_length()
		var inicio_som := clampf(ponto_inicio_som, 0.0, maxf(0.0, dur_som - 0.05)) if dur_som > 0.05 else 0.0
		audio_jumpscare.play(inicio_som)

	if cam != null and DisplayServer.get_name() != "headless":
		_iniciar_camera_shake(cam, duracao_espera)

	var tree := get_tree()
	if tree != null:
		if tem_anim and DisplayServer.get_name() != "headless":
			var concluiu := {"ok": false}
			var cb := func(_nome: StringName) -> void:
				concluiu["ok"] = true
			anim_player.animation_finished.connect(cb, CONNECT_ONE_SHOT)
			var decorrido := 0.0
			while not concluiu["ok"] and decorrido < duracao_espera and is_inside_tree():
				await tree.process_frame
				decorrido += get_process_delta_time()
			if anim_player.animation_finished.is_connected(cb):
				anim_player.animation_finished.disconnect(cb)
		else:
			await tree.create_timer(duracao_espera, true).timeout

	if _tween_shake != null and _tween_shake.is_valid():
		_tween_shake.kill()

	# Corte seco para tela preta no HUD antes do despertar existente na cama
	if hud_alvo != null and is_instance_valid(hud_alvo) and hud_alvo.has_method("mostrar_corte_preto_imediato"):
		hud_alvo.mostrar_corte_preto_imediato(true)

	if anim_player != null:
		anim_player.speed_scale = 1.0
	ocultar_e_desativar()
	_em_jumpscare = false

	if cam != null and is_instance_valid(cam):
		cam.h_offset = h_off_orig
		cam.v_offset = v_off_orig
		cam.fov = fov_orig

	if alvo_player != null and is_instance_valid(alvo_player):
		alvo_player.definir_controle_travado(false)

	jumpscare_concluido.emit()


func _iniciar_camera_shake(cam: Camera3D, duracao: float) -> void:
	if _tween_shake != null and _tween_shake.is_valid():
		_tween_shake.kill()
	_tween_shake = create_tween()
	var passos := maxi(6, int(roundf(duracao / 0.04)))
	var passo_dur := duracao / float(passos)
	for i in range(passos):
		var decaimento := 1.0 - (float(i) / float(passos)) * 0.2
		var amp := intensidade_camera_shake * decaimento
		var hx := randf_range(-amp, amp)
		var vy := randf_range(-amp, amp)
		_tween_shake.tween_property(cam, "h_offset", hx, passo_dur * 0.5)
		_tween_shake.parallel().tween_property(cam, "v_offset", vy, passo_dur * 0.5)
	_tween_shake.tween_property(cam, "h_offset", 0.0, 0.025)
	_tween_shake.parallel().tween_property(cam, "v_offset", 0.0, 0.025)


func _criar_som_jumpscare_fallback() -> AudioStreamWAV:
	var mix_rate := 22050
	var dur := 1.0
	var total := int(float(mix_rate) * dur)
	var dados := PackedByteArray()
	dados.resize(total * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 666
	var fase1 := 0.0
	var fase2 := 0.0
	for i in range(total):
		var t := float(i) / float(mix_rate)
		var env := minf(1.0, t / 0.015) * exp(-t * 2.5)
		var f1 := lerpf(160.0, 820.0, minf(1.0, t * 2.4))
		var f2 := lerpf(118.0, 540.0, minf(1.0, t * 1.8))
		fase1 += TAU * f1 / float(mix_rate)
		fase2 += TAU * f2 / float(mix_rate)
		var grito := signf(sin(fase1)) * 0.45 + sin(fase2) * 0.35 + rng.randf_range(-0.65, 0.65)
		var s := clampf(grito * env * 0.85, -1.0, 1.0)
		var s16 := int(clampi(roundi(s * 32767.0), -32768, 32767))
		dados[i * 2] = s16 & 0xFF
		dados[i * 2 + 1] = (s16 >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = dados
	return wav
