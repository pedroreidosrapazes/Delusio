"""Gera lareira rústica low-poly estilo Dread Fields / PS2 para Godot 4 (Delusio).

Cria a hierarquia completa (Lareira_Corpo + filhos Grade_Ferro, Lenha_Apagada,
Lenha_Acesa_Brasas e Chamas_Quads), gera texturas procedurais granuladas e
dessaturadas na pasta do script e exporta `lareira_dread_fields.glb`.

Uso no Blender (CLI):
    blender --background --python gerar_lareira_dread.py
Ou com Flatpak:
    flatpak run org.blender.Blender --background --python gerar_lareira_dread.py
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
    return (n.astype(np.float32) / 2147483647.0)


def _noise_3d(x: np.ndarray, y: np.ndarray, z: np.ndarray, seed: int) -> np.ndarray:
    """Value noise 3D vetorizado (0..1) para texturização sem emendas na alvenaria."""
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
    # Blender espera pixels bottom-up em RGBA float32 linear/sRGB direto
    img.pixels.foreach_set(np.clip(rgba, 0.0, 1.0).astype(np.float32).ravel())
    img.filepath_raw = caminho
    img.file_format = "PNG"
    img.save()
    return caminho


# ---------------------------------------------------------------------------
# Geração das texturas retrô Dread Fields / PS2
# ---------------------------------------------------------------------------

def _gerar_textura_madeira_prateleira(caminho: str) -> str:
    tam = 256
    rng = np.random.default_rng(1999)
    base_n = _fbm_2d(tam, tam, (4, 8, 16, 32, 64), (0.35, 0.25, 0.20, 0.12, 0.08), seed=41)
    # Esticar ruído ao longo de X para simular veios horizontais de prancha velha
    yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
    warp = _fbm_2d(tam, tam, (4, 12, 24), (0.5, 0.3, 0.2), seed=42)
    veios = np.sin((yy / tam) * 70.0 + warp * 12.0 + np.sin(xx * 0.03) * 2.0) * 0.5 + 0.5
    veios = np.power(veios, 1.6)

    # Rachaduras longitudinais secas
    crack_field = _fbm_2d(tam, tam, (8, 32, 64), (0.4, 0.4, 0.2), seed=43)
    rachadura = np.where(
        (np.abs(np.sin((yy / tam) * 18.0 + crack_field * 5.0)) < 0.065) & (base_n > 0.38),
        1.0,
        0.0,
    )

    grao = rng.normal(0.0, 0.038, (tam, tam)).astype(np.float32)
    sujeira_borda = np.clip((1.0 - np.abs(yy / tam - 0.5) * 2.0) * 0.3 + 0.7, 0.65, 1.0)

    lum = (0.14 + 0.11 * veios + 0.08 * base_n + grao) * sujeira_borda
    lum = np.where(rachadura > 0.5, lum * 0.32, lum)

    # Tom marrom-acinzentado escuro, dessaturado e envelhecido
    r = np.clip(lum * 1.18, 0.02, 0.48)
    g = np.clip(lum * 0.94, 0.02, 0.40)
    b = np.clip(lum * 0.74, 0.02, 0.34)
    a = np.ones_like(r)
    rgba = np.stack([r, g, b, a], axis=-1)
    return _salvar_imagem_rgba("tex_madeira_prateleira_dread", rgba, caminho)


def _gerar_textura_lenha_seca(caminho: str) -> str:
    tam = 256
    rng = np.random.default_rng(2004)
    yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
    fissura = _fbm_2d(tam, tam, (8, 16, 32, 64), (0.3, 0.3, 0.25, 0.15), seed=71)
    casca = np.sin((xx / tam) * 65.0 + fissura * 10.0 + np.sin(yy * 0.04) * 2.5) * 0.5 + 0.5
    liquen = np.where(_fbm_2d(tam, tam, (6, 12, 24), (0.5, 0.3, 0.2), seed=72) > 0.67, 1.0, 0.0)
    grao = rng.normal(0.0, 0.045, (tam, tam)).astype(np.float32)

    lum = 0.16 + 0.12 * casca + 0.07 * fissura + grao
    r = np.clip(lum * 1.14 - liquen * 0.02, 0.03, 0.46)
    g = np.clip(lum * 0.98 + liquen * 0.04, 0.03, 0.42)
    b = np.clip(lum * 0.80 + liquen * 0.01, 0.02, 0.36)
    a = np.ones_like(r)
    rgba = np.stack([r, g, b, a], axis=-1)
    return _salvar_imagem_rgba("tex_lenha_seca_dread", rgba, caminho)


def _gerar_textura_brasas_acesas(caminho: str) -> str:
    tam = 256
    rng = np.random.default_rng(2005)
    f1 = _fbm_2d(tam, tam, (6, 12, 24, 48), (0.38, 0.30, 0.20, 0.12), seed=91)
    f2 = _fbm_2d(tam, tam, (8, 16, 32, 64), (0.35, 0.30, 0.20, 0.15), seed=92)
    # Fissuras estreitas e incandescentes sobre carvão escuro (ridge bem fino)
    crack_a = np.clip(1.0 - np.abs(f1 - 0.50) * 14.0, 0.0, 1.0)
    crack_b = np.clip(1.0 - np.abs(f2 - 0.48) * 18.0, 0.0, 1.0)
    veios = np.power(np.maximum(crack_a, crack_b * 0.85), 1.8)

    # Pequenos pontos quentes de brasa nas interseções
    bolsoes = np.power(np.clip((f1 * f2 - 0.34) / 0.28, 0.0, 1.0), 2.2)
    calor = np.clip(veios * 1.10 + bolsoes * 0.75, 0.0, 1.0)

    # Carvão preto carbonizado e cinzas foscas (~80% da área)
    cinza = _fbm_2d(tam, tam, (16, 32, 64), (0.4, 0.35, 0.25), seed=93)
    grao = rng.normal(0.0, 0.025, (tam, tam)).astype(np.float32)
    carvao = np.clip(0.025 + 0.085 * cinza + grao, 0.015, 0.17)

    # Veios laranja-avermelhados (#ff5511) até âmbar (#ffaa33) no núcleo
    em_r = np.clip(calor * 1.15, 0.0, 1.0)
    em_g = np.clip(np.power(calor, 1.85) * 0.72, 0.0, 0.72)
    em_b = np.clip(np.power(calor, 3.2) * 0.22, 0.0, 0.24)

    mask_frio = np.clip(1.0 - calor * 1.15, 0.0, 1.0)
    r = np.clip(carvao * mask_frio + em_r, 0.015, 1.0)
    g = np.clip(carvao * 0.96 * mask_frio + em_g, 0.015, 1.0)
    b = np.clip(carvao * 0.94 * mask_frio + em_b, 0.015, 1.0)
    a = np.ones_like(r)
    rgba = np.stack([r, g, b, a], axis=-1)
    return _salvar_imagem_rgba("tex_brasas_acesas_dread", rgba, caminho)


def _gerar_textura_ferro_grade(caminho: str) -> str:
    tam = 256
    rng = np.random.default_rng(2006)
    ruido = _fbm_2d(tam, tam, (8, 16, 32, 64), (0.35, 0.30, 0.20, 0.15), seed=105)
    ferrugem = np.clip((ruido - 0.45) / 0.45, 0.0, 1.0)
    grao = rng.normal(0.0, 0.035, (tam, tam)).astype(np.float32)

    base = 0.08 + 0.07 * ruido + grao
    r = np.clip(base + ferrugem * 0.20, 0.03, 0.40)
    g = np.clip(base * 0.95 + ferrugem * 0.08, 0.03, 0.26)
    b = np.clip(base * 0.95 + ferrugem * 0.02, 0.03, 0.20)
    a = np.ones_like(r)
    rgba = np.stack([r, g, b, a], axis=-1)
    return _salvar_imagem_rgba("tex_ferro_grade_dread", rgba, caminho)


def _gerar_textura_chamas(caminho: str) -> str:
    """Textura 256x256 RGBA recortada (Alpha Scissor) estilo PS2 para os quads em X."""
    tam = 256
    rng = np.random.default_rng(2007)
    yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
    u = xx / (tam - 1)
    v = yy / (tam - 1)  # 0 = base, 1 = topo

    turb1 = _fbm_2d(tam, tam, (6, 12, 24, 48), (0.4, 0.3, 0.2, 0.1), seed=211)
    turb2 = _fbm_2d(tam, tam, (8, 16, 32), (0.45, 0.35, 0.20), seed=212)

    # Silhueta em língua de chama estreitando no topo e recortada por turbulência
    dist_x = np.abs(u - 0.5) * 2.0
    largura_por_altura = np.clip(1.0 - np.power(v, 1.15) * 0.85, 0.10, 1.0)
    linguas = np.sin(u * 18.0 + turb1 * 5.5 - v * 7.0) * 0.14
    densidade = (1.0 - dist_x / largura_por_altura) + (turb1 - 0.45) * 0.72 + (turb2 - 0.5) * 0.35 + linguas
    densidade *= np.clip((1.0 - v) * 1.35 + 0.15, 0.0, 1.0)
    densidade *= np.clip(v * 6.5, 0.15, 1.0)  # suaviza base inferior

    # Dither PS2 para corte seco no Alpha Scissor
    dither = rng.uniform(-0.08, 0.08, (tam, tam)).astype(np.float32)
    alpha = np.where((densidade + dither) > 0.28, 1.0, 0.0).astype(np.float32)

    calor = np.clip(densidade * 1.15 - v * 0.25, 0.0, 1.0)
    r = np.clip(0.95 + calor * 0.05, 0.0, 1.0)
    g = np.clip(0.18 + np.power(calor, 1.2) * 0.75, 0.0, 1.0)
    b = np.clip(0.03 + np.power(calor, 2.4) * 0.38, 0.0, 0.6)
    rgba = np.stack([r, g, b, alpha], axis=-1)
    return _salvar_imagem_rgba("tex_chamas_dread", rgba, caminho)


def _avaliar_alvenaria_3d(
    px: np.ndarray,
    py: np.ndarray,
    pz: np.ndarray,
    seed: int = 505,
) -> np.ndarray:
    """Calcula cor RGB (N, 3) de pedra/tijolo sujo + fuligem pesada em 3D."""
    # Distorção orgânica das fiadas de pedra/tijolo
    warp_z = _noise_3d(px * 3.5, py * 3.5, pz * 3.5, seed) - 0.5
    warp_h = _noise_3d(px * 4.2 + 11.0, py * 4.2, pz * 4.2, seed + 1) - 0.5

    coord_h = px + py  # coordenada horizontal contínua nas faces X e Y
    altura_fiada = 0.135
    z_warped = pz + warp_z * 0.028
    row = np.floor(z_warped / altura_fiada)
    row_frac = (z_warped / altura_fiada) - row

    largura_pedra = 0.27
    offset_linha = (row % 2) * 0.5 * largura_pedra
    h_warped = coord_h + offset_linha + warp_h * 0.032
    col = np.floor(h_warped / largura_pedra)
    col_frac = (h_warped / largura_pedra) - col

    # Argamassa escura entre pedras irregulares
    dist_borda_z = np.minimum(row_frac, 1.0 - row_frac)
    dist_borda_h = np.minimum(col_frac, 1.0 - col_frac)
    eh_argamassa = (dist_borda_z < 0.095) | (dist_borda_h < 0.065)

    # Variação tonal por pedra: cinza-chumbo, marrom-sujo, ocre desbotado
    pedra_id = _hash_3d(col.astype(np.int64), row.astype(np.int64), np.zeros_like(col, dtype=np.int64), seed + 7)
    pedra_tint = _hash_3d(col.astype(np.int64), row.astype(np.int64), np.ones_like(col, dtype=np.int64), seed + 9)

    grao_fine = _noise_3d(px * 38.0, py * 38.0, pz * 38.0, seed + 13)
    mancha = _noise_3d(px * 5.5, py * 5.5, pz * 5.5, seed + 19)

    # Cores base dessaturadas
    lum = 0.20 + 0.13 * pedra_id + 0.09 * grao_fine - 0.06 * mancha
    r = lum * (0.95 + 0.22 * pedra_tint)
    g = lum * (0.92 + 0.10 * pedra_tint)
    b = lum * (0.88 - 0.12 * pedra_tint)

    # Escurecer argamassa
    arg = 0.11 + 0.04 * grao_fine
    r = np.where(eh_argamassa, arg * 1.05, r)
    g = np.where(eh_argamassa, arg * 0.98, g)
    b = np.where(eh_argamassa, arg * 0.90, b)

    # --- FULIGEM PRETA PESADA ao redor e dentro da boca da fornalha ---
    # 1. Interior completo da cavidade (inclui paredes laterais x=+-0.425 e teto do arco)
    dentro_boca = (
        np.clip((0.54 - np.abs(px)) / 0.14, 0.0, 1.0)
        * np.clip((py + 0.515) / 0.14, 0.0, 1.0)
        * np.clip((0.92 - pz) / 0.14, 0.0, 1.0)
        * np.clip((pz - 0.09) / 0.06, 0.0, 1.0)
    )
    # 2. Pluma de fumaça/fuligem subindo na face frontal acima do arco (y ~ -0.50, z 0.55..1.24)
    frente_prox = np.clip(1.0 - np.abs(py + 0.50) / 0.08, 0.0, 1.0)
    largura_pluma = 0.50 - np.clip((pz - 0.62) / 0.64, 0.0, 1.0) * 0.18
    pluma_x = np.clip(1.0 - np.abs(px) / np.maximum(largura_pluma, 0.14), 0.0, 1.0)
    pluma_z = np.clip((pz - 0.55) / 0.12, 0.0, 1.0) * np.clip((1.25 - pz) / 0.22, 0.0, 1.0)
    ruido_fuligem = _noise_3d(px * 9.0, py * 9.0, pz * 9.0, seed + 31)
    fuligem_pluma = np.power(frente_prox * pluma_x * pluma_z, 0.72) * (0.65 + 0.55 * ruido_fuligem)

    # 3. Cinzas e fuligem na soleira bem na frente da fornalha (z ~ 0.12)
    soleira_frente = (
        np.clip(1.0 - np.abs(pz - 0.12) / 0.045, 0.0, 1.0)
        * np.clip(1.0 - np.abs(px) / 0.50, 0.0, 1.0)
        * np.clip((py + 0.60) / 0.12, 0.0, 1.0)
        * np.clip((-0.10 - py) / 0.16, 0.0, 1.0)
        * (0.45 + 0.55 * ruido_fuligem)
    )

    fator_fuligem = np.clip(dentro_boca * 0.90 + fuligem_pluma * 0.92 + soleira_frente * 0.72, 0.0, 0.94)
    fuligem_cor = 0.025 + 0.025 * grao_fine
    r = r * (1.0 - fator_fuligem) + fuligem_cor * fator_fuligem
    g = g * (1.0 - fator_fuligem) + fuligem_cor * 0.94 * fator_fuligem
    b = b * (1.0 - fator_fuligem) + fuligem_cor * 0.88 * fator_fuligem

    return np.stack([np.clip(r, 0.015, 0.58), np.clip(g, 0.015, 0.54), np.clip(b, 0.015, 0.48)], axis=-1)


def _gerar_textura_pedra_lareira(obj_lareira: bpy.types.Object, caminho: str) -> str:
    """Rasteriza textura 512x512 alinhada às UVs da alvenaria para posicionar fuligem na boca."""
    tam = 512
    rng = np.random.default_rng(1998)

    # Fundo padrão com tijolos/pedras em espaço 2D para evitar áreas vazias fora das ilhas UV
    yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
    bg_rgb = _avaliar_alvenaria_3d(
        (xx / tam) * 2.2 - 1.1,
        np.full_like(xx, -0.75),  # longe da boca -> sem fuligem no fundo neutro
        (yy / tam) * 2.2,
    ).reshape(tam, tam, 3)

    img_rgb = bg_rgb.copy()
    mask_ilhas = np.zeros((tam, tam), dtype=bool)

    mesh = obj_lareira.data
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

            # Margem leve (-0.015) ajuda a cobrir pixels na borda do triângulo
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

            rgb_tri = _avaliar_alvenaria_3d(wx, wy, wz)
            sub_img = img_rgb[ymin : ymax + 1, xmin : xmax + 1]
            sub_mask = mask_ilhas[ymin : ymax + 1, xmin : xmax + 1]
            sub_img[inside] = rgb_tri
            sub_mask[inside] = True

        # Dilatação de 4px nas bordas das ilhas UV para eliminar sangramento de mipmap/seam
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

    # Granulação final estilo PS2/Dread Fields
    grao_ps2 = rng.normal(0.0, 0.022, (tam, tam, 1)).astype(np.float32)
    img_rgb = np.clip(img_rgb + grao_ps2, 0.015, 0.62)
    alpha = np.ones((tam, tam, 1), dtype=np.float32)
    rgba = np.concatenate([img_rgb, alpha], axis=-1)
    return _salvar_imagem_rgba("tex_pedra_lareira_dread", rgba, caminho)


# ---------------------------------------------------------------------------
# Materiais Principled BSDF (Closest, Fosco, Sem Reflexos)
# ---------------------------------------------------------------------------

def _criar_material_dread(
    nome: str,
    caminho_textura: str,
    *,
    emissivo: bool = False,
    emission_strength: float = 0.0,
    alpha_clip: bool = False,
    double_sided: bool = False,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=nome)
    if not mat.use_nodes:
        mat.use_nodes = True
    mat.use_backface_culling = not double_sided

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
    if emissivo:
        links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    if alpha_clip:
        gt = nodes.new("ShaderNodeMath")
        gt.operation = "GREATER_THAN"
        gt.inputs[1].default_value = 0.5
        links.new(tex.outputs["Alpha"], gt.inputs[0])
        links.new(gt.outputs["Value"], bsdf.inputs["Alpha"])
        mat.blend_method = "CLIP"
        mat.alpha_threshold = 0.5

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
    jitter: float = 0.0,
    rng: random.Random | None = None,
    lock_z_min: bool = False,
    lock_y_max: bool = False,
) -> list[bmesh.types.BMVert]:
    cx, cy, cz = center
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    coords = [
        (cx - hx, cy - hy, cz - hz),
        (cx + hx, cy - hy, cz - hz),
        (cx + hx, cy + hy, cz - hz),
        (cx - hx, cy + hy, cz - hz),
        (cx - hx, cy - hy, cz + hz),
        (cx + hx, cy - hy, cz + hz),
        (cx + hx, cy + hy, cz + hz),
        (cx - hx, cy + hy, cz + hz),
    ]
    verts = []
    for x, y, z in coords:
        if jitter > 0.0 and rng is not None:
            dx = rng.uniform(-jitter, jitter)
            dy = 0.0 if (lock_y_max and abs(y - (cy + hy)) < 1e-4) else rng.uniform(-jitter, jitter)
            dz = 0.0 if (lock_z_min and abs(z - (cz - hz)) < 1e-4) else rng.uniform(-jitter, jitter)
            x, y, z = x + dx, y + dy, z + dz
        verts.append(bm.verts.new((x, y, z)))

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


def _add_prism_bar(
    bm: bmesh.types.BMesh,
    p_start: Vector,
    p_end: Vector,
    radius: float,
    sides: int = 3,
    *,
    cap_start: bool = True,
    cap_end: bool = True,
    mat_index: int = 0,
    rot_offset: float = 0.0,
) -> None:
    """Cria barra prismática entre dois pontos 3D com seção poligonal limpa."""
    direction = (p_end - p_start)
    length = direction.length
    if length < 1e-6:
        return
    z_axis = direction.normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(z_axis.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    x_axis = ref.cross(z_axis).normalized()
    y_axis = z_axis.cross(x_axis).normalized()

    ring_a = []
    ring_b = []
    for i in range(sides):
        ang = rot_offset + (i / sides) * 2.0 * math.pi
        offset = (x_axis * math.cos(ang) + y_axis * math.sin(ang)) * radius
        ring_a.append(bm.verts.new(p_start + offset))
        ring_b.append(bm.verts.new(p_end + offset))

    for i in range(sides):
        nxt = (i + 1) % sides
        f = bm.faces.new((ring_a[i], ring_a[nxt], ring_b[nxt], ring_b[i]))
        f.material_index = mat_index

    if cap_start:
        f_start = bm.faces.new(list(reversed(ring_a)))
        f_start.material_index = mat_index
    if cap_end:
        f_end = bm.faces.new(ring_b)
        f_end.material_index = mat_index


def _smart_uv_project_por_material(obj: bpy.types.Object, angle_limit: float = 1.15, island_margin: float = 0.02) -> None:
    """Executa Smart UV Project separado por slot de material para evitar sobreposição."""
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


def _cube_uv_project(obj: bpy.types.Object, cube_size: float = 0.5) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.cube_project(cube_size=cube_size, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)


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
# Modelagem das 5 peças da Lareira
# ---------------------------------------------------------------------------

def criar_lareira_corpo(mat_pedra: bpy.types.Material, mat_madeira: bpy.types.Material) -> bpy.types.Object:
    """Cria Lareira_Corpo: soleira, fornalha em arco (6 seg), prateleira empenada e chaminé (2.60m)."""
    rng = random.Random(1998)
    bm = bmesh.new()

    def j(amp: float = 0.008) -> float:
        return rng.uniform(-amp, amp)

    # 1. SOLEIRA / BASE DE PEDRA (~1.50m x 0.65m x 0.12m)
    # Encostada em Y=0.0 e chão Z=0.0; frente em Y=-0.65
    _add_box_to_bmesh(
        bm,
        center=(0.0, -0.325, 0.06),
        size=(1.50, 0.65, 0.12),
        mat_index=0,
        jitter=0.009,
        rng=rng,
        lock_z_min=True,
        lock_y_max=True,
    )

    # 2. CORPO DA FORNALHA + CAVIDADE PROFUNDA COM ARCO POLIGONAL (6 segmentos)
    x_out = 0.70
    x_in = 0.425
    y_front = -0.50
    y_back = 0.00
    y_cav_back = -0.10
    z_base = 0.12
    z_spring = 0.62
    z_apex = 0.87
    z_lintel = 1.24
    arch_segs = 6

    # Perfil frontal (y_front)
    v_fl_bot = bm.verts.new((-x_out - j(0.008), y_front + j(0.007), z_base))
    v_fl_in_bot = bm.verts.new((-x_in + j(0.005), y_front + j(0.005), z_base))
    v_fr_in_bot = bm.verts.new((x_in + j(0.005), y_front + j(0.005), z_base))
    v_fr_bot = bm.verts.new((x_out + j(0.008), y_front + j(0.007), z_base))

    v_fl_mid = bm.verts.new((-x_out - j(0.010), y_front + j(0.009), z_spring + j(0.010)))
    v_fr_mid = bm.verts.new((x_out + j(0.010), y_front + j(0.009), z_spring + j(0.010)))

    # Arco frontal (7 vértices, de esquerda para direita)
    arch_front: list[bmesh.types.BMVert] = []
    for i in range(arch_segs + 1):
        ang = math.pi * (1.0 - i / arch_segs)
        ax = math.cos(ang) * x_in + j(0.005)
        az = z_spring + math.sin(ang) * (z_apex - z_spring) + j(0.006)
        ay = y_front + j(0.006)
        arch_front.append(bm.verts.new((ax, ay, az)))

    # Borda superior frontal (abaixo da prateleira)
    top_front_xs = [-x_out, -0.46, -0.23, 0.0, 0.23, 0.46, x_out]
    top_front: list[bmesh.types.BMVert] = []
    for idx, tx in enumerate(top_front_xs):
        jitter_x = j(0.008) if 0 < idx < len(top_front_xs) - 1 else j(0.006)
        top_front.append(bm.verts.new((tx + jitter_x, y_front + j(0.008), z_lintel)))

    # Pilares frontais e spandrel em volta do arco
    for q in (
        (v_fl_bot, v_fl_in_bot, arch_front[0], v_fl_mid),
        (v_fr_in_bot, v_fr_bot, v_fr_mid, arch_front[-1]),
        (v_fl_mid, arch_front[0], top_front[0]),
        (arch_front[-1], v_fr_mid, top_front[-1]),
    ):
        bm.faces.new(q).material_index = 0

    for i in range(arch_segs):
        bm.faces.new((arch_front[i], arch_front[i + 1], top_front[i + 1], top_front[i])).material_index = 0

    # Cavidade interna profunda (fundo inclinado levemente para frente no topo)
    v_bl_in_bot = bm.verts.new((-x_in + j(0.005), y_cav_back + j(0.005), z_base))
    v_br_in_bot = bm.verts.new((x_in + j(0.005), y_cav_back + j(0.005), z_base))
    arch_back: list[bmesh.types.BMVert] = []
    for i in range(arch_segs + 1):
        ang = math.pi * (1.0 - i / arch_segs)
        sin_a = math.sin(ang)
        ax = math.cos(ang) * (x_in - 0.025) + j(0.005)
        az = z_spring + sin_a * (z_apex - z_spring) + j(0.006)
        ay = y_cav_back - sin_a * 0.06 + j(0.005)
        arch_back.append(bm.verts.new((ax, ay, az)))

    # Paredes laterais internas e teto arqueado da fornalha (normais voltadas para DENTRO da cavidade)
    bm.faces.new((v_fl_in_bot, v_bl_in_bot, arch_back[0], arch_front[0])).material_index = 0
    bm.faces.new((v_br_in_bot, v_fr_in_bot, arch_front[-1], arch_back[-1])).material_index = 0
    for i in range(arch_segs):
        bm.faces.new((arch_front[i], arch_front[i + 1], arch_back[i + 1], arch_back[i])).material_index = 0

    # Parede de fundo da fornalha
    v_b_mid = bm.verts.new((0.0, y_cav_back - 0.01, (z_base + z_spring) * 0.5))
    bm.faces.new((v_bl_in_bot, v_br_in_bot, v_b_mid)).material_index = 0
    bm.faces.new((v_bl_in_bot, v_b_mid, arch_back[0])).material_index = 0
    bm.faces.new((v_b_mid, v_br_in_bot, arch_back[-1])).material_index = 0
    for i in range(arch_segs):
        bm.faces.new((v_b_mid, arch_back[i + 1], arch_back[i])).material_index = 0

    # Paredes externas laterais e traseira do corpo da fornalha (Y=0.0 fica plano na parede)
    v_bl_out_bot = bm.verts.new((-x_out, y_back, z_base))
    v_br_out_bot = bm.verts.new((x_out, y_back, z_base))
    v_bl_out_mid = bm.verts.new((-x_out, y_back, z_spring))
    v_br_out_mid = bm.verts.new((x_out, y_back, z_spring))
    v_bl_out_top = bm.verts.new((-x_out, y_back, z_lintel))
    v_br_out_top = bm.verts.new((x_out, y_back, z_lintel))

    for q in (
        (v_bl_out_bot, v_fl_bot, v_fl_mid, v_bl_out_mid),
        (v_bl_out_mid, v_fl_mid, top_front[0], v_bl_out_top),
        (v_fr_bot, v_br_out_bot, v_br_out_mid, v_fr_mid),
        (v_fr_mid, v_br_out_mid, v_br_out_top, top_front[-1]),
        (v_br_out_bot, v_bl_out_bot, v_bl_out_top, v_br_out_top),
    ):
        bm.faces.new(q).material_index = 0

    # 3. PRATELEIRA SUPERIOR DE MADEIRA VELHA E LEVEMENTE EMPENADA (~1.60m largura)
    xs_mantel = [-0.80, -0.40, 0.0, 0.40, 0.80]
    sags_z = [0.004, -0.011, -0.019, -0.010, 0.005]  # empenamento sutil no centro
    y_m_front = -0.585
    y_m_back = 0.00
    z_m_bot = 1.24
    z_m_top = 1.35

    aneis_mantel = []
    for x_m, sag in zip(xs_mantel, sags_z):
        y_f = y_m_front + rng.uniform(-0.008, 0.008)
        z_off = sag + rng.uniform(-0.004, 0.004)
        anel = [
            bm.verts.new((x_m, y_f, z_m_bot + z_off)),
            bm.verts.new((x_m, y_m_back, z_m_bot + sag * 0.5)),
            bm.verts.new((x_m, y_m_back, z_m_top + sag * 0.5)),
            bm.verts.new((x_m, y_f, z_m_top + z_off)),
        ]
        aneis_mantel.append(anel)

    for s in range(len(aneis_mantel) - 1):
        a0, a1 = aneis_mantel[s], aneis_mantel[s + 1]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((a0[k], a1[k], a1[kn], a0[kn])).material_index = 1

    bm.faces.new((aneis_mantel[0][3], aneis_mantel[0][2], aneis_mantel[0][1], aneis_mantel[0][0])).material_index = 1
    bm.faces.new((aneis_mantel[-1][0], aneis_mantel[-1][1], aneis_mantel[-1][2], aneis_mantel[-1][3])).material_index = 1

    # Dois suportes/mãos-francesas rústicas de madeira sob a borda da prateleira
    for sx in (-0.52, 0.52):
        _add_box_to_bmesh(
            bm,
            center=(sx, -0.535, 1.19),
            size=(0.09, 0.075, 0.095),
            mat_index=1,
            jitter=0.004,
            rng=rng,
        )

    # 4. DUTO DA CHAMINÉ AFUNILANDO SUAVEMENTE ATÉ O TETO (altura total ~2.60m)
    aneis_chamine_spec = [
        (1.35, 0.62, -0.46, 0.008),
        (1.94, 0.43, -0.36, 0.011),
        (2.60, 0.32, -0.30, 0.000),  # topo alinhado ao teto 2.60m
    ]
    aneis_chamine = []
    for z_c, hx, yf, amp in aneis_chamine_spec:
        dz = j(amp) if amp > 0 else 0.0
        aneis_chamine.append([
            bm.verts.new((-hx + j(0.010), yf + j(0.008), z_c + dz)),
            bm.verts.new((hx + j(0.010), yf + j(0.008), z_c + dz)),
            bm.verts.new((hx + j(0.008), y_back, z_c)),
            bm.verts.new((-hx + j(0.008), y_back, z_c)),
        ])

    for s in range(len(aneis_chamine) - 1):
        c0, c1 = aneis_chamine[s], aneis_chamine[s + 1]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((c0[k], c0[kn], c1[kn], c1[k])).material_index = 0

    # Tampa superior da chaminé no teto
    bm.faces.new(aneis_chamine[-1]).material_index = 0

    obj = _finalizar_objeto_mesh(bm, "Lareira_Corpo", [mat_pedra, mat_madeira], triangulate=True)
    _smart_uv_project_por_material(obj, angle_limit=1.15, island_margin=0.02)
    return obj


def criar_grade_ferro(pai: bpy.types.Object, mat_ferro: bpy.types.Material) -> bpy.types.Object:
    """Cria suporte/grade simples de ferro enferrujado no fundo da fornalha (~60 triângulos)."""
    bm = bmesh.new()

    # 2 travessas transversais (3 lados + tampas = 8 tris cada -> 16 tris)
    for y_bar in (-0.36, -0.22):
        _add_prism_bar(
            bm,
            Vector((-0.23, y_bar, 0.162)),
            Vector((0.23, y_bar, 0.162)),
            radius=0.015,
            sides=3,
            cap_start=True,
            cap_end=True,
            rot_offset=math.pi * 0.5,
        )

    # 4 barras longitudinais de apoio das toras (3 lados + tampas = 8 tris cada -> 32 tris)
    for x_bar in (-0.17, -0.057, 0.057, 0.17):
        _add_prism_bar(
            bm,
            Vector((x_bar, -0.39, 0.184)),
            Vector((x_bar, -0.19, 0.184)),
            radius=0.013,
            sides=3,
            cap_start=True,
            cap_end=True,
            rot_offset=math.pi * 0.5,
        )

    # 4 pés em pirâmide triangular (3 faces visíveis por pé -> 12 tris; total = 16 + 32 + 12 = 60 tris)
    for lx in (-0.19, 0.19):
        for ly in (-0.36, -0.22):
            base_verts = []
            for i in range(3):
                ang = (i / 3) * 2.0 * math.pi + 0.3
                base_verts.append(bm.verts.new((lx + math.cos(ang) * 0.017, ly + math.sin(ang) * 0.017, 0.12)))
            apex = bm.verts.new((lx, ly, 0.168))
            for i in range(3):
                nxt = (i + 1) % 3
                bm.faces.new((base_verts[nxt], base_verts[i], apex))

    obj = _finalizar_objeto_mesh(bm, "Grade_Ferro", [mat_ferro], triangulate=True)
    _cube_uv_project(obj, cube_size=0.25)
    obj.parent = pai
    return obj


def _popular_toras_empilhadas(bm: bmesh.types.BMesh, mat_index: int = 0) -> None:
    """Adiciona 4 toras pequenas empilhadas sobre a grade (6 lados, ~20 tris cada)."""
    rng = random.Random(3030)
    # (centro_x, centro_y, centro_z, comprimento, raio, rot_z_deg, rot_x_deg)
    toras_spec = [
        (-0.08, -0.29, 0.228, 0.34, 0.048, 80.0, 2.0),
        (0.08, -0.29, 0.230, 0.34, 0.050, 99.0, -3.0),
        (-0.01, -0.30, 0.285, 0.33, 0.046, 48.0, 5.0),
        (0.01, -0.29, 0.312, 0.31, 0.042, -52.0, -6.0),
    ]

    lados = 6
    for cx, cy, cz, comp, raio, rz_deg, rx_deg in toras_spec:
        rot = Euler((math.radians(rx_deg), 0.0, math.radians(rz_deg)), "XYZ").to_matrix()
        centro = Vector((cx, cy, cz))
        anel_a = []
        anel_b = []
        for s_idx, y_loc in enumerate((-comp * 0.5, comp * 0.5)):
            anel = anel_a if s_idx == 0 else anel_b
            for i in range(lados):
                ang = (i / lados) * 2.0 * math.pi
                r_j = raio + rng.uniform(-0.005, 0.005)
                p_local = Vector((math.cos(ang) * r_j, y_loc + rng.uniform(-0.007, 0.007), math.sin(ang) * r_j))
                anel.append(bm.verts.new(centro + rot @ p_local))

        for i in range(lados):
            nxt = (i + 1) % lados
            bm.faces.new((anel_a[i], anel_a[nxt], anel_b[nxt], anel_b[i])).material_index = mat_index
        bm.faces.new(list(reversed(anel_a))).material_index = mat_index
        bm.faces.new(anel_b).material_index = mat_index


def criar_lenha_apagada(pai: bpy.types.Object, mat_lenha: bpy.types.Material) -> bpy.types.Object:
    """Cria Lenha_Apagada (4 toras empilhadas sobre a grade)."""
    bm = bmesh.new()
    _popular_toras_empilhadas(bm, mat_index=0)
    obj = _finalizar_objeto_mesh(bm, "Lenha_Apagada", [mat_lenha], triangulate=True)
    _cube_uv_project(obj, cube_size=0.35)
    obj.parent = pai
    return obj


def criar_lenha_acesa_brasas(pai: bpy.types.Object, mat_brasas: bpy.types.Material) -> bpy.types.Object:
    """Cria Lenha_Acesa_Brasas: mesmas toras + monte de cinzas/brasas na base."""
    rng = random.Random(4040)
    bm = bmesh.new()
    _popular_toras_empilhadas(bm, mat_index=0)

    # Monte de cinzas e brasas na base sob a grade (z = 0.12 -> ~0.185)
    lados_monte = 8
    perimetro = []
    for i in range(lados_monte):
        ang = (i / lados_monte) * 2.0 * math.pi
        rx = 0.25 + rng.uniform(-0.025, 0.025)
        ry = 0.125 + rng.uniform(-0.015, 0.015)
        perimetro.append(bm.verts.new((math.cos(ang) * rx, -0.29 + math.sin(ang) * ry, 0.12)))

    anel_meio = []
    for i in range(lados_monte):
        ang = (i / lados_monte) * 2.0 * math.pi
        rx = 0.12 + rng.uniform(-0.015, 0.015)
        ry = 0.062 + rng.uniform(-0.010, 0.010)
        z_m = 0.162 + rng.uniform(-0.008, 0.012)
        anel_meio.append(bm.verts.new((math.cos(ang) * rx, -0.29 + math.sin(ang) * ry, z_m)))

    topo_monte = bm.verts.new((0.0, -0.29, 0.188))
    for i in range(lados_monte):
        nxt = (i + 1) % lados_monte
        bm.faces.new((perimetro[i], perimetro[nxt], anel_meio[nxt], anel_meio[i]))
        bm.faces.new((anel_meio[i], anel_meio[nxt], topo_monte))

    obj = _finalizar_objeto_mesh(bm, "Lenha_Acesa_Brasas", [mat_brasas], triangulate=True)
    _cube_uv_project(obj, cube_size=0.35)
    obj.parent = pai
    return obj


def criar_chamas_quads(pai: bpy.types.Object, mat_chamas: bpy.types.Material) -> bpy.types.Object:
    """Cria Chamas_Quads: 2 planos cruzados em 'X' (4 triângulos) com UVs 0..1."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    largura = 0.42
    altura = 0.44
    half_w = largura * 0.5

    # Local em torno da base das chamas (0, -0.29, 0.21) para facilitar flicker/escala no Godot
    base_pos = Vector((0.0, -0.29, 0.21))
    for ang_deg in (-45.0, 45.0):
        ang = math.radians(ang_deg)
        dx = math.cos(ang) * half_w
        dy = math.sin(ang) * half_w
        v0 = bm.verts.new((-dx, -dy, 0.0))
        v1 = bm.verts.new((dx, dy, 0.0))
        v2 = bm.verts.new((dx, dy, altura))
        v3 = bm.verts.new((-dx, -dy, altura))
        face = bm.faces.new((v0, v1, v2, v3))
        uvs = ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0))
        for loop, uv in zip(face.loops, uvs):
            loop[uv_layer].uv = uv

    obj = _finalizar_objeto_mesh(bm, "Chamas_Quads", [mat_chamas], triangulate=True)
    obj.location = base_pos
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

    # Caminhos de saída
    tex_pedra_path = os.path.join(PASTA_SAIDA, "tex_pedra_lareira_dread.png")
    tex_madeira_path = os.path.join(PASTA_SAIDA, "tex_madeira_prateleira_dread.png")
    tex_lenha_path = os.path.join(PASTA_SAIDA, "tex_lenha_seca_dread.png")
    tex_brasas_path = os.path.join(PASTA_SAIDA, "tex_brasas_acesas_dread.png")
    tex_ferro_path = os.path.join(PASTA_SAIDA, "tex_ferro_grade_dread.png")
    tex_chamas_path = os.path.join(PASTA_SAIDA, "tex_chamas_dread.png")
    glb_path = os.path.join(PASTA_SAIDA, "lareira_dread_fields.glb")
    blend_path = os.path.join(PASTA_SAIDA, "lareira_dread_fields.blend")

    # 1. Gerar texturas independentes
    _gerar_textura_madeira_prateleira(tex_madeira_path)
    _gerar_textura_lenha_seca(tex_lenha_path)
    _gerar_textura_brasas_acesas(tex_brasas_path)
    _gerar_textura_ferro_grade(tex_ferro_path)
    _gerar_textura_chamas(tex_chamas_path)

    # Criar materiais base (pedra recebe a imagem após gerar UVs da malha)
    mat_pedra_temp = bpy.data.materials.new(name="Mat_Pedra_Lareira")
    mat_madeira = _criar_material_dread("Mat_Madeira_Prateleira", tex_madeira_path)
    mat_ferro = _criar_material_dread("Mat_Ferro_Grade", tex_ferro_path)
    mat_lenha = _criar_material_dread("Mat_Lenha_Seca", tex_lenha_path)
    mat_brasas = _criar_material_dread(
        "Mat_Brasas_Acesas",
        tex_brasas_path,
        emissivo=True,
        emission_strength=1.8,
    )
    mat_chamas = _criar_material_dread(
        "Mat_Chamas_Dread",
        tex_chamas_path,
        emissivo=True,
        emission_strength=1.5,
        alpha_clip=True,
        double_sided=True,
    )

    # 2. Modelar Lareira_Corpo e gerar tex_pedra_lareira_dread com fuligem na boca
    lareira_corpo = criar_lareira_corpo(mat_pedra_temp, mat_madeira)
    _gerar_textura_pedra_lareira(lareira_corpo, tex_pedra_path)
    mat_pedra = _criar_material_dread("Mat_Pedra_Lareira_Final", tex_pedra_path)
    lareira_corpo.data.materials[0] = mat_pedra
    bpy.data.materials.remove(mat_pedra_temp)
    mat_pedra.name = "Mat_Pedra_Lareira"

    # 3. Modelar objetos filhos
    grade_ferro = criar_grade_ferro(lareira_corpo, mat_ferro)
    lenha_apagada = criar_lenha_apagada(lareira_corpo, mat_lenha)
    lenha_acesa = criar_lenha_acesa_brasas(lareira_corpo, mat_brasas)
    chamas_quads = criar_chamas_quads(lareira_corpo, mat_chamas)

    todos = [lareira_corpo, grade_ferro, lenha_apagada, lenha_acesa, chamas_quads]

    # 4. Contagem de triângulos e exportação GLB
    total_tris = 0
    print("\n=== RELATORIO MALHA LAREIRA DREAD FIELDS ===")
    for obj in todos:
        tris = _contar_triangulos(obj)
        total_tris += tris
        pai_nome = obj.parent.name if obj.parent else "RAIZ"
        print(f" - {obj.name:20s} | pai: {pai_nome:14s} | triangulos: {tris:4d} | scale: {tuple(round(s, 3) for s in obj.scale)}")
    print(f" TOTAL TRIANGULOS: {total_tris}")

    _exportar_glb(todos, glb_path)
    print(f" GLB exportado em: {glb_path}")

    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f" BLEND salvo em: {blend_path}\n")


if __name__ == "__main__":
    main()
