class_name AplicarEsteticaPS1
extends Node

## Utilitário plug-and-play para aplicar estética PS1 / PSX no Delusio (Godot 4.x).
## Anexe este script em um nó filho da cena principal (ex: World) ou configure como Autoload.
## Por padrão, renderiza o mundo 3D em SubViewport de baixa resolução com filtro Nearest,
## preservando a resolução da UI existente (Hotbar, Caderno, Menu de Medicamentos).

const SHADER_PS1: Shader = preload("res://shaders/post_process/ps1_post_process.gdshader")

@export_category("Resolução e Stretch Retrô")
## Quando ativo, cria um SubViewport 3D em baixa resolução atrás da UI existente (não quebra menus/HUD).
@export var usar_subviewport_3d_retro: bool = true
## Resolução interna retrô (ex: 480x270 ou 640x360 em 16:9).
@export var resolucao_interna_3d: Vector2i = Vector2i(480, 270)
## Ajusta a largura proporcionalmente à janela atual mantendo a altura interna fixa.
@export var adaptar_largura_aspecto: bool = true
## Caso usar_subviewport_3d_retro seja false, configura o Window stretch global diretamente.
@export var forcar_window_stretch_viewport: bool = false
@export var usar_integer_scale_no_window: bool = false

@export_category("Materiais 3D e Anti-Aliasing")
@export var forcar_nearest_em_materiais_3d: bool = true
@export var desativar_anti_aliasing: bool = true

@export_category("Pós-Processamento PS1")
@export var ativar_shader_pos_processamento: bool = true
## -1 aplica sobre o mundo 3D preservando a UI (Hud fica no layer 1); use >= 2 para afetar também o Hud.
@export_range(-10, 120, 1) var camada_shader_ui: int = -1
@export_range(1.0, 8.0, 1.0) var pixel_size: float = 2.0
@export_range(0.0, 1.5, 0.05) var dither_strength: float = 0.75
@export_range(4.0, 64.0, 1.0) var color_depth: float = 31.0
@export_range(0.0, 0.15, 0.005) var grain_intensity: float = 0.03
@export_range(0.0, 1.5, 0.05) var vignette_intensity: float = 0.45
@export_range(0.1, 1.0, 0.05) var vignette_softness: float = 0.55

var _viewport_3d: SubViewport = null
var _camera_espelho: Camera3D = null
var _texture_rect_3d: TextureRect = null
var _camada_3d: CanvasLayer = null
var _camada_shader: CanvasLayer = null
var _material_ps1: ShaderMaterial = null
var _ultimo_tamanho_janela: Vector2i = Vector2i.ZERO


func _ready() -> void:
	add_to_group("estetica_ps1_ativa")
	if DisplayServer.get_name() == "headless":
		return

	_configurar_viewport_raiz()

	if forcar_window_stretch_viewport and not usar_subviewport_3d_retro:
		_configurar_window_stretch()

	if usar_subviewport_3d_retro:
		_criar_subviewport_3d_espelho()

	if forcar_nearest_em_materiais_3d:
		call_deferred("_aplicar_nearest_nos_materiais_da_cena")

	if ativar_shader_pos_processamento:
		_criar_overlay_shader_ps1()


func _process(_delta: float) -> void:
	if not usar_subviewport_3d_retro or _viewport_3d == null or _camera_espelho == null:
		return

	_atualizar_tamanho_subviewport_se_necessario()

	var vp_raiz := get_viewport()
	if vp_raiz == null:
		return

	var cam_ativa := _obter_camera_ativa_jogo(vp_raiz)
	if cam_ativa != null and is_instance_valid(cam_ativa) and cam_ativa != _camera_espelho:
		_sincronizar_camera(_camera_espelho, cam_ativa)


func _exit_tree() -> void:
	var vp_raiz := get_viewport()
	if vp_raiz == null or not usar_subviewport_3d_retro:
		return
	if get_tree() != null:
		for outro in get_tree().get_nodes_in_group("estetica_ps1_ativa"):
			if outro != self and is_instance_valid(outro) and not outro.is_queued_for_deletion():
				if ("usar_subviewport_3d_retro" in outro) and bool(outro.usar_subviewport_3d_retro):
					return
	vp_raiz.disable_3d = false


func _configurar_viewport_raiz() -> void:
	var vp := get_viewport()
	if vp == null:
		return

	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	if desativar_anti_aliasing:
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		vp.use_taa = false


func _configurar_window_stretch() -> void:
	var win := get_window()
	if win == null:
		return

	win.content_scale_size = resolucao_interna_3d
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if usar_integer_scale_no_window:
		win.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
	else:
		win.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL


func _criar_subviewport_3d_espelho() -> void:
	var vp_raiz := get_viewport()
	if vp_raiz == null:
		return

	# Camada -2: fica atrás do shader PS1 (-1), FiltroDelusio (0) e Hud (1)
	_camada_3d = CanvasLayer.new()
	_camada_3d.name = "CamadaRender3DPS1"
	_camada_3d.layer = -2
	add_child(_camada_3d)

	_viewport_3d = SubViewport.new()
	_viewport_3d.name = "SubViewport3DPS1"
	_viewport_3d.own_world_3d = false
	_viewport_3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_3d.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	if desativar_anti_aliasing:
		_viewport_3d.msaa_3d = Viewport.MSAA_DISABLED
		_viewport_3d.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		_viewport_3d.use_taa = false
	_viewport_3d.size = _calcular_resolucao_3d()
	_camada_3d.add_child(_viewport_3d)

	_camera_espelho = Camera3D.new()
	_camera_espelho.name = "CameraEspelhoPS1"
	_camera_espelho.current = true
	_viewport_3d.add_child(_camera_espelho)

	var cam_inicial := _obter_camera_ativa_jogo(vp_raiz)
	if cam_inicial != null:
		_sincronizar_camera(_camera_espelho, cam_inicial)

	_texture_rect_3d = TextureRect.new()
	_texture_rect_3d.name = "Tela3DPS1"
	_texture_rect_3d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_texture_rect_3d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texture_rect_3d.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture_rect_3d.stretch_mode = TextureRect.STRETCH_SCALE
	_texture_rect_3d.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_texture_rect_3d.texture = _viewport_3d.get_texture()
	_camada_3d.add_child(_texture_rect_3d)

	# Evita renderizar o 3D duas vezes (mantendo SubViewports de UI como caderno/pílulas ativos)
	vp_raiz.disable_3d = true


func _calcular_resolucao_3d() -> Vector2i:
	var alt := maxi(120, resolucao_interna_3d.y)
	var larg := maxi(160, resolucao_interna_3d.x)
	if adaptar_largura_aspecto and get_viewport() != null:
		var tam := get_viewport().get_visible_rect().size
		if tam.y > 1.0:
			var aspecto := tam.x / tam.y
			larg = maxi(160, roundi(float(alt) * aspecto))
	return Vector2i(larg, alt)


func _atualizar_tamanho_subviewport_se_necessario() -> void:
	var vp_raiz := get_viewport()
	if vp_raiz == null:
		return
	var tam_atual := Vector2i(vp_raiz.get_visible_rect().size)
	if tam_atual != _ultimo_tamanho_janela and tam_atual.x > 0 and tam_atual.y > 0:
		_ultimo_tamanho_janela = tam_atual
		_viewport_3d.size = _calcular_resolucao_3d()


func _obter_camera_ativa_jogo(vp_raiz: Viewport) -> Camera3D:
	if vp_raiz != null:
		var cam := vp_raiz.get_camera_3d()
		if cam != null and is_instance_valid(cam) and cam != _camera_espelho:
			return cam
	if get_tree() != null:
		for jogador in get_tree().get_nodes_in_group("player"):
			if jogador is Node3D and (jogador as Node3D).is_visible_in_tree() and ("camera" in jogador) and jogador.camera is Camera3D:
				var cam_p := jogador.camera as Camera3D
				if is_instance_valid(cam_p) and cam_p.current:
					return cam_p
		for nodo in get_tree().root.find_children("*", "Camera3D", true, false):
			var cam_n := nodo as Camera3D
			if cam_n != null and is_instance_valid(cam_n) and cam_n != _camera_espelho and cam_n.current and cam_n.get_viewport() == vp_raiz:
				return cam_n
	return null


func _sincronizar_camera(destino: Camera3D, origem: Camera3D) -> void:
	destino.global_transform = origem.global_transform
	destino.fov = origem.fov
	destino.near = origem.near
	destino.far = origem.far
	destino.keep_aspect = origem.keep_aspect
	destino.cull_mask = origem.cull_mask
	destino.projection = origem.projection
	destino.environment = origem.environment
	destino.attributes = origem.attributes


func _criar_overlay_shader_ps1() -> void:
	_camada_shader = CanvasLayer.new()
	_camada_shader.name = "CamadaPosProcessamentoPS1"
	_camada_shader.layer = camada_shader_ui
	add_child(_camada_shader)

	var rect := ColorRect.new()
	rect.name = "OverlayPS1"
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_material_ps1 = ShaderMaterial.new()
	_material_ps1.shader = SHADER_PS1
	_material_ps1.set_shader_parameter("pixel_size", pixel_size)
	_material_ps1.set_shader_parameter("dither_strength", dither_strength)
	_material_ps1.set_shader_parameter("color_depth", color_depth)
	_material_ps1.set_shader_parameter("grain_intensity", grain_intensity)
	_material_ps1.set_shader_parameter("vignette_intensity", vignette_intensity)
	_material_ps1.set_shader_parameter("vignette_softness", vignette_softness)
	rect.material = _material_ps1
	_camada_shader.add_child(rect)


func _aplicar_nearest_nos_materiais_da_cena() -> void:
	var raiz := get_tree().current_scene if get_tree() != null else get_parent()
	if raiz == null:
		return
	aplicar_nearest_recursivo(raiz)


static func aplicar_nearest_recursivo(no: Node) -> void:
	if no is MeshInstance3D:
		var mi := no as MeshInstance3D
		_definir_nearest_material(mi.material_override)
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				_definir_nearest_material(mi.get_active_material(s))
	elif no is MultiMeshInstance3D:
		var mmi := no as MultiMeshInstance3D
		_definir_nearest_material(mmi.material_override)
		if mmi.multimesh != null and mmi.multimesh.mesh != null:
			for s in range(mmi.multimesh.mesh.get_surface_count()):
				_definir_nearest_material(mmi.multimesh.mesh.surface_get_material(s))
	elif no is GeometryInstance3D:
		_definir_nearest_material((no as GeometryInstance3D).material_override)

	for filho in no.get_children():
		aplicar_nearest_recursivo(filho)


static func _definir_nearest_material(mat: Material) -> void:
	if mat is BaseMaterial3D:
		(mat as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
