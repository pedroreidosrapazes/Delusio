class_name Radio
extends Interactable

## Rádio interativo com legendas estilo Animal Crossing / Lethal Company,
## áudio posicional 3D sincronizado com efeito typewriter e estática direcional noturna.

signal transmissao_iniciada(dia: int)
signal legenda_atualizada(texto_completo: String, caracteres_visiveis: int)
signal frase_pausada()
signal proximidade_alterada(fator_visibilidade: float)
signal transmissao_finalizada()
signal radio_desligado()
signal estatica_direcional_tocada(zona: String)
signal programacao_musical_iniciada()
signal programacao_musical_encerrada()

const CAMINHO_MUSICA_DIA: String = "res://assets/audio/musicaDia.wav"

enum EstadoTransmissao { INATIVO = 0, DIGITANDO = 1, PAUSA_ENTRE_FRASES = 2, PAUSA_REPETICAO = 3, SINTONIZANDO = 4, LENDO_FRASE = 5 }

@export_category("Configurações do Player de Áudio")
@export var audio_player: AudioStreamPlayer3D
@export_range(2.0, 50.0, 0.5) var alcance_audicao_legenda: float = 22.0
@export var som_sintonizando: AudioStream = preload("res://assets/audio/Efeito Sonoro - Sintonizando Rádio.mp3")

@export_category("Voz Sintética e Efeito Typewriter")
## Arraste aqui os clipes curtos de fala sintética (ex: audioJornal (1), (2), (3) em .mp3/.ogg/.wav).
@export var sons_jornal: Array[AudioStream] = []
@export_range(0.5, 30.0, 0.1) var duracao_maxima_clipe_voz_s: float = 5.0
@export_range(0.01, 0.2, 0.005) var velocidade_texto: float = 0.04
@export_range(0.2, 5.0, 0.1) var pausa_padrao_entre_frases: float = 0.78
@export_range(0.5, 1.5, 0.01) var pitch_min: float = 0.95
@export_range(0.5, 1.5, 0.01) var pitch_max: float = 1.08

@export_category("Repetição Contínua do Boletim")
@export var repetir_transmissao: bool = false
@export_range(0.5, 15.0, 0.5) var pausa_entre_repeticoes: float = 3.0

@export_category("Transmissões por Dia (Legendas)")
## Lista configurável no Inspector. Cada item aceita: "dia" (int), "pausa_entre_frases" (float), "frases" (Array[String]).
@export var transmissoes_dias: Array[Dictionary] = [
	{
		"dia": 1,
		"pausa_entre_frases": 0.72,
		"frases": [
			"[RÁDIO]: Bom dia, ouvintes da Rádio Vale Verde.",
			"[RÁDIO]: A previsão para hoje é de céu limpo na região rural, ideal para seguir com a rotina no campo.",
			"[RÁDIO]: Lembramos aos produtores locais que a feira de grãos segue marcada para o próximo sábado.",
			"[RÁDIO]: Em outras notícias... As autoridades locais pedem atenção aos moradores do setor norte.",
			"[RÁDIO]: Uma mulher foi registrada como desaparecida após não retornar para casa na noite de terça-feira.",
			"[RÁDIO]: O departamento considera um caso isolado, mas recomenda trancar portas e janelas ao anoitecer.",
			"[RÁDIO]: Tenham um dia produtivo e cuidem de suas propriedades."
		]
	},
	{
		"dia": 2,
		"pausa_entre_frases": 0.78,
		"frases": [
			"[RÁDIO]: Atenção moradores da zona rural. As autoridades confirmaram novos relatos de algo rondando propriedades isoladas durante a madrugada.",
			"[RÁDIO]: Testemunhas descrevem uma figura alta nos limites das terras. Ainda não há confirmação se é um invasor ou algo mais.",
			"[RÁDIO]: Recomendamos reforçar as janelas, preparar defesas no quintal e manter a casa aquecida e trancada após o pôr do sol."
		]
	},
	{
		"dia": 3,
		"pausa_entre_frases": 0.82,
		"frases": [
			"[RÁDIO]: ...estática... Rádio Vale Verde em boletim urgente.",
			"[RÁDIO]: A perícia esteve nos limites do setor norte esta manhã. Não há sinais de nenhum invasor vindo de fora.",
			"[RÁDIO]: As pegadas encontradas na terra pertencem a botas comuns de trabalho rural... saindo e voltando para a mesma propriedade.",
			"[RÁDIO]: Moradores que vivem sozinhos devem manter a calma e evitar sair à noite. Fim do boletim."
		]
	},
	{
		"dia": 4,
		"pausa_entre_frases": 0.85,
		"frases": [
			"[RÁDIO]: ...gravação automática da Rádio Vale Verde... frequência local.",
			"[RÁDIO]: Não há mais equipe de plantão no estúdio. As estradas seguem fechadas.",
			"[RÁDIO]: Conclua o que resta em sua terra e retorne para dentro antes que caia a noite.",
			"[RÁDIO]: Fim da transmissão."
		]
	}
]

@export_category("Transmissão da Madrugada")
@export var frases_madrugada: Array[String] = [
	"...sinal instável... três horas da madrugada... moradores da zona rural devem verificar portas e janelas..."
]

@export_category("Programação Musical do Dia")
@export var musica_programacao: AudioStream = preload("res://assets/audio/musicaDia.wav")
@export_range(-24.0, 6.0, 0.5) var volume_musica_programacao_db: float = -2.0
@export_range(5.0, 40.0, 1.0) var unit_size_musica_programacao: float = 20.0
@export_range(0.0, 4.0, 0.1) var duracao_fade_parada_musica: float = 2.0

@export_category("Fallback de Áudio Longo (Opcional)")
@export var audios_dias: Array[AudioStream] = []

var _inicializado: bool = false
var _estado: int = EstadoTransmissao.INATIVO
var _dia_atual_transmissao: int = 1
var _fila_frases: Array[String] = []
var _indice_frase: int = 0
var _texto_atual: String = ""
var _caracteres_visiveis: int = 0
var _tempo_acumulado_char: float = 0.0
var _tempo_digitando_frase: float = 0.0
var _tempo_leitura_restante: float = 0.0
var _tempo_pausa_restante: float = 0.0
var _pausa_atual: float = 0.78
var _indice_som_atual: int = 0
var _ultima_proximidade: float = -1.0
var _volume_base_db: float = 0.0
var _tween_fade_voz: Tween
var _modo_audio_legado: bool = false
var _cursor_clipe_longo: float = 0.0
var _modo_madrugada: bool = false
var _em_falha_sinal: bool = false
var _falha_pendente: bool = false
var _tempo_falha_restante: float = 0.0
var _pos_char_falha: int = 0
var bloquear_desligamento_manual: bool = false
var _modo_programacao_musical: bool = false
var _encerrando_musica: bool = false
var _programacao_ja_iniciada_hoje: bool = false
var _tween_fade_musica: Tween = null
var _luz_indicadora: OmniLight3D = null
var _particulas_som: CPUParticles3D = null
var _tempo_pulso_visual: float = 0.0
var _unit_size_padrao: float = 1.0
var _attenuation_padrao: int = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
var _cutoff_padrao: float = 5000.0
var _filter_db_padrao: float = -24.0
var _max_db_padrao: float = 3.0


@export_category("Tarefa Dia 3 — Checagem Vespertina")
@export var id_tarefa: String = "sintonizar_radio_tarde"
@export var nome_exibicao: String = "Checar o rádio da sala antes de anoitecer"

var _chiado_tarde_dia3_ativo: bool = false
var _modo_fragmento_dia3: bool = false
var concluida: bool = false
var ultima_zona_estatica: String = ""

func _init() -> void:
	exigir_lanterna_a_noite = false


func _ready() -> void:
	inicializar_radio()


func _exit_tree() -> void:
	if _tween_fade_voz != null and _tween_fade_voz.is_valid():
		_tween_fade_voz.kill()
	if _tween_fade_musica != null and _tween_fade_musica.is_valid():
		_tween_fade_musica.kill()
	if audio_player != null:
		audio_player.stop()
		audio_player.stream = null
	sons_jornal.clear()
	audios_dias.clear()


## Garante inicialização mesmo quando o script é anexado dinamicamente via set_script().
func inicializar_radio() -> void:
	if _inicializado:
		return
	_inicializado = true
	exigir_lanterna_a_noite = false
	add_to_group("radio")
	set_process(true)
	prompt_interacao = "Desligar Rádio"
	_garantir_audio_player()
	_garantir_feedback_visual_radio()
	_garantir_sons_jornal_fallback()
	BancoAudioDelusio.precarregar_sfx([&"radio_clique", &"radio_estatica"])
	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia_radio):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia_radio)
	var dia_init := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_ao_iniciar_novo_dia_radio(dia_init)


func _garantir_audio_player() -> void:
	if audio_player == null:
		audio_player = get_node_or_null("AudioPlayer") as AudioStreamPlayer3D
	if audio_player == null:
		audio_player = get_node_or_null("AudioStreamPlayer3D") as AudioStreamPlayer3D
	if audio_player == null:
		for filho in get_children():
			if filho is AudioStreamPlayer3D:
				audio_player = filho
				break

	if audio_player == null:
		audio_player = AudioStreamPlayer3D.new()
		audio_player.name = "AudioPlayer"
		audio_player.bus = BancoAudioDelusio.resolver_bus(&"SFX")
		audio_player.max_distance = alcance_audicao_legenda
		add_child(audio_player)
	else:
		audio_player.bus = BancoAudioDelusio.resolver_bus(&"SFX")
		if audio_player.max_distance <= 0.0 or audio_player.max_distance < alcance_audicao_legenda:
			audio_player.max_distance = alcance_audicao_legenda

	_volume_base_db = audio_player.volume_db
	_unit_size_padrao = audio_player.unit_size
	_attenuation_padrao = audio_player.attenuation_model
	_cutoff_padrao = audio_player.attenuation_filter_cutoff_hz
	_filter_db_padrao = audio_player.attenuation_filter_db
	_max_db_padrao = audio_player.max_db

	if not audio_player.finished.is_connected(_ao_audio_player_finalizado):
		audio_player.finished.connect(_ao_audio_player_finalizado)


func _restaurar_configuracao_audio_padrao() -> void:
	if audio_player == null:
		return
	audio_player.bus = BancoAudioDelusio.resolver_bus(&"SFX")
	audio_player.max_distance = alcance_audicao_legenda
	audio_player.unit_size = _unit_size_padrao
	audio_player.attenuation_model = _attenuation_padrao
	audio_player.attenuation_filter_cutoff_hz = _cutoff_padrao
	audio_player.attenuation_filter_db = _filter_db_padrao
	audio_player.max_db = _max_db_padrao
	audio_player.volume_db = _volume_base_db
	audio_player.pitch_scale = 1.0


func _garantir_feedback_visual_radio() -> void:
	if _luz_indicadora == null or not is_instance_valid(_luz_indicadora):
		_luz_indicadora = get_node_or_null("LuzIndicadoraRadio") as OmniLight3D
		if _luz_indicadora == null:
			_luz_indicadora = OmniLight3D.new()
			_luz_indicadora.name = "LuzIndicadoraRadio"
			_luz_indicadora.position = Vector3(0.0, 0.14, 0.14)
			_luz_indicadora.light_color = Color(1.0, 0.74, 0.36, 1.0)
			_luz_indicadora.light_energy = 0.45
			_luz_indicadora.omni_range = 1.5
			_luz_indicadora.omni_attenuation = 1.4
			_luz_indicadora.shadow_enabled = false
			_luz_indicadora.visible = false
			add_child(_luz_indicadora)

	if _particulas_som == null or not is_instance_valid(_particulas_som):
		_particulas_som = get_node_or_null("ParticulasOndasRadio") as CPUParticles3D
		if _particulas_som == null:
			_particulas_som = CPUParticles3D.new()
			_particulas_som.name = "ParticulasOndasRadio"
			_particulas_som.position = Vector3(0.0, 0.16, 0.08)
			_particulas_som.emitting = false
			_particulas_som.amount = 5
			_particulas_som.lifetime = 1.25
			_particulas_som.randomness = 0.35
			_particulas_som.direction = Vector3(0.0, 1.0, 0.0)
			_particulas_som.spread = 28.0
			_particulas_som.gravity = Vector3(0.0, 0.12, 0.0)
			_particulas_som.initial_velocity_min = 0.22
			_particulas_som.initial_velocity_max = 0.40
			_particulas_som.scale_amount_min = 0.7
			_particulas_som.scale_amount_max = 1.15

			var quad := QuadMesh.new()
			quad.size = Vector2(0.04, 0.04)
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.albedo_color = Color(1.0, 0.91, 0.62, 0.65)
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			quad.material = mat
			_particulas_som.mesh = quad
			_particulas_som.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_particulas_som)


func _atualizar_feedback_visual_radio() -> void:
	var em_transmissao := esta_transmitindo()
	var em_musica := _modo_programacao_musical
	if _luz_indicadora != null and is_instance_valid(_luz_indicadora):
		_luz_indicadora.visible = em_transmissao or em_musica or _chiado_tarde_dia3_ativo
	if _particulas_som != null and is_instance_valid(_particulas_som):
		_particulas_som.emitting = (em_musica or _chiado_tarde_dia3_ativo) and is_inside_tree()


func _ao_audio_player_finalizado() -> void:
	if _modo_programacao_musical and not _encerrando_musica and audio_player != null and audio_player.stream != null:
		audio_player.play()


const SOM_JORNAL_FALLBACK: AudioStream = preload("res://assets/audio/sfx/audioJornal (2).mp3")


func _garantir_sons_jornal_fallback() -> void:
	if not _obter_sons_validos().is_empty():
		return

	if SOM_JORNAL_FALLBACK != null:
		sons_jornal.append(SOM_JORNAL_FALLBACK)
		return

	var candidatos: Array[String] = [
		"res://assets/audio/sfx/audioJornal (2).mp3"
	]

	for caminho in candidatos:
		if ResourceLoader.exists(caminho):
			var recurso := load(caminho) as AudioStream
			if recurso != null:
				sons_jornal.append(recurso)


func esta_transmitindo() -> bool:
	return _estado != EstadoTransmissao.INATIVO or _modo_audio_legado


func esta_tocando_musica_programacao() -> bool:
	return _modo_programacao_musical


func resetar_ciclo_programacao_dia() -> void:
	_programacao_ja_iniciada_hoje = false


func obter_texto_atual() -> String:
	return _texto_atual


func obter_caracteres_visiveis() -> int:
	return _caracteres_visiveis


func obter_fator_proximidade_atual() -> float:
	return _calcular_fator_proximidade()


## Chamado pelo GameManager.gd ao iniciar um novo dia.
func tocar_noticia(dia: int) -> void:
	inicializar_radio()
	_encerrar_musica_programacao_imediato(false)
	_interromper_transmissao_interna(false)
	_restaurar_configuracao_audio_padrao()

	if audio_player == null:
		push_warning("Radio: Nenhum nó AudioStreamPlayer3D disponível.")
		return

	_dia_atual_transmissao = dia
	var dados_dia := _obter_dados_dia(dia)
	var frases_brutas: Array = dados_dia.get("frases", [])
	_fila_frases.clear()
	for f in frases_brutas:
		var texto := str(f).strip_edges()
		if not texto.is_empty():
			_fila_frases.append(texto)

	if _fila_frases.is_empty():
		var indice_legado := dia - 1
		if indice_legado >= 0 and indice_legado < audios_dias.size() and audios_dias[indice_legado] != null:
			_modo_audio_legado = true
			audio_player.volume_db = _volume_base_db
			audio_player.pitch_scale = 1.0
			audio_player.stream = audios_dias[indice_legado]
			audio_player.play()
			print("Rádio: Tocando transmissão legada do Dia ", dia)
		else:
			print("Rádio: Sem transmissões cadastradas para o Dia ", dia)
		return

	_pausa_atual = float(dados_dia.get("pausa_entre_frases", pausa_padrao_entre_frases))
	_indice_frase = 0
	interacao_ativa = true
	prompt_interacao = "Desligar Rádio"

	if som_sintonizando != null:
		_desativar_loop_stream(som_sintonizando)
		_estado = EstadoTransmissao.SINTONIZANDO
		var dur_sint := som_sintonizando.get_length()
		_tempo_pausa_restante = dur_sint if dur_sint > 0.1 else 2.5
		audio_player.volume_db = _volume_base_db
		audio_player.pitch_scale = 1.0
		audio_player.stream = som_sintonizando
		audio_player.play()
		_atualizar_proximidade_ouvinte(true)
		print("Rádio: Sintonizando antes do boletim do Dia ", dia)
		return

	transmissao_iniciada.emit(dia)
	_atualizar_proximidade_ouvinte(true)
	_iniciar_frase_atual()
	_atualizar_feedback_visual_radio()
	print("Rádio: Iniciando boletim sincronizado do Dia ", dia)


## Inicia a programação musical contínua do rádio (musicaDia) após o boletim matinal e início das tarefas.
func iniciar_musica_programacao() -> void:
	inicializar_radio()
	if audio_player == null:
		return

	_interromper_transmissao_interna(false)

	if musica_programacao == null and ResourceLoader.exists(CAMINHO_MUSICA_DIA):
		musica_programacao = load(CAMINHO_MUSICA_DIA) as AudioStream
	if musica_programacao == null:
		push_warning("Radio: Faixa musicaDia não encontrada em %s" % CAMINHO_MUSICA_DIA)
		return

	_habilitar_loop_stream(musica_programacao)

	if _tween_fade_musica != null and _tween_fade_musica.is_valid():
		_tween_fade_musica.kill()

	_modo_programacao_musical = true
	_encerrando_musica = false
	_programacao_ja_iniciada_hoje = true
	bloquear_desligamento_manual = false
	interacao_ativa = true
	prompt_interacao = "Desligar Rádio (Tocando programação musical)"

	# Toca a faixa limpa (sem bus/filtros/EQ extras, pois musicaDia já possui efeito de rádio)
	audio_player.bus = BancoAudioDelusio.resolver_bus(&"SFX")
	audio_player.max_distance = 0.0
	audio_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	audio_player.unit_size = unit_size_musica_programacao
	audio_player.attenuation_filter_cutoff_hz = 20500.0
	audio_player.attenuation_filter_db = 0.0
	audio_player.max_db = 3.0
	audio_player.pitch_scale = 1.0
	audio_player.volume_db = volume_musica_programacao_db
	audio_player.stream = musica_programacao
	audio_player.play()

	_atualizar_feedback_visual_radio()
	programacao_musical_iniciada.emit()
	print("Rádio: Programação musical limpa iniciada (alcance global na fazenda).")


func parar_musica_programacao_suave(duracao: float = -1.0) -> void:
	if not _modo_programacao_musical:
		return

	var tempo_fade := duracao if duracao >= 0.0 else duracao_fade_parada_musica
	if tempo_fade <= 0.05 or DisplayServer.get_name() == "headless" or not is_inside_tree():
		_encerrar_musica_programacao_imediato(true)
		return

	_encerrando_musica = true
	if _tween_fade_musica != null and _tween_fade_musica.is_valid():
		_tween_fade_musica.kill()

	_tween_fade_musica = create_tween()
	if audio_player != null and audio_player.playing:
		_tween_fade_musica.tween_property(audio_player, "volume_db", -48.0, tempo_fade).set_trans(Tween.TRANS_SINE)
	_tween_fade_musica.tween_callback(func() -> void:
		_encerrar_musica_programacao_imediato(true)
	)


func _encerrar_musica_programacao_imediato(tocar_estalo: bool) -> void:
	var estava_tocando := _modo_programacao_musical
	_modo_programacao_musical = false
	_encerrando_musica = false
	if _tween_fade_musica != null and _tween_fade_musica.is_valid():
		_tween_fade_musica.kill()

	if audio_player != null and estava_tocando:
		audio_player.stop()
		audio_player.stream = null

	_restaurar_configuracao_audio_padrao()
	if estava_tocando:
		prompt_interacao = "Sintonizar Rádio"
		_atualizar_feedback_visual_radio()
		if tocar_estalo and is_inside_tree():
			BancoAudioDelusio.tocar_3d(self, &"radio_clique", global_position, -4.0, 14.0)
		programacao_musical_encerrada.emit()


func _habilitar_loop_stream(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		if wav.loop_end <= 0 and wav.mix_rate > 0:
			var amostras := roundi(wav.get_length() * float(wav.mix_rate))
			if amostras > 0:
				wav.loop_end = amostras
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true


func parar_radio(silencioso: bool = false) -> void:
	var estava_ativo := esta_transmitindo() or _modo_programacao_musical or (audio_player != null and audio_player.playing)
	_encerrar_musica_programacao_imediato(false)
	_interromper_transmissao_interna(true)
	_restaurar_configuracao_audio_padrao()
	_atualizar_feedback_visual_radio()
	if estava_ativo and not silencioso:
		if is_inside_tree():
			BancoAudioDelusio.tocar_3d(self, &"radio_clique", global_position, -4.0, 14.0)
		print("Rádio desligado.")


func tocar_transmissao_madrugada() -> void:
	inicializar_radio()
	_encerrar_musica_programacao_imediato(false)
	_interromper_transmissao_interna(false)
	_restaurar_configuracao_audio_padrao()
	if audio_player == null:
		return

	_modo_madrugada = true
	_fila_frases.clear()
	for f in frases_madrugada:
		var t := str(f).strip_edges()
		if not t.is_empty():
			_fila_frases.append(t)
	if _fila_frases.is_empty():
		return

	_pausa_atual = 1.4
	_indice_frase = 0
	interacao_ativa = true
	prompt_interacao = "Desligar Rádio"
	audio_player.pitch_scale = 1.0
	transmissao_iniciada.emit(_dia_atual_transmissao)
	_atualizar_proximidade_ouvinte(true)
	_iniciar_frase_atual()


func tocar_estatica_direcional(zona: String) -> void:
	_garantir_audio_player()
	ultima_zona_estatica = zona
	BancoAudioDelusio.tocar_3d(self, &"radio_estatica", global_position, -2.0, 24.0)
	estatica_direcional_tocada.emit(zona)
	print("Rádio: Estática direcional indicando atividade perto de ", zona)

func _ao_iniciar_novo_dia_radio(dia: int) -> void:
	_chiado_tarde_dia3_ativo = false
	_modo_fragmento_dia3 = false
	concluida = false
	if dia == 3:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")
	_atualizar_feedback_visual_radio()


func iniciar_chiado_tarde_dia3() -> void:
	inicializar_radio()
	if _chiado_tarde_dia3_ativo or concluida:
		return
	_encerrar_musica_programacao_imediato(false)
	_interromper_transmissao_interna(false)
	_restaurar_configuracao_audio_padrao()

	_chiado_tarde_dia3_ativo = true
	bloquear_desligamento_manual = false
	interacao_ativa = true
	prompt_interacao = "Checar Rádio"
	if audio_player != null:
		var stream_est := BancoAudioDelusio.obter_sfx(&"radio_estatica")
		if stream_est != null:
			_habilitar_loop_stream(stream_est)
			audio_player.stream = stream_est
			audio_player.volume_db = _volume_base_db + 1.5
			audio_player.pitch_scale = 0.92
			audio_player.play()
	_atualizar_feedback_visual_radio()


func _executar_fragmento_tarde_dia3() -> void:
	_chiado_tarde_dia3_ativo = false
	if audio_player != null:
		audio_player.stop()
		_restaurar_configuracao_audio_padrao()

	if is_inside_tree():
		BancoAudioDelusio.tocar_3d(self, &"radio_estatica", global_position, -1.0, 20.0)

	_modo_fragmento_dia3 = true
	_modo_madrugada = false
	_fila_frases = ["...ninguém entrou na fazenda... você nunca saiu de casa..."]
	_pausa_atual = 0.9
	_indice_frase = 0
	bloquear_desligamento_manual = true
	interacao_ativa = true
	prompt_interacao = "Desligar Rádio"
	transmissao_iniciada.emit(3)
	_atualizar_proximidade_ouvinte(true)
	_iniciar_frase_atual()
	_atualizar_feedback_visual_radio()

	if DisplayServer.get_name() == "headless":
		_concluir_fragmento_tarde_dia3()


func _concluir_fragmento_tarde_dia3() -> void:
	_modo_fragmento_dia3 = false
	bloquear_desligamento_manual = false
	concluida = true
	_interromper_transmissao_interna(false)
	prompt_interacao = "Sintonizar Rádio"
	_atualizar_feedback_visual_radio()
	if GameManager.instance != null:
		GameManager.instance.radio_chiado_tarde_ativo = false
		GameManager.instance.radio_tarde_checado = true
		if DisplayServer.get_name() != "headless":
			GameManager.instance.mostrar_pensamento("Esse rádio velho está pifando... Vou trancar tudo e ir dormir.", 4.5)
		GameManager.instance.concluir_tarefa("sintonizar_radio_tarde")


func _executar_interacao(_jogador: Node3D) -> void:
	if _chiado_tarde_dia3_ativo:
		_executar_fragmento_tarde_dia3()
		return

	if _modo_programacao_musical:
		parar_radio()
		return

	if esta_transmitindo() or (audio_player != null and audio_player.playing):
		if bloquear_desligamento_manual:
			if GameManager.instance != null and DisplayServer.get_name() != "headless":
				GameManager.instance.mostrar_pensamento("Preciso ouvir o boletim até o fim.", 2.8)
			return
		parar_radio()
		return

	var gerente := GameManager.instance
	if gerente != null and gerente.dia_atual == 3 and not gerente.esta_tarefa_concluida("sintonizar_radio_tarde") and not _chiado_tarde_dia3_ativo:
		if is_inside_tree():
			BancoAudioDelusio.tocar_3d(self, &"radio_clique", global_position, -4.0, 14.0)
		if DisplayServer.get_name() != "headless":
			gerente.mostrar_pensamento("Ainda preciso checar o terreno lá fora antes de entardecer.", 3.2)
		return

	if gerente != null and gerente.horario_atual < 2 and not gerente.evento_madrugada_ativo and _programacao_ja_iniciada_hoje:
		if is_inside_tree():
			BancoAudioDelusio.tocar_3d(self, &"radio_clique", global_position, -4.0, 14.0)
		iniciar_musica_programacao()
		return

	if is_inside_tree():
		BancoAudioDelusio.tocar_3d(self, &"radio_clique", global_position, -4.0, 14.0)
	if gerente != null and DisplayServer.get_name() != "headless":
		gerente.mostrar_pensamento("Apenas um chiado calmo na frequência local.", 3.0)


func _process(delta: float) -> void:
	_tempo_pulso_visual += delta
	_atualizar_feedback_visual_radio()

	if _luz_indicadora != null and is_instance_valid(_luz_indicadora) and _luz_indicadora.visible:
		_luz_indicadora.light_energy = 0.42 + 0.12 * sin(_tempo_pulso_visual * 5.2)

	if _modo_programacao_musical:
		if audio_player != null and not _encerrando_musica:
			var pos_ouvinte := _obter_posicao_ouvinte()
			if pos_ouvinte != Vector3.INF:
				var dist := global_position.distance_to(pos_ouvinte)
				var boost_distancia := clampf(maxf(0.0, dist - 32.0) * 0.14, 0.0, 7.0)
				audio_player.volume_db = volume_musica_programacao_db + boost_distancia
		return

	if _modo_audio_legado:
		if audio_player != null and not audio_player.playing:
			if repetir_transmissao:
				audio_player.play()
			else:
				_modo_audio_legado = false
		return

	if _estado == EstadoTransmissao.INATIVO:
		return

	_atualizar_proximidade_ouvinte(false)

	match _estado:
		EstadoTransmissao.SINTONIZANDO:
			_tempo_pausa_restante -= delta
			if audio_player == null or not audio_player.playing or _tempo_pausa_restante <= 0.0:
				if audio_player != null and audio_player.playing:
					audio_player.stop()
				transmissao_iniciada.emit(_dia_atual_transmissao)
				_atualizar_proximidade_ouvinte(true)
				_iniciar_frase_atual()
				print("Rádio: Iniciando boletim sincronizado do Dia ", _dia_atual_transmissao)
		EstadoTransmissao.DIGITANDO:
			_tempo_digitando_frase += delta
			_processar_digitacao(delta)
		EstadoTransmissao.LENDO_FRASE:
			_tempo_leitura_restante -= delta
			if _tempo_leitura_restante <= 0.0:
				_iniciar_pausa_apos_leitura()
		EstadoTransmissao.PAUSA_ENTRE_FRASES:
			_tempo_pausa_restante -= delta
			if _tempo_pausa_restante <= 0.0:
				_indice_frase += 1
				if _indice_frase < _fila_frases.size():
					_iniciar_frase_atual()
				else:
					_concluir_ciclo_boletim()
		EstadoTransmissao.PAUSA_REPETICAO:
			_tempo_pausa_restante -= delta
			if _tempo_pausa_restante <= 0.0:
				_reiniciar_ciclo_boletim()


func _iniciar_frase_atual() -> void:
	if _indice_frase < 0 or _indice_frase >= _fila_frases.size():
		_concluir_ciclo_boletim()
		return

	_texto_atual = _fila_frases[_indice_frase]
	_caracteres_visiveis = mini(1, _texto_atual.length())
	_tempo_acumulado_char = 0.0
	_tempo_digitando_frase = 0.0
	_tempo_leitura_restante = 0.0
	_em_falha_sinal = false
	_falha_pendente = _modo_madrugada and _indice_frase < 3 and _texto_atual.length() > 16
	_pos_char_falha = _texto_atual.length() / 2
	_estado = EstadoTransmissao.DIGITANDO

	legenda_atualizada.emit(_texto_atual, _caracteres_visiveis)
	_tocar_proximo_clipe_vocal()


static func calcular_tempo_exibicao_frase(texto: String) -> float:
	return clampf(1.8 + (float(texto.length()) * 0.048), 2.8, 6.5)


func _processar_digitacao(delta: float) -> void:
	var total_chars := _texto_atual.length()
	if total_chars <= 0:
		_entrar_em_pausa_frase()
		return

	if _em_falha_sinal:
		_tempo_falha_restante -= delta
		if _tempo_falha_restante <= 0.0:
			_em_falha_sinal = false
			if audio_player != null:
				audio_player.pitch_scale = randf_range(minf(pitch_min, pitch_max), maxf(pitch_min, pitch_max))
			legenda_atualizada.emit(_texto_atual, _caracteres_visiveis)
		return

	_tempo_acumulado_char += delta
	var passo := maxf(0.005, velocidade_texto)

	while _tempo_acumulado_char >= passo and _caracteres_visiveis < total_chars:
		_tempo_acumulado_char -= passo
		_caracteres_visiveis += 1
		if _falha_pendente and _caracteres_visiveis >= _pos_char_falha:
			_falha_pendente = false
			_em_falha_sinal = true
			_tempo_falha_restante = 0.5
			if audio_player != null:
				audio_player.pitch_scale = 0.65
			var prefixo := _texto_atual.substr(0, _caracteres_visiveis)
			var texto_chiado := prefixo + "...#%&..." + _texto_atual.substr(_caracteres_visiveis)
			legenda_atualizada.emit(texto_chiado, _caracteres_visiveis + 9)
			return
		legenda_atualizada.emit(_texto_atual, _caracteres_visiveis)

	var restantes := total_chars - _caracteres_visiveis
	if restantes > 3:
		if audio_player != null:
			if not audio_player.playing:
				_cursor_clipe_longo = 0.0
				_tocar_proximo_clipe_vocal()
			elif audio_player.get_playback_position() >= duracao_maxima_clipe_voz_s:
				_cursor_clipe_longo = 0.0
				_tocar_proximo_clipe_vocal()
	elif _caracteres_visiveis >= total_chars:
		_entrar_em_pausa_frase()


func _entrar_em_pausa_frase() -> void:
	_parar_voz_suavemente()
	var tempo_alvo_leitura := calcular_tempo_exibicao_frase(_texto_atual)
	_tempo_leitura_restante = maxf(0.45, tempo_alvo_leitura - _tempo_digitando_frase)
	_estado = EstadoTransmissao.LENDO_FRASE


func _iniciar_pausa_apos_leitura() -> void:
	_estado = EstadoTransmissao.PAUSA_ENTRE_FRASES
	frase_pausada.emit()
	# Fade-out da legenda (0.18s) + pausa limpa de 0.65s–0.90s antes da próxima frase
	var pausa_silencio := clampf(_pausa_atual, 0.65, 0.90)
	_tempo_pausa_restante = 0.18 + pausa_silencio
	_parar_voz_suavemente()


func _concluir_ciclo_boletim() -> void:
	_parar_voz_suavemente()
	if _modo_fragmento_dia3:
		_concluir_fragmento_tarde_dia3()
		return
	if _modo_madrugada:
		_modo_madrugada = false
		transmissao_finalizada.emit()
		parar_radio()
		return
	if repetir_transmissao and not _fila_frases.is_empty():
		_estado = EstadoTransmissao.PAUSA_REPETICAO
		_tempo_pausa_restante = maxf(0.5, pausa_entre_repeticoes)
		transmissao_finalizada.emit()
	else:
		_estado = EstadoTransmissao.INATIVO
		bloquear_desligamento_manual = false
		prompt_interacao = "Sintonizar Rádio"
		_atualizar_feedback_visual_radio()
		transmissao_finalizada.emit()


func _reiniciar_ciclo_boletim() -> void:
	if _fila_frases.is_empty():
		_estado = EstadoTransmissao.INATIVO
		return
	_indice_frase = 0
	_cursor_clipe_longo = 0.0
	transmissao_iniciada.emit(_dia_atual_transmissao)
	_atualizar_proximidade_ouvinte(true)
	_iniciar_frase_atual()


func _interromper_transmissao_interna(emitir_desligado: bool) -> void:
	_estado = EstadoTransmissao.INATIVO
	_modo_audio_legado = false
	_fila_frases.clear()
	_texto_atual = ""
	_caracteres_visiveis = 0
	_ultima_proximidade = -1.0
	_cursor_clipe_longo = 0.0
	_modo_madrugada = false
	_em_falha_sinal = false
	_falha_pendente = false
	prompt_interacao = "Sintonizar Rádio"

	if _tween_fade_voz and _tween_fade_voz.is_valid():
		_tween_fade_voz.kill()

	if audio_player != null:
		audio_player.stop()
		audio_player.volume_db = _volume_base_db
		audio_player.pitch_scale = 1.0

	if emitir_desligado:
		radio_desligado.emit()


func _tocar_proximo_clipe_vocal() -> void:
	if audio_player == null:
		return

	var validos := _obter_sons_validos()
	if validos.is_empty():
		return

	if _tween_fade_voz and _tween_fade_voz.is_valid():
		_tween_fade_voz.kill()

	var novo_indice := 0
	if validos.size() > 1:
		novo_indice = randi() % validos.size()
		if novo_indice == _indice_som_atual:
			novo_indice = (_indice_som_atual + 1) % validos.size()
	_indice_som_atual = novo_indice
	var clipe: AudioStream = validos[_indice_som_atual]
	_desativar_loop_stream(clipe)

	audio_player.volume_db = _volume_base_db
	audio_player.pitch_scale = randf_range(minf(pitch_min, pitch_max), maxf(pitch_min, pitch_max))
	audio_player.stream = clipe

	# Limita o clipe vocal aos primeiros duracao_maxima_clipe_voz_s (5s) para evitar sons indesejados no restante do áudio
	var duracao := minf(clipe.get_length(), duracao_maxima_clipe_voz_s)
	var inicio := 0.0
	if duracao > 1.5:
		if _cursor_clipe_longo >= duracao - 0.8:
			_cursor_clipe_longo = 0.0
		inicio = clampf(_cursor_clipe_longo, 0.0, maxf(0.0, duracao - 0.8))
	audio_player.play(inicio)


func _parar_voz_suavemente() -> void:
	if audio_player == null or not audio_player.playing:
		return

	if audio_player.stream != null and audio_player.stream.get_length() > 1.5:
		var pos := audio_player.get_playback_position()
		_cursor_clipe_longo = pos if pos < duracao_maxima_clipe_voz_s - 0.5 else 0.0

	if _tween_fade_voz and _tween_fade_voz.is_valid():
		_tween_fade_voz.kill()

	_tween_fade_voz = create_tween()
	_tween_fade_voz.tween_property(audio_player, "volume_db", -42.0, 0.08)
	_tween_fade_voz.tween_callback(func() -> void:
		if audio_player != null:
			audio_player.stop()
			audio_player.volume_db = _volume_base_db
	)


func _obter_sons_validos() -> Array[AudioStream]:
	var lista: Array[AudioStream] = []
	for s in sons_jornal:
		if s != null:
			lista.append(s)
	return lista


func _desativar_loop_stream(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = false
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = false


func _obter_dados_dia(dia: int) -> Dictionary:
	for item in transmissoes_dias:
		if int(item.get("dia", -1)) == dia:
			return item

	if dia > transmissoes_dias.size() and not transmissoes_dias.is_empty():
		return _gerar_boletim_endless(dia)

	var idx := dia - 1
	if idx >= 0 and idx < transmissoes_dias.size():
		return transmissoes_dias[idx]

	return {}


func _gerar_boletim_endless(dia: int) -> Dictionary:
	var rotacao: Array[Array] = [
		[
			"[RÁDIO]: ...estática forte... Rádio Vale Verde — registro automático do Dia %d." % dia,
			"[RÁDIO]: Neblina densa cobrindo toda a fazenda ao entardecer. Conclua os reparos antes que escureça.",
			"[RÁDIO]: Use os armários em silêncio se ouvir passos pesados perto da cerca."
		],
		[
			"[RÁDIO]: ...frequência de emergência do Dia %d... oscilação na rede elétrica rural." % dia,
			"[RÁDIO]: Se a energia da casa cair durante a noite, verifique o quadro de fusíveis externo.",
			"[RÁDIO]: A mata ao sul continua fechada em breu absoluto — não avance sem lanterna."
		],
		[
			"[RÁDIO]: ...sinal intermitente... boletim meteorológico isolado do Dia %d." % dia,
			"[RÁDIO]: Atividade noturna intensificada ao redor do celeiro e do pátio.",
			"[RÁDIO]: Vigie pela janela sem chamar atenção direta com o facho da lanterna."
		],
		[
			"[RÁDIO]: ...transmissão repetidora automática... Dia %d na fazenda." % dia,
			"[RÁDIO]: O cair da tarde está chegando mais rápido. Priorize horta, cocho, bomba e caixa d'água.",
			"[RÁDIO]: Mantenha a lanterna desligada dentro da casa iluminada e ao se esconder."
		]
	]
	var idx_ciclo := posmod(dia - 1, rotacao.size())
	return {
		"dia": dia,
		"pausa_entre_frases": 1.6,
		"frases": rotacao[idx_ciclo]
	}


func _atualizar_proximidade_ouvinte(forcar_emissao: bool) -> void:
	var fator := _calcular_fator_proximidade()
	if forcar_emissao or not is_equal_approx(fator, _ultima_proximidade):
		_ultima_proximidade = fator
		proximidade_alterada.emit(fator)


func _calcular_fator_proximidade() -> float:
	var pos_ouvinte := _obter_posicao_ouvinte()
	if pos_ouvinte == Vector3.INF:
		return 1.0

	var alcance := alcance_audicao_legenda
	if audio_player != null and audio_player.max_distance > 0.0:
		alcance = maxf(alcance_audicao_legenda, audio_player.max_distance)

	if alcance <= 0.01:
		return 1.0

	var dist := global_position.distance_to(pos_ouvinte)
	if dist >= alcance:
		return 0.0

	var inicio_fade := alcance * 0.65
	if dist <= inicio_fade:
		return 1.0

	return clampf(1.0 - ((dist - inicio_fade) / maxf(0.01, alcance - inicio_fade)), 0.0, 1.0)


func _obter_posicao_ouvinte() -> Vector3:
	var tree := get_tree()
	if tree == null:
		return Vector3.INF

	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if cam != null and is_instance_valid(cam):
			return cam.global_position

	var jogador := tree.get_first_node_in_group("player") as Node3D
	if jogador != null and is_instance_valid(jogador):
		return jogador.global_position

	return Vector3.INF
