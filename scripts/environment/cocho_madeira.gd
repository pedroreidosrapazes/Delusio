@tool
class_name CochoMadeira
extends StaticBody3D

## Cocho de madeira rústico low-poly para baia da vaca (com feno seco) ou chiqueiro (com lama/ração).

const TEX_MADEIRA := preload("res://assets/props/celeiro/tex_madeira_baia_dread.png")
const TEX_FENO := preload("res://assets/props/feno/tex_feno_dread.png")
const TEX_LAMA := preload("res://assets/props/celeiro/tex_lama_poca_dread.png")

enum TipoConteudo { FENO_SECO = 0, LAMA_RACAO = 1 }

@export var tipo_conteudo: TipoConteudo = TipoConteudo.FENO_SECO:
	set(v):
		tipo_conteudo = v
		if is_inside_tree():
			_reconstruir()

@export var tamanho: Vector3 = Vector3(1.15, 0.44, 0.48):
	set(v):
		tamanho = v
		if is_inside_tree():
			_reconstruir()


func _ready() -> void:
	_reconstruir()


func _reconstruir() -> void:
	var mi_mad := get_node_or_null("MalhaMadeira") as MeshInstance3D
	if mi_mad == null:
		mi_mad = MeshInstance3D.new()
		mi_mad.name = "MalhaMadeira"
		add_child(mi_mad)
	mi_mad.mesh = _gerar_malha_cocho()
	mi_mad.material_override = _mat_retro(TEX_MADEIRA)

	var mi_cont := get_node_or_null("MalhaConteudo") as MeshInstance3D
	if mi_cont == null:
		mi_cont = MeshInstance3D.new()
		mi_cont.name = "MalhaConteudo"
		add_child(mi_cont)
	mi_cont.mesh = _gerar_malha_conteudo()
	if tipo_conteudo == TipoConteudo.FENO_SECO:
		mi_cont.material_override = _mat_retro(TEX_FENO)
	else:
		var mat_lama := _mat_retro(TEX_LAMA)
		mat_lama.albedo_color = Color(0.85, 0.78, 0.70)
		mi_cont.material_override = mat_lama

	var col := get_node_or_null("ColisaoCocho") as CollisionShape3D
	if col == null:
		col = CollisionShape3D.new()
		col.name = "ColisaoCocho"
		add_child(col)
	var box := BoxShape3D.new()
	box.size = tamanho
	col.shape = box
	col.position = Vector3(0.0, tamanho.y * 0.5, 0.0)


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
	var y_base := h * 0.34 if h > 0.32 else 0.05

	# 4 pernas curtas se cocho alto (vaca) ou sapatas baixas (porcos)
	if h > 0.32:
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_add_box(st, Vector3(sx * (w * 0.43), y_base * 0.5, sz * (d * 0.38)), Vector3(0.07, y_base, 0.07), Vector3.ZERO, Color(0.68, 0.65, 0.60))

	# Fundo da caixa
	_add_box(st, Vector3(0.0, y_base + esp * 0.5, 0.0), Vector3(w, esp, d), Vector3.ZERO, Color(0.75, 0.72, 0.68))

	# Laterais inclinadas (abertas no topo)
	var alt_borda := h - y_base
	_add_box(st, Vector3(0.0, y_base + alt_borda * 0.5, -d * 0.46), Vector3(w, alt_borda, esp), Vector3(-0.14, 0, 0), Color(0.88, 0.85, 0.80))
	_add_box(st, Vector3(0.0, y_base + alt_borda * 0.5, d * 0.46), Vector3(w, alt_borda, esp), Vector3(0.14, 0, 0), Color(0.88, 0.85, 0.80))
	_add_box(st, Vector3(-w * 0.47, y_base + alt_borda * 0.5, 0.0), Vector3(esp, alt_borda, d * 0.94), Vector3.ZERO, Color(0.82, 0.79, 0.74))
	_add_box(st, Vector3(w * 0.47, y_base + alt_borda * 0.5, 0.0), Vector3(esp, alt_borda, d * 0.94), Vector3.ZERO, Color(0.82, 0.79, 0.74))

	return st.commit()


func _gerar_malha_conteudo() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := tamanho.x * 0.86
	var d := tamanho.z * 0.78
	var y_topo := tamanho.y * 0.84 if tipo_conteudo == TipoConteudo.FENO_SECO else tamanho.y * 0.70
	var esp_c := 0.10 if tipo_conteudo == TipoConteudo.FENO_SECO else 0.04
	_add_box(st, Vector3(0.0, y_topo - esp_c * 0.4, 0.0), Vector3(w, esp_c, d), Vector3.ZERO, Color(0.95, 0.92, 0.86))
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
