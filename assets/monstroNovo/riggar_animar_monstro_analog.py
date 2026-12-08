"""
Rigging e Animação Procedural - Monstro Analog Horror (Delusio / Godot 4)
Inspeciona a pasta atual, localiza o modelo gerado (`monstro_analog_dread.blend` ou `.glb`),
cria a `Monstro_Armature` alinhada automaticamente aos vértices/bounding box,
aplica Skinning limpo (limit=3, cabeça/olhos/dentes 100% rígidos em `Head`) e gera
4 animações de Analog Horror a 24 FPS (Actions + NLA Tracks):
  - Idle_Uncanny  (60 frames, loop)
  - Stalk_Walk    (32 frames, loop)
  - Twitch_Stare  (48 frames, loop)
  - Lunge_Capture (24 frames, sem loop)

Execução:
    blender -b --python riggar_animar_monstro_analog.py
"""

import math
import os
import bpy
from mathutils import Vector


# ==============================================================================
# CONFIGURAÇÕES E DESCOBERTA DE ARQUIVOS
# ==============================================================================
WORK_DIR = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()
OUT_GLB_PATH = os.path.join(WORK_DIR, "monstro_analog_dread_animado.glb")
OUT_BLEND_PATH = os.path.join(WORK_DIR, "monstro_analog_dread_animado.blend")
FPS = 24


def load_monster_model() -> list[bpy.types.Object]:
    """Localiza e carrega `.blend` ou `.glb`/`.gltf` na pasta atual, retornando as submalhas."""
    blend_path = os.path.join(WORK_DIR, "monstro_analog_dread.blend")
    glb_path = os.path.join(WORK_DIR, "monstro_analog_dread.glb")
    gltf_path = os.path.join(WORK_DIR, "monstro_analog_dread.gltf")

    if os.path.exists(blend_path):
        bpy.ops.wm.open_mainfile(filepath=blend_path)
        print(f"[INFO] Modelo carregado de: {blend_path}")
    elif os.path.exists(glb_path):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=glb_path)
        print(f"[INFO] Modelo importado de: {glb_path}")
    elif os.path.exists(gltf_path):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=gltf_path)
        print(f"[INFO] Modelo importado de: {gltf_path}")
    else:
        raise FileNotFoundError(
            f"Nenhum modelo (monstro_analog_dread.blend/.glb/.gltf) encontrado em {WORK_DIR}"
        )

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("Nenhuma malha encontrada no arquivo carregado.")

    # Garante transformações limpas (Scale = 1, 1, 1) e desvincula de Empty auxiliar antigo
    for obj in meshes:
        if obj.parent is not None:
            mat_world = obj.matrix_world.copy()
            obj.parent = None
            obj.matrix_world = mat_world
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        obj.select_set(False)

    # Remove Empties soltos da cena para que Monstro_Armature seja a raiz limpa no Godot 4
    for obj in list(bpy.data.objects):
        if obj.type == "EMPTY":
            bpy.data.objects.remove(obj, do_unlink=True)

    return meshes


# ==============================================================================
# 1. CÁLCULO AUTOMÁTICO DE JUNTAS PELOS VÉRTICES E BOUNDING BOX
# ==============================================================================
def _slice_centroid(verts: list[Vector], z_min: float, z_max: float,
                    x_filter=None, fallback: Vector | None = None) -> Vector:
    pts = [v for v in verts if z_min <= v.z <= z_max and (x_filter is None or x_filter(v.x))]
    if not pts:
        if fallback is not None:
            return fallback
        raise RuntimeError(f"Nenhum vértice encontrado na fatia Z=[{z_min:.3f}, {z_max:.3f}]")
    return sum(pts, Vector((0.0, 0.0, 0.0))) / len(pts)


def compute_joints_from_meshes(meshes: list[bpy.types.Object]) -> dict[str, Vector]:
    """Calcula posições exatas das juntas a partir dos vértices reais e bounding box."""
    all_verts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
    min_z = min(v.z for v in all_verts)
    max_z = max(v.z for v in all_verts)
    height = max_z - min_z

    corpo = bpy.data.objects.get("Monstro_Corpo") or max(meshes, key=lambda o: len(o.data.vertices))
    cabeca = bpy.data.objects.get("Monstro_Cabeca_Rosto")
    verts_c = [corpo.matrix_world @ v.co for v in corpo.data.vertices]
    verts_h = [cabeca.matrix_world @ v.co for v in cabeca.data.vertices] if cabeca else all_verts

    # Eixo central: pélvis, cintura, peitoral, base do pescoço, base do crânio, ápice
    pelvis_pt = _slice_centroid(verts_c, min_z + 0.43 * height, min_z + 0.49 * height,
                                lambda x: abs(x) < 0.14)
    waist_pt = _slice_centroid(verts_c, min_z + 0.54 * height, min_z + 0.60 * height,
                               lambda x: abs(x) < 0.12)
    chest_pt = _slice_centroid(verts_c, min_z + 0.61 * height, min_z + 0.69 * height,
                               lambda x: abs(x) < 0.16)
    neck_base = _slice_centroid(verts_c, min_z + 0.71 * height, min_z + 0.75 * height,
                                lambda x: abs(x) < 0.10)
    skull_base = Vector((
        0.0,
        _slice_centroid(verts_c, min_z + 0.76 * height, min_z + 0.81 * height,
                        lambda x: abs(x) < 0.10).y,
        min(v.z for v in verts_h) + 0.025,
    ))
    head_apex = max(verts_h, key=lambda v: v.z)
    head_apex = Vector((0.0, head_apex.y, head_apex.z))

    joints: dict[str, Vector] = {
        "root": Vector((0.0, 0.0, min_z)),
        "pelvis": Vector((0.0, pelvis_pt.y, pelvis_pt.z)),
        "waist": Vector((0.0, waist_pt.y, waist_pt.z)),
        "chest": Vector((0.0, chest_pt.y, chest_pt.z)),
        "neck_base": Vector((0.0, neck_base.y, neck_base.z)),
        "skull_base": skull_base,
        "head_apex": head_apex,
    }

    # Membros simétricos calculados diretamente dos vértices de cada lado
    for side, suf in ((1.0, "L"), (-1.0, "R")):
        side_fn = (lambda x, s=side: x * s > 0.16)
        shoulder = _slice_centroid(verts_c, min_z + 0.68 * height, min_z + 0.71 * height,
                                   lambda x, s=side: 0.16 < x * s < 0.23)
        elbow = _slice_centroid(verts_c, min_z + 0.46 * height, min_z + 0.49 * height, side_fn)
        wrist = _slice_centroid(verts_c, min_z + 0.23 * height, min_z + 0.26 * height, side_fn)
        fingertips = _slice_centroid(verts_c, min_z + 0.11 * height, min_z + 0.16 * height, side_fn)

        hip = _slice_centroid(verts_c, min_z + 0.43 * height, min_z + 0.47 * height,
                              lambda x, s=side: 0.05 < x * s < 0.15)
        knee = _slice_centroid(verts_c, min_z + 0.28 * height, min_z + 0.31 * height,
                               lambda x, s=side: 0.05 < x * s < 0.22)
        ankle = _slice_centroid(verts_c, min_z + 0.02 * height, min_z + 0.05 * height,
                                lambda x, s=side: 0.05 < x * s < 0.22)

        joints[f"shoulder_{suf}"] = shoulder
        joints[f"elbow_{suf}"] = elbow
        joints[f"wrist_{suf}"] = wrist
        joints[f"hand_tip_{suf}"] = fingertips
        joints[f"hip_{suf}"] = hip
        joints[f"knee_{suf}"] = knee
        joints[f"ankle_{suf}"] = Vector((ankle.x, ankle.y, min_z + 0.045))

    return joints


# ==============================================================================
# 2. CRIAÇÃO DA ARMATURE E SKINNING LIMPO
# ==============================================================================
def create_armature(joints: dict[str, Vector]) -> bpy.types.Object:
    """Cria `Monstro_Armature` com hierarquia exata e eixos locais alinhados a -Y (frente)."""
    arm_data = bpy.data.armatures.new("Monstro_Armature")
    arm_data.display_type = "STICK"
    arm_obj = bpy.data.objects.new("Monstro_Armature", arm_data)
    arm_obj.location = (0.0, 0.0, 0.0)
    arm_obj.scale = (1.0, 1.0, 1.0)
    arm_obj.show_in_front = True
    bpy.context.scene.collection.objects.link(arm_obj)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    def _add_bone(name: str, head: Vector, tail: Vector,
                  parent: bpy.types.EditBone | None = None,
                  connect: bool = False, deform: bool = True) -> bpy.types.EditBone:
        b = arm_data.edit_bones.new(name)
        b.head = head
        b.tail = tail
        b.use_deform = deform
        if parent is not None:
            b.parent = parent
            b.use_connect = connect
        b.align_roll(Vector((0.0, -1.0, 0.0)))
        return b

    # 1. Root (não deforma malha diretamente; serve para deslocamento raiz no Godot 4)
    b_root = _add_bone("Root", joints["root"], joints["root"] + Vector((0.0, 0.0, 0.25)),
                       deform=False)
    # 2. Pelvis
    b_pelvis = _add_bone("Pelvis", joints["pelvis"], joints["waist"], parent=b_root)
    # 3. Spine_01 -> Spine_02
    b_sp1 = _add_bone("Spine_01", joints["waist"], joints["chest"], parent=b_pelvis, connect=True)
    b_sp2 = _add_bone("Spine_02", joints["chest"], joints["neck_base"], parent=b_sp1, connect=True)
    # 4. Neck -> Head
    b_neck = _add_bone("Neck", joints["neck_base"], joints["skull_base"], parent=b_sp2, connect=True)
    _add_bone("Head", joints["skull_base"], joints["head_apex"], parent=b_neck, connect=True)

    # 5. Braços muito longos (filhos de Spine_02) e 6. Pernas alongadas (filhos de Pelvis)
    for suf in ("L", "R"):
        b_ua = _add_bone(f"UpperArm_{suf}", joints[f"shoulder_{suf}"], joints[f"elbow_{suf}"],
                         parent=b_sp2)
        b_fa = _add_bone(f"ForeArm_{suf}", joints[f"elbow_{suf}"], joints[f"wrist_{suf}"],
                         parent=b_ua, connect=True)
        _add_bone(f"Hand_{suf}", joints[f"wrist_{suf}"], joints[f"hand_tip_{suf}"],
                  parent=b_fa, connect=True)

        b_th = _add_bone(f"Thigh_{suf}", joints[f"hip_{suf}"], joints[f"knee_{suf}"],
                         parent=b_pelvis)
        _add_bone(f"Shin_{suf}", joints[f"knee_{suf}"], joints[f"ankle_{suf}"],
                  parent=b_th, connect=True)

    bpy.ops.object.mode_set(mode="OBJECT")

    # Garante rotation_mode = XYZ em todos os pose bones para curvas previsíveis
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"

    return arm_obj


def bind_and_weight_meshes(arm_obj: bpy.types.Object, meshes: list[bpy.types.Object]) -> None:
    """
    Vincula todas as submalhas via ARMATURE_AUTO, força peso 1.0 em `Head` para
    Monstro_Cabeca_Rosto e Monstro_Detalhes_Claros, e limita a 3 influências por vértice.
    """
    for obj in meshes:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        arm_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    rigid_head_names = {"Monstro_Cabeca_Rosto", "Monstro_Detalhes_Claros"}
    for obj in meshes:
        bpy.context.view_layer.objects.active = obj
        if obj.name in rigid_head_names:
            obj.vertex_groups.clear()
            vg_head = obj.vertex_groups.new(name="Head")
            all_idx = [v.index for v in obj.data.vertices]
            vg_head.add(all_idx, 1.0, "REPLACE")

        bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
        bpy.ops.object.vertex_group_limit_total(limit=3)
        bpy.ops.object.vertex_group_normalize_all(lock_active=False)
        bpy.ops.object.mode_set(mode="OBJECT")

    # Valida que nenhum vértice ficou sem peso
    for obj in meshes:
        unweighted = sum(1 for v in obj.data.vertices if sum(g.weight for g in v.groups) < 0.01)
        max_infl = max((len(v.groups) for v in obj.data.vertices), default=0)
        print(f"  [SKIN] '{obj.name}': max_ossos/vert={max_infl}, sem_peso={unweighted}")


# ==============================================================================
# 3. UTILITÁRIOS DE ANIMAÇÃO (BLENDER 5 SLOTTED ACTIONS + NLA TRACKS)
# ==============================================================================
def _reset_pose(arm_obj: bpy.types.Object) -> None:
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def _key_bones(arm_obj: bpy.types.Object, frame: int,
               rotations_deg: dict[str, tuple[float, float, float]],
               locations: dict[str, tuple[float, float, float]] | None = None) -> None:
    """Aplica rotações em graus e insere keyframes nos ossos especificados."""
    for name, (rx, ry, rz) in rotations_deg.items():
        pb = arm_obj.pose.bones[name]
        pb.rotation_euler = (math.radians(rx), math.radians(ry), math.radians(rz))
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)
    if locations:
        for name, loc in locations.items():
            pb = arm_obj.pose.bones[name]
            pb.location = loc
            pb.keyframe_insert(data_path="location", frame=frame)


def _set_action_interpolation(act: bpy.types.Action, interp: str = "LINEAR") -> None:
    """Define interpolação LINEAR ou BEZIER rígido compatível com Blender 4.x e 5.x."""
    fcurves = []
    if hasattr(act, "layers") and len(act.layers) > 0:
        for slot in act.slots:
            cb = act.layers[0].strips[0].channelbag(slot)
            fcurves.extend(cb.fcurves)
    elif hasattr(act, "fcurves"):
        fcurves = list(act.fcurves)

    for fc in fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = interp
            if interp == "BEZIER":
                kp.handle_left_type = "VECTOR"
                kp.handle_right_type = "VECTOR"


def _finalize_nla_track(arm_obj: bpy.types.Object, act: bpy.types.Action,
                        start_frame: int, mute: bool = True) -> None:
    """Empurra a Action para uma NLA Track com o nome exato exigido pelo Godot 4."""
    trk = arm_obj.animation_data.nla_tracks.new()
    trk.name = act.name
    strip = trk.strips.new(act.name, start_frame, act)
    if hasattr(strip, "action_slot") and len(act.slots) > 0:
        strip.action_slot = act.slots[0]
    trk.mute = mute
    arm_obj.animation_data.action = None


def _start_action(arm_obj: bpy.types.Object, name: str) -> bpy.types.Action:
    _reset_pose(arm_obj)
    act = bpy.data.actions.new(name=name)
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = act
    return act


# ==============================================================================
# 4. PACOTE DE ANIMAÇÕES DE ANALOG HORROR (24 FPS)
# ==============================================================================
def build_idle_uncanny(arm_obj: bpy.types.Object) -> None:
    """
    Idle_Uncanny (60 frames, Loop perfeito):
    - Corpo quase congelado, respiração mínima e rígida em Spine_01/Spine_02.
    - Braços mortos pendentes.
    - Head inclina lentamente para o lado (~22 graus) com micro-espasmos rápidos no meio do ciclo.
    """
    act = _start_action(arm_obj, "Idle_Uncanny")

    def base_pose(breath: float, head_tilt: float, head_pitch: float = 0.0,
                  neck_twist: float = 0.0, arm_sway: float = 0.0) -> dict[str, tuple[float, float, float]]:
        return {
            "Pelvis": (0.0, 0.0, 0.0),
            "Spine_01": (breath * 0.6, 0.0, 0.0),
            "Spine_02": (breath, 0.0, 0.0),
            "Neck": (head_pitch * 0.3, neck_twist, head_tilt * 0.25),
            "Head": (head_pitch, neck_twist * 0.5, head_tilt),
            "UpperArm_L": (arm_sway, 0.0, 0.0),
            "ForeArm_L": (2.0 + arm_sway * 0.5, 0.0, 0.0),
            "Hand_L": (3.0, 0.0, 0.0),
            "UpperArm_R": (-arm_sway * 0.5, 0.0, 0.0),
            "ForeArm_R": (2.0, 0.0, 0.0),
            "Hand_R": (3.0, 0.0, 0.0),
        }

    # Frame 1 == Frame 60 para loop contínuo perfeito
    _key_bones(arm_obj, 1, base_pose(0.0, 4.0, 0.0, 0.0, 0.0))
    _key_bones(arm_obj, 16, base_pose(1.4, 21.0, 2.0, 3.0, 0.8))
    # Primeiro micro-espasmo VHS (frames 22 -> 24 -> 26)
    _key_bones(arm_obj, 22, base_pose(1.5, 22.0, 2.0, 3.0, 0.8))
    _key_bones(arm_obj, 24, base_pose(1.8, 12.0, -4.0, -8.0, 1.8))
    _key_bones(arm_obj, 26, base_pose(1.4, 22.5, 3.0, 4.0, 0.7))
    # Segura inclinação perturbadora até frame 40
    _key_bones(arm_obj, 38, base_pose(0.4, 22.0, 2.5, 2.0, 0.2))
    # Segundo micro-espasmo seco antes de retornar
    _key_bones(arm_obj, 42, base_pose(0.3, 21.0, 2.0, 1.5, 0.0))
    _key_bones(arm_obj, 44, base_pose(0.6, 26.0, -3.5, 9.0, -1.2))
    _key_bones(arm_obj, 46, base_pose(0.2, 18.0, 1.0, 0.0, 0.0))
    _key_bones(arm_obj, 60, base_pose(0.0, 4.0, 0.0, 0.0, 0.0))

    _set_action_interpolation(act, "LINEAR")
    _finalize_nla_track(arm_obj, act, 1, mute=False)


def build_stalk_walk(arm_obj: bpy.types.Object) -> None:
    """
    Stalk_Walk (32 frames, Loop perfeito):
    - Passos lentos e mecânicos com joelhos dobrando de forma seca (Thigh/Shin).
    - Tronco curvado para frente e braços longos balançando com atraso pesado como pêndulos.
    """
    act = _start_action(arm_obj, "Stalk_Walk")

    # Eixos locais verificados: +rot_x em Thigh/UpperArm balança para FRENTE (-Y);
    # -rot_x em Shin dobra o joelho para TRÁS (+Y).
    frames_data = [
        # f=1 (Contato esquerdo à frente; braço direito acompanha com leve atraso)
        (1, (0.0, 0.0, -0.028), {
            "Pelvis": (2.0, -4.0, 0.0),
            "Spine_01": (5.0, 2.0, 0.0),
            "Spine_02": (4.0, 3.0, 0.0),
            "Neck": (-4.0, 0.0, 0.0),
            "Head": (-4.0, -2.0, 2.0),
            "Thigh_L": (19.0, 0.0, 0.0),
            "Shin_L": (-10.0, 0.0, 0.0),
            "Thigh_R": (-17.0, 0.0, 0.0),
            "Shin_R": (-16.0, 0.0, 0.0),
            "UpperArm_L": (-4.0, 0.0, 0.0),
            "ForeArm_L": (4.0, 0.0, 0.0),
            "Hand_L": (4.0, 0.0, 0.0),
            "UpperArm_R": (6.0, 0.0, 0.0),
            "ForeArm_R": (-2.0, 0.0, 0.0),
            "Hand_R": (-4.0, 0.0, 0.0),
        }),
        # f=5 (Pico de atraso do pêndulo nos braços enquanto pé esquerdo firma)
        (5, (0.0, 0.0, -0.014), {
            "Pelvis": (1.0, -2.0, 1.5),
            "Spine_01": (6.0, 1.0, 0.0),
            "Spine_02": (5.0, 1.0, 0.0),
            "Neck": (-5.0, 0.0, 0.0),
            "Head": (-5.0, 0.0, 1.0),
            "Thigh_L": (10.0, 0.0, 0.0),
            "Shin_L": (-6.0, 0.0, 0.0),
            "Thigh_R": (-4.0, 0.0, 0.0),
            "Shin_R": (-34.0, 0.0, 0.0),
            "UpperArm_L": (-11.0, 0.0, 0.0),
            "ForeArm_L": (10.0, 0.0, 0.0),
            "Hand_L": (6.0, 0.0, 0.0),
            "UpperArm_R": (12.0, 0.0, 0.0),
            "ForeArm_R": (8.0, 0.0, 0.0),
            "Hand_R": (5.0, 0.0, 0.0),
        }),
        # f=9 (Passing pose: joelho direito dobra seco -42 graus)
        (9, (0.0, 0.0, 0.005), {
            "Pelvis": (0.0, 0.0, 2.5),
            "Spine_01": (6.5, 0.0, -1.0),
            "Spine_02": (5.5, -1.0, -1.0),
            "Neck": (-5.0, 0.0, 0.0),
            "Head": (-5.0, 0.0, -2.0),
            "Thigh_L": (0.0, 0.0, 0.0),
            "Shin_L": (-4.0, 0.0, 0.0),
            "Thigh_R": (14.0, 0.0, 0.0),
            "Shin_R": (-42.0, 0.0, 0.0),
            "UpperArm_L": (-5.0, 0.0, 0.0),
            "ForeArm_L": (-4.0, 0.0, 0.0),
            "Hand_L": (-5.0, 0.0, 0.0),
            "UpperArm_R": (6.0, 0.0, 0.0),
            "ForeArm_R": (10.0, 0.0, 0.0),
            "Hand_R": (8.0, 0.0, 0.0),
        }),
        # f=17 (Contato direito à frente — espelho exato de f=1)
        (17, (0.0, 0.0, -0.028), {
            "Pelvis": (2.0, 4.0, 0.0),
            "Spine_01": (5.0, -2.0, 0.0),
            "Spine_02": (4.0, -3.0, 0.0),
            "Neck": (-4.0, 0.0, 0.0),
            "Head": (-4.0, 2.0, -2.0),
            "Thigh_L": (-17.0, 0.0, 0.0),
            "Shin_L": (-16.0, 0.0, 0.0),
            "Thigh_R": (19.0, 0.0, 0.0),
            "Shin_R": (-10.0, 0.0, 0.0),
            "UpperArm_L": (6.0, 0.0, 0.0),
            "ForeArm_L": (-2.0, 0.0, 0.0),
            "Hand_L": (-4.0, 0.0, 0.0),
            "UpperArm_R": (-4.0, 0.0, 0.0),
            "ForeArm_R": (4.0, 0.0, 0.0),
            "Hand_R": (4.0, 0.0, 0.0),
        }),
        # f=21 (Atraso pêndulo oposto)
        (21, (0.0, 0.0, -0.014), {
            "Pelvis": (1.0, 2.0, -1.5),
            "Spine_01": (6.0, -1.0, 0.0),
            "Spine_02": (5.0, -1.0, 0.0),
            "Neck": (-5.0, 0.0, 0.0),
            "Head": (-5.0, 0.0, -1.0),
            "Thigh_L": (-4.0, 0.0, 0.0),
            "Shin_L": (-34.0, 0.0, 0.0),
            "Thigh_R": (10.0, 0.0, 0.0),
            "Shin_R": (-6.0, 0.0, 0.0),
            "UpperArm_L": (12.0, 0.0, 0.0),
            "ForeArm_L": (8.0, 0.0, 0.0),
            "Hand_L": (5.0, 0.0, 0.0),
            "UpperArm_R": (-11.0, 0.0, 0.0),
            "ForeArm_R": (10.0, 0.0, 0.0),
            "Hand_R": (6.0, 0.0, 0.0),
        }),
        # f=25 (Passing pose oposto: joelho esquerdo dobra seco -42 graus)
        (25, (0.0, 0.0, 0.005), {
            "Pelvis": (0.0, 0.0, -2.5),
            "Spine_01": (6.5, 0.0, 1.0),
            "Spine_02": (5.5, 1.0, 1.0),
            "Neck": (-5.0, 0.0, 0.0),
            "Head": (-5.0, 0.0, 2.0),
            "Thigh_L": (14.0, 0.0, 0.0),
            "Shin_L": (-42.0, 0.0, 0.0),
            "Thigh_R": (0.0, 0.0, 0.0),
            "Shin_R": (-4.0, 0.0, 0.0),
            "UpperArm_L": (6.0, 0.0, 0.0),
            "ForeArm_L": (10.0, 0.0, 0.0),
            "Hand_L": (8.0, 0.0, 0.0),
            "UpperArm_R": (-5.0, 0.0, 0.0),
            "ForeArm_R": (-4.0, 0.0, 0.0),
            "Hand_R": (-5.0, 0.0, 0.0),
        }),
    ]
    # Loop perfeito: frame 32 idêntico ao frame 1
    frames_data.append((32, frames_data[0][1], frames_data[0][2]))

    for f, pelv_loc, rots in frames_data:
        _key_bones(arm_obj, f, rots, locations={"Pelvis": pelv_loc})

    _set_action_interpolation(act, "LINEAR")
    _finalize_nla_track(arm_obj, act, 1, mute=True)


def build_twitch_stare(arm_obj: bpy.types.Object) -> None:
    """
    Twitch_Stare (48 frames, Loop perfeito):
    - Criatura imóvel encarando fixamente o alvo (Head travada para frente).
    - A cada ~15 frames, tranco brusco de câmera de segurança no pescoço e nos ombros.
    """
    act = _start_action(arm_obj, "Twitch_Stare")

    frozen = {
        "Pelvis": (0.0, 0.0, 0.0),
        "Spine_01": (1.5, 0.0, 0.0),
        "Spine_02": (2.0, 0.0, 0.0),
        "Neck": (0.0, 0.0, 0.0),
        "Head": (-2.0, 0.0, 0.0),
        "UpperArm_L": (0.0, 0.0, 0.0),
        "ForeArm_L": (2.0, 0.0, 0.0),
        "UpperArm_R": (0.0, 0.0, 0.0),
        "ForeArm_R": (2.0, 0.0, 0.0),
    }

    # Espasmo 1 (frames 14..17)
    twitch_1 = {
        **frozen,
        "Spine_02": (5.0, 7.0, -5.0),
        "Neck": (-8.0, -14.0, 12.0),
        "Head": (5.0, 8.0, -10.0),  # contra-compensa para continuar encarando o alvo!
        "UpperArm_L": (8.0, 0.0, 6.0),
        "ForeArm_L": (14.0, 0.0, 0.0),
        "UpperArm_R": (-6.0, 0.0, -4.0),
        "ForeArm_R": (10.0, 0.0, 0.0),
    }

    # Espasmo 2 (frames 30..33)
    twitch_2 = {
        **frozen,
        "Spine_02": (-3.0, -8.0, 6.0),
        "Neck": (7.0, 16.0, -14.0),
        "Head": (-5.0, -9.0, 12.0),
        "UpperArm_L": (-5.0, 0.0, 4.0),
        "ForeArm_L": (12.0, 0.0, 0.0),
        "UpperArm_R": (9.0, 0.0, -7.0),
        "ForeArm_R": (16.0, 0.0, 0.0),
    }

    # Micro-glitch rápido no fim do ciclo (frame 43)
    twitch_3 = {
        **frozen,
        "Neck": (0.0, -9.0, 8.0),
        "Head": (-2.0, 7.0, -7.0),
        "UpperArm_L": (4.0, 0.0, 3.0),
    }

    timeline = [
        (1, frozen),
        (13, frozen),
        (15, twitch_1),
        (17, frozen),
        (29, frozen),
        (31, twitch_2),
        (33, frozen),
        (42, frozen),
        (43, twitch_3),
        (45, frozen),
        (48, frozen),
    ]
    for f, rots in timeline:
        _key_bones(arm_obj, f, rots)

    _set_action_interpolation(act, "LINEAR")
    _finalize_nla_track(arm_obj, act, 1, mute=True)


def build_lunge_capture(arm_obj: bpy.types.Object) -> None:
    """
    Lunge_Capture (24 frames = 1.0s a 24 FPS, Sem Loop):
    - Jumpscare violento: tronco projeta-se para frente (-Y Blender / +Z Godot),
      braços longos erguem-se abertos em direção à câmera e a cabeça dá um tranco seco.
    """
    act = _start_action(arm_obj, "Lunge_Capture")

    # f=1: Preparação / recolhimento tenso
    _key_bones(arm_obj, 1, {
        "Pelvis": (8.0, 0.0, 0.0),
        "Spine_01": (-4.0, 0.0, 0.0),
        "Spine_02": (-5.0, 0.0, 0.0),
        "Neck": (6.0, 0.0, 0.0),
        "Head": (4.0, 0.0, 0.0),
        "Thigh_L": (18.0, 0.0, 0.0),
        "Shin_L": (-26.0, 0.0, 0.0),
        "Thigh_R": (18.0, 0.0, 0.0),
        "Shin_R": (-26.0, 0.0, 0.0),
        "UpperArm_L": (-24.0, 0.0, 12.0),
        "ForeArm_L": (28.0, 0.0, 0.0),
        "Hand_L": (12.0, 0.0, 0.0),
        "UpperArm_R": (-24.0, 0.0, -12.0),
        "ForeArm_R": (28.0, 0.0, 0.0),
        "Hand_R": (12.0, 0.0, 0.0),
    }, locations={
        "Root": (0.0, 0.0, 0.0),
        "Pelvis": (0.0, 0.05, -0.09),
    })

    # f=5: Início da explosão para frente
    _key_bones(arm_obj, 5, {
        "Pelvis": (8.0, 0.0, 0.0),
        "Spine_01": (8.0, 0.0, 0.0),
        "Spine_02": (10.0, 0.0, 0.0),
        "Neck": (-10.0, 0.0, 0.0),
        "Head": (-16.0, 0.0, -6.0),
        "Thigh_L": (6.0, 0.0, 0.0),
        "Shin_L": (-12.0, 0.0, 0.0),
        "Thigh_R": (-8.0, 0.0, 0.0),
        "Shin_R": (-16.0, 0.0, 0.0),
        "UpperArm_L": (65.0, 0.0, 28.0),
        "ForeArm_L": (22.0, 0.0, 0.0),
        "Hand_L": (-10.0, 0.0, 0.0),
        "UpperArm_R": (65.0, 0.0, -28.0),
        "ForeArm_R": (22.0, 0.0, 0.0),
        "Hand_R": (-10.0, 0.0, 0.0),
    }, locations={
        "Root": (0.0, -0.18, 0.0),
        "Pelvis": (0.0, -0.04, -0.03),
    })

    # f=10: Pico do bote frontal contra a câmera do jogador (braços erguidos e abertos para o rosto!)
    peak_rots = {
        "Pelvis": (6.0, 0.0, 0.0),
        "Spine_01": (10.0, 0.0, 0.0),
        "Spine_02": (12.0, 0.0, 0.0),
        "Neck": (-8.0, 0.0, 0.0),
        "Head": (-20.0, 0.0, 0.0),
        "Thigh_L": (-8.0, 0.0, 0.0),
        "Shin_L": (-10.0, 0.0, 0.0),
        "Thigh_R": (14.0, 0.0, 0.0),
        "Shin_R": (-14.0, 0.0, 0.0),
        "UpperArm_L": (128.0, 0.0, 24.0),
        "ForeArm_L": (12.0, 0.0, 0.0),
        "Hand_L": (-16.0, 0.0, 0.0),
        "UpperArm_R": (128.0, 0.0, -24.0),
        "ForeArm_R": (12.0, 0.0, 0.0),
        "Hand_R": (-16.0, 0.0, 0.0),
    }
    _key_bones(arm_obj, 10, peak_rots, locations={
        "Root": (0.0, -0.52, 0.0),
        "Pelvis": (0.0, -0.06, 0.02),
    })

    # f=14, 18, 21, 24: Tremor violento segurando a presa na frente da câmera
    shakes = [
        (14, 5.0, 5.0, -6.0),
        (18, -5.0, -6.0, 7.0),
        (21, 4.0, 4.0, -4.0),
        (24, -2.0, -3.0, 3.0),
    ]
    for f, h_p, h_y, h_r in shakes:
        r_shake = {
            **peak_rots,
            "Head": (-20.0 + h_p, h_y, h_r),
            "UpperArm_L": (128.0 + h_p, 0.0, 22.0),
            "UpperArm_R": (128.0 - h_p, 0.0, -22.0),
        }
        _key_bones(arm_obj, f, r_shake, locations={
            "Root": (0.0, -0.55, 0.0),
            "Pelvis": (0.0, -0.06, 0.02),
        })

    _set_action_interpolation(act, "LINEAR")
    _finalize_nla_track(arm_obj, act, 1, mute=True)


# ==============================================================================
# 5. PIPELINE PRINCIPAL E EXPORTAÇÃO PARA GODOT 4
# ==============================================================================
def main() -> None:
    meshes = load_monster_model()
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start = 1
    scene.frame_end = 60

    joints = compute_joints_from_meshes(meshes)
    arm_obj = create_armature(joints)
    bind_and_weight_meshes(arm_obj, meshes)

    # Gera as 4 Actions + NLA Tracks
    build_idle_uncanny(arm_obj)
    build_stalk_walk(arm_obj)
    build_twitch_stare(arm_obj)
    build_lunge_capture(arm_obj)

    # Garante escala (1, 1, 1) aplicada na Armature antes de exportar
    arm_obj.location = (0.0, 0.0, 0.0)
    arm_obj.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()

    # Relatório detalhado
    bone_names = [b.name for b in arm_obj.data.bones]
    nla_names = [t.name for t in arm_obj.animation_data.nla_tracks]
    print("=== RELATÓRIO DE RIGGING E ANIMAÇÃO ===")
    print(f"  Armature : {arm_obj.name} ({len(bone_names)} ossos)")
    print(f"  Ossos    : {bone_names}")
    print(f"  FPS      : {scene.render.fps}")
    print(f"  NLA/Anim : {nla_names}")

    # Exporta GLB animado pronto para AnimationPlayer do Godot 4
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    for o in meshes:
        o.select_set(True)

    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB_PATH,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_normals=True,
        export_texcoords=True,
        export_skins=True,
        export_all_influences=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_frame_step=1,
        export_optimize_animation_size=False,
    )
    print(f"  EXPORTADO GLB ANIMADO : {OUT_GLB_PATH}")

    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND_PATH)
    print(f"  SALVO .BLEND ANIMADO  : {OUT_BLEND_PATH}")


if __name__ == "__main__":
    main()
