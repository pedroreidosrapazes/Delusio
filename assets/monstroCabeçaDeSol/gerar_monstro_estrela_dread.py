"""
Gerador procedural do Monstro Cabeca de Sol / Estrela (Analog Horror Low-Poly)
para o jogo "Delusio" (Godot 4.x).

Execucao headless via Blender:
    blender --background --python gerar_monstro_estrela_dread.py

Gera no diretorio do script:
    - tex_corpo_monstro_analog.png (256x256)
    - tex_cabeca_estrela_analog.png (256x256)
    - tex_olho_monstro_analog.png (256x256)
    - monstro_estrela_dread.blend (com texturas empacotadas)
    - monstro_estrela_dread.glb (pronto para Godot 4, Scale=1,1,1)
"""

import math
import os
import struct
import zlib
import bmesh
import bpy
import numpy as np
from mathutils import Euler, Vector

OUTPUT_DIR = os.path.dirname(os.path.abspath(__file__))

TEX_BODY_PATH = os.path.join(OUTPUT_DIR, "tex_corpo_monstro_analog.png")
TEX_STAR_PATH = os.path.join(OUTPUT_DIR, "tex_cabeca_estrela_analog.png")
TEX_EYE_PATH = os.path.join(OUTPUT_DIR, "tex_olho_monstro_analog.png")
BLEND_PATH = os.path.join(OUTPUT_DIR, "monstro_estrela_dread.blend")
GLB_PATH = os.path.join(OUTPUT_DIR, "monstro_estrela_dread.glb")


def clear_scene():
    """Remove todos os objetos, malhas, materiais e imagens orfas da cena."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    """Empacota um chunk PNG com CRC32."""
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)


def save_rgba_png(name: str, rgba: np.ndarray, filepath: str) -> bpy.types.Image:
    """Grava PNG RGBA uint8 diretamente em disco via zlib/struct e carrega no Blender."""
    h, w, _ = rgba.shape
    u8 = np.clip(np.round(rgba * 255.0), 0, 255).astype(np.uint8)
    # Adiciona filtro PNG type 0 no inicio de cada linha
    raw_rows = b"".join(b"\x00" + u8[y].tobytes() for y in range(h))
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png_bytes = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", zlib.compress(raw_rows, level=6))
        + _png_chunk(b"IEND", b"")
    )
    with open(filepath, "wb") as f:
        f.write(png_bytes)

    img = bpy.data.images.load(filepath, check_existing=False)
    img.name = name
    img.colorspace_settings.name = "sRGB"
    return img


def generate_analog_textures() -> tuple[bpy.types.Image, bpy.types.Image, bpy.types.Image]:
    """Gera as 3 texturas retro VHS/PS1 baseadas na paleta da imagem de referencia."""
    rng = np.random.default_rng(1999)
    size = 256
    y_idx, x_idx = np.mgrid[0:size, 0:size]
    u = x_idx / float(size - 1)
    v = y_idx / float(size - 1)

    # Scanlines VHS compartilhadas e ruido de fita magnetica
    scanline = 1.0 - 0.08 * ((y_idx % 2) == 0).astype(np.float32)
    row_jitter = rng.normal(0.0, 0.025, size=(size, 1)).astype(np.float32)
    grain_fine = rng.normal(0.0, 0.035, size=(size, size)).astype(np.float32)

    # -------------------------------------------------------------------------
    # 1. tex_corpo_monstro_analog.png (Preto-carvao / cinza escuro fosco + VHS)
    # -------------------------------------------------------------------------
    # Paleta da referencia: mediano [7, 7, 12], p90 [34, 35, 37]
    mottle_coarse = (
        0.5 * np.sin(u * 18.0 + np.cos(v * 11.0))
        + 0.5 * np.cos(v * 23.0 - np.sin(u * 14.0))
    )
    rib_streaks = np.sin(v * 42.0 + rng.normal(0, 0.2, (size, size))) * 0.5 + 0.5
    body_val = (
        0.038
        + 0.026 * (mottle_coarse * 0.5 + 0.5)
        + 0.018 * rib_streaks
        + row_jitter * 0.45
        + grain_fine * 0.65
    )
    body_val *= scanline
    body_val = np.clip(body_val, 0.012, 0.145)

    body_rgba = np.ones((size, size, 4), dtype=np.float32)
    body_rgba[:, :, 0] = body_val * 0.90
    body_rgba[:, :, 1] = body_val * 0.92
    body_rgba[:, :, 2] = body_val * 1.18  # leve tom azulado-carvao do model sheet
    img_body = save_rgba_png("tex_corpo_monstro_analog", body_rgba, TEX_BODY_PATH)

    # -------------------------------------------------------------------------
    # 2. tex_cabeca_estrela_analog.png (Palido branco-amarelado estourado VHS)
    # -------------------------------------------------------------------------
    # Paleta da referencia: mediano [239, 247, 199], sombra [205, 203, 164], p90 [254, 254, 232]
    bone_mottle = (
        0.5 * np.sin(u * 13.0 + v * 7.0)
        + 0.5 * np.cos(u * 21.0 - v * 17.0)
    )
    star_base = (
        0.90
        + 0.06 * bone_mottle
        + row_jitter * 0.65
        + grain_fine * 0.85
    )
    star_base *= scanline
    star_rgba = np.ones((size, size, 4), dtype=np.float32)
    star_rgba[:, :, 0] = np.clip(star_base * 0.97, 0.72, 1.0)
    star_rgba[:, :, 1] = np.clip(star_base * 0.98, 0.72, 1.0)
    star_rgba[:, :, 2] = np.clip(star_base * 0.80, 0.58, 0.94)  # tom amarelado-osso
    img_star = save_rgba_png("tex_cabeca_estrela_analog", star_rgba, TEX_STAR_PATH)

    # -------------------------------------------------------------------------
    # 3. tex_olho_monstro_analog.png (Esclera amarelada/injetada + iris/pupila)
    # -------------------------------------------------------------------------
    dx = (u - 0.5) * 2.0
    dy = (v - 0.5) * 2.0
    r = np.sqrt(dx * dx + dy * dy)
    theta = np.arctan2(dy, dx)

    # Base: esclera amarelada/off-white [228, 215, 190]
    eye_rgb = np.zeros((size, size, 3), dtype=np.float32)
    eye_rgb[:, :, 0] = 0.89
    eye_rgb[:, :, 1] = 0.84
    eye_rgb[:, :, 2] = 0.75

    # Veias capilares vermelhas irradiando da borda para o centro
    vein_wave = (
        np.sin(theta * 13.0 + np.sin(r * 16.0) * 1.4)
        + 0.6 * np.sin(theta * 29.0 - r * 12.0)
    )
    vein_mask = np.clip((vein_wave - 1.05) * 3.5, 0.0, 1.0) * np.clip((r - 0.34) / 0.55, 0.0, 1.0)
    eye_rgb[:, :, 0] = eye_rgb[:, :, 0] * (1.0 - 0.20 * vein_mask) + 0.68 * (0.20 * vein_mask)
    eye_rgb[:, :, 1] = eye_rgb[:, :, 1] * (1.0 - 0.65 * vein_mask) + 0.14 * (0.65 * vein_mask)
    eye_rgb[:, :, 2] = eye_rgb[:, :, 2] * (1.0 - 0.65 * vein_mask) + 0.14 * (0.65 * vein_mask)

    # Borda inflamada rosada/vermelha e vinco escuro de palpebra nas extremidades
    rim_blend = np.clip((r - 0.62) / 0.24, 0.0, 1.0)
    pink_rim = np.array([0.74, 0.38, 0.40], dtype=np.float32)
    eye_rgb = eye_rgb * (1.0 - rim_blend[:, :, None]) + pink_rim * rim_blend[:, :, None]

    outer_shadow = np.clip((r - 0.84) / 0.16, 0.0, 1.0)
    dark_crease = np.array([0.22, 0.10, 0.11], dtype=np.float32)
    eye_rgb = eye_rgb * (1.0 - outer_shadow[:, :, None]) + dark_crease * outer_shadow[:, :, None]

    # Iris escura marrom-carvao com estrias radiais
    iris_r = 0.36
    pupil_r = 0.20
    iris_edge = np.clip(1.0 - (r - iris_r) / 0.025, 0.0, 1.0)
    iris_striation = 0.5 + 0.5 * np.sin(theta * 36.0 + rng.normal(0, 0.25, (size, size)))
    iris_col = np.zeros_like(eye_rgb)
    iris_col[:, :, 0] = 0.12 + 0.08 * iris_striation
    iris_col[:, :, 1] = 0.08 + 0.05 * iris_striation
    iris_col[:, :, 2] = 0.07 + 0.04 * iris_striation
    eye_rgb = eye_rgb * (1.0 - iris_edge[:, :, None]) + iris_col * iris_edge[:, :, None]

    # Pupila preto-profundo centralizada
    pupil_edge = np.clip(1.0 - (r - pupil_r) / 0.02, 0.0, 1.0)
    pupil_col = np.array([0.015, 0.015, 0.018], dtype=np.float32)
    eye_rgb = eye_rgb * (1.0 - pupil_edge[:, :, None]) + pupil_col * pupil_edge[:, :, None]

    # Pequeno reflexo dessaturado analogico no canto superior esquerdo da iris
    glint_dist = np.sqrt((u - 0.44) ** 2 + (v - 0.44) ** 2)
    glint = np.clip(1.0 - glint_dist / 0.032, 0.0, 1.0) * 0.55
    eye_rgb += glint[:, :, None]

    # Aplica scanlines e ruido VHS
    eye_rgb = eye_rgb * scanline[:, :, None] + (row_jitter[:, :, None] * 0.4 + grain_fine[:, :, None] * 0.5)
    eye_rgba = np.ones((size, size, 4), dtype=np.float32)
    eye_rgba[:, :, :3] = np.clip(eye_rgb, 0.01, 1.0)
    img_eye = save_rgba_png("tex_olho_monstro_analog", eye_rgba, TEX_EYE_PATH)

    return img_body, img_star, img_eye


def add_loop(bm: bmesh.types.BMesh, center: Vector, rx: float, ry_front: float, ry_back: float,
             sides: int, front_pinch: float = 1.0, back_push: float = 1.0) -> list[bmesh.types.BMVert]:
    """Cria um anel de vertices no plano XY centrado em `center`."""
    verts = []
    for i in range(sides):
        ang = 2.0 * math.pi * i / sides
        ca = math.cos(ang)
        sa = math.sin(ang)
        x = center.x + rx * ca
        if sa >= 0.0:
            # +Y = costas
            y = center.y + ry_back * sa * (back_push if sa > 0.85 else 1.0)
        else:
            # -Y = frente
            y = center.y + ry_front * sa * (front_pinch if sa < -0.85 else 1.0)
        verts.append(bm.verts.new((x, y, center.z)))
    return verts


def bridge_loops(bm: bmesh.types.BMesh, loop_a: list, loop_b: list):
    """Conecta dois aneis de mesmo tamanho com quads."""
    n = len(loop_a)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((loop_a[i], loop_a[j], loop_b[j], loop_b[i]))


def build_finger_spike(bm: bmesh.types.BMesh, base_center: Vector, knuckle_center: Vector,
                       tip_pos: Vector, base_r: float = 0.0085, knuckle_r: float = 0.0055):
    """Cria um dedo alongado em garra (prisma triangular de 2 segmentos) = 9 triangulos."""
    r0 = []
    r1 = []
    for i in range(3):
        ang = 2.0 * math.pi * i / 3.0
        ox, oy = math.cos(ang), math.sin(ang)
        r0.append(bm.verts.new((base_center.x + base_r * ox, base_center.y + base_r * oy, base_center.z)))
        r1.append(bm.verts.new((knuckle_center.x + knuckle_r * ox, knuckle_center.y + knuckle_r * oy, knuckle_center.z)))
    tip = bm.verts.new((tip_pos.x, tip_pos.y, tip_pos.z))
    bm.faces.new((r0[2], r0[1], r0[0]))
    bridge_loops(bm, r0, r1)
    for i in range(3):
        j = (i + 1) % 3
        bm.faces.new((r1[i], r1[j], tip))


def build_body_mesh() -> bpy.types.Object:
    """Constroi Monstro_Corpo (tronco esguio, pescoco inclinado, bracos/dedos longos, pernas/pes)."""
    bm = bmesh.new()

    # 1. Torso e Pescoco (aneis de 8 lados; -Y = frente, +Y = costas)
    torso_specs = [
        # (z, cy, rx, ry_front, ry_back, front_pinch, back_push)
        (0.995,  0.024, 0.072, 0.048, 0.050, 1.00, 1.00),  # 0: base pelvis estreita entre coxas
        (1.065,  0.026, 0.128, 0.058, 0.062, 0.96, 1.02),  # 1: quadril medio
        (1.155,  0.036, 0.146, 0.060, 0.068, 0.92, 1.05),  # 2: crista iliaca angulosa
        (1.280,  0.060, 0.086, 0.048, 0.056, 0.85, 1.12),  # 3: cintura estreita
        (1.405,  0.064, 0.114, 0.058, 0.074, 0.88, 1.18),  # 4: costelas inferiores
        (1.525,  0.046, 0.165, 0.066, 0.086, 0.95, 1.20),  # 5: peitoral / costas curvadas
        (1.615,  0.022, 0.192, 0.056, 0.070, 1.00, 1.08),  # 6: ombros / clavicula
        (1.705,  0.000, 0.066, 0.050, 0.060, 1.00, 1.05),  # 7: base do pescoco
        (1.815, -0.058, 0.042, 0.042, 0.045, 1.00, 1.00),  # 8: meio do pescoco inclinado
        (1.890, -0.142, 0.026, 0.028, 0.028, 1.00, 1.00),  # 9: topo pescoco encaixado atras da estrela
    ]
    torso_loops = [
        add_loop(bm, Vector((0.0, cy, z)), rx, ry_f, ry_b, 8, fp, bp)
        for z, cy, rx, ry_f, ry_b, fp, bp in torso_specs
    ]
    bm.faces.new(list(reversed(torso_loops[0])))
    for k in range(len(torso_loops) - 1):
        bridge_loops(bm, torso_loops[k], torso_loops[k + 1])
    bm.faces.new(torso_loops[-1])

    # 2. Pernas + Pes em cunha (z_min exatamente = 0.000m)
    for sign in (-1.0, 1.0):
        leg_specs = [
            # (z, cx, cy, rx, ry)
            (1.105, sign * 0.084,  0.024, 0.058, 0.058),  # encaixe interno do quadril (sem fresta)
            (0.840, sign * 0.132, -0.006, 0.044, 0.046),  # meio da coxa
            (0.570, sign * 0.148, -0.044, 0.036, 0.040),  # joelho projetado a frente
            (0.340, sign * 0.152, -0.008, 0.030, 0.034),  # canela
            (0.105, sign * 0.162,  0.025, 0.025, 0.028),  # tornozelo
        ]
        leg_loops = [
            add_loop(bm, Vector((cx, cy, z)), rx, ry, ry, 6)
            for z, cx, cy, rx, ry in leg_specs
        ]
        bm.faces.new(list(reversed(leg_loops[0])))
        for k in range(len(leg_loops) - 1):
            bridge_loops(bm, leg_loops[k], leg_loops[k + 1])

        # Pe em cunha alinhado no chao z = 0.000m (calcanhar atras, ponta longa a frente)
        ankle = leg_loops[-1]
        sole_coords = [
            (sign * 0.194, -0.020, 0.0),  # lateral externo meio
            (sign * 0.182,  0.076, 0.0),  # calcanhar externo
            (sign * 0.144,  0.076, 0.0),  # calcanhar interno
            (sign * 0.144, -0.020, 0.0),  # lateral interno meio
            (sign * 0.180, -0.140, 0.0),  # ponta do pe interna
            (sign * 0.214, -0.140, 0.0),  # ponta do pe externa
        ]
        if sign < 0.0:
            sole_coords = [
                (-0.144, -0.020, 0.0),
                (-0.144,  0.076, 0.0),
                (-0.182,  0.076, 0.0),
                (-0.194, -0.020, 0.0),
                (-0.214, -0.140, 0.0),
                (-0.180, -0.140, 0.0),
            ]
        sole_verts = [bm.verts.new(c) for c in sole_coords]
        bridge_loops(bm, ankle, sole_verts)
        bm.faces.new(sole_verts)

    # 3. Bracos muito longos + Maos + 4 Dedos em garra
    for sign in (-1.0, 1.0):
        arm_specs = [
            # (z, cx, cy, rx, ry)
            (1.600, sign * 0.162, 0.022, 0.050, 0.050),  # encaixe deltoide dentro do ombro (sem degrau)
            (1.525, sign * 0.205, 0.026, 0.042, 0.044),  # deltoide lateral suave
            (1.340, sign * 0.250, 0.048, 0.032, 0.034),  # meio braco
            (1.150, sign * 0.285, 0.068, 0.028, 0.030),  # cotovelo recuado
            (0.850, sign * 0.322, 0.040, 0.024, 0.026),  # meio antebraco
            (0.560, sign * 0.355, 0.012, 0.020, 0.024),  # pulso
            (0.455, sign * 0.366, 0.004, 0.017, 0.038),  # palma fina e larga frente-tras
        ]
        arm_loops = [
            add_loop(bm, Vector((cx, cy, z)), rx, ry, ry, 6)
            for z, cx, cy, rx, ry in arm_specs
        ]
        bm.faces.new(list(reversed(arm_loops[0])))
        for k in range(len(arm_loops) - 1):
            bridge_loops(bm, arm_loops[k], arm_loops[k + 1])
        bm.faces.new(arm_loops[-1])

        # 4 dedos alongados e pontiagudos pendentes ate z ~ 0.24m (enraizados na palma)
        fingers = [
            # Polegar interno-frontal (curvado para dentro)
            (Vector((sign * 0.356, -0.026, 0.468)), Vector((sign * 0.336, -0.044, 0.395)), Vector((sign * 0.320, -0.034, 0.330)), 0.010, 0.006),
            # Indicador frontal
            (Vector((sign * 0.366, -0.020, 0.462)), Vector((sign * 0.362, -0.034, 0.355)), Vector((sign * 0.338, -0.022, 0.260)), 0.011, 0.006),
            # Medio central (mais longo)
            (Vector((sign * 0.368,  0.004, 0.460)), Vector((sign * 0.366, -0.008, 0.342)), Vector((sign * 0.342, -0.004, 0.240)), 0.011, 0.006),
            # Anelar/minimo traseiro
            (Vector((sign * 0.366,  0.028, 0.464)), Vector((sign * 0.362,  0.020, 0.365)), Vector((sign * 0.342,  0.016, 0.275)), 0.010, 0.006),
        ]
        for b_pos, k_pos, t_pos, br, kr in fingers:
            build_finger_spike(bm, b_pos, k_pos, t_pos, br, kr)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Monstro_Corpo_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    for poly in mesh.polygons:
        poly.use_smooth = False

    obj = bpy.data.objects.new("Monstro_Corpo", mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def build_star_head_mesh() -> bpy.types.Object:
    """Constroi Monstro_Cabeca_Estrela (estrela organica de 8 pontas com cristas poligonais)."""
    bm = bmesh.new()

    center_y = -0.155
    center_z = 1.970

    # 8 pontas (indices pares) + 8 vales (indices impares) = 16 vertices perimetrais
    # Angulo 0 = +X, 90 = +Z (topo), 270 = -Z (base apontando para o peito)
    tip_radii = {
        0: 0.318,    # direita
        45: 0.310,   # sup dir
        90: 0.330,   # topo -> z = 1.970 + 0.330 = 2.300m exato
        135: 0.310,  # sup esq
        180: 0.318,  # esquerda
        225: 0.315,  # inf esq
        270: 0.335,  # base longa sobre o peito
        315: 0.315,  # inf dir
    }

    perim_verts = []
    front_inner = []
    back_inner = []

    for i in range(16):
        deg = i * 22.5
        rad = math.radians(deg)
        ca, sa = math.cos(rad), math.sin(rad)
        is_tip = (i % 2 == 0)

        if is_tip:
            r_out = tip_radii[int(round(deg)) % 360]
            y_out = center_y - 0.004
            y_fi = center_y - 0.044  # crista frontal acentuada nos raios
            y_bi = center_y + 0.042  # crista traseira acentuada nos raios
        else:
            r_out = 0.148 if sa >= 0.0 else 0.136
            y_out = center_y + 0.002
            y_fi = center_y - 0.028  # vale frontal mais recuado
            y_bi = center_y + 0.028  # vale traseiro mais recuado

        perim_verts.append(bm.verts.new((r_out * ca, y_out, center_z + r_out * sa)))
        front_inner.append(bm.verts.new((0.094 * ca, y_fi, center_z + 0.088 * sa)))
        back_inner.append(bm.verts.new((0.072 * ca, y_bi, center_z + 0.072 * sa)))

    front_center = bm.verts.new((0.0, center_y - 0.020, center_z))
    back_center = bm.verts.new((0.0, center_y + 0.052, center_z))

    # Faces frontais (anel interno -> perimetro) e fechamento atras do olho
    for i in range(16):
        j = (i + 1) % 16
        bm.faces.new((front_inner[i], perim_verts[i], perim_verts[j], front_inner[j]))
        bm.faces.new((front_center, front_inner[i], front_inner[j]))

    # Faces traseiras (perimetro -> anel traseiro -> apice traseiro)
    for i in range(16):
        j = (i + 1) % 16
        bm.faces.new((perim_verts[i], back_inner[i], back_inner[j], perim_verts[j]))
        bm.faces.new((back_inner[i], back_center, back_inner[j]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Monstro_Cabeca_Estrela_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    for poly in mesh.polygons:
        poly.use_smooth = False

    obj = bpy.data.objects.new("Monstro_Cabeca_Estrela", mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def build_eye_mesh() -> bpy.types.Object:
    """Constroi Monstro_Olho_Detalhes (globo ocular central protuberante low-poly)."""
    bm = bmesh.new()
    # Esfera UV de 12 segmentos x 4 aneis (72 triangulos) rotacionada para polo frontal (-Y)
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=4, radius=1.0)
    bmesh.ops.rotate(
        bm,
        cent=(0.0, 0.0, 0.0),
        matrix=Euler((math.radians(90.0), 0.0, 0.0)).to_matrix(),
        verts=bm.verts,
    )

    # Alinha ao encaixe frontal da estrela (achatada em Y, levemente oval em X/Z)
    center = Vector((0.0, -0.180, 1.973))
    for v in bm.verts:
        v.co.x = v.co.x * 0.098 + center.x
        v.co.y = v.co.y * 0.052 + center.y
        v.co.z = v.co.z * 0.090 + center.z

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Monstro_Olho_Detalhes_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    for poly in mesh.polygons:
        poly.use_smooth = False

    obj = bpy.data.objects.new("Monstro_Olho_Detalhes", mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def apply_uv_smart_project(obj: bpy.types.Object):
    """Aplica Smart UV Project limpo no objeto especificado."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")


def apply_uv_project_from_view_front(obj: bpy.types.Object):
    """Aplica projecao ortografica frontal (-Y -> +Y) normalizada [0, 1] para alinhar a pupila."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    uv_layer = bm.loops.layers.uv.verify()

    xs = [v.co.x for v in bm.verts]
    zs = [v.co.z for v in bm.verts]
    min_x, max_x = min(xs), max(xs)
    min_z, max_z = min(zs), max(zs)
    span_x = max(max_x - min_x, 1e-6)
    span_z = max(max_z - min_z, 1e-6)

    for face in bm.faces:
        for loop in face.loops:
            u = (loop.vert.co.x - min_x) / span_x
            v = (loop.vert.co.z - min_z) / span_z
            loop[uv_layer].uv = (u, v)

    bm.to_mesh(obj.data)
    bm.free()


def create_retro_material(
    name: str,
    image: bpy.types.Image,
    roughness: float,
    specular_ior: float,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    """Cria material Principled BSDF com filtragem Closest (PS1/VHS)."""
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()

    out = nodes.new(type="ShaderNodeOutputMaterial")
    out.location = (350, 0)

    bsdf = nodes.new(type="ShaderNodeBsdfPrincipled")
    bsdf.location = (50, 0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Specular IOR Level"].default_value = specular_ior
    bsdf.inputs["Emission Strength"].default_value = emission_strength

    tex = nodes.new(type="ShaderNodeTexImage")
    tex.location = (-280, 0)
    tex.image = image
    tex.interpolation = "Closest"

    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if emission_strength > 0.0:
        links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    return mat


def assign_material(obj: bpy.types.Object, mat: bpy.types.Material):
    """Atribui o material exclusivo ao objeto."""
    obj.data.materials.clear()
    obj.data.materials.append(mat)


def count_triangles(obj: bpy.types.Object) -> int:
    """Retorna o numero exato de triangulos da malha."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    tri_count = len(bm.faces)
    bm.free()
    return tri_count


def main():
    clear_scene()

    # 1. Gerar texturas analog horror 256x256
    img_body, img_star, img_eye = generate_analog_textures()

    # 2. Modelar as 3 submalhas com origem em (0, 0, 0) no chao entre os pes
    obj_body = build_body_mesh()
    obj_star = build_star_head_mesh()
    obj_eye = build_eye_mesh()

    objs = [obj_body, obj_star, obj_eye]

    # Garantir transformacoes zeradas e escala (1, 1, 1)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.location = (0.0, 0.0, 0.0)
        obj.rotation_euler = (0.0, 0.0, 0.0)
        obj.scale = (1.0, 1.0, 1.0)
        obj.select_set(True)
    bpy.context.view_layer.objects.active = obj_body
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # 3. UV Mapping
    apply_uv_smart_project(obj_body)
    apply_uv_smart_project(obj_star)
    apply_uv_project_from_view_front(obj_eye)

    # 4. Materiais com interpolacao Closest
    mat_body = create_retro_material(
        "Mat_Monstro_Corpo",
        img_body,
        roughness=1.0,
        specular_ior=0.0,
        emission_strength=0.0,
    )
    mat_star = create_retro_material(
        "Mat_Monstro_Cabeca_Estrela",
        img_star,
        roughness=0.92,
        specular_ior=0.05,
        emission_strength=0.25,
    )
    mat_eye = create_retro_material(
        "Mat_Monstro_Olho_Detalhes",
        img_eye,
        roughness=0.45,
        specular_ior=0.20,
        emission_strength=0.25,
    )

    assign_material(obj_body, mat_body)
    assign_material(obj_star, mat_star)
    assign_material(obj_eye, mat_eye)

    # 5. Empacotar texturas e salvar .blend
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

    # 6. Exportar .glb para Godot 4 (Y-up, escala aplicada)
    bpy.ops.export_scene.gltf(
        filepath=GLB_PATH,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_image_format="AUTO",
    )

    # 7. Relatorio de verificacao
    total_tris = 0
    min_z = float("inf")
    max_z = float("-inf")
    print("=== RELATORIO MONSTRO CABECA DE SOL / ESTRELA ===")
    for obj in objs:
        tris = count_triangles(obj)
        total_tris += tris
        zs = [(obj.matrix_world @ v.co).z for v in obj.data.vertices]
        min_z = min(min_z, min(zs))
        max_z = max(max_z, max(zs))
        print(f"Objeto: {obj.name} | Material: {obj.data.materials[0].name} | Triangulos: {tris} | Scale: {tuple(round(s, 3) for s in obj.scale)}")
    print(f"Total de triangulos: {total_tris}")
    print(f"Altura total: {max_z - min_z:.3f}m (min_z={min_z:.4f}m, max_z={max_z:.4f}m)")
    print(f"Arquivos gerados: {BLEND_PATH}, {GLB_PATH}")


if __name__ == "__main__":
    main()
