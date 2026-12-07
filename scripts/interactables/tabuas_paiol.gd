class_name TabuasPaiol
extends Interactable

## Pilha/feixe de tábuas de madeira rústica no paiol (disponível a partir do Dia 2).
## 1ª etapa da tarefa defensiva "construir_janela" no Dia 2.

const TEX_MADEIRA := preload("res://assets/props/celeiro/tex_madeira_baia_dread.png")

@export_category("Configuração da Tarefa")
@export var id_tarefa: String = "construir_janela"
@export var nome_exibicao: String = "Fechar a janela aberta da casa"

@export_category("Áudio Opcional")
@export var som_pegar: AudioStream

var concluida: bool = false
var jogador_com_tabuas: bool = false
var _audio_pegar: AudioStreamPlayer3D = null


func _init() -> void:
	prompt_interacao = "Pegar Tábuas de Madeira"
	exigir_lanterna_a_noite = false


func _ready() -> void:
	add_to_group("tabuas_paiol")
	_garantir_malha_tabuas()

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)

	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_disponibilidade_por_dia(dia)


## Retorna a janela aberta quando o jogador já pegou as tábuas, guiando o RaioLocalizador.
func obter_alvo_raio_localizador() -> Node3D:
	var com_tabuas := jogador_com_tabuas or (GameManager.instance != null and GameManager.instance.jogador_com_tabuas)
	var fechada := (GameManager.instance != null and GameManager.instance.janela_fechada)
	if com_tabuas and not fechada:
		var janela := _obter_janela_aberta()
		if janela != null:
			return janela
	return self


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return

	if GameManager.instance != null:
		if GameManager.instance.dia_atual < 2:
			return
		if not GameManager.instance.verificar_permissao_tarefa(id_tarefa, false):
			GameManager.instance.mostrar_pensamento("Melhor seguir a ordem das tarefas.", 3.0)
			GameManager.instance.status_temporario.emit("Melhor seguir a ordem das tarefas.")
			return

	var ja_com_tabuas := jogador_com_tabuas or (GameManager.instance != null and GameManager.instance.jogador_com_tabuas)
	if ja_com_tabuas or concluida:
		return

	jogador_com_tabuas = true
	if GameManager.instance != null:
		GameManager.instance.jogador_com_tabuas = true

	visible = false
	interacao_ativa = false
	_definir_colisao(false)

	var player := _resolver_player(jogador)
	if player != null and player.has_method("definir_tabuas_visual"):
		player.definir_tabuas_visual(true)

	_tocar_som_pegar()

	var msg_pensamento := "Peguei as tábuas. Vou fechar aquele buraco na janela da casa antes que escureça."
	if GameManager.instance != null:
		GameManager.instance.mostrar_pensamento(msg_pensamento, 4.2)
		GameManager.instance.status_temporario.emit("Vá até a janela aberta da casa e pregue as tábuas.")
		GameManager.instance.atualizar_alvo_raio_localizador()
		GameManager.instance.atualizar_hud()
	elif get_tree() != null:
		var raio := get_tree().get_first_node_in_group("raio_localizador")
		var janela := _obter_janela_aberta()
		if raio != null and raio.has_method("ativar_em_alvo") and janela != null:
			raio.ativar_em_alvo(janela)

	interagiu.emit(player)


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_disponibilidade_por_dia(dia)


func _ao_iniciar_novo_dia(dia: int) -> void:
	_atualizar_disponibilidade_por_dia(dia)


func _atualizar_disponibilidade_por_dia(dia: int) -> void:
	jogador_com_tabuas = false
	concluida = false
	var disponivel := dia >= 2
	if disponivel:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")

	visible = disponivel
	interacao_ativa = disponivel
	_definir_colisao(disponivel)

	var player := _resolver_player(null)
	if player != null and player.has_method("definir_tabuas_visual"):
		player.definir_tabuas_visual(false)


func _garantir_malha_tabuas() -> void:
	var mi := get_node_or_null("MalhaTabuas") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "MalhaTabuas"
		add_child(mi)

	mi.mesh = _gerar_feixe_tabuas_lowpoly()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TEX_MADEIRA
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
		box.size = Vector3(1.16, 0.34, 0.56)
		col.shape = box
		col.position = Vector3(0.0, 0.17, 0.0)
		add_child(col)


func _gerar_feixe_tabuas_lowpoly() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 4 tábuas facetadas empilhadas com leve assimetria rústica + 2 tiras de amarração
	var tabuas := [
		{"pos": Vector3(0.0, 0.032, -0.11), "size": Vector3(1.06, 0.056, 0.18), "rot": Vector3(0.0, 0.05, 0.0), "cor": Color(0.84, 0.78, 0.70)},
		{"pos": Vector3(0.03, 0.032, 0.11), "size": Vector3(1.02, 0.056, 0.18), "rot": Vector3(0.0, -0.04, 0.0), "cor": Color(0.76, 0.70, 0.62)},
		{"pos": Vector3(-0.02, 0.090, -0.02), "size": Vector3(1.08, 0.056, 0.19), "rot": Vector3(0.02, 0.08, -0.03), "cor": Color(0.92, 0.86, 0.78)},
		{"pos": Vector3(0.02, 0.145, 0.04), "size": Vector3(0.98, 0.052, 0.17), "rot": Vector3(-0.03, -0.09, 0.04), "cor": Color(0.88, 0.81, 0.72)},
	]
	for t in tabuas:
		_add_box(st, t["pos"], t["size"], t["rot"], t["cor"])

	# Tiras escuras amarrando o feixe de madeira
	for sx in [-0.28, 0.28]:
		_add_box(st, Vector3(sx, 0.082, 0.0), Vector3(0.035, 0.175, 0.43), Vector3.ZERO, Color(0.32, 0.27, 0.21))

	return st.commit()


func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, rot_rad: Vector3, color_top: Color) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var b := Basis.from_euler(rot_rad)
	var pts := [
		Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz),
		Vector3(-hx, -hy, hz),  Vector3(hx, -hy, hz),  Vector3(hx, hy, hz),  Vector3(-hx, hy, hz),
	]
	for i in range(8):
		pts[i] = center + b * pts[i]
	var faces := [
		[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4],
	]
	var color_bot := color_top * Color(0.62, 0.58, 0.54)
	for f in faces:
		var a: Vector3 = pts[f[0]]
		var b_p: Vector3 = pts[f[1]]
		var c: Vector3 = pts[f[2]]
		var d_p: Vector3 = pts[f[3]]
		var nrm := (a - b_p).cross(c - b_p).normalized()
		if nrm.dot(((a + b_p + c + d_p) * 0.25) - center) < 0.0:
			nrm = -nrm
		var tris := [
			[a, c, b_p, Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)],
			[a, d_p, c, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)],
		]
		for tri in tris:
			for k in range(3):
				var p: Vector3 = tri[k]
				var t_y := clampf((p.y - (center.y - hy)) / maxf(size.y, 0.01), 0.0, 1.0)
				st.set_normal(nrm)
				st.set_color(color_bot.lerp(color_top, t_y))
				st.set_uv(tri[k + 3])
				st.add_vertex(p)


func _obter_janela_aberta() -> Node3D:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("janela_aberta_casa") as Node3D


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
			_audio_pegar.name = "AudioPegarTabuas"
			_audio_pegar.max_distance = 12.0
			add_child(_audio_pegar)
		_audio_pegar.stream = som_pegar
		_audio_pegar.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"item_coletar", global_position, -2.0, 12.0)
