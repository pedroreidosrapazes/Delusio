"""
riggar_animar_vaca_dread.py
Script de Rigging (19 ossos) e Animação procedural retrô PS1/PS2 para a vaca do jogo Delusio (Godot 4).

Fluxo automático:
1. Carrega vaca_dread_fields.blend (ou vaca_dread_fields.glb se o .blend não existir).
2. Constrói a Armature 'Vaca_Armature' (19 ossos) alinhada exatamente à malha existente.
3. Aplica Skinning via ARMATURE_AUTO, garante peso 1.0 em Head para Vaca_Olhos (se existir),
   corrige eventuais vértices sem peso e limita a 3 influências por vértice.
4. Gera 5 animações em loop a 24 FPS com interpolação LINEAR, registradas como Actions e NLA Tracks:
   - Idle (60 frames)
   - Walk (32 frames)
   - Graze (72 frames)
   - Look_Creepy (48 frames)
   - Startled (24 frames)
5. Exporta vaca_dread_fields_animada.glb (com Skinning, Animations e NLA Tracks) e salva
   vaca_dread_fields_animada.blend.

Uso:
    blender --background --python riggar_animar_vaca_dread.py
    (ou: flatpak run org.blender.Blender --background --python riggar_animar_vaca_dread.py)
"""

import math
import os
import bpy
from mathutils import Vector


# ==============================================================================
# CONFIGURAÇÕES E CAMINHOS
# ==============================================================================
def get_work_dir():
    try:
        d = os.path.dirname(os.path.abspath(__file__))
        if d and os.path.isdir(d):
            return d
    except NameError:
        pass
    bd = bpy.path.abspath("//")
    if bd and os.path.isdir(bd):
        return bd
    return os.getcwd()


WORK_DIR = get_work_dir()
INPUT_BLEND = os.path.join(WORK_DIR, "vaca_dread_fields.blend")
INPUT_GLB = os.path.join(WORK_DIR, "vaca_dread_fields.glb")
OUT_GLB = os.path.join(WORK_DIR, "vaca_dread_fields_animada.glb")
OUT_BLEND = os.path.join(WORK_DIR, "vaca_dread_fields_animada.blend")

FPS = 24


# ==============================================================================
# CARREGAMENTO DO MODELO EXISTENTE
# ==============================================================================
def load_cow_scene():
    if os.path.isfile(INPUT_BLEND):
        bpy.ops.wm.open_mainfile(filepath=INPUT_BLEND)
        source_used = INPUT_BLEND
    elif os.path.isfile(INPUT_GLB):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=INPUT_GLB)
        source_used = INPUT_GLB
    else:
        raise FileNotFoundError(
            f"Nenhum modelo encontrado em {WORK_DIR} (esperado vaca_dread_fields.blend ou vaca_dread_fields.glb)."
        )

    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")

    # Remover armatures ou modificadores de armature antigos para execução idempotente
    for obj in list(bpy.data.objects):
        if obj.type == "ARMATURE":
            bpy.data.objects.remove(obj, do_unlink=True)
        elif obj.type == "MESH":
            for mod in list(obj.modifiers):
                if mod.type == "ARMATURE":
                    obj.modifiers.remove(mod)
            obj.vertex_groups.clear()
            obj.parent = None

    vaca_corpo = bpy.data.objects.get("Vaca_Corpo")
    if vaca_corpo is None:
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        if not meshes:
            raise RuntimeError("Nenhuma malha encontrada na cena carregada.")
        vaca_corpo = meshes[0]
        vaca_corpo.name = "Vaca_Corpo"

    vaca_olhos = bpy.data.objects.get("Vaca_Olhos")
    return vaca_corpo, vaca_olhos, source_used


# ==============================================================================
# DETECÇÃO AUTOMÁTICA DE JUNTAS NA MALHA E CRIAÇÃO DA ARMATURE (19 OSSOS)
# ==============================================================================
def avg_pos(verts, pred, fallback):
    pts = [v.co for v in verts if pred(v.co)]
    if not pts:
        return Vector(fallback)
    acc = Vector((0.0, 0.0, 0.0))
    for p in pts:
        acc += p
    return acc / len(pts)


def build_armature(vaca_corpo):
    verts = vaca_corpo.data.vertices

    # Detectar juntas reais diretamente da geometria da vaca
    pelvis_head = avg_pos(verts, lambda p: abs(p.x) < 0.22 and -0.64 < p.y < -0.52 and 0.90 < p.z < 1.25, (0.0, -0.58, 1.06))
    spine01_head = avg_pos(verts, lambda p: abs(p.x) < 0.22 and -0.45 < p.y < -0.35 and 0.88 < p.z < 1.25, (0.0, -0.38, 1.04))
    spine02_head = avg_pos(verts, lambda p: abs(p.x) < 0.24 and -0.02 < p.y < 0.14 and 0.85 < p.z < 1.25, (0.0, 0.06, 1.03))
    neck_head = avg_pos(verts, lambda p: abs(p.x) < 0.22 and 0.39 < p.y < 0.47 and 0.88 < p.z < 1.30, (0.0, 0.44, 1.08))
    head_base = avg_pos(verts, lambda p: abs(p.x) < 0.14 and 0.87 < p.y < 0.95 and 1.02 < p.z < 1.28, (0.0, 0.91, 1.16))
    muzzle_tip = avg_pos(verts, lambda p: abs(p.x) < 0.10 and p.y > 1.29, (0.0, 1.31, 1.01))

    # Orelhas
    ear_l_base = avg_pos(verts, lambda p: 0.08 < p.x < 0.12 and 0.92 < p.y < 0.98 and 1.23 < p.z < 1.30, (0.095, 0.95, 1.268))
    ear_l_tip = avg_pos(verts, lambda p: p.x > 0.28 and p.z > 1.10, (0.33, 0.915, 1.175))
    ear_r_base = Vector((-ear_l_base.x, ear_l_base.y, ear_l_base.z))
    ear_r_tip = Vector((-ear_l_tip.x, ear_l_tip.y, ear_l_tip.z))

    # Rabo
    tail_01_head = avg_pos(verts, lambda p: abs(p.x) < 0.03 and p.y < -0.75 and p.z > 1.20, (0.0, -0.78, 1.23))
    tail_02_head = avg_pos(verts, lambda p: abs(p.x) < 0.03 and p.y < -0.78 and 0.92 < p.z < 1.04, (0.0, -0.84, 0.98))
    tail_03_head = avg_pos(verts, lambda p: abs(p.x) < 0.03 and p.y < -0.80 and 0.60 < p.z < 0.72, (0.0, -0.86, 0.66))
    tail_tip = avg_pos(verts, lambda p: abs(p.x) < 0.03 and p.y < -0.80 and p.z < 0.25, (0.0, -0.865, 0.21))

    # Pernas dianteiras (ombro -> carpo -> casco)
    fl_shoulder = avg_pos(verts, lambda p: p.x > 0.08 and 0.34 < p.y < 0.49 and 0.74 < p.z < 0.84, (0.142, 0.41, 0.78))
    fl_carpus = avg_pos(verts, lambda p: p.x > 0.08 and 0.34 < p.y < 0.46 and 0.34 < p.z < 0.40, (0.125, 0.40, 0.37))
    fl_hoof = avg_pos(verts, lambda p: p.x > 0.08 and 0.34 < p.y < 0.52 and p.z < 0.02, (0.138, 0.435, 0.00))

    fr_shoulder = Vector((-fl_shoulder.x, fl_shoulder.y, fl_shoulder.z))
    fr_carpus = Vector((-fl_carpus.x, fl_carpus.y, fl_carpus.z))
    fr_hoof = Vector((-fl_hoof.x, fl_hoof.y, fl_hoof.z))

    # Pernas traseiras (quadril/coxa -> jarrete -> casco)
    bl_hip = avg_pos(verts, lambda p: p.x > 0.08 and -0.55 < p.y < -0.30 and 0.72 < p.z < 0.80, (0.155, -0.42, 0.75))
    bl_hock = avg_pos(verts, lambda p: p.x > 0.08 and -0.60 < p.y < -0.45 and 0.40 < p.z < 0.46, (0.140, -0.53, 0.43))
    bl_hoof = avg_pos(verts, lambda p: p.x > 0.08 and -0.50 < p.y < -0.32 and p.z < 0.02, (0.145, -0.405, 0.00))

    br_hip = Vector((-bl_hip.x, bl_hip.y, bl_hip.z))
    br_hock = Vector((-bl_hock.x, bl_hock.y, bl_hock.z))
    br_hoof = Vector((-bl_hoof.x, bl_hoof.y, bl_hoof.z))

    # Criar Armature na origem (0, 0, 0)
    arm_data = bpy.data.armatures.new("Vaca_Armature_Data")
    arm_data.display_type = "OCTAHEDRAL"
    arm_obj = bpy.data.objects.new("Vaca_Armature", arm_data)
    arm_obj.location = (0.0, 0.0, 0.0)
    bpy.context.collection.objects.link(arm_obj)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent=None, connected=False, deform=True, roll_axis=None):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.use_deform = deform
        if parent is not None:
            b.parent = parent
            b.use_connect = connected
        if roll_axis is not None:
            b.align_roll(Vector(roll_axis))
        return b

    # 1. Root (não deforma a malha para não prender os cascos ao chão)
    b_root = add_bone("Root", (0.0, 0.0, 0.0), (0.0, 0.30, 0.0), parent=None, connected=False, deform=False, roll_axis=(0.0, 0.0, 1.0))

    # 2-4. Coluna + Cabeça (eixo local X alinhado a +X mundial -> X = pitch)
    b_pelvis = add_bone("Pelvis", pelvis_head, spine01_head, parent=b_root, connected=False, deform=True, roll_axis=(0.0, 0.0, 1.0))
    b_spine01 = add_bone("Spine_01", spine01_head, spine02_head, parent=b_pelvis, connected=True, deform=True, roll_axis=(0.0, 0.0, 1.0))
    b_spine02 = add_bone("Spine_02", spine02_head, neck_head, parent=b_spine01, connected=True, deform=True, roll_axis=(0.0, 0.0, 1.0))
    b_neck = add_bone("Neck", neck_head, head_base, parent=b_spine02, connected=True, deform=True, roll_axis=(0.0, 0.0, 1.0))
    b_head = add_bone("Head", head_base, muzzle_tip, parent=b_neck, connected=True, deform=True, roll_axis=(0.0, 0.0, 1.0))

    # 5. Orelhas (filhas de Head)
    add_bone("Ear_L", ear_l_base, ear_l_tip, parent=b_head, connected=False, deform=True, roll_axis=(0.0, 0.0, 1.0))
    add_bone("Ear_R", ear_r_base, ear_r_tip, parent=b_head, connected=False, deform=True, roll_axis=(0.0, 0.0, 1.0))

    # 6. Rabo (filho de Pelvis; eixo local Z para +Y mundial -> X = balanço frente/trás, Z = balanço lateral)
    b_tail01 = add_bone("Tail_01", tail_01_head, tail_02_head, parent=b_pelvis, connected=False, deform=True, roll_axis=(0.0, 1.0, 0.0))
    b_tail02 = add_bone("Tail_02", tail_02_head, tail_03_head, parent=b_tail01, connected=True, deform=True, roll_axis=(0.0, 1.0, 0.0))
    add_bone("Tail_03", tail_03_head, tail_tip, parent=b_tail02, connected=True, deform=True, roll_axis=(0.0, 1.0, 0.0))

    # 7. 4 Pernas (2 ossos por perna, roll_axis=(0,1,0) -> +X local = +X mundial -> +X rotation = balanço para frente)
    b_leg_fl = add_bone("Leg_Front_L", fl_shoulder, fl_carpus, parent=b_spine02, connected=False, deform=True, roll_axis=(0.0, 1.0, 0.0))
    add_bone("Shin_Front_L", fl_carpus, fl_hoof, parent=b_leg_fl, connected=True, deform=True, roll_axis=(0.0, 1.0, 0.0))

    b_leg_fr = add_bone("Leg_Front_R", fr_shoulder, fr_carpus, parent=b_spine02, connected=False, deform=True, roll_axis=(0.0, 1.0, 0.0))
    add_bone("Shin_Front_R", fr_carpus, fr_hoof, parent=b_leg_fr, connected=True, deform=True, roll_axis=(0.0, 1.0, 0.0))

    b_leg_bl = add_bone("Leg_Back_L", bl_hip, bl_hock, parent=b_pelvis, connected=False, deform=True, roll_axis=(0.0, 1.0, 0.0))
    add_bone("Shin_Back_L", bl_hock, bl_hoof, parent=b_leg_bl, connected=True, deform=True, roll_axis=(0.0, 1.0, 0.0))

    b_leg_br = add_bone("Leg_Back_R", br_hip, br_hock, parent=b_pelvis, connected=False, deform=True, roll_axis=(0.0, 1.0, 0.0))
    add_bone("Shin_Back_R", br_hock, br_hoof, parent=b_leg_br, connected=True, deform=True, roll_axis=(0.0, 1.0, 0.0))

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


# ==============================================================================
# SKINNING / WEIGHT PAINTING LIMPO (ARMATURE_AUTO + LIMITE 3 OSSOS)
# ==============================================================================
def ensure_no_orphan_vertices(mesh_obj, arm_obj):
    """Garante que nenhum vértice fique com peso zero caso o heat-map falhe em pontas finas."""
    deform_bones = [b for b in arm_obj.data.bones if b.use_deform]
    vg_map = {vg.name: vg for vg in mesh_obj.vertex_groups}

    fixed_count = 0
    for v in mesh_obj.data.vertices:
        total_w = sum(g.weight for g in v.groups)
        if total_w < 1e-5:
            # Atribuir ao osso deformador mais próximo pelo segmento [head, tail]
            best_bone = None
            best_dist = 1e9
            for b in deform_bones:
                ab = b.tail_local - b.head_local
                ap = v.co - b.head_local
                denom = ab.length_squared or 1e-6
                t = max(0.0, min(1.0, ap.dot(ab) / denom))
                proj = b.head_local + ab * t
                d = (v.co - proj).length
                if d < best_dist:
                    best_dist = d
                    best_bone = b.name
            if best_bone and best_bone in vg_map:
                vg_map[best_bone].add([v.index], 1.0, "REPLACE")
                fixed_count += 1
    return fixed_count


def refine_anatomical_weights(mesh_obj):
    """Corrige áreas próximas a ossos vizinhos (crânio/chifres em Head, orelhas isoladas e úbere na pelve)."""
    vg_map = {vg.name: vg for vg in mesh_obj.vertex_groups}
    all_vgs = list(mesh_obj.vertex_groups)

    for v in mesh_obj.data.vertices:
        p = v.co
        # Orelhas externas (lâmina além da base na têmpora)
        if abs(p.x) > 0.135 and 0.88 < p.y < 1.00 and 1.15 < p.z < 1.292:
            for vg in all_vgs:
                vg.remove([v.index])
            ear_name = "Ear_L" if p.x > 0 else "Ear_R"
            if ear_name in vg_map:
                vg_map[ear_name].add([v.index], 1.0, "REPLACE")
        # Todo o crânio, coroa, focinho e chifres (à frente da nuca) seguem 100% Head sem rachar a base
        elif p.y > 0.94:
            for vg in all_vgs:
                vg.remove([v.index])
            if "Head" in vg_map:
                vg_map["Head"].add([v.index], 1.0, "REPLACE")
        # Úbere deve acompanhar Pelvis/Spine_01, nunca as coxas (Leg_Back_L/R)
        elif abs(p.x) < 0.095 and -0.45 < p.y < -0.21 and p.z < 0.78:
            for vg in all_vgs:
                vg.remove([v.index])
            if "Pelvis" in vg_map:
                vg_map["Pelvis"].add([v.index], 0.65, "REPLACE")
            if "Spine_01" in vg_map:
                vg_map["Spine_01"].add([v.index], 0.35, "REPLACE")


def apply_skinning(arm_obj, vaca_corpo, vaca_olhos):
    # 1) Vincular Vaca_Corpo com ARMATURE_AUTO
    bpy.ops.object.select_all(action="DESELECT")
    vaca_corpo.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    fixed = ensure_no_orphan_vertices(vaca_corpo, arm_obj)
    refine_anatomical_weights(vaca_corpo)

    # Limitar a no máximo 3 ossos por vértice e normalizar
    bpy.ops.object.select_all(action="DESELECT")
    vaca_corpo.select_set(True)
    bpy.context.view_layer.objects.active = vaca_corpo
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=3)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)

    # 2) Se Vaca_Olhos existir na cena, vincular e forçar peso 1.0 exclusivo no osso Head
    if vaca_olhos is not None:
        bpy.ops.object.select_all(action="DESELECT")
        vaca_olhos.select_set(True)
        arm_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")

        vaca_olhos.vertex_groups.clear()
        vg_head = vaca_olhos.vertex_groups.new(name="Head")
        all_idx = [v.index for v in vaca_olhos.data.vertices]
        vg_head.add(all_idx, 1.0, "REPLACE")

        bpy.ops.object.select_all(action="DESELECT")
        vaca_olhos.select_set(True)
        bpy.context.view_layer.objects.active = vaca_olhos
        bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=3)

    return fixed


# ==============================================================================
# AUXILIARES DE ANIMAÇÃO (BLENDER 5.1 LAYERED ACTIONS + NLA TRACKS, LINEAR)
# ==============================================================================
def reset_pose(arm_obj):
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def key_bone(arm_obj, bone_name, frame, rot_deg=None, loc=None):
    pb = arm_obj.pose.bones[bone_name]
    pb.rotation_mode = "XYZ"
    if rot_deg is not None:
        pb.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)
    if loc is not None:
        pb.location = loc
        pb.keyframe_insert(data_path="location", frame=frame)


def set_linear_and_push_nla(arm_obj, action_name, end_frame):
    act = arm_obj.animation_data.action
    slot = arm_obj.animation_data.action_slot

    # Blender 5.x layered Action API (com fallback caso fcurves exista)
    if hasattr(act, "layers"):
        for layer in act.layers:
            for strip in layer.strips:
                cb = strip.channelbag(slot)
                if cb is not None:
                    for fc in cb.fcurves:
                        for kp in fc.keyframe_points:
                            kp.interpolation = "LINEAR"
    elif hasattr(act, "fcurves"):
        for fc in act.fcurves:
            for kp in fc.keyframe_points:
                kp.interpolation = "LINEAR"

    act.use_fake_user = True
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = action_name
    nla_strip = track.strips.new(action_name, 1, act)
    nla_strip.frame_start = 1
    nla_strip.frame_end = end_frame
    if hasattr(nla_strip, "action_slot") and slot is not None:
        nla_strip.action_slot = slot

    arm_obj.animation_data.action = None


def begin_action(arm_obj, name):
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    act = bpy.data.actions.new(name=name)
    arm_obj.animation_data.action = act
    reset_pose(arm_obj)
    return act


# ==============================================================================
# PACOTE DE 5 ANIMAÇÕES RETRÔ (24 FPS, LOOP PERFEITO, INTERPOLAÇÃO LINEAR)
# ==============================================================================
def anim_idle(arm_obj):
    """Idle (60 frames): Respiração lenta, ruminação sutil, abano esporádico das orelhas e rabo."""
    begin_action(arm_obj, "Idle")
    end_f = 60

    # Respiração em 2 ciclos lentos + leve oscilação da pélvis
    breath_frames = [
        (1,  (0.0, 0.0, 0.0),  (0.0, 0.0, 0.0),  (0.0, 0.0, 0.0)),
        (15, (-1.2, 0.0, 0.0), (2.6, 0.0, 0.0),  (1.5, 0.0, 0.0)),
        (30, (0.0, 0.0, 0.0),  (0.0, 0.0, 0.0),  (0.0, 0.0, 0.0)),
        (45, (-1.2, 0.0, 0.0), (2.6, 0.0, 0.0),  (1.5, 0.0, 0.0)),
        (60, (0.0, 0.0, 0.0),  (0.0, 0.0, 0.0),  (0.0, 0.0, 0.0)),
    ]
    for f, p_rot, s1_rot, s2_rot in breath_frames:
        key_bone(arm_obj, "Pelvis", f, rot_deg=p_rot)
        key_bone(arm_obj, "Spine_01", f, rot_deg=s1_rot)
        key_bone(arm_obj, "Spine_02", f, rot_deg=s2_rot)

    # Pescoço e ruminação na cabeça (mastigação lenta)
    for f in (1, 10, 20, 30, 40, 50, 60):
        t = (f - 1) / (end_f - 1)
        chew = math.sin(t * math.pi * 6.0) * 2.4
        yaw = math.sin(t * math.pi * 2.0) * 3.0
        key_bone(arm_obj, "Neck", f, rot_deg=(math.sin(t * math.pi * 2.0) * 1.5, 0.0, yaw * 0.4))
        key_bone(arm_obj, "Head", f, rot_deg=(chew, math.sin(t * math.pi * 6.0) * 1.2, yaw * 0.6))

    # Abano esporádico nas orelhas (tremida seca nos frames 18-24 e 44-50)
    ear_keys_l = [(1, (0, 0, 0)), (16, (0, 0, 0)), (19, (6, -12, 8)), (22, (-3, 5, -4)), (26, (0, 0, 0)), (60, (0, 0, 0))]
    ear_keys_r = [(1, (0, 0, 0)), (42, (0, 0, 0)), (45, (6, 12, -8)), (48, (-3, -5, 4)), (52, (0, 0, 0)), (60, (0, 0, 0))]
    for f, rot in ear_keys_l:
        key_bone(arm_obj, "Ear_L", f, rot_deg=rot)
    for f, rot in ear_keys_r:
        key_bone(arm_obj, "Ear_R", f, rot_deg=rot)

    # Balanço pendular devagar do rabo com atraso de fase
    for f in (1, 15, 30, 45, 60):
        t = (f - 1) / (end_f - 1)
        s1 = math.sin(t * math.pi * 2.0) * 7.0
        s2 = math.sin((t - 0.12) * math.pi * 2.0) * 11.0
        s3 = math.sin((t - 0.24) * math.pi * 2.0) * 14.0
        key_bone(arm_obj, "Tail_01", f, rot_deg=(-2.0, 0.0, s1))
        key_bone(arm_obj, "Tail_02", f, rot_deg=(0.0, 0.0, s2))
        key_bone(arm_obj, "Tail_03", f, rot_deg=(0.0, 0.0, s3))

    set_linear_and_push_nla(arm_obj, "Idle", end_f)


def anim_walk(arm_obj):
    """Walk (32 frames): Caminhada bovina pesada, lenta e levemente desengonçada."""
    begin_action(arm_obj, "Walk")
    end_f = 32
    # 9 amostras uniformes (1, 5, 9, 13, 17, 21, 25, 29, 32) com frame 1 == frame 32
    samples = [1, 5, 9, 13, 17, 21, 25, 29, 32]

    def leg_cycle(phase, is_front):
        """
        Retorna (upper_pitch, lower_pitch) em graus.
        +X = frente, -X = trás.
        Joelho dianteiro (Shin_Front) dobra para trás (-X).
        Jarrete traseiro (Shin_Back) dobra para frente (+X).
        """
        s = math.sin(phase * 2.0 * math.pi)
        c = math.cos(phase * 2.0 * math.pi)
        # Fase de balanço no ar quando c > 0 (indo de trás para frente)
        swing = max(0.0, c)
        if is_front:
            upper = s * 17.0
            shin = -swing * 28.0 + max(0.0, -s) * 4.0
        else:
            upper = s * 16.0
            shin = swing * 26.0 - max(0.0, s) * 6.0
        return upper, shin

    for f in samples:
        t = (f - 1) / (end_f - 1)  # 0.0 .. 1.0 (t=0 e t=1 idênticos)
        # Par diagonal A: Front_L + Back_R (fase t)
        # Par diagonal B: Front_R + Back_L (fase t + 0.5, com leve assimetria bovina +0.03 no traseiro)
        fl_u, fl_s = leg_cycle(t, True)
        br_u, br_s = leg_cycle((t + 0.05) % 1.0, False)
        fr_u, fr_s = leg_cycle((t + 0.5) % 1.0, True)
        bl_u, bl_s = leg_cycle((t + 0.55) % 1.0, False)

        key_bone(arm_obj, "Leg_Front_L", f, rot_deg=(fl_u, 0.0, 0.0))
        key_bone(arm_obj, "Shin_Front_L", f, rot_deg=(fl_s, 0.0, 0.0))
        key_bone(arm_obj, "Leg_Front_R", f, rot_deg=(fr_u, 0.0, 0.0))
        key_bone(arm_obj, "Shin_Front_R", f, rot_deg=(fr_s, 0.0, 0.0))

        key_bone(arm_obj, "Leg_Back_L", f, rot_deg=(bl_u, 0.0, 0.0))
        key_bone(arm_obj, "Shin_Back_L", f, rot_deg=(bl_s, 0.0, 0.0))
        key_bone(arm_obj, "Leg_Back_R", f, rot_deg=(br_u, 0.0, 0.0))
        key_bone(arm_obj, "Shin_Back_R", f, rot_deg=(br_s, 0.0, 0.0))

        # Balanço pesado da pélvis e coluna (2 passos por ciclo)
        bob_z = -0.025 + abs(math.sin(t * 2.0 * math.pi)) * 0.030
        sway_x = math.sin(t * 2.0 * math.pi) * 0.018
        pelvis_roll = math.sin(t * 2.0 * math.pi) * 3.5
        pelvis_yaw = math.cos(t * 2.0 * math.pi) * 3.0
        key_bone(arm_obj, "Pelvis", f, rot_deg=(0.0, pelvis_roll, pelvis_yaw), loc=(sway_x, 0.0, bob_z))
        key_bone(arm_obj, "Spine_01", f, rot_deg=(math.sin(t * 4.0 * math.pi) * 1.5, -pelvis_roll * 0.4, -pelvis_yaw * 0.5))
        key_bone(arm_obj, "Spine_02", f, rot_deg=(-math.sin(t * 4.0 * math.pi) * 1.8, -pelvis_roll * 0.4, -pelvis_yaw * 0.5))

        # Pescoço e cabeça pendulares a cada passo
        neck_pitch = -4.0 + math.sin((t - 0.1) * 4.0 * math.pi) * 5.0
        head_pitch = 3.0 - math.sin((t - 0.2) * 4.0 * math.pi) * 4.5
        key_bone(arm_obj, "Neck", f, rot_deg=(neck_pitch, 0.0, math.sin(t * 2.0 * math.pi) * 2.5))
        key_bone(arm_obj, "Head", f, rot_deg=(head_pitch, 0.0, -math.sin(t * 2.0 * math.pi) * 2.0))

        # Orelhas balançam com o peso do passo
        ear_bob = math.sin((t - 0.15) * 4.0 * math.pi) * 6.0
        key_bone(arm_obj, "Ear_L", f, rot_deg=(ear_bob, 0.0, 0.0))
        key_bone(arm_obj, "Ear_R", f, rot_deg=(ear_bob, 0.0, 0.0))

        # Rabo acompanhando o balanço do quadril
        tail_w = math.sin((t - 0.15) * 2.0 * math.pi) * 9.0
        key_bone(arm_obj, "Tail_01", f, rot_deg=(-5.0, 0.0, tail_w))
        key_bone(arm_obj, "Tail_02", f, rot_deg=(-3.0, 0.0, tail_w * 1.2))
        key_bone(arm_obj, "Tail_03", f, rot_deg=(0.0, 0.0, tail_w * 1.4))

    set_linear_and_push_nla(arm_obj, "Walk", end_f)


def anim_graze(arm_obj):
    """Graze (72 frames): Abaixa Neck e Head até o chão/cocho, puxadas curtas e abano de rabo."""
    begin_action(arm_obj, "Graze")
    end_f = 72

    # Base: cabeça abaixada perto do chão (-34° Neck, -18° Head) + leves puxadas na grama
    pose_keys = [
        # (frame, pelvis_rot, s2_rot, neck_rot, head_rot)
        (1,  (3.0, 0.0, 0.0),  (-5.0, 0.0, 0.0), (-33.0, 0.0,  0.0), (-16.0, 0.0,  0.0)),
        (14, (3.5, 0.8, 0.0),  (-6.0, 0.0, 0.0), (-35.0, 0.0,  3.5), (-19.0, 2.0,  4.0)),
        (20, (2.8, 0.5, 0.0),  (-4.5, 0.0, 0.0), (-29.0, 0.0,  1.5), (-11.0, -2.0, 2.0)),  # puxada 1
        (32, (3.4, 0.0, 0.0),  (-5.5, 0.0, 0.0), (-35.5, 0.0, -3.5), (-19.5, -1.5,-4.0)),
        (38, (2.6, -0.6, 0.0), (-4.2, 0.0, 0.0), (-28.5, 0.0, -2.0), (-10.5, 2.0, -2.5)), # puxada 2
        (52, (3.6, -0.8, 0.0), (-6.0, 0.0, 0.0), (-35.0, 0.0,  2.5), (-18.5, 1.0,  3.0)),
        (58, (2.9, -0.4, 0.0), (-4.8, 0.0, 0.0), (-30.0, 0.0,  1.0), (-12.0, -1.5, 1.5)), # puxada 3
        (72, (3.0, 0.0, 0.0),  (-5.0, 0.0, 0.0), (-33.0, 0.0,  0.0), (-16.0, 0.0,  0.0)),
    ]
    for f, p_r, s2_r, n_r, h_r in pose_keys:
        key_bone(arm_obj, "Pelvis", f, rot_deg=p_r)
        key_bone(arm_obj, "Spine_01", f, rot_deg=(-1.5, 0.0, 0.0))
        key_bone(arm_obj, "Spine_02", f, rot_deg=s2_r)
        key_bone(arm_obj, "Neck", f, rot_deg=n_r)
        key_bone(arm_obj, "Head", f, rot_deg=h_r)

    # Leve abertura das patas dianteiras para equilibrar o peso ao abaixar a cabeça
    for f in (1, 36, 72):
        w = 3.0 if f == 36 else 2.5
        key_bone(arm_obj, "Leg_Front_L", f, rot_deg=(4.0, 0.0, w))
        key_bone(arm_obj, "Shin_Front_L", f, rot_deg=(-4.0, 0.0, 0.0))
        key_bone(arm_obj, "Leg_Front_R", f, rot_deg=(-2.0, 0.0, -w))
        key_bone(arm_obj, "Shin_Front_R", f, rot_deg=(2.0, 0.0, 0.0))

    # Orelhas pendentes acompanhando as puxadas
    for f in (1, 20, 38, 58, 72):
        rot_x = 12.0 if f in (20, 38, 58) else 6.0
        key_bone(arm_obj, "Ear_L", f, rot_deg=(rot_x, 0.0, 0.0))
        key_bone(arm_obj, "Ear_R", f, rot_deg=(rot_x, 0.0, 0.0))

    # Rabo abanando contra moscas durante o pastejo
    for f in (1, 18, 36, 54, 72):
        t = (f - 1) / (end_f - 1)
        s1 = math.sin(t * math.pi * 4.0) * 12.0
        s2 = math.sin((t - 0.1) * math.pi * 4.0) * 18.0
        s3 = math.sin((t - 0.2) * math.pi * 4.0) * 22.0
        key_bone(arm_obj, "Tail_01", f, rot_deg=(-6.0, 0.0, s1))
        key_bone(arm_obj, "Tail_02", f, rot_deg=(0.0, 0.0, s2))
        key_bone(arm_obj, "Tail_03", f, rot_deg=(0.0, 0.0, s3))

    set_linear_and_push_nla(arm_obj, "Graze", end_f)


def anim_look_creepy(arm_obj):
    """Look_Creepy (48 frames): Corpo imóvel e rígido; pescoço/cabeça viram devagar com espasmos sutis."""
    begin_action(arm_obj, "Look_Creepy")
    end_f = 48

    # Corpo rígido (respiração quase imperceptível)
    for f in (1, 24, 48):
        key_bone(arm_obj, "Pelvis", f, rot_deg=(0.0, 0.0, 0.0))
        key_bone(arm_obj, "Spine_01", f, rot_deg=(0.3 if f == 24 else 0.0, 0.0, 0.0))
        key_bone(arm_obj, "Spine_02", f, rot_deg=(0.4 if f == 24 else 0.0, 0.0, 0.0))
        key_bone(arm_obj, "Tail_01", f, rot_deg=(0.0, 0.0, 0.0))

    # Pescoço e cabeça giram lentamente e congelam encarando com leve inclinação e espasmo
    creepy_keys = [
        # (frame, neck_rot,               head_rot)
        (1,  ( 2.0,  0.0,   0.0), ( 4.0,  0.0,   0.0)),
        (12, ( 4.0,  3.0, -18.0), ( 7.0, 10.0, -22.0)),
        (18, ( 4.5,  3.5, -22.0), ( 8.0, 12.0, -28.0)),
        (20, ( 5.5,  6.0, -25.0), (11.0, 16.0, -30.0)),  # espasmo seco 1
        (22, ( 4.5,  3.5, -22.0), ( 8.0, 12.0, -28.0)),
        (32, ( 4.5,  3.5, -22.0), ( 8.0, 12.0, -27.0)),  # encarada congelada
        (34, ( 3.0,  0.0, -19.0), ( 5.0,  8.0, -31.0)),  # espasmo seco 2
        (36, ( 4.2,  3.0, -20.0), ( 7.5, 11.0, -25.0)),
        (48, ( 2.0,  0.0,   0.0), ( 4.0,  0.0,   0.0)),
    ]
    for f, n_r, h_r in creepy_keys:
        key_bone(arm_obj, "Neck", f, rot_deg=n_r)
        key_bone(arm_obj, "Head", f, rot_deg=h_r)

    # Tremor/espasmo sutil nas orelhas durante os momentos de tensão
    ear_twitches = [
        (1,  (0, 0, 0),    (0, 0, 0)),
        (18, (2, 0, 0),    (2, 0, 0)),
        (20, (10, -14, 6), (-8, 12, -5)),
        (22, (2, 0, 0),    (2, 0, 0)),
        (33, (2, 0, 0),    (2, 0, 0)),
        (34, (-6, 8, -4),  (12, 15, -8)),
        (36, (2, 0, 0),    (2, 0, 0)),
        (48, (0, 0, 0),    (0, 0, 0)),
    ]
    for f, el, er in ear_twitches:
        key_bone(arm_obj, "Ear_L", f, rot_deg=el)
        key_bone(arm_obj, "Ear_R", f, rot_deg=er)

    set_linear_and_push_nla(arm_obj, "Look_Creepy", end_f)


def anim_startled(arm_obj):
    """Startled (24 frames): Levantamento brusco da cabeça, orelhas tensas e leve recuo dianteiro."""
    begin_action(arm_obj, "Startled")
    end_f = 24

    # Susto rápido nos primeiros 4 frames, tensão vibrante e retorno ao estado alerta
    startle_keys = [
        # (frame, pelvis_loc,         pelvis_rot,        s2_rot,            neck_rot,           head_rot)
        (1,  (0.0,  0.00,  0.00), ( 0.0, 0.0, 0.0), ( 0.0, 0.0, 0.0), ( 2.0, 0.0,  0.0), ( 2.0,  0.0,  0.0)),
        (4,  (0.0, -0.05, -0.02), (-4.0, 0.0, 0.0), ( 6.0, 0.0, 0.0), (19.0, 0.0,  4.0), (14.0, -4.0,  6.0)),
        (8,  (0.0, -0.04, -0.01), (-3.0, 0.0, 0.0), ( 5.0, 0.0, 0.0), (16.0, 0.0, -3.0), (11.0,  3.0, -5.0)),
        (12, (0.0, -0.05, -0.02), (-3.5, 0.0, 0.0), ( 5.5, 0.0, 0.0), (18.0, 0.0,  2.0), (13.0, -2.0,  3.0)),
        (17, (0.0, -0.03, -0.01), (-2.0, 0.0, 0.0), ( 3.0, 0.0, 0.0), (11.0, 0.0,  0.0), ( 8.0,  0.0,  0.0)),
        (24, (0.0,  0.00,  0.00), ( 0.0, 0.0, 0.0), ( 0.0, 0.0, 0.0), ( 2.0, 0.0,  0.0), ( 2.0,  0.0,  0.0)),
    ]
    for f, p_loc, p_rot, s2_rot, n_rot, h_rot in startle_keys:
        key_bone(arm_obj, "Pelvis", f, rot_deg=p_rot, loc=p_loc)
        key_bone(arm_obj, "Spine_01", f, rot_deg=(-p_rot[0] * 0.5, 0.0, 0.0))
        key_bone(arm_obj, "Spine_02", f, rot_deg=s2_rot)
        key_bone(arm_obj, "Neck", f, rot_deg=n_rot)
        key_bone(arm_obj, "Head", f, rot_deg=h_rot)

    # Leve recuo e flexão das patas dianteiras + firmeza traseira
    for f in (1, 4, 12, 24):
        if f in (4, 12):
            key_bone(arm_obj, "Leg_Front_L", f, rot_deg=(-12.0, 0.0, 4.0))
            key_bone(arm_obj, "Shin_Front_L", f, rot_deg=(-8.0, 0.0, 0.0))
            key_bone(arm_obj, "Leg_Front_R", f, rot_deg=(-10.0, 0.0, -4.0))
            key_bone(arm_obj, "Shin_Front_R", f, rot_deg=(-6.0, 0.0, 0.0))
            key_bone(arm_obj, "Leg_Back_L", f, rot_deg=(7.0, 0.0, 2.0))
            key_bone(arm_obj, "Shin_Back_L", f, rot_deg=(-5.0, 0.0, 0.0))
            key_bone(arm_obj, "Leg_Back_R", f, rot_deg=(7.0, 0.0, -2.0))
            key_bone(arm_obj, "Shin_Back_R", f, rot_deg=(-5.0, 0.0, 0.0))
        else:
            for bn in ("Leg_Front_L", "Shin_Front_L", "Leg_Front_R", "Shin_Front_R", "Leg_Back_L", "Shin_Back_L", "Leg_Back_R", "Shin_Back_R"):
                key_bone(arm_obj, bn, f, rot_deg=(0.0, 0.0, 0.0))

    # Orelhas erguidas/tensas para cima
    for f in (1, 4, 12, 24):
        if f in (4, 12):
            key_bone(arm_obj, "Ear_L", f, rot_deg=(18.0, -18.0, 10.0))
            key_bone(arm_obj, "Ear_R", f, rot_deg=(18.0, 18.0, -10.0))
        else:
            key_bone(arm_obj, "Ear_L", f, rot_deg=(0.0, 0.0, 0.0))
            key_bone(arm_obj, "Ear_R", f, rot_deg=(0.0, 0.0, 0.0))

    # Rabo recolhido/tenso
    for f in (1, 4, 12, 24):
        tx = 8.0 if f in (4, 12) else 0.0
        key_bone(arm_obj, "Tail_01", f, rot_deg=(tx, 0.0, 0.0))
        key_bone(arm_obj, "Tail_02", f, rot_deg=(tx * 0.6, 0.0, 0.0))

    set_linear_and_push_nla(arm_obj, "Startled", end_f)


# ==============================================================================
# EXPORTAÇÃO GLB E SALVAMENTO .BLEND
# ==============================================================================
def export_animated_glb(arm_obj, meshes, filepath):
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_image_format="AUTO",
        export_skins=True,
        export_all_influences=False,
        export_influence_nb=3,
        export_animations=True,
        export_nla_strips=True,
        export_animation_mode="NLA_TRACKS",
        export_sampling_interpolation_fallback="LINEAR",
        export_optimize_animation_size=False,
    )


def main():
    vaca_corpo, vaca_olhos, source_used = load_cow_scene()

    bpy.context.scene.render.fps = FPS
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = 60

    arm_obj = build_armature(vaca_corpo)
    fixed_verts = apply_skinning(arm_obj, vaca_corpo, vaca_olhos)

    anim_idle(arm_obj)
    anim_walk(arm_obj)
    anim_graze(arm_obj)
    anim_look_creepy(arm_obj)
    anim_startled(arm_obj)

    reset_pose(arm_obj)
    bpy.context.scene.frame_set(1)

    export_meshes = [vaca_corpo] + ([vaca_olhos] if vaca_olhos is not None else [])
    export_animated_glb(arm_obj, export_meshes, OUT_GLB)

    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

    bone_names = [b.name for b in arm_obj.data.bones]
    nla_names = [t.name for t in arm_obj.animation_data.nla_tracks]

    print("=" * 68)
    print("VACA DREAD FIELDS - RIGGING E ANIMAÇÕES CONCLUÍDOS")
    print("=" * 68)
    print(f"Modelo base carregado : {source_used}")
    print(f"Vaca_Olhos presente   : {'Sim (peso 1.0 em Head)' if vaca_olhos else 'Não (modelo liso sem olhos)'}")
    print(f"Vértices sem peso fix : {fixed_verts}")
    print(f"Total de ossos        : {len(bone_names)}")
    print("Ossos                 :", ", ".join(bone_names))
    print(f"Animações (NLA @ {FPS}fps): {', '.join(nla_names)}")
    print(f"GLB animado exportado : {OUT_GLB}")
    print(f"BLEND animado salvo   : {OUT_BLEND}")
    print("=" * 68)


if __name__ == "__main__":
    main()
