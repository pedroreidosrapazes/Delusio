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
	if manager == null:
		return

	if "evento_madrugada_dia2_ativo" in manager and bool(manager.get("evento_madrugada_dia2_ativo")):
		var ctrl_m2: Node = manager.get("controlador_madrugada_dia2") as Node
		if ctrl_m2 == null and get_tree() != null:
			ctrl_m2 = get_tree().get_first_node_in_group("controlador_madrugada_dia2")
		if ctrl_m2 != null and ctrl_m2.has_method("tentar_dormir_pela_cama"):
			ctrl_m2.tentar_dormir_pela_cama()
			return
		if manager.has_method("mostrar_pensamento"):
			manager.mostrar_pensamento("Não dá para voltar a dormir agora... preciso ver o que aconteceu lá fora!", 3.2)
		return

	if not manager.has_method("tentar_dormir"):
		return

	# A verificação de frio/lareira (lareira_acesa == false ao anoitecer) é tratada em GameManager.tentar_dormir().
	manager.tentar_dormir()
