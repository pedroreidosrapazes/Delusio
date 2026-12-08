extends Node3D

## Gera colisores estáticos em runtime para todos os segmentos de cerca (`Cube_*`)
## dentro de `Cenario_ideia (1)`, preservando posição, rotação e escala de cada trecho.

@export var caminho_cenario: NodePath = NodePath("../Cenario_ideia (1)")


func _ready() -> void:
	var cenario := get_node_or_null(caminho_cenario)
	if cenario == null:
		return

	for filho in cenario.get_children():
		if not (filho is MeshInstance3D):
			continue
		var mi := filho as MeshInstance3D
		if not mi.name.begins_with("Cube_") or mi.mesh == null:
			continue
		if _ja_possui_static_body(mi):
			continue

		var aabb: AABB = mi.mesh.get_aabb()
		var corpo := StaticBody3D.new()
		corpo.name = "ColisaoCerca"
		corpo.collision_layer = 1
		corpo.collision_mask = 1

		var shape_node := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = aabb.size
		shape_node.shape = box
		shape_node.position = aabb.get_center()

		corpo.add_child(shape_node)
		mi.add_child(corpo)


func _ja_possui_static_body(no: Node) -> bool:
	for filho in no.get_children():
		if filho is StaticBody3D:
			return true
	return false
