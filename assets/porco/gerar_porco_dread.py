"""Gera Porco de Fazenda Low-Poly sem olhos (superfície ocular lisa) estilo PS1/PS2 para Godot 4 (Delusio).

Baseado no model sheet ortográfico (`porcoModelshee.jpg`), sem globos oculares e com
a região da face/têmpora onde ficavam os olhos lisa e contínua:
- `Porco_Corpo`: malha manifold simétrica em Flat Shading com espinha marcada,
  costelas/flanco sutilmente esculpidos, cabeça com testa côncava, focinho
  achatado com narinas recuadas, mandíbula inferior separada por fenda bucal,
  orelhas dobradas/caídas proeminentes, rabo curto enrolado e 4 patas integradas
  ao tronco com jarrete traseiro e cascos em cunha.
- Gera `tex_pele_porco_dread.png` (512x512) e exporta `porco_dread_fields.glb`
  com pivô em `(0, 0, 0)` no chão entre as patas.

Uso no Blender (CLI):
    blender --background --python gerar_porco_dread.py
Ou com Flatpak:
    flatpak run org.blender.Blender --background --python gerar_porco_dread.py
"""

from __future__ import annotations

import math
import os

import bmesh
import bpy
from mathutils import Vector
import numpy as np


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
    """Hash determinístico 3D vetorizado."""
    n = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 1597334677) & 0x7FFFFFFF
    n = (n ^ (n >> 13)) * 1274126177
    n = (n ^ (n >> 16)) & 0x7FFFFFFF
    return n.astype(np.float32) / 2147483647.0


def _noise_3d(x: np.ndarray, y: np.ndarray, z: np.ndarray, seed: int) -> np.ndarray:
    """Value noise 3D vetorizado (0..1) para pintura espacial contínua sem emendas."""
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
    h, w, _ = rgba.shape
    img = bpy.data.images.new(nome, width=w, height=h, alpha=True)
    img.pixels.foreach_set(np.clip(rgba, 0.0, 1.0).astype(np.float32).ravel())
    img.filepath_raw = caminho
    img.file_format = "PNG"
    img.save()
    return caminho


# ---------------------------------------------------------------------------
# Geração da textura retrô baseada na referência (Pele 3D bake)
# ---------------------------------------------------------------------------


def _avaliar_pele_porco_3d(px: np.ndarray, py: np.ndarray, pz: np.ndarray, seed: int = 9201) -> np.ndarray:
    """Calcula sRGB (N, 3) fiel ao model sheet: pele rosa-pálido acinzentada com costelas, lama seca e face lisa."""
    grao = _noise_3d(px * 46.0, py * 46.0, pz * 46.0, seed)
    poros = _noise_3d(px * 18.0, py * 18.0, pz * 18.0, seed + 3)
    mancha_grande = _noise_3d(px * 6.5, py * 6.5, pz * 6.5, seed + 7)
    respingo = _noise_3d(px * 15.0, py * 15.0, pz * 15.0, seed + 13)

    # 1. Pele rosa-pálido acinzentado/doente (sRGB fiel ao model sheet)
    lum = 0.67 + 0.06 * (poros - 0.5) - 0.08 * mancha_grande + (grao - 0.5) * 0.045
    r = lum * 1.05
    g = lum * 0.93
    b = lum * 0.90

    # 2. Costelas sutilmente marcadas no flanco (py entre -0.22 e +0.16, pz entre 0.36 e 0.58)
    zona_costela = (
        np.clip((0.18 - py) / 0.08, 0.0, 1.0)
        * np.clip((py + 0.22) / 0.08, 0.0, 1.0)
        * np.clip(1.0 - np.abs(pz - 0.48) / 0.13, 0.0, 1.0)
        * np.clip((np.abs(px) - 0.14) / 0.05, 0.0, 1.0)
    )
    onda_costela = np.power(np.clip(np.sin((py + pz * 0.18) * 36.0 + mancha_grande * 0.7), 0.0, 1.0), 3.0)
    fator_costela = zona_costela * onda_costela * 0.48
    r = r * (1.0 - fator_costela) + 0.35 * fator_costela
    g = g * (1.0 - fator_costela) + 0.28 * fator_costela
    b = b * (1.0 - fator_costela) + 0.26 * fator_costela

    # 3. Sujeira seca no dorso / espinha (pz > 0.63) e respingos de lama secos e granulados no flanco
    quebra_seca = _noise_3d(px * 26.0, py * 26.0, pz * 26.0, seed + 23)
    ruido_dorso = np.clip((mancha_grande * 0.50 + respingo * 0.30 + quebra_seca * 0.20 - 0.50) / 0.18, 0.0, 1.0)
    sujeira_dorso = np.clip((pz - 0.61) / 0.10, 0.0, 1.0) * ruido_dorso * 0.85

    # Manchas de lama com bordas secas irregulares (respingos de lama do model sheet)
    mancha_asym = _noise_3d(px * 7.5 + 1.4, py * 7.0 - 0.8, pz * 7.5 + 0.5, seed + 19)
    respingo_nitido = np.clip((mancha_asym * 0.45 + respingo * 0.30 + quebra_seca * 0.25 - 0.60) / 0.09, 0.0, 1.0)
    mask_flanco = np.clip((0.44 - py) / 0.10, 0.0, 1.0) * np.clip((py + 0.36) / 0.14, 0.0, 1.0)
    mancha_flanco = respingo_nitido * mask_flanco * 0.82

    # Rabo levemente mais sujo/escuro apenas no cilindro do rabo (sem vazar na garupa)
    sujeira_rabo = (
        np.clip((py - 0.444) / 0.014, 0.0, 1.0)
        * np.clip((0.038 - np.abs(px)) / 0.018, 0.0, 1.0)
        * np.clip((pz - 0.545) / 0.020, 0.0, 1.0)
        * (0.55 + 0.25 * quebra_seca)
    )

    # Sulco glúteo traseiro suavemente sombreado para leitura na vista traseira
    sulco_traseiro = (
        np.clip((py - 0.38) / 0.06, 0.0, 1.0)
        * np.clip((0.032 - np.abs(px)) / 0.025, 0.0, 1.0)
        * np.clip(1.0 - np.abs(pz - 0.42) / 0.12, 0.0, 1.0)
        * 0.55
    )

    # 4. Lama seca nas patas (pz < 0.24) e barriga (pz < 0.31)
    lama_patas = np.clip((0.24 - pz) / 0.15, 0.0, 1.0) * (0.45 + 0.55 * np.clip((respingo - 0.28) / 0.45, 0.0, 1.0))
    lama_barriga = (
        np.clip((0.31 - pz) / 0.09, 0.0, 1.0)
        * np.clip((0.18 - np.abs(px)) / 0.08, 0.0, 1.0)
        * (0.45 + 0.55 * respingo)
    )
    fator_lama = np.clip(
        np.maximum.reduce([sujeira_dorso, mancha_flanco, lama_patas, lama_barriga * 0.85, sulco_traseiro, sujeira_rabo]),
        0.0,
        0.92,
    )

    lama_r = 0.23 + 0.05 * grao
    lama_g = 0.17 + 0.04 * grao
    lama_b = 0.13 + 0.03 * grao
    r = r * (1.0 - fator_lama) + lama_r * fator_lama
    g = g * (1.0 - fator_lama) + lama_g * fator_lama
    b = b * (1.0 - fator_lama) + lama_b * fator_lama

    # 5. Orelhas levemente sombreadas por baixo da dobra
    eh_orelha_sombra = (np.abs(px) > 0.13) & (py < -0.40) & (py > -0.64) & (pz > 0.48) & (pz < 0.59)
    fator_orelha = np.where(eh_orelha_sombra, 0.28 + 0.14 * mancha_grande, 0.0)
    r = r * (1.0 - fator_orelha) + 0.28 * fator_orelha
    g = g * (1.0 - fator_orelha) + 0.21 * fator_orelha
    b = b * (1.0 - fator_orelha) + 0.19 * fator_orelha

    # 6. Focinho rosado-sujo (py < -0.715) + fenda bucal escura (região dos olhos mantida lisa)
    focinho_rosa = np.clip((-0.715 - py) / 0.045, 0.0, 1.0) * np.clip((pz - 0.340) / 0.03, 0.0, 1.0)
    r = r * (1.0 - focinho_rosa * 0.52) + (0.52 + 0.04 * grao) * (focinho_rosa * 0.52)
    g = g * (1.0 - focinho_rosa * 0.64) + (0.34 + 0.03 * grao) * (focinho_rosa * 0.64)
    b = b * (1.0 - focinho_rosa * 0.64) + (0.32 + 0.03 * grao) * (focinho_rosa * 0.64)

    # Fenda da boca escura entre focinho e mandíbula inferior
    dist_boca = np.abs(pz - 0.342)
    eh_fenda_boca = (py < -0.580) & (py > -0.730) & (dist_boca < 0.015) & (np.abs(px) < 0.065)
    fator_boca = np.where(eh_fenda_boca, np.clip((0.015 - dist_boca) / 0.010, 0.0, 1.0) * 0.88, 0.0)
    r = r * (1.0 - fator_boca) + 0.08 * fator_boca
    g = g * (1.0 - fator_boca) + 0.055 * fator_boca
    b = b * (1.0 - fator_boca) + 0.05 * fator_boca

    # Narinas bem escuras na ponta do focinho (x ~ +-0.020, y < -0.745, z ~ 0.392)
    dist_narina = np.sqrt((np.abs(px) - 0.020) ** 2 + (pz - 0.392) ** 2)
    eh_narina = (py < -0.745) & (dist_narina < 0.0135)
    r = np.where(eh_narina, 0.07 + 0.02 * grao, r)
    g = np.where(eh_narina, 0.04 + 0.015 * grao, g)
    b = np.where(eh_narina, 0.04 + 0.015 * grao, b)

    # 7. Cascos escuros na base das 4 patas (pz <= 0.075)
    casco = np.clip((0.078 - pz) / 0.022, 0.0, 1.0)
    r = r * (1.0 - casco) + (0.11 + 0.025 * grao) * casco
    g = g * (1.0 - casco) + (0.09 + 0.02 * grao) * casco
    b = b * (1.0 - casco) + (0.08 + 0.018 * grao) * casco

    return np.stack([np.clip(r, 0.03, 0.85), np.clip(g, 0.03, 0.78), np.clip(b, 0.03, 0.75)], axis=-1)


def _gerar_textura_pele_porco(obj_porco: bpy.types.Object, caminho: str) -> str:
    """Rasteriza textura 512x512 alinhada às UVs do corpo do porco com granulação PS1/PS2."""
    tam = 512
    rng = np.random.default_rng(9209)

    yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
    bg_rgb = _avaliar_pele_porco_3d(
        (xx / tam) * 0.42 - 0.21,
        (yy / tam) * 1.25 - 0.75,
        np.full_like(xx, 0.48),
    ).reshape(tam, tam, 3)

    img_rgb = bg_rgb.copy()
    mask_ilhas = np.zeros((tam, tam), dtype=bool)

    mesh = obj_porco.data
    mesh.calc_loop_triangles()
    uv_layer = mesh.uv_layers.active
    if uv_layer is not None:
        uv_data = uv_layer.data
        verts = mesh.vertices
        for tri in mesh.loop_triangles:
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

            inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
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

            rgb_tri = _avaliar_pele_porco_3d(wx, wy, wz)
            sub_img = img_rgb[ymin : ymax + 1, xmin : xmax + 1]
            sub_mask = mask_ilhas[ymin : ymax + 1, xmin : xmax + 1]
            sub_img[inside] = rgb_tri
            sub_mask[inside] = True

        # Dilatação 4px para evitar seams de UV em Nearest/Closest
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

    # Granulação PS1/PS2 sutil em blocos 2x2 texels para estética retrô fiel
    grao_2x2 = rng.normal(0.0, 0.014, (tam // 2, tam // 2, 1)).astype(np.float32)
    grao_ps2 = np.repeat(np.repeat(grao_2x2, 2, axis=0), 2, axis=1)
    img_rgb = np.clip(img_rgb + grao_ps2, 0.03, 0.85)
    rgba = np.concatenate([img_rgb, np.ones((tam, tam, 1), dtype=np.float32)], axis=-1)
    return _salvar_imagem_rgba("tex_pele_porco_dread", rgba, caminho)


# ---------------------------------------------------------------------------
# Material Principled BSDF (Closest, Pele 100% Fosca)
# ---------------------------------------------------------------------------

def _criar_material_pele(caminho_textura: str) -> bpy.types.Material:
    mat = bpy.data.materials.new(name="Mat_Pele_Porco")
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
# Helpers de BMesh e Modelagem Anatômica Manifold Fiel ao Model Sheet
# ---------------------------------------------------------------------------

def _aplicar_flat_shading(obj: bpy.types.Object) -> None:
    for poly in obj.data.polygons:
        poly.use_smooth = False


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


def _criar_anel_9(
    bm: bmesh.types.BMesh,
    y: float,
    pts_lado: tuple[
        tuple[float, float],
        tuple[float, float],
        tuple[float, float],
        tuple[float, float],
        tuple[float, float],
    ],
) -> list[bmesh.types.BMVert]:
    """Cria anel simétrico de 9 vértices: 0=espinha, 1..4=esquerda(+X), 5..8=direita(-X)."""
    (x0, z0), (x1, z1), (x2, z2), (x3, z3), (x4, z4) = pts_lado
    coords = [
        (x0, y, z0),   # 0: espinha dorsal / topo
        (x1, y, z1),   # 1: dorso superior esquerdo
        (x2, y, z2),   # 2: flanco esquerdo
        (x3, y, z3),   # 3: quadril/ombro inferior esquerdo
        (x4, y, z4),   # 4: barriga esquerda
        (-x4, y, z4),  # 5: barriga direita
        (-x3, y, z3),  # 6: quadril/ombro inferior direito
        (-x2, y, z2),  # 7: flanco direito
        (-x1, y, z1),  # 8: dorso superior direito
    ]
    return [bm.verts.new(c) for c in coords]


def _conectar_aneis_quad(
    bm: bmesh.types.BMesh,
    loop_a: list[bmesh.types.BMVert],
    loop_b: list[bmesh.types.BMVert],
) -> None:
    n = len(loop_a)
    for i in range(n):
        nxt = (i + 1) % n
        bm.faces.new((loop_a[i], loop_a[nxt], loop_b[nxt], loop_b[i]))


def _extrudar_perna_integrada(
    bm: bmesh.types.BMesh,
    loop_raiz: list[bmesh.types.BMVert],
    secoes: list[tuple[float, float, float, float, float]],
) -> None:
    """Extruda uma pata manifold a partir de um quad da barriga/flanco até o casco no chão (z=0).

    `loop_raiz`: [front_outer, front_inner, back_inner, back_outer].
    Cada seção: (x_in, x_out, y_front, y_back, z).
    """
    atual = loop_raiz
    for x_in, x_out, y_f, y_b, z in secoes:
        prox = [
            bm.verts.new((x_out, y_f, z)),
            bm.verts.new((x_in, y_f, z)),
            bm.verts.new((x_in, y_b, z)),
            bm.verts.new((x_out, y_b, z)),
        ]
        _conectar_aneis_quad(bm, atual, prox)
        atual = prox
    bm.faces.new(list(reversed(atual)))


def _extrudar_orelha_dobrada(
    bm: bmesh.types.BMesh,
    quad_cranio: list[bmesh.types.BMVert],
    lado: float,
) -> None:
    """Cria inset manifold no crânio e extruda orelha larga dobrada para fora, frente e baixo.

    `quad_cranio` em ordem CCW olhando de fora: [back_top, back_bot, front_bot, front_top].
    """
    c = sum((v.co for v in quad_cranio), Vector((0.0, 0.0, 0.0))) / 4.0
    # Raiz estreita na parte superior-lateral do crânio (z ~ 0.54..0.60)
    raiz = [
        bm.verts.new((lado * 0.112, -0.430, 0.592)),  # back_top
        bm.verts.new((lado * 0.125, -0.430, 0.542)),  # back_bot
        bm.verts.new((lado * 0.115, -0.505, 0.535)),  # front_bot
        bm.verts.new((lado * 0.102, -0.505, 0.585)),  # front_top
    ]
    for i in range(4):
        nxt = (i + 1) % 4
        bm.faces.new((quad_cranio[i], quad_cranio[nxt], raiz[nxt], raiz[i]))

    # Dobra superior da orelha projetando-se para fora (+X) e ligeiramente acima do crânio
    dobra = [
        bm.verts.new((lado * 0.172, -0.435, 0.618)),  # back_top
        bm.verts.new((lado * 0.168, -0.440, 0.585)),  # back_bot
        bm.verts.new((lado * 0.158, -0.535, 0.585)),  # front_bot
        bm.verts.new((lado * 0.160, -0.530, 0.618)),  # front_top
    ]
    _conectar_aneis_quad(bm, raiz, dobra)

    # Aba caída larga apontando para fora, baixo (-Z) e frente (-Y) sobre a lateral da cabeça
    aba_ponta = [
        bm.verts.new((lado * 0.222, -0.468, 0.520)),  # back_top
        bm.verts.new((lado * 0.214, -0.474, 0.502)),  # back_bot
        bm.verts.new((lado * 0.204, -0.605, 0.498)),  # front_bot (ponta)
        bm.verts.new((lado * 0.210, -0.600, 0.516)),  # front_top (ponta)
    ]
    _conectar_aneis_quad(bm, dobra, aba_ponta)
    bm.faces.new(aba_ponta)


def _fechar_traseira_com_rabo(
    bm: bmesh.types.BMesh,
    ring0: list[bmesh.types.BMVert],
) -> None:
    """Fecha a traseira com nádegas arredondadas, sulco glúteo profundo e rabo enrolado."""
    # Centro glúteo bem recuado para formar sulco nítido entre as nádegas esquerda/direita
    c_topo = bm.verts.new((0.0, 0.438, 0.545))
    c_meio = bm.verts.new((0.0, 0.412, 0.438))
    c_baixo = bm.verts.new((0.0, 0.390, 0.322))

    # Nádega esquerda (+X) e direita (-X)
    bm.faces.new((ring0[0], ring0[1], c_topo))
    bm.faces.new((ring0[1], ring0[2], c_meio, c_topo))
    bm.faces.new((ring0[2], ring0[3], c_baixo, c_meio))
    bm.faces.new((ring0[3], ring0[4], c_baixo))
    bm.faces.new((ring0[4], ring0[5], c_baixo))

    bm.faces.new((ring0[0], c_topo, ring0[8]))
    bm.faces.new((ring0[8], c_topo, c_meio, ring0[7]))
    bm.faces.new((ring0[7], c_meio, c_baixo, ring0[6]))
    bm.faces.new((ring0[6], c_baixo, ring0[5]))

    # Rabo curto enrolado no topo da garupa (visível tanto de lado quanto de trás)
    pontos = (
        (Vector((0.0, 0.434, 0.552)), 0.013),
        (Vector((0.016, 0.468, 0.572)), 0.010),
        (Vector((0.026, 0.482, 0.614)), 0.008),
        (Vector((0.008, 0.460, 0.642)), 0.006),
        (Vector((-0.012, 0.446, 0.622)), 0.004),
    )
    aneis: list[list[bmesh.types.BMVert]] = []
    for i, (centro, raio) in enumerate(pontos):
        if i < len(pontos) - 1:
            tang = (pontos[i + 1][0] - centro).normalized()
        else:
            tang = (centro - pontos[i - 1][0]).normalized()
        ref = Vector((1.0, 0.0, 0.0)) if abs(tang.x) < 0.85 else Vector((0.0, 0.0, 1.0))
        u = ref.cross(tang).normalized() * raio
        v = tang.cross(u).normalized() * raio
        aneis.append([
            bm.verts.new(centro - u - v),
            bm.verts.new(centro + u - v),
            bm.verts.new(centro + u + v),
            bm.verts.new(centro - u + v),
        ])

    bm.faces.new(list(reversed(aneis[0])))
    for k in range(len(aneis) - 1):
        _conectar_aneis_quad(bm, aneis[k], aneis[k + 1])
    bm.faces.new(aneis[-1])


def _construir_focinho_e_mandibula(
    bm: bmesh.types.BMesh,
    ring8: list[bmesh.types.BMVert],
) -> None:
    """Divide a frente da cabeça em focinho superior (com narinas recuadas) e mandíbula inferior separada."""
    # Vértices de divisão da boca em Y = -0.595 (fenda bucal em V estreita como no model sheet)
    u_l = bm.verts.new((0.048, -0.598, 0.352))
    u_r = bm.verts.new((-0.048, -0.598, 0.352))
    l_l = bm.verts.new((0.042, -0.595, 0.344))
    l_r = bm.verts.new((-0.042, -0.595, 0.344))

    # Cantos e fundo da fenda bucal (mantém topologia 100% manifold)
    bm.faces.new((ring8[2], ring8[3], l_l, u_l))
    bm.faces.new((ring8[7], u_r, l_r, ring8[6]))
    bm.faces.new((u_l, l_l, l_r, u_r))

    # Anel intermediário do focinho (ponte nasal côncava em Y = -0.668)
    snout_mid = [
        bm.verts.new((0.0, -0.668, 0.448)),     # topo ponte nasal
        bm.verts.new((0.050, -0.668, 0.436)),   # sup esq
        bm.verts.new((0.068, -0.668, 0.390)),   # lat esq
        bm.verts.new((0.048, -0.668, 0.348)),   # inf esq
        bm.verts.new((-0.048, -0.668, 0.348)),  # inf dir
        bm.verts.new((-0.068, -0.668, 0.390)),  # lat dir
        bm.verts.new((-0.050, -0.668, 0.436)),  # sup dir
    ]
    snout_root = [ring8[0], ring8[1], ring8[2], u_l, u_r, ring8[7], ring8[8]]
    _conectar_aneis_quad(bm, snout_root, snout_mid)

    # Ponta do focinho achatada e levemente arrebitada (Y = -0.762)
    snout_tip = [
        bm.verts.new((0.0, -0.755, 0.432)),     # topo disco
        bm.verts.new((0.044, -0.756, 0.422)),   # sup esq
        bm.verts.new((0.058, -0.760, 0.388)),   # lat esq
        bm.verts.new((0.042, -0.764, 0.350)),   # inf esq
        bm.verts.new((-0.042, -0.764, 0.350)),  # inf dir
        bm.verts.new((-0.058, -0.760, 0.388)),  # lat dir
        bm.verts.new((-0.044, -0.756, 0.422)),  # sup dir
    ]
    _conectar_aneis_quad(bm, snout_mid, snout_tip)

    # Borda do disco nasal + centro levemente recuado (sugere narinas fundas)
    disco_inner = []
    for v in snout_tip:
        disco_inner.append(
            bm.verts.new((v.co.x * 0.72, v.co.y - 0.005, 0.391 + (v.co.z - 0.391) * 0.72))
        )
    _conectar_aneis_quad(bm, snout_tip, disco_inner)
    centro_disco = bm.verts.new((0.0, -0.756, 0.391))
    for i in range(len(disco_inner)):
        nxt = (i + 1) % len(disco_inner)
        bm.faces.new((disco_inner[i], disco_inner[nxt], centro_disco))

    # Mandíbula inferior afilada e inclinada em V estreito sob o focinho
    jaw_root = [l_l, ring8[3], ring8[4], ring8[5], ring8[6], l_r]
    jaw_mid = [
        bm.verts.new((0.032, -0.658, 0.344)),
        bm.verts.new((0.038, -0.658, 0.322)),
        bm.verts.new((0.020, -0.658, 0.304)),
        bm.verts.new((-0.020, -0.658, 0.304)),
        bm.verts.new((-0.038, -0.658, 0.322)),
        bm.verts.new((-0.032, -0.658, 0.344)),
    ]
    _conectar_aneis_quad(bm, jaw_root, jaw_mid)

    jaw_tip = [
        bm.verts.new((0.018, -0.715, 0.346)),
        bm.verts.new((0.020, -0.715, 0.332)),
        bm.verts.new((0.010, -0.708, 0.322)),
        bm.verts.new((-0.010, -0.708, 0.322)),
        bm.verts.new((-0.020, -0.715, 0.332)),
        bm.verts.new((-0.018, -0.715, 0.346)),
    ]
    _conectar_aneis_quad(bm, jaw_mid, jaw_tip)
    bm.faces.new(jaw_tip)


def criar_porco_corpo(mat_pele: bpy.types.Material) -> bpy.types.Object:
    """Cria `Porco_Corpo` (~1.25m compr., ~0.72m alt., ~0.42m larg., frente -Y -> Godot +Z)."""
    bm = bmesh.new()

    # Perfis longitudinais da traseira (+Y) até a linha dos olhos/bochecha (-Y)
    # Cada tupla: (y, ((0, z_spine), (x1, z1), (x2, z2), (x3, z3), (x4, z4)))
    perfis = (
        # 0: Traseira / Garupa (nádegas salientes ao lado do sulco glúteo, curva suave até a coxa)
        (0.432, ((0.0, 0.562), (0.118, 0.530), (0.155, 0.435), (0.118, 0.352), (0.052, 0.324))),
        # 1: Coxa traseira (borda posterior)
        (0.365, ((0.0, 0.675), (0.145, 0.615), (0.195, 0.475), (0.160, 0.325), (0.068, 0.290))),
        # 2: Coxa traseira (borda anterior) + pico da espinha (z=0.722, larg=0.420)
        (0.215, ((0.0, 0.722), (0.155, 0.645), (0.210, 0.480), (0.165, 0.310), (0.072, 0.265))),
        # 3: Meio-dorso / Costelas
        (0.025, ((0.0, 0.715), (0.155, 0.635), (0.205, 0.470), (0.150, 0.295), (0.065, 0.242))),
        # 4: Peito / Ombro (borda posterior da pata dianteira)
        (-0.145, ((0.0, 0.680), (0.150, 0.605), (0.202, 0.455), (0.155, 0.295), (0.065, 0.252))),
        # 5: Ombro (borda anterior da pata dianteira)
        (-0.295, ((0.0, 0.652), (0.140, 0.582), (0.185, 0.445), (0.146, 0.295), (0.062, 0.265))),
        # 6: Pescoço curto / base posterior das orelhas
        (-0.415, ((0.0, 0.625), (0.115, 0.575), (0.152, 0.455), (0.115, 0.335), (0.050, 0.275))),
        # 7: Coroa do crânio / frente da base das orelhas
        (-0.510, ((0.0, 0.635), (0.105, 0.585), (0.142, 0.460), (0.100, 0.345), (0.045, 0.290))),
        # 8: Linha dos olhos / bochecha anterior
        (-0.590, ((0.0, 0.535), (0.062, 0.520), (0.098, 0.435), (0.070, 0.325), (0.036, 0.295))),
    )

    aneis = [_criar_anel_9(bm, y, pts) for y, pts in perfis]

    # Índices de segmentos que terão extrusão especial nas faces laterais/inferiores
    for k in range(len(aneis) - 1):
        a = aneis[k]
        b = aneis[k + 1]
        for i in range(9):
            nxt = (i + 1) % 9
            # Pula quads das patas traseiras (k=1: i=3 esq, i=5 dir)
            if k == 1 and i in (3, 5):
                continue
            # Pula quads das patas dianteiras (k=4: i=3 esq, i=5 dir)
            if k == 4 and i in (3, 5):
                continue
            # Pula quads das orelhas (k=6: i=1 esq, i=7 dir)
            if k == 6 and i in (1, 7):
                continue
            bm.faces.new((a[i], a[nxt], b[nxt], b[i]))

    # Traseira com sulco glúteo e rabo enrolado
    _fechar_traseira_com_rabo(bm, aneis[0])

    # Patas traseiras integradas ao tronco (k=1..2) com jarrete marcado e casco em cunha no chão z=0
    # Esq (+X): [front_outer=b[3], front_inner=b[4], back_inner=a[4], back_outer=a[3]]
    _extrudar_perna_integrada(
        bm,
        [aneis[2][3], aneis[2][4], aneis[1][4], aneis[1][3]],
        [
            (0.080, 0.148, 0.260, 0.390, 0.235),  # coxa média
            (0.085, 0.138, 0.305, 0.415, 0.185),  # jarrete saliente para trás
            (0.086, 0.134, 0.265, 0.345, 0.072),  # tornozelo inclinado para frente
            (0.084, 0.140, 0.232, 0.335, 0.000),  # casco em cunha no chão (z=0)
        ],
    )
    # Dir (-X): espelhada em X
    _extrudar_perna_integrada(
        bm,
        [aneis[2][5], aneis[2][6], aneis[1][6], aneis[1][5]],
        [
            (-0.148, -0.080, 0.260, 0.390, 0.235),
            (-0.138, -0.085, 0.305, 0.415, 0.185),
            (-0.134, -0.086, 0.265, 0.345, 0.072),
            (-0.140, -0.084, 0.232, 0.335, 0.000),
        ],
    )

    # Patas dianteiras integradas ao tronco (k=4..5) com joelho/tornozelo e casco no chão z=0
    _extrudar_perna_integrada(
        bm,
        [aneis[5][3], aneis[5][4], aneis[4][4], aneis[4][3]],
        [
            (0.075, 0.138, -0.295, -0.195, 0.195),  # joelho
            (0.080, 0.130, -0.310, -0.235, 0.072),  # tornozelo
            (0.078, 0.135, -0.342, -0.245, 0.000),  # casco no chão (z=0)
        ],
    )
    _extrudar_perna_integrada(
        bm,
        [aneis[5][5], aneis[5][6], aneis[4][6], aneis[4][5]],
        [
            (-0.138, -0.075, -0.295, -0.195, 0.195),
            (-0.130, -0.080, -0.310, -0.235, 0.072),
            (-0.135, -0.078, -0.342, -0.245, 0.000),
        ],
    )

    # Orelhas dobradas/caídas proeminentes (k=6..7)
    _extrudar_orelha_dobrada(
        bm,
        [aneis[6][1], aneis[6][2], aneis[7][2], aneis[7][1]],
        lado=1.0,
    )
    _extrudar_orelha_dobrada(
        bm,
        [aneis[7][8], aneis[7][7], aneis[6][7], aneis[6][8]],
        lado=-1.0,
    )

    # Focinho com narinas recuadas + mandíbula inferior separada pela fenda bucal
    # (região lateral da cabeça entre k=7..8 mantida lisa e contínua, sem órbitas/olhos)
    _construir_focinho_e_mandibula(bm, aneis[8])

    obj = _finalizar_objeto_mesh(bm, "Porco_Corpo", [mat_pele], triangulate=True)

    # Smart UV Project limpo
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(
        angle_limit=1.15,
        island_margin=0.02,
        area_weight=0.0,
        correct_aspect=True,
        scale_to_bounds=True,
    )
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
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

    tex_pele_path = os.path.join(PASTA_SAIDA, "tex_pele_porco_dread.png")
    glb_path = os.path.join(PASTA_SAIDA, "porco_dread_fields.glb")
    blend_path = os.path.join(PASTA_SAIDA, "porco_dread_fields.blend")

    # 1. Modelar Porco_Corpo (sem olhos, região facial lisa) e rasterizar tex_pele_porco_dread (512x512)
    mat_pele_temp = bpy.data.materials.new(name="Mat_Pele_Porco_Temp")
    porco_corpo = criar_porco_corpo(mat_pele_temp)
    _gerar_textura_pele_porco(porco_corpo, tex_pele_path)
    mat_pele = _criar_material_pele(tex_pele_path)
    porco_corpo.data.materials[0] = mat_pele
    bpy.data.materials.remove(mat_pele_temp)

    todos = [porco_corpo]

    # 4. Relatório dimensional e contagem de triângulos
    pts = [porco_corpo.matrix_world @ Vector(b) for b in porco_corpo.bound_box]
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    zs = [p.z for p in pts]

    total_tris = 0
    print("\n=== RELATORIO MALHA PORCO DREAD FIELDS ===")
    for obj in todos:
        tris = _contar_triangulos(obj)
        total_tris += tris
        pai_nome = obj.parent.name if obj.parent else "RAIZ"
        print(f" - {obj.name:16s} | pai: {pai_nome:14s} | triangulos: {tris:4d} | scale: {tuple(round(s, 3) for s in obj.scale)}")
    print(f" TOTAL TRIANGULOS: {total_tris}")
    print(
        f" DIMENSOES (m)   : compr(Y)={max(ys) - min(ys):.3f} | "
        f"alt(Z)={max(zs) - min(zs):.3f} | larg(X)={max(xs) - min(xs):.3f}"
    )

    _exportar_glb(todos, glb_path)
    print(f" GLB exportado em: {glb_path}")

    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f" BLEND salvo em: {blend_path}\n")


if __name__ == "__main__":
    main()
