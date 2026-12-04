@tool
class_name FardoFeno
extends StaticBody3D

## Fardo de feno low-poly procedural estilo Dread Fields (PS1/PS2).
## Gera malha facetada (Flat Shading, 28 triângulos) com amarrações de corda e colisão física.

const TEXTURA_FENO_PADRAO := preload("res://assets/props/feno/tex_feno_dread.png")

@export var tamanho: Vector3 = Vector3(0.95, 0.50, 0.45):
	set(v):
		tamanho = v
		if is_inside_tree():
			_reconstruir()

@export var semente: int = 1:
	set(v):
		semente = v
		if is_inside_tree():
			_reconstruir()

@export_range(0.0, 0.06, 0.002) var irregularidade: float = 0.018:
	set(v):
		irregularidade = v
		if is_inside_tree():
			_reconstruir()

@export_range(0.0, 0.05, 0.002) var profundidade_corda: float = 0.015:
	set(v):
		profundidade_corda = v
		if is_inside_tree():
			_reconstruir()

@export var gerar_colisao: bool = true:
	set(v):
		gerar_colisao = v
		if is_inside_tree():
			_atualizar_colisao()

@export var textura_feno: Texture2D = TEXTURA_FENO_PADRAO:
	set(v):
		textura_feno = v
		if is_inside_tree():
			_reconstruir()


func _ready() -> void:
	_reconstruir()


func _reconstruir() -> void:
	var malha_inst := get_node_or_null("MalhaFardo") as MeshInstance3D
	if malha_inst == null:
		malha_inst = MeshInstance3D.new()
		malha_inst.name = "MalhaFardo"
		add_child(malha_inst)

	malha_inst.mesh = _gerar_malha_fardo()
	malha_inst.material_override = _criar_material_feno()
	_atualizar_colisao()


func _atualizar_colisao() -> void:
	var col := get_node_or_null("ColisaoFardo") as CollisionShape3D
	if not gerar_colisao:
		if col != null:
			col.disabled = true
		return

	if col == null:
		col = CollisionShape3D.new()
		col.name = "ColisaoFardo"
		add_child(col)

	col.disabled = false
	var box := BoxShape3D.new()
	box.size = tamanho
	col.shape = box
	col.position = Vector3(0.0, tamanho.y * 0.5, 0.0)


func _criar_material_feno() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = textura_feno if textura_feno != null else TEXTURA_FENO_PADRAO
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.metallic_specular = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.vertex_color_use_as_albedo = true
	return mat


func _gerar_malha_fardo() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(semente)

	var hx := tamanho.x * 0.5
	var hy := tamanho.y
	var hz := tamanho.z * 0.5

	# 4 anéis ao longo de X (extremidades + 2 sulcos das cordas em u=0.23 e u=0.77) -> 28 triângulos
	var u_aneis := [0.0, 0.23, 0.77, 1.0]
	var aneis: Array = []

	for i in range(u_aneis.size()):
		var u: float = u_aneis[i]
		var x_base := lerpf(-hx, hx, u)
		var eh_corda := (i == 1 or i == 2)
		var pinch := profundidade_corda if eh_corda else 0.0

		# 4 cantos no plano YZ em sentido anti-horário olhando de +X:
		# 0: bottom-back (-Z, 0), 1: bottom-front (+Z, 0), 2: top-front (+Z, hy), 3: top-back (-Z, hy)
		var cantos_base := [
			Vector3(x_base, 0.0, -hz + pinch),
			Vector3(x_base, 0.0, hz - pinch),
			Vector3(x_base, hy - pinch, hz - pinch),
			Vector3(x_base, hy - pinch, -hz + pinch),
		]
		var anel: Array[Vector3] = []
		for j in range(4):
			var p: Vector3 = cantos_base[j]
			var jx := rng.randf_range(-irregularidade, irregularidade) * (0.45 if eh_corda else 1.0)
			var jy := rng.randf_range(-irregularidade * 0.4, irregularidade * 0.85)
			var jz := rng.randf_range(-irregularidade, irregularidade)
			if j < 2:
				# Mantém a base apoiada no chão (sem afundar abaixo de 0)
				jy = clampf(jy, 0.0, irregularidade * 0.35)
			anel.append(Vector3(p.x + jx, maxf(0.0, p.y + jy), p.z + jz))
		aneis.append(anel)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Lados longitudinais entre anéis consecutivos (3 * 4 quads = 24 triângulos)
	for i in range(3):
		var u0: float = u_aneis[i]
		var u1: float = u_aneis[i + 1]
		var r0: Array = aneis[i]
		var r1: Array = aneis[i + 1]

		# 4 faces ao redor do eixo X:
		# Bottom (0->1), Front +Z (1->2), Top +Y (2->3), Back -Z (3->0)
		var faces_idx := [
			[0, 1, 0.0, 0.25],
			[1, 2, 0.25, 0.50],
			[2, 3, 0.50, 0.75],
			[3, 0, 0.75, 1.00],
		]
		for f in faces_idx:
			var a_idx: int = f[0]
			var b_idx: int = f[1]
			var v0: float = f[2]
			var v1: float = f[3]
			_adicionar_quad_plano(
				st,
				r0[a_idx], r1[a_idx], r1[b_idx], r0[b_idx],
				Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1),
				hy
			)

	# Tampas das extremidades sem passar sobre a faixa das cordas (u entre 0.32 e 0.68)
	var r_esq: Array = aneis[0]
	_adicionar_quad_plano(
		st,
		r_esq[0], r_esq[3], r_esq[2], r_esq[1],
		Vector2(0.32, 0.10), Vector2(0.32, 0.90), Vector2(0.68, 0.90), Vector2(0.68, 0.10),
		hy
	)

	var r_dir: Array = aneis[3]
	_adicionar_quad_plano(
		st,
		r_dir[1], r_dir[2], r_dir[3], r_dir[0],
		Vector2(0.32, 0.10), Vector2(0.32, 0.90), Vector2(0.68, 0.90), Vector2(0.68, 0.10),
		hy
	)

	return st.commit()


func _adicionar_quad_plano(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2,
	altura_ref: float
) -> void:
	# Winding horário olhando de fora no Godot
	_adicionar_triangulo_plano(st, p0, p2, p1, uv0, uv2, uv1, altura_ref)
	_adicionar_triangulo_plano(st, p0, p3, p2, uv0, uv3, uv2, altura_ref)


func _adicionar_triangulo_plano(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3,
	uva: Vector2, uvb: Vector2, uvc: Vector2,
	altura_ref: float
) -> void:
	var normal := (a - b).cross(c - b).normalized()
	var centro := (a + b + c) / 3.0
	var ref_centro := Vector3(0.0, altura_ref * 0.5, 0.0)
	if normal.dot(centro - ref_centro) < 0.0:
		# Garante normal apontando para fora e winding consistente
		var tmp_p := b
		b = c
		c = tmp_p
		var tmp_uv := uvb
		uvb = uvc
		uvc = tmp_uv
		normal = (a - b).cross(c - b).normalized()

	var pts := [a, b, c]
	var uvs := [uva, uvb, uvc]
	for idx in range(3):
		var p: Vector3 = pts[idx]
		var t_h := clampf(p.y / maxf(altura_ref, 0.01), 0.0, 1.0)
		var cor := Color(0.62, 0.58, 0.50).lerp(Color(1.0, 0.98, 0.94), t_h)
		st.set_normal(normal)
		st.set_color(cor)
		st.set_uv(uvs[idx])
		st.add_vertex(p)
