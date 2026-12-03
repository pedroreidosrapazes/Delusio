class_name RaioLocalizador
extends Node3D

## Feixe de luz / raio localizador retrô low-poly (PS1/PS2) para destacar o objetivo ativo.
## Gera geometria (cilindro 8 lados sem tampas + marcador losango/anel na base) e shader aditivo em código.

@export_category("Geometria Low-Poly")
@export_range(6, 12, 1) var lados_cilindro: int = 8
@export_range(0.05, 0.5, 0.01) var raio_feixe: float = 0.14
@export_range(5.0, 40.0, 0.5) var altura_feixe: float = 22.0
@export var mostrar_marcador_base: bool = true
@export_range(0.1, 2.0, 0.05) var altura_marcador_base: float = 0.42

@export_category("Estética Retrô PS1/PS2")
@export var cor_feixe: Color = Color(1.0, 0.9098, 0.6196, 0.30) # #FFE89E translúcido
@export_range(0.5, 5.0, 0.1) var expoente_gradiente: float = 1.65
@export_range(0.1, 6.0, 0.1) var velocidade_rotacao: float = 0.85
@export_range(0.5, 8.0, 0.1) var velocidade_pulso: float = 2.4
@export_range(0.0, 0.5, 0.01) var amplitude_pulso: float = 0.18

var _malha_feixe: MeshInstance3D = null
var _marcador_base: MeshInstance3D = null
var _anel_base: MeshInstance3D = null
var _material_feixe: ShaderMaterial = null
var _material_marcador: ShaderMaterial = null
var _alvo_atual: Node3D = null
var _offset_alvo: Vector3 = Vector3.ZERO
var _tempo_acumulado: float = 0.0
var _construido: bool = false


func _ready() -> void:
	add_to_group("raio_localizador")
	_construir_componentes()
	visible = false
	set_process(false)


func _construir_componentes() -> void:
	if _construido:
		return
	_construido = true

	_material_feixe = _criar_shader_material_feixe()
	_material_marcador = _criar_shader_material_marcador()

	var cilindro := CylinderMesh.new()
	cilindro.radial_segments = clampi(lados_cilindro, 6, 12)
	cilindro.rings = 1
	cilindro.top_radius = raio_feixe
	cilindro.bottom_radius = raio_feixe
	cilindro.height = altura_feixe
	cilindro.cap_top = false
	cilindro.cap_bottom = false

	_malha_feixe = MeshInstance3D.new()
	_malha_feixe.name = "FeixeCilindro"
	_malha_feixe.mesh = cilindro
	_malha_feixe.material_override = _material_feixe
	_malha_feixe.position = Vector3(0.0, altura_feixe * 0.5, 0.0)
	_malha_feixe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_malha_feixe.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_malha_feixe)

	if mostrar_marcador_base:
		_marcador_base = MeshInstance3D.new()
		_marcador_base.name = "MarcadorLosango"
		_marcador_base.mesh = _criar_malha_losango_low_poly(0.18, 0.30)
		_marcador_base.material_override = _material_marcador
		_marcador_base.position = Vector3(0.0, altura_marcador_base, 0.0)
		_marcador_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_marcador_base.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(_marcador_base)

		_anel_base = MeshInstance3D.new()
		_anel_base.name = "AnelBaseLowPoly"
		_anel_base.mesh = _criar_malha_anel_low_poly(0.28, 0.34, clampi(lados_cilindro, 6, 12))
		_anel_base.material_override = _material_marcador
		_anel_base.position = Vector3(0.0, 0.05, 0.0)
		_anel_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_anel_base.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(_anel_base)


func _criar_shader_material_feixe() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 cor_feixe : source_color = vec4(1.0, 0.91, 0.62, 0.30);
uniform float altura_feixe = 22.0;
uniform float expoente_gradiente = 1.65;
uniform float velocidade_pulso = 2.4;
uniform float amplitude_pulso = 0.18;

varying float v_altura_norm;

void vertex() {
	v_altura_norm = clamp((VERTEX.y + altura_feixe * 0.5) / max(0.001, altura_feixe), 0.0, 1.0);
}

void fragment() {
	float grad = pow(clamp(1.0 - v_altura_norm, 0.0, 1.0), expoente_gradiente);
	// Leve quantização de pulso estilo PS1/PS2
	float pulso_raw = sin(TIME * velocidade_pulso);
	float pulso = (1.0 - amplitude_pulso) + amplitude_pulso * (0.5 + 0.5 * pulso_raw);
	// Sutil cintilação vertical por faceta sem perder suavidade no topo
	float faixa_retro = 0.92 + 0.08 * sin(UV.x * 25.1327 + TIME * 1.4);
	ALBEDO = cor_feixe.rgb;
	ALPHA = clamp(cor_feixe.a * grad * pulso * faixa_retro, 0.0, 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("cor_feixe", cor_feixe)
	mat.set_shader_parameter("altura_feixe", altura_feixe)
	mat.set_shader_parameter("expoente_gradiente", expoente_gradiente)
	mat.set_shader_parameter("velocidade_pulso", velocidade_pulso)
	mat.set_shader_parameter("amplitude_pulso", amplitude_pulso)
	return mat


func _criar_shader_material_marcador() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 cor_marcador : source_color = vec4(1.0, 0.91, 0.62, 0.42);
uniform float velocidade_pulso = 2.4;

void fragment() {
	float pulso = 0.80 + 0.20 * sin(TIME * velocidade_pulso);
	ALBEDO = cor_marcador.rgb;
	ALPHA = clamp(cor_marcador.a * pulso, 0.0, 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var cor_m := Color(cor_feixe.r, cor_feixe.g, cor_feixe.b, clampf(cor_feixe.a * 1.4, 0.15, 0.55))
	mat.set_shader_parameter("cor_marcador", cor_m)
	mat.set_shader_parameter("velocidade_pulso", velocidade_pulso)
	return mat


func _criar_malha_losango_low_poly(raio: float, meia_altura: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var topo := Vector3(0.0, meia_altura, 0.0)
	var base := Vector3(0.0, -meia_altura, 0.0)
	var anel: Array[Vector3] = [
		Vector3(raio, 0.0, 0.0),
		Vector3(0.0, 0.0, raio),
		Vector3(-raio, 0.0, 0.0),
		Vector3(0.0, 0.0, -raio)
	]

	for i in range(4):
		var nxt := (i + 1) % 4
		st.add_vertex(topo)
		st.add_vertex(anel[nxt])
		st.add_vertex(anel[i])

		st.add_vertex(base)
		st.add_vertex(anel[i])
		st.add_vertex(anel[nxt])

	st.generate_normals()
	return st.commit()


func _criar_malha_anel_low_poly(raio_int: float, raio_ext: float, lados: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(lados):
		var a0 := (float(i) / float(lados)) * TAU
		var a1 := (float(i + 1) / float(lados)) * TAU
		var p0_i := Vector3(cos(a0) * raio_int, 0.0, sin(a0) * raio_int)
		var p0_e := Vector3(cos(a0) * raio_ext, 0.0, sin(a0) * raio_ext)
		var p1_e := Vector3(cos(a1) * raio_ext, 0.0, sin(a1) * raio_ext)
		var p1_i := Vector3(cos(a1) * raio_int, 0.0, sin(a1) * raio_int)

		st.add_vertex(p0_i)
		st.add_vertex(p0_e)
		st.add_vertex(p1_e)

		st.add_vertex(p0_i)
		st.add_vertex(p1_e)
		st.add_vertex(p1_i)

	st.generate_normals()
	return st.commit()


func ativar_em_alvo(alvo: Node3D, offset: Vector3 = Vector3.ZERO) -> void:
	_construir_componentes()
	if alvo == null or not is_instance_valid(alvo):
		desativar()
		return
	_alvo_atual = alvo
	_offset_alvo = offset
	if alvo.is_inside_tree() and is_inside_tree():
		global_position = alvo.global_position + _offset_alvo
	else:
		position = alvo.position + _offset_alvo
	visible = true
	set_process(true)


func ativar_em_posicao(pos: Vector3) -> void:
	_construir_componentes()
	_alvo_atual = null
	_offset_alvo = Vector3.ZERO
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	visible = true
	set_process(true)


func desativar() -> void:
	_alvo_atual = null
	_offset_alvo = Vector3.ZERO
	visible = false
	set_process(false)


func esta_ativo() -> bool:
	return visible


func obter_alvo_atual() -> Node3D:
	if _alvo_atual != null and is_instance_valid(_alvo_atual):
		return _alvo_atual
	return null


func _process(delta: float) -> void:
	if not visible:
		return

	_tempo_acumulado += delta

	if _alvo_atual != null:
		if not is_instance_valid(_alvo_atual):
			desativar()
			return
		if _alvo_atual.is_inside_tree() and is_inside_tree():
			global_position = _alvo_atual.global_position + _offset_alvo

	if _malha_feixe != null:
		_malha_feixe.rotate_y(velocidade_rotacao * delta)
	if _marcador_base != null:
		_marcador_base.rotate_y(-velocidade_rotacao * 1.8 * delta)
		_marcador_base.position.y = altura_marcador_base + sin(_tempo_acumulado * velocidade_pulso) * 0.08
	if _anel_base != null:
		_anel_base.rotate_y(velocidade_rotacao * 1.2 * delta)
