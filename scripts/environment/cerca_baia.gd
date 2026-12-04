@tool
class_name CercaBaia
extends StaticBody3D

## Cerca rústica de tábuas velhas e mourões para dividir baias no interior do celeiro.
## Estética Dread Fields: madeira fosca (Roughness 1.0, Specular 0.0, Filter Nearest) + colisão física.

const TEX_MADEIRA_BAIA := preload("res://assets/props/celeiro/tex_madeira_baia_dread.png")

@export var comprimento: float = 4.0:
	set(v):
		comprimento = maxf(0.5, v)
		if is_inside_tree():
			_reconstruir()

@export var altura: float = 1.08:
	set(v):
		altura = maxf(0.4, v)
		if is_inside_tree():
			_reconstruir()

@export_range(2, 4, 1) var num_tabuas: int = 3:
	set(v):
		num_tabuas = v
		if is_inside_tree():
			_reconstruir()

@export var semente: int = 1:
	set(v):
		semente = v
		if is_inside_tree():
			_reconstruir()


func _ready() -> void:
	_reconstruir()


func _reconstruir() -> void:
	var mi := get_node_or_null("MalhaCerca") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "MalhaCerca"
		add_child(mi)

	mi.mesh = _gerar_malha()
	mi.material_override = _criar_material()

	var col := get_node_or_null("ColisaoCerca") as CollisionShape3D
	if col == null:
		col = CollisionShape3D.new()
		col.name = "ColisaoCerca"
		add_child(col)
	var box := BoxShape3D.new()
	box.size = Vector3(comprimento, altura, 0.14)
	col.shape = box
	col.position = Vector3(0.0, altura * 0.5, 0.0)


func _criar_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TEX_MADEIRA_BAIA
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.metallic_specular = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.vertex_color_use_as_albedo = true
	return mat


func _gerar_malha() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(semente)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var num_posts := maxi(2, int(ceil(comprimento / 2.2)) + 1)
	var hx := comprimento * 0.5

	# Mourões verticais
	for i in range(num_posts):
		var px := lerpf(-hx + 0.06, hx - 0.06, float(i) / float(num_posts - 1))
		var alt_p := altura + rng.randf_range(-0.04, 0.06)
		var tilt := rng.randf_range(-0.03, 0.03)
		var cor_p := Color(0.75, 0.72, 0.68)
		_add_box(st, Vector3(px, alt_p * 0.5, 0.0), Vector3(0.11, alt_p, 0.11), Vector3(tilt, rng.randf_range(-0.06, 0.06), tilt * 0.5), cor_p)

	# Tábuas horizontais rústicas
	for t in range(num_tabuas):
		var frac := float(t + 1) / float(num_tabuas + 0.35)
		var py := lerpf(0.18, altura - 0.12, frac)
		var cor_t := Color(0.88, 0.85, 0.80) if t > 0 else Color(0.68, 0.65, 0.60)
		var rot_x := rng.randf_range(-0.025, 0.025)
		var rot_z := rng.randf_range(-0.012, 0.012)
		var z_off := 0.045 if (t % 2 == 0) else -0.045
		_add_box(st, Vector3(0.0, py, z_off), Vector3(comprimento, 0.13, 0.035), Vector3(rot_x, 0.0, rot_z), cor_t)

	return st.commit()


func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, rot_rad: Vector3, color_top: Color) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var b := Basis.from_euler(rot_rad)
	var pts := [
		Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz),
		Vector3(-hx, -hy, hz),  Vector3(hx, -hy, hz),  Vector3(hx, hy, hz),  Vector3(-hx, hy, hz),
	]
	for i in range(8):
		pts[i] = center + b * pts[i]

	var faces := [
		[0, 3, 2, 1], # -Z
		[4, 5, 6, 7], # +Z
		[0, 4, 7, 3], # -X
		[1, 2, 6, 5], # +X
		[3, 7, 6, 2], # +Y
		[0, 1, 5, 4], # -Y
	]
	var color_bot := color_top * Color(0.68, 0.66, 0.62)
	for f in faces:
		var a: Vector3 = pts[f[0]]
		var b_p: Vector3 = pts[f[1]]
		var c: Vector3 = pts[f[2]]
		var d: Vector3 = pts[f[3]]
		var nrm := (a - b_p).cross(c - b_p).normalized()
		if nrm.dot(((a + b_p + c + d) * 0.25) - center) < 0.0:
			nrm = -nrm
		var tris := [
			[a, c, b_p, Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)],
			[a, d, c, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)],
		]
		for tri in tris:
			for k in range(3):
				var p: Vector3 = tri[k]
				var t_y := clampf((p.y - (center.y - hy)) / maxf(size.y, 0.01), 0.0, 1.0)
				st.set_normal(nrm)
				st.set_color(color_bot.lerp(color_top, t_y))
				st.set_uv(tri[k + 3])
				st.add_vertex(p)
