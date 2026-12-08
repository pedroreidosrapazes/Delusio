"""
Adiciona esqueleto (Armature), skinning por componente e pacote de 8 animacoes
de Terror Psicologico / Analog Horror ao monstro do projeto "Delusio" (Godot 4.x).

Execucao headless via Blender:
    blender --background --python gerar_animacoes_monstro.py

Reutiliza gerar_monstro_estrela_dread.py para construir a malha base e texturas,
rigga os 3 objetos em Monstro_Rig, gera 8 NLA tracks / Actions e atualiza:
    - monstro_estrela_dread.blend
    - monstro_estrela_dread.glb
"""

import math
import os
import sys
import bmesh
import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import gerar_monstro_estrela_dread as base_gen


def _add_bone(
    eb: bpy.types.ArmatureEditBones,
    name: str,
    head: tuple[float, float, float],
    tail: tuple[float, float, float],
    parent: bpy.types.EditBone | None = None,
    connected: bool = False,
    roll_target: tuple[float, float, float] = (0.0, -1.0, 0.0),
) -> bpy.types.EditBone:
    """Cria um osso com orientacao consistente (+Z local apontando para -Y frente)."""
    bone = eb.new(name)
    bone.head = Vector(head)
    bone.tail = Vector(tail)
    if parent is not None:
        bone.parent = parent
        bone.use_connect = connected
    bone.align_roll(Vector(roll_target))
    return bone


def create_monster_rig() -> bpy.types.Object:
    """Cria a Armature Monstro_Rig alinhada exatamente as articulacoes do modelo."""
    arm_data = bpy.data.armatures.new("Monstro_Rig_Data")
    arm_data.display_type = "STICK"
    arm_obj = bpy.data.objects.new("Monstro_Rig", arm_data)
    arm_obj.location = (0.0, 0.0, 0.0)
    arm_obj.rotation_euler = (0.0, 0.0, 0.0)
    arm_obj.scale = (1.0, 1.0, 1.0)
    bpy.context.collection.objects.link(arm_obj)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones

    # Raiz no chao (0,0,0) e coluna
    b_root = _add_bone(eb, "root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.25))
    b_pelvis = _add_bone(eb, "pelvis", (0.0, 0.025, 1.02), (0.0, 0.036, 1.18), b_root)
    b_spine_lo = _add_bone(eb, "spine_lower", (0.0, 0.036, 1.18), (0.0, 0.062, 1.41), b_pelvis, True)
    b_spine_up = _add_bone(eb, "spine_upper", (0.0, 0.062, 1.41), (0.0, 0.020, 1.63), b_spine_lo, True)
    b_neck_lo = _add_bone(eb, "neck_lower", (0.0, 0.020, 1.63), (0.0, -0.058, 1.815), b_spine_up, True)
    b_neck_up = _add_bone(eb, "neck_upper", (0.0, -0.058, 1.815), (0.0, -0.142, 1.945), b_neck_lo, True)
    b_head = _add_bone(eb, "head", (0.0, -0.142, 1.945), (0.0, -0.142, 2.22), b_neck_up, True)
    # Olho filho de head (local +Z continua apontando para -Y frente)
    _add_bone(eb, "eye", (0.0, -0.180, 1.973), (0.0, -0.180, 2.06), b_head, False)

    # Bracos e Pernas (.L = +X, .R = -X)
    for side, sign in (("L", 1.0), ("R", -1.0)):
        b_sh = _add_bone(
            eb,
            f"shoulder.{side}",
            (sign * 0.04, 0.022, 1.59),
            (sign * 0.165, 0.022, 1.60),
            b_spine_up,
            False,
        )
        b_ua = _add_bone(
            eb,
            f"upper_arm.{side}",
            (sign * 0.165, 0.022, 1.60),
            (sign * 0.285, 0.068, 1.15),
            b_sh,
            True,
        )
        b_fa = _add_bone(
            eb,
            f"forearm.{side}",
            (sign * 0.285, 0.068, 1.15),
            (sign * 0.355, 0.012, 0.56),
            b_ua,
            True,
        )
        _add_bone(
            eb,
            f"hand.{side}",
            (sign * 0.355, 0.012, 0.56),
            (sign * 0.348, 0.002, 0.30),
            b_fa,
            True,
        )

        b_th = _add_bone(
            eb,
            f"thigh.{side}",
            (sign * 0.095, 0.022, 1.07),
            (sign * 0.148, -0.044, 0.57),
            b_pelvis,
            False,
        )
        b_shn = _add_bone(
            eb,
            f"shin.{side}",
            (sign * 0.148, -0.044, 0.57),
            (sign * 0.162, 0.025, 0.105),
            b_th,
            True,
        )
        _add_bone(
            eb,
            f"foot.{side}",
            (sign * 0.162, 0.025, 0.105),
            (sign * 0.195, -0.125, 0.010),
            b_shn,
            True,
        )

    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
    return arm_obj


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _assign_chain_weights(
    obj: bpy.types.Object,
    vert_indices: list[int],
    z_bands: list[tuple[str, float, float]],
):
    """
    Atribui pesos suaves ao longo de uma cadeia vertical (z decrescente ou crescente).
    `z_bands`: lista ordenada por z crescente de (bone_name, z_center, blend_half_width).
    """
    mesh = obj.data
    vgs = {name: obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name) for name, _, _ in z_bands}

    for vi in vert_indices:
        z = mesh.vertices[vi].co.z
        if z <= z_bands[0][1]:
            vgs[z_bands[0][0]].add([vi], 1.0, "REPLACE")
            continue
        if z >= z_bands[-1][1]:
            vgs[z_bands[-1][0]].add([vi], 1.0, "REPLACE")
            continue

        assigned = False
        for idx in range(len(z_bands) - 1):
            b0, z0, _ = z_bands[idx]
            b1, z1, hw = z_bands[idx + 1]
            if z0 <= z <= z1:
                mid = 0.5 * (z0 + z1)
                if hw > 1e-5 and abs(z - mid) < hw:
                    w1 = _smoothstep((z - (mid - hw)) / (2.0 * hw))
                    vgs[b0].add([vi], 1.0 - w1, "REPLACE")
                    vgs[b1].add([vi], w1, "REPLACE")
                elif z <= mid:
                    vgs[b0].add([vi], 1.0, "REPLACE")
                else:
                    vgs[b1].add([vi], 1.0, "REPLACE")
                assigned = True
                break
        if not assigned:
            vgs[z_bands[0][0]].add([vi], 1.0, "REPLACE")


def _connected_components(mesh: bpy.types.Mesh) -> list[list[int]]:
    """Retorna listas de indices de vertices por componente conexo."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    visited = set()
    comps = []
    for v in bm.verts:
        if v.index in visited:
            continue
        stack = [v]
        comp = []
        visited.add(v.index)
        while stack:
            cur = stack.pop()
            comp.append(cur.index)
            for e in cur.link_edges:
                other = e.other_vert(cur)
                if other.index not in visited:
                    visited.add(other.index)
                    stack.append(other)
        comps.append(comp)
    bm.free()
    return comps


def bind_meshes_to_rig(
    arm_obj: bpy.types.Object,
    obj_body: bpy.types.Object,
    obj_star: bpy.types.Object,
    obj_eye: bpy.types.Object,
):
    """Parenteia e atribui pesos limpos de skinning para as 3 malhas."""
    for obj in (obj_body, obj_star, obj_eye):
        obj.parent = arm_obj
        mod = obj.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm_obj
        mod.use_vertex_groups = True

    # 1. Cabeca Estrela -> 100% no osso head
    vg_head = obj_star.vertex_groups.new(name="head")
    vg_head.add(list(range(len(obj_star.data.vertices))), 1.0, "REPLACE")

    # 2. Olho -> 100% no osso eye
    vg_eye = obj_eye.vertex_groups.new(name="eye")
    vg_eye.add(list(range(len(obj_eye.data.vertices))), 1.0, "REPLACE")

    # 3. Corpo -> identificar componentes conexos (torso, pernas L/R, bracos+dedos L/R)
    mesh = obj_body.data
    comps = _connected_components(mesh)
    for comp in comps:
        zs = [mesh.vertices[i].co.z for i in comp]
        xs = [mesh.vertices[i].co.x for i in comp]
        min_z, max_z = min(zs), max(zs)
        avg_x = sum(xs) / len(xs)

        if max_z > 1.80:
            # Torso + Pescoco (crescente em Z)
            _assign_chain_weights(
                obj_body,
                comp,
                [
                    ("pelvis", 1.05, 0.05),
                    ("spine_lower", 1.28, 0.06),
                    ("spine_upper", 1.53, 0.06),
                    ("neck_lower", 1.72, 0.04),
                    ("neck_upper", 1.86, 0.04),
                ],
            )
        elif min_z < 0.05:
            # Pernas + Pes
            side = "L" if avg_x >= 0.0 else "R"
            _assign_chain_weights(
                obj_body,
                comp,
                [
                    (f"foot.{side}", 0.02, 0.03),
                    (f"shin.{side}", 0.34, 0.05),
                    (f"thigh.{side}", 0.85, 0.06),
                ],
            )
        else:
            # Braco ou Dedo
            side = "L" if avg_x >= 0.0 else "R"
            if max_z < 0.50:
                # Dedo em garra -> 100% na mao
                vg_hand = obj_body.vertex_groups.get(f"hand.{side}") or obj_body.vertex_groups.new(name=f"hand.{side}")
                vg_hand.add(comp, 1.0, "REPLACE")
            else:
                # Braco completo (ombro ate palma)
                _assign_chain_weights(
                    obj_body,
                    comp,
                    [
                        (f"hand.{side}", 0.48, 0.04),
                        (f"forearm.{side}", 0.85, 0.06),
                        (f"upper_arm.{side}", 1.38, 0.06),
                        (f"shoulder.{side}", 1.59, 0.04),
                    ],
                )


def _reset_pose(arm_obj: bpy.types.Object):
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def _pose(
    arm_obj: bpy.types.Object,
    frame: int,
    rotations: dict[str, tuple[float, float, float]],
    locations: dict[str, tuple[float, float, float]] | None = None,
    linear: bool = False,
):
    """Aplica rotacoes (graus) e posicoes em um frame e registra keyframes."""
    _reset_pose(arm_obj)
    for bname, deg in rotations.items():
        pb = arm_obj.pose.bones[bname]
        pb.rotation_euler = tuple(math.radians(a) for a in deg)
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)
    if locations:
        for bname, loc in locations.items():
            pb = arm_obj.pose.bones[bname]
            pb.location = loc
            pb.keyframe_insert(data_path="location", frame=frame)

    if linear and arm_obj.animation_data and arm_obj.animation_data.action:
        act = arm_obj.animation_data.action
        fcurves = getattr(act, "fcurves", None)
        if fcurves is None and hasattr(act, "layers"):
            # Blender 4.4+/5.x layered action fcurves
            for layer in act.layers:
                for strip in layer.strips:
                    for cb in getattr(strip, "channelbags", []):
                        for fc in cb.fcurves:
                            for kp in fc.keyframe_points:
                                if int(round(kp.co.x)) == frame:
                                    kp.interpolation = "LINEAR"
        elif fcurves is not None:
            for fc in fcurves:
                for kp in fc.keyframe_points:
                    if int(round(kp.co.x)) == frame:
                        kp.interpolation = "LINEAR"


def _build_action(
    arm_obj: bpy.types.Object,
    name: str,
    end_frame: int,
    keyframes_fn,
):
    """Cria Action, popula keyframes via callback e empurra para NLA track."""
    act = bpy.data.actions.new(name=name)
    act.use_fake_user = True
    arm_obj.animation_data.action = act

    # Inicializa todas as pose bones no frame 1 para manter canais consistentes
    _reset_pose(arm_obj)
    for pb in arm_obj.pose.bones:
        pb.keyframe_insert(data_path="rotation_euler", frame=1)
        if pb.name in ("pelvis", "root"):
            pb.keyframe_insert(data_path="location", frame=1)

    keyframes_fn(arm_obj)

    track = arm_obj.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 1, act)
    strip.action_frame_start = 1
    strip.action_frame_end = end_frame
    track.mute = False
    arm_obj.animation_data.action = None


def build_animation_pack(arm_obj: bpy.types.Object) -> list[tuple[str, int, bool]]:
    """
    Gera 8 animacoes @ 24 fps em NLA Tracks para exportacao GLB no Godot 4.
    Retorna [(nome, total_frames, loop), ...].
    """
    bpy.context.scene.render.fps = 24
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()

    # Nota de eixos locais (align_roll -> +Z local = -Y frente):
    # +rx = inclina/balanca para FRENTE (-Y)
    # -rx = inclina/balanca para TRAS (+Y)
    # Em spine/neck/head: +rz = pende para DIREITA (-X), -rz = pende para ESQUERDA (+X), +ry = gira esquerda
    # Em membros (.L/+X e .R/-X): +rz = move para +X (abre .L / fecha .R), -rz = move para -X (fecha .L / abre .R)

    # 1. Idle (60 frames = 2.5s loop)
    def anim_idle(arm):
        poses = [
            (1,  0.0,  0.0,  0.0,  0.0),
            (16, 2.5,  1.2, -3.5,  2.5),
            (31, 0.5, -1.5,  1.5, -4.0),
            (46, 3.0,  0.8,  4.0,  1.5),
            (61, 0.0,  0.0,  0.0,  0.0),
        ]
        for f, breath, sway, h_tilt, e_yaw in poses:
            _pose(
                arm,
                f,
                {
                    "pelvis": (0.0, sway * 0.4, sway * 0.5),
                    "spine_lower": (breath * 0.8, 0.0, -sway * 0.4),
                    "spine_upper": (breath * 1.4, 0.0, sway * 0.5),
                    "neck_lower": (-breath * 0.6, 0.0, 0.0),
                    "head": (-breath * 0.8, h_tilt * 0.5, h_tilt),
                    "eye": (0.0, e_yaw, 0.0),
                    "shoulder.L": (0.0, 0.0, -breath * 0.8),
                    "shoulder.R": (0.0, 0.0, breath * 0.8),
                    "upper_arm.L": (-2.0 + breath * 0.6, 0.0, 2.5),
                    "upper_arm.R": (-2.0 - breath * 0.6, 0.0, -2.5),
                    "forearm.L": (4.0 - breath, 0.0, 0.0),
                    "forearm.R": (4.0 + breath, 0.0, 0.0),
                    "hand.L": (5.0 + breath * 2.0, 0.0, -2.0),
                    "hand.R": (5.0 - breath * 2.0, 0.0, 2.0),
                },
                locations={"pelvis": (0.0, 0.0, -breath * 0.003)},
            )

    # 2. Idle_Twitch (48 frames = 2.0s loop com espasmo subito estilo Mandela/Doctor Nowhere)
    def anim_idle_twitch(arm):
        base = {
            "spine_upper": (2.0, 0.0, 0.0),
            "neck_lower": (2.0, 0.0, 0.0),
            "head": (0.0, 0.0, 0.0),
            "eye": (0.0, 0.0, 0.0),
            "upper_arm.L": (-2.0, 0.0, 2.0),
            "upper_arm.R": (-2.0, 0.0, -2.0),
        }
        _pose(arm, 1, base, linear=True)
        _pose(arm, 16, base, linear=True)
        # Tranco subito de pescoco/cabeca para o lado
        snapped = {
            "spine_upper": (5.0, -4.0, -5.0),
            "neck_lower": (8.0, -6.0, -14.0),
            "neck_upper": (4.0, -5.0, -12.0),
            "head": (-6.0, -8.0, -24.0),
            "eye": (3.0, 12.0, 6.0),
            "shoulder.L": (0.0, 0.0, -8.0),
            "shoulder.R": (0.0, 0.0, 4.0),
            "upper_arm.L": (6.0, 0.0, 7.0),
            "upper_arm.R": (-6.0, 0.0, -4.0),
            "forearm.L": (12.0, 0.0, 0.0),
            "hand.L": (14.0, 0.0, -4.0),
        }
        _pose(arm, 18, snapped, linear=True)
        # Micro-tremor do olho enquanto congelado torto
        _pose(arm, 22, {**snapped, "eye": (-3.0, 16.0, 4.0), "head": (-4.0, -9.0, -26.0)}, linear=True)
        _pose(arm, 26, {**snapped, "eye": (4.0, 10.0, 7.0), "head": (-7.0, -7.0, -23.0)}, linear=True)
        _pose(arm, 32, snapped, linear=True)
        # Volta seca
        _pose(arm, 35, base, linear=True)
        _pose(arm, 49, base, linear=True)

    # 3. Walk (32 frames = 1.33s loop: caminhada desengoncada com cabeca cravada a frente)
    def anim_walk(arm):
        # 5 keyframes de ciclo (1, 9, 17, 25, 33)
        # Fase 1: Perna L a frente, Perna R atras
        walk_L_fwd = {
            "pelvis": (3.0, 6.0, -3.0),
            "spine_lower": (4.0, -4.0, 2.0),
            "spine_upper": (5.0, -3.0, 2.0),
            "neck_lower": (-3.0, 1.0, -1.0),
            "head": (-6.0, 0.0, 0.0),
            "eye": (0.0, 0.0, 0.0),
            "thigh.L": (28.0, 0.0, 2.0),
            "shin.L": (-16.0, 0.0, 0.0),
            "foot.L": (-10.0, 0.0, 0.0),
            "thigh.R": (-22.0, 0.0, -2.0),
            "shin.R": (-18.0, 0.0, 0.0),
            "foot.R": (22.0, 0.0, 0.0),
            "upper_arm.L": (-18.0, 0.0, 3.0),
            "forearm.L": (10.0, 0.0, 0.0),
            "upper_arm.R": (16.0, 0.0, -3.0),
            "forearm.R": (14.0, 0.0, 0.0),
            "hand.L": (10.0, 0.0, 0.0),
            "hand.R": (8.0, 0.0, 0.0),
        }
        # Passagem L (joelho R passando alto)
        pass_L = {
            "pelvis": (4.0, 0.0, 2.0),
            "spine_lower": (5.0, 0.0, -1.0),
            "spine_upper": (6.0, 0.0, -1.0),
            "neck_lower": (-4.0, 0.0, 0.0),
            "head": (-6.0, 0.0, 0.0),
            "thigh.L": (4.0, 0.0, 1.5),
            "shin.L": (-6.0, 0.0, 0.0),
            "foot.L": (2.0, 0.0, 0.0),
            "thigh.R": (16.0, 0.0, -1.5),
            "shin.R": (-42.0, 0.0, 0.0),
            "foot.R": (16.0, 0.0, 0.0),
            "upper_arm.L": (0.0, 0.0, 3.0),
            "forearm.L": (12.0, 0.0, 0.0),
            "upper_arm.R": (-2.0, 0.0, -3.0),
            "forearm.R": (12.0, 0.0, 0.0),
        }
        # Fase 2: Perna R a frente, Perna L atras
        walk_R_fwd = {
            "pelvis": (3.0, -6.0, 3.0),
            "spine_lower": (4.0, 4.0, -2.0),
            "spine_upper": (5.0, 3.0, -2.0),
            "neck_lower": (-3.0, -1.0, 1.0),
            "head": (-6.0, 0.0, 0.0),
            "thigh.R": (28.0, 0.0, -2.0),
            "shin.R": (-16.0, 0.0, 0.0),
            "foot.R": (-10.0, 0.0, 0.0),
            "thigh.L": (-22.0, 0.0, 2.0),
            "shin.L": (-18.0, 0.0, 0.0),
            "foot.L": (22.0, 0.0, 0.0),
            "upper_arm.R": (-18.0, 0.0, -3.0),
            "forearm.R": (10.0, 0.0, 0.0),
            "upper_arm.L": (16.0, 0.0, 3.0),
            "forearm.L": (14.0, 0.0, 0.0),
            "hand.L": (8.0, 0.0, 0.0),
            "hand.R": (10.0, 0.0, 0.0),
        }
        pass_R = {
            "pelvis": (4.0, 0.0, -2.0),
            "spine_lower": (5.0, 0.0, 1.0),
            "spine_upper": (6.0, 0.0, 1.0),
            "neck_lower": (-4.0, 0.0, 0.0),
            "head": (-6.0, 0.0, 0.0),
            "thigh.R": (4.0, 0.0, -1.5),
            "shin.R": (-6.0, 0.0, 0.0),
            "foot.R": (2.0, 0.0, 0.0),
            "thigh.L": (16.0, 0.0, 1.5),
            "shin.L": (-42.0, 0.0, 0.0),
            "foot.L": (16.0, 0.0, 0.0),
            "upper_arm.R": (0.0, 0.0, -3.0),
            "forearm.R": (12.0, 0.0, 0.0),
            "upper_arm.L": (-2.0, 0.0, 3.0),
            "forearm.L": (12.0, 0.0, 0.0),
        }
        _pose(arm, 1, walk_L_fwd, locations={"pelvis": (0.0, 0.0, -0.055)})
        _pose(arm, 9, pass_L, locations={"pelvis": (0.0, 0.0, -0.015)})
        _pose(arm, 17, walk_R_fwd, locations={"pelvis": (0.0, 0.0, -0.055)})
        _pose(arm, 25, pass_R, locations={"pelvis": (0.0, 0.0, -0.015)})
        _pose(arm, 33, walk_L_fwd, locations={"pelvis": (0.0, 0.0, -0.055)})

    # 4. Chase_Run (18 frames = 0.75s loop: corrida predatoria agachada)
    def anim_chase_run(arm):
        run_L = {
            "pelvis": (10.0, 12.0, -4.0),
            "spine_lower": (12.0, -6.0, 2.0),
            "spine_upper": (14.0, -8.0, 2.0),
            "neck_lower": (-14.0, 0.0, 0.0),
            "neck_upper": (-12.0, 0.0, 0.0),
            "head": (-10.0, 0.0, 0.0),
            "thigh.L": (48.0, 0.0, 4.0),
            "shin.L": (-28.0, 0.0, 0.0),
            "foot.L": (-14.0, 0.0, 0.0),
            "thigh.R": (-36.0, 0.0, -4.0),
            "shin.R": (-38.0, 0.0, 0.0),
            "foot.R": (25.0, 0.0, 0.0),
            "upper_arm.L": (-36.0, 0.0, 8.0),
            "forearm.L": (24.0, 0.0, 0.0),
            "upper_arm.R": (44.0, 0.0, -8.0),
            "forearm.R": (32.0, 0.0, 0.0),
            "hand.L": (16.0, 0.0, 0.0),
            "hand.R": (20.0, 0.0, 0.0),
        }
        air_L = {
            "pelvis": (12.0, 0.0, 2.0),
            "spine_lower": (12.0, 0.0, 0.0),
            "spine_upper": (14.0, 0.0, 0.0),
            "neck_lower": (-14.0, 0.0, 0.0),
            "neck_upper": (-12.0, 0.0, 0.0),
            "head": (-10.0, 0.0, 0.0),
            "thigh.L": (12.0, 0.0, 3.0),
            "shin.L": (-14.0, 0.0, 0.0),
            "thigh.R": (26.0, 0.0, -3.0),
            "shin.R": (-62.0, 0.0, 0.0),
            "upper_arm.L": (6.0, 0.0, 10.0),
            "forearm.L": (26.0, 0.0, 0.0),
            "upper_arm.R": (4.0, 0.0, -10.0),
            "forearm.R": (26.0, 0.0, 0.0),
        }
        run_R = {
            "pelvis": (10.0, -12.0, 4.0),
            "spine_lower": (12.0, 6.0, -2.0),
            "spine_upper": (14.0, 8.0, -2.0),
            "neck_lower": (-14.0, 0.0, 0.0),
            "neck_upper": (-12.0, 0.0, 0.0),
            "head": (-10.0, 0.0, 0.0),
            "thigh.R": (48.0, 0.0, -4.0),
            "shin.R": (-28.0, 0.0, 0.0),
            "foot.R": (-14.0, 0.0, 0.0),
            "thigh.L": (-36.0, 0.0, 4.0),
            "shin.L": (-38.0, 0.0, 0.0),
            "foot.L": (25.0, 0.0, 0.0),
            "upper_arm.R": (-36.0, 0.0, -8.0),
            "forearm.R": (24.0, 0.0, 0.0),
            "upper_arm.L": (44.0, 0.0, 8.0),
            "forearm.L": (32.0, 0.0, 0.0),
            "hand.L": (20.0, 0.0, 0.0),
            "hand.R": (16.0, 0.0, 0.0),
        }
        air_R = {
            "pelvis": (12.0, 0.0, -2.0),
            "spine_lower": (12.0, 0.0, 0.0),
            "spine_upper": (14.0, 0.0, 0.0),
            "neck_lower": (-14.0, 0.0, 0.0),
            "neck_upper": (-12.0, 0.0, 0.0),
            "head": (-10.0, 0.0, 0.0),
            "thigh.R": (12.0, 0.0, -3.0),
            "shin.R": (-14.0, 0.0, 0.0),
            "thigh.L": (26.0, 0.0, 3.0),
            "shin.L": (-62.0, 0.0, 0.0),
            "upper_arm.R": (6.0, 0.0, -10.0),
            "forearm.R": (26.0, 0.0, 0.0),
            "upper_arm.L": (4.0, 0.0, 10.0),
            "forearm.L": (26.0, 0.0, 0.0),
        }
        _pose(arm, 1, run_L, locations={"pelvis": (0.0, 0.0, -0.15)})
        _pose(arm, 5, air_L, locations={"pelvis": (0.0, 0.0, -0.05)})
        _pose(arm, 10, run_R, locations={"pelvis": (0.0, 0.0, -0.15)})
        _pose(arm, 14, air_R, locations={"pelvis": (0.0, 0.0, -0.05)})
        _pose(arm, 19, run_L, locations={"pelvis": (0.0, 0.0, -0.15)})

    # 5. Spot_Player (24 frames = 1.0s alerta brusco)
    def anim_spot_player(arm):
        _pose(arm, 1, {"spine_upper": (4.0, 0.0, 0.0), "head": (-4.0, 15.0, 8.0)})
        alert = {
            "pelvis": (-2.0, 0.0, 0.0),
            "spine_lower": (-4.0, 0.0, 0.0),
            "spine_upper": (-6.0, 0.0, 0.0),
            "neck_lower": (14.0, 0.0, 0.0),
            "neck_upper": (8.0, 0.0, 0.0),
            "head": (-12.0, 0.0, -6.0),
            "eye": (0.0, 0.0, 0.0),
            "shoulder.L": (0.0, 0.0, -10.0),
            "shoulder.R": (0.0, 0.0, 10.0),
            "upper_arm.L": (8.0, 0.0, 12.0),
            "upper_arm.R": (8.0, 0.0, -12.0),
            "forearm.L": (16.0, 0.0, 0.0),
            "forearm.R": (16.0, 0.0, 0.0),
            "hand.L": (18.0, 0.0, 0.0),
            "hand.R": (18.0, 0.0, 0.0),
        }
        _pose(arm, 5, alert, locations={"pelvis": (0.0, 0.0, 0.015)}, linear=True)
        _pose(arm, 8, {**alert, "head": (-14.0, 5.0, 6.0), "eye": (3.0, -4.0, 0.0)}, linear=True)
        _pose(arm, 11, {**alert, "head": (-11.0, -4.0, -4.0), "eye": (-3.0, 4.0, 0.0)}, linear=True)
        _pose(arm, 15, {**alert, "head": (-12.0, 0.0, 0.0)}, linear=True)
        _pose(arm, 25, {**alert, "head": (-12.0, 0.0, 0.0)})

    # 6. Attack_Swipe (20 frames = 0.83s golpe largo com garra direita)
    def anim_attack_swipe(arm):
        _pose(arm, 1, {})
        # Windup recuando braco direito
        _pose(
            arm,
            7,
            {
                "pelvis": (4.0, -10.0, 0.0),
                "spine_lower": (6.0, -14.0, 0.0),
                "spine_upper": (4.0, -16.0, 0.0),
                "neck_lower": (6.0, 22.0, 0.0),
                "head": (-8.0, 18.0, 0.0),
                "shoulder.R": (0.0, 0.0, 10.0),
                "upper_arm.R": (-24.0, 0.0, -24.0),
                "forearm.R": (36.0, 0.0, 0.0),
                "hand.R": (22.0, 0.0, 0.0),
                "upper_arm.L": (12.0, 0.0, 12.0),
                "forearm.L": (18.0, 0.0, 0.0),
                "thigh.L": (14.0, 0.0, 3.0),
                "shin.L": (-16.0, 0.0, 0.0),
                "thigh.R": (-10.0, 0.0, -3.0),
                "shin.R": (-10.0, 0.0, 0.0),
            },
            locations={"pelvis": (0.0, 0.02, -0.04)},
        )
        # Strike cortando amplo a frente sem cruzar por dentro do tronco
        _pose(
            arm,
            12,
            {
                "pelvis": (10.0, 18.0, 0.0),
                "spine_lower": (12.0, 20.0, 0.0),
                "spine_upper": (16.0, 18.0, 0.0),
                "neck_lower": (-14.0, -24.0, 0.0),
                "head": (-14.0, -26.0, -8.0),
                "shoulder.R": (0.0, 0.0, 12.0),
                "upper_arm.R": (96.0, 0.0, -24.0),
                "forearm.R": (28.0, 0.0, 14.0),
                "hand.R": (16.0, 0.0, 6.0),
                "upper_arm.L": (-18.0, 0.0, 16.0),
                "forearm.L": (16.0, 0.0, 0.0),
                "thigh.L": (22.0, 0.0, 4.0),
                "shin.L": (-24.0, 0.0, 0.0),
                "thigh.R": (-16.0, 0.0, -4.0),
                "shin.R": (-12.0, 0.0, 0.0),
            },
            locations={"pelvis": (0.0, -0.10, -0.08)},
        )
        _pose(arm, 21, {})

    # 7. Jumpscare (20 frames = 0.83s arremetida direta com espasmos na cabeca)
    def anim_jumpscare(arm):
        _pose(arm, 1, {"pelvis": (8.0, 0.0, 0.0), "spine_upper": (10.0, 0.0, 0.0), "thigh.L": (20.0, 0.0, 0.0), "shin.L": (-25.0, 0.0, 0.0), "thigh.R": (20.0, 0.0, 0.0), "shin.R": (-25.0, 0.0, 0.0)}, locations={"pelvis": (0.0, 0.04, -0.12)}, linear=True)
        lunge = {
            "pelvis": (6.0, 0.0, 0.0),
            "spine_lower": (12.0, 0.0, 0.0),
            "spine_upper": (16.0, 0.0, 0.0),
            "neck_lower": (-8.0, 0.0, 0.0),
            "neck_upper": (-6.0, 0.0, 0.0),
            "head": (-14.0, 0.0, 0.0),
            "eye": (0.0, 0.0, 0.0),
            "shoulder.L": (0.0, 0.0, -6.0),
            "shoulder.R": (0.0, 0.0, 6.0),
            "upper_arm.L": (84.0, 0.0, 24.0),
            "upper_arm.R": (84.0, 0.0, -24.0),
            "forearm.L": (14.0, 0.0, 8.0),
            "forearm.R": (14.0, 0.0, -8.0),
            "hand.L": (-12.0, 0.0, 0.0),
            "hand.R": (-12.0, 0.0, 0.0),
            "thigh.L": (10.0, 0.0, 5.0),
            "shin.L": (-12.0, 0.0, 0.0),
            "thigh.R": (10.0, 0.0, -5.0),
            "shin.R": (-12.0, 0.0, 0.0),
        }
        _pose(arm, 5, {**lunge, "head": (-14.0, 6.0, 18.0)}, locations={"pelvis": (0.0, -0.22, -0.02)}, linear=True)
        _pose(arm, 8, {**lunge, "head": (-16.0, -8.0, -20.0), "eye": (4.0, -6.0, 0.0)}, locations={"pelvis": (0.0, -0.25, 0.00)}, linear=True)
        _pose(arm, 11, {**lunge, "head": (-12.0, 8.0, 22.0), "eye": (-4.0, 6.0, 0.0)}, locations={"pelvis": (0.0, -0.26, 0.01)}, linear=True)
        _pose(arm, 14, {**lunge, "head": (-18.0, -6.0, -16.0)}, locations={"pelvis": (0.0, -0.24, 0.00)}, linear=True)
        _pose(arm, 17, {**lunge, "head": (-14.0, 5.0, 12.0)}, locations={"pelvis": (0.0, -0.22, -0.01)}, linear=True)
        _pose(arm, 21, lunge, locations={"pelvis": (0.0, -0.20, -0.02)}, linear=True)

    # 8. Stagger_Hurt (16 frames = 0.67s recuo contra luz/dano)
    def anim_stagger_hurt(arm):
        _pose(arm, 1, {})
        _pose(
            arm,
            5,
            {
                "pelvis": (-6.0, -8.0, 0.0),
                "spine_lower": (-10.0, -6.0, 4.0),
                "spine_upper": (-14.0, -6.0, 6.0),
                "neck_lower": (-8.0, 18.0, 14.0),
                "head": (-16.0, 26.0, 22.0),
                "eye": (-8.0, -10.0, 0.0),
                "shoulder.L": (0.0, 0.0, -10.0),
                "upper_arm.L": (54.0, 0.0, 12.0),
                "forearm.L": (52.0, 0.0, -14.0),
                "upper_arm.R": (-16.0, 0.0, -18.0),
                "forearm.R": (22.0, 0.0, 0.0),
                "thigh.L": (12.0, 0.0, 4.0),
                "shin.L": (-14.0, 0.0, 0.0),
                "thigh.R": (-8.0, 0.0, -4.0),
                "shin.R": (-8.0, 0.0, 0.0),
            },
            locations={"pelvis": (0.0, 0.12, -0.06)},
        )
        _pose(arm, 17, {})

    specs = [
        ("Idle", 61, True, anim_idle),
        ("Idle_Twitch", 49, True, anim_idle_twitch),
        ("Walk", 33, True, anim_walk),
        ("Chase_Run", 19, True, anim_chase_run),
        ("Spot_Player", 25, False, anim_spot_player),
        ("Attack_Swipe", 21, False, anim_attack_swipe),
        ("Jumpscare", 21, False, anim_jumpscare),
        ("Stagger_Hurt", 17, False, anim_stagger_hurt),
    ]

    for anim_name, end_frame, _loop, fn in specs:
        _build_action(arm_obj, anim_name, end_frame, fn)

    # Deixa em pose neutra no frame 1
    _reset_pose(arm_obj)
    bpy.context.scene.frame_set(1)
    return [(n, e - 1, l) for n, e, l, _ in specs]


def main():
    base_gen.clear_scene()

    # 1. Gerar texturas e malhas base
    img_body, img_star, img_eye = base_gen.generate_analog_textures()
    obj_body = base_gen.build_body_mesh()
    obj_star = base_gen.build_star_head_mesh()
    obj_eye = base_gen.build_eye_mesh()
    objs = [obj_body, obj_star, obj_eye]

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.location = (0.0, 0.0, 0.0)
        obj.rotation_euler = (0.0, 0.0, 0.0)
        obj.scale = (1.0, 1.0, 1.0)
        obj.select_set(True)
    bpy.context.view_layer.objects.active = obj_body
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # 2. UVs e Materiais
    base_gen.apply_uv_smart_project(obj_body)
    base_gen.apply_uv_smart_project(obj_star)
    base_gen.apply_uv_project_from_view_front(obj_eye)

    mat_body = base_gen.create_retro_material("Mat_Monstro_Corpo", img_body, roughness=1.0, specular_ior=0.0, emission_strength=0.0)
    mat_star = base_gen.create_retro_material("Mat_Monstro_Cabeca_Estrela", img_star, roughness=0.92, specular_ior=0.05, emission_strength=0.25)
    mat_eye = base_gen.create_retro_material("Mat_Monstro_Olho_Detalhes", img_eye, roughness=0.45, specular_ior=0.20, emission_strength=0.25)

    base_gen.assign_material(obj_body, mat_body)
    base_gen.assign_material(obj_star, mat_star)
    base_gen.assign_material(obj_eye, mat_eye)

    # 3. Rigging + Skinning + Pacote de 8 animacoes
    arm_obj = create_monster_rig()
    bind_meshes_to_rig(arm_obj, obj_body, obj_star, obj_eye)
    anim_summary = build_animation_pack(arm_obj)

    # 4. Empacotar texturas e salvar .blend
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=base_gen.BLEND_PATH)

    # 5. Exportar .glb com esqueleto e todas as NLA tracks para Godot 4
    bpy.ops.export_scene.gltf(
        filepath=base_gen.GLB_PATH,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_image_format="AUTO",
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_skins=True,
        export_def_bones=True,
    )

    print("=== RELATORIO PACOTE DE ANIMACOES ===")
    print(f"Rig: {arm_obj.name} ({len(arm_obj.data.bones)} ossos)")
    total_tris = sum(base_gen.count_triangles(o) for o in objs)
    print(f"Triangulos totais: {total_tris}")
    for name, frames, is_loop in anim_summary:
        tipo = "Loop" if is_loop else "Oneshot"
        print(f"  - {name}: {frames} frames ({frames/24.0:.2f}s @ 24fps) [{tipo}]")


if __name__ == "__main__":
    main()
