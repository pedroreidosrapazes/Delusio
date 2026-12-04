extends SceneTree

## Teste Automatizado Headless — Plantação de Trigo (Terra Arada Retrô + Meta 92%):
## 1. Valida total de 80 pés (8x10), porcentagem_para_concluir = 0.92 e meta = 74
## 2. Valida textura procedural 256x256, material fosco NEAREST, UV (5, 4, 1), y = 0.02 e normais +Y no canteiro
## 3. Garante que cortar 20+ pés não conclui antes da hora
## 4. Garante que atingir 74/80 conclui, limpa os 6 talos restantes (basis.y == ZERO) e atualiza progresso

var _falhas: Array[String] = []


func _initialize() -> void:
	call_deferred("_executar")


func _verificar(condicao: bool, mensagem: String) -> void:
	if not condicao:
		_falhas.append(mensagem)
		push_error("FALHA: " + mensagem)


func _executar() -> void:
	print("=== INICIANDO TESTE: LAVOURA (TERRA ARADA + META 92%) ===\n")

	var cena := load("res://scenes/levels/world.tscn") as PackedScene
	_verificar(cena != null, "Não foi possível carregar res://scenes/levels/world.tscn.")
	if cena == null:
		quit(1)
		return

	var mundo := cena.instantiate() as Node3D
	root.add_child(mundo)
	current_scene = mundo
	await process_frame
	await physics_frame

	var gerente := mundo.get_node_or_null("GameManager") as GameManager
	var plantacao := mundo.find_child("PlantacaoCortavel", true, false) as PlantacaoCortavel
	_verificar(gerente != null and plantacao != null, "GameManager e PlantacaoCortavel devem existir em world.tscn.")

	if _falhas.is_empty():
		_teste_solo_e_meta(plantacao)
		_teste_corte_e_autolimpeza(gerente, plantacao)

	mundo.queue_free()
	await process_frame

	if _falhas.is_empty():
		print("\nOK: Todos os testes da lavoura passaram!")
		quit(0)
	else:
		push_error("\nERRO: %d falhas encontradas no teste da lavoura:" % _falhas.size())
		for f in _falhas:
			push_error(" - " + f)
		quit(1)


func _teste_solo_e_meta(plantacao: PlantacaoCortavel) -> void:
	print("--- [1] Validação da Terra Arada e Meta Real ---")
	_verificar(plantacao.linhas == 8 and plantacao.colunas == 10, "PlantacaoCortavel deve ter 8x10 = 80 pés.")
	_verificar(plantacao.multimesh != null and plantacao.multimesh.instance_count == 80, "MultiMesh deve possuir 80 instâncias.")
	_verificar(is_equal_approx(plantacao.porcentagem_para_concluir, 0.92), "porcentagem_para_concluir padrão deve ser 0.92.")
	_verificar(plantacao.obter_meta_corte() == 74 and plantacao.tufos_para_concluir == 74, "Meta de corte para 80 pés deve ser 74.")

	var canteiro := plantacao.get_node_or_null("CanteiroTerraArada") as MeshInstance3D
	_verificar(canteiro != null and canteiro.visible, "CanteiroTerraArada deve existir e estar visível.")
	if canteiro == null:
		return

	_verificar(is_equal_approx(canteiro.position.y, 0.02), "CanteiroTerraArada deve ficar em y = 0.02 local (atual: %.3f)." % canteiro.position.y)
	_verificar(canteiro.mesh is ArrayMesh, "CanteiroTerraArada deve usar ArrayMesh chanfrado.")

	var arrays := canteiro.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	_verificar(not normals.is_empty() and normals[0].y > 0.5, "Normais do canteiro devem apontar para cima (+Y, atual: %s)." % str(normals[0] if not normals.is_empty() else Vector3.ZERO))

	# Garante que os cantos externos foram arredondados para dentro (sem quinas quadradas)
	var max_diag := 0.0
	for v in verts:
		var d := Vector2(v.x, v.z).length()
		if d > max_diag:
			max_diag = d
	var canto_quadrado_teorico := Vector2((float(plantacao.colunas) * plantacao.espacamento.x + 0.6) * 0.5 + 0.42, (float(plantacao.linhas) * plantacao.espacamento.y + 0.6) * 0.5 + 0.42).length()
	_verificar(max_diag < canto_quadrado_teorico * 0.90, "Cantos do canteiro devem estar arredondados (diag=%.2f vs quadrado=%.2f)." % [max_diag, canto_quadrado_teorico])

	var mat := canteiro.mesh.surface_get_material(0) as StandardMaterial3D
	_verificar(mat != null, "CanteiroTerraArada deve possuir StandardMaterial3D.")
	if mat == null:
		return

	_verificar(mat.albedo_texture != null and mat.albedo_texture.get_width() == 256 and mat.albedo_texture.get_height() == 256,
		"Material da terra deve possuir textura procedural 256x256.")
	_verificar(mat.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST, "Textura da terra deve usar TEXTURE_FILTER_NEAREST.")
	_verificar(is_equal_approx(mat.roughness, 1.0) and mat.specular_mode == BaseMaterial3D.SPECULAR_DISABLED,
		"Material da terra deve ser 100% fosco (roughness=1.0, SPECULAR_DISABLED).")
	_verificar(mat.uv1_scale.is_equal_approx(Vector3(5.0, 4.0, 1.0)),
		"uv1_scale deve ser Vector3(colunas*0.5, linhas*0.5, 1.0) = (5, 4, 1).")


func _teste_corte_e_autolimpeza(gerente: GameManager, plantacao: PlantacaoCortavel) -> void:
	print("--- [2] Validação de Corte, Progresso e Auto-Limpeza ---")
	if gerente.intro_dia1 != null:
		gerente.intro_dia1.encerrar_se_ativa()
	gerente.ativar_sequencia_tarefas_dia()
	gerente.concluir_tarefa("pegar_foice")
	_verificar(gerente.obter_id_tarefa_atual() == "rocar_mato", "Tarefa ativa deve ser 'rocar_mato'.")

	var status_msgs: Array[String] = []
	gerente.status_temporario.connect(func(msg: String): status_msgs.append(msg))

	# Corta ~25 tufos (acima dos antigos 20, mas longe de 74) -> não pode concluir
	var idx := 0
	while plantacao.tufos_cortados < 25 and idx < plantacao._posicoes_locais.size():
		if not plantacao._cortados[idx]:
			var pos_m := plantacao.global_transform * plantacao._posicoes_locais[idx]
			plantacao.cortar_na_area(pos_m, 1.2)
		idx += 1

	_verificar(plantacao.tufos_cortados >= 20 and plantacao.tufos_cortados < 74, "Deve haver entre 20 e 73 pés cortados no teste parcial (atual: %d)." % plantacao.tufos_cortados)
	_verificar(not plantacao.concluida, "Tarefa NÃO deve concluir antes de atingir 92% (74/80).")
	_verificar(not status_msgs.is_empty() and status_msgs[-1].contains("/ 74"), "Status temporário deve exibir progresso real 'Cortados: X / 74'.")

	# Continua até concluir (atingir 74)
	while not plantacao.concluida:
		var achou := false
		for i in range(plantacao._posicoes_locais.size()):
			if not plantacao._cortados[i]:
				var pos_t := plantacao.global_transform * plantacao._posicoes_locais[i]
				plantacao.cortar_na_area(pos_t, 1.8)
				achou = true
				break
		if not achou:
			break

	_verificar(plantacao.concluida, "Plantação deve concluir ao atingir 92%.")
	_verificar(gerente.obter_id_tarefa_atual() == "pegar_machado", "Após concluir lavoura, deve avançar para 'pegar_machado'.")

	var restantes_em_pe := 0
	for i in range(plantacao._transforms_iniciais.size()):
		var inst_t := plantacao._transforms_atuais[i]
		if not plantacao._cortados[i] or inst_t.basis.y.length() > 0.001:
			restantes_em_pe += 1
	_verificar(restantes_em_pe == 0, "Auto-limpeza final deve zerar a escala Y de todos os 80 talos (restantes: %d)." % restantes_em_pe)
