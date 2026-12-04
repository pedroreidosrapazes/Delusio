"""Adiciona rig completo (18 ossos), skinning limpo e animações Idle/Walk ao Porco para Godot 4.

Inspeciona a pasta atual para carregar `porco_dread_fields.blend` (ou `.glb` como fallback),
calcula o bounding box real da malha `Porco_Corpo` para posicionar exatamente as juntas de
`Porco_Armature`, aplica Automatic Weights com limite de 3 influências por vértice (e peso
1.0 exclusivo no osso `Head` caso `Porco_Olhos` esteja presente), cria as Actions/NLA Tracks
`Idle` (40 frames @ 24 fps) e `Walk` (24 frames @ 24 fps) e exporta `porco_dread_fields_rigged.glb`
e `porco_dread_fields_rigged.blend`.

Uso no Blender (CLI):
    blender --background --python riggar_porco_dread.py
Ou com Flatpak:
    flatpak run org.blender.Blender --background --python riggar_porco_dread.py
"""

from __future__ import annotations

import math
import os

import bpy
from mathutils import Vector


def _obter_pasta_projeto() -> str:
    try:
        return os.path.dirname(os.path.abspath(__file__))
    except NameError:
        blend_dir = os.path.dirname(bpy.data.filepath) if bpy.data.filepath else ""
        return blend_dir or os.getcwd()


PASTA_PROJETO = _obter_pasta_projeto()


# ---------------------------------------------------------------------------
# Carregamento da malha existente e análise de Bounding Box
# ---------------------------------------------------------------------------

def _carregar_modelo_porco() -> tuple[bpy.types.Object, bpy.types.Object | None]:
    """Localiza e carrega `porco_dread_fields.blend` (preferencial) ou `.glb` na pasta."""
    blend_path = os.path.join(PASTA_PROJETO, "porco_dread_fields.blend")
    glb_path = os.path.join(PASTA_PROJETO, "porco_dread_fields.glb")

    if os.path.isfile(blend_path):
        bpy.ops.wm.open_mainfile(filepath=blend_path)
    elif os.path.isfile(glb_path):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=glb_path)
    else:
        raise FileNotFoundError(
            f"Nenhum arquivo base encontrado em {PASTA_PROJETO} "
            "(esperado porco_dread_fields.blend ou porco_dread_fields.glb)."
        )

    # Remove câmeras, luzes ou armatures residuais caso existam
    for obj in list(bpy.data.objects):
        if obj.type in ("CAMERA", "LIGHT", "ARMATURE"):
            bpy.data.objects.remove(obj, do_unlink=True)

    obj_corpo = bpy.data.objects.get("Porco_Corpo")
    if obj_corpo is None:
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        if not meshes:
            raise RuntimeError("Nenhuma malha encontrada na cena carregada.")
        obj_corpo = max(meshes, key=lambda o: len(o.data.vertices))
        obj_corpo.name = "Porco_Corpo"

    obj_olhos = bpy.data.objects.get("Porco_Olhos")

    # Garante origem em (0,0,0) e transformações aplicadas
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [o for o in (obj_corpo, obj_olhos) if o is not None]:
        obj.parent = None
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        obj.select_set(False)

    return obj_corpo, obj_olhos


def _calcular_bbox_mundo(obj: bpy.types.Object) -> tuple[Vector, Vector, Vector]:
    """Retorna (min_pt, max_pt, dims) do bounding box real dos vértices em coordenadas de mundo."""
    pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    min_pt = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    max_pt = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return min_pt, max_pt, max_pt - min_pt


# ---------------------------------------------------------------------------
# Construção da Armature (`Porco_Armature` - 18 Ossos)
# ---------------------------------------------------------------------------

def criar_armature_porco(obj_corpo: bpy.types.Object) -> bpy.types.Object:
    """Cria `Porco_Armature` na origem (0,0,0) alinhada exatamente ao bounding box da malha."""
    min_pt, max_pt, dims = _calcular_bbox_mundo(obj_corpo)
    w, l, h = dims.x, dims.y, dims.z
    y0 = min_pt.y
    z0 = min_pt.z

    # Helper para converter proporções do bounding box em Vector 3D
    def p(rx: float, ry: float, rz: float) -> Vector:
        return Vector((rx * w, y0 + ry * l, z0 + rz * h))

    arm_data = bpy.data.armatures.new("Porco_Armature_Data")
    arm_data.display_type = "STICK"
    arm_obj = bpy.data.objects.new("Porco_Armature", arm_data)
    arm_obj.location = (0.0, 0.0, 0.0)
    arm_obj.show_in_front = True
    bpy.context.collection.objects.link(arm_obj)

    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones

    def add_bone(
        nome: str,
        head: Vector,
        tail: Vector,
        parent: bpy.types.EditBone | None = None,
        *,
        connect: bool = False,
        deform: bool = True,
        roll_axis: Vector | None = None,
    ) -> bpy.types.EditBone:
        bone = eb.new(nome)
        bone.head = head
        bone.tail = tail
        bone.use_deform = deform
        if parent is not None:
            bone.parent = parent
            bone.use_connect = connect
        if roll_axis is not None:
            bone.align_roll(roll_axis)
        return bone

    eixo_y = Vector((0.0, 1.0, 0.0))
    eixo_z = Vector((0.0, 0.0, 1.0))

    # 1. Root no chão (0, 0, 0) - não deforma vértices para permitir deslocamento livre no Godot
    b_root = add_bone(
        "Root",
        Vector((0.0, 0.0, 0.0)),
        Vector((0.0, 0.0, 0.14 * h)),
        deform=False,
    )

    # 2. Pelvis -> Spine_01 -> Spine_02 -> Neck -> Head (Z local para cima -> X local lateral para pitch)
    b_pelvis = add_bone(
        "Pelvis",
        p(0.0, 0.875, 0.650),
        p(0.0, 0.720, 0.695),
        parent=b_root,
        roll_axis=eixo_z,
    )
    b_spine_01 = add_bone(
        "Spine_01",
        b_pelvis.tail.copy(),
        p(0.0, 0.540, 0.675),
        parent=b_pelvis,
        connect=True,
        roll_axis=eixo_z,
    )
    b_spine_02 = add_bone(
        "Spine_02",
        b_spine_01.tail.copy(),
        p(0.0, 0.375, 0.645),
        parent=b_spine_01,
        connect=True,
        roll_axis=eixo_z,
    )
    b_neck = add_bone(
        "Neck",
        b_spine_02.tail.copy(),
        p(0.0, 0.230, 0.635),
        parent=b_spine_02,
        connect=True,
        roll_axis=eixo_z,
    )
    b_head = add_bone(
        "Head",
        b_neck.tail.copy(),
        p(0.0, 0.020, 0.545),
        parent=b_neck,
        connect=True,
        roll_axis=eixo_z,
    )

    # 3. Orelhas (filhas de Head)
    for suf, sgn in (("_L", 1.0), ("_R", -1.0)):
        add_bone(
            f"Ear{suf}",
            p(sgn * 0.248, 0.245, 0.810),
            p(sgn * 0.475, 0.145, 0.705),
            parent=b_head,
            roll_axis=eixo_z,
        )

    # 4. Rabo (filho de Pelvis)
    b_tail_01 = add_bone(
        "Tail_01",
        p(0.0, 0.955, 0.760),
        p(0.045, 0.992, 0.840),
        parent=b_pelvis,
        roll_axis=eixo_z,
    )
    add_bone(
        "Tail_02",
        b_tail_01.tail.copy(),
        p(-0.012, 0.968, 0.880),
        parent=b_tail_01,
        connect=True,
        roll_axis=eixo_z,
    )

    # 5. Pernas dianteiras (filhas de Spine_02) e traseiras (filhas de Pelvis)
    # roll_axis = +Y (traseira) coloca o eixo X local perfeitamente lateral (+X) para o balanço da marcha
    for suf, sgn in (("_L", 1.0), ("_R", -1.0)):
        b_front = add_bone(
            f"Leg_Front{suf}",
            p(sgn * 0.240, 0.428, 0.450),
            p(sgn * 0.238, 0.415, 0.270),
            parent=b_spine_02,
            roll_axis=eixo_y,
        )
        add_bone(
            f"Shin_Front{suf}",
            b_front.tail.copy(),
            p(sgn * 0.240, 0.382, 0.000),
            parent=b_front,
            connect=True,
            roll_axis=eixo_y,
        )

        b_back = add_bone(
            f"Leg_Back{suf}",
            p(sgn * 0.252, 0.865, 0.470),
            p(sgn * 0.250, 0.900, 0.256),
            parent=b_pelvis,
            roll_axis=eixo_y,
        )
        add_bone(
            f"Shin_Back{suf}",
            b_back.tail.copy(),
            p(sgn * 0.252, 0.835, 0.000),
            parent=b_back,
            connect=True,
            roll_axis=eixo_y,
        )

    bpy.ops.object.mode_set(mode="OBJECT")
    arm_obj.select_set(False)
    return arm_obj


# ---------------------------------------------------------------------------
# Skinning / Weight Painting Limpo
# ---------------------------------------------------------------------------

def _vincular_com_pesos_automaticos(
    arm_obj: bpy.types.Object,
    obj_corpo: bpy.types.Object,
    obj_olhos: bpy.types.Object | None,
) -> None:
    """Vincula a malha do porco (e olhos se existirem) com ARMATURE_AUTO e limite de 3 ossos."""
    # Limpa vertex groups e modifiers Armature antigos antes de reaplicar
    for obj in [o for o in (obj_corpo, obj_olhos) if o is not None]:
        obj.vertex_groups.clear()
        for mod in list(obj.modifiers):
            if mod.type == "ARMATURE":
                obj.modifiers.remove(mod)

    bpy.ops.object.select_all(action="DESELECT")
    obj_corpo.select_set(True)
    if obj_olhos is not None:
        obj_olhos.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    # Limita a no máximo 3 influências por vértice e normaliza na malha principal
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj_corpo
    obj_corpo.select_set(True)
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_limit_total(limit=3)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj_corpo.select_set(False)

    # Garante que `Porco_Olhos` (caso exista) acompanhe 100% apenas o osso `Head`
    if obj_olhos is not None:
        obj_olhos.vertex_groups.clear()
        vg_head = obj_olhos.vertex_groups.new(name="Head")
        todos_indices = [v.index for v in obj_olhos.data.vertices]
        if todos_indices:
            vg_head.add(todos_indices, 1.0, "REPLACE")


# ---------------------------------------------------------------------------
# Animações em Loop (`Idle` e `Walk`) salvas em Actions / NLA Tracks
# ---------------------------------------------------------------------------

def _limpar_transformacoes_pose(arm_obj: bpy.types.Object) -> None:
    for pbone in arm_obj.pose.bones:
        pbone.rotation_mode = "XYZ"
        pbone.location = (0.0, 0.0, 0.0)
        pbone.rotation_euler = (0.0, 0.0, 0.0)
        pbone.scale = (1.0, 1.0, 1.0)


def _criar_action_para_armature(arm_obj: bpy.types.Object, nome: str, frame_end: int) -> bpy.types.Action:
    action = bpy.data.actions.new(name=nome)
    action.use_fake_user = True
    action.use_frame_range = True
    action.frame_start = 0.0
    action.frame_end = float(frame_end)

    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = action
    # Compatibilidade com Layered Actions / Slots do Blender 4.4+ / 5.x
    if hasattr(action, "slots") and hasattr(arm_obj.animation_data, "action_slot"):
        slot = action.slots.get(arm_obj.name) or action.slots.new(id_type="OBJECT", name=arm_obj.name)
        arm_obj.animation_data.action_slot = slot
    return action


def _registrar_pose_keyframe(
    arm_obj: bpy.types.Object,
    frame: int,
    rotacoes_deg: dict[str, tuple[float, float, float]],
    locacoes: dict[str, tuple[float, float, float]] | None = None,
) -> None:
    for nome_osso, (rx, ry, rz) in rotacoes_deg.items():
        pb = arm_obj.pose.bones[nome_osso]
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (math.radians(rx), math.radians(ry), math.radians(rz))
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)
    if locacoes:
        for nome_osso, loc in locacoes.items():
            pb = arm_obj.pose.bones[nome_osso]
            pb.location = loc
            pb.keyframe_insert(data_path="location", frame=frame)


def _empurrar_action_para_nla(arm_obj: bpy.types.Object, action: bpy.types.Action, nome_track: str) -> None:
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = nome_track
    strip = track.strips.new(nome_track, int(action.frame_start), action)
    strip.name = nome_track
    strip.action_frame_start = action.frame_start
    strip.action_frame_end = action.frame_end


def criar_animacoes_porco(arm_obj: bpy.types.Object) -> list[str]:
    """Cria `Idle` (40 frames @ 24 fps) e `Walk` (24 frames @ 24 fps) em NLA Tracks para GLB/Godot 4."""
    scene = bpy.context.scene
    scene.render.fps = 24
    scene.render.fps_base = 1.0

    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")

    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    for tr in list(arm_obj.animation_data.nla_tracks):
        arm_obj.animation_data.nla_tracks.remove(tr)

    # --- 1. Action: Idle (40 frames @ 24 fps, loop suave de respiração e atenção) ---
    _limpar_transformacoes_pose(arm_obj)
    act_idle = _criar_action_para_armature(arm_obj, "Idle", frame_end=40)
    ossos_idle = ("Pelvis", "Spine_01", "Spine_02", "Neck", "Head", "Ear_L", "Ear_R", "Tail_01", "Tail_02")

    # Quadros 0 e 40 idênticos para loop contínuo sem tranco
    for f in range(0, 41, 10):
        t = f / 40.0
        resp = math.sin(2.0 * math.pi * t)
        cabeca_osc = math.sin(2.0 * math.pi * t - 0.6)
        rabo_osc = math.sin(4.0 * math.pi * t)
        orelha_osc = math.sin(4.0 * math.pi * t + 0.4)

        _registrar_pose_keyframe(
            arm_obj,
            f,
            rotacoes_deg={
                "Pelvis": (resp * 0.8, 0.0, 0.0),
                "Spine_01": (resp * 2.2, 0.0, 0.0),
                "Spine_02": (-resp * 1.8, 0.0, 0.0),
                "Neck": (cabeca_osc * 1.5, math.sin(2.0 * math.pi * t) * 1.2, 0.0),
                "Head": (cabeca_osc * 2.5, 0.0, math.sin(2.0 * math.pi * t) * 2.0),
                "Ear_L": (orelha_osc * 3.5, 0.0, orelha_osc * 2.0),
                "Ear_R": (-orelha_osc * 3.5, 0.0, -orelha_osc * 2.0),
                "Tail_01": (rabo_osc * 4.5, 0.0, rabo_osc * 6.0),
                "Tail_02": (rabo_osc * 6.0, 0.0, rabo_osc * 8.0),
            },
            locacoes={"Pelvis": (0.0, 0.0, resp * 0.004)},
        )

    for nome in ossos_idle:
        pass
    _empurrar_action_para_nla(arm_obj, act_idle, "Idle")

    # --- 2. Action: Walk (24 frames @ 24 fps, passo quadrúpede diagonal alternado) ---
    _limpar_transformacoes_pose(arm_obj)
    act_walk = _criar_action_para_armature(arm_obj, "Walk", frame_end=24)

    # Par A: Front_L + Back_R | Par B: Front_R + Back_L (opostos em pi)
    for f in range(0, 25, 3):
        t = f / 24.0
        ang_a = 2.0 * math.pi * t
        ang_b = ang_a + math.pi

        def passo_perna(ang: float) -> tuple[float, float]:
            """Retorna (angulo_quadril_ombro, angulo_canela) em graus para caminhada firme."""
            swing = math.sin(ang)           # +1 = à frente, -1 = atrás
            lift = max(0.0, math.cos(ang))  # dobra joelho/jarrete ao avançar no ar
            return swing * 24.0, -lift * 28.0 + (swing * 4.0)

        fl_hip, fl_shin = passo_perna(ang_a)
        br_hip, br_shin = passo_perna(ang_a + 0.15)
        fr_hip, fr_shin = passo_perna(ang_b)
        bl_hip, bl_shin = passo_perna(ang_b + 0.15)

        bob_z = abs(math.cos(ang_a)) * 0.015 - 0.006
        sway_yaw = math.sin(ang_a) * 2.8
        head_bob = math.cos(2.0 * ang_a) * 3.2

        _registrar_pose_keyframe(
            arm_obj,
            f,
            rotacoes_deg={
                "Pelvis": (math.cos(2.0 * ang_a) * 1.8, 0.0, sway_yaw),
                "Spine_01": (-math.cos(2.0 * ang_a) * 1.4, 0.0, -sway_yaw * 0.6),
                "Spine_02": (math.cos(2.0 * ang_a) * 1.2, 0.0, -sway_yaw * 0.5),
                "Neck": (head_bob * 0.6, 0.0, sway_yaw * 0.4),
                "Head": (-head_bob, 0.0, -sway_yaw * 0.3),
                "Ear_L": (head_bob * 1.4, 0.0, math.sin(ang_a) * 4.0),
                "Ear_R": (head_bob * 1.4, 0.0, math.sin(ang_a) * 4.0),
                "Tail_01": (math.sin(2.0 * ang_a) * 5.0, 0.0, math.sin(ang_a) * 9.0),
                "Tail_02": (math.cos(2.0 * ang_a) * 7.0, 0.0, math.sin(ang_a) * 11.0),
                "Leg_Front_L": (fl_hip, 0.0, 0.0),
                "Shin_Front_L": (fl_shin, 0.0, 0.0),
                "Leg_Front_R": (fr_hip, 0.0, 0.0),
                "Shin_Front_R": (fr_shin, 0.0, 0.0),
                "Leg_Back_L": (bl_hip, 0.0, 0.0),
                "Shin_Back_L": (-bl_shin * 0.85, 0.0, 0.0),
                "Leg_Back_R": (br_hip, 0.0, 0.0),
                "Shin_Back_R": (-br_shin * 0.85, 0.0, 0.0),
            },
            locacoes={"Pelvis": (0.0, 0.0, bob_z)},
        )

    _empurrar_action_para_nla(arm_obj, act_walk, "Walk")

    # Limpa action ativa direta para que o exportador glTF exporte exatamente as 2 NLA Tracks
    arm_obj.animation_data.action = None
    _limpar_transformacoes_pose(arm_obj)
    bpy.ops.object.mode_set(mode="OBJECT")
    arm_obj.select_set(False)
    return ["Idle", "Walk"]


# ---------------------------------------------------------------------------
# Exportação e Validação
# ---------------------------------------------------------------------------

def _verificar_pesos(obj: bpy.types.Object) -> tuple[int, int]:
    """Retorna (qtd_vertices_sem_peso, max_influencias_por_vertice)."""
    sem_peso = 0
    max_inf = 0
    for v in obj.data.vertices:
        grps = [g for g in v.groups if g.weight > 1e-5]
        if not grps:
            sem_peso += 1
        if len(grps) > max_inf:
            max_inf = len(grps)
    return sem_peso, max_inf


def _exportar_glb_riggado(objetos: list[bpy.types.Object], caminho_glb: str) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objetos:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=caminho_glb,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_materials="EXPORT",
        export_skins=True,
        export_all_influences=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_frame_range=True,
        export_force_sampling=True,
    )


def main() -> None:
    obj_corpo, obj_olhos = _carregar_modelo_porco()
    arm_obj = criar_armature_porco(obj_corpo)
    _vincular_com_pesos_automaticos(arm_obj, obj_corpo, obj_olhos)
    animacoes = criar_animacoes_porco(arm_obj)

    objetos_export = [arm_obj, obj_corpo]
    if obj_olhos is not None:
        objetos_export.append(obj_olhos)

    glb_rigged = os.path.join(PASTA_PROJETO, "porco_dread_fields_rigged.glb")
    blend_rigged = os.path.join(PASTA_PROJETO, "porco_dread_fields_rigged.blend")

    sem_peso, max_inf = _verificar_pesos(obj_corpo)
    print("\n=== RELATORIO RIGGING PORCO DREAD FIELDS ===")
    print(f" Armature        : {arm_obj.name} | total ossos: {len(arm_obj.data.bones)}")
    print(" Hierarquia      :")
    for b in arm_obj.data.bones:
        pai = b.parent.name if b.parent else "RAIZ"
        print(f"   - {b.name:14s} (pai: {pai:10s}, deform: {b.use_deform})")
    print(f" Skinning Corpo  : vertices sem peso={sem_peso} | max influencias/vertice={max_inf}")
    if obj_olhos is not None:
        sem_p_o, max_i_o = _verificar_pesos(obj_olhos)
        print(f" Skinning Olhos  : vertices sem peso={sem_p_o} | max influencias/vertice={max_i_o}")
    else:
        print(" Skinning Olhos  : (Porco_Olhos ausente na cena atual - modelo sem olhos)")
    print(f" Animacoes (NLA) : {animacoes}")

    _exportar_glb_riggado(objetos_export, glb_rigged)
    print(f" GLB exportado   : {glb_rigged}")

    bpy.ops.wm.save_as_mainfile(filepath=blend_rigged)
    print(f" BLEND salvo     : {blend_rigged}\n")


if __name__ == "__main__":
    main()
