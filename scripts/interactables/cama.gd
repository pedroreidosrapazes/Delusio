class_name Cama
extends Interactable

## Objeto interativo de dormir para avançar o dia.

func _init() -> void:
	exigir_lanterna_a_noite = false

func _ready() -> void:
	prompt_interacao = "Dormir"

func _executar_interacao(_jogador: Node3D) -> void:
	var manager: Node = GameManager.instance
	if manager == null and get_tree() != null and get_tree().current_scene != null:
		manager = get_tree().current_scene.get_node_or_null("GameManager")
	if manager == null or not manager.has_method("tentar_dormir"):
		return

	# A verificação de frio/lareira (lareira_acesa == false ao anoitecer) é tratada em GameManager.tentar_dormir().
	manager.tentar_dormir()
