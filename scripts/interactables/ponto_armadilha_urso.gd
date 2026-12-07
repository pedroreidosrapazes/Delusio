class_name PontoArmadilhaUrso
extends Interactable

## Ponto estratégico no quintal (próximo à entrada da casa / trilha) para montar e armar
## a armadilha de urso na 2ª etapa da tarefa "montar_armadilha_urso" no Dia 2.

const CENA_ARMADILHA: PackedScene = preload("res://assets/armadilha de urso/armadilha_urso_dread_fields.glb")
const ANGULO_MANDIBULA_FECHADA_GRAUS: float = 82.0

@export_category("Configuração da Tarefa")
@export var id_tarefa: String = "montar_armadilha_urso"
@export var nome_exibicao: String = "Montar armadilha de urso no quintal"

@export_category("Áudio Opcional")
@export var som_armar: AudioStream

var armadilha_montada: bool = false
var modo_inspecao_madrugada: bool = false
var inspecao_concluida: bool = false
var inspecao_dia3_concluida: bool = false
var _armadilha_armada: Node3D = null
var _marcas_terra: Node3D = null
var _pano_rasgado: Node3D = null
var _mandibula_esq: Node3D = null
var _mandibula_dir: Node3D = null
var _colisao_armadilha_fisica: CollisionShape3D = null
var _colisao_interacao: CollisionShape3D = null
var _audio_armar: AudioStreamPlayer3D = null
var _tween_armar: Tween = null


func _init() -> void:
	prompt_interacao = "Montar Armadilha de Urso"
	exigir_lanterna_a_noite = false


func _ready() -> void:
	add_to_group("ponto_armadilha_urso")
	_garantir_estrutura_ponto()

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)

	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_estado_por_dia(dia)


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return

	if modo_inspecao_madrugada:
		if inspecao_concluida:
			return
		inspecao_concluida = true
		interacao_ativa = false
		_definir_colisao_interacao(false)
		var ctrl := get_tree().get_first_node_in_group("controlador_madrugada_dia2") if get_tree() != null else null
		if ctrl != null and ctrl.has_method("notificar_armadilha_inspecionada"):
			ctrl.notificar_armadilha_inspecionada()
		interagiu.emit(_resolver_player(jogador))
		return

	var gerente := GameManager.instance
	var dia := gerente.dia_atual if gerente != null else 1
	if dia == 3:
		if gerente != null and not gerente.verificar_permissao_tarefa("inspecionar_armadilha_dia3", true):
			return
		if inspecao_dia3_concluida:
			return
		inspecao_dia3_concluida = true
		interacao_ativa = false
		_definir_colisao_interacao(false)
		_exibir_pensamento(
			"A armadilha está vazia... só tem um pedaço de pano rasgado preso aqui. Igual ao tecido da minha calça de trabalho...",
			4.8
		)
		if gerente != null:
			gerente.concluir_tarefa("inspecionar_armadilha_dia3")
		interagiu.emit(_resolver_player(jogador))
		return

	if dia < 2:
		return

	if gerente != null and not gerente.verificar_permissao_tarefa(id_tarefa, true):
		return

	var ja_montada := armadilha_montada or (gerente != null and gerente.armadilha_montada)
	if ja_montada:
		return

	var armadilha_paiol := _obter_armadilha_paiol()
	var com_armadilha := (gerente != null and gerente.jogador_com_armadilha) or (armadilha_paiol != null and bool(armadilha_paiol.get("jogador_com_armadilha")))
	if not com_armadilha:
		_exibir_pensamento("Seria um bom lugar para esconder uma armadilha... Preciso pegar a armadilha de urso no paiol.", 4.2)
		return

	# Etapa 2: Montar e armar a armadilha no chão do quintal
	armadilha_montada = true
	interacao_ativa = false
	_definir_colisao_interacao(false)

	if gerente != null:
		gerente.armadilha_montada = true
		gerente.jogador_com_armadilha = false
	if armadilha_paiol != null:
		armadilha_paiol.set("jogador_com_armadilha", false)
		armadilha_paiol.set("concluida", true)

	var player := _resolver_player(jogador)
	if player != null and player.has_method("definir_armadilha_visual"):
		player.definir_armadilha_visual(false)

	_definir_armadilha_armada(true, true)
	_tocar_som_armar()

	_exibir_pensamento("Armadilha armada e escondida no mato. Quero ver aquele sujeito rondar por aqui agora.", 4.4)
	if gerente != null:
		gerente.concluir_tarefa(id_tarefa)
	interagiu.emit(player)


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_estado_por_dia(dia)


func _ao_iniciar_novo_dia(dia: int) -> void:
	_atualizar_estado_por_dia(dia)


func preparar_inspecao_arrebentada_madrugada() -> void:
	if _tween_armar != null and _tween_armar.is_valid():
		_tween_armar.kill()
		_tween_armar = null

	modo_inspecao_madrugada = true
	inspecao_concluida = false
	armadilha_montada = true
	visible = true
	interacao_ativa = true
	prompt_interacao = "Inspecionar Armadilha Arrebentada"
	_definir_colisao_interacao(true)
	_definir_armadilha_armada(true, false)

	# Armadilha forçada/arrebentada aberta no chão com torção assimétrica
	if _mandibula_esq != null:
		_mandibula_esq.rotation_degrees = Vector3(14.0, 5.0, -6.0)
	if _mandibula_dir != null:
		_mandibula_dir.rotation_degrees = Vector3(-16.0, -4.0, 5.0)

	_garantir_marcas_terra_arrebentada()
	if _marcas_terra != null:
		_marcas_terra.visible = true


func _garantir_marcas_terra_arrebentada() -> void:
	if _marcas_terra != null:
		return
	_marcas_terra = get_node_or_null("MarcasTerraArrebentada") as Node3D
	if _marcas_terra == null:
		_marcas_terra = Node3D.new()
		_marcas_terra.name = "MarcasTerraArrebentada"
		add_child(_marcas_terra)

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.06, 0.045, 0.035, 0.92)
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.metallic_specular = 0.0
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

		var specs := [
			{"pos": Vector3(0.0, 0.012, 0.0), "size": Vector2(0.85, 0.72), "rot_y": 0.25},
			{"pos": Vector3(0.28, 0.014, 0.22), "size": Vector2(0.45, 0.26), "rot_y": 0.65},
			{"pos": Vector3(-0.30, 0.014, -0.18), "size": Vector2(0.42, 0.24), "rot_y": -0.45},
			{"pos": Vector3(-0.14, 0.015, 0.36), "size": Vector2(0.32, 0.48), "rot_y": 0.15},
		]
		for i in range(specs.size()):
			var sp: Dictionary = specs[i]
			var mi := MeshInstance3D.new()
			mi.name = "MarcaTerra_%d" % i
			var plane := PlaneMesh.new()
			plane.size = sp["size"]
			mi.mesh = plane
			mi.material_override = mat
			mi.position = sp["pos"]
			mi.rotation.y = float(sp["rot_y"])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_marcas_terra.add_child(mi)


func _atualizar_estado_por_dia(dia: int) -> void:
	if _tween_armar != null and _tween_armar.is_valid():
		_tween_armar.kill()
		_tween_armar = null

	modo_inspecao_madrugada = false
	inspecao_concluida = false
	inspecao_dia3_concluida = false
	if _marcas_terra != null:
		_marcas_terra.visible = false
	_garantir_pano_rasgado()
	if _pano_rasgado != null:
		_pano_rasgado.visible = (dia == 3)

	if dia == 3:
		id_tarefa = "inspecionar_armadilha_dia3"
		nome_exibicao = "Verificar a armadilha de urso no quintal"
		prompt_interacao = "Verificar Armadilha de Urso"
		armadilha_montada = true
		visible = true
		interacao_ativa = true
		set_process(true)
		set_physics_process(true)
		_definir_colisao_interacao(true)
		_definir_armadilha_armada(true, false)
		_definir_angulo_mandibulas(ANGULO_MANDIBULA_FECHADA_GRAUS)
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
		return

	id_tarefa = "montar_armadilha_urso"
	nome_exibicao = "Montar armadilha de urso no quintal"
	armadilha_montada = false
	prompt_interacao = "Montar Armadilha de Urso"
	if is_in_group("tarefas"):
		remove_from_group("tarefas")
	var ativo_no_dia := dia == 2
	visible = ativo_no_dia
	interacao_ativa = ativo_no_dia
	set_process(ativo_no_dia)
	set_physics_process(ativo_no_dia)
	_definir_colisao_interacao(ativo_no_dia)
	_definir_armadilha_armada(false, false)


func _garantir_pano_rasgado() -> void:
	if _pano_rasgado != null:
		return
	_pano_rasgado = get_node_or_null("PanoRasgadoDia3") as Node3D
	if _pano_rasgado != null:
		return
	_pano_rasgado = Node3D.new()
	_pano_rasgado.name = "PanoRasgadoDia3"
	_pano_rasgado.position = Vector3(0.04, 0.14, -0.02)
	var mi := MeshInstance3D.new()
	mi.name = "RetalhoTecidoEscuro"
	var box := BoxMesh.new()
	box.size = Vector3(0.14, 0.02, 0.20)
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.15, 0.19, 1.0)
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mi.material_override = mat
	mi.rotation_degrees = Vector3(18.0, 32.0, -24.0)
	_pano_rasgado.add_child(mi)
	var fiapo := MeshInstance3D.new()
	fiapo.name = "FiapoTecido"
	var box2 := BoxMesh.new()
	box2.size = Vector3(0.06, 0.015, 0.13)
	fiapo.mesh = box2
	fiapo.material_override = mat
	fiapo.position = Vector3(-0.05, -0.02, 0.08)
	fiapo.rotation_degrees = Vector3(-14.0, -20.0, 28.0)
	_pano_rasgado.add_child(fiapo)
	_pano_rasgado.visible = false
	add_child(_pano_rasgado)


func _definir_colisao_interacao(ativa: bool) -> void:
	if _colisao_interacao != null:
		_colisao_interacao.disabled = not ativa


func _definir_armadilha_armada(montada: bool, animar_abertura: bool) -> void:
	if _armadilha_armada != null:
		_armadilha_armada.visible = montada
	if _colisao_armadilha_fisica != null:
		_colisao_armadilha_fisica.disabled = not montada

	if _tween_armar != null and _tween_armar.is_valid():
		_tween_armar.kill()
		_tween_armar = null

	if not montada or not animar_abertura or DisplayServer.get_name() == "headless" or not is_inside_tree():
		_definir_angulo_mandibulas(0.0)
		return

	# Inicia fechada e abre suavemente travando no gatilho
	_definir_angulo_mandibulas(ANGULO_MANDIBULA_FECHADA_GRAUS)
	_tween_armar = create_tween().set_parallel(true)
	if _mandibula_esq != null:
		_tween_armar.tween_property(_mandibula_esq, "rotation_degrees:x", 0.0, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _mandibula_dir != null:
		_tween_armar.tween_property(_mandibula_dir, "rotation_degrees:x", 0.0, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _definir_angulo_mandibulas(angulo_graus: float) -> void:
	if _mandibula_esq != null:
		_mandibula_esq.rotation_degrees = Vector3(-angulo_graus, 0.0, 0.0)
	if _mandibula_dir != null:
		_mandibula_dir.rotation_degrees = Vector3(angulo_graus, 0.0, 0.0)


func _garantir_estrutura_ponto() -> void:
	_colisao_interacao = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _colisao_interacao == null:
		_colisao_interacao = CollisionShape3D.new()
		_colisao_interacao.name = "CollisionShape3D"
		var box_int := BoxShape3D.new()
		box_int.size = Vector3(0.75, 0.35, 0.75)
		_colisao_interacao.shape = box_int
		_colisao_interacao.position = Vector3(0.0, 0.16, 0.0)
		add_child(_colisao_interacao)

	_armadilha_armada = get_node_or_null("ArmadilhaArmada") as Node3D
	if _armadilha_armada == null and CENA_ARMADILHA != null:
		var inst := CENA_ARMADILHA.instantiate() as Node3D
		if inst != null:
			inst.name = "ArmadilhaArmada"
			add_child(inst)
			_armadilha_armada = inst

	if _armadilha_armada != null:
		_aplicar_materiais_dread(_armadilha_armada)
		_mandibula_esq = _armadilha_armada.find_child("Mandibula_Esq", true, false) as Node3D
		_mandibula_dir = _armadilha_armada.find_child("Mandibula_Dir", true, false) as Node3D

		var corpo_fisico := _armadilha_armada.get_node_or_null("ColisaoFisica") as StaticBody3D
		if corpo_fisico == null:
			corpo_fisico = StaticBody3D.new()
			corpo_fisico.name = "ColisaoFisica"
			_armadilha_armada.add_child(corpo_fisico)

		_colisao_armadilha_fisica = corpo_fisico.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if _colisao_armadilha_fisica == null:
			_colisao_armadilha_fisica = CollisionShape3D.new()
			_colisao_armadilha_fisica.name = "CollisionShape3D"
			var box_fis := BoxShape3D.new()
			box_fis.size = Vector3(0.42, 0.06, 0.42)
			_colisao_armadilha_fisica.shape = box_fis
			_colisao_armadilha_fisica.position = Vector3(0.0, 0.03, 0.0)
			corpo_fisico.add_child(_colisao_armadilha_fisica)

	_audio_armar = get_node_or_null("AudioArmar") as AudioStreamPlayer3D
	if _audio_armar == null:
		_audio_armar = AudioStreamPlayer3D.new()
		_audio_armar.name = "AudioArmar"
		_audio_armar.max_distance = 18.0
		add_child(_audio_armar)

	_definir_armadilha_armada(false, false)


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


func _obter_armadilha_paiol() -> Interactable:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("armadilha_paiol") as Interactable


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


func _tocar_som_armar() -> void:
	if som_armar != null:
		if _audio_armar == null:
			_audio_armar = AudioStreamPlayer3D.new()
			_audio_armar.name = "AudioArmar"
			_audio_armar.max_distance = 18.0
			add_child(_audio_armar)
		_audio_armar.stream = som_armar
		_audio_armar.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"tarefa_armadilha", global_position, -1.0, 18.0)
