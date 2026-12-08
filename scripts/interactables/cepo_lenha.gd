class_name CepoLenha
extends Interactable

## Estação de corte de lenha inspirada em Dread Fields.
## Fluxo em 2 passos: [E] coloca tora no cepo -> [E] ou Clique Esquerdo racha a tora em duas metades físicas.

signal tora_colocada(restantes: int)
signal tora_rachada(rachadas: int, meta: int)
signal tarefa_lenha_concluida(id_tarefa: String)

@export_category("Configurações da Tarefa")
@export var id_tarefa: String = "cortar_lenha"
@export var nome_exibicao: String = "Cortar lenha no cepo"
@export_range(1, 20, 1) var toras_necessarias: int = 4
@export var exigir_machado_encostado: bool = false

@export_category("Modelos e Áudio (Opcionais)")
@export var cena_tora_inteira: PackedScene
@export var cena_meia_tora: PackedScene
@export var cena_meia_tora_dir: PackedScene
@export var som_colocar: AudioStream
@export var som_rachar: AudioStream

var concluida: bool = false
var toras_rachadas: int = 0

var _tem_tora_no_cepo: bool = false
var _cortando: bool = false
var _metades_no_chao: Array[Node3D] = []

@onready var ponto_tora: Marker3D = get_node_or_null("PontoTora") as Marker3D
@onready var audio_machado: AudioStreamPlayer3D = get_node_or_null("AudioMachado") as AudioStreamPlayer3D
@onready var particulas_lascas: CPUParticles3D = get_node_or_null("ParticulasLascas") as CPUParticles3D
@onready var _tora_visual: Node3D = get_node_or_null("ToraInteira") as Node3D


func _ready() -> void:
	exigir_lanterna_a_noite = false
	add_to_group("tarefas")
	_garantir_estrutura_minima()
	_atualizar_prompt()

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)


func pode_interagir() -> bool:
	return interacao_ativa and not concluida and not _cortando


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return
	if GameManager.instance != null and not GameManager.instance.verificar_permissao_tarefa(id_tarefa, true):
		return

	var player := _resolver_player(jogador)

	# Se houver um machado encostado no cepo ainda não pego, equipa-o primeiro
	var machado_cepo := get_node_or_null("MachadoEncostado") as Node3D
	if machado_cepo != null and machado_cepo.visible:
		machado_cepo.visible = false
		if player != null and player.has_method("equipar_machado"):
			player.equipar_machado()
		if GameManager.instance != null:
			GameManager.instance.status_temporario.emit("Machado pego.")
		_atualizar_prompt()
		return

	if not _tem_tora_no_cepo:
		_colocar_tora()
	else:
		_rachar_tora(player)

	interagiu.emit(player)


func _colocar_tora() -> void:
	if toras_rachadas >= toras_necessarias:
		return
	_tem_tora_no_cepo = true
	if _tora_visual != null:
		_tora_visual.visible = true
	if audio_machado != null and som_colocar != null:
		audio_machado.stream = som_colocar
		audio_machado.pitch_scale = randf_range(0.95, 1.05)
		audio_machado.play()
	_atualizar_prompt()
	tora_colocada.emit(toras_necessarias - toras_rachadas)


func _rachar_tora(player: Player) -> void:
	if player != null:
		if "tem_machado" in player and not player.tem_machado:
			if GameManager.instance != null and GameManager.instance.has_method("mostrar_pensamento"):
				GameManager.instance.mostrar_pensamento("Preciso pegar o machado dentro do paiol primeiro.", 3.2)
			elif player.has_method("mostrar_aviso"):
				player.mostrar_aviso("Preciso pegar o machado dentro do paiol primeiro.")
			return
		if player.has_method("esta_com_machado_selecionado") and not player.esta_com_machado_selecionado():
			if player.has_method("mostrar_aviso"):
				player.mostrar_aviso("Selecione o machado na hotbar para cortar.")
			return

	if _iniciar_timing_micro_interacao(
		player,
		func() -> void: _executar_rachar_tora(player),
		"Rachar lenha (%d/%d)" % [toras_rachadas + 1, toras_necessarias]
	):
		return

	_executar_rachar_tora(player)


func _executar_rachar_tora(player: Player) -> void:
	if concluida or _cortando or not _tem_tora_no_cepo:
		return

	_cortando = true

	if player != null and player.has_method("animar_golpe_machado"):
		player.animar_golpe_machado()

	# Pequeno delay sincronizado com a descida do machado
	await get_tree().create_timer(0.25).timeout
	if not is_inside_tree():
		return

	_tem_tora_no_cepo = false
	if _tora_visual != null:
		_tora_visual.visible = false

	if audio_machado != null and som_rachar != null:
		audio_machado.stream = som_rachar
		audio_machado.pitch_scale = randf_range(0.9, 1.1)
		audio_machado.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"tarefa_cerca", global_position, -2.0, 18.0)

	if particulas_lascas != null:
		particulas_lascas.restart()
		particulas_lascas.emitting = true

	_gerar_metades_rachadas()

	toras_rachadas += 1
	_cortando = false
	tora_rachada.emit(toras_rachadas, toras_necessarias)

	if toras_rachadas >= toras_necessarias and not concluida:
		concluida = true
		interacao_ativa = false
		tarefa_lenha_concluida.emit(id_tarefa)
		_notificar_game_manager()

	_atualizar_prompt()


func _gerar_metades_rachadas() -> void:
	var origem := ponto_tora.global_position if ponto_tora != null else global_position + Vector3(0.0, 0.75, 0.0)
	var pai: Node = get_parent() if get_parent() != null else self

	for lado in [-1.0, 1.0]:
		var metade: RigidBody3D
		var cena_lado := cena_meia_tora_dir if (lado > 0.0 and cena_meia_tora_dir != null) else cena_meia_tora
		if cena_lado != null:
			metade = cena_lado.instantiate() as RigidBody3D
		else:
			metade = _criar_meia_tora_provisoria()

		if metade == null:
			continue

		pai.add_child(metade)
		metade.global_position = origem + Vector3(lado * 0.14, 0.05, randf_range(-0.06, 0.06))
		metade.rotation = Vector3(randf_range(-0.15, 0.15), randf_range(0.0, TAU), lado * 0.25)
		metade.apply_impulse(Vector3(lado * randf_range(1.4, 2.2), randf_range(1.2, 1.8), randf_range(-0.5, 0.5)))
		_metades_no_chao.append(metade)


func _criar_meia_tora_provisoria() -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.mass = 1.5

	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(0.16, 0.48, 0.22)
	col.shape = box_shape
	rb.add_child(col)

	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.48, 0.22)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.3, 0.18)
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mesh.material = mat
	mi.mesh = mesh
	rb.add_child(mi)
	return rb


func _garantir_estrutura_minima() -> void:
	if ponto_tora == null:
		ponto_tora = Marker3D.new()
		ponto_tora.name = "PontoTora"
		ponto_tora.position = Vector3(0.0, 0.72, 0.0)
		add_child(ponto_tora)

	if get_node_or_null("MalhaCepo") == null:
		var cepo_mi := MeshInstance3D.new()
		cepo_mi.name = "MalhaCepo"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.36
		cyl.bottom_radius = 0.42
		cyl.height = 0.55
		cyl.radial_segments = 10
		var mat_cepo := StandardMaterial3D.new()
		mat_cepo.albedo_color = Color(0.28, 0.19, 0.12)
		mat_cepo.roughness = 1.0
		mat_cepo.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		cyl.material = mat_cepo
		cepo_mi.mesh = cyl
		cepo_mi.position = Vector3(0.0, 0.275, 0.0)
		add_child(cepo_mi)

	if _tora_visual == null:
		if cena_tora_inteira != null:
			_tora_visual = cena_tora_inteira.instantiate() as Node3D
		else:
			var tora_mi := MeshInstance3D.new()
			var tora_cyl := CylinderMesh.new()
			tora_cyl.top_radius = 0.15
			tora_cyl.bottom_radius = 0.16
			tora_cyl.height = 0.5
			tora_cyl.radial_segments = 8
			var mat_tora := StandardMaterial3D.new()
			mat_tora.albedo_color = Color(0.36, 0.24, 0.14)
			mat_tora.roughness = 1.0
			mat_tora.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			tora_cyl.material = mat_tora
			tora_mi.mesh = tora_cyl
			_tora_visual = tora_mi
		_tora_visual.name = "ToraInteira"
		_tora_visual.position = ponto_tora.position + Vector3(0.0, 0.1, 0.0)
		add_child(_tora_visual)
	_tora_visual.visible = false

	if audio_machado == null:
		audio_machado = AudioStreamPlayer3D.new()
		audio_machado.name = "AudioMachado"
		audio_machado.max_distance = 20.0
		add_child(audio_machado)

	if particulas_lascas == null:
		particulas_lascas = CPUParticles3D.new()
		particulas_lascas.name = "ParticulasLascas"
		particulas_lascas.position = ponto_tora.position
		particulas_lascas.emitting = false
		particulas_lascas.one_shot = true
		particulas_lascas.explosiveness = 0.95
		particulas_lascas.amount = 14
		particulas_lascas.lifetime = 0.55
		particulas_lascas.direction = Vector3(0.0, 1.0, 0.0)
		particulas_lascas.spread = 65.0
		particulas_lascas.initial_velocity_min = 2.0
		particulas_lascas.initial_velocity_max = 4.2
		var lasca_mesh := BoxMesh.new()
		lasca_mesh.size = Vector3(0.04, 0.02, 0.08)
		var mat_lasca := StandardMaterial3D.new()
		mat_lasca.albedo_color = Color(0.65, 0.48, 0.28)
		mat_lasca.roughness = 1.0
		lasca_mesh.material = mat_lasca
		particulas_lascas.mesh = lasca_mesh
		add_child(particulas_lascas)


func _atualizar_prompt() -> void:
	var machado_cepo := get_node_or_null("MachadoEncostado") as Node3D
	if machado_cepo != null and machado_cepo.visible:
		prompt_interacao = "Pegar machado"
	elif concluida:
		prompt_interacao = "Lenha cortada"
	elif _tem_tora_no_cepo:
		prompt_interacao = "Rachar lenha (%d/%d)" % [toras_rachadas, toras_necessarias]
	else:
		prompt_interacao = "Colocar tora (%d/%d)" % [toras_rachadas, toras_necessarias]


func _notificar_game_manager() -> void:
	if GameManager.instance != null:
		GameManager.instance.concluir_tarefa(id_tarefa)
	elif get_tree() != null and get_tree().current_scene != null:
		var gerente := get_tree().current_scene.get_node_or_null("GameManager")
		if gerente != null and gerente.has_method("concluir_tarefa"):
			gerente.concluir_tarefa(id_tarefa)


func obter_alvo_raio_localizador() -> Node3D:
	var gerente := GameManager.instance
	if gerente != null and gerente.dia_atual >= 2 and not concluida and get_tree() != null:
		var p := _resolver_player(null)
		if p != null and not p.tem_machado:
			var machado := get_tree().get_first_node_in_group("machado_paiol") as Node3D
			if machado != null and machado.visible:
				return machado
	return self


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	var ativo_no_dia := dia <= 2
	if ativo_no_dia:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")
	concluida = not ativo_no_dia
	interacao_ativa = ativo_no_dia
	toras_rachadas = 0
	_tem_tora_no_cepo = false
	_cortando = false
	if _tora_visual != null:
		_tora_visual.visible = false
	for m in _metades_no_chao:
		if is_instance_valid(m):
			m.queue_free()
	_metades_no_chao.clear()
	_atualizar_prompt()


func _ao_iniciar_novo_dia(_dia: int) -> void:
	resetar_tarefa()


func _resolver_player(jogador: Node3D) -> Player:
	if jogador is Player:
		return jogador as Player
	if get_tree() != null:
		return get_tree().get_first_node_in_group("player") as Player
	return null
