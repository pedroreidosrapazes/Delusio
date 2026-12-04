@tool
class_name PalhaChao
extends Node3D

## Palha espalhada e tufos cruzados rasos no piso do celeiro (estilo Dread Fields / PS1-PS2).
## Usa Alpha Scissor = 0.5, Cull Disabled, Filter Nearest e escurecimento na base para integrar ao chão.

const TEXTURA_PALHA_PADRAO := preload("res://assets/props/feno/tex_palha_chao_dread.png")

@export var raio_espalhamento: Vector2 = Vector2(2.1, 1.6):
	set(v):
		raio_espalhamento = v
		if is_inside_tree():
			_reconstruir()

@export_range(4, 60, 1) var quantidade_tufos: int = 24:
	set(v):
		quantidade_tufos = v
		if is_inside_tree():
			_reconstruir()

@export var incluir_camada_rasa: bool = true:
	set(v):
		incluir_camada_rasa = v
		if is_inside_tree():
			_reconstruir()

@export var semente: int = 11:
	set(v):
		semente = v
		if is_inside_tree():
			_reconstruir()

@export var textura_palha: Texture2D = TEXTURA_PALHA_PADRAO:
	set(v):
		textura_palha = v
		if is_inside_tree():
			_reconstruir()


func _ready() -> void:
	_reconstruir()


func _reconstruir() -> void:
	var malha_inst := get_node_or_null("MalhaPalha") as MeshInstance3D
	if malha_inst == null:
		malha_inst = MeshInstance3D.new()
		malha_inst.name = "MalhaPalha"
		add_child(malha_inst)

	malha_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	malha_inst.mesh = _gerar_malha_palha()
	malha_inst.material_override = _criar_material_palha()


func _criar_material_palha() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = textura_palha if textura_palha != null else TEXTURA_PALHA_PADRAO
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_OFF
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.metallic_specular = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.vertex_color_use_as_albedo = true
	return mat


func _gerar_malha_palha() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(semente)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1) Planos rasos quase colados ao piso para formar cama de palha espalhada
	if incluir_camada_rasa:
		var num_placas := maxi(6, quantidade_tufos / 2)
		for i in range(num_placas):
			var ang := rng.randf_range(0.0, TAU)
			var dist_n := sqrt(rng.randf_range(0.02, 1.0))
			var cx := cos(ang) * raio_espalhamento.x * dist_n * 0.85
			var cz := sin(ang) * raio_espalhamento.y * dist_n * 0.85
			var rot_y := rng.randf_range(0.0, TAU)
			var largura := rng.randf_range(0.55, 0.95)
			var comp := rng.randf_range(0.55, 0.95)
			var y_placa := 0.006 + float(i % 4) * 0.002

			var basis_p := Basis(Vector3.UP, rot_y)
			var hw := largura * 0.5
			var hd := comp * 0.5
			var p0 := Vector3(cx, y_placa, cz) + basis_p * Vector3(-hw, 0.0, -hd)
			var p1 := Vector3(cx, y_placa, cz) + basis_p * Vector3(hw, 0.0, -hd)
			var p2 := Vector3(cx, y_placa, cz) + basis_p * Vector3(hw, 0.014, hd)
			var p3 := Vector3(cx, y_placa, cz) + basis_p * Vector3(-hw, 0.014, hd)

			# Base escura para integrar ao chão de madeira do celeiro
			var cor_placa := Color(0.55, 0.50, 0.42).lerp(Color(0.76, 0.70, 0.58), 1.0 - dist_n * 0.65)
			_add_quad(
				st, p0, p1, p2, p3,
				Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.15), Vector2(0.0, 0.15),
				Vector3.UP, cor_placa, cor_placa
			)

	# 2) Pequenos tufos cruzados rasos (2 cartas em X por tufo, levemente inclinadas)
	for i in range(quantidade_tufos):
		var ang := rng.randf_range(0.0, TAU)
		var dist_n := sqrt(rng.randf_range(0.0, 1.0))
		var cx := cos(ang) * raio_espalhamento.x * dist_n
		var cz := sin(ang) * raio_espalhamento.y * dist_n
		var yaw := rng.randf_range(0.0, TAU)
		var largura := rng.randf_range(0.26, 0.44)
		var altura := rng.randf_range(0.08, 0.14)

		var cor_base := Color(0.36, 0.32, 0.25)
		var cor_topo := Color(0.84, 0.78, 0.66).lerp(Color(0.65, 0.58, 0.48), dist_n * 0.45)

		for c_idx in range(2):
			var rot_c := yaw + float(c_idx) * (PI * 0.5 + rng.randf_range(-0.22, 0.22))
			var dir_x := Vector3(cos(rot_c), 0.0, sin(rot_c))
			var dir_inclinacao := Vector3(-sin(rot_c), 0.0, cos(rot_c)) * rng.randf_range(-0.04, 0.04)
			var hw := largura * 0.5

			var b0 := Vector3(cx, 0.0, cz) - dir_x * hw
			var b1 := Vector3(cx, 0.0, cz) + dir_x * hw
			var t1 := b1 + Vector3(0.0, altura, 0.0) + dir_inclinacao
			var t0 := b0 + Vector3(0.0, altura, 0.0) + dir_inclinacao
			var nrm := dir_inclinacao.normalized() if dir_inclinacao.length() > 0.001 else Vector3.FORWARD

			_add_quad(
				st, b0, b1, t1, t0,
				Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0),
				nrm, cor_base, cor_topo
			)

	return st.commit()


func _add_quad(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2,
	normal: Vector3,
	cor_base: Color,
	cor_topo: Color
) -> void:
	var pts := [p0, p1, p2, p0, p2, p3]
	var uvs := [uv0, uv1, uv2, uv0, uv2, uv3]
	var cols := [cor_base, cor_base, cor_topo, cor_base, cor_topo, cor_topo]
	for idx in range(6):
		st.set_normal(normal)
		st.set_color(cols[idx])
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])
