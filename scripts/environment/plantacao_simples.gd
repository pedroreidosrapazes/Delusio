@tool
class_name PlantacaoSimples
extends MultiMeshInstance3D

## Gerador leve de vegetação/plantação em X-planes para estética retrô PS1/PS2 (Dread Fields).

@export var textura_planta: Texture2D:
	set(valor):
		textura_planta = valor
		_atualizar_textura_material()

@export var quantidade: int = 800
@export var area_tamanho: Vector2 = Vector2(20.0, 20.0)
@export var altura_min_max: Vector2 = Vector2(0.8, 1.6)

@export var gerar_agora: bool = false:
	set(valor):
		if valor:
			gerar()
		gerar_agora = false

var _material: StandardMaterial3D


func _ready() -> void:
	if multimesh == null or multimesh.instance_count == 0:
		gerar()


func gerar() -> void:
	var malha := _criar_malha_cruzada()
	_material = _criar_material_retro()
	malha.surface_set_material(0, _material)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = malha
	mm.instance_count = maxi(0, quantidade)

	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var meia_x := area_tamanho.x * 0.5
	var meia_z := area_tamanho.y * 0.5
	var alt_min := minf(altura_min_max.x, altura_min_max.y)
	var alt_max := maxf(altura_min_max.x, altura_min_max.y)

	for i in range(mm.instance_count):
		var pos := Vector3(rng.randf_range(-meia_x, meia_x), 0.0, rng.randf_range(-meia_z, meia_z))
		var rot_y := rng.randf_range(0.0, TAU)
		var alt := rng.randf_range(alt_min, alt_max)
		var larg := alt * rng.randf_range(0.85, 1.15)

		var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(larg, alt, larg))
		mm.set_instance_transform(i, Transform3D(basis, pos))

	multimesh = mm


func _criar_malha_cruzada() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Plano 1 (eixo X) e Plano 2 (eixo Z), formando um "X" (4 triângulos)
	_adicionar_quad(st, Vector3(-0.5, 0.0, 0.0), Vector3(0.5, 0.0, 0.0))
	_adicionar_quad(st, Vector3(0.0, 0.0, -0.5), Vector3(0.0, 0.0, 0.5))

	st.generate_normals()
	return st.commit()


func _adicionar_quad(st: SurfaceTool, p0: Vector3, p1: Vector3) -> void:
	var p2 := p1 + Vector3.UP
	var p3 := p0 + Vector3.UP

	# Triângulo 1
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p1)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)

	# Triângulo 2
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p3)


func _criar_material_retro() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.albedo_texture = textura_planta
	return mat


func _atualizar_textura_material() -> void:
	if _material != null:
		_material.albedo_texture = textura_planta
	elif multimesh != null and multimesh.mesh != null and multimesh.mesh.get_surface_count() > 0:
		var mat := multimesh.mesh.surface_get_material(0) as StandardMaterial3D
		if mat != null:
			mat.albedo_texture = textura_planta
