class_name PorcoCeleiro
extends StaticBody3D

## Controlador do porco no chiqueiro do Celeiro (estética Dread Fields / PS1-PS2).
## Suporta animação inicial (Idle/Eat), dessincronização por seek e materiais foscos Nearest.

const CENA_PORCO_PADRAO := preload("res://assets/porco/porco_dread_fields_animado.glb")

@export var animacao_inicial: StringName = &"Idle"
@export_range(0.0, 2.5, 0.05) var offset_inicial_seg: float = 0.0
@export_range(0.5, 1.3, 0.02) var velocidade_animacao: float = 0.88
@export var ativar_encarada_noturna: bool = true
@export_range(1.5, 8.0, 0.1) var distancia_encarar_noite: float = 3.8
@export_range(2.0, 10.0, 0.1) var distancia_retomar: float = 5.2

var _animation_player: AnimationPlayer = null
var _encarando_noite: bool = false
var _timer_check: float = 0.0
var _player_cache: Node3D = null


func _ready() -> void:
	add_to_group("animais_celeiro")
	_garantir_modelo_e_colisao()
	_configurar_materiais_dread()
	_configurar_animacao()
	if GameManager.instance != null:
		if not GameManager.instance.horario_alterado.is_connected(_ao_horario_alterado):
			GameManager.instance.horario_alterado.connect(_ao_horario_alterado)
		if not GameManager.instance.dia_iniciado.is_connected(_ao_dia_iniciado):
			GameManager.instance.dia_iniciado.connect(_ao_dia_iniciado)
	set_process(ativar_encarada_noturna and _esta_de_noite())


func _ao_dia_iniciado(_dia: int) -> void:
	_ao_horario_alterado(0)


func _ao_horario_alterado(estado: int) -> void:
	set_process(ativar_encarada_noturna and (estado == 2 or _encarando_noite))


func _process(delta: float) -> void:
	if not ativar_encarada_noturna or _animation_player == null:
		set_process(false)
		return
	_timer_check += delta
	if _timer_check < 0.15:
		return
	_timer_check = 0.0

	if _player_cache == null or not is_instance_valid(_player_cache):
		_player_cache = get_tree().get_first_node_in_group("player") as Node3D if get_tree() != null else null
	var jogador := _player_cache
	if jogador == null:
		return

	var de_noite := _esta_de_noite()
	var dist := global_position.distance_to(jogador.global_position)

	if not _encarando_noite:
		if de_noite and dist <= distancia_encarar_noite and _animation_player.has_animation(&"Look_Creepy"):
			_encarando_noite = true
			_animation_player.play(&"Look_Creepy", 0.35)
		elif not de_noite:
			set_process(false)
	else:
		if (not de_noite) or dist >= distancia_retomar:
			_encarando_noite = false
			var retorno := animacao_inicial if _animation_player.has_animation(animacao_inicial) else &"Idle"
			_animation_player.play(retorno, 0.45)
			if not de_noite:
				set_process(false)


func _garantir_modelo_e_colisao() -> void:
	if get_node_or_null("ModeloPorco") == null:
		var inst := CENA_PORCO_PADRAO.instantiate()
		inst.name = "ModeloPorco"
		add_child(inst)

	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(0.46, 0.72, 1.24)
		col.shape = box
		col.position = Vector3(0.0, 0.36, 0.14)
		add_child(col)


func _configurar_animacao() -> void:
	var modelo := get_node_or_null("ModeloPorco")
	var busca_raiz: Node = modelo if modelo != null else self
	_animation_player = busca_raiz.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _animation_player == null:
		return

	for nome_anim in ["Idle", "Eat", "Look_Creepy", "Walk", "Run"]:
		if _animation_player.has_animation(nome_anim):
			var anim := _animation_player.get_animation(nome_anim)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR

	_animation_player.speed_scale = velocidade_animacao
	var alvo := animacao_inicial if _animation_player.has_animation(animacao_inicial) else &"Idle"
	if _animation_player.has_animation(alvo):
		_animation_player.play(alvo, 0.0)
		var anim_res := _animation_player.get_animation(alvo)
		if anim_res != null and anim_res.length > 0.0 and offset_inicial_seg > 0.0:
			_animation_player.seek(fmod(offset_inicial_seg, anim_res.length), true)


func _configurar_materiais_dread() -> void:
	var modelo := get_node_or_null("ModeloPorco")
	var raiz: Node = modelo if modelo != null else self
	_aplicar_materiais_recursivo(raiz)


func _aplicar_materiais_recursivo(no: Node) -> void:
	if no is MeshInstance3D:
		var mi := no as MeshInstance3D
		var eh_olho_no := mi.name.to_lower().contains("olho") or mi.name.to_lower().contains("eye")
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var mat_copia := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					var nome_mat := mat.resource_name.to_lower()
					var eh_olho := eh_olho_no or nome_mat.contains("olho") or nome_mat.contains("eye")
					mat_copia.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
					if eh_olho:
						mat_copia.roughness = 0.25
						mat_copia.metallic_specular = 0.55
						mat_copia.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
					else:
						mat_copia.roughness = 1.0
						mat_copia.metallic = 0.0
						mat_copia.metallic_specular = 0.0
						mat_copia.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
					mi.set_surface_override_material(s, mat_copia)

	for filho in no.get_children():
		_aplicar_materiais_recursivo(filho)


func _esta_de_noite() -> bool:
	if GameManager.instance != null and GameManager.instance.has_method("esta_de_noite"):
		if GameManager.instance.esta_de_noite():
			return true
	if get_tree() != null and get_tree().current_scene != null:
		var we := get_tree().current_scene.find_child("WorldEnvironment", true, false)
		if we != null and ("estado_atual" in we):
			return int(we.estado_atual) == ClimaAmbiente.EstadoDia.NOITE
	return false
