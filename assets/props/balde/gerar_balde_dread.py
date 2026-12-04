"""Gera Balde Rural Antigo de Zinco Enferrujado low-poly estilo Dread Fields / PS1-PS2 para Godot 4 (Delusio).

Hierarquia exportada em `balde_dread_fields.glb`:
- Balde_Corpo (origem no centro da base inferior em y=0, altura 0.30m, boca ~0.30m, base ~0.23m)
  - Balde_Alca (pivô exato no eixo horizontal entre as duas argolas laterais, z=0.302m no Blender)
  - Balde_Agua (disco plano interno próximo à borda superior para exibir água turva quando cheio)

Gera automaticamente na pasta do script:
- tex_balde_dread.png (256x256 px)
- tex_agua_balde_dread.png (256x256 px)
- balde_dread_fields.glb
- balde_dread_fields.blend

Uso no Blender (CLI):
    blender --background --python gerar_balde_dread.py
Ou com Flatpak:
    flatpak run org.blender.Blender --background --python gerar_balde_dread.py
"""

from __future__ import annotations

import math
import os
import random

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector


def _obter_pasta_saida() -> str:
    try:
        return os.path.dirname(os.path.abspath(__file__))
    except NameError:
        blend_dir = os.path.dirname(bpy.data.filepath) if bpy.data.filepath else ""
        return blend_dir or os.getcwd()


PASTA_SAIDA = _obter_pasta_saida()


# ---------------------------------------------------------------------------
# Utilitários de cena e ruído procedural (NumPy)
# ---------------------------------------------------------------------------

def _limpar_cena() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _hash_3d(ix: np.ndarray, iy: np.ndarray, iz: np.ndarray, seed: int) -> np.ndarray:
    n = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 1597334677) & 0x7FFFFFFF
    n = (n ^ (n >> 13)) * 1274126177
    n = (n ^ (n >> 16)) & 0x7FFFFFFF
    return n.astype(np.float32) / 2147483647.0


def _noise_3d(x: np.ndarray, y: np.ndarray, z: np.ndarray, seed: int) -> np.ndarray:
    x0 = np.floor(x).astype(np.int64)
    y0 = np.floor(y).astype(np.int64)
    z0 = np.floor(z).astype(np.int64)
    tx = x - np.floor(x)
    ty = y - np.floor(y)
    tz = z - np.floor(z)
    tx = tx * tx * (3.0 - 2.0 * tx)
    ty = ty * ty * (3.0 - 2.0 * ty)
    tz = tz * tz * (3.0 - 2.0 * tz)

    c000 = _hash_3d(x0, y0, z0, seed)
    c100 = _hash_3d(x0 + 1, y0, z0, seed)
    c010 = _hash_3d(x0, y0 + 1, z0, seed)
    c110 = _hash_3d(x0 + 1, y0 + 1, z0, seed)
    c001 = _hash_3d(x0, y0, z0 + 1, seed)
    c101 = _hash_3d(x0 + 1, y0, z0 + 1, seed)
    c011 = _hash_3d(x0, y0 + 1, z0 + 1, seed)
    c111 = _hash_3d(x0 + 1, y0 + 1, z0 + 1, seed)

    x00 = c000 * (1.0 - tx) + c100 * tx
    x10 = c010 * (1.0 - tx) + c110 * tx
    x01 = c001 * (1.0 - tx) + c101 * tx
    x11 = c011 * (1.0 - tx) + c111 * tx

    y0_i = x00 * (1.0 - ty) + x10 * ty
    y1_i = x01 * (1.0 - ty) + x11 * ty
    return np.clip(y0_i * (1.0 - tz) + y1_i * tz, 0.0, 1.0)


def _fbm_2d(h: int, w: int, octaves: tuple[int, ...], weights: tuple[float, ...], seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    yy = np.linspace(0.0, 1.0, h, endpoint=False, dtype=np.float32)[:, None]
    xx = np.linspace(0.0, 1.0, w, endpoint=False, dtype=np.float32)[None, :]
    for res, weight in zip(octaves, weights):
        grid = rng.random((res, res), dtype=np.float32)
        fx = xx * res
        fy = yy * res
        x0 = np.floor(fx).astype(np.int32) % res
        y0 = np.floor(fy).astype(np.int32) % res
        x1 = (x0 + 1) % res
        y1 = (y0 + 1) % res
        tx = fx - np.floor(fx)
        ty = fy - np.floor(fy)
        tx = tx * tx * (3.0 - 2.0 * tx)
        ty = ty * ty * (3.0 - 2.0 * ty)
        interp = (
            (grid[y0, x0] * (1.0 - tx) + grid[y0, x1] * tx) * (1.0 - ty)
            + (grid[y1, x0] * (1.0 - tx) + grid[y1, x1] * tx) * ty
        )
        acc += interp * weight
    acc /= sum(weights)
    return np.clip(acc, 0.0, 1.0)


def _quantize_ps1(arr: np.ndarray, levels: int = 31) -> np.ndarray:
    return np.round(np.clip(arr, 0.0, 1.0) * levels) / levels


def _salvar_imagem_rgba(nome: str, rgba: np.ndarray, caminho: str) -> str:
    h, w, _ = rgba.shape
    img = bpy.data.images.new(name=nome, width=w, height=h, alpha=True)
    # Blender armazena pixels bottom-up; flip vertical para alinhar UV (v=0 em baixo)
    img.pixels.foreach_set(np.flipud(rgba).ravel().astype(np.float32))
    img.filepath_raw = caminho
    img.file_format = "PNG"
    img.save()
    return caminho


# ---------------------------------------------------------------------------
# Helpers de BMesh, UV e Finalização
# ---------------------------------------------------------------------------

def _aplicar_flat_shading(obj: bpy.types.Object) -> None:
    for poly in obj.data.polygons:
        poly.use_smooth = False


def _finalizar_objeto_mesh(
    bm: bmesh.types.BMesh,
    nome: str,
    materiais: list[bpy.types.Material],
    triangulate: bool = True,
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if triangulate:
        bmesh.ops.triangulate(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(nome + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(nome, mesh)
    bpy.context.collection.objects.link(obj)
    for mat in materiais:
        obj.data.materials.append(mat)
    _aplicar_flat_shading(obj)
    return obj


def _smart_uv_na_regiao(obj: bpy.types.Object, u_min: float, u_max: float, v_min: float, v_max: float) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.03)
    bpy.ops.object.mode_set(mode="OBJECT")

    uv_layer = obj.data.uv_layers.active
    if uv_layer is None:
        return
    uvs = uv_layer.data
    min_u = min(d.uv.x for d in uvs)
    max_u = max(d.uv.x for d in uvs)
    min_v = min(d.uv.y for d in uvs)
    max_v = max(d.uv.y for d in uvs)
    du = max(max_u - min_u, 1e-5)
    dv = max(max_v - min_v, 1e-5)
    for d in uvs:
        nu = (d.uv.x - min_u) / du
        nv = (d.uv.y - min_v) / dv
        d.uv.x = u_min + nu * (u_max - u_min)
        d.uv.y = v_min + nv * (v_max - v_min)


def _add_prism_between(
    bm: bmesh.types.BMesh,
    p0: Vector,
    p1: Vector,
    r_start: float,
    r_end: float,
    sides: int = 4,
    cap_start: bool = True,
    cap_end: bool = True,
    mat_index: int = 0,
) -> None:
    axis = p1 - p0
    if axis.length < 1e-6:
        return
    z_dir = axis.normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(z_dir.z) < 0.9 else Vector((0.0, 1.0, 0.0))
    x_dir = ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()

    ring0, ring1 = [], []
    for i in range(sides):
        ang = (i / sides) * 2.0 * math.pi + (math.pi * 0.25 if sides == 4 else 0.0)
        ca, sa = math.cos(ang), math.sin(ang)
        ring0.append(bm.verts.new(p0 + (x_dir * ca + y_dir * sa) * r_start))
        ring1.append(bm.verts.new(p1 + (x_dir * ca + y_dir * sa) * r_end))

    for i in range(sides):
        nxt = (i + 1) % sides
        f = bm.faces.new((ring0[i], ring0[nxt], ring1[nxt], ring1[i]))
        f.material_index = mat_index
    if cap_start:
        bm.faces.new(list(reversed(ring0))).material_index = mat_index
    if cap_end:
        bm.faces.new(ring1).material_index = mat_index


# ---------------------------------------------------------------------------
# Modelagem das 3 Peças Hierárquicas
# ---------------------------------------------------------------------------

def criar_balde_corpo(mat_balde: bpy.types.Material) -> bpy.types.Object:
    """Balde_Corpo: cone invertido de 10 lados, espessura real (~0.015m), borda reforçada,
    fundo interno recuado e 2 orelhas/argolas laterais no topo. Pivô em (0, 0, 0) na base."""
    bm = bmesh.new()
    rng = random.Random(4201)

    lados = 10
    h_total = 0.300
    r_base = 0.115        # diâmetro base = 0.23m
    r_boca = 0.150        # diâmetro boca = 0.30m
    esp = 0.015           # espessura real da parede
    z_borda_inf = 0.282   # início do rebordo superior reforçado
    r_borda_out = 0.155   # rebordo levemente alargado
    z_fundo_int = 0.024   # fundo interno recuado

    # Amassado localizado em um dos lados (+Y) + leve irregularidade de uso
    def _anel(z: float, r: float, plano_base: bool = False, dent_mult: float = 1.0) -> list[bmesh.types.BMVert]:
        pts = []
        for i in range(lados):
            ang = (i / lados) * 2.0 * math.pi
            ca, sa = math.cos(ang), math.sin(ang)
            jitter_r = rng.uniform(-0.0028, 0.0028)
            # Amassado sutil na lateral (ang ~ pi/2, lado +Y) no meio/topo do balde
            dent = 0.0
            if not plano_base:
                alinhamento_dent = max(0.0, math.cos(ang - 1.25))
                if alinhamento_dent > 0.72 and 0.10 < z < 0.27:
                    dent = -0.009 * dent_mult * ((alinhamento_dent - 0.72) / 0.28)
            rr = r + jitter_r + dent
            zz = z if plano_base else z + rng.uniform(-0.0018, 0.0018)
            pts.append(bm.verts.new((ca * rr, sa * rr, zz)))
        return pts

    ext_base = _anel(0.0, r_base, plano_base=True)
    ext_borda_inf = _anel(z_borda_inf, r_boca - 0.004)
    ext_borda_sup = _anel(h_total, r_borda_out)
    int_borda_sup = _anel(h_total, r_borda_out - esp)
    int_fundo = _anel(z_fundo_int, r_base - esp, dent_mult=0.5)

    # Paredes externas, rebordo reforçado, lábio superior e paredes internas
    for i in range(lados):
        nxt = (i + 1) % lados
        bm.faces.new((ext_base[i], ext_base[nxt], ext_borda_inf[nxt], ext_borda_inf[i]))
        bm.faces.new((ext_borda_inf[i], ext_borda_inf[nxt], ext_borda_sup[nxt], ext_borda_sup[i]))
        bm.faces.new((ext_borda_sup[i], ext_borda_sup[nxt], int_borda_sup[nxt], int_borda_sup[i]))
        bm.faces.new((int_borda_sup[i], int_borda_sup[nxt], int_fundo[nxt], int_fundo[i]))

    # Fundo externo e fundo interno recuado
    bm.faces.new(list(reversed(ext_base)))
    bm.faces.new(int_fundo)

    # Duas pequenas orelhas/argolas laterais no topo (X = -0.153 e X = +0.153, eixo da alça em Z = 0.304)
    for sx in (-1.0, 1.0):
        _add_prism_between(
            bm,
            Vector((sx * 0.152, 0.0, 0.274)),
            Vector((sx * 0.156, 0.0, 0.316)),
            r_start=0.014,
            r_end=0.011,
            sides=4,
            cap_start=True,
            cap_end=True,
        )

    obj = _finalizar_objeto_mesh(bm, "Balde_Corpo", [mat_balde], triangulate=True)
    _smart_uv_na_regiao(obj, 0.02, 0.76, 0.02, 0.98)
    return obj


def criar_balde_alca(pai: bpy.types.Object, mat_balde: bpy.types.Material) -> bpy.types.Object:
    """Balde_Alca: arco fino de ferro enferrujado (7 segmentos), pivô exato nas argolas laterais (0, 0, 0.304)."""
    bm = bmesh.new()

    pivot_z = 0.304
    num_segs = 7  # dentro de 6 a 8 segmentos
    rx = 0.160    # largura do arco encaixando nas duas argolas (+-0.156)
    rz = 0.168    # altura do arco acima do pivô

    pontos_arco: list[Vector] = []
    for i in range(num_segs + 1):
        # Ângulo de pi (esquerda -X) até 0 (direita +X) passando pelo topo (+Z local)
        t = i / float(num_segs)
        ang = math.pi * (1.0 - t)
        x = math.cos(ang) * rx
        z = math.sin(ang) * rz
        # Leve achatamento na pega superior para parecer arame dobrado à mão
        if 0.32 < t < 0.68:
            z -= 0.008
        pontos_arco.append(Vector((x, 0.0, z)))

    # Construir tubo contínuo com anéis de 4 lados ao longo do arco (sem faces internas extras)
    sides = 4
    r_arame = 0.0065
    aneis: list[list[bmesh.types.BMVert]] = []
    for idx, pt in enumerate(pontos_arco):
        if idx == 0:
            tangent = (pontos_arco[1] - pontos_arco[0]).normalized()
        elif idx == len(pontos_arco) - 1:
            tangent = (pontos_arco[-1] - pontos_arco[-2]).normalized()
        else:
            tangent = (pontos_arco[idx + 1] - pontos_arco[idx - 1]).normalized()

        y_dir = Vector((0.0, 1.0, 0.0))
        x_dir = y_dir.cross(tangent).normalized()

        ring: list[bmesh.types.BMVert] = []
        for s in range(sides):
            a = (s / sides) * 2.0 * math.pi + math.pi * 0.25
            offset = (x_dir * math.cos(a) + y_dir * math.sin(a)) * r_arame
            ring.append(bm.verts.new(pt + offset))
        aneis.append(ring)

    for idx in range(len(aneis) - 1):
        r0 = aneis[idx]
        r1 = aneis[idx + 1]
        for s in range(sides):
            ns = (s + 1) % sides
            bm.faces.new((r0[s], r0[ns], r1[ns], r1[s]))

    bm.faces.new(list(reversed(aneis[0])))
    bm.faces.new(aneis[-1])

    obj = _finalizar_objeto_mesh(bm, "Balde_Alca", [mat_balde], triangulate=True)
    _smart_uv_na_regiao(obj, 0.79, 0.98, 0.02, 0.98)
    obj.location = Vector((0.0, 0.0, pivot_z))
    obj.parent = pai
    return obj


def criar_balde_agua(pai: bpy.types.Object, mat_agua: bpy.types.Material) -> bpy.types.Object:
    """Balde_Agua: disco plano interno próximo à borda superior para exibir água turva."""
    bm = bmesh.new()

    lados = 10
    z_agua = 0.242
    # Raio da parede interna em z=0.242 interpolado entre z=0.024 (r=0.100) e z=0.300 (r=0.140)
    t_h = (z_agua - 0.024) / (0.300 - 0.024)
    r_agua = 0.100 + (0.140 - 0.100) * t_h - 0.002

    uv_layer = bm.loops.layers.uv.new("UVMap")
    v_centro = bm.verts.new((0.0, 0.0, 0.0))
    borda: list[bmesh.types.BMVert] = []
    for i in range(lados):
        ang = (i / lados) * 2.0 * math.pi
        borda.append(bm.verts.new((math.cos(ang) * r_agua, math.sin(ang) * r_agua, 0.0)))

    for i in range(lados):
        nxt = (i + 1) % lados
        f = bm.faces.new((v_centro, borda[i], borda[nxt]))
        for loop in f.loops:
            vx, vy, _ = loop.vert.co
            u = 0.5 + (vx / (r_agua * 2.0)) * 0.92
            v = 0.5 + (vy / (r_agua * 2.0)) * 0.92
            loop[uv_layer].uv = (u, v)

    obj = _finalizar_objeto_mesh(bm, "Balde_Agua", [mat_agua], triangulate=False)
    obj.location = Vector((0.0, 0.0, z_agua))
    obj.parent = pai
    return obj


# ---------------------------------------------------------------------------
# Geração das Texturas Retrô 256x256 px (Dread Fields / PS1-PS2)
# ---------------------------------------------------------------------------

def _avaliar_metal_balde_3d(px: np.ndarray, py: np.ndarray, pz: np.ndarray, eh_alca: bool) -> np.ndarray:
    """Metal galvanizado antigo (cinza-chumbo sujo), ferrugem marrom-alaranjada e barro seco no fundo."""
    ang = np.arctan2(py, px)
    seam_dist = np.abs(ang)

    # Zinco galvanizado riscado + manchas
    zinco_n = _noise_3d(px * 24.0, py * 24.0, pz * 24.0, seed=5101)
    risco_v = _noise_3d(px * 48.0, py * 48.0, pz * 10.0, seed=5102)
    ferrugem_n = _noise_3d(px * 11.0 + 3.1, py * 11.0 - 1.7, pz * 13.0, seed=5103)
    ferrugem_det = _noise_3d(px * 32.0, py * 32.0, pz * 32.0, seed=5104)
    barro_n = _noise_3d(px * 18.0, py * 18.0, pz * 18.0, seed=5105)
    grao = _noise_3d(px * 95.0, py * 95.0, pz * 95.0, seed=5106)

    # Cinza-chumbo sujo base
    lum_zinco = 0.21 + 0.09 * zinco_n + 0.05 * risco_v
    r = lum_zinco * 0.96
    g = lum_zinco * 0.98
    b = lum_zinco * 1.00

    # Ferrugem pesada marrom-alaranjada (mais intensa nas bordas, costura lateral, orelhas e alça)
    fator_borda = np.clip((pz - 0.255) / 0.05, 0.0, 1.0) * 0.45
    fator_costura = np.clip(1.0 - seam_dist / 0.25, 0.0, 1.0) * 0.35
    fator_alca = 0.42 if eh_alca else 0.0
    campo_ferrugem = ferrugem_n * 0.65 + ferrugem_det * 0.35 + fator_borda + fator_costura + fator_alca
    rust_mask = np.clip((campo_ferrugem - 0.48) * 2.4, 0.0, 0.92)

    rust_r = 0.34 + 0.14 * ferrugem_det
    rust_g = 0.15 + 0.07 * ferrugem_det
    rust_b = 0.06 + 0.03 * ferrugem_det

    r = r * (1.0 - rust_mask) + rust_r * rust_mask
    g = g * (1.0 - rust_mask) + rust_g * rust_mask
    b = b * (1.0 - rust_mask) + rust_b * rust_mask

    # Barro seco pesado no fundo externo e interno (pz < 0.09m)
    if not eh_alca:
        fator_altura_barro = np.clip((0.095 - pz) / 0.075, 0.0, 1.0)
        mud_mask = np.clip(fator_altura_barro * (0.45 + 0.75 * barro_n), 0.0, 0.88)
        mud_r = 0.18 + 0.05 * barro_n
        mud_g = 0.14 + 0.04 * barro_n
        mud_b = 0.09 + 0.03 * barro_n
        r = r * (1.0 - mud_mask) + mud_r * mud_mask
        g = g * (1.0 - mud_mask) + mud_g * mud_mask
        b = b * (1.0 - mud_mask) + mud_b * mud_mask

    # Granulação retrô PS1/PS2 + quantização
    grain_s = (grao - 0.5) * 0.075
    rgb = np.stack([r + grain_s, g + grain_s, b + grain_s], axis=-1)
    return _quantize_ps1(np.clip(rgb, 0.025, 0.68), levels=31)


def gerar_textura_balde_dread(objetos: list[tuple[bpy.types.Object, bool]], caminho: str) -> str:
    """Faz bake procedural 3D direto nas UVs de Balde_Corpo e Balde_Alca para tex_balde_dread.png (256x256)."""
    tam = 256
    img_rgb = np.full((tam, tam, 3), np.array([0.18, 0.17, 0.16], dtype=np.float32), dtype=np.float32)
    mask_ilhas = np.zeros((tam, tam), dtype=bool)

    for obj, eh_alca in objetos:
        mesh = obj.data
        uv_layer = mesh.uv_layers.active.data
        mesh.calc_loop_triangles()

        for tri in mesh.loop_triangles:
            uvs = [uv_layer[li].uv for li in tri.loops]
            pos = [obj.matrix_world @ mesh.vertices[vi].co for vi in tri.vertices]

            u0, v0 = uvs[0].x * (tam - 1), (1.0 - uvs[0].y) * (tam - 1)
            u1, v1 = uvs[1].x * (tam - 1), (1.0 - uvs[1].y) * (tam - 1)
            u2, v2 = uvs[2].x * (tam - 1), (1.0 - uvs[2].y) * (tam - 1)

            xmin = max(0, int(math.floor(min(u0, u1, u2))) - 1)
            xmax = min(tam - 1, int(math.ceil(max(u0, u1, u2))) + 1)
            ymin = max(0, int(math.floor(min(v0, v1, v2))) - 1)
            ymax = min(tam - 1, int(math.ceil(max(v0, v1, v2))) + 1)
            if xmax < xmin or ymax < ymin:
                continue

            denom = (v1 - v2) * (u0 - u2) + (u2 - u1) * (v0 - v2)
            if abs(denom) < 1e-6:
                continue

            xs = np.arange(xmin, xmax + 1, dtype=np.float32)
            ys = np.arange(ymin, ymax + 1, dtype=np.float32)
            gx, gy = np.meshgrid(xs, ys)

            w0 = ((v1 - v2) * (gx - u2) + (u2 - u1) * (gy - v2)) / denom
            w1 = ((v2 - v0) * (gx - u2) + (u0 - u2) * (gy - v2)) / denom
            w2 = 1.0 - w0 - w1

            inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
            if not np.any(inside):
                continue

            b0 = np.clip(w0[inside], 0.0, 1.0)
            b1 = np.clip(w1[inside], 0.0, 1.0)
            b2 = np.clip(w2[inside], 0.0, 1.0)
            bsum = np.maximum(b0 + b1 + b2, 1e-6)
            b0 /= bsum
            b1 /= bsum
            b2 /= bsum

            px = b0 * pos[0].x + b1 * pos[1].x + b2 * pos[2].x
            py = b0 * pos[0].y + b1 * pos[1].y + b2 * pos[2].y
            pz = b0 * pos[0].z + b1 * pos[1].z + b2 * pos[2].z

            rgb_tri = _avaliar_metal_balde_3d(px, py, pz, eh_alca)
            sub_img = img_rgb[ymin : ymax + 1, xmin : xmax + 1]
            sub_mask = mask_ilhas[ymin : ymax + 1, xmin : xmax + 1]
            sub_img[inside] = rgb_tri
            sub_mask[inside] = True

    # Dilatação de 4px para evitar costuras nas ilhas de UV
    for _ in range(4):
        novo_rgb = img_rgb.copy()
        novo_mask = mask_ilhas.copy()
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            sm = np.roll(mask_ilhas, shift=(dy, dx), axis=(0, 1))
            sc = np.roll(img_rgb, shift=(dy, dx), axis=(0, 1))
            fill = (~novo_mask) & sm
            novo_rgb[fill] = sc[fill]
            novo_mask |= fill
        img_rgb = novo_rgb
        mask_ilhas = novo_mask

    rgba = np.concatenate([img_rgb, np.ones((tam, tam, 1), dtype=np.float32)], axis=-1)
    return _salvar_imagem_rgba("tex_balde_dread", rgba, caminho)


def gerar_textura_agua_balde_dread(caminho: str) -> str:
    """Superfície de água escura e turva (verde-lodo / cinza-escuro opaco) 256x256 px."""
    tam = 256
    rng = np.random.default_rng(5201)
    yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
    u = xx / tam - 0.5
    v = yy / tam - 0.5
    dist = np.sqrt(u * u + v * v)

    lodo = _fbm_2d(tam, tam, (4, 12, 32, 64), (0.40, 0.30, 0.20, 0.10), seed=5202)
    ondinha = np.sin(dist * 38.0 + lodo * 3.2) * 0.5 + 0.5
    espuma_suja = np.clip((lodo - 0.62) * 2.5, 0.0, 0.45)
    grao = rng.normal(0.0, 0.014, (tam, tam)).astype(np.float32)

    lum = 0.055 + 0.045 * lodo + 0.018 * ondinha + 0.03 * espuma_suja + grao
    vinheta = np.clip(1.18 - dist * 1.45, 0.35, 1.0)
    r = lum * 0.68 * vinheta
    g = lum * 1.10 * vinheta
    b = lum * 0.74 * vinheta

    rgb = _quantize_ps1(np.stack([r, g, b], axis=-1), levels=31)
    rgba = np.concatenate([np.clip(rgb, 0.015, 0.24), np.ones((tam, tam, 1), dtype=np.float32)], axis=-1)
    return _salvar_imagem_rgba("tex_agua_balde_dread", rgba, caminho)


# ---------------------------------------------------------------------------
# Materiais Dread Fields (Closest, Roughness = 1.0, Specular = 0.0)
# ---------------------------------------------------------------------------

def _criar_material_dread(nome: str, caminho_textura: str | None = None) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=nome)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()

    out = nodes.new("ShaderNodeOutputMaterial")
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 1.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
    elif "Specular" in bsdf.inputs:
        bsdf.inputs["Specular"].default_value = 0.0

    if caminho_textura:
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(caminho_textura, check_existing=True)
        tex.interpolation = "Closest"
        links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def _vincular_textura_material(mat: bpy.types.Material, caminho_textura: str) -> None:
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(caminho_textura, check_existing=True)
    tex.interpolation = "Closest"
    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])


# ---------------------------------------------------------------------------
# Exportação e Relatório
# ---------------------------------------------------------------------------

def _contar_triangulos(obj: bpy.types.Object) -> int:
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def _aplicar_escala_rotacao(objetos: list[bpy.types.Object]) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objetos:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objetos[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)


def _exportar_glb(objetos: list[bpy.types.Object], caminho_glb: str) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objetos:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objetos[0]
    bpy.ops.export_scene.gltf(
        filepath=caminho_glb,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_image_format="AUTO",
    )


def main() -> None:
    os.makedirs(PASTA_SAIDA, exist_ok=True)
    _limpar_cena()

    tex_balde_path = os.path.join(PASTA_SAIDA, "tex_balde_dread.png")
    tex_agua_path = os.path.join(PASTA_SAIDA, "tex_agua_balde_dread.png")
    glb_path = os.path.join(PASTA_SAIDA, "balde_dread_fields.glb")
    blend_path = os.path.join(PASTA_SAIDA, "balde_dread_fields.blend")

    # 1. Gerar textura da água turva e criar materiais base
    gerar_textura_agua_balde_dread(tex_agua_path)
    mat_balde = _criar_material_dread("Mat_Balde_Zinco_Dread")
    mat_agua = _criar_material_dread("Mat_Agua_Balde_Dread", tex_agua_path)

    # 2. Modelar hierarquia (Balde_Corpo -> Balde_Alca, Balde_Agua)
    balde_corpo = criar_balde_corpo(mat_balde)
    balde_alca = criar_balde_alca(balde_corpo, mat_balde)
    balde_agua = criar_balde_agua(balde_corpo, mat_agua)

    bpy.context.view_layer.update()

    # 3. Bake 3D da textura de zinco enferrujado + barro no fundo nas UVs reais
    gerar_textura_balde_dread([(balde_corpo, False), (balde_alca, True)], tex_balde_path)
    _vincular_textura_material(mat_balde, tex_balde_path)

    todos = [balde_corpo, balde_alca, balde_agua]
    _aplicar_escala_rotacao(todos)

    # 4. Relatório de contagem de triângulos e dimensões
    total_tris = 0
    print("\n=== RELATORIO BALDE DREAD FIELDS ===")
    for obj in todos:
        tris = _contar_triangulos(obj)
        total_tris += tris
        pai_nome = obj.parent.name if obj.parent else "RAIZ"
        print(
            f" - {obj.name:14s} | pai: {pai_nome:12s} | tris: {tris:3d} "
            f"| scale: {tuple(round(s, 3) for s in obj.scale)} | loc: {tuple(round(c, 3) for c in obj.location)}"
        )
    print(f" TOTAL TRIANGULOS: {total_tris} (meta: 120-260)")

    # 5. Exportar GLB e salvar .blend
    _exportar_glb(todos, glb_path)
    print(f" GLB exportado: {glb_path}")

    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f" BLEND salvo  : {blend_path}\n")


if __name__ == "__main__":
    main()
