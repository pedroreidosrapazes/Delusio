"""
Gera a Armadilha de Urso Antiga e Enferrujada (estilo Dread Fields / PS1-PS2)
para o projeto Delusio (Godot 4.x).

Uso:
  flatpak run org.blender.Blender --background --python gerar_armadilha_urso_dread.py
  (ou: blender --background --python gerar_armadilha_urso_dread.py)

Saídas geradas na mesma pasta do script:
  - tex_armadilha_urso_dread.png  (256x256, ferro forjado, ferrugem, barro, sujeira e grão PS2)
  - armadilha_urso_dread_fields.glb (hierarquia Armadilha_Base -> Mandibula_Esq / Mandibula_Dir)
"""

import math
import os
import random
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix


# ==============================================================================
# CONFIGURAÇÕES GERAIS (ESCALA REAL EM METROS - GODOT 4)
# ==============================================================================
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
TEX_PATH = os.path.join(SCRIPT_DIR, "tex_armadilha_urso_dread.png")
GLB_PATH = os.path.join(SCRIPT_DIR, "armadilha_urso_dread_fields.glb")
BLEND_PATH = os.path.join(SCRIPT_DIR, "armadilha_urso_dread_fields.blend")

TEX_SIZE = 256
HINGE_Z = 0.022          # Altura do eixo das dobradiças em metros
HINGE_X = 0.162          # Posição X das dobradiças (+X e -X)
JAW_RADIUS = 0.176       # Raio médio dos arcos das mandíbulas (~0.37m-0.38m externo aberto)
JAW_SEGMENTS = 8         # 8 segmentos facetados por arco
SEED = 1337
CLOSED_ANGLE_DEG = 82.0  # Ângulo de rotação em X para fechar verticalmente (~0.19m altura)


# ==============================================================================
# UTILITÁRIOS DE CENA E MALHA
# ==============================================================================
def limpar_cena():
    """Remove todos os objetos, malhas, materiais e imagens da cena atual."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


def adicionar_caixa(bm, center, size, rng=None, jitter=0.0, clamp_z_min=None):
    """Cria uma caixa (prisma retangular) no BMesh com leve empenamento opcional."""
    cx, cy, cz = center
    sx, sy, sz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5

    coords = [
        (cx - sx, cy - sy, cz - sz),
        (cx + sx, cy - sy, cz - sz),
        (cx + sx, cy + sy, cz - sz),
        (cx - sx, cy + sy, cz - sz),
        (cx - sx, cy - sy, cz + sz),
        (cx + sx, cy - sy, cz + sz),
        (cx + sx, cy + sy, cz + sz),
        (cx - sx, cy + sy, cz + sz),
    ]

    verts = []
    for x, y, z in coords:
        if rng and jitter > 0.0:
            x += rng.uniform(-jitter, jitter)
            y += rng.uniform(-jitter, jitter)
            z += rng.uniform(-jitter, jitter)
        if clamp_z_min is not None and z < clamp_z_min:
            z = clamp_z_min
        verts.append(bm.verts.new((x, y, z)))

    faces_idx = [
        (0, 3, 2, 1),  # baixo
        (4, 5, 6, 7),  # cima
        (0, 1, 5, 4),  # frente (-Y)
        (2, 3, 7, 6),  # trás (+Y)
        (0, 4, 7, 3),  # esquerda (-X)
        (1, 2, 6, 5),  # direita (+X)
    ]
    for f in faces_idx:
        bm.faces.new([verts[i] for i in f])
    return verts


def adicionar_perfil_varrido(bm, pontos, tangentes_up, largura, espessura, fechar_loop=False,
                             rng=None, jitter=0.0, clamp_z_min=None):
    """Varre uma seção retangular ao longo de uma lista de pontos 3D."""
    aneis = []
    n = len(pontos)
    for i, p in enumerate(pontos):
        if fechar_loop:
            p_prev = pontos[(i - 1) % n]
            p_next = pontos[(i + 1) % n]
            tang = (p_next - p_prev).normalized()
        else:
            if i == 0:
                tang = (pontos[1] - pontos[0]).normalized()
            elif i == n - 1:
                tang = (pontos[-1] - pontos[-2]).normalized()
            else:
                tang = (pontos[i + 1] - pontos[i - 1]).normalized()

        up_hint = tangentes_up[i] if isinstance(tangentes_up, list) else tangentes_up
        side = tang.cross(up_hint)
        if side.length < 1e-6:
            side = tang.cross(Vector((0.0, 1.0, 0.0)))
        side.normalize()
        up = side.cross(tang).normalized()

        hw = largura * 0.5
        ht = espessura * 0.5
        offsets = [
            -side * hw - up * ht,
            +side * hw - up * ht,
            +side * hw + up * ht,
            -side * hw + up * ht,
        ]

        anel = []
        for off in offsets:
            pos = p + off
            if rng and jitter > 0.0:
                pos.x += rng.uniform(-jitter, jitter)
                pos.y += rng.uniform(-jitter, jitter)
                pos.z += rng.uniform(-jitter, jitter)
            if clamp_z_min is not None and pos.z < clamp_z_min:
                pos.z = clamp_z_min
            anel.append(bm.verts.new(pos))
        aneis.append(anel)

    num_seg = n if fechar_loop else n - 1
    for i in range(num_seg):
        a0 = aneis[i]
        a1 = aneis[(i + 1) % n]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new([a0[k], a0[kn], a1[kn], a1[k]])

    if not fechar_loop:
        bm.faces.new([aneis[0][3], aneis[0][2], aneis[0][1], aneis[0][0]])
        bm.faces.new([aneis[-1][0], aneis[-1][1], aneis[-1][2], aneis[-1][3]])

    return aneis


def adicionar_dente_triangular(bm, pos_base, dir_inward, dir_tangent,
                               largura_base=0.022, altura=0.044, espessura=0.011,
                               inclinacao_up=0.58):
    """
    Cria um dente triangular pontiagudo (pirâmide de 3 lados) voltado para dentro.
    Retorna o vértice da ponta para marcação de sujeira na textura.
    """
    dir_in = dir_inward.normalized()
    dir_tan = dir_tangent.normalized()
    dir_up = Vector((0.0, 0.0, 1.0))

    ponta_dir = (dir_in + dir_up * inclinacao_up).normalized()

    v0 = bm.verts.new(pos_base - dir_tan * (largura_base * 0.5) - dir_up * (espessura * 0.4))
    v1 = bm.verts.new(pos_base + dir_tan * (largura_base * 0.5) - dir_up * (espessura * 0.4))
    v2 = bm.verts.new(pos_base - dir_in * (espessura * 0.45) + dir_up * (espessura * 0.6))
    v_tip = bm.verts.new(pos_base + ponta_dir * altura)

    # Orientação consistente das normais (para fora)
    bm.faces.new([v0, v1, v_tip])
    bm.faces.new([v1, v2, v_tip])
    bm.faces.new([v2, v0, v_tip])
    bm.faces.new([v0, v2, v1])
    return v_tip


def finalizar_malha_flat(bm, nome_obj, tooth_tip_verts=None):
    """Triangula, recalcula normais, aplica Flat Shading e cria o objeto Blender."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)

    # Atributo por vértice para identificar pontas dos dentes na geração da textura
    tip_set = set(tooth_tip_verts or [])
    tip_weights = [1.0 if v in tip_set else 0.0 for v in bm.verts]

    mesh = bpy.data.meshes.new(nome_obj)
    bm.to_mesh(mesh)
    bm.free()

    # Armazena peso das pontas dos dentes como Float Attribute na malha
    attr = mesh.attributes.new(name="tooth_tip", type='FLOAT', domain='POINT')
    attr.data.foreach_set("value", tip_weights)

    # Flat Shading obrigatório (estética PS1/PS2)
    mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))
    mesh.update()

    obj = bpy.data.objects.new(nome_obj, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


# ==============================================================================
# CONSTRUÇÃO DOS 3 OBJETOS DA HIERARQUIA
# ==============================================================================
def criar_armadilha_base(rng):
    """
    Constrói Armadilha_Base (Pai):
      - Barra transversal central com dobradiças em +X e -X
      - Prato de pressão octogonal (8 lados) no centro + gatilho
      - Mola em "U" lateral (+X)
      - Elo curto de corrente na lateral (-X)
    Origem (0, 0, 0) exatamente na base inferior central encostada no chão.
    """
    bm = bmesh.new()

    # 1. Barra transversal central de ferro (Z >= 0.000)
    adicionar_caixa(
        bm,
        center=(0.0, 0.0, 0.009),
        size=(0.352, 0.028, 0.018),
        rng=rng,
        jitter=0.0012,
        clamp_z_min=0.0,
    )

    # 2. Dobradiças nas extremidades -X e +X
    for sx in (-1.0, 1.0):
        adicionar_caixa(
            bm,
            center=(sx * HINGE_X, 0.0, 0.019),
            size=(0.026, 0.034, 0.038),
            rng=rng,
            jitter=0.0010,
            clamp_z_min=0.0,
        )

    # 3. Pedestal curto do prato de pressão
    adicionar_caixa(
        bm,
        center=(0.0, 0.0, 0.021),
        size=(0.032, 0.032, 0.012),
        rng=rng,
        jitter=0.0008,
        clamp_z_min=0.0,
    )

    # 4. Prato de pressão central octogonal (8 lados)
    res_cone = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=8,
        radius1=0.068,
        radius2=0.063,
        depth=0.010,
        matrix=Matrix.Translation((0.0, 0.0, 0.031)),
    )
    for v in res_cone["verts"]:
        v.co.x += rng.uniform(-0.0012, 0.0012)
        v.co.y += rng.uniform(-0.0012, 0.0012)
        v.co.z += rng.uniform(-0.0006, 0.0006)

    # 5. Lingueta / gatilho conectando o prato à borda da mandíbula (-Y)
    adicionar_caixa(
        bm,
        center=(0.0, -0.108, 0.025),
        size=(0.013, 0.105, 0.007),
        rng=rng,
        jitter=0.0009,
        clamp_z_min=0.002,
    )

    # 6. Mola em "U" lateral no lado +X (mola chata clássica estendendo para +X)
    pontos_mola = [
        Vector((0.145, 0.000, 0.004)),
        Vector((0.196, 0.001, 0.005)),
        Vector((0.222, 0.000, 0.021)),
        Vector((0.196, -0.001, 0.044)),
        Vector((0.152, 0.000, 0.039)),
    ]
    adicionar_perfil_varrido(
        bm,
        pontos=pontos_mola,
        tangentes_up=Vector((0.0, 1.0, 0.0)),
        largura=0.026,
        espessura=0.007,
        fechar_loop=False,
        rng=rng,
        jitter=0.0010,
        clamp_z_min=0.0,
    )

    # 7. Elo curto de corrente na lateral -X (pendente e visível no chão)
    pontos_elo = [
        Vector((-0.170, -0.012, 0.009)),
        Vector((-0.188, -0.026, 0.005)),
        Vector((-0.198, -0.002, 0.004)),
        Vector((-0.184, 0.018, 0.006)),
    ]
    adicionar_perfil_varrido(
        bm,
        pontos=pontos_elo,
        tangentes_up=Vector((0.0, 0.0, 1.0)),
        largura=0.008,
        espessura=0.008,
        fechar_loop=True,
        rng=rng,
        jitter=0.0008,
        clamp_z_min=0.0,
    )

    return finalizar_malha_flat(bm, "Armadilha_Base")


def criar_mandibula(nome, lado_y, num_dentes, angulos_dentes_deg, rng):
    """
    Constrói uma mandíbula semicircular facetada (8 segmentos) com pivô no eixo X das dobradiças.
      - lado_y = -1.0 -> Mandibula_Esq (metade -Y no Blender, +Z no Godot)
      - lado_y = +1.0 -> Mandibula_Dir (metade +Y no Blender, -Z no Godot)
    """
    bm = bmesh.new()

    # 9 pontos ao longo do arco semicircular (8 segmentos) em coordenadas locais do pivô (0, 0, HINGE_Z)
    pontos_arco = []
    for i in range(JAW_SEGMENTS + 1):
        t = i / JAW_SEGMENTS
        ang = t * math.pi  # 0 (+X) -> pi (-X)
        # Nos extremos (i=0 e i=8), encaixa exatamente no pino da dobradiça (±HINGE_X, 0, 0)
        if i == 0:
            x, y, z = HINGE_X - 0.006, 0.0, 0.0
        elif i == JAW_SEGMENTS:
            x, y, z = -(HINGE_X - 0.006), 0.0, 0.0
        else:
            x = math.cos(ang) * JAW_RADIUS
            y = lado_y * math.sin(ang) * JAW_RADIUS
            z = -0.010  # Fica próxima ao chão (~0.014m no mundo) na pose aberta
        pontos_arco.append(Vector((x, y, z)))

    # Largura radial do aro e espessura vertical
    adicionar_perfil_varrido(
        bm,
        pontos=pontos_arco,
        tangentes_up=Vector((0.0, 0.0, 1.0)),
        largura=0.018,
        espessura=0.012,
        fechar_loop=False,
        rng=rng,
        jitter=0.0014,
        clamp_z_min=-HINGE_Z + 0.001,  # Nunca atravessa abaixo de Z=0 no mundo
    )

    # Dentes triangulares pontiagudos voltados para dentro e levemente erguidos
    tooth_tips = []
    for deg in angulos_dentes_deg[:num_dentes]:
        ang = math.radians(deg)
        # Posição na borda interna do aro
        r_interno = JAW_RADIUS - 0.006
        px = math.cos(ang) * r_interno
        py = lado_y * math.sin(ang) * r_interno
        pz = -0.006

        pos_base = Vector((
            px + rng.uniform(-0.0015, 0.0015),
            py + rng.uniform(-0.0015, 0.0015),
            pz + rng.uniform(-0.0010, 0.0010),
        ))
        dir_inward = Vector((-math.cos(ang), -lado_y * math.sin(ang), 0.0)).normalized()
        dir_tangent = Vector((-lado_y * math.sin(ang), math.cos(ang), 0.0)).normalized()

        tip_v = adicionar_dente_triangular(
            bm,
            pos_base=pos_base,
            dir_inward=dir_inward,
            dir_tangent=dir_tangent,
            largura_base=0.022 + rng.uniform(-0.002, 0.002),
            altura=0.056 + rng.uniform(-0.003, 0.004),
            espessura=0.011,
            inclinacao_up=1.65 + rng.uniform(-0.08, 0.08),
        )
        tooth_tips.append(tip_v)

    obj = finalizar_malha_flat(bm, nome, tooth_tip_verts=tooth_tips)
    obj.location = (0.0, 0.0, HINGE_Z)
    return obj


# ==============================================================================
# UV MAPPING + GERAÇÃO PROCEDURAL DA TEXTURA RETRÔ 256x256
# ==============================================================================
def aplicar_uv_atlas(objetos):
    """Aplica Smart UV Project conjunto nos 3 objetos para compartilhar o atlas 256x256 sem sobreposição."""
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objetos:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objetos[0]

    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(
        angle_limit=math.radians(66.0),
        island_margin=0.03,
        area_weight=0.0,
        correct_aspect=True,
        scale_to_bounds=True,
    )
    bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.object.select_all(action='DESELECT')


def ruido_3d_grade(pts, freq, seed_offset):
    """Ruído trilinear determinístico vetorizado em 3D (sem costura em ilhas UV)."""
    p = pts * freq + seed_offset
    i0 = np.floor(p).astype(np.int64)
    f = p - i0
    # Smoothstep
    u = f * f * (3.0 - 2.0 * f)

    def hash3(ix, iy, iz):
        h = (ix.astype(np.uint64) * np.uint64(374761393)
             + iy.astype(np.uint64) * np.uint64(668265263)
             + iz.astype(np.uint64) * np.uint64(2147483647)) & np.uint64(0xFFFFFFFF)
        h = ((h ^ (h >> np.uint64(13))) * np.uint64(1274126177)) & np.uint64(0xFFFFFFFF)
        return (((h ^ (h >> np.uint64(16))) & np.uint64(0xFFFF)).astype(np.float32)) / 65535.0

    x0, y0, z0 = i0[..., 0], i0[..., 1], i0[..., 2]
    x1, y1, z1 = x0 + 1, y0 + 1, z0 + 1

    c000 = hash3(x0, y0, z0)
    c100 = hash3(x1, y0, z0)
    c010 = hash3(x0, y1, z0)
    c110 = hash3(x1, y1, z0)
    c001 = hash3(x0, y0, z1)
    c101 = hash3(x1, y0, z1)
    c011 = hash3(x0, y1, z1)
    c111 = hash3(x1, y1, z1)

    ux, uy, uz = u[..., 0], u[..., 1], u[..., 2]
    c00 = c000 * (1 - ux) + c100 * ux
    c10 = c010 * (1 - ux) + c110 * ux
    c01 = c001 * (1 - ux) + c101 * ux
    c11 = c011 * (1 - ux) + c111 * ux

    c0 = c00 * (1 - uy) + c10 * uy
    c1 = c01 * (1 - uy) + c11 * uy
    return c0 * (1 - uz) + c1 * uz


def fbm_3d(pts):
    """Multi-octave 3D fBm para corrosão, ferrugem e barro contínuos na malha."""
    n = (
        0.50 * ruido_3d_grade(pts, 18.0, 11.3)
        + 0.28 * ruido_3d_grade(pts, 42.0, 37.7)
        + 0.14 * ruido_3d_grade(pts, 95.0, 73.1)
        + 0.08 * ruido_3d_grade(pts, 190.0, 149.9)
    )
    return np.clip(n, 0.0, 1.0)


def gerar_textura_dread_256(objetos, tex_path):
    """
    Gera a textura 256x256 estilo Dread Fields / PS2 projetando cada triângulo UV
    com sua posição 3D real no mundo, garantindo:
      - Ferro forjado cinza-chumbo escuro
      - Camadas pesadas de ferrugem alaranjada e marrom-escura
      - Manchas de barro seco nas bordas inferiores (Z próximo de 0)
      - Sujeira/manchas escuras nas pontas dos dentes
      - Ruído granulado intenso estilo PS1/PS2 + dilatação anti-costura para Nearest
    """
    H = W = TEX_SIZE
    world_pos_buf = np.zeros((H, W, 3), dtype=np.float32)
    tip_buf = np.zeros((H, W), dtype=np.float32)
    normal_z_buf = np.zeros((H, W), dtype=np.float32)
    covered = np.zeros((H, W), dtype=bool)

    bpy.context.view_layer.update()

    # Rasteriza cada triângulo UV dos 3 objetos
    for obj in objetos:
        mesh = obj.data
        mesh.calc_loop_triangles()
        uv_layer = mesh.uv_layers.active.data
        tip_attr = mesh.attributes["tooth_tip"].data
        mat_w = obj.matrix_world

        verts_w = [mat_w @ v.co for v in mesh.vertices]

        for tri in mesh.loop_triangles:
            l0, l1, l2 = tri.loops
            v0_i, v1_i, v2_i = tri.vertices

            uv0 = uv_layer[l0].uv
            uv1 = uv_layer[l1].uv
            uv2 = uv_layer[l2].uv

            p0 = np.array(verts_w[v0_i], dtype=np.float32)
            p1 = np.array(verts_w[v1_i], dtype=np.float32)
            p2 = np.array(verts_w[v2_i], dtype=np.float32)

            t0 = tip_attr[v0_i].value
            t1 = tip_attr[v1_i].value
            t2 = tip_attr[v2_i].value

            nz = float((mat_w.to_3x3() @ tri.normal).normalized().z)

            x0, y0 = uv0.x * (W - 1), uv0.y * (H - 1)
            x1, y1 = uv1.x * (W - 1), uv1.y * (H - 1)
            x2, y2 = uv2.x * (W - 1), uv2.y * (H - 1)

            denom = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
            if abs(denom) < 1e-8:
                continue

            min_x = max(0, int(math.floor(min(x0, x1, x2))) - 1)
            max_x = min(W - 1, int(math.ceil(max(x0, x1, x2))) + 1)
            min_y = max(0, int(math.floor(min(y0, y1, y2))) - 1)
            max_y = min(H - 1, int(math.ceil(max(y0, y1, y2))) + 1)

            xs = np.arange(min_x, max_x + 1, dtype=np.float32) + 0.5
            ys = np.arange(min_y, max_y + 1, dtype=np.float32) + 0.5
            gx, gy = np.meshgrid(xs, ys)

            w0 = ((y1 - y2) * (gx - x2) + (x2 - x1) * (gy - y2)) / denom
            w1 = ((y2 - y0) * (gx - x2) + (x0 - x2) * (gy - y2)) / denom
            w2 = 1.0 - w0 - w1

            # Margem leve (-0.08) para capturar pixels de borda antes da dilatação
            inside = (w0 >= -0.08) & (w1 >= -0.08) & (w2 >= -0.08)
            if not np.any(inside):
                continue

            sub_cov = covered[min_y:max_y + 1, min_x:max_x + 1]
            mask = inside & (~sub_cov)
            if not np.any(mask):
                continue

            bw0 = np.clip(w0[mask], 0.0, 1.0)[..., None]
            bw1 = np.clip(w1[mask], 0.0, 1.0)[..., None]
            bw2 = np.clip(w2[mask], 0.0, 1.0)[..., None]
            bsum = np.maximum(bw0 + bw1 + bw2, 1e-6)
            bw0 /= bsum
            bw1 /= bsum
            bw2 /= bsum

            world_pos_buf[min_y:max_y + 1, min_x:max_x + 1][mask] = bw0 * p0 + bw1 * p1 + bw2 * p2
            tip_buf[min_y:max_y + 1, min_x:max_x + 1][mask] = (
                bw0[:, 0] * t0 + bw1[:, 0] * t1 + bw2[:, 0] * t2
            )
            normal_z_buf[min_y:max_y + 1, min_x:max_x + 1][mask] = nz
            sub_cov[mask] = True

    # Dilatação de 4 passes nos buffers geométricos para zerar costuras com filtro Closest
    for _ in range(4):
        uncov = ~covered
        if not np.any(uncov):
            break
        acc_pos = np.zeros_like(world_pos_buf)
        acc_tip = np.zeros_like(tip_buf)
        acc_nz = np.zeros_like(normal_z_buf)
        cnt = np.zeros((H, W), dtype=np.float32)

        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)):
            s_cov = np.roll(np.roll(covered, dy, axis=0), dx, axis=1)
            s_pos = np.roll(np.roll(world_pos_buf, dy, axis=0), dx, axis=1)
            s_tip = np.roll(np.roll(tip_buf, dy, axis=0), dx, axis=1)
            s_nz = np.roll(np.roll(normal_z_buf, dy, axis=0), dx, axis=1)
            m = uncov & s_cov
            acc_pos[m] += s_pos[m]
            acc_tip[m] += s_tip[m]
            acc_nz[m] += s_nz[m]
            cnt[m] += 1.0

        fill = cnt > 0.0
        world_pos_buf[fill] = acc_pos[fill] / cnt[fill, None]
        tip_buf[fill] = acc_tip[fill] / cnt[fill]
        normal_z_buf[fill] = acc_nz[fill] / cnt[fill]
        covered[fill] = True

    # Ruídos 3D contínuos sobre o espaço do objeto
    n_rust = fbm_3d(world_pos_buf)
    n_detail = fbm_3d(world_pos_buf * 2.3 + np.array([4.1, -2.7, 1.9], dtype=np.float32))
    n_mud = fbm_3d(world_pos_buf * 1.4 + np.array([-6.2, 3.5, 0.8], dtype=np.float32))

    # 1. Base de ferro forjado cinza-chumbo escuro (dessaturado)
    col_iron_dark = np.array([0.095, 0.098, 0.104], dtype=np.float32)
    col_iron_mid = np.array([0.165, 0.168, 0.172], dtype=np.float32)
    iron_t = np.clip((n_detail - 0.30) * 1.8, 0.0, 1.0)[..., None]
    rgb = col_iron_dark * (1.0 - iron_t) + col_iron_mid * iron_t

    # 2. Camada pesada de ferrugem marrom-escura + ferrugem alaranjada oxidada
    col_rust_dark = np.array([0.165, 0.078, 0.042], dtype=np.float32)
    col_rust_orange = np.array([0.380, 0.155, 0.048], dtype=np.float32)

    rust_mask = np.clip((n_rust - 0.33) * 2.4, 0.0, 1.0)[..., None]
    orange_mask = np.clip((n_rust * n_detail - 0.24) * 3.2, 0.0, 1.0)[..., None]
    rgb = rgb * (1.0 - rust_mask * 0.88) + col_rust_dark * (rust_mask * 0.88)
    rgb = rgb * (1.0 - orange_mask * 0.72) + col_rust_orange * (orange_mask * 0.72)

    # Escurecimento sutil em faces voltadas para baixo e frestas
    crevice = np.clip((-normal_z_buf + 0.35) * 0.28, 0.0, 0.32)[..., None]
    rgb *= (1.0 - crevice)

    # 3. Manchas de barro seco nas bordas inferiores (z < ~0.018m)
    z_world = world_pos_buf[..., 2]
    mud_height = 0.016 + (n_mud - 0.5) * 0.016
    mud_mask = np.clip((mud_height - z_world) / 0.010, 0.0, 1.0)
    mud_mask = (mud_mask * np.clip(n_mud * 1.4, 0.25, 1.0))[..., None]
    col_mud = np.array([0.215, 0.175, 0.125], dtype=np.float32)
    rgb = rgb * (1.0 - mud_mask * 0.85) + col_mud * (mud_mask * 0.85)

    # 4. Sujeira e manchas escuras nas pontas dos dentes
    tip_mask = np.clip((tip_buf - 0.22) * 1.85, 0.0, 1.0)
    tip_stain = (tip_mask * np.clip(0.55 + n_detail * 0.65, 0.0, 1.0))[..., None]
    col_tip_grime = np.array([0.075, 0.032, 0.028], dtype=np.float32)
    rgb = rgb * (1.0 - tip_stain * 0.88) + col_tip_grime * (tip_stain * 0.88)

    # 5. Grão intenso estilo PS1/PS2 + leve dither ordenado 4x4 + quantização sutil
    np_rng = np.random.default_rng(SEED)
    grain = np_rng.normal(0.0, 0.036, size=(H, W, 1)).astype(np.float32)
    chroma_grain = np_rng.normal(0.0, 0.010, size=(H, W, 3)).astype(np.float32)
    rgb = rgb + grain + chroma_grain

    bayer4 = (
        np.array([
            [0, 8, 2, 10],
            [12, 4, 14, 6],
            [3, 11, 1, 9],
            [15, 7, 13, 5],
        ], dtype=np.float32) / 16.0 - 0.5
    )
    bayer_tiled = np.tile(bayer4, (H // 4, W // 4))[..., None]
    # Quantização PS1/PS2 (aprox. 32 níveis por canal com dither)
    levels = 31.0
    rgb = np.round(np.clip(rgb + bayer_tiled * (0.45 / levels), 0.02, 0.95) * levels) / levels

    # Preenche áreas de fundo não cobertas com ferro escuro granulado
    bg = ~covered
    if np.any(bg):
        rgb[bg] = col_rust_dark * 0.75 + grain[bg]

    rgba = np.ones((H, W, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb, 0.0, 1.0)

    img = bpy.data.images.new("tex_armadilha_urso_dread", width=W, height=H, alpha=True)
    img.colorspace_settings.name = 'sRGB'
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = tex_path
    img.file_format = 'PNG'
    img.save()
    return img


# ==============================================================================
# MATERIAL E EXPORTAÇÃO GLB PARA GODOT 4
# ==============================================================================
def criar_material_dread(img):
    """
    Cria Principled BSDF estilo Dread Fields / PS2:
      - Textura com interpolação Closest (Nearest)
      - Roughness = 1.0 (totalmente fosco)
      - Specular IOR Level = 0.0 (sem brilho moderno)
    """
    mat = bpy.data.materials.new(name="Mat_Armadilha_Urso_Dread")
    if mat.node_tree is None:
        mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links

    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Specular IOR Level"].default_value = 0.0

    tex_node = nodes.new("ShaderNodeTexImage")
    tex_node.image = img
    tex_node.interpolation = 'Closest'
    tex_node.location = (-320, 260)

    links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def criar_animacao_fechar(mand_esq, mand_dir):
    """
    Cria a animação 'fechar' (12 frames @ 30 fps = 0.40s) com disparo rápido de mola
    e leve rebote mecânico ao travar, usando NLA Tracks de mesmo nome para exportar
    como uma única animação unificada no GLB (pronta para AnimationPlayer no Godot 4).
    """
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.frame_start = 0
    scene.frame_end = 12

    # Curva de disparo violento: (frame, ângulo em graus)
    # 0: aberta | 1: destrava | 4: golpe máximo (overshoot) | 6: rebote | 9: assenta | 12: travada
    keyframes_deg = [
        (0, 0.0),
        (1, 9.0),
        (4, CLOSED_ANGLE_DEG + 3.0),
        (6, CLOSED_ANGLE_DEG - 2.5),
        (9, CLOSED_ANGLE_DEG + 0.8),
        (12, CLOSED_ANGLE_DEG),
    ]

    alvos = [
        (mand_esq, -1.0, "Action_Fechar_Esq"),
        (mand_dir, +1.0, "Action_Fechar_Dir"),
    ]

    for obj, sinal, action_name in alvos:
        obj.rotation_mode = 'XYZ'
        for frame, deg in keyframes_deg:
            obj.rotation_euler = (math.radians(sinal * deg), 0.0, 0.0)
            obj.keyframe_insert(data_path="rotation_euler", index=0, frame=frame)

        action = obj.animation_data.action
        action.name = action_name

        # Empurra a Action para uma NLA Track chamada 'fechar' para unificar no GLB
        track = obj.animation_data.nla_tracks.new()
        track.name = "fechar"
        strip = track.strips.new("fechar", int(action.frame_range[0]), action)
        strip.action_frame_start = 0
        strip.action_frame_end = 12
        obj.animation_data.action = None

    # Volta para o frame 0 (pose aberta/armada como estado inicial padrão)
    scene.frame_set(0)
    mand_esq.rotation_euler = (0.0, 0.0, 0.0)
    mand_dir.rotation_euler = (0.0, 0.0, 0.0)


def contar_triangulos(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def main():
    limpar_cena()
    rng = random.Random(SEED)

    # 1. Cria os objetos
    base = criar_armadilha_base(rng)

    # Mandíbula Esq (-Y no Blender) com 6 dentes intercalados
    mand_esq = criar_mandibula(
        nome="Mandibula_Esq",
        lado_y=-1.0,
        num_dentes=6,
        angulos_dentes_deg=[22.0, 49.0, 76.0, 104.0, 131.0, 158.0],
        rng=rng,
    )

    # Mandíbula Dir (+Y no Blender) com 5 dentes nos meios-ângulos (sem colisão ao fechar)
    mand_dir = criar_mandibula(
        nome="Mandibula_Dir",
        lado_y=1.0,
        num_dentes=5,
        angulos_dentes_deg=[35.5, 62.5, 90.0, 117.5, 144.5],
        rng=rng,
    )

    # 2. Monta hierarquia preservando a posição local das dobradiças
    mand_esq.parent = base
    mand_esq.matrix_parent_inverse = Matrix.Identity(4)
    mand_esq.location = (0.0, 0.0, HINGE_Z)

    mand_dir.parent = base
    mand_dir.matrix_parent_inverse = Matrix.Identity(4)
    mand_dir.location = (0.0, 0.0, HINGE_Z)

    objetos = [base, mand_esq, mand_dir]

    # Garante Scale = (1, 1, 1) e Rotation = (0, 0, 0) aplicados
    for obj in objetos:
        obj.scale = (1.0, 1.0, 1.0)
        obj.rotation_euler = (0.0, 0.0, 0.0)

    # 3. UV Mapping limpo e geração da textura 256x256
    aplicar_uv_atlas(objetos)
    img = gerar_textura_dread_256(objetos, TEX_PATH)

    # 4. Aplica material fosco com filtro Closest
    mat = criar_material_dread(img)
    for obj in objetos:
        obj.data.materials.append(mat)

    # 5. Cria animação 'fechar' nas duas mandíbulas (NLA unificado)
    criar_animacao_fechar(mand_esq, mand_dir)

    # 6. Validação de contagem de triângulos e dimensões
    bpy.context.view_layer.update()
    total_tris = sum(contar_triangulos(o) for o in objetos)
    for o in objetos:
        print(f"[DELUSIO] {o.name}: {contar_triangulos(o)} triângulos | loc={tuple(round(v, 4) for v in o.location)} | scale={tuple(o.scale)}")
    print(f"[DELUSIO] Total de triângulos: {total_tris} (alvo: 180 - 380)")

    # Bounding box total aberto
    all_pts = [o.matrix_world @ v.co for o in objetos for v in o.data.vertices]
    xs = [p.x for p in all_pts]
    ys = [p.y for p in all_pts]
    zs = [p.z for p in all_pts]
    print(
        f"[DELUSIO] Dimensões abertas (m): "
        f"X={max(xs)-min(xs):.3f} ({min(xs):.3f}..{max(xs):.3f}), "
        f"Y={max(ys)-min(ys):.3f} ({min(ys):.3f}..{max(ys):.3f}), "
        f"Z={max(zs)-min(zs):.3f} ({min(zs):.3f}..{max(zs):.3f})"
    )

    # Simula pose fechada (±CLOSED_ANGLE_DEG no eixo X) para validar altura fechada
    rot_esq = Matrix.Rotation(math.radians(-CLOSED_ANGLE_DEG), 4, 'X')
    rot_dir = Matrix.Rotation(math.radians(+CLOSED_ANGLE_DEG), 4, 'X')
    closed_zs = [v.co.z for v in base.data.vertices]
    for v in mand_esq.data.vertices:
        closed_zs.append((Matrix.Translation((0.0, 0.0, HINGE_Z)) @ rot_esq @ v.co).z)
    for v in mand_dir.data.vertices:
        closed_zs.append((Matrix.Translation((0.0, 0.0, HINGE_Z)) @ rot_dir @ v.co).z)
    print(
        f"[DELUSIO] Altura simulada fechada (±{CLOSED_ANGLE_DEG:.0f}° em X): "
        f"Z={max(closed_zs)-min(closed_zs):.3f}m"
    )

    if not (180 <= total_tris <= 380):
        raise RuntimeError(f"Contagem de triângulos fora do orçamento (180-380): {total_tris}")

    # 7. Exporta GLB mantendo hierarquia de pai e filhos e animação 'fechar' para Godot 4
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(
        filepath=GLB_PATH,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_materials='EXPORT',
        export_image_format='AUTO',
        export_original_specular=True,
        export_normals=True,
        export_texcoords=True,
        export_animations=True,
        export_animation_mode='NLA_TRACKS',
        export_frame_range=True,
    )
    print(f"[DELUSIO] Textura salva em: {TEX_PATH}")
    print(f"[DELUSIO] GLB exportado em: {GLB_PATH}")

    # 8. Empacota a textura e salva o arquivo .blend
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    print(f"[DELUSIO] Arquivo .blend salvo em: {BLEND_PATH}")


if __name__ == "__main__":
    main()
