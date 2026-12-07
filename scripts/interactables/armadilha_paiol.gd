class_name ArmadilhaPaiol
extends Interactable

## Armadilha de urso guardada no paiol (disponível a partir do Dia 2).
## 1ª etapa da tarefa defensiva "montar_armadilha_urso" no Dia 2.

const CENA_ARMADILHA: PackedScene = preload("res://assets/armadilha de urso/armadilha_urso_dread_fields.glb")
const ANGULO_MANDIBULA_FECHADA_GRAUS: float = 82.0

@export_category("Configuração da Tarefa")
@export var id_tarefa: String = "montar_armadilha_urso"
@export var nome_exibicao: String = "Montar armadilha de urso no quintal"

@export_category("Áudio Opcional")
@export var som_pegar: AudioStream

var concluida: bool = false
var jogador_com_armadilha: bool = false
var _modelo_armadilha: Node3D = null
var _audio_pegar: AudioStreamPlayer3D = null


func _init() -> void:
	prompt_interacao = "Pegar Armadilha de Urso"
	exigir_lanterna_a_noite = false


func _ready() -> void:
	add_to_group("armadilha_paiol")
	_garantir_modelo_armadilha()

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)

	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_disponibilidade_por_dia(dia)


## Retorna o ponto de montagem no quintal quando o jogador já pegou a armadilha, guiando o RaioLocalizador.
func obter_alvo_raio_localizador() -> Node3D:
	var gerente := GameManager.instance
	var com_armadilha := jogador_com_armadilha or (gerente != null and gerente.jogador_com_armadilha)
	var montada := gerente != null and gerente.armadilha_montada
	if com_armadilha and not montada:
		var ponto := _obter_ponto_armadilha()
		if ponto != null:
			return ponto
	return self


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return

	var gerente := GameManager.instance
	if gerente != null:
		if gerente.dia_atual < 2:
			return
		if not gerente.verificar_permissao_tarefa(id_tarefa, true):
			return

	var ja_com_armadilha := jogador_com_armadilha or (gerente != null and gerente.jogador_com_armadilha)
	if ja_com_armadilha or concluida:
		return

	jogador_com_armadilha = true
	if gerente != null:
		gerente.jogador_com_armadilha = true

	visible = false
	interacao_ativa = false
	_definir_colisao(false)

	var player := _resolver_player(jogador)
	if player != null and player.has_method("definir_armadilha_visual"):
		player.definir_armadilha_visual(true)

	_tocar_som_pegar()

	var msg_pensamento := "Pesada e enferrujada... Se alguém tentar se aproximar da casa hoje à noite, vai ter uma surpresa."
	if gerente != null:
		gerente.mostrar_pensamento(msg_pensamento, 4.4)
		gerente.status_temporario.emit("Monte a armadilha de urso no quintal perto da passagem.")
		gerente.atualizar_alvo_raio_localizador()
		gerente.atualizar_hud()
	elif get_tree() != null:
		var raio := get_tree().get_first_node_in_group("raio_localizador")
		var ponto := _obter_ponto_armadilha()
		if raio != null and raio.has_method("ativar_em_alvo") and ponto != null:
			raio.ativar_em_alvo(ponto)

	interagiu.emit(player)


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_disponibilidade_por_dia(dia)
	var ponto := _obter_ponto_armadilha()
	if ponto != null and ponto.has_method("resetar_tarefa"):
		ponto.resetar_tarefa()


func _ao_iniciar_novo_dia(dia: int) -> void:
	_atualizar_disponibilidade_por_dia(dia)


func _atualizar_disponibilidade_por_dia(dia: int) -> void:
	jogador_com_armadilha = false
	concluida = false
	var disponivel := dia == 2
	if disponivel:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")

	visible = disponivel
	interacao_ativa = disponivel
	set_process(disponivel)
	set_physics_process(disponivel)
	_definir_colisao(disponivel)
	_fechar_mandibulas()

	var player := _resolver_player(null)
	if player != null and player.has_method("definir_armadilha_visual"):
		player.definir_armadilha_visual(false)


func _garantir_modelo_armadilha() -> void:
	_modelo_armadilha = get_node_or_null("ArmadilhaModelo") as Node3D
	if _modelo_armadilha == null and CENA_ARMADILHA != null:
		var inst := CENA_ARMADILHA.instantiate() as Node3D
		if inst != null:
			inst.name = "ArmadilhaModelo"
			add_child(inst)
			_modelo_armadilha = inst

	if _modelo_armadilha != null:
		_aplicar_materiais_dread(_modelo_armadilha)
		_fechar_mandibulas()

	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(0.65, 0.35, 0.65)
		col.shape = box
		col.position = Vector3(0.0, 0.16, 0.0)
		add_child(col)


func _fechar_mandibulas() -> void:
	if _modelo_armadilha == null:
		return
	var mand_esq := _modelo_armadilha.find_child("Mandibula_Esq", true, false) as Node3D
	var mand_dir := _modelo_armadilha.find_child("Mandibula_Dir", true, false) as Node3D
	if mand_esq != null:
		mand_esq.rotation_degrees = Vector3(-ANGULO_MANDIBULA_FECHADA_GRAUS, 0.0, 0.0)
	if mand_dir != null:
		mand_dir.rotation_degrees = Vector3(ANGULO_MANDIBULA_FECHADA_GRAUS, 0.0, 0.0)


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


func _obter_ponto_armadilha() -> Node3D:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("ponto_armadilha_urso") as Node3D


func _definir_colisao(ativa: bool) -> void:
	for child in find_children("*", "CollisionShape3D", true, false):
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not ativa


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
			_audio_pegar.name = "AudioPegarArmadilha"
			_audio_pegar.max_distance = 12.0
			add_child(_audio_pegar)
		_audio_pegar.stream = som_pegar
		_audio_pegar.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"item_coletar", global_position, -2.0, 12.0)
