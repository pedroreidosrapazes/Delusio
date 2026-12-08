class_name GerenciadorMedicamentos
extends Node

## Gerenciador enxuto do catálogo de medicamentos (3 famílias, 6 pílulas)
## e do sistema de Tolerância Química entre dias.

signal escolha_aplicada(opcao: int, resultado: Dictionary)

const FAMILIAS: Dictionary = {
	&"estimulante": {
		"id": &"estimulante",
		"nome": "Estimulante",
		"pilulas": [&"med_1_pilula", &"med_1_oval"]
	},
	&"sedativo": {
		"id": &"sedativo",
		"nome": "Sedativo",
		"pilulas": [&"med_2_pilula", &"med_2_oval"]
	},
	&"estabilizador": {
		"id": &"estabilizador",
		"nome": "Estabilizador",
		"pilulas": [&"med_3_oval", &"med_3_pilula"]
	}
}

const CATALOGO: Dictionary = {
	&"med_1_pilula": {
		"id": &"med_1_pilula",
		"nome": "Cápsula Estimulante",
		"familia": &"estimulante",
		"modelo": "res://assets/medicamentos_e_placa/MEDICAMENTO 1 - PÍLULA.blend",
		"buff": "Movimento mais rápido +",
		"debuff": "Passos mais barulhentos -",
		"massa": 0.60,
		"atrito": 0.30,
		"mods_buff": {"mult_vel_movimento": 0.18},
		"mods_debuff": {"ruido_movimento": 0.35}
	},
	&"med_1_oval": {
		"id": &"med_1_oval",
		"nome": "Comprimido de Foco",
		"familia": &"estimulante",
		"modelo": "res://assets/medicamentos_e_placa/MEDICAMENTO 1 - OVAL.blend",
		"buff": "Campo de visão mais amplo +",
		"debuff": "Criaturas mais agressivas -",
		"massa": 1.0,
		"atrito": 0.45,
		"mods_buff": {"offset_fov": 10.0},
		"mods_debuff": {"agressividade_silhueta": 0.20}
	},
	&"med_2_pilula": {
		"id": &"med_2_pilula",
		"nome": "Cápsula Noturna",
		"familia": &"sedativo",
		"modelo": "res://assets/medicamentos_e_placa/MEDICAMENTO 2 - PÍLULA.blend",
		"buff": "Mais tempo nas tarefas +",
		"debuff": "Noite mais escura -",
		"massa": 0.65,
		"atrito": 0.32,
		"mods_buff": {"bonus_tempo_tarefa": 1.5},
		"mods_debuff": {"escuridao_noite": 0.45}
	},
	&"med_2_oval": {
		"id": &"med_2_oval",
		"nome": "Comprimido Calmante",
		"familia": &"sedativo",
		"modelo": "res://assets/medicamentos_e_placa/MEDICAMENTO 2 - OVAL.blend",
		"buff": "Passos mais silenciosos +",
		"debuff": "Visão em túnel -",
		"massa": 1.25,
		"atrito": 0.50,
		"mods_buff": {"ruido_movimento": -0.35},
		"mods_debuff": {"offset_fov": -10.0}
	},
	&"med_3_oval": {
		"id": &"med_3_oval",
		"nome": "Drágea de Claridade",
		"familia": &"estabilizador",
		"modelo": "res://assets/medicamentos_e_placa/MEDICAMENTO 3 - OVAL.blend",
		"buff": "Lanterna mais forte +",
		"debuff": "Menos tempo nas tarefas -",
		"massa": 1.35,
		"atrito": 0.55,
		"mods_buff": {"mult_alcance_lanterna": 0.25},
		"mods_debuff": {"bonus_tempo_tarefa": -1.0}
	},
	&"med_3_pilula": {
		"id": &"med_3_pilula",
		"nome": "Cápsula Estabilizadora",
		"familia": &"estabilizador",
		"modelo": "res://assets/medicamentos_e_placa/MEDICAMENTO 3 - PÍLULA.blend",
		"buff": "Criaturas menos agressivas +",
		"debuff": "Visão turva -",
		"massa": 0.70,
		"atrito": 0.35,
		"mods_buff": {"agressividade_silhueta": -0.25},
		"mods_debuff": {"distorcao_visual": 0.40}
	}
}

var pilulas_consumidas_hoje: Array[StringName] = []
var modificadores_atuais: Dictionary = {}
var vidros_sorteados_atuais: Dictionary = {}

## Estado de Tolerância Química persistido entre dias da mesma partida
var ultima_familia_consumida: StringName = &""
var repeticoes_consecutivas_familia: int = 0
var familia_ativa_hoje: StringName = &""
var tolerancia_ativa_hoje: int = 0


func obter_catalogo() -> Dictionary:
	return CATALOGO.duplicate(true)


func obter_familias() -> Dictionary:
	return FAMILIAS.duplicate(true)


func obter_loot_table_padrao() -> Array[StringName]:
	var lista: Array[StringName] = []
	for id in CATALOGO:
		lista.append(id)
	return lista


func obter_familia_pilula(id: StringName) -> StringName:
	if CATALOGO.has(id):
		return StringName(CATALOGO[id].get("familia", &""))
	return &""


func obter_nome_familia(familia_id: StringName) -> String:
	if FAMILIAS.has(familia_id):
		return String(FAMILIAS[familia_id].get("nome", String(familia_id)))
	return String(familia_id)


func obter_nivel_tolerancia_se_escolher(familia_id: StringName) -> int:
	if familia_id == &"" or ultima_familia_consumida == &"":
		return 0
	if familia_id != ultima_familia_consumida:
		return 0
	return mini(repeticoes_consecutivas_familia + 1, 2)


func obter_resumo_dose_atual() -> String:
	if familia_ativa_hoje == &"":
		return "Nenhuma"
	var nome_fam := obter_nome_familia(familia_ativa_hoje)
	if tolerancia_ativa_hoje >= 2:
		return "%s (Tolerância Máxima)" % nome_fam
	if tolerancia_ativa_hoje == 1:
		return "%s (Tolerância)" % nome_fam
	return "%s (Normal)" % nome_fam


func sortear_vidros_manha() -> Dictionary:
	var todas_familias: Array[StringName] = []
	for f_id in FAMILIAS:
		todas_familias.append(f_id)

	var fam_esq: StringName = &""
	var fam_dir: StringName = &""

	if ultima_familia_consumida != &"" and FAMILIAS.has(ultima_familia_consumida):
		var outras: Array[StringName] = []
		for f_id in todas_familias:
			if f_id != ultima_familia_consumida:
				outras.append(f_id)
		var outra_fam := outras[randi() % outras.size()]
		if randi() % 2 == 0:
			fam_esq = ultima_familia_consumida
			fam_dir = outra_fam
		else:
			fam_esq = outra_fam
			fam_dir = ultima_familia_consumida
	else:
		todas_familias.shuffle()
		fam_esq = todas_familias[0]
		fam_dir = todas_familias[1]

	var pilulas_esq: Array[StringName] = []
	for p_id in FAMILIAS[fam_esq].get("pilulas", []):
		pilulas_esq.append(StringName(p_id))

	var pilulas_dir: Array[StringName] = []
	for p_id in FAMILIAS[fam_dir].get("pilulas", []):
		pilulas_dir.append(StringName(p_id))

	vidros_sorteados_atuais = {
		"esquerda": pilulas_esq,
		"direita": pilulas_dir,
		"familia_esquerda": fam_esq,
		"familia_direita": fam_dir
	}
	return vidros_sorteados_atuais.duplicate(true)


func obter_modificador(nome_mod: String, valor_padrao: float = 0.0) -> float:
	return float(modificadores_atuais.get(nome_mod, valor_padrao))


func limpar_efeitos_diarios() -> void:
	pilulas_consumidas_hoje.clear()
	modificadores_atuais.clear()
	familia_ativa_hoje = &""
	tolerancia_ativa_hoje = 0


func resetar_historico_tolerancia() -> void:
	ultima_familia_consumida = &""
	repeticoes_consecutivas_familia = 0
	limpar_efeitos_diarios()


func _inferir_familia_lista(lista: Array) -> StringName:
	for item in lista:
		var fam := obter_familia_pilula(StringName(item))
		if fam != &"":
			return fam
	return &""


func aplicar_escolha(opcao: int, vidros_sorteados: Dictionary = {}) -> Dictionary:
	# Apenas 0 (Esquerda) ou 1 (Direita)
	var escolha_valida: int = 1 if opcao == 1 else 0

	if not vidros_sorteados.is_empty():
		vidros_sorteados_atuais = vidros_sorteados.duplicate(true)
	elif vidros_sorteados_atuais.is_empty():
		sortear_vidros_manha()

	var lado_chave := "direita" if escolha_valida == 1 else "esquerda"
	var familia_chave := "familia_direita" if escolha_valida == 1 else "familia_esquerda"

	var pilulas_escolhidas: Array[StringName] = []
	for p in vidros_sorteados_atuais.get(lado_chave, []):
		pilulas_escolhidas.append(StringName(p))

	var familia_escolhida: StringName = StringName(vidros_sorteados_atuais.get(familia_chave, &""))
	if familia_escolhida == &"":
		familia_escolhida = _inferir_familia_lista(pilulas_escolhidas)

	if familia_escolhida != &"" and familia_escolhida == ultima_familia_consumida:
		repeticoes_consecutivas_familia += 1
	else:
		repeticoes_consecutivas_familia = 0

	ultima_familia_consumida = familia_escolhida
	limpar_efeitos_diarios()

	familia_ativa_hoje = familia_escolhida
	tolerancia_ativa_hoje = mini(repeticoes_consecutivas_familia, 2)
	pilulas_consumidas_hoje = pilulas_escolhidas.duplicate()

	var fator_buff: float = 1.0
	var fator_debuff: float = 1.0
	if tolerancia_ativa_hoje == 1:
		fator_buff = 0.5
		fator_debuff = 1.5
	elif tolerancia_ativa_hoje >= 2:
		fator_buff = 0.0
		fator_debuff = 2.0

	for p_id in pilulas_consumidas_hoje:
		if not CATALOGO.has(p_id):
			continue
		var dados: Dictionary = CATALOGO[p_id]
		var mods_b: Dictionary = dados.get("mods_buff", {})
		for m_key in mods_b:
			modificadores_atuais[m_key] = float(modificadores_atuais.get(m_key, 0.0)) + float(mods_b[m_key]) * fator_buff
		var mods_d: Dictionary = dados.get("mods_debuff", {})
		for m_key in mods_d:
			modificadores_atuais[m_key] = float(modificadores_atuais.get(m_key, 0.0)) + float(mods_d[m_key]) * fator_debuff

	var resultado := {
		"opcao": escolha_valida,
		"familia": familia_ativa_hoje,
		"tolerancia": tolerancia_ativa_hoje,
		"fator_buff": fator_buff,
		"fator_debuff": fator_debuff,
		"pilulas": pilulas_consumidas_hoje.duplicate(),
		"modificadores": modificadores_atuais.duplicate()
	}

	escolha_aplicada.emit(escolha_valida, resultado)
	return resultado
