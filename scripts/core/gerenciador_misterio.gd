class_name GerenciadorMisterio
extends Node

## Gerenciador do ciclo calmo de mistério, anomalias da fazenda e lucidez diária.
## Conecta pílulas (percepção), janela de vigília, rádio, rastros físicos e caderno de campo.

signal anomalia_registrada(anomalia: Dictionary)
signal pista_descoberta(pista_id: StringName, titulo: String, descricao: String, total_descobertas: int)
signal misterio_atualizado()

const CATALOGO_ANOMALIAS: Array = [
	{
		"id": &"anomalia_cerca_fio",
		"titulo": "Fio amarrado na cerca",
		"setor": "cerca oeste",
		"ancora": "CercaQuebrada",
		"offset": Vector3(1.1, 0.0, 0.4),
		"descricao": "Um pedaço de barbante vermelho foi amarrado na madeira — igual à velha sinalização do setor norte.",
		"pensamento": "Alguém marcou esta cerca há pouco tempo. A madeira ainda cheira a sereno."
	},
	{
		"id": &"anomalia_caixa_eco",
		"titulo": "Marcas junto à caixa d'água",
		"setor": "caixa d'água",
		"ancora": "caixa_da_agua",
		"offset": Vector3(-1.4, 0.0, 0.9),
		"descricao": "A terra ao redor da base está remexida, como se alguém tivesse ficado parado olhando para a casa.",
		"pensamento": "Dá para ver a janela da sala perfeitamente daqui."
	},
	{
		"id": &"anomalia_lavoura_clareira",
		"titulo": "Trilha no milharal",
		"setor": "lavoura",
		"ancora": "PlantacaoCortavel",
		"offset": Vector3(0.0, 0.0, -2.5),
		"descricao": "Algumas hastes foram dobradas para o mesmo lado, formando uma passagem silenciosa rumo à borda do campo.",
		"pensamento": "Não foi o vento... As folhas foram afastadas com cuidado."
	},
	{
		"id": &"anomalia_paiol_lista",
		"titulo": "Riscos de giz no paiol",
		"setor": "paiol",
		"ancora": "paiol",
		"offset": Vector3(0.0, 0.0, -2.8),
		"descricao": "No batente do paiol há marcas de giz contando os dias — uma delas foi apagada às pressas.",
		"pensamento": "É a minha letra... mas eu não lembro de ter trazido giz até aqui."
	},
	{
		"id": &"anomalia_cepo_cinzas",
		"titulo": "Papel queimado no cepo",
		"setor": "cepo de lenha",
		"ancora": "CepoLenha",
		"offset": Vector3(1.2, 0.0, -0.8),
		"descricao": "Cinzas frias entre lascas de madeira. Só restou uma palavra legível: 'Vale'.",
		"pensamento": "Antes de fecharem a estrada, alguém tentou apagar os registros da fazenda."
	},
	{
		"id": &"anomalia_aboboras_sinal",
		"titulo": "Receptor antigo na horta",
		"setor": "plantação de abóboras",
		"ancora": "plantacao_aboboras",
		"offset": Vector3(1.6, 0.0, 0.0),
		"descricao": "Metade de um rádio portátil coberto de terra fofa. O dial está travado na frequência da casa.",
		"pensamento": "A transmissão da madrugada não vinha da cidade... estava aqui perto."
	}
]

const ANOMALIA_MADRUGADA: Dictionary = {
	"id": &"madrugada_pegadas",
	"titulo": "Pegadas na soleira",
	"setor": "varanda da casa",
	"ancora": "porta_entrada",
	"offset": Vector3(0.0, 0.0, 1.8),
	"descricao": "Marcas de barro úmido partem do lado de dentro da porta e seguem pelo pátio.",
	"pensamento": "Ninguém forçou a tranca... Essas pegadas têm o mesmo tamanho das minhas botas."
}

var lucidez_atual: float = 0.5
var anomalias_do_dia: Array[Dictionary] = []
var pistas_descobertas: Array[StringName] = []
var registros_caderno: Array[Dictionary] = []
var ultimo_dia_preparado: int = 0


func _exit_tree() -> void:
	limpar_anomalias_do_dia()


func obter_total_pistas_catalogo() -> int:
	return CATALOGO_ANOMALIAS.size() + 1


func atualizar_lucidez_por_medicamentos(gerenciador_med: GerenciadorMedicamentos) -> float:
	var base := 0.50
	if gerenciador_med != null:
		base += float(gerenciador_med.obter_modificador("alcance_visao_noite", 0.0)) * 0.40
		base += float(gerenciador_med.obter_modificador("resistencia_escuridao", 0.0)) * 0.45
		base += maxf(0.0, float(gerenciador_med.obter_modificador("bonus_tempo_tarefa", 0.0))) * 0.12
		if bool(gerenciador_med.modificadores_atuais.get("foco_quimico", false)):
			base += 0.15
		if bool(gerenciador_med.modificadores_atuais.get("tremor_abstinencia", false)):
			base -= 0.15
		base -= float(gerenciador_med.obter_modificador("instabilidade_esconderijo", 0.0)) * 0.35
		base -= float(gerenciador_med.obter_modificador("offset_tensao_noite", 0.0)) * 0.60
	lucidez_atual = clampf(base, 0.15, 1.0)
	_atualizar_brilho_anomalias()
	misterio_atualizado.emit()
	return lucidez_atual


func obter_rotulo_lucidez() -> String:
	if lucidez_atual >= 0.72:
		return "Lúcida"
	if lucidez_atual >= 0.42:
		return "Estável"
	return "Turva"


func limpar_anomalias_do_dia() -> void:
	for item in anomalias_do_dia:
		var nodo := item.get("node", null) as Node
		if nodo != null and is_instance_valid(nodo):
			nodo.queue_free()
	anomalias_do_dia.clear()


func preparar_ciclo_dia(dia: int) -> void:
	limpar_anomalias_do_dia()
	ultimo_dia_preparado = dia

	var candidatas: Array[Dictionary] = _selecionar_anomalias_para_dia(dia, 2)
	for spec in candidatas:
		_instanciar_anomalia(spec)

	misterio_atualizado.emit()


func preparar_anomalia_madrugada() -> void:
	for item in anomalias_do_dia:
		if item.get("id", &"") == ANOMALIA_MADRUGADA["id"]:
			return
	_instanciar_anomalia(ANOMALIA_MADRUGADA)
	misterio_atualizado.emit()


func _selecionar_anomalias_para_dia(dia: int, quantidade: int) -> Array[Dictionary]:
	var nao_descobertas: Array[Dictionary] = []
	var ja_descobertas: Array[Dictionary] = []
	var total := CATALOGO_ANOMALIAS.size()
	var inicio := posmod((dia - 1) * quantidade, total)

	for i in range(total):
		var spec: Dictionary = CATALOGO_ANOMALIAS[(inicio + i) % total]
		var id_spec: StringName = spec.get("id", &"")
		if pistas_descobertas.has(id_spec):
			ja_descobertas.append(spec)
		else:
			nao_descobertas.append(spec)

	var escolhidas: Array[Dictionary] = []
	for spec in nao_descobertas:
		if escolhidas.size() >= quantidade:
			break
		escolhidas.append(spec)
	for spec in ja_descobertas:
		if escolhidas.size() >= quantidade:
			break
		escolhidas.append(spec)
	return escolhidas


func _obter_raiz_mundo() -> Node:
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		return tree.current_scene
	if get_parent() != null and get_parent().get_parent() != null:
		return get_parent().get_parent()
	if tree != null:
		return tree.root
	return null


func _instanciar_anomalia(spec: Dictionary) -> void:
	var raiz := _obter_raiz_mundo()
	if raiz == null:
		return

	var pos := _resolver_posicao_ancora(str(spec.get("ancora", "")), spec.get("offset", Vector3.ZERO))
	var rastro := RastroInvestigativo.new()
	rastro.name = "Anomalia_%s" % String(spec.get("id", &"pista"))
	rastro.rastro_id = spec.get("id", &"pista")
	rastro.descricao_pista = str(spec.get("descricao", ""))
	rastro.prompt_interacao = "Examinar %s" % str(spec.get("titulo", "sinal"))
	rastro.exigir_lanterna_a_noite = false

	if raiz.is_node_ready():
		_anexar_rastro_em_cena(raiz, rastro, pos)
	else:
		call_deferred("_anexar_rastro_em_cena", raiz, rastro, pos)

	var entrada := {
		"id": spec.get("id", &""),
		"titulo": str(spec.get("titulo", "Sinal")),
		"setor": str(spec.get("setor", "pátio")),
		"descricao": str(spec.get("descricao", "")),
		"pensamento": str(spec.get("pensamento", "")),
		"avistada_janela": false,
		"investigada": false,
		"node": rastro
	}

	rastro.rastro_inspecionado.connect(_ao_rastro_inspecionado)
	anomalias_do_dia.append(entrada)
	_aplicar_brilho_rastro(rastro)
	anomalia_registrada.emit(entrada)


func _anexar_rastro_em_cena(raiz: Node, rastro: RastroInvestigativo, pos: Vector3) -> void:
	if not is_instance_valid(raiz) or not is_instance_valid(rastro):
		return
	if rastro.get_parent() == null:
		raiz.add_child(rastro)
	rastro.global_position = _ajustar_altura_chao(pos)
	_aplicar_brilho_rastro(rastro)


func _resolver_posicao_ancora(nome_ancora: String, offset: Vector3) -> Vector3:
	var tree := get_tree()
	var raiz := _obter_raiz_mundo()
	var base := Vector3(22.0, 0.6, 10.0)
	var achou := false

	if raiz != null:
		if nome_ancora == "porta_entrada" and tree != null:
			var portas := tree.get_nodes_in_group("portas")
			for p in portas:
				if p is Node3D and ("entrada" in p.name.to_lower() or (p.get_parent() != null and "entrada" in p.get_parent().name.to_lower())):
					base = (p as Node3D).global_position + (p as Node3D).global_transform.basis.z * 1.4
					achou = true
					break
		if not achou and not nome_ancora.is_empty():
			var alvo := raiz.find_child(nome_ancora, true, false) as Node3D
			if alvo != null:
				base = alvo.global_position
				achou = true
		if not achou and tree != null:
			var jogador := tree.get_first_node_in_group("player") as Node3D
			if jogador != null:
				base = jogador.global_position + Vector3(3.0, 0.0, 3.0)

	var pos_final := base + offset
	return _ajustar_altura_chao(pos_final)


func _ajustar_altura_chao(pos: Vector3) -> Vector3:
	var raiz := _obter_raiz_mundo()
	if raiz == null or not (raiz is Node3D):
		return pos
	var world_3d := (raiz as Node3D).get_world_3d()
	if world_3d == null:
		return pos
	var space := world_3d.direct_space_state
	if space == null:
		return pos

	var query := PhysicsRayQueryParameters3D.create(
		Vector3(pos.x, pos.y + 4.0, pos.z),
		Vector3(pos.x, pos.y - 6.0, pos.z)
	)
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var ponto := hit["position"] as Vector3
		return Vector3(pos.x, ponto.y + 0.05, pos.z)
	return pos


func _aplicar_brilho_rastro(rastro: RastroInvestigativo) -> void:
	if rastro == null or not is_instance_valid(rastro):
		return
	var luz := rastro.get_node_or_null("LuzReflexoRastro") as OmniLight3D
	if luz != null:
		luz.light_energy = lerpf(0.18, 0.65, lucidez_atual)
		luz.omni_range = lerpf(1.4, 2.6, lucidez_atual)


func _atualizar_brilho_anomalias() -> void:
	for item in anomalias_do_dia:
		if not bool(item.get("investigada", false)):
			var rastro := item.get("node", null) as RastroInvestigativo
			_aplicar_brilho_rastro(rastro)


func _ao_rastro_inspecionado(rastro_id: StringName, descricao: String) -> void:
	var titulo := String(rastro_id)
	var pensamento := ""

	for item in anomalias_do_dia:
		if item.get("id", &"") == rastro_id:
			item["investigada"] = true
			item["avistada_janela"] = true
			titulo = str(item.get("titulo", titulo))
			pensamento = str(item.get("pensamento", ""))
			break

	if rastro_id != &"" and not pistas_descobertas.has(rastro_id):
		pistas_descobertas.append(rastro_id)
		var dia := GameManager.instance.dia_atual if GameManager.instance != null else 1
		registros_caderno.append({
			"id": rastro_id,
			"titulo": titulo,
			"dia": dia
		})

	pista_descoberta.emit(rastro_id, titulo, descricao, pistas_descobertas.size())
	misterio_atualizado.emit()

	var gerente := GameManager.instance
	if gerente != null:
		if not pensamento.is_empty() and DisplayServer.get_name() != "headless":
			gerente.mostrar_pensamento(pensamento, 4.2)
		gerente.atualizar_hud()


func obter_proxima_anomalia_pendente() -> Dictionary:
	for item in anomalias_do_dia:
		if not bool(item.get("investigada", false)):
			return item
	return {}


func contar_anomalias_hoje() -> Dictionary:
	var investigadas := 0
	for item in anomalias_do_dia:
		if bool(item.get("investigada", false)):
			investigadas += 1
	return {
		"investigadas": investigadas,
		"totais": anomalias_do_dia.size()
	}


func obter_observacao_janela(horario_atual: int = 0) -> String:
	var pendente := obter_proxima_anomalia_pendente()
	if pendente.is_empty():
		return "O pátio parece sereno agora. Apenas a neblina escorre entre as cercas."

	pendente["avistada_janela"] = true
	misterio_atualizado.emit()

	var setor := str(pendente.get("setor", "pátio"))
	if horario_atual == 0:
		return "Pela janela, algo perto de %s destoa da paisagem calma da fazenda." % setor
	return "Na penumbra lá fora, um leve reflexo imóvel chama atenção perto de %s." % setor


func obter_dica_radio_sinal() -> Dictionary:
	var pendente := obter_proxima_anomalia_pendente()
	if pendente.is_empty():
		return {}
	pendente["avistada_janela"] = true
	misterio_atualizado.emit()
	return {
		"setor": str(pendente.get("setor", "pátio")),
		"titulo": str(pendente.get("titulo", "Sinal"))
	}


func gerar_epilogo_dia(dia_concluido: int) -> String:
	var resumo := contar_anomalias_hoje()
	var inv := int(resumo.get("investigadas", 0))
	var tot := int(resumo.get("totais", 0))
	if tot > 0 and inv >= tot:
		return "Fim do Dia %d — %d pistas anotadas no caderno." % [dia_concluido, pistas_descobertas.size()]
	if inv > 0:
		return "Fim do Dia %d — você notou sinais lá fora (%d/%d)." % [dia_concluido, inv, tot]
	if tot > 0:
		return "Fim do Dia %d — a rotina foi cumprida, mas o pátio guardou segredos." % dia_concluido
	return "Fim do Dia %d..." % dia_concluido
