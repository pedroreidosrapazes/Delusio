class_name PortaEntrada
extends Interactable

## Porta interativa com sincronização de animações via AnimationPlayer e RayCast.

signal porta_aberta(porta: PortaEntrada)
signal porta_fechada(porta: PortaEntrada)

@export_category("Configurações de Animação")
@export var animation_player: AnimationPlayer
@export var animacao_abrir: String = ""
@export var animacao_fechar: String = ""

# Propriedades legadas mantidas para compatibilidade
@export var abrirPortaEntrada: String = ""
@export var fecharPortaEntrada: String = ""

@export_category("Bloqueio de Introdução")
@export var bloqueada: bool = false
@export var mensagem_bloqueio: String = "Preciso ouvir o rádio antes de sair."

var esta_aberta: bool = false
var animando: bool = false
var _token_animacao: int = 0
var _excecao_colisao_jogador: PhysicsBody3D = null

func _init() -> void:
	exigir_lanterna_a_noite = false

func _ready() -> void:
	inicializar_porta()

func _exit_tree() -> void:
	_limpar_excecao_colisao_jogador()

func eh_porta_interna() -> bool:
	var ctx := name.to_lower()
	if get_parent() != null:
		ctx += " " + get_parent().name.to_lower()
	return ("quarto" in ctx) or ("banheiro" in ctx) or ("001" in ctx)


func inicializar_porta() -> void:
	add_to_group("portas")
	exigir_lanterna_a_noite = false
	prompt_interacao = "Fechar Porta" if esta_aberta else "Abrir Porta"
	_resolver_animation_player()
	_deduzir_animacoes_automaticas()
	if eh_porta_interna():
		bloqueada = false
	elif GameManager.instance != null and GameManager.instance.has_method("deve_bloquear_portas_intro"):
		if GameManager.instance.deve_bloquear_portas_intro():
			bloqueada = true

func pode_interagir() -> bool:
	return super.pode_interagir() and not animando

func _resolver_animation_player() -> void:
	if animation_player != null:
		return

	# 1. Procura no próprio nó
	animation_player = get_node_or_null("AnimationPlayer") as AnimationPlayer
	if animation_player != null:
		return

	# 2. Procura no nó pai (ex: portaEntrada)
	var pai := get_parent()
	if pai != null:
		animation_player = pai.get_node_or_null("AnimationPlayer_Porta") as AnimationPlayer
		if animation_player != null:
			return
		animation_player = pai.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if animation_player != null:
			return

		# 3. Procura no nó avô (ex: Casa _final-col)
		var avo := pai.get_parent()
		if avo != null:
			animation_player = avo.get_node_or_null("AnimationPlayer") as AnimationPlayer
			if animation_player != null:
				return
				
			# 4. Procura em qualquer filho do avô
			for filho in avo.get_children():
				if filho is AnimationPlayer:
					animation_player = filho
					return

## Dedução automática inteligente das animações do modelo com base no nome do nó
func _deduzir_animacoes_automaticas() -> void:
	# Prioriza valores exportados explícitos se definidos
	if animacao_abrir.is_empty() and not abrirPortaEntrada.is_empty():
		animacao_abrir = abrirPortaEntrada
	if animacao_fechar.is_empty() and not fecharPortaEntrada.is_empty():
		animacao_fechar = fecharPortaEntrada

	if not animacao_abrir.is_empty():
		return

	var nome_contexto := name.to_lower()
	if get_parent():
		nome_contexto += " " + get_parent().name.to_lower()

	if "quarto" in nome_contexto:
		animacao_abrir = "abrirPortaQuarto"
		animacao_fechar = "fecharPortaQuarto"
	elif "001" in nome_contexto or "banheiro" in nome_contexto:
		animacao_abrir = "abrirPortaBanheiro"
		animacao_fechar = "" # Fecha no reverso
	elif "entrada" in nome_contexto:
		animacao_abrir = "AbrirPortaEntrada"
		animacao_fechar = "" # Fecha no reverso
	else:
		# Fallback padrão
		animacao_abrir = "AbrirPortaEntrada"
		animacao_fechar = ""

func _executar_interacao(_jogador: Node3D = null) -> void:
	if animando:
		return

	if bloqueada:
		if is_inside_tree():
			BancoAudioDelusio.tocar_3d(self, &"porta_fechar", global_position, -8.0, 12.0)
		if GameManager.instance != null:
			if DisplayServer.get_name() != "headless":
				GameManager.instance.mostrar_pensamento(mensagem_bloqueio, 3.0)
			GameManager.instance.status_temporario.emit(mensagem_bloqueio)
		return

	if _jogador is Player:
		var p := _jogador as Player
		if Input.is_action_pressed("run") or p.velocity.length() > p.velocidade_andar + 0.5:
			p.emitir_som(18.0, "porta_correndo")
		else:
			p.emitir_som(9.0, "porta")

	if animation_player == null:
		_resolver_animation_player()

	if esta_aberta:
		fechar_porta()
	else:
		abrir_porta(_jogador)

func _limpar_excecao_colisao_jogador() -> void:
	if _excecao_colisao_jogador != null and is_instance_valid(_excecao_colisao_jogador):
		remove_collision_exception_with(_excecao_colisao_jogador)
	_excecao_colisao_jogador = null

func _obter_animacao_abrir() -> String:
	if animation_player == null:
		return ""

	if animation_player.has_animation(animacao_abrir):
		return animacao_abrir

	# Procura variações com maiúsculas/minúsculas
	for anim in animation_player.get_animation_list():
		if anim.to_lower() == animacao_abrir.to_lower():
			return anim

	return ""

func _obter_animacao_fechar() -> String:
	if animation_player == null:
		return ""

	if not animacao_fechar.is_empty() and animation_player.has_animation(animacao_fechar):
		return animacao_fechar

	for anim in animation_player.get_animation_list():
		if not animacao_fechar.is_empty() and anim.to_lower() == animacao_fechar.to_lower():
			return anim

	return ""

func definir_aberta_instantaneo(aberta: bool) -> void:
	_token_animacao += 1
	_limpar_excecao_colisao_jogador()
	if animation_player == null:
		_resolver_animation_player()
	esta_aberta = aberta
	animando = false
	prompt_interacao = "Fechar Porta" if aberta else "Abrir Porta"
	if animation_player == null:
		return
	var anim := _obter_animacao_abrir() if aberta else _obter_animacao_fechar()
	if not anim.is_empty():
		animation_player.play(anim, -1.0, 1.0, false)
		var comp := animation_player.current_animation_length
		if comp > 0.0:
			animation_player.seek(comp, true)
		animation_player.stop(true)
	elif not aberta:
		var anim_abrir := _obter_animacao_abrir()
		if not anim_abrir.is_empty():
			animation_player.play(anim_abrir, -1.0, 1.0, false)
			animation_player.seek(0.0, true)
			animation_player.stop(true)


func abrir_porta(jogador: Node3D = null) -> void:
	if bloqueada:
		return
	if animation_player == null:
		_resolver_animation_player()
	if animation_player == null:
		push_warning("PortaEntrada: AnimationPlayer não configurado ou não encontrado.")
		return

	var anim := _obter_animacao_abrir()
	if anim != "":
		_token_animacao += 1
		var token := _token_animacao
		_limpar_excecao_colisao_jogador()
		if jogador is PhysicsBody3D:
			_excecao_colisao_jogador = jogador as PhysicsBody3D
			add_collision_exception_with(_excecao_colisao_jogador)
		esta_aberta = true
		animando = true
		prompt_interacao = "Fechar Porta"
		if is_inside_tree():
			BancoAudioDelusio.tocar_3d(self, &"porta_abrir", global_position, -3.0, 18.0)
		animation_player.play(anim, -1.0, 1.0, false)
		if GameManager.instance != null:
			GameManager.instance.atualizar_hud()
		await animation_player.animation_finished
		if token != _token_animacao:
			return
		_limpar_excecao_colisao_jogador()
		animando = false
		porta_aberta.emit(self)
	else:
		push_warning("PortaEntrada: Nenhuma animação de abertura encontrada para '%s'." % animacao_abrir)

func fechar_porta() -> void:
	if animation_player == null:
		_resolver_animation_player()
	if animation_player == null:
		push_warning("PortaEntrada: AnimationPlayer não configurado ou não encontrado.")
		return

	var anim_fechar := _obter_animacao_fechar()
	var anim_abrir := _obter_animacao_abrir()
	var usar_reverso := anim_fechar.is_empty() and not anim_abrir.is_empty()
	var anim_tocar := anim_fechar if not anim_fechar.is_empty() else anim_abrir

	if anim_tocar.is_empty():
		push_warning("PortaEntrada: Nenhuma animação para fechar a porta.")
		return

	_token_animacao += 1
	var token := _token_animacao
	_limpar_excecao_colisao_jogador()
	animando = true
	prompt_interacao = "Abrir Porta"
	if is_inside_tree():
		BancoAudioDelusio.tocar_3d(self, &"porta_fechar", global_position, -3.0, 18.0)
	if usar_reverso:
		animation_player.play_backwards(anim_tocar)
	else:
		animation_player.play(anim_tocar, -1.0, 1.0, false)
	await animation_player.animation_finished
	if token != _token_animacao:
		return
	animando = false
	if not is_inside_tree():
		return
	esta_aberta = false
	porta_fechada.emit(self)
	if get_tree() != null:
		var ctrl_m2 := get_tree().get_first_node_in_group("controlador_madrugada_dia2")
		if ctrl_m2 != null and ctrl_m2.has_method("notificar_porta_fechada_madrugada"):
			ctrl_m2.notificar_porta_fechada_madrugada(self)
	if GameManager.instance != null:
		if GameManager.instance.has_method("ao_fechar_porta_madrugada"):
			GameManager.instance.ao_fechar_porta_madrugada()
		GameManager.instance.atualizar_hud()
