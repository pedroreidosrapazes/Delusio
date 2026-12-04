"""Gera Poço de Água Rural Antigo low-poly estilo Dread Fields / PS2 para Godot 4 (Delusio).

Cria a hierarquia completa (Poco_Estrutura + filhos Poco_Sarilho_Manivela e
Poco_Balde_Corda), gera 4 texturas procedurais granuladas e dessaturadas na
pasta do script e exporta `poco_dread_fields.glb` (entre 300 e 650 triângulos).

Uso no Blender (CLI):
    blender --background --python gerar_poco_dread.py
Ou com Flatpak:
    flatpak run org.blender.Blender --background --python gerar_poco_dread.py
"""

from __future__ import annotations

import math
import os
import random

import bpy
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Vector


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


def _fbm_2d(h: int, w: int, octaves: tuple[int, ...], weights: tuple[float, ...], seed: int) -> np.ndarray:
    """Gera ruído fractal 2D tileable (0..1) via interpolação bilinear em NumPy."""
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

        c00 = grid[y0, x0]
        c10 = grid[y0, x1]
        c01 = grid[y1, x0]
        c11 = grid[y1, x1]
        interp = (c00 * (1.0 - tx) + c10 * tx) * (1.0 - ty) + (c01 * (1.0 - tx) + c11 * tx) * ty
        acc += interp * weight

    acc /= sum(weights)
    return np.clip(acc, 0.0, 1.0)


def _hash_3d(ix: np.ndarray, iy: np.ndarray, iz: np.ndarray, seed: int) -> np.ndarray:
    """Hash determinístico 3D vetorizado para ruído espacial contínuo."""
    n = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 1597334677) & 0x7FFFFFFF
    n = (n ^ (n >> 13)) * 1274126177
    n = (n ^ (n >> 16)) & 0x7FFFFFFF
    return n.astype(np.float32) / 2147483647.0


def _noise_3d(x: np.ndarray, y: np.ndarray, z: np.ndarray, seed: int) -> np.ndarray:
    """Value noise 3D vetorizado (0..1) para texturização contínua na alvenaria."""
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

    c00 = c000 * (1.0 - tx) + c100 * tx
    c10 = c010 * (1.0 - tx) + c110 * tx
    c01 = c001 * (1.0 - tx) + c101 * tx
    c11 = c011 * (1.0 - tx) + c111 * tx
    c0 = c00 * (1.0 - ty) + c10 * ty
    c1 = c01 * (1.0 - ty) + c11 * ty
    return c0 * (1.0 - tz) + c1 * tz


def _salvar_imagem_rgba(nome: str, rgba: np.ndarray, caminho: str) -> str:
    """Salva array float32 (H, W, 4) no intervalo 0..1 como PNG via bpy.data.images."""
    h, w, _ = rgba.shape
    img = bpy.data.images.new(nome, width=w, height=h, alpha=True)
    img.pixels.foreach_set(np.clip(rgba, 0.0, 1.0).astype(np.float32).ravel())
    img.filepath_raw = caminho
    img.file_format = "PNG"
    img.save()
    return caminho


# ---------------------------------------------------------------------------
# Geração das 4 texturas retrô (256x256 / 512x512)
# ---------------------------------------------------------------------------

def _gerar_textura_madeira_poco(caminho: str) -> str:
    """Madeira velha rachada, cinza-amarronzada e apodrecida pelo tempo (256x256)."""
    tam = 256
    rng = np.random.default_rng(7101)
    yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
    u = xx / tam
    v = yy / tam

    num_tabuas = 4
    tabua_idx = np.floor(v * num_tabuas)
    tabua_v = (v * num_tabuas) - tabua_idx
    junta = (tabua_v < 0.045) | (tabua_v > 0.965)

    onda = _fbm_2d(tam, tam, (4, 8, 24), (0.5, 0.35, 0.15), seed=7102)
    veios = np.sin((tabua_v * 14.0 + onda * 2.8) * math.pi) * 0.5 + 0.5
    rachaduras = _fbm_2d(tam, tam, (8, 32, 64), (0.2, 0.45, 0.35), seed=7103)
    fenda = (rachaduras < 0.24) & (np.abs(veios - 0.5) < 0.24)

    var_tabua = ((tabua_idx * 0.37) % 1.0) * 0.05
    grao = rng.normal(0.0, 0.028, (tam, tam)).astype(np.float32)
    podridao = _fbm_2d(tam, tam, (4, 12, 32), (0.55, 0.30, 0.15), seed=7104)

    lum = 0.17 + 0.07 * veios + 0.04 * onda - 0.06 * (1.0 - podridao) + var_tabua + grao
    # Tom marrom-acinzentado escuro apodrecido
    r = lum * 1.05
    g = lum * 0.88
    b = lum * 0.76

    # Escurecer fendas e juntas
    r = np.where(junta | fenda, lum * 0.38, r)
    g = np.where(junta | fenda, lum * 0.34, g)
    b = np.where(junta | fenda, lum * 0.30, b)

    rgba = np.stack([np.clip(r, 0.02, 0.48), np.clip(g, 0.02, 0.43), np.clip(b, 0.02, 0.38), np.ones_like(r)], axis=-1)
    return _salvar_imagem_rgba("tex_madeira_poco_dread", rgba, caminho)


def _gerar_textura_ferro_corda(caminho: str) -> str:
    """Atlas 256x256: metade esquerda metal enferrujado; metade direita corda encardida."""
    tam = 256
    rng = np.random.default_rng(7201)
    yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
    u = xx / tam
    v = yy / tam

    ferrugem_n = _fbm_2d(tam, tam, (6, 16, 48, 96), (0.35, 0.30, 0.22, 0.13), seed=7202)
    risco = _fbm_2d(tam, tam, (8, 32, 64), (0.25, 0.45, 0.30), seed=7203)
    grao_metal = rng.normal(0.0, 0.025, (tam, tam)).astype(np.float32)

    # Metade esquerda (u < 0.5): metal escuro + ferrugem marrom-alaranjada escura
    fator_ferrugem = np.clip((ferrugem_n - 0.36) * 2.2, 0.0, 1.0)
    metal_base = 0.12 + 0.06 * risco + grao_metal
    r_m = metal_base * (1.0 - fator_ferrugem) + (0.28 + 0.12 * ferrugem_n) * fator_ferrugem
    g_m = metal_base * (1.0 - fator_ferrugem) + (0.12 + 0.06 * ferrugem_n) * fator_ferrugem
    b_m = metal_base * (1.0 - fator_ferrugem) + (0.05 + 0.03 * ferrugem_n) * fator_ferrugem

    # Metade direita (u >= 0.5): fibra de corda torcida encardida
    u_corda = (u - 0.5) * 2.0
    torcao = np.sin((u_corda * 6.0 + v * 14.0) * math.pi) * 0.5 + 0.5
    fibra = _fbm_2d(tam, tam, (16, 48, 96), (0.35, 0.40, 0.25), seed=7204)
    sujeira = _fbm_2d(tam, tam, (4, 12), (0.6, 0.4), seed=7205)
    lum_c = (0.18 + 0.12 * torcao + 0.07 * fibra - 0.08 * (1.0 - sujeira) + grao_metal)
    r_c = lum_c * 1.06
    g_c = lum_c * 0.96
    b_c = lum_c * 0.76

    eh_corda = u >= 0.5
    r = np.where(eh_corda, r_c, r_m)
    g = np.where(eh_corda, g_c, g_m)
    b = np.where(eh_corda, b_c, b_m)

    rgba = np.stack([np.clip(r, 0.02, 0.52), np.clip(g, 0.02, 0.46), np.clip(b, 0.02, 0.38), np.ones_like(r)], axis=-1)
    return _salvar_imagem_rgba("tex_ferro_corda_dread", rgba, caminho)


def _gerar_textura_agua_escura(caminho: str) -> str:
    """Água interna quase preta com leve tom verde-lodo opaco (256x256)."""
    tam = 256
    rng = np.random.default_rng(7301)
    yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
    u = xx / tam - 0.5
    v = yy / tam - 0.5
    dist = np.sqrt(u * u + v * v)

    lodo = _fbm_2d(tam, tam, (4, 12, 32, 64), (0.4, 0.3, 0.2, 0.1), seed=7302)
    ondinha = np.sin(dist * 34.0 + lodo * 3.5) * 0.5 + 0.5
    grao = rng.normal(0.0, 0.012, (tam, tam)).astype(np.float32)

    lum = 0.032 + 0.030 * lodo + 0.012 * ondinha + grao
    # Escurece ainda mais nas bordas junto à parede do poço
    vinheta = np.clip(1.15 - dist * 1.4, 0.35, 1.0)
    r = lum * 0.65 * vinheta
    g = lum * 1.12 * vinheta
    b = lum * 0.72 * vinheta

    rgba = np.stack([np.clip(r, 0.01, 0.14), np.clip(g, 0.015, 0.18), np.clip(b, 0.01, 0.14), np.ones_like(r)], axis=-1)
    return _salvar_imagem_rgba("tex_agua_escura_dread", rgba, caminho)


def _avaliar_pedra_poco_3d(px: np.ndarray, py: np.ndarray, pz: np.ndarray, seed: int = 7401) -> np.ndarray:
    """Alvenaria cilíndrica irregular (cinza-chumbo/marrom) + musgo escuro pesado na base."""
    ang = np.arctan2(py, px)
    raio = np.sqrt(px * px + py * py)

    warp_z = _noise_3d(px * 4.2, py * 4.2, pz * 4.2, seed) - 0.5
    warp_a = _noise_3d(px * 3.6 + 9.0, py * 3.6, pz * 3.6, seed + 1) - 0.5

    altura_fiada = 0.145
    z_w = pz + warp_z * 0.032
    row = np.floor(z_w / altura_fiada)
    row_frac = (z_w / altura_fiada) - row

    # ~14 pedras ao redor da circunferência
    num_pedras_anel = 14.0
    ang_norm = ((ang / (2.0 * math.pi)) + 0.5) * num_pedras_anel + (row % 2) * 0.5 + warp_a * 0.35
    col = np.floor(ang_norm)
    col_frac = ang_norm - col

    dist_z = np.minimum(row_frac, 1.0 - row_frac)
    dist_a = np.minimum(col_frac, 1.0 - col_frac)
    eh_argamassa = (dist_z < 0.095) | (dist_a < 0.075)

    pedra_id = _hash_3d(col.astype(np.int64), row.astype(np.int64), np.zeros_like(col, dtype=np.int64), seed + 5)
    pedra_tint = _hash_3d(col.astype(np.int64), row.astype(np.int64), np.ones_like(col, dtype=np.int64), seed + 7)
    grao = _noise_3d(px * 36.0, py * 36.0, pz * 36.0, seed + 11)
    sujeira = _noise_3d(px * 5.0, py * 5.0, pz * 5.0, seed + 17)

    # Cinza-chumbo e marrom-sujo dessaturado
    lum = 0.16 + 0.12 * pedra_id + 0.08 * grao - 0.06 * sujeira
    r = lum * (0.92 + 0.18 * pedra_tint)
    g = lum * (0.93 + 0.10 * pedra_tint)
    b = lum * (0.95 - 0.10 * pedra_tint)

    arg = 0.085 + 0.03 * grao
    r = np.where(eh_argamassa, arg * 1.04, r)
    g = np.where(eh_argamassa, arg * 0.98, g)
    b = np.where(eh_argamassa, arg * 0.92, b)

    # Musgo e umidade escura pesada na base (z <= 0.36) e no poço interno (z < 0.10 ou raio < 0.45)
    ruido_musgo = _noise_3d(px * 7.5, py * 7.5, pz * 7.5, seed + 23)
    musgo_base = np.clip((0.38 - pz) / 0.34, 0.0, 1.0) * (0.45 + 0.65 * ruido_musgo)
    umidade_interna = np.clip((0.46 - raio) / 0.06, 0.0, 1.0) * np.clip((0.75 - pz) / 0.65, 0.0, 1.0)
    umidade_argamassa = np.where(eh_argamassa, 0.28 * np.clip(1.0 - pz / 0.65, 0.0, 1.0), 0.0)
    fator_musgo = np.clip(musgo_base * 0.85 + umidade_interna * 0.65 + umidade_argamassa, 0.0, 0.92)

    musgo_lum = 0.075 + 0.065 * grao + 0.03 * ruido_musgo
    r_m = musgo_lum * 0.72
    g_m = musgo_lum * 1.12
    b_m = musgo_lum * 0.56

    r = r * (1.0 - fator_musgo) + r_m * fator_musgo
    g = g * (1.0 - fator_musgo) + g_m * fator_musgo
    b = b * (1.0 - fator_musgo) + b_m * fator_musgo

    # Fundo do poço interno muito escuro
    escuro_fundo = np.clip((-pz) / 1.1, 0.0, 0.82)
    fator_escuro = 1.0 - escuro_fundo
    return np.stack([
        np.clip(r * fator_escuro, 0.015, 0.48),
        np.clip(g * fator_escuro, 0.018, 0.46),
        np.clip(b * fator_escuro, 0.015, 0.44),
    ], axis=-1)


def _gerar_textura_pedra_poco(obj_estrutura: bpy.types.Object, caminho: str) -> str:
    """Rasteriza textura 512x512 alinhada às UVs da alvenaria (slot 0) com musgo na base."""
    tam = 512
    rng = np.random.default_rng(7409)

    yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
    bg_rgb = _avaliar_pedra_poco_3d(
        np.cos((xx / tam) * 2.0 * math.pi) * 0.62,
        np.sin((xx / tam) * 2.0 * math.pi) * 0.62,
        (yy / tam) * 0.85,
    ).reshape(tam, tam, 3)

    img_rgb = bg_rgb.copy()
    mask_ilhas = np.zeros((tam, tam), dtype=bool)

    mesh = obj_estrutura.data
    mesh.calc_loop_triangles()
    uv_layer = mesh.uv_layers.active
    if uv_layer is not None:
        uv_data = uv_layer.data
        verts = mesh.vertices
        for tri in mesh.loop_triangles:
            if tri.material_index != 0:
                continue
            li0, li1, li2 = tri.loops
            u0, v0 = uv_data[li0].uv.x, uv_data[li0].uv.y
            u1, v1 = uv_data[li1].uv.x, uv_data[li1].uv.y
            u2, v2 = uv_data[li2].uv.x, uv_data[li2].uv.y

            p0 = verts[tri.vertices[0]].co
            p1 = verts[tri.vertices[1]].co
            p2 = verts[tri.vertices[2]].co

            px0, py0 = u0 * (tam - 1), v0 * (tam - 1)
            px1, py1 = u1 * (tam - 1), v1 * (tam - 1)
            px2, py2 = u2 * (tam - 1), v2 * (tam - 1)

            xmin = max(0, int(math.floor(min(px0, px1, px2))) - 1)
            xmax = min(tam - 1, int(math.ceil(max(px0, px1, px2))) + 1)
            ymin = max(0, int(math.floor(min(py0, py1, py2))) - 1)
            ymax = min(tam - 1, int(math.ceil(max(py0, py1, py2))) + 1)
            if xmax < xmin or ymax < ymin:
                continue

            denom = (py1 - py2) * (px0 - px2) + (px2 - px1) * (py0 - py2)
            if abs(denom) < 1e-6:
                continue

            gy, gx = np.mgrid[ymin : ymax + 1, xmin : xmax + 1].astype(np.float32)
            gx_c = gx + 0.5
            gy_c = gy + 0.5
            w0 = ((py1 - py2) * (gx_c - px2) + (px2 - px1) * (gy_c - py2)) / denom
            w1 = ((py2 - py0) * (gx_c - px2) + (px0 - px2) * (gy_c - py2)) / denom
            w2 = 1.0 - w0 - w1

            inside = (w0 >= -0.015) & (w1 >= -0.015) & (w2 >= -0.015)
            if not np.any(inside):
                continue

            w0_i = np.clip(w0[inside], 0.0, 1.0)
            w1_i = np.clip(w1[inside], 0.0, 1.0)
            w2_i = np.clip(w2[inside], 0.0, 1.0)
            w_sum = np.maximum(w0_i + w1_i + w2_i, 1e-6)
            w0_i /= w_sum
            w1_i /= w_sum
            w2_i /= w_sum

            wx = w0_i * p0.x + w1_i * p1.x + w2_i * p2.x
            wy = w0_i * p0.y + w1_i * p1.y + w2_i * p2.y
            wz = w0_i * p0.z + w1_i * p1.z + w2_i * p2.z

            rgb_tri = _avaliar_pedra_poco_3d(wx, wy, wz)
            sub_img = img_rgb[ymin : ymax + 1, xmin : xmax + 1]
            sub_mask = mask_ilhas[ymin : ymax + 1, xmin : xmax + 1]
            sub_img[inside] = rgb_tri
            sub_mask[inside] = True

        # Dilatação 4px para evitar seams de UV
        dil_rgb = img_rgb.copy()
        dil_mask = mask_ilhas.copy()
        for _ in range(4):
            novo_rgb = dil_rgb.copy()
            novo_mask = dil_mask.copy()
            for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                shifted_mask = np.roll(dil_mask, shift=(dy, dx), axis=(0, 1))
                shifted_rgb = np.roll(dil_rgb, shift=(dy, dx), axis=(0, 1))
                preencher = (~novo_mask) & shifted_mask
                novo_rgb[preencher] = shifted_rgb[preencher]
                novo_mask |= preencher
            dil_rgb = novo_rgb
            dil_mask = novo_mask
        img_rgb = dil_rgb

    grao_ps2 = rng.normal(0.0, 0.024, (tam, tam, 1)).astype(np.float32)
    img_rgb = np.clip(img_rgb + grao_ps2, 0.015, 0.50)
    rgba = np.concatenate([img_rgb, np.ones((tam, tam, 1), dtype=np.float32)], axis=-1)
    return _salvar_imagem_rgba("tex_pedra_poco_dread", rgba, caminho)


# ---------------------------------------------------------------------------
# Materiais Principled BSDF (Closest, Roughness = 1.0, Specular = 0.0)
# ---------------------------------------------------------------------------

def _criar_material_dread(nome: str, caminho_textura: str) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=nome)
    if not mat.use_nodes:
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

    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(caminho_textura, check_existing=True)
    tex.interpolation = "Closest"

    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


# ---------------------------------------------------------------------------
# Helpers de BMesh, UV e Finalização
# ---------------------------------------------------------------------------

def _aplicar_flat_shading(obj: bpy.types.Object) -> None:
    for poly in obj.data.polygons:
        poly.use_smooth = False


def _add_box_to_bmesh(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float],
    size: tuple[float, float, float],
    *,
    mat_index: int = 0,
    rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    jitter: float = 0.0,
    rng: random.Random | None = None,
) -> list[bmesh.types.BMVert]:
    cx, cy, cz = center
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    locais = [
        Vector((-hx, -hy, -hz)),
        Vector((hx, -hy, -hz)),
        Vector((hx, hy, -hz)),
        Vector((-hx, hy, -hz)),
        Vector((-hx, -hy, hz)),
        Vector((hx, -hy, hz)),
        Vector((hx, hy, hz)),
        Vector((-hx, hy, hz)),
    ]
    rot = Matrix.Identity(3)
    if any(abs(a) > 1e-6 for a in rot_euler):
        rot = Euler(rot_euler, "XYZ").to_matrix()
    offset = Vector((cx, cy, cz))

    verts = []
    for p in locais:
        v = offset + (rot @ p)
        if jitter > 0.0 and rng is not None:
            v += Vector((rng.uniform(-jitter, jitter), rng.uniform(-jitter, jitter), rng.uniform(-jitter, jitter)))
        verts.append(bm.verts.new(v))

    quads = (
        (verts[3], verts[2], verts[1], verts[0]),  # bottom
        (verts[4], verts[5], verts[6], verts[7]),  # top
        (verts[0], verts[1], verts[5], verts[4]),  # front (-Y)
        (verts[1], verts[2], verts[6], verts[5]),  # right (+X)
        (verts[2], verts[3], verts[7], verts[6]),  # back (+Y)
        (verts[3], verts[0], verts[4], verts[7]),  # left (-X)
    )
    for q in quads:
        f = bm.faces.new(q)
        f.material_index = mat_index
    return verts


def _add_prism_between(
    bm: bmesh.types.BMesh,
    p_start: Vector,
    p_end: Vector,
    r_start: float,
    r_end: float | None = None,
    sides: int = 8,
    *,
    cap_start: bool = True,
    cap_end: bool = True,
    mat_index: int = 0,
    jitter: float = 0.0,
    rng: random.Random | None = None,
) -> None:
    if r_end is None:
        r_end = r_start
    direction = p_end - p_start
    if direction.length < 1e-6:
        return
    z_axis = direction.normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(z_axis.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    x_axis = ref.cross(z_axis).normalized()
    y_axis = z_axis.cross(x_axis).normalized()

    ring_a = []
    ring_b = []
    for i in range(sides):
        ang = (i / sides) * 2.0 * math.pi
        dir_r = x_axis * math.cos(ang) + y_axis * math.sin(ang)
        ja = rng.uniform(-jitter, jitter) if (jitter > 0.0 and rng is not None) else 0.0
        jb = rng.uniform(-jitter, jitter) if (jitter > 0.0 and rng is not None) else 0.0
        ring_a.append(bm.verts.new(p_start + dir_r * (r_start + ja)))
        ring_b.append(bm.verts.new(p_end + dir_r * (r_end + jb)))

    for i in range(sides):
        nxt = (i + 1) % sides
        f = bm.faces.new((ring_a[i], ring_a[nxt], ring_b[nxt], ring_b[i]))
        f.material_index = mat_index

    if cap_start:
        f_s = bm.faces.new(list(reversed(ring_a)))
        f_s.material_index = mat_index
    if cap_end:
        f_e = bm.faces.new(ring_b)
        f_e.material_index = mat_index


def _smart_uv_project_por_material(obj: bpy.types.Object, angle_limit: float = 1.15, island_margin: float = 0.02) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)

    num_mats = max(1, len(obj.data.materials))
    for mat_idx in range(num_mats):
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_mode(type="FACE")
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.object.mode_set(mode="OBJECT")
        for poly in obj.data.polygons:
            poly.select = (poly.material_index == mat_idx)
        if not any(p.select for p in obj.data.polygons):
            continue
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.uv.smart_project(
            angle_limit=angle_limit,
            island_margin=island_margin,
            area_weight=0.0,
            correct_aspect=True,
            scale_to_bounds=True,
        )
        bpy.ops.object.mode_set(mode="OBJECT")

    obj.select_set(False)


def _cube_uv_project(obj: bpy.types.Object, cube_size: float = 0.65) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.cube_project(cube_size=cube_size, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)


def _mapear_uv_atlas_ferro_corda(obj: bpy.types.Object, faces_corda_z_range: tuple[float, float] | None = None, eh_sarilho: bool = False) -> None:
    """Mapeia UVs limpas no atlas duplo (u<0.5 metal enferrujado, u>=0.5 corda encardida)."""
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    verts = mesh.vertices

    for poly in mesh.polygons:
        is_corda = False
        if eh_sarilho:
            # No sarilho, a corda enrolada fica no centro (|x| <= 0.25) e o material de ferro/corda é slot 1
            cx = sum(verts[v].co.x for v in poly.vertices) / len(poly.vertices)
            is_corda = (poly.material_index == 1) and (abs(cx) <= 0.25)
        elif faces_corda_z_range is not None:
            cz = sum(verts[v].co.z for v in poly.vertices) / len(poly.vertices)
            is_corda = (poly.material_index == 1) and (faces_corda_z_range[0] <= cz <= faces_corda_z_range[1])

        if poly.material_index == 1:
            u_min, u_max = (0.54, 0.96) if is_corda else (0.04, 0.46)
            for li in poly.loop_indices:
                uv = uv_layer[li].uv
                u_n = uv.x % 1.0
                v_n = uv.y % 1.0
                uv_layer[li].uv = (u_min + u_n * (u_max - u_min), 0.04 + v_n * 0.92)


def _finalizar_objeto_mesh(
    bm: bmesh.types.BMesh,
    nome: str,
    materiais: list[bpy.types.Material],
    *,
    triangulate: bool = True,
) -> bpy.types.Object:
    if triangulate:
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()

    mesh = bpy.data.meshes.new(nome)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(nome, mesh)
    bpy.context.collection.objects.link(obj)
    for mat in materiais:
        obj.data.materials.append(mat)
    _aplicar_flat_shading(obj)

    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.select_set(False)
    return obj


# ---------------------------------------------------------------------------
# Modelagem das 3 peças da hierarquia do Poço
# ---------------------------------------------------------------------------

def criar_poco_estrutura(
    mat_pedra: bpy.types.Material,
    mat_madeira: bpy.types.Material,
    mat_agua: bpy.types.Material,
) -> bpy.types.Object:
    """Cria Poco_Estrutura: muro circular de 10 lados, poço interno, água, 2 postes e telhado 2 águas."""
    rng = random.Random(2004)
    bm = bmesh.new()

    # 1. BASE DE PEDRA (10 lados, ~1.30m diâmetro externo, ~0.85m altura, espessura ~0.22m)
    lados = 10
    r_ext = 0.65
    r_int = 0.43  # 0.65 - 0.43 = 0.22m de espessura
    h_muro = 0.85
    profundidade = -1.50

    def _anel(z_base: float, r_base: float, jitter_r: float = 0.015, jitter_z: float = 0.0) -> list[bmesh.types.BMVert]:
        anel = []
        for i in range(lados):
            ang = (i / lados) * 2.0 * math.pi
            rr = r_base + rng.uniform(-jitter_r, jitter_r)
            zz = z_base + (rng.uniform(-jitter_z, jitter_z) if jitter_z > 0.0 else 0.0)
            anel.append(bm.verts.new((math.cos(ang) * rr, math.sin(ang) * rr, zz)))
        return anel

    anel_ext_base = _anel(0.0, r_ext, jitter_r=0.018, jitter_z=0.0)
    anel_ext_topo = _anel(h_muro, r_ext - 0.01, jitter_r=0.018, jitter_z=0.014)
    anel_int_topo = _anel(h_muro, r_int, jitter_r=0.012, jitter_z=0.012)
    anel_int_fundo = _anel(profundidade, r_int - 0.01, jitter_r=0.008, jitter_z=0.0)

    for i in range(lados):
        nxt = (i + 1) % lados
        # Parede externa
        bm.faces.new((anel_ext_base[i], anel_ext_base[nxt], anel_ext_topo[nxt], anel_ext_topo[i])).material_index = 0
        # Borda superior do muro
        bm.faces.new((anel_ext_topo[i], anel_ext_topo[nxt], anel_int_topo[nxt], anel_int_topo[i])).material_index = 0
        # Parede interna escura descendo até -1.50m
        bm.faces.new((anel_int_topo[i], anel_int_topo[nxt], anel_int_fundo[nxt], anel_int_fundo[i])).material_index = 0

    # Fundo do poço fechado
    bm.faces.new(list(reversed(anel_int_fundo))).material_index = 0

    # 2. DISCO DE ÁGUA ESTAGNADA NO FUNDO (z = -1.22m)
    anel_agua = _anel(-1.22, r_int + 0.005, jitter_r=0.0, jitter_z=0.0)
    bm.faces.new(anel_agua).material_index = 2

    # 3. POSTES LATERAIS DE MADEIRA RÚSTICA (até ~2.10m, levemente empenados)
    _add_box_to_bmesh(
        bm,
        center=(-0.54, 0.0, 1.44),
        size=(0.11, 0.11, 1.32),
        mat_index=1,
        rot_euler=(0.015, -0.022, 0.03),
        jitter=0.006,
        rng=rng,
    )
    _add_box_to_bmesh(
        bm,
        center=(0.54, 0.0, 1.44),
        size=(0.11, 0.11, 1.32),
        mat_index=1,
        rot_euler=(-0.012, 0.018, -0.025),
        jitter=0.006,
        rng=rng,
    )

    # 4. TELHADO DE DUAS ÁGUAS (~1.65m largura X x 1.45m comprimento Y) + VIGAS SIMPLES
    # Vigas inclinadas nas duas extremidades (tesouras simples)
    ang_aba = math.radians(34.0)
    z_cumeeira = 2.46
    for x_viga in (-0.54, 0.54):
        for sinal_y in (-1.0, 1.0):
            _add_box_to_bmesh(
                bm,
                center=(x_viga, sinal_y * 0.34, 2.21),
                size=(0.065, 0.80, 0.07),
                mat_index=1,
                rot_euler=(-sinal_y * ang_aba, 0.0, 0.0),
                jitter=0.004,
                rng=rng,
            )

    # Cumeeira central along X
    _add_box_to_bmesh(
        bm,
        center=(0.0, 0.0, z_cumeeira),
        size=(1.62, 0.075, 0.075),
        mat_index=1,
        rot_euler=(0.0, 0.008, 0.0),
        jitter=0.004,
        rng=rng,
    )

    # Duas águas do telhado compostas por 3 tábuas largas rústicas por lado (1.65m x ~1.45m de vão total)
    # 3 faixas de tábua sobrepostas dão leitura low-poly rústica dentro do orçamento de triângulos
    for sinal_y in (-1.0, 1.0):
        for faixa, (desloc_r, larg_tabua) in enumerate(((0.16, 0.30), (0.40, 0.30), (0.64, 0.28))):
            z_t = z_cumeeira + 0.045 - desloc_r * math.tan(ang_aba) + (faixa % 2) * 0.008
            comp_inclinado = larg_tabua / math.cos(ang_aba)
            _add_box_to_bmesh(
                bm,
                center=(rng.uniform(-0.012, 0.012), sinal_y * desloc_r, z_t),
                size=(1.65 + rng.uniform(-0.03, 0.03), comp_inclinado, 0.038),
                mat_index=1,
                rot_euler=(-sinal_y * (ang_aba + rng.uniform(-0.02, 0.02)), rng.uniform(-0.015, 0.015), 0.0),
                jitter=0.005,
                rng=rng,
            )

    obj = _finalizar_objeto_mesh(bm, "Poco_Estrutura", [mat_pedra, mat_madeira, mat_agua], triangulate=True)
    _smart_uv_project_por_material(obj, angle_limit=1.1, island_margin=0.02)
    return obj


def criar_poco_sarilho_manivela(
    pai: bpy.types.Object,
    mat_madeira: bpy.types.Material,
    mat_ferro_corda: bpy.types.Material,
) -> bpy.types.Object:
    """Cria Poco_Sarilho_Manivela (rolo 8 lados + corda enrolada + manivela L) com pivô no eixo (0, 0, 1.35)."""
    rng = random.Random(2005)
    bm = bmesh.new()

    # Rolo de madeira 8 lados ao longo de X (-0.48 .. +0.48), centrado no pivô (0, 0, 0)
    _add_prism_between(
        bm,
        Vector((-0.48, 0.0, 0.0)),
        Vector((0.48, 0.0, 0.0)),
        r_start=0.088,
        r_end=0.088,
        sides=8,
        mat_index=0,
        jitter=0.003,
        rng=rng,
    )

    # Corda enrolada ao redor do centro do sarilho (4 anéis octogonais lado a lado -> leitura clara sem explodir tris)
    for k in range(4):
        x0 = -0.14 + k * 0.072
        x1 = x0 + 0.064
        _add_prism_between(
            bm,
            Vector((x0, 0.0, 0.0)),
            Vector((x1, 0.0, 0.0)),
            r_start=0.104,
            r_end=0.104,
            sides=8,
            mat_index=1,
        )

    # Eixo de ferro atravessando o poste direito + manivela em "L"
    _add_prism_between(
        bm,
        Vector((0.47, 0.0, 0.0)),
        Vector((0.68, 0.0, 0.0)),
        r_start=0.020,
        sides=4,
        mat_index=1,
    )
    # Braço da manivela descendo em -Z
    _add_prism_between(
        bm,
        Vector((0.67, 0.0, 0.015)),
        Vector((0.67, 0.0, -0.24)),
        r_start=0.018,
        sides=4,
        mat_index=1,
    )
    # Pegador da manivela em +X
    _add_prism_between(
        bm,
        Vector((0.66, 0.0, -0.23)),
        Vector((0.83, 0.0, -0.23)),
        r_start=0.022,
        sides=4,
        mat_index=1,
    )

    obj = _finalizar_objeto_mesh(bm, "Poco_Sarilho_Manivela", [mat_madeira, mat_ferro_corda], triangulate=True)
    _cube_uv_project(obj, cube_size=0.4)
    _mapear_uv_atlas_ferro_corda(obj, eh_sarilho=True)
    obj.location = Vector((0.0, 0.0, 1.35))
    obj.parent = pai
    return obj


def criar_poco_balde_corda(
    pai: bpy.types.Object,
    mat_madeira: bpy.types.Material,
    mat_ferro_corda: bpy.types.Material,
) -> bpy.types.Object:
    """Cria Poco_Balde_Corda (pivô no topo da corda (0, 0, 1.35)): corda + alça + balde 8 lados + aros."""
    rng = random.Random(2006)
    bm = bmesh.new()

    # 1. Corda vertical fina descendo do sarilho (z=0.0) até o topo da alça (z=-0.52)
    z_topo_alca = -0.52
    _add_prism_between(
        bm,
        Vector((0.0, 0.0, 0.0)),
        Vector((0.0, 0.0, z_topo_alca)),
        r_start=0.013,
        sides=4,
        mat_index=1,
    )

    # 2. Alça metálica em arco (3 segmentos de prisma de 4 lados até a borda do balde)
    z_borda_balde = -0.66
    r_topo_balde = 0.145
    r_base_balde = 0.112
    h_balde = 0.28
    z_base_balde = z_borda_balde - h_balde  # -0.94

    p_esq = Vector((-r_topo_balde - 0.008, 0.0, z_borda_balde - 0.02))
    p_dir = Vector((r_topo_balde + 0.008, 0.0, z_borda_balde - 0.02))
    p_topo_l = Vector((-0.06, 0.0, z_topo_alca))
    p_topo_r = Vector((0.06, 0.0, z_topo_alca))
    _add_prism_between(bm, p_esq, p_topo_l, r_start=0.011, sides=4, mat_index=1)
    _add_prism_between(bm, p_topo_l, p_topo_r, r_start=0.011, sides=4, mat_index=1)
    _add_prism_between(bm, p_topo_r, p_dir, r_start=0.011, sides=4, mat_index=1)

    # 3. Balde velho de madeira (8 lados, 0.28m de altura, oco por dentro)
    lados_b = 8
    espessura_b = 0.018

    def _anel_balde(z: float, r: float) -> list[bmesh.types.BMVert]:
        pts = []
        for i in range(lados_b):
            ang = (i / lados_b) * 2.0 * math.pi
            rr = r + rng.uniform(-0.003, 0.003)
            pts.append(bm.verts.new((math.cos(ang) * rr, math.sin(ang) * rr, z)))
        return pts

    ext_base = _anel_balde(z_base_balde, r_base_balde)
    ext_topo = _anel_balde(z_borda_balde, r_topo_balde)
    int_topo = _anel_balde(z_borda_balde, r_topo_balde - espessura_b)
    int_fundo = _anel_balde(z_base_balde + 0.025, r_base_balde - espessura_b)

    for i in range(lados_b):
        nxt = (i + 1) % lados_b
        bm.faces.new((ext_base[i], ext_base[nxt], ext_topo[nxt], ext_topo[i])).material_index = 0
        bm.faces.new((ext_topo[i], ext_topo[nxt], int_topo[nxt], int_topo[i])).material_index = 0
        bm.faces.new((int_topo[i], int_topo[nxt], int_fundo[nxt], int_fundo[i])).material_index = 0

    bm.faces.new(list(reversed(ext_base))).material_index = 0
    bm.faces.new(int_fundo).material_index = 0

    # 4. Dois aros de ferro enferrujado ao redor do balde
    for frac_h, h_aro in ((0.22, 0.024), (0.76, 0.024)):
        z_c = z_base_balde + h_balde * frac_h
        r_c = r_base_balde + (r_topo_balde - r_base_balde) * frac_h + 0.006
        _add_prism_between(
            bm,
            Vector((0.0, 0.0, z_c - h_aro * 0.5)),
            Vector((0.0, 0.0, z_c + h_aro * 0.5)),
            r_start=r_c,
            r_end=r_c,
            sides=lados_b,
            cap_start=False,
            cap_end=False,
            mat_index=1,
        )

    obj = _finalizar_objeto_mesh(bm, "Poco_Balde_Corda", [mat_madeira, mat_ferro_corda], triangulate=True)
    _cube_uv_project(obj, cube_size=0.35)
    # Corda vai até z=-0.52 (metade direita do atlas), alça e aros abaixo de -0.52 (metade esquerda metal enferrujado)
    _mapear_uv_atlas_ferro_corda(obj, faces_corda_z_range=(-0.525, 0.05))
    obj.location = Vector((0.0, 0.0, 1.35))
    obj.parent = pai
    return obj


# ---------------------------------------------------------------------------
# Exportação e Relatório
# ---------------------------------------------------------------------------

def _contar_triangulos(obj: bpy.types.Object) -> int:
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def _exportar_glb(objetos: list[bpy.types.Object], caminho_glb: str) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objetos:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=caminho_glb,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
    )


def main() -> None:
    os.makedirs(PASTA_SAIDA, exist_ok=True)
    _limpar_cena()

    tex_pedra_path = os.path.join(PASTA_SAIDA, "tex_pedra_poco_dread.png")
    tex_madeira_path = os.path.join(PASTA_SAIDA, "tex_madeira_poco_dread.png")
    tex_ferro_corda_path = os.path.join(PASTA_SAIDA, "tex_ferro_corda_dread.png")
    tex_agua_path = os.path.join(PASTA_SAIDA, "tex_agua_escura_dread.png")
    glb_path = os.path.join(PASTA_SAIDA, "poco_dread_fields.glb")
    blend_path = os.path.join(PASTA_SAIDA, "poco_dread_fields.blend")

    # 1. Gerar texturas independentes (256x256)
    _gerar_textura_madeira_poco(tex_madeira_path)
    _gerar_textura_ferro_corda(tex_ferro_corda_path)
    _gerar_textura_agua_escura(tex_agua_path)

    mat_pedra_temp = bpy.data.materials.new(name="Mat_Pedra_Poco")
    mat_madeira = _criar_material_dread("Mat_Madeira_Poco", tex_madeira_path)
    mat_ferro_corda = _criar_material_dread("Mat_Ferro_Corda_Poco", tex_ferro_corda_path)
    mat_agua = _criar_material_dread("Mat_Agua_Escura_Poco", tex_agua_path)

    # 2. Modelar Poco_Estrutura e gerar tex_pedra_poco_dread alinhada às UVs (com musgo na base)
    poco_estrutura = criar_poco_estrutura(mat_pedra_temp, mat_madeira, mat_agua)
    _gerar_textura_pedra_poco(poco_estrutura, tex_pedra_path)
    mat_pedra = _criar_material_dread("Mat_Pedra_Poco_Final", tex_pedra_path)
    poco_estrutura.data.materials[0] = mat_pedra
    bpy.data.materials.remove(mat_pedra_temp)
    mat_pedra.name = "Mat_Pedra_Poco"

    # 3. Modelar filhos móveis
    sarilho = criar_poco_sarilho_manivela(poco_estrutura, mat_madeira, mat_ferro_corda)
    balde_corda = criar_poco_balde_corda(poco_estrutura, mat_madeira, mat_ferro_corda)

    todos = [poco_estrutura, sarilho, balde_corda]

    # 4. Contagem de triângulos e exportação GLB
    total_tris = 0
    print("\n=== RELATORIO MALHA POCO DREAD FIELDS ===")
    for obj in todos:
        tris = _contar_triangulos(obj)
        total_tris += tris
        pai_nome = obj.parent.name if obj.parent else "RAIZ"
        print(f" - {obj.name:24s} | pai: {pai_nome:14s} | triangulos: {tris:4d} | scale: {tuple(round(s, 3) for s in obj.scale)} | loc: {tuple(round(c, 3) for c in obj.location)}")
    print(f" TOTAL TRIANGULOS: {total_tris}")

    _exportar_glb(todos, glb_path)
    print(f" GLB exportado em: {glb_path}")

    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f" BLEND salvo em: {blend_path}\n")


if __name__ == "__main__":
    main()
