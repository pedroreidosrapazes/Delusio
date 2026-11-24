"""Gera kit low-poly PS1/PSX de corte de lenha para Godot 4 (Delusio).

Uso no Blender (CLI):
    blender --background --python tools/blender/gerar_kit_lenha.py
Ou execute diretamente no Scripting Editor do Blender.
"""

import math
import os
import random

import bpy
import bmesh
from mathutils import Vector

# Caminhos relativos à raiz do projeto Delusio
RAIZ_PROJETO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
PASTA_SAIDA = os.path.join(RAIZ_PROJETO, "assets", "props", "lenha")
PASTA_TEXTURAS = os.path.join(PASTA_SAIDA, "textures")


def _garantir_pastas() -> None:
    os.makedirs(PASTA_SAIDA, exist_ok=True)
    os.makedirs(PASTA_TEXTURAS, exist_ok=True)


def _limpar_cena() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _gerar_texturas_ps1() -> tuple[str, str]:
    """Gera texturas 256x256 PS1/PSX (casca e miolo) usando bpy.data.images."""
    caminho_casca = os.path.join(PASTA_TEXTURAS, "tex_casca_madeira_ps1.png")
    caminho_miolo = os.path.join(PASTA_TEXTURAS, "tex_miolo_madeira_ps1.png")

    tam = 256
    rng = random.Random(1998)

    # 1. Casca de árvore velha: marrom-acinzentado escuro, fissuras verticais, musgo seco e grão
    img_casca = bpy.data.images.new("tex_casca_madeira_ps1", width=tam, height=tam, alpha=False)
    px_casca = [0.0] * (tam * tam * 4)
    col_fissura = [rng.uniform(0.0, 1.0) for _ in range(tam)]

    for y in range(tam):
        for x in range(tam):
            # Fissuras verticais com leve ondulação
            ond = int(math.sin(y * 0.08 + x * 0.05) * 2.0)
            cx = (x + ond) % tam
            fissura = math.sin(cx * 0.35) * 0.5 + (col_fissura[cx] - 0.5) * 0.6
            grao = rng.uniform(-0.07, 0.07)
            musgo = 1.0 if (math.sin(x * 0.07) * math.cos(y * 0.06) + rng.uniform(-0.2, 0.2)) > 0.65 else 0.0

            base = 0.20 + fissura * 0.09 + grao
            r = max(0.04, min(0.45, base * 1.15 - musgo * 0.05))
            g = max(0.04, min(0.42, base * 0.92 + musgo * 0.06))
            b = max(0.03, min(0.36, base * 0.75 - musgo * 0.04))

            idx = (y * tam + x) * 4
            px_casca[idx] = r
            px_casca[idx + 1] = g
            px_casca[idx + 2] = b
            px_casca[idx + 3] = 1.0

    img_casca.pixels.foreach_set(px_casca)
    img_casca.filepath_raw = caminho_casca
    img_casca.file_format = "PNG"
    img_casca.save()

    # 2. Miolo cortado: ocre pálido/sujo com anéis de crescimento, rachaduras e manchas
    img_miolo = bpy.data.images.new("tex_miolo_madeira_ps1", width=tam, height=tam, alpha=False)
    px_miolo = [0.0] * (tam * tam * 4)
    centro = tam * 0.5

    for y in range(tam):
        for x in range(tam):
            dx = (x - centro) / centro
            dy = (y - centro) / centro
            dist = math.sqrt(dx * dx + dy * dy)
            ang = math.atan2(dy, dx)

            aneis = math.sin(dist * 38.0 + math.sin(ang * 5.0) * 0.7) * 0.07
            rachadura = -0.18 if (abs(math.sin(ang * 3.0 + 0.4)) < 0.045 and dist < 0.85) else 0.0
            mancha = -0.08 if (math.sin(x * 0.05) * math.sin(y * 0.05) > 0.55) else 0.0
            grao = rng.uniform(-0.05, 0.05)

            lum = 0.54 + aneis + rachadura + mancha + grao
            r = max(0.08, min(0.85, lum * 1.04))
            g = max(0.07, min(0.78, lum * 0.90))
            b = max(0.05, min(0.62, lum * 0.66))

            idx = (y * tam + x) * 4
            px_miolo[idx] = r
            px_miolo[idx + 1] = g
            px_miolo[idx + 2] = b
            px_miolo[idx + 3] = 1.0

    img_miolo.pixels.foreach_set(px_miolo)
    img_miolo.filepath_raw = caminho_miolo
    img_miolo.file_format = "PNG"
    img_miolo.save()

    return caminho_casca, caminho_miolo


def _criar_material_ps1(nome: str, caminho_textura: str) -> bpy.types.Material:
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

    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(caminho_textura, check_existing=True)
    tex.interpolation = "Closest"

    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def _aplicar_flat_shading(obj: bpy.types.Object) -> None:
    for poly in obj.data.polygons:
        poly.use_smooth = False


def _configurar_uv_e_materiais(bm: bmesh.types.BMesh, indice_miolo_fn) -> None:
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        eh_miolo = indice_miolo_fn(face)
        face.material_index = 1 if eh_miolo else 0
        for loop in face.loops:
            co = loop.vert.co
            if eh_miolo:
                # Projeção planar XY/XZ para topos e faces internas rachadas
                if abs(face.normal.z) > 0.5:
                    loop[uv_layer].uv = (co.x * 2.2 + 0.5, co.y * 2.2 + 0.5)
                else:
                    loop[uv_layer].uv = (co.y * 1.8 + 0.5, co.z * 2.0 + 0.5)
            else:
                # Projeção cilíndrica simples para casca lateral
                ang = (math.atan2(co.y, co.x) + math.pi) / (2.0 * math.pi)
                loop[uv_layer].uv = (ang * 2.0, co.z * 2.0)


def _finalizar_objeto(bm: bmesh.types.BMesh, nome: str, mat_casca, mat_miolo, pivote_centro: bool = False) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(nome)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(nome, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat_casca)
    obj.data.materials.append(mat_miolo)
    _aplicar_flat_shading(obj)

    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    if pivote_centro:
        bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
        obj.location = (0.0, 0.0, 0.0)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.select_set(False)
    return obj


def criar_cepo_corte(mat_casca, mat_miolo) -> bpy.types.Object:
    """Cepo base: ~0.60m altura, ~0.48m diâmetro (12 lados), raízes na base, entalhes no topo, pivô (0,0,0)."""
    rng = random.Random(101)
    bm = bmesh.new()
    lados = 12
    alturas = [0.0, 0.16, 0.42, 0.60]
    raios = [0.29, 0.25, 0.24, 0.24]

    aneis = []
    for z, r_base in zip(alturas, raios):
        anel = []
        for i in range(lados):
            ang = (i / lados) * 2.0 * math.pi
            # Alargamento irregular simulando raízes na base
            raiz = 0.04 * math.sin(ang * 4.0) if z == 0.0 else 0.0
            r = r_base + raiz + rng.uniform(-0.015, 0.015)
            dz = 0.0 if z == 0.0 else rng.uniform(-0.01, 0.01)
            # Pequenos entalhes de machado no topo
            if z == alturas[-1] and i in (2, 3, 8):
                dz -= 0.022
            anel.append(bm.verts.new((math.cos(ang) * r, math.sin(ang) * r, max(0.0, z + dz))))
        aneis.append(anel)

    for r_idx in range(len(aneis) - 1):
        for i in range(lados):
            nxt = (i + 1) % lados
            bm.faces.new((aneis[r_idx][i], aneis[r_idx][nxt], aneis[r_idx + 1][nxt], aneis[r_idx + 1][i]))

    # Fundo e topo
    bm.faces.new(list(reversed(aneis[0])))
    v_topo = bm.verts.new((0.0, 0.0, 0.585))
    for i in range(lados):
        nxt = (i + 1) % lados
        bm.faces.new((aneis[-1][i], aneis[-1][nxt], v_topo))

    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    _configurar_uv_e_materiais(bm, lambda f: abs(f.normal.z) > 0.65)
    return _finalizar_objeto(bm, "Cepo_Corte", mat_casca, mat_miolo, pivote_centro=False)


def criar_tora_inteira(mat_casca, mat_miolo) -> bpy.types.Object:
    """Tora inteira: ~0.35m altura, ~0.20m diâmetro (10 lados), pivô na base (0,0,0)."""
    rng = random.Random(202)
    bm = bmesh.new()
    lados = 10
    alturas = [0.0, 0.175, 0.35]
    aneis = []
    for z in alturas:
        anel = []
        for i in range(lados):
            ang = (i / lados) * 2.0 * math.pi
            r = 0.10 + rng.uniform(-0.008, 0.008)
            anel.append(bm.verts.new((math.cos(ang) * r, math.sin(ang) * r, z)))
        aneis.append(anel)

    for r_idx in range(len(aneis) - 1):
        for i in range(lados):
            nxt = (i + 1) % lados
            bm.faces.new((aneis[r_idx][i], aneis[r_idx][nxt], aneis[r_idx + 1][nxt], aneis[r_idx + 1][i]))

    bm.faces.new(list(reversed(aneis[0])))
    bm.faces.new(aneis[-1])

    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    _configurar_uv_e_materiais(bm, lambda f: abs(f.normal.z) > 0.7)
    return _finalizar_objeto(bm, "Tora_Inteira", mat_casca, mat_miolo, pivote_centro=False)


def criar_tora_metade(nome: str, sinal_x: float, mat_casca, mat_miolo) -> bpy.types.Object:
    """Metade rachada: ~0.35m altura, raio ~0.10m, face interna lascada, pivô no centro geométrico."""
    rng = random.Random(303 if sinal_x < 0 else 404)
    bm = bmesh.new()
    lados_arco = 5
    alturas = [0.0, 0.175, 0.35]
    aneis = []

    ang_inicio = math.pi * 0.5 if sinal_x < 0 else -math.pi * 0.5
    ang_fim = math.pi * 1.5 if sinal_x < 0 else math.pi * 0.5

    for z in alturas:
        anel = []
        for i in range(lados_arco + 1):
            t = i / lados_arco
            ang = ang_inicio + (ang_fim - ang_inicio) * t
            r = 0.10 + rng.uniform(-0.007, 0.007)
            anel.append(bm.verts.new((math.cos(ang) * r, math.sin(ang) * r, z)))
        # Vértice interno irregular simulando lasca na face rachada
        anel.append(bm.verts.new((sinal_x * rng.uniform(0.008, 0.022), rng.uniform(-0.015, 0.015), z)))
        aneis.append(anel)

    n_anel = len(aneis[0])
    for r_idx in range(len(aneis) - 1):
        for i in range(n_anel):
            nxt = (i + 1) % n_anel
            bm.faces.new((aneis[r_idx][i], aneis[r_idx][nxt], aneis[r_idx + 1][nxt], aneis[r_idx + 1][i]))

    bm.faces.new(list(reversed(aneis[0])))
    bm.faces.new(aneis[-1])

    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    # Miolo = topos/fundos (normal Z) + face interna plana rachada (normal aponta para -sinal_x)
    _configurar_uv_e_materiais(
        bm,
        lambda f: abs(f.normal.z) > 0.7 or (f.normal.x * (-sinal_x)) > 0.55,
    )
    return _finalizar_objeto(bm, nome, mat_casca, mat_miolo, pivote_centro=True)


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
    _garantir_pastas()
    _limpar_cena()

    caminho_casca, caminho_miolo = _gerar_texturas_ps1()
    mat_casca = _criar_material_ps1("Mat_Casca_PS1", caminho_casca)
    mat_miolo = _criar_material_ps1("Mat_Miolo_PS1", caminho_miolo)

    cepo = criar_cepo_corte(mat_casca, mat_miolo)
    tora = criar_tora_inteira(mat_casca, mat_miolo)
    metade_esq = criar_tora_metade("Tora_Metade_Esq", -1.0, mat_casca, mat_miolo)
    metade_dir = criar_tora_metade("Tora_Metade_Dir", 1.0, mat_casca, mat_miolo)

    # Exporta individuais em (0, 0, 0)
    _exportar_glb([cepo], os.path.join(PASTA_SAIDA, "cepo_corte.glb"))
    _exportar_glb([tora], os.path.join(PASTA_SAIDA, "tora_inteira.glb"))
    _exportar_glb([metade_esq], os.path.join(PASTA_SAIDA, "tora_metade_esq.glb"))
    _exportar_glb([metade_dir], os.path.join(PASTA_SAIDA, "tora_metade_dir.glb"))

    # Organiza lado a lado para o kit combinado
    tora.location = (0.8, 0.0, 0.0)
    metade_esq.location = (1.3, 0.175, 0.0)
    metade_dir.location = (1.6, 0.175, 0.0)
    _exportar_glb([cepo, tora, metade_esq, metade_dir], os.path.join(PASTA_SAIDA, "kit_lenha_ps1.glb"))

    print("Kit de lenha PS1 exportado em:", PASTA_SAIDA)


if __name__ == "__main__":
    main()
