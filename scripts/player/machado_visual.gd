class_name MachadoVisual
extends Node3D

## Visual opcional do machado na câmera do jogador com animação de golpe via Tween.

var _rot_base: Vector3 = Vector3(-0.15, 0.2, 0.08)
var _tween_golpe: Tween


func _ready() -> void:
	_rot_base = rotation
	_garantir_malha_provisoria()


func animar_golpe() -> void:
	visible = true
	if _tween_golpe != null and _tween_golpe.is_valid():
		_tween_golpe.kill()
	rotation = _rot_base
	_tween_golpe = create_tween()
	# Levanta o machado e desce rápido para o golpe
	_tween_golpe.tween_property(self, "rotation", _rot_base + Vector3(0.55, 0.0, 0.12), 0.12)
	_tween_golpe.tween_property(self, "rotation", _rot_base + Vector3(-0.95, 0.0, -0.15), 0.13)
	_tween_golpe.tween_property(self, "rotation", _rot_base, 0.18)


func _garantir_malha_provisoria() -> void:
	if get_child_count() > 0:
		return

	# Cabo de madeira
	var cabo := MeshInstance3D.new()
	var cabo_mesh := BoxMesh.new()
	cabo_mesh.size = Vector3(0.04, 0.58, 0.045)
	var mat_cabo := StandardMaterial3D.new()
	mat_cabo.albedo_color = Color(0.45, 0.3, 0.18)
	mat_cabo.roughness = 0.9
	cabo_mesh.material = mat_cabo
	cabo.mesh = cabo_mesh
	cabo.position = Vector3(0.0, 0.22, 0.0)
	add_child(cabo)

	# Lâmina do machado
	var lamina := MeshInstance3D.new()
	var lamina_mesh := BoxMesh.new()
	lamina_mesh.size = Vector3(0.03, 0.14, 0.18)
	var mat_lamina := StandardMaterial3D.new()
	mat_lamina.albedo_color = Color(0.75, 0.78, 0.82)
	mat_lamina.metallic = 0.35
	mat_lamina.roughness = 0.5
	lamina_mesh.material = mat_lamina
	lamina.mesh = lamina_mesh
	lamina.position = Vector3(0.0, 0.46, -0.07)
	add_child(lamina)
