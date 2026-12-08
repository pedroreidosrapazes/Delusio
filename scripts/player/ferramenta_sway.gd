class_name FerramentaSway
extends Node3D

## Nó pai das ferramentas/itens na mão do Player.
## Aplica inércia de rotação por mouse/olhar, balanço senoidal de passos,
## ritmo de esforço ao segurar [E] e animação de uso/impacto (Lethal Company feel).

@export_category("Inércia de Rotação (Mouse Sway)")
@export var sensibilidade_sway: float = 0.0022
@export var limite_sway_rad: float = 0.095
@export var velocidade_suavizacao_sway: float = 10.5
@export var velocidade_retorno_sway: float = 7.5
@export var deslocamento_pos_sway: float = 0.018

@export_category("Balanço de Passos (Walk Bobbing)")
@export var frequencia_bob_andar: float = 7.5
@export var frequencia_bob_correr: float = 11.8
@export var amplitude_bob_x: float = 0.014
@export var amplitude_bob_y: float = 0.018
@export var amplitude_bob_roll: float = 0.022

var _alvo_sway_rot: Vector3 = Vector3.ZERO
var _atual_sway_rot: Vector3 = Vector3.ZERO
var _atual_sway_pos: Vector3 = Vector3.ZERO

var _tempo_bob: float = 0.0
var _atual_bob_pos: Vector3 = Vector3.ZERO
var _atual_bob_rot: Vector3 = Vector3.ZERO

var _segurar_ativo: bool = false
var _segurar_progresso: float = 0.0
var _tempo_segurar: float = 0.0
var _atual_segurar_pos: Vector3 = Vector3.ZERO
var _atual_segurar_rot: Vector3 = Vector3.ZERO

var _swing_pos: Vector3 = Vector3.ZERO
var _swing_rot: Vector3 = Vector3.ZERO
var _tween_swing: Tween = null


func registrar_movimento_mouse(delta_mouse: Vector2) -> void:
	if delta_mouse.is_zero_approx():
		return
	var yaw := clampf(-delta_mouse.x * sensibilidade_sway, -limite_sway_rad, limite_sway_rad)
	var pitch := clampf(-delta_mouse.y * sensibilidade_sway, -limite_sway_rad, limite_sway_rad)
	var roll := clampf(-delta_mouse.x * sensibilidade_sway * 0.65, -limite_sway_rad, limite_sway_rad)

	_alvo_sway_rot.x = clampf(_alvo_sway_rot.x + pitch, -limite_sway_rad, limite_sway_rad)
	_alvo_sway_rot.y = clampf(_alvo_sway_rot.y + yaw, -limite_sway_rad, limite_sway_rad)
	_alvo_sway_rot.z = clampf(_alvo_sway_rot.z + roll, -limite_sway_rad, limite_sway_rad)


func definir_esforco_segurar(ativo: bool, progresso: float = 0.0) -> void:
	_segurar_ativo = ativo
	_segurar_progresso = clampf(progresso, 0.0, 1.0)
	if not ativo:
		_tempo_segurar = 0.0


func atualizar_movimento(delta: float, velocidade_horizontal: float, no_chao: bool, correndo: bool) -> void:
	if delta <= 0.0:
		return

	# 1. Mouse Sway com atraso + retorno elástico suave
	var peso_rot := clampf(delta * velocidade_suavizacao_sway, 0.0, 1.0)
	_atual_sway_rot = _atual_sway_rot.lerp(_alvo_sway_rot, peso_rot)
	_alvo_sway_rot = _alvo_sway_rot.lerp(Vector3.ZERO, clampf(delta * velocidade_retorno_sway, 0.0, 1.0))

	var alvo_pos_sway := Vector3(
		_atual_sway_rot.y * deslocamento_pos_sway * 5.0,
		-_atual_sway_rot.x * deslocamento_pos_sway * 4.5,
		0.0
	)
	_atual_sway_pos = _atual_sway_pos.lerp(alvo_pos_sway, peso_rot)

	# 2. Walk Bobbing quando no chão e velocidade > 0.5
	var movendo_no_chao := no_chao and velocidade_horizontal > 0.5
	if movendo_no_chao:
		var freq := frequencia_bob_correr if correndo else frequencia_bob_andar
		var fator_vel := clampf(velocidade_horizontal / 3.5, 0.65, 1.65)
		_tempo_bob += delta * freq * fator_vel

		var amp_mult := 1.25 if correndo else 1.0
		var alvo_bob_pos := Vector3(
			cos(_tempo_bob * 0.5) * amplitude_bob_x * amp_mult,
			sin(_tempo_bob) * amplitude_bob_y * amp_mult,
			0.0
		)
		var alvo_bob_rot := Vector3(
			sin(_tempo_bob) * 0.012 * amp_mult,
			0.0,
			cos(_tempo_bob * 0.5) * amplitude_bob_roll * amp_mult
		)
		var peso_bob := clampf(delta * 12.0, 0.0, 1.0)
		_atual_bob_pos = _atual_bob_pos.lerp(alvo_bob_pos, peso_bob)
		_atual_bob_rot = _atual_bob_rot.lerp(alvo_bob_rot, peso_bob)
	else:
		_tempo_bob = 0.0
		var peso_repouso := clampf(delta * 8.5, 0.0, 1.0)
		_atual_bob_pos = _atual_bob_pos.lerp(Vector3.ZERO, peso_repouso)
		_atual_bob_rot = _atual_bob_rot.lerp(Vector3.ZERO, peso_repouso)

	# 3. Balanço rítmico ao segurar [E]
	if _segurar_ativo:
		_tempo_segurar += delta * lerpf(8.5, 14.0, _segurar_progresso)
		var amp_seg := lerpf(0.008, 0.018, _segurar_progresso)
		var alvo_seg_pos := Vector3(
			sin(_tempo_segurar * 0.7) * amp_seg * 0.6,
			sin(_tempo_segurar) * amp_seg,
			-absf(sin(_tempo_segurar)) * amp_seg * 0.8
		)
		var alvo_seg_rot := Vector3(
			sin(_tempo_segurar) * 0.045,
			0.0,
			cos(_tempo_segurar * 0.7) * 0.035
		)
		var peso_seg := clampf(delta * 11.0, 0.0, 1.0)
		_atual_segurar_pos = _atual_segurar_pos.lerp(alvo_seg_pos, peso_seg)
		_atual_segurar_rot = _atual_segurar_rot.lerp(alvo_seg_rot, peso_seg)
	else:
		var peso_seg_off := clampf(delta * 10.0, 0.0, 1.0)
		_atual_segurar_pos = _atual_segurar_pos.lerp(Vector3.ZERO, peso_seg_off)
		_atual_segurar_rot = _atual_segurar_rot.lerp(Vector3.ZERO, peso_seg_off)

	position = _atual_sway_pos + _atual_bob_pos + _atual_segurar_pos + _swing_pos
	rotation = _atual_sway_rot + _atual_bob_rot + _atual_segurar_rot + _swing_rot


func animar_uso_ferramenta(sucesso: bool = true, ao_impacto: Callable = Callable()) -> void:
	if _tween_swing != null and _tween_swing.is_valid():
		_tween_swing.kill()
	_swing_pos = Vector3.ZERO
	_swing_rot = Vector3.ZERO

	if not is_inside_tree():
		if ao_impacto.is_valid():
			ao_impacto.call()
		return

	_tween_swing = create_tween()
	if sucesso:
		# Puxa para trás -> golpeia com peso para frente -> retorna suave
		_tween_swing.tween_property(self, "_swing_pos", Vector3(0.02, 0.035, 0.065), 0.075).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween_swing.parallel().tween_property(self, "_swing_rot", Vector3(0.18, -0.06, -0.08), 0.075).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween_swing.tween_property(self, "_swing_pos", Vector3(-0.025, -0.045, -0.11), 0.085).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		_tween_swing.parallel().tween_property(self, "_swing_rot", Vector3(-0.34, 0.12, 0.10), 0.085).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		if ao_impacto.is_valid():
			_tween_swing.tween_callback(ao_impacto)
		_tween_swing.tween_property(self, "_swing_pos", Vector3.ZERO, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween_swing.parallel().tween_property(self, "_swing_rot", Vector3.ZERO, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		# Golpe torto / escorregão lateral
		_tween_swing.tween_property(self, "_swing_pos", Vector3(0.015, 0.02, 0.045), 0.065).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween_swing.parallel().tween_property(self, "_swing_rot", Vector3(0.12, -0.08, -0.10), 0.065).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween_swing.tween_property(self, "_swing_pos", Vector3(0.065, -0.03, -0.055), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween_swing.parallel().tween_property(self, "_swing_rot", Vector3(-0.14, -0.28, 0.34), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		if ao_impacto.is_valid():
			_tween_swing.tween_callback(ao_impacto)
		_tween_swing.tween_property(self, "_swing_pos", Vector3.ZERO, 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_tween_swing.parallel().tween_property(self, "_swing_rot", Vector3.ZERO, 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func resetar() -> void:
	if _tween_swing != null and _tween_swing.is_valid():
		_tween_swing.kill()
		_tween_swing = null
	_alvo_sway_rot = Vector3.ZERO
	_atual_sway_rot = Vector3.ZERO
	_atual_sway_pos = Vector3.ZERO
	_tempo_bob = 0.0
	_atual_bob_pos = Vector3.ZERO
	_atual_bob_rot = Vector3.ZERO
	_segurar_ativo = false
	_segurar_progresso = 0.0
	_tempo_segurar = 0.0
	_atual_segurar_pos = Vector3.ZERO
	_atual_segurar_rot = Vector3.ZERO
	_swing_pos = Vector3.ZERO
	_swing_rot = Vector3.ZERO
	position = Vector3.ZERO
	rotation = Vector3.ZERO
