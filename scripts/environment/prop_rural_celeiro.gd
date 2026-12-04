@tool
class_name PropRuralCeleiro
extends StaticBody3D

## Props rurais low-poly estilo Dread Fields para preencher o celeiro:
## Saco de estopa, Barril de madeira, Caixote, Balde enferrujado, Ancinho de parede e Lampião de viga.

const TEX_MADEIRA := preload("res://assets/props/celeiro/tex_madeira_baia_dread.png")
const TEX_ESTOPA := preload("res://assets/props/celeiro/tex_estopa_saco_dread.png")
const TEX_FERRO := preload("res://assets/props/celeiro/tex_ferro_balde_dread.png")

enum TipoProp {
	SACO_ESTOPA = 0,
	BARRIL_MADEIRA = 1,
	CAIXOTE_MADEIRA = 2,
	BALDE_FERRO = 3,
	ANCINHO_PAREDE = 4,
	LAMPIAO_VIGA = 5,
}

@export var tipo_prop: TipoProp = TipoProp.SACO_ESTOPA:
	set(v):
		tipo_prop = v
		if is_inside_tree():
			_reconstruir()

@export var semente: int = 1:
	set(v):
		semente = v
		if is_inside_tree():
			_reconstruir()

@export var gerar_colisao: bool = true:
	set(v):
		gerar_colisao = v
		if is_inside_tree():
			_reconstruir()


func _ready() -> void:
	_reconstruir()


func _reconstruir() -> void:
	var mi := get_node_or_null("MalhaProp") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "MalhaProp"
		add_child(mi)

	var col := get_node_or_null("ColisaoProp") as CollisionShape3D
	if col == null:
		col = CollisionShape3D.new()
		col.name = "ColisaoProp"
		add_child(col)

	var col_size := Vector3(0.4, 0.5, 0.4)
	var col_pos := Vector3(0.0, 0.25, 0.0)

	match tipo_prop:
		TipoProp.SACO_ESTOPA:
			mi.mesh = _gerar_saco_estopa()
			mi.material_override = _mat_retro(TEX_ESTOPA)
			col_size = Vector3(0.42, 0.56, 0.30)
			col_pos = Vector3(0.0, 0.28, 0.0)
		TipoProp.BARRIL_MADEIRA:
			mi.mesh = _gerar_barril()
			mi.material_override = _mat_retro(TEX_MADEIRA)
			col_size = Vector3(0.58, 0.84, 0.58)
			col_pos = Vector3(0.0, 0.42, 0.0)
		TipoProp.CAIXOTE_MADEIRA:
			mi.mesh = _gerar_caixote()
			mi.material_override = _mat_retro(TEX_MADEIRA)
			col_size = Vector3(0.56, 0.50, 0.56)
			col_pos = Vector3(0.0, 0.25, 0.0)
		TipoProp.BALDE_FERRO:
			mi.mesh = _gerar_balde()
			mi.material_override = _mat_retro(TEX_FERRO)
			col_size = Vector3(0.32, 0.30, 0.32)
			col_pos = Vector3(0.0, 0.15, 0.0)
		TipoProp.ANCINHO_PAREDE:
			mi.mesh = _gerar_ancinho()
			mi.material_override = _mat_retro(TEX_MADEIRA)
			col_size = Vector3(0.42, 1.38, 0.20)
			col_pos = Vector3(0.0, 0.69, 0.0)
		TipoProp.LAMPIAO_VIGA:
			mi.mesh = _gerar_lampiao()
			mi.material_override = _mat_retro(TEX_FERRO)

	var usar_colisao := gerar_colisao and (tipo_prop != TipoProp.LAMPIAO_VIGA)
	col.disabled = not usar_colisao
	if usar_colisao:
		var box := BoxShape3D.new()
		box.size = col_size
		col.shape = box
		col.position = col_pos


func _mat_retro(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 1.0
	m.metallic = 0.0
	m.metallic_specular = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.vertex_color_use_as_albedo = true
	return m


func _gerar_saco_estopa() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(semente)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 4 anéis verticais formando saco estufado e amarrado no topo (low-poly facetado)
	var rings_spec := [
		[0.0,  0.20, 0.14],
		[0.18, 0.23, 0.16],
		[0.44, 0.16, 0.11],
		[0.57, 0.07, 0.06],
	]
	var rings: Array = []
	for r in rings_spec:
		var y: float = r[0]
		var rx: float = r[1]
		var rz: float = r[2]
		var ring: Array[Vector3] = []
		for k in range(6):
			var ang := float(k) / 6.0 * TAU
			var j := rng.randf_range(-0.015, 0.015) if y > 0.01 else 0.0
			ring.append(Vector3(cos(ang) * (rx + j), y, sin(ang) * (rz + j)))
		rings.append(ring)

	var center := Vector3(0.0, 0.25, 0.0)
	for i in range(rings.size() - 1):
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		var v0 := float(i) / 3.0
		var v1 := float(i + 1) / 3.0
		for k in range(6):
			var nk := (k + 1) % 6
			var u0 := float(k) / 6.0
			var u1 := float(k + 1) / 6.0
			_add_quad_flat(st, r0[k], r0[nk], r1[nk], r1[k], Vector2(u0, 1.0 - v0), Vector2(u1, 1.0 - v0), Vector2(u1, 1.0 - v1), Vector2(u0, 1.0 - v1), center, 0.57)

	# Topo e base fechados
	var r_top: Array = rings[3]
	var r_bot: Array = rings[0]
	for k in range(6):
		var nk := (k + 1) % 6
		_add_tri_flat(st, Vector3(0, 0.58, 0), r_top[nk], r_top[k], Vector2(0.5, 0.1), Vector2(0.4, 0.2), Vector2(0.6, 0.2), center, 0.57)
		_add_tri_flat(st, Vector3(0, 0.0, 0), r_bot[k], r_bot[nk], Vector2(0.5, 0.9), Vector2(0.4, 0.8), Vector2(0.6, 0.8), center, 0.57)

	return st.commit()


func _gerar_barril() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings_spec := [
		[0.0,  0.24],
		[0.24, 0.29],
		[0.58, 0.29],
		[0.82, 0.24],
	]
	var sides := 8
	var rings: Array = []
	for r in rings_spec:
		var ring: Array[Vector3] = []
		for k in range(sides):
			var ang := float(k) / float(sides) * TAU
			ring.append(Vector3(cos(ang) * r[1], r[0], sin(ang) * r[1]))
		rings.append(ring)

	var center := Vector3(0.0, 0.41, 0.0)
	for i in range(rings.size() - 1):
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		for k in range(sides):
			var nk := (k + 1) % sides
			_add_quad_flat(st, r0[k], r0[nk], r1[nk], r1[k], Vector2(float(k)/sides, 1.0), Vector2(float(k+1)/sides, 1.0), Vector2(float(k+1)/sides, 0.0), Vector2(float(k)/sides, 0.0), center, 0.82)

	var r_top: Array = rings[3]
	var r_bot: Array = rings[0]
	for k in range(sides):
		var nk := (k + 1) % sides
		_add_tri_flat(st, Vector3(0, 0.82, 0), r_top[nk], r_top[k], Vector2(0.5, 0.5), Vector2(0.8, 0.2), Vector2(0.2, 0.2), center, 0.82)
		_add_tri_flat(st, Vector3(0, 0.0, 0), r_bot[k], r_bot[nk], Vector2(0.5, 0.5), Vector2(0.2, 0.8), Vector2(0.8, 0.8), center, 0.82)
	return st.commit()


func _gerar_caixote() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.0, 0.25, 0.0), Vector3(0.56, 0.50, 0.56), Vector3.ZERO, Color(0.88, 0.85, 0.78))
	return st.commit()


func _gerar_balde() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 8
	var r_bot: Array[Vector3] = []
	var r_top: Array[Vector3] = []
	for k in range(sides):
		var ang := float(k) / float(sides) * TAU
		r_bot.append(Vector3(cos(ang) * 0.12, 0.0, sin(ang) * 0.12))
		r_top.append(Vector3(cos(ang) * 0.16, 0.29, sin(ang) * 0.16))
	var center := Vector3(0.0, 0.145, 0.0)
	for k in range(sides):
		var nk := (k + 1) % sides
		_add_quad_flat(st, r_bot[k], r_bot[nk], r_top[nk], r_top[k], Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), center, 0.29)
		_add_tri_flat(st, Vector3(0, 0.27, 0), r_top[nk], r_top[k], Vector2(0.5, 0.5), Vector2(0.8, 0.2), Vector2(0.2, 0.2), center, 0.29)
		_add_tri_flat(st, Vector3(0, 0.0, 0), r_bot[k], r_bot[nk], Vector2(0.5, 0.5), Vector2(0.2, 0.8), Vector2(0.8, 0.8), center, 0.29)
	return st.commit()


func _gerar_ancinho() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Cabo longo encostado e travessa com dentes
	_add_box(st, Vector3(0.0, 0.72, 0.0), Vector3(0.04, 1.38, 0.04), Vector3.ZERO, Color(0.82, 0.78, 0.72))
	_add_box(st, Vector3(0.0, 0.06, 0.0), Vector3(0.42, 0.04, 0.04), Vector3.ZERO, Color(0.70, 0.66, 0.60))
	for x in [-0.18, -0.09, 0.0, 0.09, 0.18]:
		_add_box(st, Vector3(x, 0.03, 0.05), Vector3(0.02, 0.02, 0.10), Vector3.ZERO, Color(0.55, 0.52, 0.48))
	return st.commit()


func _gerar_lampiao() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Haste pendurada do teto + chapéu e base do lampião (em torno da origem do nó)
	_add_box(st, Vector3(0.0, 0.28, 0.0), Vector3(0.03, 0.50, 0.03), Vector3.ZERO, Color(0.45, 0.42, 0.40))
	_add_box(st, Vector3(0.0, 0.06, 0.0), Vector3(0.24, 0.04, 0.24), Vector3.ZERO, Color(0.55, 0.52, 0.48))
	_add_box(st, Vector3(0.0, -0.14, 0.0), Vector3(0.18, 0.06, 0.18), Vector3.ZERO, Color(0.50, 0.48, 0.45))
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
		[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4],
	]
	for f in faces:
		_add_quad_flat(st, pts[f[0]], pts[f[1]], pts[f[2]], pts[f[3]], Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), center, maxf(size.y, 0.1), color_top)


func _add_quad_flat(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2,
	center: Vector3, alt_ref: float, cor_topo: Color = Color(0.95, 0.92, 0.88)
) -> void:
	_add_tri_flat(st, p0, p2, p1, uv0, uv2, uv1, center, alt_ref, cor_topo)
	_add_tri_flat(st, p0, p3, p2, uv0, uv3, uv2, center, alt_ref, cor_topo)


func _add_tri_flat(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3,
	uva: Vector2, uvb: Vector2, uvc: Vector2,
	center: Vector3, alt_ref: float, cor_topo: Color = Color(0.95, 0.92, 0.88)
) -> void:
	var normal := (a - b).cross(c - b).normalized()
	var fc := (a + b + c) / 3.0
	if normal.dot(fc - center) < 0.0:
		var tmp := b
		b = c
		c = tmp
		var tuv := uvb
		uvb = uvc
		uvc = tuv
		normal = (a - b).cross(c - b).normalized()
	var pts := [a, b, c]
	var uvs := [uva, uvb, uvc]
	var cor_base := cor_topo * Color(0.62, 0.60, 0.56)
	for i in range(3):
		var p: Vector3 = pts[i]
		var t_h := clampf(p.y / maxf(alt_ref, 0.05), 0.0, 1.0)
		st.set_normal(normal)
		st.set_color(cor_base.lerp(cor_topo, t_h))
		st.set_uv(uvs[i])
		st.add_vertex(p)
