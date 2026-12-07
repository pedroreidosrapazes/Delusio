class_name BaldePaiol
extends Interactable

## Balde de zinco enferrujado posicionado dentro do Paiol para a etapa de buscar água no poço.

@export var id_tarefa: String = "regar_horta"
@export var nome_exibicao: String = "Lavar as ferramentas sujas no poço"

@export_category("Áudio Opcional")
@export var som_pegar: AudioStream

var _audio_pegar: AudioStreamPlayer3D = null
var _ferramentas_sujas_visual: Node3D = null


func _ready() -> void:
	prompt_interacao = "Pegar Balde"
	exigir_lanterna_a_noite = false
	add_to_group("balde_paiol")
	_configurar_aparencia_paiol()

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)
	resetar_tarefa()


func obter_alvo_raio_localizador() -> Node3D:
	var gerente := GameManager.instance
	if gerente != null and gerente.dia_atual == 3 and gerente.jogador_com_ferramentas_sujas and not gerente.ferramentas_lavadas and get_tree() != null:
		var poco := get_tree().get_first_node_in_group("poco_interativo") as Node3D
		if poco != null:
			return poco
	return self


func interagir(jogador: Node3D = null) -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	if dia == 3:
		if not pode_interagir():
			return
		var gerente := GameManager.instance
		if gerente != null and not gerente.verificar_permissao_tarefa("limpar_ferramentas_poco", true):
			return
		if gerente != null and (gerente.jogador_com_ferramentas_sujas or gerente.ferramentas_lavadas):
			return
		if gerente != null:
			gerente.jogador_com_ferramentas_sujas = true
		var p_d3 := _resolver_player(jogador)
		interacao_ativa = false
		visible = false
		_definir_colisao(false)
		_tocar_som_pegar()
		_exibir_pensamento("Por que o machado e a pá estão cobertos de barro vermelho seco? Eu não usei a pá ontem...", 4.6)
		if gerente != null:
			gerente.atualizar_alvo_raio_localizador()
			gerente.atualizar_hud()
		interagiu.emit(p_d3)
		return

	if dia != 1:
		return
	if not pode_interagir():
		return

	var plantacao := _obter_plantacao_regar()
	var regador_testado := _obter_regador_testado(plantacao)
	var com_balde := _obter_jogador_com_balde(plantacao)

	if not regador_testado:
		_exibir_pensamento("Não preciso do balde agora.", 2.8)
		return

	if com_balde:
		return

	if GameManager.instance != null:
		GameManager.instance.jogador_com_balde = true
	if plantacao != null:
		plantacao.jogador_com_balde = true
		plantacao.nome_exibicao = "Encha o balde de água no poço velho."

	var player := _resolver_player(jogador)
	if player != null and player.has_method("definir_balde_visual"):
		player.definir_balde_visual(true, false)

	interacao_ativa = false
	visible = false
	_definir_colisao(false)
	_tocar_som_pegar()

	_exibir_pensamento("Peguei o balde. Agora preciso encher de água no poço velho.", 3.8)
	_atualizar_raio_e_hud(plantacao)
	interagiu.emit(player)


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_garantir_ferramentas_sujas_visual()
	if dia == 3:
		id_tarefa = "limpar_ferramentas_poco"
		nome_exibicao = "Lavar as ferramentas sujas no poço"
		prompt_interacao = "Pegar ferramentas manchadas"
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
		interacao_ativa = true
		visible = true
		set_process(true)
		set_physics_process(true)
		_definir_colisao(true)
		if _ferramentas_sujas_visual != null:
			_ferramentas_sujas_visual.visible = true
		_configurar_aparencia_paiol()
		return

	id_tarefa = "regar_horta"
	prompt_interacao = "Pegar Balde"
	if is_in_group("tarefas"):
		remove_from_group("tarefas")
	if _ferramentas_sujas_visual != null:
		_ferramentas_sujas_visual.visible = false
	var ativa_dia_1 := dia == 1
	interacao_ativa = ativa_dia_1
	visible = ativa_dia_1
	set_process(ativa_dia_1)
	set_physics_process(ativa_dia_1)
	_definir_colisao(ativa_dia_1)
	_configurar_aparencia_paiol()


func _garantir_ferramentas_sujas_visual() -> void:
	if _ferramentas_sujas_visual != null:
		return
	_ferramentas_sujas_visual = get_node_or_null("FerramentasSujasDia3") as Node3D
	if _ferramentas_sujas_visual != null:
		return
	_ferramentas_sujas_visual = Node3D.new()
	_ferramentas_sujas_visual.name = "FerramentasSujasDia3"

	var mat_cabo := StandardMaterial3D.new()
	mat_cabo.albedo_color = Color(0.28, 0.19, 0.13)
	mat_cabo.roughness = 1.0
	mat_cabo.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	var mat_barro := StandardMaterial3D.new()
	mat_barro.albedo_color = Color(0.36, 0.14, 0.10)
	mat_barro.roughness = 1.0
	mat_barro.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	# Pá e machado manchados apoiados dentro/junto ao balde no Dia 3
	var cabo_pa := MeshInstance3D.new()
	var m_cabo := BoxMesh.new()
	m_cabo.size = Vector3(0.045, 0.92, 0.045)
	cabo_pa.mesh = m_cabo
	cabo_pa.material_override = mat_cabo
	cabo_pa.position = Vector3(0.18, 0.45, 0.05)
	cabo_pa.rotation_degrees = Vector3(6.0, 0.0, -14.0)
	_ferramentas_sujas_visual.add_child(cabo_pa)

	var lamina_pa := MeshInstance3D.new()
	var m_pa := BoxMesh.new()
	m_pa.size = Vector3(0.22, 0.26, 0.03)
	lamina_pa.mesh = m_pa
	lamina_pa.material_override = mat_barro
	lamina_pa.position = Vector3(0.08, 0.12, 0.05)
	lamina_pa.rotation_degrees = Vector3(6.0, 0.0, -14.0)
	_ferramentas_sujas_visual.add_child(lamina_pa)

	var lamina_machado := MeshInstance3D.new()
	var m_mach := BoxMesh.new()
	m_mach.size = Vector3(0.18, 0.12, 0.04)
	lamina_machado.mesh = m_mach
	lamina_machado.material_override = mat_barro
	lamina_machado.position = Vector3(-0.08, 0.28, -0.06)
	lamina_machado.rotation_degrees = Vector3(-12.0, 22.0, 15.0)
	_ferramentas_sujas_visual.add_child(lamina_machado)

	_ferramentas_sujas_visual.visible = false
	add_child(_ferramentas_sujas_visual)


func _ao_iniciar_novo_dia(_dia: int) -> void:
	resetar_tarefa()


func _configurar_aparencia_paiol() -> void:
	var agua := find_child("Balde_Agua", true, false) as Node3D
	if agua != null:
		agua.visible = false
	var alca := find_child("Balde_Alca", true, false) as Node3D
	if alca != null:
		alca.rotation_degrees = Vector3(84.0, 0.0, 0.0)
	_aplicar_materiais_dread(self)


func _aplicar_materiais_dread(raiz: Node) -> void:
	if raiz is MeshInstance3D:
		var mi := raiz as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var cop := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					cop.roughness = 1.0
					cop.metallic = 0.0
					cop.metallic_specular = 0.0
					cop.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
					cop.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
					mi.set_surface_override_material(s, cop)
	for filho in raiz.get_children():
		_aplicar_materiais_dread(filho)


func _definir_colisao(ativa: bool) -> void:
	for child in find_children("*", "CollisionShape3D", true, false):
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not ativa


func _obter_plantacao_regar() -> PlantacaoRegar:
	if get_tree() == null:
		return null
	for n in get_tree().get_nodes_in_group("tarefas"):
		if n is PlantacaoRegar:
			return n as PlantacaoRegar
	return null


func _obter_regador_testado(plantacao: PlantacaoRegar) -> bool:
	if GameManager.instance != null and GameManager.instance.regador_testado:
		return true
	return plantacao != null and plantacao.regador_testado


func _obter_jogador_com_balde(plantacao: PlantacaoRegar) -> bool:
	if GameManager.instance != null and GameManager.instance.jogador_com_balde:
		return true
	return plantacao != null and plantacao.jogador_com_balde


func _atualizar_raio_e_hud(plantacao: PlantacaoRegar) -> void:
	if GameManager.instance != null:
		GameManager.instance.atualizar_alvo_raio_localizador()
		GameManager.instance.atualizar_hud()
	elif get_tree() != null:
		var raio := get_tree().get_first_node_in_group("raio_localizador")
		var poco := get_tree().get_first_node_in_group("poco_interativo") as Node3D
		if raio != null and raio.has_method("ativar_em_alvo") and poco != null:
			raio.ativar_em_alvo(poco)
		elif plantacao != null and raio != null and raio.has_method("ativar_em_alvo"):
			raio.ativar_em_alvo(plantacao.obter_alvo_raio_localizador())


func _exibir_pensamento(texto: String, duracao: float = 3.5) -> void:
	if GameManager.instance != null:
		GameManager.instance.mostrar_pensamento(texto, duracao)
		GameManager.instance.status_temporario.emit(texto)
	else:
		var p := _resolver_player(null)
		if p != null and p.has_method("mostrar_aviso"):
			p.mostrar_aviso(texto)


func _resolver_player(jogador: Node3D) -> Player:
	if jogador is Player:
		return jogador as Player
	if get_tree() != null:
		return get_tree().get_first_node_in_group("player") as Player
	return null


func _tocar_som_pegar() -> void:
	if som_pegar != null:
		if _audio_pegar == null:
			_audio_pegar = AudioStreamPlayer3D.new()
			_audio_pegar.name = "AudioPegarBalde"
			_audio_pegar.max_distance = 12.0
			add_child(_audio_pegar)
		_audio_pegar.stream = som_pegar
		_audio_pegar.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"item_coletar", global_position, -2.0, 12.0)
