class_name TrigoColhido
extends Interactable

## Feixe de trigo colhido no Dia 1 e armazenado no paiol a partir do Dia 2.
## 1ª etapa da tarefa "abastecer_comedouro" no Dia 2.

const TEX_TRIGO := preload("res://assets/props/celeiro/tex_trigo_colhido_dread.png")

@export_category("Configuração da Tarefa")
@export var id_tarefa: String = "abastecer_comedouro"
@export var nome_exibicao: String = "Abastecer o comedouro com o trigo colhido"

@export_category("Áudio Opcional")
@export var som_pegar: AudioStream

var concluida: bool = false
var jogador_com_trigo: bool = false
var _audio_pegar: AudioStreamPlayer3D = null


func _init() -> void:
	prompt_interacao = "Pegar Trigo Colhido"
	exigir_lanterna_a_noite = false


func _ready() -> void:
	add_to_group("trigo_colhido")
	_garantir_malha_trigo()

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)

	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_disponibilidade_por_dia(dia)


func obter_alvo_raio_localizador() -> Node3D:
	var com_trigo := jogador_com_trigo or (GameManager.instance != null and GameManager.instance.jogador_com_trigo)
	var abastecido := (GameManager.instance != null and GameManager.instance.comedouro_abastecido)
	if com_trigo and not abastecido:
		var comedouro := _obter_comedouro()
		if comedouro != null:
			return comedouro
	return self


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return

	if GameManager.instance != null:
		if GameManager.instance.dia_atual < 2:
			return
		if not GameManager.instance.verificar_permissao_tarefa(id_tarefa, true):
			return

	var ja_com_trigo := jogador_com_trigo or (GameManager.instance != null and GameManager.instance.jogador_com_trigo)
	if ja_com_trigo or concluida:
		return

	jogador_com_trigo = true
	if GameManager.instance != null:
		GameManager.instance.jogador_com_trigo = true

	visible = false
	interacao_ativa = false
	_definir_colisao(false)

	var player := _resolver_player(jogador)
	if player != null and player.has_method("definir_trigo_visual"):
		player.definir_trigo_visual(true)

	_tocar_som_pegar()

	var msg_pensamento := "Peguei o trigo colhido ontem. Agora preciso levar até o comedouro dos animais no celeiro."
	if GameManager.instance != null and GameManager.instance.dia_atual == 3:
		msg_pensamento = "Sobrou só um pouco de ração no paiol... Vou ver como estão os animais no celeiro."
	if GameManager.instance != null:
		GameManager.instance.mostrar_pensamento(msg_pensamento, 4.0)
		GameManager.instance.status_temporario.emit("Abasteça o comedouro dos animais no celeiro.")
		GameManager.instance.atualizar_alvo_raio_localizador()
		GameManager.instance.atualizar_hud()
	elif get_tree() != null:
		var raio := get_tree().get_first_node_in_group("raio_localizador")
		var comedouro := _obter_comedouro()
		if raio != null and raio.has_method("ativar_em_alvo") and comedouro != null:
			raio.ativar_em_alvo(comedouro)

	interagiu.emit(player)


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_disponibilidade_por_dia(dia)


func _ao_iniciar_novo_dia(dia: int) -> void:
	_atualizar_disponibilidade_por_dia(dia)


func _atualizar_disponibilidade_por_dia(dia: int) -> void:
	jogador_com_trigo = false
	concluida = false
	if dia == 3:
		id_tarefa = "alimentar_animais_dia3"
		nome_exibicao = "Verificar e alimentar os animais no celeiro"
		prompt_interacao = "Pegar Restante de Ração"
	else:
		id_tarefa = "abastecer_comedouro"
		nome_exibicao = "Abastecer o comedouro com o trigo colhido"
		prompt_interacao = "Pegar Trigo Colhido"
	var disponivel := dia >= 2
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

	var player := _resolver_player(null)
	if player != null and player.has_method("definir_trigo_visual"):
		player.definir_trigo_visual(false)


func _garantir_malha_trigo() -> void:
	var mi := get_node_or_null("MalhaTrigo") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "MalhaTrigo"
		add_child(mi)

	mi.mesh = _gerar_feixe_trigo_lowpoly()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TEX_TRIGO
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.metallic_specular = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.vertex_color_use_as_albedo = true
	mi.material_override = mat

	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(0.55, 0.84, 0.55)
		col.shape = box
		col.position = Vector3(0.0, 0.42, 0.0)
		add_child(col)


func _gerar_feixe_trigo_lowpoly() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lados := 8
	# 4 anéis de baixo até o topo (cintura apertada na corda em y=0.35)
	var aneis_spec := [
		[0.00, 0.24, 0.72],
		[0.34, 0.16, 0.85],
		[0.58, 0.22, 0.96],
		[0.78, 0.19, 1.00],
	]
	var aneis: Array = []
	for spec in aneis_spec:
		var y: float = spec[0]
		var r: float = spec[1]
		var ring: Array[Vector3] = []
		for k in range(lados):
			var ang := float(k) / float(lados) * TAU
			var irr := 1.0 + 0.06 * sin(float(k) * 2.3 + y * 5.0)
			ring.append(Vector3(cos(ang) * r * irr, y, sin(ang) * r * irr))
		aneis.append(ring)

	var centro := Vector3(0.0, 0.39, 0.0)
	for i in range(aneis.size() - 1):
		var r0: Array = aneis[i]
		var r1: Array = aneis[i + 1]
		var v0: float = 1.0 - float(aneis_spec[i][0]) / 0.78
		var v1: float = 1.0 - float(aneis_spec[i + 1][0]) / 0.78
		var c0 := Color(aneis_spec[i][2], aneis_spec[i][2] * 0.98, aneis_spec[i][2] * 0.92)
		var c1 := Color(aneis_spec[i + 1][2], aneis_spec[i + 1][2] * 0.98, aneis_spec[i + 1][2] * 0.92)
		for k in range(lados):
			var nk := (k + 1) % lados
			var u0 := float(k) / float(lados)
			var u1 := float(k + 1) / float(lados)
			_add_tri_flat(st, r0[k], r1[nk], r0[nk], Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0), c0, c1, c0, centro)
			_add_tri_flat(st, r0[k], r1[k], r1[nk], Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1), c0, c1, c1, centro)

	var r_top: Array = aneis[3]
	var r_bot: Array = aneis[0]
	for k in range(lados):
		var nk := (k + 1) % lados
		_add_tri_flat(st, Vector3(0, 0.80, 0), r_top[k], r_top[nk], Vector2(0.5, 0.05), Vector2(0.3, 0.12), Vector2(0.7, 0.12), Color.WHITE, Color(0.95, 0.92, 0.84), Color(0.95, 0.92, 0.84), centro)
		_add_tri_flat(st, Vector3(0, 0.0, 0), r_bot[nk], r_bot[k], Vector2(0.5, 0.92), Vector2(0.3, 0.85), Vector2(0.7, 0.85), Color(0.6, 0.56, 0.48), Color(0.68, 0.64, 0.56), Color(0.68, 0.64, 0.56), centro)

	return st.commit()


func _add_tri_flat(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3,
	uva: Vector2, uvb: Vector2, uvc: Vector2,
	ca: Color, cb: Color, cc: Color,
	centro: Vector3
) -> void:
	var nrm := (a - b).cross(c - b).normalized()
	if nrm.dot(((a + b + c) / 3.0) - centro) < 0.0:
		var tp := b
		b = c
		c = tp
		var tuv := uvb
		uvb = uvc
		uvc = tuv
		var tc := cb
		cb = cc
		cc = tc
		nrm = (a - b).cross(c - b).normalized()
	st.set_normal(nrm)
	st.set_color(ca)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(nrm)
	st.set_color(cb)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_normal(nrm)
	st.set_color(cc)
	st.set_uv(uvc)
	st.add_vertex(c)


func _obter_comedouro() -> Node3D:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("comedouro_animais") as Node3D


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
			_audio_pegar.name = "AudioPegarTrigo"
			_audio_pegar.max_distance = 12.0
			add_child(_audio_pegar)
		_audio_pegar.stream = som_pegar
		_audio_pegar.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"item_coletar", global_position, -2.0, 12.0)
