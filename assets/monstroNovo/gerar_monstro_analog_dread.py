"""
Gerador Procedural 3D - Monstro Analog Horror Low-Poly (Delusio / Godot 4)
Estética retrô PS1 / PS2 / mid-2000s Psychological Horror fiel ao model sheet:
`3D_character_model_sheet_19eb5146.jpg`

Execução via CLI:
    blender -b --python gerar_monstro_analog_dread.py
Ou diretamente no Scripting workspace do Blender (4.x / 5.x).

Saídas geradas na pasta do script:
    - tex_corpo_monstro_analog.png  (256x256, granulação VHS / carvão fosco)
    - tex_rosto_monstro_analog.png  (256x256, rosto pálido alto contraste + cone)
    - monstro_analog_dread.glb      (malhas flat-shaded, UVs e materiais Godot 4)
"""

import math
import os
import bmesh
import bpy
from mathutils import Vector
import numpy as np


# ==============================================================================
# CONFIGURAÇÕES GERAIS
# ==============================================================================
OUTPUT_DIR = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()
TEX_CORPO_PATH = os.path.join(OUTPUT_DIR, "tex_corpo_monstro_analog.png")
TEX_ROSTO_PATH = os.path.join(OUTPUT_DIR, "tex_rosto_monstro_analog.png")
BLEND_OUTPUT_PATH = os.path.join(OUTPUT_DIR, "monstro_analog_dread.blend")
GLB_OUTPUT_PATH = os.path.join(OUTPUT_DIR, "monstro_analog_dread.glb")

TARGET_HEIGHT = 2.25
TEX_SIZE = 256


# ==============================================================================
# 1. GERAÇÃO PROCEDURAL DE TEXTURAS RETRÔ VHS / PS1 (256x256)
# ==============================================================================
def _save_rgba_png(filepath: str, rgba: np.ndarray) -> bpy.types.Image:
    """Salva array float32 (H, W, 4) [0..1] como PNG via bpy.data.images (sem PIL)."""
    h, w, _ = rgba.shape
    name = os.path.basename(filepath)
    if name in bpy.data.images:
        bpy.data.images.remove(bpy.data.images[name])

    img = bpy.data.images.new(name=name, width=w, height=h, alpha=True, float_buffer=False)
    # Blender armazena pixels bottom-up; np.flipud garante orientação top-down intuitiva
    flipped = np.flipud(np.clip(rgba, 0.0, 1.0)).astype(np.float32)
    img.pixels.foreach_set(flipped.ravel())
    img.filepath_raw = filepath
    img.file_format = "PNG"
    img.save()
    img.colorspace_settings.name = "sRGB"
    return img


def _smooth_value_noise(size: int, grid_res: int, rng: np.random.Generator) -> np.ndarray:
    """Gera ruído 2D contínuo com interpolação bilinear em NumPy puro (sem blocos quadrados)."""
    base = rng.normal(0.0, 1.0, size=(grid_res, grid_res)).astype(np.float32)
    coords = np.linspace(0.0, grid_res - 1.0001, size, dtype=np.float32)
    idx0 = np.floor(coords).astype(np.int32)
    idx1 = np.minimum(idx0 + 1, grid_res - 1)
    frac = coords - idx0

    fy = frac[:, None]
    fx = frac[None, :]
    v00 = base[idx0[:, None], idx0[None, :]]
    v01 = base[idx0[:, None], idx1[None, :]]
    v10 = base[idx1[:, None], idx0[None, :]]
    v11 = base[idx1[:, None], idx1[None, :]]
    return (v00 * (1.0 - fy) * (1.0 - fx) +
            v01 * (1.0 - fy) * fx +
            v10 * fy * (1.0 - fx) +
            v11 * fy * fx)


def _fbm_noise(size: int, seed: int) -> np.ndarray:
    """Ruído multi-oitava orgânico para desgaste de pedra/carvão e fita VHS."""
    rng = np.random.default_rng(seed)
    n = (0.50 * _smooth_value_noise(size, 10, rng) +
         0.30 * _smooth_value_noise(size, 24, rng) +
         0.20 * _smooth_value_noise(size, 56, rng))
    return n


def _apply_vhs_ps1_post(luma: np.ndarray, seed: int, dither_strength: float = 0.030,
                        scanline_strength: float = 0.030, posterize_levels: int = 36) -> np.ndarray:
    """Aplica granulação VHS, scanlines sutis, jitter horizontal e quantização PS1."""
    rng = np.random.default_rng(seed)
    h, w = luma.shape
    out = luma.copy()

    # Jitter horizontal por linha (fita VHS desgastada)
    row_shift = rng.normal(0.0, 0.012, size=(h, 1))
    out += row_shift

    # Scanlines sutis
    y_idx = np.arange(h)[:, None]
    out += np.where((y_idx % 2) == 0, -scanline_strength * 0.5, scanline_strength * 0.5)

    # Granulação de película / fita VHS (pixel a pixel, sem blocos grandes artificiais)
    out += rng.normal(0.0, dither_strength, size=(h, w))

    # Dithering ordenado Bayer 2x2 antes da quantização retrô
    bayer2 = np.array([[-0.5, 0.5], [0.25, -0.25]], dtype=np.float32) / posterize_levels
    bayer_tiled = np.tile(bayer2, (h // 2, w // 2))
    out = np.clip(out + bayer_tiled, 0.0, 1.0)
    out = np.round(out * posterize_levels) / posterize_levels
    return np.clip(out, 0.0, 1.0)


def generate_body_texture(filepath: str, size: int = TEX_SIZE) -> bpy.types.Image:
    """Gera tex_corpo_monstro_analog.png: carvão escuro fosco desgastado com granulação VHS."""
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size

    fbm = _fbm_noise(size, seed=1999)
    striation = 0.015 * np.sin(x * 38.0 + fbm * 2.5)
    luma = 0.075 + 0.032 * fbm + striation
    luma = np.clip(luma, 0.012, 0.175)
    luma = _apply_vhs_ps1_post(luma, seed=404, dither_strength=0.022,
                               scanline_strength=0.018, posterize_levels=40)

    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[..., 0] = np.clip(luma * 0.96, 0.0, 1.0)
    rgba[..., 1] = np.clip(luma * 1.00, 0.0, 1.0)
    rgba[..., 2] = np.clip(luma * 0.97, 0.0, 1.0)
    return _save_rgba_png(filepath, rgba)


def _ellipse_mask(x: np.ndarray, y: np.ndarray, cx: float, cy: float,
                  rx: float, ry: float, power: float = 2.0) -> np.ndarray:
    d = (((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2) ** (power * 0.5)
    return np.clip(1.0 - d, 0.0, 1.0)


def generate_face_texture(filepath: str, size: int = TEX_SIZE) -> bpy.types.Image:
    """
    Gera tex_rosto_monstro_analog.png:
    - Região esquerda (u in [0.0, 0.65]): Projeção frontal exata do rosto pálido + cone cinza desgastado.
    - Região direita (u in [0.65, 1.0]): Laterais/nuca/traseira do cone (escuro embaixo, cinza no cone).
    """
    y_grid, x_grid = np.mgrid[0:size, 0:size].astype(np.float32) / size  # y=0 topo, y=1 base
    fbm_cone = _fbm_noise(size, seed=2004)
    fbm_fine = _fbm_noise(size, seed=2008)

    # 1. Cone cinza-pedra desgastado com veios verticais suaves (fiel a crop_front_head.png)
    vert_streaks = 0.035 * np.sin(x_grid * 62.0 + fbm_cone * 3.0)
    cone_tex = np.clip(0.36 + 0.065 * fbm_cone + 0.025 * fbm_fine + vert_streaks, 0.16, 0.56)

    u_face_center = 0.325
    dx_cone = np.abs(x_grid - u_face_center) / 0.29
    # Escurecimento natural nas bordas laterais do rosto/cone
    cone_tex *= np.clip(1.06 - 0.62 * (dx_cone ** 1.8), 0.25, 1.05)

    # 2. Máscara da região frontal do rosto (testa até queixo)
    # Em v = (z - 1.74)/(2.25 - 1.74): z=1.948 (testa) -> v=0.408 -> y_grid=0.592
    face_mask = _ellipse_mask(x_grid, y_grid, u_face_center, 0.785, 0.215, 0.195, power=2.4)
    pale_skin = 0.68 + 0.035 * fbm_cone

    # Sombra envolvente nas bordas da mandíbula e têmporas (dá profundidade como na foto)
    jaw_shade = _ellipse_mask(x_grid, y_grid, u_face_center, 0.785, 0.155, 0.175, power=1.8)
    pale_skin = pale_skin * (0.32 + 0.68 * jaw_shade)

    luma = cone_tex * (1.0 - face_mask) + pale_skin * face_mask

    # 3. Traços faciais de alto contraste (olhos vazios fundos, nariz, maçãs, boca triste)
    eye_L = _ellipse_mask(x_grid, y_grid, u_face_center - 0.080, 0.742, 0.044, 0.032, power=2.2)
    eye_R = _ellipse_mask(x_grid, y_grid, u_face_center + 0.080, 0.742, 0.044, 0.032, power=2.2)
    socket_L = _ellipse_mask(x_grid, y_grid, u_face_center - 0.080, 0.750, 0.072, 0.056, power=2.0)
    socket_R = _ellipse_mask(x_grid, y_grid, u_face_center + 0.080, 0.750, 0.072, 0.056, power=2.0)

    luma *= (1.0 - 0.50 * np.maximum(socket_L, socket_R))
    luma *= (1.0 - 0.98 * np.maximum(eye_L, eye_R))

    # Ponte nasal clara + sombra nas narinas
    nose_bridge = _ellipse_mask(x_grid, y_grid, u_face_center, 0.785, 0.022, 0.052)
    nostril_shadow = _ellipse_mask(x_grid, y_grid, u_face_center, 0.834, 0.036, 0.015)
    luma = np.clip(luma + 0.16 * nose_bridge - 0.48 * nostril_shadow, 0.0, 0.92)

    # Bochechas encovadas e sulcos nasolabiais
    cheek_L = _ellipse_mask(x_grid, y_grid, u_face_center - 0.092, 0.855, 0.048, 0.058)
    cheek_R = _ellipse_mask(x_grid, y_grid, u_face_center + 0.092, 0.855, 0.048, 0.058)
    luma -= 0.20 * np.maximum(cheek_L, cheek_R)

    # Boca entreaberta escura + lábio inferior e queixo pálidos
    mouth_slit = _ellipse_mask(x_grid, y_grid, u_face_center, 0.896, 0.056, 0.015, power=2.4)
    lower_lip = _ellipse_mask(x_grid, y_grid, u_face_center, 0.920, 0.044, 0.013)
    chin_highlight = _ellipse_mask(x_grid, y_grid, u_face_center, 0.950, 0.042, 0.018)
    luma *= (1.0 - 0.95 * mouth_slit)
    luma = np.clip(luma + 0.12 * lower_lip + 0.08 * chin_highlight, 0.0, 0.92)

    # 4. Região direita (u >= 0.65): nuca escura + traseira do cone cinza
    back_mask = np.clip((x_grid - 0.635) / 0.035, 0.0, 1.0)
    back_cone = np.clip(0.30 + 0.05 * fbm_cone + vert_streaks * 0.7, 0.14, 0.44)
    occiput_dark = np.clip((y_grid - 0.58) / 0.16, 0.0, 1.0)
    back_luma = back_cone * (1.0 - 0.80 * occiput_dark)
    luma = luma * (1.0 - back_mask) + back_luma * back_mask

    luma = _apply_vhs_ps1_post(luma, seed=777, dither_strength=0.025,
                               scanline_strength=0.024, posterize_levels=40)

    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[..., 0] = np.clip(luma * 0.99, 0.0, 1.0)
    rgba[..., 1] = np.clip(luma * 0.99, 0.0, 1.0)
    rgba[..., 2] = np.clip(luma * 0.97, 0.0, 1.0)
    return _save_rgba_png(filepath, rgba)


# ==============================================================================
# 2. UTILITÁRIOS DE MODELAGEM LOW-POLY (BMESH)
# ==============================================================================
def _add_loop(bm: bmesh.types.BMesh, pts: list[tuple[float, float, float]]) -> list[bmesh.types.BMVert]:
    return [bm.verts.new(p) for p in pts]


def _bridge_loops(bm: bmesh.types.BMesh, loop_a: list[bmesh.types.BMVert],
                  loop_b: list[bmesh.types.BMVert], flip: bool = False) -> None:
    """Conecta dois anéis com mesmo número de vértices criando faces quad limpas."""
    n = len(loop_a)
    for i in range(n):
        j = (i + 1) % n
        verts = [loop_a[i], loop_a[j], loop_b[j], loop_b[i]]
        if flip:
            verts.reverse()
        bm.faces.new(verts)


def _cap_loop(bm: bmesh.types.BMesh, loop: list[bmesh.types.BMVert], flip: bool = False) -> None:
    verts = list(reversed(loop)) if flip else list(loop)
    bm.faces.new(verts)


def _ellipse_ring_pts(center: tuple[float, float, float], rx: float, ry: float,
                      n: int, tilt_x: float = 0.0, phase: float = 0.0) -> list[tuple[float, float, float]]:
    """Gera anel elíptico de N vértices no plano XY com possível inclinação em X."""
    cx, cy, cz = center
    pts = []
    ct, st = math.cos(tilt_x), math.sin(tilt_x)
    for i in range(n):
        ang = phase + (2.0 * math.pi * i) / n
        lx = rx * math.sin(ang)
        ly = -ry * math.cos(ang)
        pts.append((cx + lx, cy + ly * ct, cz + ly * st))
    return pts


def _diamond_ring_pts(center: tuple[float, float, float], rx: float, ry_front: float,
                      ry_back: float, z_front_off: float = 0.0) -> list[tuple[float, float, float]]:
    """Anel losangular de 4 vértices (frente, +X, trás, -X) ideal para membros PS1."""
    cx, cy, cz = center
    return [
        (cx, cy - ry_front, cz + z_front_off),
        (cx + rx, cy, cz),
        (cx, cy + ry_back, cz),
        (cx - rx, cy, cz),
    ]


def _finalize_mesh_object(name: str, bm: bmesh.types.BMesh,
                          collection: bpy.types.Collection) -> bpy.types.Object:
    """Converte BMesh em objeto Blender com Flat Shading e normais consistentes."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = False

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    return obj


# ==============================================================================
# 3. CONSTRUÇÃO DAS SUBMALHAS FIEL AO MODEL SHEET
# ==============================================================================
def build_body_object(collection: bpy.types.Collection) -> bpy.types.Object:
    """
    Constrói `Monstro_Corpo` sem folgas entre articulações:
    - Tronco com clavículas/deltóides curvos, corcunda sutil, cintura fina e cristas ilíacas pontudas.
    - Pescoço com 5 anéis sanfonados entrando na base da mandíbula.
    - Pernas encaixadas suavemente na pélvis, joelhos em losango e pés compridos em Z=0.
    - Braços longos encaixados nos ombros com mãos largas e 4 garras articuladas.
    """
    bm = bmesh.new()

    # --- A. TRONCO (8 vértices por anel) ---
    torso_specs = [
        # (z, w_side, w_diag, y_front, y_fdiag, y_side, y_bdiag, y_back)
        # Virilha / base pélvica (largura justa para encaixar as coxas sem degrau)
        (1.015, 0.112, 0.072, -0.044, -0.032, 0.015, 0.052, 0.062),
        # Cristas ilíacas pontudas (asas do quadril em z=1.135)
        (1.135, 0.134, 0.074, -0.052, -0.038, 0.012, 0.056, 0.068),
        # Cintura estreita côncava na frente (z=1.280)
        (1.280, 0.065, 0.048, -0.035, -0.026, 0.018, 0.058, 0.074),
        # Caixa torácica inferior (z=1.415)
        (1.415, 0.112, 0.082, -0.082, -0.064, 0.008, 0.068, 0.086),
        # Peitoral médio / axila (z=1.515)
        (1.515, 0.178, 0.128, -0.118, -0.096, 0.005, 0.074, 0.096),
        # Ombros largos + deltóide + corcunda dorsal (z=1.585)
        (1.585, 0.230, 0.150, -0.102, -0.092, 0.014, 0.076, 0.098),
        # Topo clavicular / base do pescoço (z=1.645)
        (1.645, 0.062, 0.046, -0.092, -0.080, -0.040, -0.002, 0.016),
    ]

    torso_loops = []
    for z, w_s, w_d, yf, yfd, ys, ybd, yb in torso_specs:
        pts = [
            (0.0, yf, z),
            (w_d, yfd, z),
            (w_s, ys, z),
            (w_d, ybd, z),
            (0.0, yb, z),
            (-w_d, ybd, z),
            (-w_s, ys, z),
            (-w_d, yfd, z),
        ]
        torso_loops.append(_add_loop(bm, pts))

    _cap_loop(bm, torso_loops[0], flip=True)
    for k in range(len(torso_loops) - 1):
        _bridge_loops(bm, torso_loops[k], torso_loops[k + 1])
    _cap_loop(bm, torso_loops[-1])

    # --- B. PESCOÇO SANFONADO (5 anéis salientes, topo encaixado dentro do crânio) ---
    neck_start = Vector((0.0, -0.042, 1.635))
    neck_end = Vector((0.0, -0.142, 1.790))  # entra suavemente sob a mandíbula/occipital
    neck_steps = 9
    neck_loops = []
    for i in range(neck_steps):
        t = i / (neck_steps - 1)
        pos = neck_start.lerp(neck_end, t)
        is_ridge = (i % 2 == 0)
        rx = 0.061 if is_ridge else 0.041
        ry = 0.058 if is_ridge else 0.039
        pts = _ellipse_ring_pts((pos.x, pos.y, pos.z), rx, ry, n=6, tilt_x=0.55)
        neck_loops.append(_add_loop(bm, pts))

    _cap_loop(bm, neck_loops[0], flip=True)
    for k in range(len(neck_loops) - 1):
        _bridge_loops(bm, neck_loops[k], neck_loops[k + 1])
    _cap_loop(bm, neck_loops[-1])

    # --- C. PERNAS E PÉS SIMÉTRICOS (lado = -1 direita, +1 esquerda) ---
    for side in (-1.0, 1.0):
        leg_rings = [
            # Topo da coxa encaixado dentro da pélvis (sem degrau lateral)
            _diamond_ring_pts((side * 0.070, 0.015, 1.080), 0.034, 0.042, 0.046),
            # Coxa superior / saída da virilha
            _diamond_ring_pts((side * 0.105, 0.002, 0.960), 0.038, 0.046, 0.048),
            # Coxa média
            _diamond_ring_pts((side * 0.136, -0.028, 0.820), 0.036, 0.042, 0.044),
            # Joelho em losango pronunciado (patela saliente)
            _diamond_ring_pts((side * 0.145, -0.088, 0.668), 0.035, 0.090, 0.046, z_front_off=-0.008),
            # Canela média
            _diamond_ring_pts((side * 0.148, -0.038, 0.370), 0.027, 0.036, 0.032),
            # Tornozelo
            _diamond_ring_pts((side * 0.148, 0.000, 0.082), 0.024, 0.030, 0.028),
        ]
        leg_loops = [_add_loop(bm, pts) for pts in leg_rings]
        _cap_loop(bm, leg_loops[0], flip=True)
        for k in range(len(leg_loops) - 1):
            _bridge_loops(bm, leg_loops[k], leg_loops[k + 1])

        ankle_loop = leg_loops[-1]
        heel_top = _add_loop(bm, [
            (side * 0.148, -0.042, 0.052),
            (side * 0.148 + 0.028, 0.005, 0.046),
            (side * 0.148, 0.048, 0.042),
            (side * 0.148 - 0.028, 0.005, 0.046),
        ])
        _bridge_loops(bm, ankle_loop, heel_top)

        sole_mid = _add_loop(bm, [
            (side * 0.148, -0.145, 0.024),
            (side * 0.148 + 0.032, -0.055, 0.000),
            (side * 0.148, 0.046, 0.000),
            (side * 0.148 - 0.032, -0.055, 0.000),
        ])
        _bridge_loops(bm, heel_top, sole_mid)

        toe_tip = _add_loop(bm, [
            (side * 0.148, -0.260, 0.010),
            (side * 0.148 + 0.016, -0.245, 0.000),
            (side * 0.148, -0.220, 0.000),
            (side * 0.148 - 0.016, -0.245, 0.000),
        ])
        _bridge_loops(bm, sole_mid, toe_tip)
        _cap_loop(bm, toe_tip)

    # --- D. BRAÇOS LONGOS E MÃOS COM GARRAS (encaixados no deltóide) ---
    for side in (-1.0, 1.0):
        arm_rings = [
            # Encaixe interno no ombro (sem folga nem degrau)
            _diamond_ring_pts((side * 0.175, 0.014, 1.568), 0.038, 0.046, 0.048),
            # Deltóide externo contínuo
            _diamond_ring_pts((side * 0.242, 0.015, 1.535), 0.036, 0.040, 0.042),
            # Braço superior
            _diamond_ring_pts((side * 0.316, 0.032, 1.300), 0.026, 0.028, 0.030),
            # Cotovelo
            _diamond_ring_pts((side * 0.382, 0.056, 1.070), 0.025, 0.027, 0.036),
            # Antebraço médio
            _diamond_ring_pts((side * 0.415, 0.006, 0.800), 0.021, 0.024, 0.024),
            # Pulso
            _diamond_ring_pts((side * 0.440, -0.040, 0.545), 0.018, 0.024, 0.022),
        ]
        arm_loops = [_add_loop(bm, pts) for pts in arm_rings]
        _cap_loop(bm, arm_loops[0], flip=True)
        for k in range(len(arm_loops) - 1):
            _bridge_loops(bm, arm_loops[k], arm_loops[k + 1])

        # Palma angular achatada e alongada
        wrist_loop = arm_loops[-1]
        palm_mid = _add_loop(bm, [
            (side * 0.434, -0.092, 0.468),
            (side * 0.434 + 0.016, -0.036, 0.468),
            (side * 0.434, 0.010, 0.472),
            (side * 0.434 - 0.016, -0.036, 0.468),
        ])
        _bridge_loops(bm, wrist_loop, palm_mid)

        palm_knuckle = _add_loop(bm, [
            (side * 0.418, -0.074, 0.412),
            (side * 0.418 + 0.013, -0.028, 0.412),
            (side * 0.418, 0.016, 0.418),
            (side * 0.418 - 0.013, -0.028, 0.412),
        ])
        _bridge_loops(bm, palm_mid, palm_knuckle)
        _cap_loop(bm, palm_knuckle)

        def _add_claw_finger(base: Vector, mid: Vector, tip: Vector, r_base: float, r_mid: float) -> None:
            b_loop = _add_loop(bm, _ellipse_ring_pts((base.x, base.y, base.z), r_base, r_base, n=3))
            m_loop = _add_loop(bm, _ellipse_ring_pts((mid.x, mid.y, mid.z), r_mid, r_mid, n=3))
            v_tip = bm.verts.new(tip)
            _cap_loop(bm, b_loop, flip=True)
            _bridge_loops(bm, b_loop, m_loop)
            for idx in range(3):
                bm.faces.new([m_loop[idx], m_loop[(idx + 1) % 3], v_tip])

        # Polegar longo apontando para dentro (como em crop_front_hand.png)
        _add_claw_finger(
            Vector((side * 0.422, -0.080, 0.460)),
            Vector((side * 0.372, -0.102, 0.398)),
            Vector((side * 0.348, -0.112, 0.338)),
            0.011, 0.007,
        )

        # 3 dedos longos em garra levemente separados em Y para leitura na vista frontal e lateral
        finger_specs = [
            (-0.062, 0.354, 0.298, 0.056),
            (-0.028, 0.344, 0.278, 0.068),
            (0.006, 0.356, 0.304, 0.052),
        ]
        for y_off, z_mid, z_tip, x_in in finger_specs:
            _add_claw_finger(
                Vector((side * 0.416, y_off, 0.415)),
                Vector((side * (0.416 - x_in * 0.45), y_off - 0.010, z_mid)),
                Vector((side * (0.416 - x_in), y_off - 0.016, z_tip)),
                0.010, 0.006,
            )

    return _finalize_mesh_object("Monstro_Corpo", bm, collection)


def build_head_object(collection: bpy.types.Collection) -> bpy.types.Object:
    """
    Constrói `Monstro_Cabeca_Rosto`:
    - Rosto em relevo poligonal nítido (queixo, boca recuada, nariz saliente, órbitas fundas).
    - Transição suave para cone reto e pontiagudo até Z = 2.250m (fiel a crop_front_head.png).
    """
    bm = bmesh.new()

    def _face_ring(pts_half: list[tuple[float, float, float]]) -> list[bmesh.types.BMVert]:
        full = list(pts_half)
        for x, y, z in reversed(pts_half[1:-1]):
            full.append((-x, y, z))
        return _add_loop(bm, full)

    l_jaw = _face_ring([
        (0.000, -0.220, 1.746),
        (0.024, -0.212, 1.750),
        (0.044, -0.194, 1.760),
        (0.056, -0.162, 1.772),
        (0.050, -0.125, 1.782),
        (0.026, -0.098, 1.788),
        (0.000, -0.090, 1.790),
    ])

    l_lip_low = _face_ring([
        (0.000, -0.228, 1.774),
        (0.022, -0.222, 1.775),
        (0.048, -0.202, 1.778),
        (0.064, -0.162, 1.790),
        (0.056, -0.118, 1.800),
        (0.030, -0.090, 1.805),
        (0.000, -0.082, 1.806),
    ])

    l_mouth_in = _face_ring([
        (0.000, -0.214, 1.784),
        (0.020, -0.214, 1.784),
        (0.051, -0.202, 1.788),
        (0.068, -0.162, 1.804),
        (0.060, -0.114, 1.815),
        (0.032, -0.086, 1.820),
        (0.000, -0.078, 1.822),
    ])

    l_lip_up = _face_ring([
        (0.000, -0.233, 1.796),
        (0.022, -0.226, 1.797),
        (0.054, -0.203, 1.804),
        (0.072, -0.162, 1.820),
        (0.062, -0.110, 1.832),
        (0.034, -0.082, 1.838),
        (0.000, -0.074, 1.840),
    ])

    l_nose = _face_ring([
        (0.000, -0.252, 1.825),
        (0.018, -0.226, 1.826),
        (0.058, -0.206, 1.834),
        (0.075, -0.162, 1.842),
        (0.064, -0.108, 1.852),
        (0.036, -0.080, 1.858),
        (0.000, -0.072, 1.860),
    ])

    l_eyes = _face_ring([
        (0.000, -0.237, 1.868),
        (0.028, -0.200, 1.868),
        (0.056, -0.210, 1.868),
        (0.073, -0.162, 1.872),
        (0.064, -0.106, 1.878),
        (0.036, -0.082, 1.882),
        (0.000, -0.076, 1.884),
    ])

    l_brow = _face_ring([
        (0.000, -0.236, 1.896),
        (0.028, -0.228, 1.896),
        (0.054, -0.208, 1.898),
        (0.068, -0.160, 1.902),
        (0.060, -0.108, 1.906),
        (0.034, -0.084, 1.908),
        (0.000, -0.078, 1.910),
    ])

    # Base reta do cone na testa (cone reto até o ápice, sem abaulamento excessivo)
    l_forehead = _face_ring([
        (0.000, -0.214, 1.950),
        (0.026, -0.206, 1.950),
        (0.048, -0.186, 1.950),
        (0.058, -0.150, 1.950),
        (0.050, -0.114, 1.950),
        (0.028, -0.094, 1.950),
        (0.000, -0.088, 1.950),
    ])

    # Anel intermediário exatamente linear entre l_forehead (z=1.950) e apex (0, -0.145, 2.250)
    v_apex_co = Vector((0.0, -0.145, TARGET_HEIGHT))
    forehead_half = [
        (0.000, -0.214, 1.950),
        (0.026, -0.206, 1.950),
        (0.048, -0.186, 1.950),
        (0.058, -0.150, 1.950),
        (0.050, -0.114, 1.950),
        (0.028, -0.094, 1.950),
        (0.000, -0.088, 1.950),
    ]
    cone_mid_half = [
        tuple(Vector(p).lerp(v_apex_co, 0.5)) for p in forehead_half
    ]
    l_cone_mid = _face_ring(cone_mid_half)

    v_apex = bm.verts.new(v_apex_co)

    head_loops = [l_jaw, l_lip_low, l_mouth_in, l_lip_up, l_nose, l_eyes, l_brow, l_forehead, l_cone_mid]
    _cap_loop(bm, head_loops[0], flip=True)
    for k in range(len(head_loops) - 1):
        _bridge_loops(bm, head_loops[k], head_loops[k + 1])

    n_top = len(l_cone_mid)
    for i in range(n_top):
        bm.faces.new([l_cone_mid[i], l_cone_mid[(i + 1) % n_top], v_apex])

    return _finalize_mesh_object("Monstro_Cabeca_Rosto", bm, collection)


def build_bright_details_object(collection: bpy.types.Collection) -> bpy.types.Object:
    """
    Constrói `Monstro_Detalhes_Claros`:
    - Micro-pupilas discretas bem recuadas nas órbitas escuras (brilham sutilmente no breu).
    - Dentes pálidos recuados dentro da fenda da boca entreaberta.
    """
    bm = bmesh.new()

    # 1. Micro-pontos oculares recuados dentro das órbitas (-0.201 em Y)
    for side in (-1.0, 1.0):
        cx, cy, cz = side * 0.028, -0.201, 1.868
        r = 0.0030
        v_front = bm.verts.new((cx, cy - r * 0.8, cz))
        ring = _add_loop(bm, [
            (cx, cy, cz + r),
            (cx + r, cy, cz),
            (cx, cy, cz - r),
            (cx - r, cy, cz),
        ])
        v_back = bm.verts.new((cx, cy + r * 0.6, cz))
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new([ring[i], ring[j], v_front])
            bm.faces.new([ring[j], ring[i], v_back])

    # 2. Dentes pequenos recuados na boca
    tooth_xs = [-0.013, -0.004, 0.004, 0.013]
    for tx in tooth_xs:
        w = 0.0035
        y_t = -0.214
        v1 = bm.verts.new((tx - w, y_t, 1.790))
        v2 = bm.verts.new((tx + w, y_t, 1.790))
        v3 = bm.verts.new((tx, y_t - 0.0015, 1.786))
        v4 = bm.verts.new((tx, y_t + 0.003, 1.790))
        bm.faces.new([v1, v2, v3])
        bm.faces.new([v2, v4, v3])
        bm.faces.new([v4, v1, v3])

        v5 = bm.verts.new((tx - w, y_t, 1.778))
        v6 = bm.verts.new((tx + w, y_t, 1.778))
        v7 = bm.verts.new((tx, y_t - 0.0015, 1.781))
        v8 = bm.verts.new((tx, y_t + 0.003, 1.778))
        bm.faces.new([v6, v5, v7])
        bm.faces.new([v5, v8, v7])
        bm.faces.new([v8, v6, v7])

    return _finalize_mesh_object("Monstro_Detalhes_Claros", bm, collection)


# ==============================================================================
# 4. UV MAPPING & MATERIAIS GODOT 4
# ==============================================================================
def apply_body_smart_uv(obj: bpy.types.Object) -> None:
    """Aplica Smart UV Project limpo no corpo."""
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)


def apply_head_frontal_projection_uv(obj: bpy.types.Object) -> None:
    """
    Projeção ortográfica frontal ('Project from View' frontal) contínua em toda a metade frontal
    do crânio/cone (center_y < -0.145) para evitar costuras nas bochechas, e metade traseira
    mapeada na faixa direita da textura (nuca escura + cone traseiro).
    """
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    uv_layer = bm.loops.layers.uv.verify()

    x_half_span = 0.085
    z_min, z_max = 1.740, 2.250
    u_center_front = 0.325
    u_half_front = 0.275

    for face in bm.faces:
        center = face.calc_center_median()
        is_front_half = center.y < -0.145
        for loop in face.loops:
            co = loop.vert.co
            v = (co.z - z_min) / (z_max - z_min)
            v = max(0.01, min(0.99, v))
            if is_front_half:
                u = u_center_front + (co.x / x_half_span) * u_half_front
                u = max(0.02, min(0.62, u))
            else:
                u = 0.83 + (co.x / x_half_span) * 0.13
                u = max(0.68, min(0.98, u))
            loop[uv_layer].uv = (u, v)

    bm.to_mesh(mesh)
    bm.free()


def apply_simple_box_uv(obj: bpy.types.Object) -> None:
    """Aplica UV uniforme simples para Monstro_Detalhes_Claros."""
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        for loop in face.loops:
            loop[uv_layer].uv = (0.5, 0.5)
    bm.to_mesh(mesh)
    bm.free()


def create_retro_material(name: str, image: bpy.types.Image | None = None,
                          base_color: tuple[float, float, float, float] = (1.0, 1.0, 1.0, 1.0),
                          roughness: float = 1.0, specular_ior_level: float = 0.0,
                          emission_strength: float = 0.0,
                          emission_color: tuple[float, float, float, float] = (0.85, 0.87, 0.84, 1.0)
                          ) -> bpy.types.Material:
    """Cria Principled BSDF compatível com Godot 4 glTF e interpolação Closest (Nearest)."""
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links

    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular_ior_level
    elif "Specular" in bsdf.inputs:
        bsdf.inputs["Specular"].default_value = specular_ior_level

    if "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = emission_color
    if "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    if image is not None:
        tex_node = nodes.new("ShaderNodeTexImage")
        tex_node.image = image
        tex_node.interpolation = "Closest"
        tex_node.location = (-320, 250)
        links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
        if emission_strength > 0.0 and "Emission Color" in bsdf.inputs:
            links.new(tex_node.outputs["Color"], bsdf.inputs["Emission Color"])
    else:
        bsdf.inputs["Base Color"].default_value = base_color

    return mat


# ==============================================================================
# 5. PIPELINE PRINCIPAL
# ==============================================================================
def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def count_triangles(obj: bpy.types.Object) -> int:
    return sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)


def main() -> None:
    clear_scene()

    img_corpo = generate_body_texture(TEX_CORPO_PATH, TEX_SIZE)
    img_rosto = generate_face_texture(TEX_ROSTO_PATH, TEX_SIZE)

    collection = bpy.context.scene.collection
    root = bpy.data.objects.new("Monstro_Analog_Dread", None)
    root.empty_display_type = "PLAIN_AXES"
    root.empty_display_size = 0.25
    root.location = (0.0, 0.0, 0.0)
    collection.objects.link(root)

    obj_corpo = build_body_object(collection)
    obj_cabeca = build_head_object(collection)
    obj_detalhes = build_bright_details_object(collection)

    all_meshes = [obj_corpo, obj_cabeca, obj_detalhes]
    for obj in all_meshes:
        obj.parent = root

    apply_body_smart_uv(obj_corpo)
    apply_head_frontal_projection_uv(obj_cabeca)
    apply_simple_box_uv(obj_detalhes)

    mat_corpo = create_retro_material(
        name="Monstro_Corpo",
        image=img_corpo,
        roughness=1.0,
        specular_ior_level=0.0,
        emission_strength=0.0,
    )
    mat_cabeca = create_retro_material(
        name="Monstro_Cabeca_Rosto",
        image=img_rosto,
        roughness=0.92,
        specular_ior_level=0.04,
        emission_strength=0.0,
    )
    mat_detalhes = create_retro_material(
        name="Monstro_Detalhes_Claros",
        image=None,
        base_color=(0.76, 0.78, 0.74, 1.0),
        roughness=0.70,
        specular_ior_level=0.0,
        emission_strength=0.25,
        emission_color=(0.82, 0.85, 0.78, 1.0),
    )

    obj_corpo.data.materials.append(mat_corpo)
    obj_cabeca.data.materials.append(mat_cabeca)
    obj_detalhes.data.materials.append(mat_detalhes)

    # Normaliza exatamente Z_min = 0.000m e Z_max = 2.250m com Scale = (1, 1, 1)
    bpy.context.view_layer.update()
    min_z = min((obj.matrix_world @ Vector(corner)).z
                for obj in all_meshes for corner in obj.bound_box)
    max_z = max((obj.matrix_world @ Vector(corner)).z
                for obj in all_meshes for corner in obj.bound_box)

    current_h = max_z - min_z
    scale_fix = TARGET_HEIGHT / current_h
    for obj in all_meshes:
        for v in obj.data.vertices:
            v.co.z = (v.co.z - min_z) * scale_fix
            v.co.x *= scale_fix
            v.co.y *= scale_fix
        obj.data.update()
        obj.scale = (1.0, 1.0, 1.0)
        obj.location = (0.0, 0.0, 0.0)

    bpy.context.view_layer.update()
    final_min_z = min((obj.matrix_world @ Vector(c)).z for obj in all_meshes for c in obj.bound_box)
    final_max_z = max((obj.matrix_world @ Vector(c)).z for obj in all_meshes for c in obj.bound_box)
    total_tris = sum(count_triangles(o) for o in all_meshes)

    print("=== RELATÓRIO DE GERAÇÃO - MONSTRO ANALOG DREAD ===")
    for o in all_meshes:
        print(f"  Submalha '{o.name}': {count_triangles(o)} triângulos | {len(o.data.vertices)} vértices")
    print(f"  TOTAL DE TRIÂNGULOS : {total_tris} (meta: 450-850)")
    print(f"  ALTURA FINAL (Z)    : {final_max_z - final_min_z:.4f} m (min_z={final_min_z:.4f}, max_z={final_max_z:.4f})")
    print(f"  TEXTURAS GERADAS    : {TEX_CORPO_PATH}, {TEX_ROSTO_PATH}")

    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    for o in all_meshes:
        o.select_set(True)

    bpy.ops.export_scene.gltf(
        filepath=GLB_OUTPUT_PATH,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_normals=True,
        export_texcoords=True,
    )
    print(f"  EXPORTADO GLB       : {GLB_OUTPUT_PATH}")

    # 8. Empacotar texturas e salvar arquivo .blend pronto para abrir/riggar no Blender
    for img in (img_corpo, img_rosto):
        if img is not None:
            img.pack()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUTPUT_PATH)
    print(f"  SALVO .BLEND        : {BLEND_OUTPUT_PATH}")


if __name__ == "__main__":
    main()
