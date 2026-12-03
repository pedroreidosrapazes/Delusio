class_name ControladorPesadeloDia1
extends Node

## Controlador do pesadelo do Dia 1 em pesadelo.tscn.
## Mantém o jogador sozinho sob tensão (FOV + drone) enquanto o MonstroPesadelo fica oculto e desativado,
## disparando o jumpscare apenas no exato segundo em que o tempo do pesadelo acaba.

signal pesadelo_concluido()

@export_category("Tempo e Tensão do Pesadelo")
@export_range(3.0, 40.0, 0.5) var duracao_pesadelo: float = 12.0
@export_range(55.0, 90.0, 1.0) var fov_inicial: float = 75.0
@export_range(40.0, 75.0, 1.0) var fov_final_tensao: float = 58.0

@export_category("Referências da Cena")
@export var monstro: MonstroPesadelo = null
@export var player: Player = null
@export var hud: HUD = null
@export var world_environment: WorldEnvironment = null

var _timer_pesadelo: Timer = null
var _audio_tensao: AudioStreamPlayer = null
var _jumpscare_disparado: bool = false
var _tempo_decorrido: float = 0.0


func _ready() -> void:
	_resolver_referencias()
	if monstro != null and monstro.has_method("ocultar_e_desativar"):
		monstro.ocultar_e_desativar()
	_configurar_ambiente_noturno()
	_iniciar_audio_tensao()
	_iniciar_sequencia()


func _exit_tree() -> void:
	if _audio_tensao != null:
		_audio_tensao.stop()


func _resolver_referencias() -> void:
	var raiz := get_parent()
	if raiz == null:
		return
	if player == null:
		player = raiz.get_node_or_null("CharacterBody3D") as Player
		if player == null:
			player = raiz.find_child("CharacterBody3D", true, false) as Player
	if hud == null:
		hud = raiz.get_node_or_null("Hud") as HUD
	if world_environment == null:
		world_environment = raiz.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if monstro == null:
		monstro = raiz.get_node_or_null("MonstroPesadelo") as MonstroPesadelo
		if monstro == null:
			monstro = MonstroPesadelo.new()
			monstro.name = "MonstroPesadelo"
			raiz.add_child(monstro)


func _configurar_ambiente_noturno() -> void:
	if world_environment == null:
		return
	if world_environment.has_method("mudar_horario"):
		world_environment.mudar_horario(2) # EstadoDia.NOITE
	elif world_environment.environment != null:
		world_environment.environment.fog_enabled = true


func _iniciar_audio_tensao() -> void:
	if _audio_tensao == null:
		_audio_tensao = AudioStreamPlayer.new()
		_audio_tensao.name = "AudioTensaoPesadelo"
		_audio_tensao.bus = BancoAudioDelusio.resolver_bus(&"Ambiente")
		_audio_tensao.volume_db = -12.0
		_audio_tensao.stream = _criar_drone_tensao_loop()
		add_child(_audio_tensao)
	if DisplayServer.get_name() != "headless":
		_audio_tensao.play()


func _criar_drone_tensao_loop() -> AudioStreamWAV:
	var mix_rate := 16000
	var dur := 2.0
	var total := int(float(mix_rate) * dur)
	var dados := PackedByteArray()
	dados.resize(total * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var filtro := 0.0
	for i in range(total):
		var t := float(i) / float(mix_rate)
		var sub := sin(TAU * 48.0 * t) * 0.45 + sin(TAU * 97.5 * t) * 0.20
		filtro = lerpf(filtro, rng.randf_range(-1.0, 1.0), 0.14)
		var amostra := clampf((sub + filtro * 0.35) * 0.45, -1.0, 1.0)
		var s16 := int(clampi(roundi(amostra * 32767.0), -32768, 32767))
		dados[i * 2] = s16 & 0xFF
		dados[i * 2 + 1] = (s16 >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = dados
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total
	return wav


func _iniciar_sequencia() -> void:
	_jumpscare_disparado = false
	_tempo_decorrido = 0.0

	if player != null and player.camera != null:
		player.camera.fov = fov_inicial

	_timer_pesadelo = Timer.new()
	_timer_pesadelo.name = "TimerPesadelo"
	_timer_pesadelo.one_shot = true
	_timer_pesadelo.wait_time = maxf(0.5, duracao_pesadelo)
	_timer_pesadelo.timeout.connect(_ao_expirar_tempo_pesadelo)
	add_child(_timer_pesadelo)
	_timer_pesadelo.start()


func _process(delta: float) -> void:
	if _jumpscare_disparado or player == null or player.camera == null:
		return

	_tempo_decorrido += delta
	var tensao := clampf(_tempo_decorrido / maxf(0.1, duracao_pesadelo), 0.0, 1.0)
	player.camera.fov = lerpf(fov_inicial, fov_final_tensao, tensao)
	if _audio_tensao != null:
		_audio_tensao.volume_db = lerpf(-12.0, -3.0, tensao)


func _ao_expirar_tempo_pesadelo() -> void:
	_disparar_jumpscare()


func _disparar_jumpscare() -> void:
	if _jumpscare_disparado:
		return
	_jumpscare_disparado = true
	if _timer_pesadelo != null:
		_timer_pesadelo.stop()
	if _audio_tensao != null:
		_audio_tensao.stop()

	if monstro != null:
		await monstro.executar_jumpscare(player, hud)

	pesadelo_concluido.emit()
