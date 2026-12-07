class_name ComedouroAnimais
extends Interactable

## Comedouro dos animais no Celeiro (2ª etapa da 1ª tarefa do Dia 2).
## Recebe o trigo colhido carregado pelo jogador, preenche o cocho visualmente e conclui a tarefa.

const TEX_MADEIRA := preload("res://assets/props/celeiro/tex_madeira_baia_dread.png")
const TEX_TRIGO := preload("res://assets/props/celeiro/tex_trigo_colhido_dread.png")

@export var tamanho: Vector3 = Vector3(1.15, 0.44, 0.48)
@export var id_tarefa: String = "abastecer_comedouro"
@export var nome_exibicao: String = "Abastecer o comedouro com o trigo colhido"

@export_category("Áudio Opcional")
@export var som_abastecer: AudioStream

var comedouro_abastecido: bool = false
var _malha_racao_vaca: MeshInstance3D = null
var _malha_racao_porcos: MeshInstance3D = null
var _audio_abastecer: AudioStreamPlayer3D = null


func _init() -> void:
	prompt_interacao = "Abastecer Comedouro"
	exigir_lanterna_a_noite = false


func _ready() -> void:
	add_to_group("comedouro_animais")
	_garantir_malhas_e_colisao()

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)

	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_estado_por_dia(dia)


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return

	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	if dia < 2:
		_exibir_pensamento("Ainda há feno seco para os animais hoje.", 2.8)
		return

	if GameManager.instance != null and not GameManager.instance.verificar_permissao_tarefa(id_tarefa, true):
		return

	var ja_abastecido := comedouro_abastecido or (GameManager.instance != null and GameManager.instance.comedouro_abastecido)
	if ja_abastecido:
		return

	var trigo := _obter_trigo_colhido()
	var com_trigo := (GameManager.instance != null and GameManager.instance.jogador_com_trigo) or (trigo != null and trigo.jogador_com_trigo)

	if not com_trigo:
		var msg_vazio := "O comedouro está vazio de novo... Preciso pegar o restante de ração no paiol." if dia == 3 else "O comedouro está vazio. Preciso pegar o trigo colhido ontem antes."
		_exibir_pensamento(msg_vazio, 3.6)
		return

	# Etapa 2: Abastecer o comedouro
	comedouro_abastecido = true
	if GameManager.instance != null:
		GameManager.instance.comedouro_abastecido = true
		GameManager.instance.jogador_com_trigo = false
	if trigo != null:
		trigo.jogador_com_trigo = false
		trigo.concluida = true

	var player := _resolver_player(jogador)
	if player != null and player.has_method("definir_trigo_visual"):
		player.definir_trigo_visual(false)

	_definir_racao_visivel(true)
	_garantir_animais_comendo()
	_tocar_som_abastecer()
	FabricaParticulasDelusio.disparar_burst_tarefa(get_parent() if get_parent() != null else self, &"graos", global_position)

	var msg_conclusao := "Os animais estão agitados hoje... como se tivessem medo de mim." if dia == 3 else "Comedouro abastecido. Pelo menos os animais estão alimentados."
	_exibir_pensamento(msg_conclusao, 4.0)
	if GameManager.instance != null:
		GameManager.instance.concluir_tarefa(id_tarefa)
	interagiu.emit(player)


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_estado_por_dia(dia)


func _ao_iniciar_novo_dia(dia: int) -> void:
	_atualizar_estado_por_dia(dia)


func _atualizar_estado_por_dia(dia: int) -> void:
	comedouro_abastecido = false
	interacao_ativa = true
	if dia == 3:
		id_tarefa = "alimentar_animais_dia3"
		nome_exibicao = "Verificar e alimentar os animais no celeiro"
		prompt_interacao = "Verificar e Abastecer Comedouro"
	else:
		id_tarefa = "abastecer_comedouro"
		nome_exibicao = "Abastecer o comedouro com o trigo colhido"
		prompt_interacao = "Abastecer Comedouro"
	# No Dia 1 mostra o feno seco normal; nos Dias 2 e 3 começa vazio até o jogador abastecer
	_definir_racao_visivel(dia < 2)


func _definir_racao_visivel(visivel: bool) -> void:
	if _malha_racao_vaca != null:
		_malha_racao_vaca.visible = visivel
	if _malha_racao_porcos != null:
		_malha_racao_porcos.visible = visivel


func _garantir_animais_comendo() -> void:
	if get_tree() == null:
		return
	for animal in get_tree().get_nodes_in_group("animais_celeiro"):
		if animal == null or not is_instance_valid(animal):
			continue
		var ap := animal.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap == null:
			continue
		if ap.has_animation(&"Graze"):
			ap.play(&"Graze", 0.35)
		elif ap.has_animation(&"Eat"):
			ap.play(&"Eat", 0.35)


func _garantir_malhas_e_colisao() -> void:
	var mi_mad := get_node_or_null("MalhaMadeira") as MeshInstance3D
	if mi_mad == null:
		mi_mad = MeshInstance3D.new()
		mi_mad.name = "MalhaMadeira"
		add_child(mi_mad)
	mi_mad.mesh = _gerar_malha_cocho()
	mi_mad.material_override = _mat_retro(TEX_MADEIRA)

	_malha_racao_vaca = get_node_or_null("MalhaTrigoAbastecido") as MeshInstance3D
	if _malha_racao_vaca == null:
		_malha_racao_vaca = MeshInstance3D.new()
		_malha_racao_vaca.name = "MalhaTrigoAbastecido"
		add_child(_malha_racao_vaca)
	_malha_racao_vaca.mesh = _gerar_malha_racao(tamanho)
	_malha_racao_vaca.material_override = _mat_retro(TEX_TRIGO)

	# Também cria camada dourada no cocho dos porcos, se existir na cena
	var pai_celeiro := get_parent().get_parent() if get_parent() != null else null
	if pai_celeiro != null:
		var cocho_porcos := pai_celeiro.find_child("CochoPorcos", true, false) as Node3D
		if cocho_porcos != null:
			_malha_racao_porcos = cocho_porcos.get_node_or_null("MalhaTrigoPorcos") as MeshInstance3D
			if _malha_racao_porcos == null:
				_malha_racao_porcos = MeshInstance3D.new()
				_malha_racao_porcos.name = "MalhaTrigoPorcos"
				_malha_racao_porcos.mesh = _gerar_malha_racao(Vector3(1.45, 0.25, 0.44))
				_malha_racao_porcos.material_override = _mat_retro(TEX_TRIGO)
				cocho_porcos.add_child(_malha_racao_porcos)

	var col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col == null:
		col = CollisionShape3D.new()
		col.name = "CollisionShape3D"
		add_child(col)
	var box := BoxShape3D.new()
	box.size = Vector3(tamanho.x + 0.12, 0.72, tamanho.z + 0.18)
	col.shape = box
	col.position = Vector3(0.0, 0.36, 0.0)


func _mat_retro(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 1.0
	m.metallic = 0.0
	m.metallic_specular = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.vertex_color_use_as_albedo = true
	return m


func _gerar_malha_cocho() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := tamanho.x
	var h := tamanho.y
	var d := tamanho.z
	var esp := 0.045
	var y_base := h * 0.34
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(st, Vector3(sx * (w * 0.43), y_base * 0.5, sz * (d * 0.38)), Vector3(0.07, y_base, 0.07), Vector3.ZERO, Color(0.68, 0.65, 0.60))
	_add_box(st, Vector3(0.0, y_base + esp * 0.5, 0.0), Vector3(w, esp, d), Vector3.ZERO, Color(0.75, 0.72, 0.68))
	var alt_borda := h - y_base
	_add_box(st, Vector3(0.0, y_base + alt_borda * 0.5, -d * 0.46), Vector3(w, alt_borda, esp), Vector3(-0.14, 0, 0), Color(0.88, 0.85, 0.80))
	_add_box(st, Vector3(0.0, y_base + alt_borda * 0.5, d * 0.46), Vector3(w, alt_borda, esp), Vector3(0.14, 0, 0), Color(0.88, 0.85, 0.80))
	_add_box(st, Vector3(-w * 0.47, y_base + alt_borda * 0.5, 0.0), Vector3(esp, alt_borda, d * 0.94), Vector3.ZERO, Color(0.82, 0.79, 0.74))
	_add_box(st, Vector3(w * 0.47, y_base + alt_borda * 0.5, 0.0), Vector3(esp, alt_borda, d * 0.94), Vector3.ZERO, Color(0.82, 0.79, 0.74))
	return st.commit()


func _gerar_malha_racao(dim: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := dim.x * 0.86
	var d := dim.z * 0.78
	var y_topo := dim.y * 0.86
	_add_box(st, Vector3(0.0, y_topo - 0.04, 0.0), Vector3(w, 0.11, d), Vector3.ZERO, Color(0.98, 0.94, 0.84))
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
	var color_bot := color_top * Color(0.65, 0.63, 0.58)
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


func _obter_trigo_colhido() -> TrigoColhido:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("trigo_colhido") as TrigoColhido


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


func _tocar_som_abastecer() -> void:
	if som_abastecer != null:
		if _audio_abastecer == null:
			_audio_abastecer = AudioStreamPlayer3D.new()
			_audio_abastecer.name = "AudioAbastecerComedouro"
			_audio_abastecer.max_distance = 16.0
			add_child(_audio_abastecer)
		_audio_abastecer.stream = som_abastecer
		_audio_abastecer.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"tarefa_cocho", global_position, -2.0, 18.0)
