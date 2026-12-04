"""
gerar_vaca_dread.py
Gerador procedural de Vaca Low-Poly estilo PS1 / PS2 / Psychological Horror (Delusio / Godot 4).
Baseado fielmente nas vistas ortográficas de vacaModelSheet.jpg.

Uso via linha de comando:
    blender --background --python gerar_vaca_dread.py
    (ou via Flatpak: flatpak run org.blender.Blender --background --python gerar_vaca_dread.py)
"""

import math
import os
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix


# ==============================================================================
# CONFIGURAÇÕES E DIRETÓRIO DE SAÍDA
# ==============================================================================
def get_output_dir():
    try:
        script_dir = os.path.dirname(os.path.abspath(__file__))
        if script_dir and os.path.isdir(script_dir):
            return script_dir
    except NameError:
        pass
    blend_dir = bpy.path.abspath("//")
    if blend_dir and os.path.isdir(blend_dir):
        return blend_dir
    return os.getcwd()


OUTPUT_DIR = get_output_dir()
TEX_COAT_PATH = os.path.join(OUTPUT_DIR, "tex_pelagem_vaca_dread.png")
GLB_PATH = os.path.join(OUTPUT_DIR, "vaca_dread_fields.glb")
BLEND_PATH = os.path.join(OUTPUT_DIR, "vaca_dread_fields.blend")

COAT_TEX_SIZE = 512

# IDs de região por face (evita sangramento entre zonas na geração da textura)
REG_BODY = 0
REG_HORN = 1
REG_EAR = 2
REG_HOOF = 3
REG_NOSTRIL = 4
REG_UDDER = 5
REG_TAIL_TUFT = 6
REG_MUZZLE = 7


# ==============================================================================
# LIMPEZA DA CENA
# ==============================================================================
def clear_scene():
    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

    for block_coll in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.cameras, bpy.data.lights):
        for block in list(block_coll):
            if block.users == 0:
                block_coll.remove(block)


# ==============================================================================
# AUXILIARES DE MODELAGEM BMESH (SIMÉTRICA, FLAT-SHADED, LIMPA)
# ==============================================================================
def make_ring_8(bm, y, z_top, z_upper, z_mid, z_lower, z_bot, w_upper, w_mid, w_lower, y_tilt_top=0.0, y_tilt_bot=0.0):
    """
    Cria um anel octogonal simétrico em X=0 para o tronco/pescoço/cabeça.
    Ordem (olhando de +Y para -Y, sentido horário):
      0: topo central (espinha)
      1: superior esquerdo (+X)
      2: lateral esquerdo (+X)
      3: inferior esquerdo (+X)
      4: fundo central (barriga/barbela)
      5: inferior direito (-X)
      6: lateral direito (-X)
      7: superior direito (-X)
    """
    pts = [
        (0.0,       y + y_tilt_top, z_top),
        (w_upper,   y + 0.5 * y_tilt_top, z_upper),
        (w_mid,     y, z_mid),
        (w_lower,   y + 0.5 * y_tilt_bot, z_lower),
        (0.0,       y + y_tilt_bot, z_bot),
        (-w_lower,  y + 0.5 * y_tilt_bot, z_lower),
        (-w_mid,    y, z_mid),
        (-w_upper,  y + 0.5 * y_tilt_top, z_upper),
    ]
    return [bm.verts.new(p) for p in pts]


def bridge_rings(bm, ring_a, ring_b, region_layer, region_id=REG_BODY, flip=False):
    n = len(ring_a)
    faces = []
    for i in range(n):
        j = (i + 1) % n
        verts = (ring_a[i], ring_a[j], ring_b[j], ring_b[i]) if not flip else (ring_a[j], ring_a[i], ring_b[i], ring_b[j])
        f = bm.faces.new(verts)
        f.smooth = False
        f[region_layer] = region_id
        faces.append(f)
    return faces


def add_prism_limb(bm, rings_pts, region_layer, region_ids, cap_bottom=True, cap_top=True):
    """Cria um membro (perna/chifre/rabo) a partir de uma lista de anéis de 4 vértices."""
    rings = [[bm.verts.new(p) for p in pts] for pts in rings_pts]
    for idx in range(len(rings) - 1):
        reg = region_ids[idx]
        bridge_rings(bm, rings[idx], rings[idx + 1], region_layer, region_id=reg)
    if cap_top:
        f_top = bm.faces.new(list(reversed(rings[0])))
        f_top.smooth = False
        f_top[region_layer] = region_ids[0]
    if cap_bottom:
        f_bot = bm.faces.new(rings[-1])
        f_bot.smooth = False
        f_bot[region_layer] = region_ids[-1]
    return rings


def make_diamond_4(cx, cy, cz, rx, ry, yaw=0.0):
    """Anel de 4 vértices em formato losango/quadrado rotacionado (ideal para pernas e chifres)."""
    c, s = math.cos(yaw), math.sin(yaw)
    local = [(0.0, ry), (rx, 0.0), (0.0, -ry), (-rx, 0.0)]
    return [(cx + lx * c - ly * s, cy + lx * s + ly * c, cz) for lx, ly in local]


def add_leg(bm, side_sign, is_front, region_layer):
    """
    Adiciona uma perna completa com edge loops nas articulações e casco escuro.
    Inclui leve angulação ossuda no carpo/jarrete e boleto como no model sheet.
    """
    sx = side_sign
    if is_front:
        specs = [
            # (cx,       cy,    cz,   rx,    ry,   yaw,  reg)
            (sx * 0.135, 0.41, 0.96, 0.068, 0.095, 0.0, REG_BODY),   # encaixe ombro (interno)
            (sx * 0.142, 0.41, 0.78, 0.056, 0.072, 0.0, REG_BODY),   # ombro / braço superior
            (sx * 0.135, 0.37, 0.58, 0.042, 0.050, 0.0, REG_BODY),   # cotovelo
            (sx * 0.125, 0.40, 0.37, 0.036, 0.040, 0.0, REG_BODY),   # carpo (leve ossinho interno)
            (sx * 0.132, 0.39, 0.14, 0.030, 0.034, 0.0, REG_BODY),   # boleto (tornozelo)
            (sx * 0.135, 0.41, 0.085,0.037, 0.046, 0.0, REG_HOOF),   # topo do casco
            (sx * 0.138, 0.435,0.00, 0.045, 0.064, 0.0, REG_HOOF),   # sola do casco (Z=0)
        ]
    else:
        specs = [
            (sx * 0.145, -0.44, 0.98, 0.075, 0.130, 0.0, REG_BODY),  # encaixe quadril (interno)
            (sx * 0.155, -0.42, 0.75, 0.066, 0.100, 0.0, REG_BODY),  # coxa / joelho (stifle)
            (sx * 0.140, -0.53, 0.43, 0.040, 0.054, 0.0, REG_BODY),  # jarrete pronunciado para trás
            (sx * 0.140, -0.45, 0.14, 0.030, 0.034, 0.0, REG_BODY),  # boleto
            (sx * 0.142, -0.43, 0.085,0.037, 0.046, 0.0, REG_HOOF),  # topo do casco
            (sx * 0.145, -0.405,0.00, 0.045, 0.064, 0.0, REG_HOOF),  # sola do casco (Z=0)
        ]

    rings_pts = [make_diamond_4(cx, cy, cz, rx, ry, yaw) for (cx, cy, cz, rx, ry, yaw, _) in specs]
    reg_ids = [specs[i + 1][6] for i in range(len(specs) - 1)]
    add_prism_limb(bm, rings_pts, region_layer, reg_ids, cap_bottom=True, cap_top=True)


def add_horn(bm, side_sign, region_layer):
    """Chifre curto de 4 lados ancorado dentro da coroa do crânio, curvando para fora e para cima."""
    sx = side_sign
    # Base r0 embutida no topo lateral do crânio (sem nenhum gap)
    r0 = [
        (sx * 0.082, 0.985, 1.335),
        (sx * 0.102, 0.960, 1.310),
        (sx * 0.082, 0.935, 1.295),
        (sx * 0.065, 0.960, 1.325),
    ]
    r1 = [
        (sx * 0.140, 0.980, 1.365),
        (sx * 0.155, 0.960, 1.345),
        (sx * 0.140, 0.940, 1.332),
        (sx * 0.128, 0.960, 1.355),
    ]
    r2 = [
        (sx * 0.172, 0.985, 1.430),
        (sx * 0.182, 0.970, 1.420),
        (sx * 0.172, 0.955, 1.410),
        (sx * 0.162, 0.970, 1.425),
    ]
    tip_pt = (sx * 0.148, 1.000, 1.490)

    v0 = [bm.verts.new(p) for p in r0]
    v1 = [bm.verts.new(p) for p in r1]
    v2 = [bm.verts.new(p) for p in r2]
    vt = bm.verts.new(tip_pt)

    flip = sx < 0
    bridge_rings(bm, v0, v1, region_layer, REG_HORN, flip=flip)
    bridge_rings(bm, v1, v2, region_layer, REG_HORN, flip=flip)
    for i in range(4):
        j = (i + 1) % 4
        verts = (v2[i], v2[j], vt) if not flip else (v2[j], v2[i], vt)
        f = bm.faces.new(verts)
        f.smooth = False
        f[region_layer] = REG_HORN


def add_ear(bm, side_sign, region_layer):
    """Orelha caída em folha angular larga, pendente para fora e para baixo como no model sheet."""
    sx = side_sign
    r0 = [
        (sx * 0.092, 0.950, 1.290),  # topo
        (sx * 0.096, 0.975, 1.265),  # frente
        (sx * 0.092, 0.950, 1.245),  # baixo
        (sx * 0.088, 0.925, 1.270),  # trás
    ]
    r1 = [
        (sx * 0.195, 0.935, 1.255),  # dorso da orelha
        (sx * 0.200, 0.975, 1.215),  # borda frontal caída
        (sx * 0.195, 0.935, 1.195),  # fundo
        (sx * 0.190, 0.895, 1.225),  # borda traseira
    ]
    tip_pt = (sx * 0.330, 0.915, 1.175)

    v0 = [bm.verts.new(p) for p in r0]
    v1 = [bm.verts.new(p) for p in r1]
    vt = bm.verts.new(tip_pt)

    flip = sx < 0
    bridge_rings(bm, v0, v1, region_layer, REG_EAR, flip=flip)
    for i in range(4):
        j = (i + 1) % 4
        verts = (v1[i], v1[j], vt) if not flip else (v1[j], v1[i], vt)
        f = bm.faces.new(verts)
        f.smooth = False
        f[region_layer] = REG_EAR


def add_tail(bm, region_layer):
    """Rabo fino saindo da garupa e terminando em tufo angular pontiagudo."""
    specs = [
        (0.0, -0.78, 1.23, 0.022, 0.022, REG_BODY),
        (0.0, -0.84, 0.98, 0.015, 0.015, REG_BODY),
        (0.0, -0.86, 0.66, 0.013, 0.013, REG_BODY),
        (0.0, -0.85, 0.44, 0.016, 0.016, REG_TAIL_TUFT),
        (0.0, -0.86, 0.34, 0.036, 0.042, REG_TAIL_TUFT),
    ]
    rings = [[bm.verts.new(p) for p in make_diamond_4(cx, cy, cz, rx, ry)] for cx, cy, cz, rx, ry, _ in specs]
    for i in range(len(rings) - 1):
        bridge_rings(bm, rings[i], rings[i + 1], region_layer, specs[i + 1][5])

    tip_main = bm.verts.new((0.0, -0.865, 0.21))
    last = rings[-1]
    for i in range(4):
        j = (i + 1) % 4
        f = bm.faces.new((last[i], last[j], tip_main))
        f.smooth = False
        f[region_layer] = REG_TAIL_TUFT


def add_udder(bm, region_layer):
    """Úbere visível sob o ventre traseiro retraído, com 4 tetas simples."""
    top = [
        (0.0,   -0.22, 0.78),
        (0.082, -0.32, 0.76),
        (0.0,   -0.42, 0.80),
        (-0.082,-0.32, 0.76),
    ]
    mid = [
        (0.0,   -0.24, 0.64),
        (0.065, -0.32, 0.63),
        (0.0,   -0.40, 0.64),
        (-0.065,-0.32, 0.63),
    ]
    bot = (0.0, -0.32, 0.61)
    vt = [bm.verts.new(p) for p in top]
    vm = [bm.verts.new(p) for p in mid]
    vb = bm.verts.new(bot)

    bridge_rings(bm, vt, vm, region_layer, REG_UDDER)
    for i in range(4):
        j = (i + 1) % 4
        f = bm.faces.new((vm[i], vm[j], vb))
        f.smooth = False
        f[region_layer] = REG_UDDER

    teat_positions = [
        (0.034, -0.28, 0.63, 0.565),
        (-0.034,-0.28, 0.63, 0.565),
        (0.030, -0.36, 0.63, 0.570),
        (-0.030,-0.36, 0.63, 0.570),
    ]
    for tx, ty, z0, z1 in teat_positions:
        r = 0.010
        b_pts = [
            (tx, ty + r, z0),
            (tx + r * 0.866, ty - r * 0.5, z0),
            (tx - r * 0.866, ty - r * 0.5, z0),
        ]
        bv = [bm.verts.new(p) for p in b_pts]
        tv = bm.verts.new((tx, ty, z1))
        for i in range(3):
            j = (i + 1) % 3
            f = bm.faces.new((bv[i], bv[j], tv))
            f.smooth = False
            f[region_layer] = REG_UDDER


# ==============================================================================
# CONSTRUÇÃO DA MALHA PRINCIPAL: Vaca_Corpo
# ==============================================================================
def build_vaca_corpo():
    bm = bmesh.new()
    region_layer = bm.faces.layers.int.new("region_id")

    # Anéis do tronco -> pescoço -> cabeça -> focinho (de trás -Y até a frente +Y)
    # Comprimento total ~2.15m (-0.86 rabo até +1.29 focinho); Cernelha = 1.35m
    # Crista dorsal angular fiel ao model sheet, costelas sutis sem "sanfona", flanco fundo
    torso_specs = [
        # (y,     z_top, z_up,  z_mid, z_low, z_bot, w_up,  w_mid, w_low, yt_top, yt_bot, reg)
        (-0.80, 1.25, 1.18, 1.04, 0.90, 0.85, 0.105, 0.130, 0.072,  0.00,  0.02, REG_BODY),  # 0: garupa traseira
        (-0.60, 1.33, 1.24, 1.05, 0.86, 0.81, 0.175, 0.185, 0.102,  0.00,  0.00, REG_BODY),  # 1: ossos do quadril (marcados, sem quina quadrada)
        (-0.41, 1.27, 1.18, 1.01, 0.85, 0.81, 0.140, 0.142, 0.082,  0.00,  0.00, REG_BODY),  # 2: flanco fundo (cintura retraída)
        (-0.22, 1.28, 1.19, 0.94, 0.72, 0.67, 0.178, 0.215, 0.115,  0.00,  0.00, REG_BODY),  # 3: costela posterior
        (-0.06, 1.29, 1.18, 0.93, 0.70, 0.65, 0.172, 0.210, 0.115,  0.00,  0.00, REG_BODY),  # 4: meio das costelas (barriga baixa)
        ( 0.10, 1.28, 1.19, 0.95, 0.72, 0.67, 0.178, 0.218, 0.118,  0.00,  0.00, REG_BODY),  # 5: costela anterior
        ( 0.26, 1.31, 1.18, 0.96, 0.76, 0.71, 0.155, 0.192, 0.102,  0.00,  0.00, REG_BODY),  # 6: pós-escápula
        ( 0.43, 1.35, 1.22, 0.99, 0.80, 0.74, 0.145, 0.196, 0.098,  0.00,  0.00, REG_BODY),  # 7: cernelha / escápula (1.35m)
        ( 0.58, 1.27, 1.18, 0.99, 0.80, 0.71, 0.102, 0.128, 0.036,  0.00,  0.00, REG_BODY),  # 8: base pescoço + barbela
        ( 0.75, 1.26, 1.19, 1.03, 0.87, 0.78, 0.084, 0.102, 0.025,  0.00,  0.00, REG_BODY),  # 9: meio pescoço + barbela
        ( 0.89, 1.29, 1.22, 1.10, 0.97, 0.92, 0.085, 0.095, 0.038,  0.00,  0.00, REG_BODY),  # 10: garganta / nuca
        ( 0.97, 1.35, 1.285,1.16, 1.045,1.01, 0.112, 0.108, 0.060,  0.00,  0.00, REG_BODY),  # 11: crânio / coroa (chifres/orelhas)
        ( 1.055,1.30, 1.24, 1.13, 1.04, 1.00, 0.095, 0.092, 0.056,  0.00,  0.00, REG_BODY),  # 12: lateral lisa da cabeça / testa
        ( 1.18, 1.195,1.145,1.05, 0.985,0.955,0.058, 0.068, 0.048,  0.00,  0.00, REG_BODY),  # 13: ponte estreita do focinho
        ( 1.29, 1.105,1.065,0.995,0.935,0.915,0.088, 0.100, 0.076, -0.02,  0.01, REG_MUZZLE),# 14: alargamento angular do focinho
        ( 1.32, 1.085,1.050,0.990,0.935,0.920,0.080, 0.092, 0.070, -0.01,  0.00, REG_MUZZLE),# 15: borda frontal do focinho
    ]

    rings = []
    for sp in torso_specs:
        y, zt, zu, zm, zl, zb, wu, wm, wl, ytt, ytb, _ = sp
        rings.append(make_ring_8(bm, y, zt, zu, zm, zl, zb, wu, wm, wl, ytt, ytb))

    for idx in range(len(rings) - 1):
        reg = torso_specs[idx + 1][11]
        bridge_rings(bm, rings[idx], rings[idx + 1], region_layer, region_id=reg)

    # Fechar traseira (anel 0)
    back_center = bm.verts.new((0.0, -0.825, 1.05))
    r0 = rings[0]
    for i in range(8):
        j = (i + 1) % 8
        f = bm.faces.new((r0[j], r0[i], back_center))
        f.smooth = False
        f[region_layer] = REG_BODY

    # Fechar focinho frontal (anel 15) com 2 narinas recuadas (esquerda + direita)
    rf = rings[-1]
    nose_center = bm.verts.new((0.0, 1.325, 1.005))
    nostrils = {}
    for sx in (1.0, -1.0):
        nx, ny, nz = sx * 0.050, 1.315, 1.012
        mouth_ring = [
            bm.verts.new((nx, ny + 0.005, nz + 0.020)),
            bm.verts.new((nx + sx * 0.020, ny - 0.002, nz + 0.002)),
            bm.verts.new((nx, ny + 0.005, nz - 0.016)),
            bm.verts.new((nx - sx * 0.018, ny + 0.008, nz + 0.002)),
        ]
        deep_pt = bm.verts.new((nx - sx * 0.004, ny - 0.026, nz - 0.003))
        nostrils[sx] = (mouth_ring, deep_pt)

        flip = sx < 0
        for i in range(4):
            j = (i + 1) % 4
            verts = (mouth_ring[j], mouth_ring[i], deep_pt) if not flip else (mouth_ring[i], mouth_ring[j], deep_pt)
            f = bm.faces.new(verts)
            f.smooth = False
            f[region_layer] = REG_NOSTRIL

    nl, _ = nostrils[1.0]
    nr, _ = nostrils[-1.0]
    muzzle_tris = [
        (rf[0], nl[0], nose_center),
        (rf[0], nose_center, nr[0]),
        (nl[0], nl[3], nose_center),
        (nr[3], nr[0], nose_center),
        (nl[3], nl[2], nose_center),
        (nr[2], nr[3], nose_center),
        (nl[2], rf[4], nose_center),
        (rf[4], nr[2], nose_center),
        (rf[0], rf[1], nl[0]),
        (rf[1], nl[1], nl[0]),
        (rf[1], rf[2], nl[1]),
        (rf[2], nl[2], nl[1]),
        (rf[2], rf[3], nl[2]),
        (rf[3], rf[4], nl[2]),
        (rf[7], rf[0], nr[0]),
        (rf[7], nr[0], nr[1]),
        (rf[6], rf[7], nr[1]),
        (rf[6], nr[1], nr[2]),
        (rf[5], rf[6], nr[2]),
        (rf[4], rf[5], nr[2]),
    ]
    for v1, v2, v3 in muzzle_tris:
        f = bm.faces.new((v1, v2, v3))
        f.smooth = False
        f[region_layer] = REG_MUZZLE

    add_leg(bm, +1.0, True, region_layer)
    add_leg(bm, -1.0, True, region_layer)
    add_leg(bm, +1.0, False, region_layer)
    add_leg(bm, -1.0, False, region_layer)

    add_horn(bm, +1.0, region_layer)
    add_horn(bm, -1.0, region_layer)

    add_ear(bm, +1.0, region_layer)
    add_ear(bm, -1.0, region_layer)

    add_tail(bm, region_layer)
    add_udder(bm, region_layer)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new("Vaca_Corpo_Mesh")
    bm.to_mesh(mesh)

    face_regions = [0] * len(mesh.polygons)
    bm.faces.ensure_lookup_table()
    for i, f in enumerate(bm.faces):
        face_regions[i] = f[region_layer]
    bm.free()

    obj = bpy.data.objects.new("Vaca_Corpo", mesh)
    bpy.context.collection.objects.link(obj)
    for p in obj.data.polygons:
        p.use_smooth = False

    return obj, face_regions


# ==============================================================================
# CONSTRUÇÃO DOS OLHOS: Vaca_Olhos
# ==============================================================================
EYE_LEFT_CENTER = Vector((0.095, 1.055, 1.235))
EYE_RIGHT_CENTER = Vector((-0.095, 1.055, 1.235))
# Direção do olhar: visível tanto na vista frontal quanto na lateral/3-4
EYE_LEFT_GAZE = Vector((0.62, 0.78, -0.02)).normalized()
EYE_RIGHT_GAZE = Vector((-0.62, 0.78, -0.02)).normalized()
EYE_RADIUS = 0.028


def create_eye_uv_sphere(bm, center, gaze_dir, radius=0.028, segments=6, rings=3):
    """Cria um globo ocular low-poly facetado com o polo frontal alinhado ao gaze_dir."""
    gaze = gaze_dir.normalized()
    up_ref = Vector((0.0, 0.0, 1.0))
    right = gaze.cross(up_ref).normalized()
    up = right.cross(gaze).normalized()

    rot_mat = Matrix((right, up, gaze)).transposed().to_4x4()
    xform = Matrix.Translation(center) @ rot_mat

    ret = bmesh.ops.create_uvsphere(
        bm,
        u_segments=segments,
        v_segments=rings + 1,
        radius=radius,
        matrix=xform,
    )
    verts_set = set(ret["verts"])
    faces = [f for f in bm.faces if all(v in verts_set for v in f.verts)]
    for f in faces:
        f.smooth = False
    return faces, right, up, gaze


def build_vaca_olhos():
    bm = bmesh.new()
    faces_l, r_l, u_l, g_l = create_eye_uv_sphere(bm, EYE_LEFT_CENTER, EYE_LEFT_GAZE, EYE_RADIUS, segments=6, rings=3)
    faces_r, r_r, u_r, g_r = create_eye_uv_sphere(bm, EYE_RIGHT_CENTER, EYE_RIGHT_GAZE, EYE_RADIUS, segments=6, rings=3)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    bm.faces.ensure_lookup_table()
    left_indices = {f.index for f in faces_l}
    right_indices = {f.index for f in faces_r}

    mesh = bpy.data.meshes.new("Vaca_Olhos_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new("Vaca_Olhos", mesh)
    bpy.context.collection.objects.link(obj)
    for p in obj.data.polygons:
        p.use_smooth = False

    eye_meta = [
        (left_indices, EYE_LEFT_CENTER, r_l, u_l, g_l),
        (right_indices, EYE_RIGHT_CENTER, r_r, u_r, g_r),
    ]
    return obj, eye_meta


# ==============================================================================
# UV MAPPING: Smart UV Project (corpo) e Project from View (olhos)
# ==============================================================================
def unwrap_body_smart_uv(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(
        angle_limit=math.radians(66.0),
        margin_method="SCALED",
        island_margin=0.025,
        area_weight=0.0,
        correct_aspect=True,
        scale_to_bounds=False,
    )
    bpy.ops.object.mode_set(mode="OBJECT")


def find_view3d_override():
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            if area.type == "VIEW_3D":
                for region in area.regions:
                    if region.type == "WINDOW":
                        return {"window": win, "screen": win.screen, "area": area, "region": region}
    return None


def unwrap_eyes_project_from_view(obj, eye_meta):
    """
    Aplica Project from View em cada globo ocular alinhado diretamente ao eixo do olhar,
    centralizando a pupila exatamente no centro UV (0.5, 0.5).
    """
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    if not obj.data.uv_layers:
        obj.data.uv_layers.new(name="UVMap")

    override = None if bpy.app.background else find_view3d_override()
    if override is not None:
        space = override["area"].spaces.active
        rv3d = space.region_3d
        orig_persp = rv3d.view_perspective
        orig_rot = rv3d.view_rotation.copy()
        orig_loc = rv3d.view_location.copy()

        for face_indices, center, right, up, gaze in eye_meta:
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="DESELECT")
            bpy.ops.object.mode_set(mode="OBJECT")
            for idx in face_indices:
                obj.data.polygons[idx].select = True
            bpy.ops.object.mode_set(mode="EDIT")

            rot_mat = Matrix((right, up, gaze)).transposed()
            rv3d.view_perspective = "ORTHO"
            rv3d.view_location = center
            rv3d.view_rotation = rot_mat.to_quaternion()
            rv3d.update()

            with bpy.context.temp_override(**override):
                bpy.ops.uv.project_from_view(
                    camera_bounds=False,
                    correct_aspect=True,
                    scale_to_bounds=True,
                )

        rv3d.view_perspective = orig_persp
        rv3d.view_rotation = orig_rot
        rv3d.view_location = orig_loc
        bpy.ops.object.mode_set(mode="OBJECT")
    else:
        uv_layer = obj.data.uv_layers.active.data
        for face_indices, center, right, up, _gaze in eye_meta:
            pts_2d = {}
            for idx in face_indices:
                poly = obj.data.polygons[idx]
                for loop_idx in poly.loop_indices:
                    vi = obj.data.loops[loop_idx].vertex_index
                    if vi not in pts_2d:
                        v = obj.data.vertices[vi].co - center
                        pts_2d[vi] = (v.dot(right), v.dot(up))
            max_extent = max(max(abs(u), abs(vv)) for u, vv in pts_2d.values()) or EYE_RADIUS
            scale = 0.5 / max_extent
            for idx in face_indices:
                poly = obj.data.polygons[idx]
                for loop_idx in poly.loop_indices:
                    vi = obj.data.loops[loop_idx].vertex_index
                    du, dv = pts_2d[vi]
                    uv_layer[loop_idx].uv = (0.5 + du * scale, 0.5 + dv * scale)


# ==============================================================================
# GERAÇÃO PROCEDURAL DAS TEXTURAS RETRÔ (NUMPY + BLENDER IMAGE)
# ==============================================================================
def hash_noise_3d(x, y, z, seed=0):
    val = np.sin(x * 12.9898 + y * 78.233 + z * 37.719 + seed * 19.19) * 43758.5453
    return val - np.floor(val)


def value_noise_3d(x, y, z, freq, seed=0):
    fx, fy, fz = x * freq, y * freq, z * freq
    ix, iy, iz = np.floor(fx), np.floor(fy), np.floor(fz)
    tx, ty, tz = fx - ix, fy - iy, fz - iz
    tx = tx * tx * (3.0 - 2.0 * tx)
    ty = ty * ty * (3.0 - 2.0 * ty)
    tz = tz * tz * (3.0 - 2.0 * tz)

    c000 = hash_noise_3d(ix,     iy,     iz,     seed)
    c100 = hash_noise_3d(ix + 1, iy,     iz,     seed)
    c010 = hash_noise_3d(ix,     iy + 1, iz,     seed)
    c110 = hash_noise_3d(ix + 1, iy + 1, iz,     seed)
    c001 = hash_noise_3d(ix,     iy,     iz + 1, seed)
    c101 = hash_noise_3d(ix + 1, iy,     iz + 1, seed)
    c011 = hash_noise_3d(ix,     iy + 1, iz + 1, seed)
    c111 = hash_noise_3d(ix + 1, iy + 1, iz + 1, seed)

    c00 = c000 * (1 - tx) + c100 * tx
    c10 = c010 * (1 - tx) + c110 * tx
    c01 = c001 * (1 - tx) + c101 * tx
    c11 = c011 * (1 - tx) + c111 * tx

    c0 = c00 * (1 - ty) + c10 * ty
    c1 = c01 * (1 - ty) + c11 * ty
    return c0 * (1 - tz) + c1 * tz


def evaluate_cow_coat_colors(px, py, pz, nx, ny, nz, reg_id, seed_noise):
    """
    Calcula as cores RGB [0..1] da pelagem a partir da posição 3D exata na vaca,
    reproduzindo fielmente as manchas irregulares, costelas diagonais, sujeira de lama
    e estética PS1/PS2 do model sheet.
    """
    # Ruídos orgânicos em várias frequências
    n_shape = (
        0.60 * value_noise_3d(px, py, pz, 5.2, seed=11)
        + 0.40 * value_noise_3d(px, py, pz, 11.5, seed=29)
    )
    n_grime = (
        0.50 * value_noise_3d(px, py, pz, 8.5, seed=43)
        + 0.30 * value_noise_3d(px, py, pz, 24.0, seed=67)
        + 0.20 * value_noise_3d(px, py, pz, 55.0, seed=103)
    )
    n_speckle = value_noise_3d(px, py, pz, 38.0, seed=99) * 0.6 + value_noise_3d(px, py, pz, 85.0, seed=131) * 0.4

    # Paleta fiel ao vacaModelSheet.jpg (dessaturada, encardida)
    col_light  = np.array([0.67, 0.64, 0.54])  # branco-sujo / osso
    col_mid    = np.array([0.45, 0.41, 0.33])  # sombra suja das costelas
    col_dark   = np.array([0.16, 0.13, 0.10])  # marrom-escuro/preto desbotado das manchas
    col_mud    = np.array([0.23, 0.18, 0.13])  # lama seca
    col_hoof   = np.array([0.14, 0.12, 0.09])  # casco escuro
    col_horn   = np.array([0.29, 0.25, 0.20])  # chifre desgastado
    col_muzzle = np.array([0.55, 0.44, 0.41])  # focinho rosado-acinzentado
    col_udder  = np.array([0.52, 0.45, 0.40])  # úbere pálido sujo

    n_pix = len(px)
    rgb = np.broadcast_to(col_light, (n_pix, 3)).copy()

    # ------------------------------------------------------------------
    # 1) Manchas orgânicas fiéis ao vacaModelSheet.jpg (sem círculos artificiais!)
    # ------------------------------------------------------------------
    ax = np.abs(px)
    # A) Mancha lateral do pescoço e ombro (cobre laterais do pescoço/escápula; frente do peito e topo da crina ficam claros)
    d_neck_side = (
        ((py - 0.56) / 0.24) ** 2
        + ((pz - 1.03) / 0.22) ** 2
        + np.maximum(0.0, (0.065 - ax) / 0.055) ** 2
    )
    # Extensão descendo pela escápula até o topo do braço
    d_shoulder_ext = (
        ((py - 0.43) / 0.14) ** 2
        + ((pz - 0.96) / 0.22) ** 2
        + np.maximum(0.0, (0.10 - ax) / 0.05) ** 2
    )
    # B) Mancha traseira nos quadris/flancos superiores (vista traseira: dois blocos simétricos com fenda clara no meio)
    d_rump_side = (
        ((py + 0.64) / 0.22) ** 2
        + ((pz - 1.12) / 0.19) ** 2
        + np.maximum(0.0, (0.048 - ax) / 0.04) ** 2
    )
    # C) Manchas dorsais no meio das costas e nuca (atrás dos chifres, SEM invadir a testa!)
    d_back_spot = ((py + 0.22) / 0.14) ** 2 + ((pz - 1.29) / 0.055) ** 2 + (ax / 0.10) ** 2
    d_nape_spot = ((py - 0.90) / 0.065) ** 2 + ((pz - 1.31) / 0.055) ** 2 + (ax / 0.09) ** 2

    spot_field = np.minimum(
        np.minimum(d_neck_side, d_shoulder_ext),
        np.minimum(d_rump_side, np.minimum(d_back_spot, d_nape_spot)),
    )
    spot_mask = (spot_field + (n_shape - 0.5) * 0.65) < 0.96
    # Garantir testa limpa (como na vista frontal do model sheet) e parte central do peito clara
    forehead_clear = (py > 0.95) & (pz > 1.10)
    chest_front_clear = (py > 0.48) & (ax < 0.065) & (pz < 1.16)
    spine_rump_clear = (py < -0.45) & (ax < (0.040 + (n_shape - 0.5) * 0.045)) & (pz < 1.28)
    spot_mask = spot_mask & (~forehead_clear) & (~chest_front_clear) & (~spine_rump_clear)

    rgb[spot_mask] = col_dark

    # ------------------------------------------------------------------
    # 2) Costelas diagonais pintadas + sombreamento esquelético do flanco
    # ------------------------------------------------------------------
    rib_coord = (py * 0.88 - (pz - 0.95) * 0.45)
    rib_zone = (py > -0.34) & (py < 0.28) & (pz > 0.72) & (pz < 1.24) & (ax > 0.12)
    rib_stripes = np.sin(rib_coord * 46.0) * 0.5 + 0.5
    rib_shadow = np.where(rib_zone & (~spot_mask), (rib_stripes ** 1.4) * 0.44, 0.0)
    rgb = rgb * (1.0 - rib_shadow[:, None]) + col_mid[None, :] * rib_shadow[:, None]

    # Sombra profunda sob a espinha/quadril e no flanco oco
    flank_hollow = ((py + 0.40) / 0.16) ** 2 + ((pz - 1.02) / 0.14) ** 2
    hollow_shade = np.clip(1.0 - flank_hollow, 0.0, 1.0) * 0.28 * (~spot_mask)
    rgb = rgb * (1.0 - hollow_shade[:, None]) + col_mid[None, :] * hollow_shade[:, None]

    # ------------------------------------------------------------------
    # 3) Lama seca nas patas inferiores, barriga e respingos orgânicos finos
    # ------------------------------------------------------------------
    mud_legs = np.clip((0.38 - pz) / 0.30, 0.0, 1.0) * (0.40 + 0.60 * n_grime)
    mud_belly = np.clip((0.76 - pz) / 0.14, 0.0, 1.0) * (py > -0.42) * (py < 0.55) * (0.30 + 0.70 * n_grime)
    mud_factor = np.clip(np.maximum(mud_legs, mud_belly * 0.65), 0.0, 0.85)
    rgb = rgb * (1.0 - mud_factor[:, None]) + col_mud[None, :] * mud_factor[:, None]

    # Respingos orgânicos finos (sem blocos quadrados grandes)
    splatter = np.clip((n_speckle - 0.64) / 0.25, 0.0, 1.0) * (~spot_mask) * 0.45
    rgb = rgb * (1.0 - splatter[:, None]) + col_mud[None, :] * splatter[:, None]
    grime_wash = np.clip((n_grime - 0.38) * 0.32, 0.0, 0.30)
    rgb = rgb * (1.0 - grime_wash[:, None])

    # ------------------------------------------------------------------
    # 5) Regiões específicas por tag
    # ------------------------------------------------------------------
    m_muzzle = reg_id == REG_MUZZLE
    if np.any(m_muzzle):
        muzzle_grime = np.clip((n_grime[m_muzzle] - 0.38) * 0.35, 0.0, 0.38)
        rgb[m_muzzle] = col_muzzle[None, :] * (1.0 - muzzle_grime[:, None])
        mouth_line = m_muzzle & (pz < 0.942) & (py > 1.285)
        rgb[mouth_line] *= 0.45

    m_nostril = reg_id == REG_NOSTRIL
    rgb[m_nostril] = np.array([0.10, 0.08, 0.07])

    m_hoof = reg_id == REG_HOOF
    if np.any(m_hoof):
        hoof_grad = np.clip(pz[m_hoof] / 0.09, 0.0, 1.0)
        rgb[m_hoof] = col_hoof[None, :] * (0.75 + 0.35 * hoof_grad[:, None])

    m_horn = reg_id == REG_HORN
    if np.any(m_horn):
        horn_t = np.clip((pz[m_horn] - 1.30) / 0.19, 0.0, 1.0)
        rgb[m_horn] = col_horn[None, :] * (1.0 - 0.60 * horn_t[:, None])

    m_ear = reg_id == REG_EAR
    if np.any(m_ear):
        ear_top = nz[m_ear] > -0.1
        ear_cols = np.where(ear_top[:, None], col_dark[None, :], np.array([[0.48, 0.41, 0.37]]))
        rgb[m_ear] = ear_cols

    m_tuft = reg_id == REG_TAIL_TUFT
    rgb[m_tuft] = col_dark * 0.92

    m_udder = reg_id == REG_UDDER
    rgb[m_udder] = col_udder

    # ------------------------------------------------------------------
    # 6) Granulação PS1/PS2 e quantização sutil
    # ------------------------------------------------------------------
    grain = (seed_noise - 0.5) * 0.085
    rgb = np.clip(rgb + grain[:, None], 0.03, 0.92)
    rgb = np.round(rgb * 31.0) / 31.0
    return rgb


def rasterize_coat_texture(obj, face_regions, size=512):
    mesh = obj.data
    uv_layer = mesh.uv_layers.active.data
    mesh.calc_loop_triangles()

    buf = np.zeros((size, size, 3), dtype=np.float32)
    filled = np.zeros((size, size), dtype=bool)

    rng = np.random.default_rng(1337)
    noise_grid = rng.random((size, size), dtype=np.float32)

    for tri in mesh.loop_triangles:
        poly_idx = tri.polygon_index
        reg = face_regions[poly_idx]
        norm = np.array(tri.normal, dtype=np.float32)

        uvs = np.array([uv_layer[li].uv for li in tri.loops], dtype=np.float32)
        pos = np.array([mesh.vertices[vi].co for vi in tri.vertices], dtype=np.float32)

        pts = uvs * (size - 1)
        x0, y0 = pts[0]
        x1, y1 = pts[1]
        x2, y2 = pts[2]

        min_x = max(0, int(math.floor(min(x0, x1, x2))) - 1)
        max_x = min(size - 1, int(math.ceil(max(x0, x1, x2))) + 1)
        min_y = max(0, int(math.floor(min(y0, y1, y2))) - 1)
        max_y = min(size - 1, int(math.ceil(max(y0, y1, y2))) + 1)

        if max_x < min_x or max_y < min_y:
            continue

        denom = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(denom) < 1e-8:
            continue

        xs = np.arange(min_x, max_x + 1, dtype=np.float32)
        ys = np.arange(min_y, max_y + 1, dtype=np.float32)
        gx, gy = np.meshgrid(xs, ys)

        w0 = ((y1 - y2) * (gx - x2) + (x2 - x1) * (gy - y2)) / denom
        w1 = ((y2 - y0) * (gx - x2) + (x0 - x2) * (gy - y2)) / denom
        w2 = 1.0 - w0 - w1

        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not np.any(inside):
            continue

        b0 = np.clip(w0[inside], 0.0, 1.0)
        b1 = np.clip(w1[inside], 0.0, 1.0)
        b2 = np.clip(w2[inside], 0.0, 1.0)
        bsum = b0 + b1 + b2 + 1e-8
        b0, b1, b2 = b0 / bsum, b1 / bsum, b2 / bsum

        px = b0 * pos[0, 0] + b1 * pos[1, 0] + b2 * pos[2, 0]
        py = b0 * pos[0, 1] + b1 * pos[1, 1] + b2 * pos[2, 1]
        pz = b0 * pos[0, 2] + b1 * pos[1, 2] + b2 * pos[2, 2]

        iy, ix = np.where(inside)
        gy_idx = min_y + iy
        gx_idx = min_x + ix

        reg_arr = np.full(len(px), reg, dtype=np.int32)
        nx_arr = np.full(len(px), norm[0], dtype=np.float32)
        ny_arr = np.full(len(px), norm[1], dtype=np.float32)
        nz_arr = np.full(len(px), norm[2], dtype=np.float32)

        cols = evaluate_cow_coat_colors(
            px, py, pz, nx_arr, ny_arr, nz_arr, reg_arr, noise_grid[gy_idx, gx_idx]
        )
        buf[gy_idx, gx_idx] = cols
        filled[gy_idx, gx_idx] = True

    for _ in range(6):
        unfilled = ~filled
        if not np.any(unfilled):
            break
        new_buf = buf.copy()
        new_filled = filled.copy()
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            shifted_f = np.roll(filled, shift=(dy, dx), axis=(0, 1))
            shifted_c = np.roll(buf, shift=(dy, dx), axis=(0, 1))
            take = unfilled & shifted_f & (~new_filled)
            new_buf[take] = shifted_c[take]
            new_filled[take] = True
        buf = new_buf
        filled = new_filled

    buf[~filled] = np.array([0.22, 0.19, 0.16], dtype=np.float32)

    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[:, :, :3] = buf
    img = bpy.data.images.new("tex_pelagem_vaca_dread", width=size, height=size, alpha=False)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = TEX_COAT_PATH
    img.file_format = "PNG"
    img.save()
    return img


def generate_eye_texture(size=256):
    """
    Gera tex_olho_vaca_dread.png:
    Esclera amarelada-suja e avermelhada nas bordas com pupila preta minúscula centralizada.
    """
    xs = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    ys = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    gx, gy = np.meshgrid(xs, ys)
    r = np.sqrt(gx * gx + gy * gy)
    ang = np.arctan2(gy, gx)

    rng = np.random.default_rng(777)
    grain = (rng.random((size, size), dtype=np.float32) - 0.5) * 0.08
    veins = np.sin(ang * 14.0 + r * 8.0) * 0.5 + 0.5

    sclera_col = np.array([0.74, 0.69, 0.42], dtype=np.float32)
    rim_col = np.array([0.38, 0.14, 0.11], dtype=np.float32)
    iris_ring_col = np.array([0.24, 0.19, 0.13], dtype=np.float32)
    pupil_col = np.array([0.025, 0.02, 0.02], dtype=np.float32)

    buf = np.broadcast_to(sclera_col, (size, size, 3)).copy()

    rim_blend = np.clip((r - 0.52) / 0.45, 0.0, 1.0)
    vein_boost = np.clip((r - 0.40) / 0.50, 0.0, 1.0) * veins * 0.25
    total_red = np.clip(rim_blend + vein_boost, 0.0, 0.92)
    buf = buf * (1.0 - total_red[:, :, None]) + rim_col[None, None, :] * total_red[:, :, None]

    iris_mask = r < 0.20
    buf[iris_mask] = iris_ring_col

    pupil_mask = r < 0.135
    buf[pupil_mask] = pupil_col

    buf = np.clip(buf + grain[:, :, None], 0.02, 0.92)
    buf = np.round(buf * 31.0) / 31.0

    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[:, :, :3] = buf
    img = bpy.data.images.new("tex_olho_vaca_dread", width=size, height=size, alpha=False)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = TEX_EYE_PATH
    img.file_format = "PNG"
    img.save()
    return img


# ==============================================================================
# MATERIAIS GODOT 4 (INTERPOLAÇÃO CLOSEST, FOSCO / EMISSÃO SUTIL)
# ==============================================================================
def setup_coat_material(obj, img):
    mat = bpy.data.materials.new(name="Mat_Pelagem_Vaca_Dread")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (300, 0)

    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (0, 0)
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Specular IOR Level"].default_value = 0.0

    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.location = (-320, 0)
    tex.image = img
    tex.interpolation = "Closest"

    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return mat


def setup_eye_material(obj, img):
    mat = bpy.data.materials.new(name="Mat_Olho_Vaca_Dread")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (300, 0)

    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (0, 0)
    bsdf.inputs["Roughness"].default_value = 0.25
    bsdf.inputs["Emission Strength"].default_value = 0.15

    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.location = (-320, 0)
    tex.image = img
    tex.interpolation = "Closest"

    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return mat


# ==============================================================================
# EXPORTAÇÃO E RELATÓRIO DE VERIFICAÇÃO
# ==============================================================================
def count_triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def apply_all_transforms(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def export_glb(objs, filepath):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_image_format="AUTO",
    )


def main():
    clear_scene()

    vaca_corpo, face_regions = build_vaca_corpo()

    unwrap_body_smart_uv(vaca_corpo)

    img_coat = rasterize_coat_texture(vaca_corpo, face_regions, size=COAT_TEX_SIZE)
    setup_coat_material(vaca_corpo, img_coat)

    apply_all_transforms([vaca_corpo])
    export_glb([vaca_corpo], GLB_PATH)

    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

    tris_corpo = count_triangles(vaca_corpo)

    verts_world = [v.co for v in vaca_corpo.data.vertices]
    min_x = min(v.x for v in verts_world)
    max_x = max(v.x for v in verts_world)
    min_y = min(v.y for v in verts_world)
    max_y = max(v.y for v in verts_world)
    min_z = min(v.z for v in verts_world)
    max_z = max(v.z for v in verts_world)

    print("=" * 64)
    print("VACA DREAD FIELDS - RESUMO DA GERAÇÃO (SEM OLHOS / ÁREA LISA)")
    print("=" * 64)
    print(f"Triângulos Vaca_Corpo : {tris_corpo} (meta: 450-750)")
    print(f"Dimensões Blender (m) : Largura(X)={max_x-min_x:.3f} | Comp(Y)={max_y-min_y:.3f} | AltMax(Z)={max_z-min_z:.3f}")
    print(f"Z mínimo (chão)       : {min_z:.4f} m")
    print(f"Frente Blender (+Y)   : Y={max_y:.3f} m -> No Godot 4 (Y-up) aponta para -Z")
    print(f"Textura pelagem       : {TEX_COAT_PATH}")
    print(f"GLB exportado         : {GLB_PATH}")
    print(f"BLEND salvo           : {BLEND_PATH}")
    print("=" * 64)


if __name__ == "__main__":
    main()
