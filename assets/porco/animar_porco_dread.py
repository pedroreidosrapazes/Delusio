"""Gera pacote de animações PS1/PS2 para o Porco riggado (`Idle`, `Walk`, `Eat`, `Look_Creepy`, `Run`).

Carrega `porco_dread_fields_rigged.blend` (ou `.glb` como fallback), localiza `Porco_Armature`,
cria as 5 Actions com interpolação Linear a 24 FPS e loop perfeito (frame inicial == final),
vincula todas como NLA Tracks nomeadas e exporta `porco_dread_fields_animado.glb` e `.blend`.

Uso no Blender (CLI):
    blender --background --python animar_porco_dread.py
Ou com Flatpak:
    flatpak run org.blender.Blender --background --python animar_porco_dread.py
"""

from __future__ import annotations

import math
import os

import bpy


def _obter_pasta_projeto() -> str:
    try:
        return os.path.dirname(os.path.abspath(__file__))
    except NameError:
        blend_dir = os.path.dirname(bpy.data.filepath) if bpy.data.filepath else ""
        return blend_dir or os.getcwd()


PASTA_PROJETO = _obter_pasta_projeto()

OSSOS_ESPERADOS = (
    "Root",
    "Pelvis",
    "Spine_01",
    "Spine_02",
    "Neck",
    "Head",
    "Ear_L",
    "Ear_R",
    "Tail_01",
    "Tail_02",
    "Leg_Front_L",
    "Shin_Front_L",
    "Leg_Front_R",
    "Shin_Front_R",
    "Leg_Back_L",
    "Shin_Back_L",
    "Leg_Back_R",
    "Shin_Back_R",
)


# ---------------------------------------------------------------------------
# Carregamento, Inspeção e Helpers de Keyframes (Blender 5.x Layered Actions)
# ---------------------------------------------------------------------------

def _carregar_rig() -> tuple[bpy.types.Object, list[bpy.types.Object]]:
    """Carrega `porco_dread_fields_rigged.blend` (ou `.glb`), valida os ossos e retorna (armature, objetos)."""
    blend_path = os.path.join(PASTA_PROJETO, "porco_dread_fields_rigged.blend")
    glb_path = os.path.join(PASTA_PROJETO, "porco_dread_fields_rigged.glb")

    if os.path.isfile(blend_path):
        bpy.ops.wm.open_mainfile(filepath=blend_path)
    elif os.path.isfile(glb_path):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=glb_path)
    else:
        raise FileNotFoundError(
            f"Nenhum arquivo riggado encontrado em {PASTA_PROJETO} "
            "(esperado porco_dread_fields_rigged.blend ou porco_dread_fields_rigged.glb)."
        )

    for obj in list(bpy.data.objects):
        if obj.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(obj, do_unlink=True)

    arm_obj = bpy.data.objects.get("Porco_Armature")
    if arm_obj is None:
        arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
        if not arms:
            raise RuntimeError("Nenhuma Armature encontrada na cena.")
        arm_obj = arms[0]

    bones_presentes = set(arm_obj.data.bones.keys())
    faltando = [b for b in OSSOS_ESPERADOS if b not in bones_presentes]
    if faltando:
        raise RuntimeError(f"Ossos esperados ausentes na armature {arm_obj.name}: {faltando}")

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    arm_obj.scale = (1.0, 1.0, 1.0)
    return arm_obj, meshes


def _limpar_pose_e_animacoes(arm_obj: bpy.types.Object) -> None:
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = None
    for tr in list(arm_obj.animation_data.nla_tracks):
        arm_obj.animation_data.nla_tracks.remove(tr)

    for act in list(bpy.data.actions):
        if act.users == 0 or act.name in ("Idle", "Walk", "Eat", "Look_Creepy", "Run"):
            bpy.data.actions.remove(act)

    _zerar_pose(arm_obj)


def _zerar_pose(arm_obj: bpy.types.Object) -> None:
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def _criar_action(arm_obj: bpy.types.Object, nome: str, frame_end: int) -> bpy.types.Action:
    _zerar_pose(arm_obj)
    action = bpy.data.actions.new(name=nome)
    action.use_fake_user = True
    action.use_frame_range = True
    action.frame_start = 0.0
    action.frame_end = float(frame_end)

    arm_obj.animation_data.action = action
    if hasattr(action, "slots") and hasattr(arm_obj.animation_data, "action_slot"):
        slot = action.slots.get(arm_obj.name) or action.slots.new(id_type="OBJECT", name=arm_obj.name)
        arm_obj.animation_data.action_slot = slot
    return action


def _set_pose_frame(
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


def _aplicar_interpolacao_linear(action: bpy.types.Action) -> None:
    """Força interpolação LINEAR em todas as fcurves (compatível com Blender 4.x e 5.x)."""
    fcurves = []
    if hasattr(action, "fcurves"):
        fcurves.extend(action.fcurves)
    if hasattr(action, "layers"):
        for layer in action.layers:
            for strip in layer.strips:
                for slot in action.slots:
                    bag = strip.channelbag(slot)
                    if bag is not None:
                        fcurves.extend(bag.fcurves)

    for fc in fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"


def _finalizar_action_em_nla(arm_obj: bpy.types.Object, action: bpy.types.Action) -> None:
    _aplicar_interpolacao_linear(action)
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = action.name
    strip = track.strips.new(action.name, int(action.frame_start), action)
    strip.name = action.name
    strip.action_frame_start = action.frame_start
    strip.action_frame_end = action.frame_end
    arm_obj.animation_data.action = None


# ---------------------------------------------------------------------------
# Pacote de 5 Animações PS1/PS2 (24 FPS, Loop Contínuo)
# Convenção verificada dos ossos:
# - Pelvis/Spine/Neck/Head: -rx = inclina p/ BAIXO (focinho p/ chão), +rx = ergue; +rz = vira p/ ESQ (+X)
# - Pernas (Leg_*, Shin_*): +rx = avança p/ FRENTE (-Y), -rx = recua p/ TRÁS (+Y)
# ---------------------------------------------------------------------------

def _gerar_idle(arm_obj: bpy.types.Object) -> bpy.types.Action:
    """Idle (48 frames = 2.00s): respiração pesada no tronco e espasmos sutis na cabeça/orelhas."""
    act = _criar_action(arm_obj, "Idle", frame_end=48)

    # Espasmo seco pontual nos frames 14..18 e 36..40 (interpolação Linear cria tremida retrô)
    espasmos_head = {14: (1.5, -1.8, 2.2), 16: (-1.0, 2.2, -1.6), 36: (0.8, 1.5, -2.0), 38: (-0.8, -1.4, 1.4)}
    frames = sorted({0, 6, 12, 14, 16, 18, 24, 30, 36, 38, 40, 48})

    for f in frames:
        t = f / 48.0
        resp = math.sin(2.0 * math.pi * t)       # 0 em f=0 e f=48
        rabo = math.sin(4.0 * math.pi * t)
        esp = espasmos_head.get(f, (0.0, 0.0, 0.0))

        _set_pose_frame(
            arm_obj,
            f,
            rotacoes_deg={
                "Pelvis": (-resp * 1.0, 0.0, 0.0),
                "Spine_01": (resp * 2.6, 0.0, 0.0),
                "Spine_02": (resp * 2.2, 0.0, 0.0),
                "Neck": (-resp * 1.4 - esp[0] * 0.4, 0.0, esp[2] * 0.4),
                "Head": (-resp * 1.8 - esp[0], esp[1], esp[2]),
                "Ear_L": (resp * 2.0 + esp[0] * 1.6, 0.0, esp[2] * 1.8),
                "Ear_R": (resp * 2.0 - esp[0] * 1.6, 0.0, -esp[2] * 1.8),
                "Tail_01": (rabo * 4.5, 0.0, rabo * 6.5),
                "Tail_02": (rabo * 6.5, 0.0, rabo * 9.0),
            },
            locacoes={"Pelvis": (0.0, 0.0, resp * 0.0045)},
        )

    _finalizar_action_em_nla(arm_obj, act)
    return act


def _gerar_walk(arm_obj: bpy.types.Object) -> bpy.types.Action:
    """Walk (24 frames = 1.00s): marcha quadrúpede pesada com dobra clara nas canelas."""
    act = _criar_action(arm_obj, "Walk", frame_end=24)

    for f in range(0, 25, 3):
        t = f / 24.0
        ang_a = 2.0 * math.pi * t
        ang_b = ang_a + math.pi

        def passo(ang: float, eh_traseira: bool) -> tuple[float, float]:
            swing = math.sin(ang)           # +1 frente, -1 trás
            lift = max(0.0, math.cos(ang))  # ergue no avanço
            hip = swing * 22.0
            # Dianteira dobra joelho p/ trás (-rx); traseira dobra jarrete p/ frente (+rx)
            shin = (lift * 28.0 - swing * 4.0) if eh_traseira else (-lift * 30.0 + swing * 4.0)
            return hip, shin

        fl_h, fl_s = passo(ang_a, False)
        br_h, br_s = passo(ang_a + 0.15, True)
        fr_h, fr_s = passo(ang_b, False)
        bl_h, bl_s = passo(ang_b + 0.15, True)

        bob_z = (1.0 - abs(math.sin(ang_a))) * 0.015 - 0.006
        sway = math.sin(ang_a) * 3.0
        head_nod = math.cos(2.0 * ang_a) * 3.8

        _set_pose_frame(
            arm_obj,
            f,
            rotacoes_deg={
                "Pelvis": (-math.cos(2.0 * ang_a) * 1.8, math.sin(ang_a) * 1.5, sway),
                "Spine_01": (math.cos(2.0 * ang_a) * 1.6, 0.0, -sway * 0.6),
                "Spine_02": (-math.cos(2.0 * ang_a) * 1.4, 0.0, -sway * 0.5),
                "Neck": (-head_nod * 0.6, 0.0, sway * 0.4),
                "Head": (-head_nod, 0.0, -sway * 0.3),
                "Ear_L": (head_nod * 1.4, 0.0, math.sin(ang_a) * 4.5),
                "Ear_R": (head_nod * 1.4, 0.0, math.sin(ang_a) * 4.5),
                "Tail_01": (math.sin(2.0 * ang_a) * 5.0, 0.0, math.sin(ang_a) * 8.0),
                "Tail_02": (math.cos(2.0 * ang_a) * 7.0, 0.0, math.sin(ang_a) * 11.0),
                "Leg_Front_L": (fl_h, 0.0, 0.0),
                "Shin_Front_L": (fl_s, 0.0, 0.0),
                "Leg_Front_R": (fr_h, 0.0, 0.0),
                "Shin_Front_R": (fr_s, 0.0, 0.0),
                "Leg_Back_L": (bl_h, 0.0, 0.0),
                "Shin_Back_L": (bl_s, 0.0, 0.0),
                "Leg_Back_R": (br_h, 0.0, 0.0),
                "Shin_Back_R": (br_s, 0.0, 0.0),
            },
            locacoes={"Pelvis": (0.0, 0.0, bob_z)},
        )

    _finalizar_action_em_nla(arm_obj, act)
    return act


def _gerar_eat(arm_obj: bpy.types.Object) -> bpy.types.Action:
    """Eat (60 frames = 2.50s): cabeça abaixada no cocho/chão fuçando com golpes curtos."""
    act = _criar_action(arm_obj, "Eat", frame_end=60)

    # 3 ciclos curtos de fuçar dentro dos 60 frames (frame 0 == frame 60)
    for f in range(0, 61, 5):
        t = f / 60.0
        fucar = math.sin(6.0 * math.pi * t)         # 3 empurrões de focinho no loop
        lado = math.sin(2.0 * math.pi * t)          # varredura lenta no cocho
        peso = math.cos(2.0 * math.pi * t) * 0.5 + 0.5

        _set_pose_frame(
            arm_obj,
            f,
            rotacoes_deg={
                # -rx inclina coluna, pescoço e cabeça para BAIXO até o cocho/chão
                "Pelvis": (-3.0 - fucar * 0.8, lado * 1.4, lado * 1.5),
                "Spine_01": (-4.5 - fucar * 1.2, 0.0, lado * 1.2),
                "Spine_02": (-9.5 - fucar * 1.8, 0.0, lado * 1.8),
                "Neck": (-24.0 - fucar * 4.5, 0.0, lado * 5.5),
                "Head": (-20.0 - fucar * 7.5, lado * 3.0, lado * 7.0),
                "Ear_L": (6.0 + fucar * 6.0, 0.0, fucar * 4.5),
                "Ear_R": (6.0 + fucar * 6.0, 0.0, -fucar * 4.5),
                "Tail_01": (fucar * 4.0, 0.0, math.sin(4.0 * math.pi * t) * 9.0),
                "Tail_02": (fucar * 6.0, 0.0, math.cos(4.0 * math.pi * t) * 12.0),
                "Leg_Front_L": (5.0 + peso * 2.5, 0.0, 0.0),
                "Shin_Front_L": (-7.0 - peso * 2.5, 0.0, 0.0),
                "Leg_Front_R": (7.5 - peso * 2.5, 0.0, 0.0),
                "Shin_Front_R": (-9.5 + peso * 2.5, 0.0, 0.0),
                "Leg_Back_L": (-2.5, 0.0, 0.0),
                "Shin_Back_L": (3.0, 0.0, 0.0),
                "Leg_Back_R": (-2.5, 0.0, 0.0),
                "Shin_Back_R": (3.0, 0.0, 0.0),
            },
            locacoes={"Pelvis": (0.0, -0.015, -0.014 - abs(fucar) * 0.004)},
        )

    _finalizar_action_em_nla(arm_obj, act)
    return act


def _gerar_look_creepy(arm_obj: bpy.types.Object) -> bpy.types.Action:
    """Look_Creepy (40 frames = 1.67s): corpo congelado, pescoço e cabeça giram e tremem encarando."""
    act = _criar_action(arm_obj, "Look_Creepy", frame_end=40)

    # Perfil de virada lenta -> trava encarando (f=14..26) com tremor seco -> volta ao neutro (f=40)
    # +rx ergue ligeiramente a cabeça, -rz vira para o lado (-X) fixando o olhar inquietante
    keyframes_stare = {
        0:  (0.0,    0.0,  0.0,   0.0,   0.0),   # neutro (igual ao frame 40)
        6:  (1.5,  -10.0,  2.5,   5.0, -14.0),
        12: (3.0,  -18.0,  5.0,  10.5, -25.0),
        14: (3.6,  -19.2,  5.6,  11.8, -26.5),   # início do tremor fixo
        16: (2.7,  -17.6,  4.5,  10.0, -24.4),
        18: (3.7,  -19.4,  5.8,  12.2, -26.8),
        20: (2.8,  -17.8,  4.6,  10.2, -24.2),
        22: (3.8,  -19.3,  5.6,  12.0, -26.6),
        24: (2.9,  -17.9,  4.7,  10.1, -24.5),
        26: (3.2,  -18.4,  5.1,  11.0, -25.2),
        33: (1.4,   -8.5,  2.2,   4.5, -12.0),
        40: (0.0,    0.0,  0.0,   0.0,   0.0),
    }

    for f, (n_pitch, n_yaw, h_pitch, h_roll, h_yaw) in keyframes_stare.items():
        tremor = (f % 4 == 2) and (14 <= f <= 26)
        orelha_twitch = 3.5 if tremor else 0.0

        _set_pose_frame(
            arm_obj,
            f,
            rotacoes_deg={
                # Corpo rígido e quase imóvel para criar tensão
                "Pelvis": (0.2 if tremor else 0.0, 0.0, 0.0),
                "Spine_01": (-0.3, 0.0, n_yaw * 0.08),
                "Spine_02": (-0.4, 0.0, n_yaw * 0.14),
                "Neck": (n_pitch, h_roll * 0.3, n_yaw),
                "Head": (h_pitch, h_roll, h_yaw),
                "Ear_L": (-4.0 + orelha_twitch, 0.0, n_yaw * 0.25),
                "Ear_R": (-2.0 - orelha_twitch, 0.0, -n_yaw * 0.20),
                "Tail_01": (0.0, 0.0, 0.0),
                "Tail_02": (0.0, 0.0, 0.0),
            },
            locacoes={"Pelvis": (0.0, 0.0, -0.002 if 12 <= f <= 26 else 0.0)},
        )

    _finalizar_action_em_nla(arm_obj, act)
    return act


def _gerar_run(arm_obj: bpy.types.Object) -> bpy.types.Action:
    """Run (16 frames = 0.67s): trote assustado rápido e desengonçado."""
    act = _criar_action(arm_obj, "Run", frame_end=16)

    for f in range(0, 17, 2):
        t = f / 16.0
        ang_f = 2.0 * math.pi * t
        ang_b = ang_f + 0.55  # leve assimetria de galope assustado

        def passada_rapida(ang: float, eh_traseira: bool) -> tuple[float, float]:
            swing = math.sin(ang)
            lift = max(0.0, math.cos(ang))
            hip = swing * 34.0
            shin = (lift * 40.0 - swing * 6.0) if eh_traseira else (-lift * 42.0 + swing * 6.0)
            return hip, shin

        fl_h, fl_s = passada_rapida(ang_f, False)
        fr_h, fr_s = passada_rapida(ang_f + math.pi * 0.85, False)
        bl_h, bl_s = passada_rapida(ang_b + math.pi * 0.85, True)
        br_h, br_s = passada_rapida(ang_b, True)

        bounce_z = math.sin(2.0 * ang_f) * 0.024
        pitch_tronco = math.cos(2.0 * ang_f) * 5.5
        yaw_panico = math.sin(ang_f) * 4.5

        _set_pose_frame(
            arm_obj,
            f,
            rotacoes_deg={
                "Pelvis": (-pitch_tronco, math.sin(ang_f) * 2.5, yaw_panico),
                "Spine_01": (pitch_tronco * 0.9, 0.0, -yaw_panico * 0.6),
                "Spine_02": (pitch_tronco * 0.7, 0.0, -yaw_panico * 0.5),
                "Neck": (-6.0 - pitch_tronco * 0.6, 0.0, -yaw_panico * 0.4),
                "Head": (4.0 + pitch_tronco * 0.8, math.cos(ang_f) * 4.0, yaw_panico * 0.3),
                "Ear_L": (-10.0 + pitch_tronco * 1.8, 0.0, math.sin(ang_f) * 12.0),
                "Ear_R": (-10.0 - pitch_tronco * 1.8, 0.0, -math.sin(ang_f) * 12.0),
                "Tail_01": (-8.0 + pitch_tronco * 1.5, 0.0, math.sin(ang_f) * 14.0),
                "Tail_02": (-10.0 + pitch_tronco * 2.0, 0.0, math.cos(ang_f) * 18.0),
                "Leg_Front_L": (fl_h, 0.0, 0.0),
                "Shin_Front_L": (fl_s, 0.0, 0.0),
                "Leg_Front_R": (fr_h, 0.0, 0.0),
                "Shin_Front_R": (fr_s, 0.0, 0.0),
                "Leg_Back_L": (bl_h, 0.0, 0.0),
                "Shin_Back_L": (bl_s, 0.0, 0.0),
                "Leg_Back_R": (br_h, 0.0, 0.0),
                "Shin_Back_R": (br_s, 0.0, 0.0),
            },
            locacoes={"Pelvis": (0.0, 0.0, bounce_z)},
        )

    _finalizar_action_em_nla(arm_obj, act)
    return act


# ---------------------------------------------------------------------------
# Exportação Final para Godot 4
# ---------------------------------------------------------------------------

def _exportar_glb_animado(objetos: list[bpy.types.Object], caminho_glb: str) -> None:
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
    arm_obj, meshes = _carregar_rig()
    scene = bpy.context.scene
    scene.frame_start = 0
    scene.render.fps = 24
    scene.render.fps_base = 1.0

    _limpar_pose_e_animacoes(arm_obj)

    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")

    actions = [
        _gerar_idle(arm_obj),
        _gerar_walk(arm_obj),
        _gerar_eat(arm_obj),
        _gerar_look_creepy(arm_obj),
        _gerar_run(arm_obj),
    ]

    _zerar_pose(arm_obj)
    bpy.ops.object.mode_set(mode="OBJECT")
    arm_obj.select_set(False)

    glb_out = os.path.join(PASTA_PROJETO, "porco_dread_fields_animado.glb")
    blend_out = os.path.join(PASTA_PROJETO, "porco_dread_fields_animado.blend")

    objetos_export = [arm_obj] + meshes
    _exportar_glb_animado(objetos_export, glb_out)
    bpy.ops.wm.save_as_mainfile(filepath=blend_out)

    print("\n=== RELATORIO PACOTE DE ANIMACOES PORCO DREAD FIELDS ===")
    print(f" Armature : {arm_obj.name} ({len(arm_obj.data.bones)} ossos) | FPS: {scene.render.fps}")
    for act in actions:
        frames = int(act.frame_end - act.frame_start)
        dur = frames / float(scene.render.fps)
        print(f" - {act.name:14s} | {frames:2d} frames | {dur:.3f} s")
    print(f" GLB exportado : {glb_out}")
    print(f" BLEND salvo   : {blend_out}\n")


if __name__ == "__main__":
    main()
