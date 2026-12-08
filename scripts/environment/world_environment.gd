class_name ClimaAmbiente
extends WorldEnvironment

## Controlador de iluminação e atmosfera (Dia / Tarde / Noite).

signal horario_mudou(estado: int)

@export var directional_light: DirectionalLight3D

enum EstadoDia { DIA = 0, TARDE = 1, NOITE = 2 }

var estado_atual: int = EstadoDia.DIA
var _tween_transicao: Tween


func _ready() -> void:
	mudar_horario(EstadoDia.DIA)


func _garantir_sky_material(env: Environment) -> ProceduralSkyMaterial:
	if env == null:
		return null
	if env.sky == null:
		env.sky = Sky.new()
	var mat := env.sky.sky_material as ProceduralSkyMaterial
	if mat == null:
		mat = ProceduralSkyMaterial.new()
		env.sky.sky_material = mat
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	return mat


func mudar_horario(estado: int, duracao_transicao: float = 0.0) -> void:
	if environment == null:
		return

	var env := environment
	var sky_mat := _garantir_sky_material(env)
	env.fog_enabled = true
	env.adjustment_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_AGX

	# Não altera env.glow_enabled para preservar compatibilidade com CasaControlador/cama

	var config := _obter_config_horario(estado)
	estado_atual = estado

	if duracao_transicao > 0.0 and is_inside_tree():
		if _tween_transicao and _tween_transicao.is_valid():
			_tween_transicao.kill()
		_tween_transicao = create_tween().set_parallel(true)

		if directional_light:
			_tween_transicao.tween_property(directional_light, "rotation_degrees", config["light_rot"], duracao_transicao)
			_tween_transicao.tween_property(directional_light, "light_color", config["light_color"], duracao_transicao)
			_tween_transicao.tween_property(directional_light, "light_energy", config["light_energy"], duracao_transicao)

		_tween_transicao.tween_property(env, "background_energy_multiplier", config["bg_energy"], duracao_transicao)
		_tween_transicao.tween_property(env, "ambient_light_color", config["ambient_color"], duracao_transicao)
		_tween_transicao.tween_property(env, "ambient_light_energy", config["ambient_energy"], duracao_transicao)
		_tween_transicao.tween_property(env, "fog_light_color", config["fog_color"], duracao_transicao)
		_tween_transicao.tween_property(env, "fog_density", config["fog_density"], duracao_transicao)
		_tween_transicao.tween_property(env, "adjustment_contrast", config["contrast"], duracao_transicao)
		_tween_transicao.tween_property(env, "adjustment_saturation", config["saturation"], duracao_transicao)
		if sky_mat != null:
			_tween_transicao.tween_property(sky_mat, "sky_top_color", config["sky_top"], duracao_transicao)
			_tween_transicao.tween_property(sky_mat, "sky_horizon_color", config["sky_horizon"], duracao_transicao)
			_tween_transicao.tween_property(sky_mat, "ground_horizon_color", config["ground_horizon"], duracao_transicao)
			_tween_transicao.tween_property(sky_mat, "ground_bottom_color", config["ground_bottom"], duracao_transicao)
	else:
		if directional_light:
			directional_light.rotation_degrees = config["light_rot"]
			directional_light.light_color = config["light_color"]
			directional_light.light_energy = config["light_energy"]

		env.background_energy_multiplier = config["bg_energy"]
		env.ambient_light_color = config["ambient_color"]
		env.ambient_light_energy = config["ambient_energy"]
		env.fog_light_color = config["fog_color"]
		env.fog_density = config["fog_density"]
		env.adjustment_contrast = config["contrast"]
		env.adjustment_saturation = config["saturation"]
		if sky_mat != null:
			sky_mat.sky_top_color = config["sky_top"]
			sky_mat.sky_horizon_color = config["sky_horizon"]
			sky_mat.ground_horizon_color = config["ground_horizon"]
			sky_mat.ground_bottom_color = config["ground_bottom"]

	horario_mudou.emit(estado)


func reaplicar_horario_atual(duracao_transicao: float = 0.0) -> void:
	mudar_horario(estado_atual, duracao_transicao)


func _obter_config_horario(estado: int) -> Dictionary:
	match estado:
		EstadoDia.DIA:
			if GameManager.instance != null and GameManager.instance.dia_atual >= 3:
				return {
					"light_rot": Vector3(-52, -45, 0),
					"light_color": Color("#cbd3dc"),
					"light_energy": 0.78,
					"bg_energy": 0.76,
					"ambient_color": Color("#9da7b3"),
					"ambient_energy": 0.72,
					"fog_color": Color("#99a3ae"),
					"fog_density": 0.0115,
					"contrast": 1.07,
					"saturation": 0.76,
					"sky_top": Color("#5d6a78"),
					"sky_horizon": Color("#9ca6b0"),
					"ground_horizon": Color("#6e7680"),
					"ground_bottom": Color("#30363d")
				}
			return {
				"light_rot": Vector3(-58, -45, 0),
				"light_color": Color("#ffe6bf"),
				"light_energy": 1.05,
				"bg_energy": 1.0,
				"ambient_color": Color("#d9b88f"),
				"ambient_energy": 0.85,
				"fog_color": Color("#c4b49b"),
				"fog_density": 0.0045,
				"contrast": 1.05,
				"saturation": 1.04,
				"sky_top": Color("#5b84b1"),
				"sky_horizon": Color("#d8cbb2"),
				"ground_horizon": Color("#8f7e64"),
				"ground_bottom": Color("#383228")
			}
		EstadoDia.TARDE:
			return {
				"light_rot": Vector3(-16, -120, 0),
				"light_color": Color("ff9e58"),
				"light_energy": 0.9,
				"bg_energy": 0.75,
				"ambient_color": Color("d97b45"),
				"ambient_energy": 0.58,
				"fog_color": Color("c97346"),
				"fog_density": 0.014,
				"contrast": 1.05,
				"saturation": 1.0,
				"sky_top": Color("#5c4a47"),
				"sky_horizon": Color("#e08952"),
				"ground_horizon": Color("#8f5b42"),
				"ground_bottom": Color("#382822")
			}
		EstadoDia.NOITE:
			var escuridao: float = 0.0
			if GameManager.instance != null and ("gerenciador_medicamentos" in GameManager.instance) and GameManager.instance.gerenciador_medicamentos != null:
				escuridao = clampf(float(GameManager.instance.gerenciador_medicamentos.obter_modificador("escuridao_noite", 0.0)), 0.0, 0.90)
			var fator_luz := 1.0 - (escuridao * 0.65)
			var fator_neblina := 1.0 + (escuridao * 1.10)
			return {
				"light_rot": Vector3(-35, -45, 0),
				"light_color": Color("#7c9bc9"),
				"light_energy": 0.62 * fator_luz,
				"bg_energy": 0.60 * fator_luz,
				"ambient_color": Color("#3f5880"),
				"ambient_energy": 0.72 * fator_luz,
				"fog_color": Color("#2a3c59"),
				"fog_density": 0.014 * fator_neblina,
				"contrast": 1.06,
				"saturation": 0.88,
				"sky_top": Color("#080d18"),
				"sky_horizon": Color("#1b2b44"),
				"ground_horizon": Color("#101928"),
				"ground_bottom": Color("#05080f")
			}
		_:
			return _obter_config_horario(EstadoDia.DIA)
