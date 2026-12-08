class_name JanelaAberta
extends Interactable

## Vão da janela aberta na parede frontal da casa (2ª etapa da tarefa "construir_janela" no Dia 2).
## Permanece aberta no Dia 1 e no início do Dia 2; quando o jogador traz as tábuas do paiol,
## prega as tábuas fechando visualmente e fisicamente a abertura.

const TEX_MADEIRA := preload("res://assets/props/celeiro/tex_madeira_baia_dread.png")

@export_category("Configuração da Tarefa")
@export var id_tarefa: String = "construir_janela"
@export var tamanho_vao: Vector3 = Vector3(1.684, 0.789, 0.195)

@export_category("Áudio Opcional")
@export var som_martelar: AudioStream

var janela_fechada: bool = false
var _tabuas_instaladas: Node3D = null
var _colisao_tabuas_instaladas: CollisionShape3D = null
var _colisao_interacao: CollisionShape3D = null
var _audio_martelar: AudioStreamPlayer3D = null


func _init() -> void:
	prompt_interacao = "Fechar Janela Aberta"
	exigir_lanterna_a_noite = false


func _ready() -> void:
	add_to_group("janela_aberta_casa")
	_garantir_estrutura_janela()

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)

	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_estado_por_dia(dia)


func interagir(jogador: Node3D = null) -> void:
	if not pode_interagir():
		return

	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	if dia < 2:
		return

	if GameManager.instance != null and not GameManager.instance.verificar_permissao_tarefa(id_tarefa, true):
		return

	var ja_fechada := janela_fechada or (GameManager.instance != null and GameManager.instance.janela_fechada)
	if ja_fechada:
		return

	var tabuas := _obter_tabuas_paiol()
	var com_tabuas := (GameManager.instance != null and GameManager.instance.jogador_com_tabuas) or (tabuas != null and bool(tabuas.get("jogador_com_tabuas")))
	if not com_tabuas:
		_exibir_pensamento("Esse vão aberto deixa a casa vulnerável... Preciso pegar tábuas no paiol.", 3.8)
		return

	var player := _resolver_player(jogador)
	if _iniciar_timing_micro_interacao(
		player,
		func() -> void: _concluir_pregar_janela(player),
		"Pregar tábuas na janela"
	):
		return

	_concluir_pregar_janela(player)


func _concluir_pregar_janela(player: Player) -> void:
	var ja_fechada := janela_fechada or (GameManager.instance != null and GameManager.instance.janela_fechada)
	if ja_fechada or not pode_interagir():
		return

	var tabuas := _obter_tabuas_paiol()

	# Etapa 2: Pregar as tábuas e vedar o buraco da janela
	janela_fechada = true
	interacao_ativa = false
	_definir_colisao_interacao(false)

	if GameManager.instance != null:
		GameManager.instance.janela_fechada = true
		GameManager.instance.jogador_com_tabuas = false
	if tabuas != null:
		tabuas.set("jogador_com_tabuas", false)
		tabuas.set("concluida", true)

	if player != null and player.has_method("definir_tabuas_visual"):
		player.definir_tabuas_visual(false)

	_definir_tabuas_instaladas(true)
	_tocar_som_martelar()

	_exibir_pensamento("Pronto, a janela está fechada. Menos um lugar aberto para a noite.", 4.5)
	if GameManager.instance != null:
		GameManager.instance.concluir_tarefa(id_tarefa)
	interagiu.emit(player)


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	_atualizar_estado_por_dia(dia)


func _ao_iniciar_novo_dia(dia: int) -> void:
	_atualizar_estado_por_dia(dia)


func _atualizar_estado_por_dia(dia: int) -> void:
	if dia >= 3:
		# A janela já foi pregada com tábuas no Dia 2; permanece fechada e fora das tarefas do Dia 3.
		janela_fechada = true
		interacao_ativa = false
		set_process(false)
		set_physics_process(false)
		_definir_colisao_interacao(false)
		_definir_tabuas_instaladas(true)
		return
	janela_fechada = false
	var ativo_no_dia := dia == 2
	interacao_ativa = ativo_no_dia
	set_process(ativo_no_dia)
	set_physics_process(ativo_no_dia)
	_definir_colisao_interacao(ativo_no_dia)
	_definir_tabuas_instaladas(false)


func _definir_colisao_interacao(ativa: bool) -> void:
	if _colisao_interacao != null:
		_colisao_interacao.disabled = not ativa


func _definir_tabuas_instaladas(fechada: bool) -> void:
	if _tabuas_instaladas != null:
		_tabuas_instaladas.visible = fechada
	if _colisao_tabuas_instaladas != null:
		_colisao_tabuas_instaladas.disabled = not fechada


func _garantir_estrutura_janela() -> void:
	_colisao_interacao = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _colisao_interacao == null:
		_colisao_interacao = CollisionShape3D.new()
		_colisao_interacao.name = "CollisionShape3D"
		var box_int := BoxShape3D.new()
		box_int.size = Vector3(tamanho_vao.x, tamanho_vao.y, tamanho_vao.z + 0.06)
		_colisao_interacao.shape = box_int
		add_child(_colisao_interacao)

	_tabuas_instaladas = get_node_or_null("TabuasJanelaInstaladas") as Node3D
	if _tabuas_instaladas == null:
		_tabuas_instaladas = Node3D.new()
		_tabuas_instaladas.name = "TabuasJanelaInstaladas"
		add_child(_tabuas_instaladas)

	var mi := _tabuas_instaladas.get_node_or_null("MalhaTabuasInstaladas") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "MalhaTabuasInstaladas"
		_tabuas_instaladas.add_child(mi)
	mi.mesh = _gerar_malha_tabuas_pregadas()
	mi.material_override = _mat_retro(TEX_MADEIRA)

	var corpo_fisico := _tabuas_instaladas.get_node_or_null("ColisaoFisica") as StaticBody3D
	if corpo_fisico == null:
		corpo_fisico = StaticBody3D.new()
		corpo_fisico.name = "ColisaoFisica"
		_tabuas_instaladas.add_child(corpo_fisico)

	_colisao_tabuas_instaladas = corpo_fisico.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _colisao_tabuas_instaladas == null:
		_colisao_tabuas_instaladas = CollisionShape3D.new()
		_colisao_tabuas_instaladas.name = "CollisionShape3D"
		var box_fis := BoxShape3D.new()
		box_fis.size = tamanho_vao
		_colisao_tabuas_instaladas.shape = box_fis
		corpo_fisico.add_child(_colisao_tabuas_instaladas)

	_audio_martelar = get_node_or_null("AudioMartelar") as AudioStreamPlayer3D
	if _audio_martelar == null:
		_audio_martelar = AudioStreamPlayer3D.new()
		_audio_martelar.name = "AudioMartelar"
		_audio_martelar.max_distance = 18.0
		add_child(_audio_martelar)

	_definir_tabuas_instaladas(false)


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


func _gerar_malha_tabuas_pregadas() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var w := tamanho_vao.x + 0.04
	var h := tamanho_vao.y
	var esp_tabua := 0.036
	var qtd_tabuas := 5
	var alt_tabua := (h / float(qtd_tabuas)) + 0.012

	# 5 tábuas horizontais vedando toda a altura do vão sem frestas
	for i in range(qtd_tabuas):
		var frac := (float(i) + 0.5) / float(qtd_tabuas)
		var y := -h * 0.5 + frac * h
		var z_off := 0.012 if (i % 2 == 0) else -0.012
		var rot_z := 0.018 * (1.0 if i % 2 == 0 else -1.0)
		var tom := 0.78 + 0.04 * float((i * 3) % 4)
		var cor := Color(tom, tom * 0.93, tom * 0.85)
		_add_box(st, Vector3(0.0, y, z_off), Vector3(w, alt_tabua, esp_tabua), Vector3(0.0, 0.0, rot_z), cor)

	# 2 travessas verticais e pregos escuros nas extremidades (visíveis por dentro e por fora)
	for sx in [-w * 0.36, w * 0.36]:
		_add_box(st, Vector3(sx, 0.0, 0.0), Vector3(0.085, h + 0.02, 0.068), Vector3.ZERO, Color(0.58, 0.52, 0.45))
		for i in range(qtd_tabuas):
			var frac := (float(i) + 0.5) / float(qtd_tabuas)
			var y := -h * 0.5 + frac * h
			_add_box(st, Vector3(sx, y, 0.0), Vector3(0.022, 0.022, 0.082), Vector3.ZERO, Color(0.22, 0.21, 0.20))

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


func _obter_tabuas_paiol() -> Interactable:
	if get_tree() == null:
		return null
	return get_tree().get_first_node_in_group("tabuas_paiol") as Interactable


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


func _tocar_som_martelar() -> void:
	if som_martelar != null:
		if _audio_martelar == null:
			_audio_martelar = AudioStreamPlayer3D.new()
			_audio_martelar.name = "AudioMartelar"
			_audio_martelar.max_distance = 18.0
			add_child(_audio_martelar)
		_audio_martelar.stream = som_martelar
		_audio_martelar.play()
	else:
		BancoAudioDelusio.tocar_3d(self, &"tarefa_janela", global_position, -1.0, 18.0)
