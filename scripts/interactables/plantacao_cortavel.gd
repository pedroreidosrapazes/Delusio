@tool
class_name PlantacaoCortavel
extends MultiMeshInstance3D

## Plantação/lavoura cortável em MultiMeshInstance3D (estilo low-poly / PSX).
## Organizada em fileiras orgânicas, 3 planos cruzados em asterisco e canteiro de terra arada.

signal tufo_cortado(cortados_agora: int, total_cortados: int, meta: int)
signal tarefa_rocar_concluida(id_tarefa: String)

@export_category("Visual da Plantação")
@export var textura_plantacao: Texture2D:
	set(value):
		textura_plantacao = value
		_atualizar_material()

@export var cor_tint: Color = Color(0.85, 0.78, 0.55, 1.0):
	set(value):
		cor_tint = value
		_atualizar_material()

@export_range(1, 30, 1) var linhas: int = 8:
	set(value):
		linhas = maxi(1, value)
		if is_inside_tree():
			_gerar_plantacao()

@export_range(1, 30, 1) var colunas: int = 10:
	set(value):
		colunas = maxi(1, value)
		if is_inside_tree():
			_gerar_plantacao()

@export var espacamento: Vector2 = Vector2(1.1, 1.3):
	set(value):
		espacamento = Vector2(maxf(0.3, value.x), maxf(0.3, value.y))
		if is_inside_tree():
			_gerar_plantacao()

@export_range(0.0, 0.5, 0.01) var jitter: float = 0.15:
	set(value):
		jitter = clampf(value, 0.0, 0.5)
		if is_inside_tree():
			_gerar_plantacao()

@export var largura_tufo: float = 0.75:
	set(value):
		largura_tufo = maxf(0.2, value)
		if is_inside_tree():
			_gerar_malha_asterisco()

@export var altura_min_max: Vector2 = Vector2(1.2, 1.7):
	set(value):
		altura_min_max = value
		if is_inside_tree():
			_gerar_plantacao()

@export var gerar_canteiro_terra: bool = true:
	set(value):
		gerar_canteiro_terra = value
		if is_inside_tree():
			_atualizar_canteiro_terra()

@export_range(0.0, 1.0, 0.05) var arredondamento_bordas: float = 0.85:
	set(value):
		arredondamento_bordas = clampf(value, 0.0, 1.0)
		if is_inside_tree():
			_gerar_plantacao()

@export var semente_aleatoria: int = 42:
	set(value):
		semente_aleatoria = value
		if is_inside_tree():
			_gerar_plantacao()

@export_category("Tarefa e Áudio")
@export var id_tarefa: String = "rocar_mato"
@export var nome_exibicao: String = "Roçar plantação"
@export_range(0.5, 1.0, 0.05) var porcentagem_para_concluir: float = 0.92:
	set(value):
		porcentagem_para_concluir = clampf(value, 0.5, 1.0)
		tufos_para_concluir = obter_meta_corte()
var tufos_para_concluir: int = 74
@export var som_corte: AudioStream

const NOME_EXIBICAO_PADRAO := "Roçar plantação"
const RESOLUCAO_TEXTURA_TERRA := 256
static var _textura_terra_cache: ImageTexture = null

var concluida: bool = false
var tufos_cortados: int = 0

var _transforms_iniciais: Array[Transform3D] = []
var _transforms_atuais: Array[Transform3D] = []
var _posicoes_locais: Array[Vector3] = []
var _cortados: Array[bool] = []
var _material_retro: StandardMaterial3D
var _material_espiga: StandardMaterial3D
var _audio_corte: AudioStreamPlayer3D
var _canteiro_mesh: MeshInstance3D


func _ready() -> void:
	_garantir_material()
	_gerar_malha_asterisco()
	_gerar_plantacao()

	if Engine.is_editor_hint():
		return

	add_to_group("tarefas")
	add_to_group("plantacoes_cortaveis")
	_garantir_audio_player()

	if GameManager.instance != null and not GameManager.instance.dia_iniciado.is_connected(_ao_iniciar_novo_dia):
		GameManager.instance.dia_iniciado.connect(_ao_iniciar_novo_dia)
	resetar_tarefa()


func _garantir_material() -> void:
	if _material_retro == null:
		_material_retro = StandardMaterial3D.new()
		_material_retro.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_material_retro.alpha_scissor_threshold = 0.5
		_material_retro.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material_retro.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_material_retro.roughness = 1.0
		_material_retro.metallic_specular = 0.0
		_material_retro.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if _material_espiga == null:
		_material_espiga = StandardMaterial3D.new()
		_material_espiga.albedo_color = Color(0.95, 0.74, 0.26, 1.0)
		_material_espiga.roughness = 0.92
		_material_espiga.metallic_specular = 0.0
		_material_espiga.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_material_espiga.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_atualizar_material()


func _atualizar_material() -> void:
	if _material_retro != null:
		_material_retro.albedo_texture = textura_plantacao
		_material_retro.albedo_color = cor_tint


func _garantir_audio_player() -> void:
	if _audio_corte != null:
		return
	_audio_corte = get_node_or_null("AudioCorte3D") as AudioStreamPlayer3D
	if _audio_corte == null:
		_audio_corte = AudioStreamPlayer3D.new()
		_audio_corte.name = "AudioCorte3D"
		_audio_corte.max_distance = 18.0
		add_child(_audio_corte)


func _gerar_malha_asterisco() -> void:
	_garantir_material()

	# Superfície 0: Caule 3D + 4 folhas largas arqueadas (estilo milho/lavoura Dread Fields)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_adicionar_prisma(st, Vector3.ZERO, 0.055, 0.025, 1.0)

	var escala_folha := clampf(largura_tufo * 0.55, 0.25, 0.85)
	var alturas_folha := [0.26, 0.44, 0.60, 0.76]
	for i in range(4):
		var ang := deg_to_rad(float(i) * 90.0 + 22.0)
		_adicionar_folha_arqueada(st, float(alturas_folha[i]), ang, escala_folha)

	st.generate_normals()
	var malha := st.commit()
	malha.surface_set_material(0, _material_retro)

	# Superfície 1: Espigas douradas e pendão no topo para diferenciar imediatamente da grama
	var st_espiga := SurfaceTool.new()
	st_espiga.begin(Mesh.PRIMITIVE_TRIANGLES)
	_adicionar_espiga(st_espiga, Vector3(0.05, 0.52, 0.02), Vector3(0.11, 0.72, 0.05), 0.042)
	_adicionar_espiga(st_espiga, Vector3(-0.04, 0.66, -0.03), Vector3(-0.10, 0.84, -0.06), 0.038)
	_adicionar_espiga(st_espiga, Vector3(0.0, 0.94, 0.0), Vector3(0.0, 1.08, 0.0), 0.028)
	st_espiga.generate_normals()
	st_espiga.commit(malha)
	malha.surface_set_material(1, _material_espiga)

	if multimesh == null:
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = malha


func _adicionar_prisma(st: SurfaceTool, base: Vector3, r_base: float, r_topo: float, altura: float) -> void:
	var b := [
		base + Vector3(-r_base, 0.0, -r_base),
		base + Vector3(r_base, 0.0, -r_base),
		base + Vector3(r_base, 0.0, r_base),
		base + Vector3(-r_base, 0.0, r_base)
	]
	var t := [
		base + Vector3(-r_topo, altura, -r_topo),
		base + Vector3(r_topo, altura, -r_topo),
		base + Vector3(r_topo, altura, r_topo),
		base + Vector3(-r_topo, altura, r_topo)
	]
	for i in range(4):
		var nxt := (i + 1) % 4
		_adicionar_quad_livre(st, b[i], b[nxt], t[nxt], t[i])


func _adicionar_folha_arqueada(st: SurfaceTool, y_base: float, angulo: float, comp: float) -> void:
	var dir := Vector3(cos(angulo), 0.0, sin(angulo))
	var lado := Vector3(-dir.z, 0.0, dir.x) * 0.075

	var p0 := Vector3(0.0, y_base, 0.0)
	var p_meio := dir * (comp * 0.55) + Vector3(0.0, y_base + 0.14, 0.0)
	var p_ponta := dir * comp + Vector3(0.0, y_base - 0.08, 0.0)

	_adicionar_quad_livre(st, p0 - lado, p0 + lado, p_meio + lado * 0.85, p_meio - lado * 0.85)
	_adicionar_quad_livre(st, p_meio - lado * 0.85, p_meio + lado * 0.85, p_ponta + lado * 0.15, p_ponta - lado * 0.15)


func _adicionar_espiga(st: SurfaceTool, inicio: Vector3, fim: Vector3, raio: float) -> void:
	var dir := (fim - inicio).normalized()
	var ref := Vector3.FORWARD if absf(dir.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var u := dir.cross(ref).normalized() * raio
	var v := dir.cross(u).normalized() * raio
	var b := [inicio - u - v, inicio + u - v, inicio + u + v, inicio - u + v]
	var t := [fim - u * 0.45 - v * 0.45, fim + u * 0.45 - v * 0.45, fim + u * 0.45 + v * 0.45, fim - u * 0.45 + v * 0.45]
	for i in range(4):
		var nxt := (i + 1) % 4
		_adicionar_quad_livre(st, b[i], b[nxt], t[nxt], t[i])


func _adicionar_quad_livre(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p1)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)

	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p3)


func _gerar_plantacao() -> void:
	if multimesh == null:
		_gerar_malha_asterisco()

	var total_tufos := linhas * colunas
	if multimesh.transform_format != MultiMesh.TRANSFORM_3D:
		multimesh.instance_count = 0
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.instance_count = total_tufos

	_transforms_iniciais.clear()
	_transforms_atuais.clear()
	_posicoes_locais.clear()
	_cortados.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = semente_aleatoria

	var largura_total := float(maxi(0, colunas - 1)) * espacamento.x
	var comp_total := float(maxi(0, linhas - 1)) * espacamento.y
	var origem := Vector3(-largura_total * 0.5, 0.0, -comp_total * 0.5)
	var alt_min := minf(altura_min_max.x, altura_min_max.y)
	var alt_max := maxf(altura_min_max.x, altura_min_max.y)

	var idx := 0
	var metade_x := maxf(0.1, largura_total * 0.5)
	var metade_z := maxf(0.1, comp_total * 0.5)
	for l in range(linhas):
		for c in range(colunas):
			var pos := origem + Vector3(
				float(c) * espacamento.x + rng.randf_range(-jitter, jitter),
				0.0,
				float(l) * espacamento.y + rng.randf_range(-jitter, jitter)
			)
			var ponto_arred := _aplicar_arredondamento_organico(pos.x, pos.z, metade_x, metade_z, 0.0, 0.0)
			pos.x = ponto_arred.x
			pos.z = ponto_arred.y
			var rot_y := rng.randf_range(0.0, TAU)
			var esc_xz := rng.randf_range(0.9, 1.1)
			var esc_y := rng.randf_range(alt_min, alt_max)

			var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(esc_xz, esc_y, esc_xz))
			var transf := Transform3D(basis, pos)

			_transforms_iniciais.append(transf)
			_transforms_atuais.append(transf)
			_posicoes_locais.append(pos)
			_cortados.append(false)
			multimesh.set_instance_transform(idx, transf)
			idx += 1

	tufos_cortados = 0
	concluida = false
	nome_exibicao = NOME_EXIBICAO_PADRAO
	tufos_para_concluir = obter_meta_corte()
	_atualizar_canteiro_terra()


func obter_meta_corte() -> int:
	var total := _transforms_iniciais.size() if not _transforms_iniciais.is_empty() else (linhas * colunas)
	return maxi(1, int(ceilf(float(total) * porcentagem_para_concluir)))


static func _hash_2d_terra(ix: int, iy: int) -> float:
	var n: int = (ix * 374761393 + iy * 668265263 + 1442695041) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = (n ^ (n >> 16)) & 0x7fffffff
	return float(n) / 2147483647.0


static func _obter_textura_terra_arada() -> ImageTexture:
	if _textura_terra_cache != null:
		return _textura_terra_cache

	var tam := RESOLUCAO_TEXTURA_TERRA
	var img := Image.create(tam, tam, false, Image.FORMAT_RGBA8)
	var cor_sulco := Color("#1f160f")
	var cor_terra := Color("#36281c")
	var cor_barro := Color("#4a3728")

	for y in range(tam):
		var v := float(y) / float(tam)
		for x in range(tam):
			var u := float(x) / float(tam)
			var wobble := sin(u * TAU * 2.0) * 0.025 + sin(u * TAU * 5.0 + 1.3) * 0.012
			var fase_sulco := (v + wobble) * TAU * 2.0
			var sulco := pow(clampf(0.5 + 0.5 * cos(fase_sulco), 0.0, 1.0), 0.85)

			var h1 := _hash_2d_terra(x, y)
			var h2 := _hash_2d_terra(x >> 1, y >> 1)
			var h4 := _hash_2d_terra(x >> 2, y >> 2)
			var grao := h1 * 0.45 + h2 * 0.35 + h4 * 0.20

			var cor := cor_sulco.lerp(cor_terra, smoothstep(0.12, 0.55, sulco))
			cor = cor.lerp(cor_barro, smoothstep(0.55, 0.98, sulco) * clampf(0.30 + grao * 0.70, 0.0, 1.0))

			var delta_lum := (grao - 0.5) * 0.16
			if h1 < 0.08:
				cor = cor.lerp(cor_sulco, 0.55)
			elif h1 > 0.93:
				cor = cor.lerp(cor_barro, 0.45)

			cor.r = clampf(cor.r + delta_lum, 0.0, 1.0)
			cor.g = clampf(cor.g + delta_lum * 0.85, 0.0, 1.0)
			cor.b = clampf(cor.b + delta_lum * 0.7, 0.0, 1.0)
			cor.a = 1.0
			img.set_pixel(x, y, cor)

	_textura_terra_cache = ImageTexture.create_from_image(img)
	return _textura_terra_cache


func _atualizar_canteiro_terra() -> void:
	_canteiro_mesh = get_node_or_null("CanteiroTerraArada") as MeshInstance3D
	if not gerar_canteiro_terra:
		if _canteiro_mesh != null:
			_canteiro_mesh.visible = false
		return

	if _canteiro_mesh == null:
		_canteiro_mesh = MeshInstance3D.new()
		_canteiro_mesh.name = "CanteiroTerraArada"
		_canteiro_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_canteiro_mesh)

	_canteiro_mesh.visible = true
	_canteiro_mesh.position = Vector3(0.0, 0.02, 0.0)

	var largura_base := float(colunas) * espacamento.x + 0.6
	var comp_base := float(linhas) * espacamento.y + 0.6
	var mat_terra := StandardMaterial3D.new()
	mat_terra.albedo_texture = _obter_textura_terra_arada()
	mat_terra.albedo_color = Color.WHITE
	mat_terra.uv1_scale = Vector3(float(colunas) * 0.5, float(linhas) * 0.5, 1.0)
	mat_terra.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat_terra.roughness = 1.0
	mat_terra.metallic_specular = 0.0
	mat_terra.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	var malha_canteiro := _construir_malha_canteiro(largura_base, comp_base)
	malha_canteiro.surface_set_material(0, mat_terra)
	_canteiro_mesh.mesh = malha_canteiro


func _aplicar_arredondamento_organico(px: float, pz: float, hx: float, hz: float, amp_onda: float, fase_seed: float) -> Vector2:
	var nx := px / maxf(0.001, hx)
	var nz := pz / maxf(0.001, hz)
	var r_box := maxf(absf(nx), absf(nz))
	if r_box <= 0.0001:
		return Vector2(px, pz)

	var r_circle := sqrt(nx * nx + nz * nz)
	var fator_canto := clampf((r_box - 0.35) / 0.65, 0.0, 1.0)
	var escala_canto := lerpf(1.0, r_box / maxf(0.0001, r_circle), arredondamento_bordas * fator_canto)

	var ang := atan2(nz, nx)
	var onda := 0.0
	if amp_onda > 0.0:
		var fator_borda := clampf((r_box - 0.65) / 0.35, 0.0, 1.0)
		onda = (sin(ang * 5.0 + fase_seed) * 0.65 + cos(ang * 9.0 - fase_seed * 0.7) * 0.35) * amp_onda * fator_borda

	return Vector2(px * escala_canto * (1.0 + onda), pz * escala_canto * (1.0 + onda))


func _construir_malha_canteiro(largura: float, comprimento: float) -> ArrayMesh:
	var seg_x := maxi(10, colunas * 2)
	var seg_z := maxi(10, linhas * 2)
	var borda_chanfro := 0.42
	var rng := RandomNumberGenerator.new()
	rng.seed = semente_aleatoria + 77
	var fase_onda := float(semente_aleatoria) * 0.37

	var cols_pts := seg_x + 3
	var rows_pts := seg_z + 3
	var xs: Array[float] = []
	var zs: Array[float] = []

	xs.append(-largura * 0.5 - borda_chanfro)
	for ix in range(seg_x + 1):
		xs.append(-largura * 0.5 + (float(ix) / float(seg_x)) * largura)
	xs.append(largura * 0.5 + borda_chanfro)

	zs.append(-comprimento * 0.5 - borda_chanfro)
	for iz in range(seg_z + 1):
		zs.append(-comprimento * 0.5 + (float(iz) / float(seg_z)) * comprimento)
	zs.append(comprimento * 0.5 + borda_chanfro)

	var hx := maxf(0.1, largura * 0.5)
	var hz := maxf(0.1, comprimento * 0.5)
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for iz in range(rows_pts):
		for ix in range(cols_pts):
			var eh_borda := (ix == 0 or ix == cols_pts - 1 or iz == 0 or iz == rows_pts - 1)
			var px := xs[ix]
			var pz := zs[iz]
			var ponto := _aplicar_arredondamento_organico(px, pz, hx, hz, 0.045, fase_onda)
			px = ponto.x
			pz = ponto.y

			var py := 0.0
			if eh_borda:
				px += rng.randf_range(-0.08, 0.08)
				pz += rng.randf_range(-0.08, 0.08)
				py = -0.05
			else:
				py = rng.randf_range(-0.005, 0.006)
			verts.append(Vector3(px, py, pz))
			uvs.append(Vector2((px / largura) + 0.5, (pz / comprimento) + 0.5))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(rows_pts - 1):
		for ix in range(cols_pts - 1):
			var i00 := iz * cols_pts + ix
			var i10 := i00 + 1
			var i01 := (iz + 1) * cols_pts + ix
			var i11 := i01 + 1

			st.set_uv(uvs[i00]); st.add_vertex(verts[i00])
			st.set_uv(uvs[i10]); st.add_vertex(verts[i10])
			st.set_uv(uvs[i11]); st.add_vertex(verts[i11])

			st.set_uv(uvs[i00]); st.add_vertex(verts[i00])
			st.set_uv(uvs[i11]); st.add_vertex(verts[i11])
			st.set_uv(uvs[i01]); st.add_vertex(verts[i01])

	st.generate_normals()
	return st.commit()


func tem_tufo_no_alcance(posicao_mundo: Vector3, raio: float = 2.0) -> bool:
	if not Engine.is_editor_hint() and GameManager.instance != null and GameManager.instance.dia_atual != 1:
		return false
	if _posicoes_locais.is_empty():
		return false
	var raio_efetivo := maxf(0.1, raio)
	for i in range(_posicoes_locais.size()):
		if _cortados[i]:
			continue
		var pos_tufo_mundo := global_transform * _posicoes_locais[i]
		var dist_xz := Vector2(pos_tufo_mundo.x, pos_tufo_mundo.z).distance_to(Vector2(posicao_mundo.x, posicao_mundo.z))
		var dif_y := absf(pos_tufo_mundo.y - posicao_mundo.y)
		if dist_xz <= raio_efetivo and dif_y <= 2.8:
			return true
	return false


func cortar_na_area(posicao_mundo: Vector3, raio: float = 1.8) -> int:
	if not Engine.is_editor_hint() and GameManager.instance != null and GameManager.instance.dia_atual != 1:
		return 0
	if multimesh == null or _transforms_iniciais.is_empty():
		return 0

	var cortados_agora := 0
	var raio_efetivo := maxf(0.1, raio)

	for i in range(_transforms_iniciais.size()):
		if _cortados[i]:
			continue

		var pos_tufo_mundo := global_transform * _posicoes_locais[i]
		var dist_xz := Vector2(pos_tufo_mundo.x, pos_tufo_mundo.z).distance_to(Vector2(posicao_mundo.x, posicao_mundo.z))
		var dif_y := absf(pos_tufo_mundo.y - posicao_mundo.y)

		if dist_xz <= raio_efetivo and dif_y <= 2.8:
			_ocultar_tufo(i)
			cortados_agora += 1
			tufos_cortados += 1

	if cortados_agora > 0:
		_tocar_som_corte(posicao_mundo)
		var meta := obter_meta_corte()
		var cortados_exibidos := mini(tufos_cortados, meta)
		tufo_cortado.emit(cortados_agora, cortados_exibidos, meta)

		if not concluida and tufos_cortados >= meta:
			concluida = true
			_limpar_tufos_restantes()
			nome_exibicao = NOME_EXIBICAO_PADRAO
			tarefa_rocar_concluida.emit(id_tarefa)
			_notificar_game_manager()
		elif not concluida:
			nome_exibicao = "%s (%d/%d)" % [NOME_EXIBICAO_PADRAO, cortados_exibidos, meta]
			if GameManager.instance != null:
				GameManager.instance.status_temporario.emit("Lavoura — Cortados: %d / %d" % [cortados_exibidos, meta])

	return cortados_agora


func _ocultar_tufo(indice: int) -> void:
	_cortados[indice] = true
	var t := _transforms_iniciais[indice]
	# Zera a escala Y para ocultar o tufo instantaneamente sem física pesada
	t.basis.y = Vector3.ZERO
	if indice < _transforms_atuais.size():
		_transforms_atuais[indice] = t
	multimesh.set_instance_transform(indice, t)


func _limpar_tufos_restantes() -> void:
	if multimesh == null:
		return
	for i in range(_transforms_iniciais.size()):
		if _cortados[i]:
			continue
		_ocultar_tufo(i)
	tufos_cortados = _transforms_iniciais.size()


func _tocar_som_corte(posicao_mundo: Vector3) -> void:
	if som_corte == null:
		return
	_garantir_audio_player()
	if _audio_corte == null:
		return
	_audio_corte.global_position = posicao_mundo
	_audio_corte.stream = som_corte
	_audio_corte.pitch_scale = randf_range(0.92, 1.08)
	_audio_corte.play()


func _notificar_game_manager() -> void:
	if GameManager.instance != null:
		GameManager.instance.concluir_tarefa(id_tarefa)
	elif get_tree() != null and get_tree().current_scene != null:
		var gerente := get_tree().current_scene.get_node_or_null("GameManager")
		if gerente != null and gerente.has_method("concluir_tarefa"):
			gerente.concluir_tarefa(id_tarefa)


func resetar_tarefa() -> void:
	var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
	var ativa_dia_1 := dia == 1
	if ativa_dia_1:
		if not is_in_group("tarefas"):
			add_to_group("tarefas")
		if not is_in_group("plantacoes_cortaveis"):
			add_to_group("plantacoes_cortaveis")
	else:
		if is_in_group("tarefas"):
			remove_from_group("tarefas")
		if is_in_group("plantacoes_cortaveis"):
			remove_from_group("plantacoes_cortaveis")
	concluida = not ativa_dia_1
	set_process(ativa_dia_1)
	set_physics_process(ativa_dia_1)
	tufos_cortados = 0
	nome_exibicao = NOME_EXIBICAO_PADRAO
	tufos_para_concluir = obter_meta_corte()
	if multimesh == null:
		return
	for i in range(_transforms_iniciais.size()):
		if ativa_dia_1:
			_cortados[i] = false
			if i < _transforms_atuais.size():
				_transforms_atuais[i] = _transforms_iniciais[i]
			multimesh.set_instance_transform(i, _transforms_iniciais[i])
		else:
			_ocultar_tufo(i)


func _ao_iniciar_novo_dia(_dia: int) -> void:
	resetar_tarefa()
